# --- coverage bootstrap (driven by COVERAGE_DATA_FILE env var) ---
import os as _os
_coverage_data_file = _os.environ.get("COVERAGE_DATA_FILE", "")
if _coverage_data_file:
    import atexit as _atexit, signal as _signal, sys as _sys
    import coverage as _coverage
    _rcfile = _os.environ.get("COVERAGE_RCFILE", ".coveragerc")
    _cov = _coverage.Coverage(data_file=_coverage_data_file, config_file=_rcfile, branch=True)
    _cov.start()
    # Touch a marker file to verify coverage bootstrap ran
    _marker_dir = _os.path.dirname(_coverage_data_file)
    _os.makedirs(_marker_dir, exist_ok=True)
    with open(_os.path.join(_marker_dir, "bootstrap-ran.txt"), "w") as _f:
        _f.write(f"coverage bootstrap ran at pid={_os.getpid()}\n")
    def _save_coverage():
        _cov.stop()
        _cov.save()
        _cov.start()
    _atexit.register(_save_coverage)
    for _sig in (_signal.SIGTERM, _signal.SIGINT):
        _signal.signal(_sig, lambda signum, frame, s=_sig: (
            _save_coverage(), _signal.signal(s, _signal.SIG_DFL), _os.kill(_os.getpid(), s)
        ))
# --- end coverage bootstrap ---

import base64
import io
import logging
import mimetypes
import time
import zipfile
from pathlib import Path

import bcrypt
import chainlit as cl
from chainlit.data.sql_alchemy import SQLAlchemyDataLayer
from chainlit.data.utils import queue_until_user_message
from openpyxl import load_workbook
from pypdf import PdfReader

from agent import create_agent
from config import settings
from storage import LocalStorageClient

logger = logging.getLogger(__name__)

MAX_ZIP_ENTRIES = 50
MAX_ZIP_UNCOMPRESSED_BYTES = 50 * 1024 * 1024
MAX_ATTACHMENT_TEXT_CHARS = 10000
MAX_XLSX_ROWS = 200

if not settings.auth_users:
    logger.warning(
        "CQA_AUTH_USERS is empty — password authentication is disabled, "
        "any non-empty username can log in"
    )

agent = create_agent()


def _preview_text(text: str, limit: int = 200) -> str:
    compact = " ".join(text.split())
    if len(compact) <= limit:
        return compact
    return compact[:limit] + "..."


def _clip_text(text: str) -> str:
    if len(text) <= MAX_ATTACHMENT_TEXT_CHARS:
        return text
    return text[:MAX_ATTACHMENT_TEXT_CHARS] + "\n... (truncated)"


def _decode_zip_name(info: zipfile.ZipInfo) -> str:
    try:
        return info.filename.encode("cp437").decode("gbk")
    except UnicodeError:
        return info.filename


def _extract_xlsx_text(data: bytes) -> str:
    workbook = load_workbook(io.BytesIO(data), read_only=True, data_only=True)
    lines: list[str] = []
    try:
        for sheet in workbook.worksheets:
            lines.append(f"Sheet: {sheet.title}")
            for index, row in enumerate(sheet.iter_rows(values_only=True), start=1):
                if index > MAX_XLSX_ROWS:
                    lines.append(f"... (truncated after {MAX_XLSX_ROWS} rows)")
                    break
                if any(cell is not None for cell in row):
                    lines.append("\t".join("" if cell is None else str(cell) for cell in row))
    finally:
        workbook.close()
    return "\n".join(lines)


def _extract_pdf_text(data: bytes) -> str:
    reader = PdfReader(io.BytesIO(data))
    return "\n".join(page.extract_text() or "" for page in reader.pages).strip()


def _zip_attachments(name: str, data: bytes) -> list[dict]:
    try:
        archive = zipfile.ZipFile(io.BytesIO(data))
    except zipfile.BadZipFile:
        return [
            {
                "name": name,
                "mime": "text/plain",
                "text": f"无法解压压缩包 {name}：不是有效的 zip 文件",
            }
        ]

    manifest: list[str] = []
    attachments: list[dict] = []
    with archive:
        files = [info for info in archive.infolist() if not info.is_dir()]
        header = f"压缩包 {name} 内容清单"
        if len(files) > MAX_ZIP_ENTRIES:
            header += f"（共 {len(files)} 个条目，仅处理前 {MAX_ZIP_ENTRIES} 个）"
        manifest.append(header + ":")

        total = 0
        for index, info in enumerate(files):
            if index >= MAX_ZIP_ENTRIES:
                break
            entry_name = _decode_zip_name(info)
            size = info.file_size
            display_name = f"{name}/{entry_name}"
            if total + size > MAX_ZIP_UNCOMPRESSED_BYTES:
                manifest.append(f"- {entry_name} ({size} bytes): 跳过（超过解压大小上限）")
                continue
            total += size

            mime = mimetypes.guess_type(entry_name)[0] or "application/octet-stream"
            raw = archive.read(info)
            if mime.startswith("image/"):
                manifest.append(f"- {entry_name} ({size} bytes): 图片")
                attachments.append({"mime": mime, "data": base64.b64encode(raw).decode("ascii")})
            elif entry_name.lower().endswith(".xlsx"):
                try:
                    text = _extract_xlsx_text(raw)
                except Exception:
                    manifest.append(f"- {entry_name} ({size} bytes): Excel（解析失败）")
                    continue
                manifest.append(f"- {entry_name} ({size} bytes): Excel")
                attachments.append({"name": display_name, "mime": mime, "text": _clip_text(text)})
            elif entry_name.lower().endswith(".pdf"):
                try:
                    text = _extract_pdf_text(raw)
                except Exception:
                    manifest.append(f"- {entry_name} ({size} bytes): PDF（解析失败）")
                    continue
                manifest.append(f"- {entry_name} ({size} bytes): PDF")
                attachments.append({"name": display_name, "mime": mime, "text": _clip_text(text)})
            elif mime.startswith("text/"):
                manifest.append(f"- {entry_name} ({size} bytes): 文本")
                text = _clip_text(raw.decode("utf-8", errors="replace"))
                attachments.append({"name": display_name, "mime": mime, "text": text})
            else:
                manifest.append(f"- {entry_name} ({size} bytes): 未支持的文件类型")

    return [{"name": name, "mime": "text/plain", "text": "\n".join(manifest)}] + attachments


def _load_attachments(elements) -> list[dict]:
    attachments = []
    for element in elements:
        is_zip = (
            element.mime in ("application/zip", "application/x-zip-compressed")
            or element.name.lower().endswith(".zip")
        )
        if is_zip:
            zip_data = Path(element.path).read_bytes()
            attachments.extend(_zip_attachments(element.name, zip_data))
        elif element.mime.startswith("image/"):
            data = base64.b64encode(Path(element.path).read_bytes()).decode("ascii")
            attachments.append({"mime": element.mime, "data": data})
        elif element.mime.startswith("text/"):
            attachments.append(
                {
                    "name": element.name,
                    "mime": element.mime,
                    "text": Path(element.path).read_text(encoding="utf-8"),
                }
            )
    return attachments


class PersistentDataLayer(SQLAlchemyDataLayer):
    @queue_until_user_message()
    async def create_element(self, element):
        await self.update_thread(thread_id=element.thread_id)
        await super().create_element(element)


@cl.data_layer
def get_data_layer():
    return PersistentDataLayer(
        conninfo=settings.database_url,
        storage_provider=LocalStorageClient(),
    )


@cl.password_auth_callback
async def auth_callback(username: str, password: str) -> cl.User | None:
    identifier = username.strip()
    password_hash = settings.auth_users.get(identifier, "")

    if not settings.auth_users:
        user = cl.User(identifier=identifier, metadata={"role": "user"}) if identifier else None
    elif password_hash and bcrypt.checkpw(password.encode(), password_hash.encode()):
        user = cl.User(identifier=identifier, metadata={"role": "user"})
    else:
        user = None

    if _coverage_data_file:
        _save_coverage()
    return user


@cl.on_chat_start
async def on_start():
    cl.user_session.set("thread_id", cl.context.session.id)
    await cl.Message(
        content="👋 我已准备好分析代码库，请问你想了解什么？"
    ).send()


@cl.on_chat_resume
async def on_chat_resume(thread):
    cl.user_session.set("thread_id", thread["id"])


@cl.on_message
async def on_message(message: cl.Message):
    thread_id = cl.user_session.get("thread_id") or cl.context.session.id
    start = time.monotonic()
    tool_calls = 0
    attachments = _load_attachments(message.elements)

    logger.info(
        "Chat request thread=%s chars=%d attachments=%d preview=%r",
        thread_id,
        len(message.content),
        len(attachments),
        _preview_text(message.content),
    )

    msg = cl.Message(content="")

    async for event_type, name, data in agent.astream_response(
        message.content, thread_id, attachments=attachments
    ):
        if event_type == "token":
            await msg.stream_token(name)
        elif event_type == "tool_start":
            tool_calls += 1
        elif event_type == "done":
            break

    elapsed = time.monotonic() - start
    minutes, seconds = divmod(int(elapsed), 60)
    if minutes > 0:
        time_str = f"{minutes}分{seconds}秒"
    else:
        time_str = f"{seconds}秒"
    await msg.stream_token(f"\n\n---\n⏱️ 耗时 {time_str}")

    logger.info(
        "Chat response thread=%s elapsed=%.2fs tool_calls=%d",
        thread_id,
        elapsed,
        tool_calls,
    )
    await msg.send()

    # Save coverage data after each response (for e2e test coverage collection)
    if _coverage_data_file:
        try:
            _save_coverage()
        except Exception as e:
            logger.warning("Failed to save coverage data: %s", e)
