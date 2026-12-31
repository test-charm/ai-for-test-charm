import asyncio
import json
import logging
import uuid
from pathlib import Path
from typing import Any, Callable, Awaitable

from langchain_core.messages import SystemMessage, HumanMessage, AIMessage, ToolMessage
from langchain_openai import ChatOpenAI
from langchain_anthropic import ChatAnthropic
from langchain_openai.chat_models import base as openai_chat_base

from config import settings
from mcp_client import load_mcp_tools
from tools import list_directory, find_files, grep_code, read_file, get_symbols, get_repo_map

logger = logging.getLogger(__name__)

TOOLS = [list_directory, find_files, grep_code, read_file, get_symbols, get_repo_map]

ProgressCallback = Callable[[int, int, str | None], Awaitable[None]]
SystemPromptLoader = Callable[[], str]


def _uses_deepseek_reasoning(model: str, base_url: str | None) -> bool:
    return "deepseek" in model.lower() or "deepseek" in (base_url or "").lower()


def _deepseek_message_to_dict(message: Any) -> dict[str, Any]:
    normalized = (
        openai_chat_base._convert_from_v1_to_chat_completions(message)
        if isinstance(message, AIMessage)
        else message
    )
    message_dict = openai_chat_base._convert_message_to_dict(normalized)
    if isinstance(normalized, AIMessage):
        reasoning_content = normalized.additional_kwargs.get("reasoning_content")
        if reasoning_content is not None:
            message_dict["reasoning_content"] = reasoning_content
    return message_dict


class DeepSeekCompatibleChatOpenAI(ChatOpenAI):
    def _get_request_payload(
        self,
        input_: Any,
        *,
        stop: list[str] | None = None,
        **kwargs: Any,
    ) -> dict[str, Any]:
        if not _uses_deepseek_reasoning(self.model_name, self.openai_api_base):
            return super()._get_request_payload(input_, stop=stop, **kwargs)

        messages = self._convert_input(input_).to_messages()
        payload = {**self._default_params, **kwargs}
        payload["messages"] = [_deepseek_message_to_dict(message) for message in messages]
        return payload

    def _create_chat_result(
        self,
        response: dict[str, Any] | Any,
        generation_info: dict[str, Any] | None = None,
    ) -> Any:
        result = super()._create_chat_result(response, generation_info)
        if not _uses_deepseek_reasoning(self.model_name, self.openai_api_base):
            return result

        response_dict = (
            response
            if isinstance(response, dict)
            else response.model_dump(
                exclude={"choices": {"__all__": {"message": {"parsed"}}}},
                warnings=False,
            )
        )
        for generation, choice in zip(result.generations, response_dict.get("choices", []), strict=False):
            reasoning_content = choice.get("message", {}).get("reasoning_content")
            if reasoning_content is not None and isinstance(generation.message, AIMessage):
                generation.message.additional_kwargs["reasoning_content"] = reasoning_content
        return result


def _required_tool_choice(provider: str, model: str = "") -> str:
    """Return the tool_choice value for the first ReAct iteration.

    Anthropic uses "any". Most OpenAI-compatible providers support "required",
    but some (e.g. opencode zen proxying DeepSeek) reject it with a 400.
    Fall back to "auto" for models known not to support "required".
    """
    if provider == "anthropic":
        return "any"
    if "deepseek" in model.lower():
        return "auto"
    return "required"


def _preview_text(text: str, limit: int = 200) -> str:
    compact = " ".join(text.split())
    if len(compact) <= limit:
        return compact
    return compact[:limit] + "..."


def _build_user_content(text: str, attachments: list[dict] | None) -> str | list[dict]:
    if not attachments:
        return text
    content: list[dict] = [{"type": "text", "text": text}]
    for attachment in attachments:
        if attachment["mime"].startswith("image/"):
            content.append(
                {
                    "type": "image_url",
                    "image_url": {
                        "url": f"data:{attachment['mime']};base64,{attachment['data']}"
                    },
                }
            )
        else:
            content.append(
                {
                    "type": "text",
                    "text": f"Attached file {attachment['name']}: {attachment['text']}",
                }
            )
    return content


def _response_text(content: Any) -> str:
    if isinstance(content, str):
        return content
    # content is a list of content blocks (Anthropic format)
    # LangChain always returns dicts, not raw ContentBlock objects
    chunks: list[str] = []
    for block in content:
        if isinstance(block, dict) and block.get("type") == "text":
            chunks.append(block.get("text"))
    return "".join(chunks)


def _looks_like_incomplete_response(text: str) -> bool:
    normalized = _preview_text(text, limit=1000).lower()
    if not normalized:
        return False

    planning_markers = (
        "let me also look",
        "let me look",
        "let me inspect",
        "let me explore",
        "let me check",
        "let me search",
        "i'll look",
        "i will look",
        "i should look",
        "next, i'll",
        "next, i will",
    )
    if any(marker in normalized for marker in planning_markers):
        return True

    return normalized.endswith(":") and any(
        marker in normalized for marker in ("let me", "i'll", "i will", "next,")
    )


def _response_stop_reason(response: AIMessage) -> str:
    response_metadata = getattr(response, "response_metadata", None) or {}
    additional_kwargs = getattr(response, "additional_kwargs", None) or {}
    for container in (response_metadata, additional_kwargs):
        for key in ("finish_reason", "stop_reason"):
            value = container.get(key)
            if value:
                return str(value)
    return "unknown"


def _cache_usage(response: AIMessage) -> dict[str, Any]:
    """Extract prompt cache stats, covering OpenAI, DeepSeek and Anthropic shapes."""
    usage = getattr(response, "usage_metadata", None) or {}
    details = usage.get("input_token_details") or {}
    raw = (getattr(response, "response_metadata", None) or {}).get("token_usage") or {}
    input_tokens = usage.get("input_tokens") or raw.get("prompt_tokens") or 0
    cached = (
        details.get("cache_read")
        or raw.get("prompt_cache_hit_tokens")
        or raw.get("cache_read_input_tokens")
        or 0
    )
    return {"input": input_tokens, "cached": cached}


def load_system_prompt() -> str:
    path = Path(settings.system_prompt_path)
    if not path.is_absolute():
        path = Path(__file__).parent / path
    return path.read_text(encoding="utf-8").strip()


def _stringify_tool_result(result: Any) -> str:
    if isinstance(result, list):
        return "\n".join(block.get("text", "") for block in result)
    return str(result)


def _create_llm():
    if settings.llm_provider == "anthropic":
        kwargs: dict[str, Any] = dict(
            model=settings.llm_model,
            api_key=settings.llm_api_key,
            max_tokens=8192,
            max_retries=0,
            base_url=settings.llm_base_url
        )
        return ChatAnthropic(**kwargs)
    kwargs = dict(model=settings.llm_model, api_key=settings.llm_api_key)
    kwargs["base_url"] = settings.llm_base_url
    return DeepSeekCompatibleChatOpenAI(**kwargs, max_retries=0)


def _create_backup_llm():
    provider = settings.backup_llm_provider or settings.llm_provider
    api_key = settings.backup_llm_api_key or settings.llm_api_key
    base_url = settings.backup_llm_base_url or settings.llm_base_url
    if provider == "anthropic":
        kwargs: dict[str, Any] = dict(
            model=settings.backup_llm_model,
            api_key=api_key,
            max_tokens=8192,
            max_retries=0,
            base_url=base_url
        )
        return ChatAnthropic(**kwargs)
    kwargs = dict(model=settings.backup_llm_model, api_key=api_key)
    kwargs["base_url"] = base_url
    return DeepSeekCompatibleChatOpenAI(**kwargs, max_retries=0)


def _is_rate_limit_error(error: Exception) -> bool:
    """Check if an exception is a 429 rate limit error."""
    return getattr(error, "status_code", None) == 429


class CodeQAAgent:
    """ReAct agent using native OpenAI tool calling."""

    def __init__(
        self,
        llm: Any | None = None,
        provider: str | None = None,
        system_prompt_loader: SystemPromptLoader | None = None,
    ):
        self.provider = provider or settings.llm_provider
        self.llm = llm or _create_llm()
        self.model = getattr(self.llm, "model_name", None) or getattr(self.llm, "model", None) or settings.llm_model
        self.system_prompt_loader = system_prompt_loader or load_system_prompt
        self.system_prompt_loader()
        self._tools = list(TOOLS)
        self._tools_map: dict[str, Any] = {t.name: t for t in self._tools}
        self._mcp_tools_loaded = False
        self._mcp_tools_lock: asyncio.Lock | None = None
        if settings.has_backup_llm:
            self._backup_llm = _create_backup_llm()
        self._bind_llms()
        self.conversations: dict[str, list] = {}

    def _bind_llms(self) -> None:
        self.llm_with_tools = self.llm.bind_tools(self._tools)
        self.llm_with_required_tool = self.llm.bind_tools(
            self._tools,
            tool_choice=_required_tool_choice(self.provider, self.model),
        )
        if settings.has_backup_llm:
            self._backup_llm_with_tools = self._backup_llm.bind_tools(self._tools)
            self._backup_llm_with_required_tool = self._backup_llm.bind_tools(
                self._tools,
                tool_choice=_required_tool_choice(
                    settings.backup_llm_provider or settings.llm_provider,
                    settings.backup_llm_model,
                ),
            )

    async def _ensure_mcp_tools(self) -> None:
        if self._mcp_tools_lock is None:
            self._mcp_tools_lock = asyncio.Lock()
        async with self._mcp_tools_lock:
            if self._mcp_tools_loaded:
                return
            mcp_tools = await load_mcp_tools()
            self._mcp_tools_loaded = True
            if not mcp_tools:
                return
            self._tools.extend(mcp_tools)
            self._tools_map.update({t.name: t for t in mcp_tools})
            self._bind_llms()

    async def _execute_tool(self, name: str, args: dict) -> str:
        """Execute a tool by name and return its result."""
        fn = self._tools_map.get(name)
        if not fn:
            return f"Unknown tool: {name}"
        try:
            result = await fn.ainvoke(args)
            return _stringify_tool_result(result)
        except Exception as e:
            return f"Tool error ({name}): {e}"

    def _get_messages(self, thread_id: str) -> list:
        system_prompt = self.system_prompt_loader()
        if thread_id not in self.conversations:
            self.conversations[thread_id] = [
                SystemMessage(content=system_prompt),
            ]
        else:
            self.conversations[thread_id][0] = SystemMessage(content=system_prompt)
        return self.conversations[thread_id]

    @staticmethod
    def _has_tool_results(messages: list) -> bool:
        return any(isinstance(message, ToolMessage) for message in messages)

    async def astream_response(
        self,
        user_input: str,
        thread_id: str,
        progress_callback: ProgressCallback | None = None,
        attachments: list[dict] | None = None,
    ):
        """Run the ReAct loop, yielding events for the UI layer.

        Event types:
            ("tool_start", tool_name, tool_args_str)
            ("tool_end", tool_name, result_str)
            ("token", token_str)
            ("done", None, None)
        """
        messages = self._get_messages(thread_id)
        await self._ensure_mcp_tools()
        logger.info(
            "Agent request thread=%s provider=%s model=%s question=%r",
            thread_id,
            self.provider,
            self.model,
            _preview_text(user_input),
        )

        if len(messages) == 1:  # only system prompt — first question
            tree_result = await self._execute_tool("list_directory", {"path": ".", "max_depth": 2})
            logger.info(
                "Seeded project tree thread=%s chars=%d",
                thread_id,
                len(tree_result),
            )
            first_message = f"Here is the project structure:\n{tree_result}\n\nNow answer my question: {user_input}"
            messages.append(
                HumanMessage(content=_build_user_content(first_message, attachments))
            )
        else:
            messages.append(
                HumanMessage(content=_build_user_content(user_input, attachments))
            )

        llm_with_tools = self.llm_with_tools
        llm_with_required_tool = self.llm_with_required_tool
        fallback_active = False
        session_headers = {"extra_headers": {"x-opencode-session": thread_id}}

        for iteration in range(settings.max_iterations):
            has_tool_results = self._has_tool_results(messages)
            phase = "auto" if has_tool_results else _required_tool_choice(self.provider, self.model)
            logger.info(
                "Agent iteration %d/%d thread=%s mode=%s messages=%d has_tool_results=%s",
                iteration + 1,
                settings.max_iterations,
                thread_id,
                phase,
                len(messages),
                has_tool_results,
            )
            if progress_callback:
                await progress_callback(iteration + 1, settings.max_iterations, None)

            llm = llm_with_tools if has_tool_results else llm_with_required_tool
            try:
                response = await llm.ainvoke(messages, **session_headers)
            except Exception as e:
                if not _is_rate_limit_error(e) or fallback_active or self._backup_llm is None:
                    raise
                logger.warning(
                    "Rate limit (429) on primary LLM, switching to backup thread=%s",
                    thread_id,
                )
                fallback_active = True
                llm_with_tools = self._backup_llm_with_tools
                llm_with_required_tool = self._backup_llm_with_required_tool
                llm = llm_with_tools if has_tool_results else llm_with_required_tool
                response = await llm.ainvoke(messages, **session_headers)
            response_text = _response_text(response.content)
            tool_calls = response.tool_calls or []
            logger.info(
                "LLM response thread=%s chars=%d tool_calls=%d stop_reason=%s preview=%r",
                thread_id,
                len(response_text),
                len(tool_calls),
                _response_stop_reason(response),
                _preview_text(response_text),
            )
            cache = _cache_usage(response)
            logger.info(
                "Prompt cache thread=%s input=%d cached=%d hit_ratio=%s",
                thread_id,
                cache["input"],
                cache["cached"],
                f"{cache['cached'] / cache['input']:.0%}" if cache["input"] else "n/a",
            )
            for idx, tool_call in enumerate(tool_calls, start=1):
                logger.info(
                    "Tool requested thread=%s %d/%d name=%s args=%s",
                    thread_id,
                    idx,
                    len(tool_calls),
                    tool_call["name"],
                    _preview_text(json.dumps(tool_call["args"], ensure_ascii=False)),
                )
            messages.append(response)

            if not tool_calls:
                if not has_tool_results:
                    logger.warning(
                        "Model answered without using any tools first; retrying thread=%s preview=%r",
                        thread_id,
                        _preview_text(response_text),
                    )
                    messages.append(
                        HumanMessage(
                            content=(
                                "You have not used any tools yet. "
                                "You must call at least one tool before answering. "
                                "Choose the most relevant tool and call it now."
                            )
                        )
                    )
                    continue

                if _looks_like_incomplete_response(response_text):
                    logger.warning(
                        "Model returned planning text instead of a final answer; retrying thread=%s preview=%r",
                        thread_id,
                        _preview_text(response_text),
                    )
                    messages.append(
                        HumanMessage(
                            content=(
                                "Do not describe your next step. "
                                "You already have enough information from the tool results. "
                                "Give the final answer now with file paths and line numbers."
                            )
                        )
                    )
                    continue

                logger.info(
                    "Returning final answer thread=%s chars=%d preview=%r",
                    thread_id,
                    len(response_text),
                    _preview_text(response_text),
                )
                for token in response_text:
                    yield ("token", token, None)
                yield ("done", None, None)
                return

            for tc in tool_calls:
                tool_name = tc["name"]
                tool_args = tc["args"]
                tool_call_id = tc.get("id") or f"{tool_name}-{iteration}"
                tool_args_preview = _preview_text(json.dumps(tool_args, ensure_ascii=False))

                yield ("tool_start", tool_name, json.dumps(tool_args, ensure_ascii=False)[:500])

                if progress_callback:
                    await progress_callback(iteration + 1, settings.max_iterations, tool_name)

                logger.info(
                    "Executing tool thread=%s name=%s args=%s",
                    thread_id,
                    tool_name,
                    tool_args_preview,
                )
                result = await self._execute_tool(tool_name, tool_args)
                max_chars = settings.max_tool_result_chars
                truncated = result[:max_chars] if len(result) > max_chars else result
                logger.info(
                    "Tool result thread=%s name=%s chars=%d preview=%r",
                    thread_id,
                    tool_name,
                    len(result),
                    _preview_text(truncated),
                )

                messages.append(ToolMessage(content=truncated, tool_call_id=tool_call_id))
                yield ("tool_end", tool_name, truncated[:2000])

        logger.warning("Agent reached maximum iterations thread=%s", thread_id)
        yield ("token", "\n\n⚠️ Reached maximum iterations. Partial results above.", None)
        yield ("done", None, None)

    async def ask(self, question: str, thread_id: str | None = None, progress_callback: ProgressCallback | None = None) -> str:
        """Run the full ReAct loop and return the final answer (non-streaming)."""
        answer = ""
        async for event_type, token, _data in self.astream_response(question, thread_id or str(uuid.uuid4()), progress_callback):
            if event_type == "token":
                answer += token
        return answer


def create_agent() -> CodeQAAgent:
    return CodeQAAgent()
