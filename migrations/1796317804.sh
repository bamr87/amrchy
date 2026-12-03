echo "Give installed coding agents Omarchy's tools, over MCP"

# Choosing Claude Code or Codex as the default agent hands them over from now
# on; this hands them to the ones already here. Nothing to do on a machine
# without either, and nothing once the user took them away (omarchy agent mcp
# remove), which add --quiet respects.
omarchy-agent-mcp add --quiet || true
