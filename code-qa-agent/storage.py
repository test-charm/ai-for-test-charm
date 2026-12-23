import hashlib
import re
from pathlib import Path
from typing import Any, Union

from chainlit.data.storage_clients.base import BaseStorageClient

_UPLOAD_DIR = Path(__file__).parent / "public" / "uploads"


class LocalStorageClient(BaseStorageClient):
    """Store Chainlit elements under /app/public/uploads and serve them via /public/uploads."""

    @staticmethod
    def _path(object_key: str) -> Path:
        digest = hashlib.sha256(object_key.encode("utf-8")).hexdigest()
        suffix = re.sub(r"[^A-Za-z0-9.]", "", Path(object_key).suffix)[:11]
        return _UPLOAD_DIR / f"{digest}{suffix}"

    async def upload_file(
        self,
        object_key: str,
        data: Union[bytes, str],
        mime: str = "application/octet-stream",
        overwrite: bool = True,
        content_disposition: str | None = None,
    ) -> dict[str, Any]:
        path = self._path(object_key)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        return {"url": await self.get_read_url(object_key), "object_key": object_key}

    async def delete_file(self, object_key: str) -> bool:
        self._path(object_key).unlink(missing_ok=True)
        return True

    async def get_read_url(self, object_key: str) -> str:
        return f"/public/uploads/{self._path(object_key).name}"

    async def close(self) -> None: pass
