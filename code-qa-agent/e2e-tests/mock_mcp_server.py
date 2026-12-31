"""Mock MCP server for e2e tests (Streamable HTTP)."""

from mcp.server.fastmcp import FastMCP

mcp = FastMCP("mock-mcp", host="0.0.0.0", port=8100)


@mcp.tool()
def echo(text: str) -> str:
    """Echo the given text with a prefix."""
    return f"echo:{text}"


@mcp.tool()
def hidden(text: str) -> str:
    """Tool excluded by allowlist in e2e config."""
    return f"hidden:{text}"


if __name__ == "__main__":
    mcp.run(transport="streamable-http")
