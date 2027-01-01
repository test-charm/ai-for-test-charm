import logging

from langchain_core.tools import BaseTool
from langchain_mcp_adapters.client import MultiServerMCPClient

from config import settings

logger = logging.getLogger(__name__)


async def load_mcp_tools() -> list[BaseTool]:
    if not settings.mcp_servers:
        return []

    connections = {}
    for name, server in settings.mcp_servers.items():
        connection = {"transport": "streamable_http", "url": server.url}
        if server.headers is not None:
            connection["headers"] = server.headers
        connections[name] = connection
    client = MultiServerMCPClient(connections, tool_name_prefix=True)
    tools: list[BaseTool] = []
    for name, server in settings.mcp_servers.items():
        try:
            server_tools = await client.get_tools(server_name=name)
        except Exception as e:
            logger.warning("Failed to load MCP tools server=%s: %s", name, e)
            continue
        if server.allowed_tools is not None:
            allowed = set(server.allowed_tools)
            prefix = f"{name}_"
            server_tools = [t for t in server_tools if t.name.removeprefix(prefix) in allowed]
        logger.info("Loaded MCP tools server=%s tools=%s", name, [t.name for t in server_tools])
        tools.extend(server_tools)
    return tools
