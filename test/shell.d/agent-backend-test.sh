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

# A server that answers anything, standing in for one a model runs behind. It
# isn't Ollama, and speaks the Messages API to whoever has the key, noting
# whether the key was in the process list while it was asked.
echo "sk-local-$RANDOM$RANDOM" >"$TMPDIR/key"
python3 -c '
import glob, http.server, sys
key = open(sys.argv[3]).read().strip()
class Answer(http.server.BaseHTTPRequestHandler):
  def do_GET(self):
    self.send_response(404 if self.path.startswith("/api/") else 200); self.end_headers(); self.wfile.write(b"ok")
  def do_POST(self):
    self.rfile.read(int(self.headers["content-length"]))
    for path in glob.glob("/proc/[0-9]*/cmdline"):
      try:
        if key.encode() in open(path, "rb").read(): open(sys.argv[2], "a").write(path + "\n")
      except OSError: pass
    known = self.headers["authorization"] == "Bearer " + key == "Bearer " + self.headers["x-api-key"]
    self.send_response(200 if known else 401); self.end_headers(); self.wfile.write(b"{\"type\": \"message\"}" if known else b"{}")
  def log_message(self, *args): pass
server = http.server.HTTPServer(("127.0.0.1", 0), Answer)
open(sys.argv[1], "w").write(str(server.server_port))
server.serve_forever()' "$TMPDIR/port" "$TMPDIR/key-seen" "$TMPDIR/key" &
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
env >"$HOME/claude-env"
SCRIPT
printf '#!/bin/bash\necho "$*" >>"%s/notified"\n' "$TMPDIR" >"$mock_bin/omarchy-notification-send"
chmod +x "$mock_bin"/*
launch() { PATH="$mock_bin:$ROOT/bin:$PATH" ANTHROPIC_API_KEY=sk-user omarchy-agent --inline; }
backend() { PATH="$mock_bin:$ROOT/bin:$PATH" omarchy-agent-backend "$@"; }
config="$HOME/.config/omarchy/agents/claude-backend.json"
local_home="$HOME/.local/state/omarchy/agents/claude-local"
choose() { mkdir -p "${config%/*}"; jq -n --arg mode "$1" --arg url "$2" --argjson context "${3:-32768}" '{mode: $mode, url: $url, model: "qwen3:8b", context: $context}' >"$config"; }

out=$(backend) && [[ $out == "Claude Code: your subscription" ]] || fail "with no backend chosen, status says it's the subscription" "$out"
[[ $(launch) == "home=default url=none model=none small=none out=none key=sk-user args=--permission-mode auto" ]] ||
  fail "with no backend chosen, the agent launches Claude Code exactly as upstream does" "$(launch)"

choose local "$live"
[[ $(launch) == "home=$local_home url=$live model=qwen3:8b small=qwen3:8b out=8192 key=unset args=--settings {\"env\":{\"ANTHROPIC_BASE_URL\":\"$live\","*"} --permission-mode auto" ]] ||
  fail "a local backend points every Claude Code model at it, in a home of its own, without the user's API key, and over a repository's settings" "$(launch)"
CLAUDE_CODE_USE_BEDROCK=1 CLAUDE_CODE_USE_NEW_CLOUD=1 ANTHROPIC_CUSTOM_HEADERS="x-key: cloud" CLAUDE_CODE_OAUTH_TOKEN=cloud NO_PROXY=intranet launch >/dev/null
if grep -E '^(CLAUDE_CODE_USE_|CLAUDE_CODE_OAUTH_|ANTHROPIC_CUSTOM)' "$HOME/claude-env"; then
  fail "a local backend drops what would choose a cloud provider, or hand the local server its credentials"
fi
grep -qx 'NO_PROXY=intranet,127.0.0.1' "$HOME/claude-env" || fail "a local backend is never reached through a proxy" "$(grep -i proxy "$HOME/claude-env")"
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
pass "the answer cap follows the model's window"

# Any of these may have said local.
for broken in 'not json' '' '{"mode":"local","url":"http' '{"mode":"local","url":"'"$live"'"}' '{"model":"qwen3:8b"}' '[]'; do
  echo "$broken" >"$config"
  rm -f "$TMPDIR/notified"
  if out=$(launch 2>&1) || [[ $out == *"args="* ]]; then
    fail "settings that can't be read never mean the subscription" "$broken: $out"
  fi
  [[ -s $TMPDIR/notified ]] || fail "settings that can't be read are reported on the desktop" "$broken"
  ! backend status &>/dev/null || fail "status says the settings can't be read" "$broken: $(backend status)"
done
backend cloud >/dev/null
[[ $(launch) == "home=default "* ]] || fail "choosing cloud mends settings that can't be read" "$(launch)"
pass "settings that can't be read start nothing until a backend is chosen again"

if out=$(backend local --url "$live" 2>&1) || [[ $out != *"Name the model with --model"* ]]; then
  fail "choosing a local backend for the first time asks for the model" "$out"
fi
mkdir -p "$TMPDIR/dotfiles"
ln -s "$TMPDIR/dotfiles/backend.json" "$config"
out=$(backend local --url "$live" --model some-model --key-file "$TMPDIR/key" 2>&1) || fail "a server that answers the Messages API can be chosen" "$out"
[[ -L $config && $(ls "$TMPDIR/dotfiles") == "backend.json" && $(jq -r .model "$config") == "some-model" ]] || fail "the choice is written whole, to the file a link points to" "$(ls -l "$TMPDIR/dotfiles")"
[[ ! -e $TMPDIR/key-seen ]] || fail "the server's key is never in the process list" "$(cat "$TMPDIR/key-seen")"
[[ $(launch) == *"model=some-model "* ]] || fail "the backend chosen is the one launched" "$(launch)"
pass "choosing a local backend asks for what it needs, and keeps its key out of sight"
