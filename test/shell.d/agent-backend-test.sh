#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMPDIR=$(mktemp -d)
server_pid=""
cleanup() {
  [[ -n $server_pid ]] && kill "$server_pid" 2>/dev/null
  rm -rf "$TMPDIR"
}
trap cleanup EXIT
export HOME="$TMPDIR/home"
mkdir -p "$HOME"

# A server that answers anything, standing in for one a model runs behind.
python3 -c '
import http.server, sys
class Answer(http.server.BaseHTTPRequestHandler):
  def do_GET(self):
    self.send_response(200); self.end_headers(); self.wfile.write(b"ok")
  def log_message(self, *args): pass
server = http.server.HTTPServer(("127.0.0.1", 0), Answer)
open(sys.argv[1], "w").write(str(server.server_port))
server.serve_forever()' "$TMPDIR/port" &
server_pid=$!
for _ in {1..50}; do [[ -s $TMPDIR/port ]] && break; sleep 0.1; done
live="http://127.0.0.1:$(cat "$TMPDIR/port")"
dead="http://127.0.0.1:1"

# The launcher as the hotkey runs it, with claude standing in for Claude Code
# and saying where it was pointed.
mock_bin="$TMPDIR/bin"
mkdir -p "$mock_bin"
printf '#!/bin/bash\necho claude\n' >"$mock_bin/omarchy-default-agent"
cat >"$mock_bin/claude" <<'SCRIPT'
#!/bin/bash
echo "home=${CLAUDE_CONFIG_DIR:-default} url=${ANTHROPIC_BASE_URL:-none} model=${ANTHROPIC_MODEL:-none} small=${ANTHROPIC_DEFAULT_HAIKU_MODEL:-none} out=${CLAUDE_CODE_MAX_OUTPUT_TOKENS:-none} key=${ANTHROPIC_API_KEY-unset} args=$*"
SCRIPT
printf '#!/bin/bash\necho "$*" >>"%s/notified"\n' "$TMPDIR" >"$mock_bin/omarchy-notification-send"
chmod +x "$mock_bin"/*
launch() { PATH="$mock_bin:$ROOT/bin:$PATH" ANTHROPIC_API_KEY=sk-user omarchy-agent --inline; }
config="$HOME/.config/omarchy/agents/claude-backend.json"
local_home="$HOME/.local/state/omarchy/agents/claude-local"
choose() { mkdir -p "${config%/*}"; jq -n --arg mode "$1" --arg url "$2" --argjson context "${3:-32768}" '{mode: $mode, url: $url, model: "qwen3:8b", context: $context}' >"$config"; }

[[ $(launch) == "home=default url=none model=none small=none out=none key=sk-user args=--permission-mode auto" ]] ||
  fail "with no backend chosen, the agent launches Claude Code exactly as upstream does" "$(launch)"

choose local "$live"
[[ $(launch) == "home=$local_home url=$live model=qwen3:8b small=qwen3:8b out=8192 key=unset args=--permission-mode auto" ]] ||
  fail "a local backend points every Claude Code model at it, in a home of its own, without the user's API key" "$(launch)"
pass "the agent launcher starts Claude Code on the backend chosen"

choose auto "$dead"
[[ $(launch) == "home=default url=none model=none small=none out=none key=sk-user args=--permission-mode auto" ]] ||
  fail "auto uses the subscription while the local model doesn't answer" "$(launch)"
choose auto "$live"
[[ $(launch) == "home=$local_home url=$live "* ]] || fail "auto uses the local model while it answers" "$(launch)"

choose local "$dead"
if out=$(launch 2>&1); then
  fail "a local backend that doesn't answer starts nothing" "$out"
fi
[[ $out != *"args="* ]] || fail "a local backend never falls back to the subscription" "$out"
[[ -s $TMPDIR/notified ]] || fail "a local backend that doesn't answer says so on the desktop, where the hotkey's terminal has already closed"
pass "auto falls back to the subscription, and local never does"

for context in "16384 4096" "131072 8192"; do
  read -r window cap <<<"$context"
  choose local "$live" "$window"
  [[ $(launch) == *" out=$cap "* ]] || fail "a $window-token model answers in at most $cap tokens" "$(launch)"
done
echo 'not json' >"$config"
[[ $(launch 2>/dev/null) == "home=default url=none "* ]] || fail "settings that aren't JSON never stop Claude Code from starting" "$(launch 2>&1)"
pass "the answer cap follows the model's window, and unreadable settings mean the subscription"
