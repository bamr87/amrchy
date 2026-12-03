#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT
export HOME="$TMPDIR/home"
mkdir -p "$HOME"

# Speaks to the server as a harness does: each line of stdin is a message,
# except "#sleep <seconds>". Once the input is sent it waits up to five
# seconds for every request to be answered, then prints the answers, one JSON
# object per line.
cat >"$TMPDIR/client.py" <<'PY'
import json, subprocess, sys, threading, time
server = subprocess.Popen(sys.argv[1:], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
answers, asked = [], set()
def read():
  for line in server.stdout:
    answers.append(json.loads(line))
threading.Thread(target=read, daemon=True).start()
for line in sys.stdin:
  line = line.rstrip("\n")
  if line.startswith("#sleep "):
    time.sleep(float(line.split()[1]))
    continue
  try:
    message = json.loads(line)
    if isinstance(message, dict) and "id" in message:
      asked.add(message["id"])
  except ValueError:
    pass
  server.stdin.write(line + "\n")
  server.stdin.flush()
deadline = time.time() + 5
while time.time() < deadline and not asked <= {a.get("id") for a in answers}:
  time.sleep(0.05)
server.stdin.close()
server.wait(timeout=10)
for answer in answers:
  print(json.dumps(answer))
PY

mcp() { python3 "$TMPDIR/client.py" "$ROOT/bin/omarchy-mcp"; }
answer() { jq -c --argjson id "$1" 'select(.id == $id)' <<<"$2"; }
call() { printf '{"jsonrpc":"2.0","id":%s,"method":"tools/call","params":{"name":"%s","arguments":%s}}\n' "$1" "$2" "$3"; }

out=$(mcp <<'EOF'
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"test-client","version":"1"}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","id":2,"method":"initialize","params":{"protocolVersion":"1999-01-01"}}
{"jsonrpc":"2.0","id":3,"method":"no/such/method"}
not json
{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"no_such_tool","arguments":{}}}
EOF
)
[[ $(answer 1 "$out" | jq -r .result.protocolVersion) == "2025-03-26" ]] || fail "a protocol version the server speaks is the one agreed" "$out"
[[ $(answer 2 "$out" | jq -r .result.protocolVersion) == "2025-11-25" ]] || fail "an unknown protocol version is answered with the newest" "$out"
[[ $(answer 3 "$out" | jq -r .error.code) == "-32601" ]] || fail "an unknown method is a method-not-found error" "$out"
[[ $(jq -c 'select(.id == null) | .error.code' <<<"$out") == "-32700" ]] || fail "a line that isn't JSON is a parse error" "$out"
[[ $(answer 4 "$out" | jq -r .error.code) == "-32602" ]] || fail "an unknown tool is an invalid-params error" "$out"
(( $(wc -l <<<"$out") == 5 )) || fail "a notification gets no answer" "$out"
pass "omarchy-mcp speaks MCP's JSON-RPC: version agreement, errors, notifications"

marker="$TMPDIR/marker"
out=$(mcp <<EOF
$(call 1 run '{"route":"theme sett"}')
$(call 2 run "{\"route\":\"omarchy cmd present\",\"args\":[\"\$(touch $marker)\",\"; touch $marker\"]}")
$(call 3 journal '{"unit":"--file=/etc/shadow"}')
$(call 4 journal '{"since":"--all"}')
$(call 5 run '{"route":"omarchy cmd present","bogus":1}')
EOF
)
answer 1 "$out" | jq -e '.result.isError and (.result.content[0].text | contains("Did you mean: omarchy theme set"))' >/dev/null ||
  fail "a command that doesn't exist is refused with the nearest ones" "$out"
answer 2 "$out" | jq -e '.result.content[0].text | startswith("exit code 1")' >/dev/null || fail "run runs the command and answers its exit code" "$out"
[[ ! -e $marker ]] || fail "run's arguments reach the command as they are, never through a shell"
answer 3 "$out" | jq -e '.result.isError' >/dev/null || fail "a journal unit can't smuggle in an option" "$out"
answer 4 "$out" | jq -e '.result.isError and (.result.content[0].text | contains("--all"))' >/dev/null ||
  fail "a time journalctl can't read is its error, not an empty log" "$out"
answer 5 "$out" | jq -e '.result.isError and (.result.content[0].text | contains("bogus"))' >/dev/null || fail "an argument a tool doesn't take is refused by name" "$out"
pass "omarchy-mcp runs only Omarchy's commands, with arguments that stay arguments"

audit="$HOME/.local/state/omarchy/mcp/audit.jsonl"
[[ $(jq -s 'map(select(.tool == "run")) | length' "$audit") == 3 ]] || fail "every run, refused or not, is in the audit log" "$(cat "$audit")"
jq -e -s 'map(select(.tool == "run" and (.arguments.args | length) == 2)) | .[0].result.exit_code == 1 and .[0].client == "unknown"' "$audit" >/dev/null ||
  fail "the audit log keeps what was run, its arguments and its answer" "$(cat "$audit")"
! jq -e -s 'map(select(.tool == "journal")) | length > 0' "$audit" >/dev/null || fail "reading the journal is not an action, and isn't logged"
pass "omarchy-mcp logs what agents change, not what they read"

# A command that outlives its welcome, started in a tree of its own so the
# router lists it: it leaves a child behind that must go with it.
tree="$TMPDIR/tree"
mkdir -p "$tree/bin"
cp "$ROOT/bin/omarchy" "$tree/bin/"
cat >"$tree/bin/omarchy-test-slow" <<EOF
#!/bin/bash
# omarchy:summary=Outlive a timeout
sleep 60 &
echo \$! >"$TMPDIR/child-\$1"
echo started
wait
EOF
chmod +x "$tree/bin/"*
slow() { OMARCHY_PATH="$tree" python3 "$TMPDIR/client.py" "$ROOT/bin/omarchy-mcp"; }

out=$(slow <<EOF
$(call 1 run '{"route":"test slow","args":["timeout"],"timeout_seconds":1}')
$(call 2 run '{"route":"test slow","args":["cancel"]}')
#sleep 1
{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":2}}
#sleep 1
EOF
)
answer 1 "$out" | jq -e '.result.isError and (.result.content[0].text | startswith("Stopped after 1 seconds.\nstarted"))' >/dev/null ||
  fail "a command past its timeout is stopped, and what it printed is kept" "$out"
[[ -z $(answer 2 "$out") ]] || fail "a cancelled call is not answered" "$out"
for reason in timeout cancel; do
  child=$(cat "$TMPDIR/child-$reason")
  if kill -0 "$child" 2>/dev/null; then
    kill "$child"
    fail "a command stopped by its $reason takes the processes it started with it"
  fi
done
pass "omarchy-mcp stops a command, and all it started, at its timeout or when cancelled"

# omarchy agent mcp registers the server through the harness's own CLI (a
# stand-in here, which keeps what it was asked) and edits only its own rules
# in Claude Code's settings.
fake="$TMPDIR/fake-bin"
calls="$TMPDIR/claude-calls"
mkdir -p "$fake"
cat >"$fake/claude" <<SCRIPT
#!/bin/bash
echo "\$*" >>"$calls"
case "\$1 \$2" in
"mcp add") touch "$TMPDIR/registered" ;;
"mcp remove") rm -f "$TMPDIR/registered" ;;
"mcp get") [[ -e "$TMPDIR/registered" ]] ;;
esac
SCRIPT
chmod +x "$fake/claude"
agent_mcp() { PATH="$fake:$ROOT/bin:$PATH" omarchy-agent-mcp "$@"; }
adds() { grep -c '^mcp add --scope user omarchy -- omarchy-mcp$' "$calls"; }
settings="$HOME/.claude/settings.json"
mkdir -p "$HOME/.claude"
echo '{"theme":"custom:omarchy","permissions":{"allow":["Bash(git status)"],"deny":["Read(.env)"]}}' >"$settings"

agent_mcp add claude >/dev/null
agent_mcp add claude >/dev/null
[[ $(adds) == 1 ]] || fail "the server is added to Claude Code once" "$(cat "$calls")"
jq -e '.theme == "custom:omarchy" and .permissions.deny == ["Read(.env)"] and .permissions.allow[0] == "Bash(git status)"
  and (.permissions.allow | length) == 6 and (.permissions.allow | index("mcp__omarchy__status"))
  and (.permissions.allow | index("mcp__omarchy__run") | not)' "$settings" >/dev/null ||
  fail "adding allows the read-only tools once, after the user's own rules, and nothing else" "$(cat "$settings")"
agent_mcp remove claude >/dev/null
jq -e '.permissions.allow == ["Bash(git status)"] and .permissions.deny == ["Read(.env)"]' "$settings" >/dev/null ||
  fail "removing takes out only the rules adding put in" "$(cat "$settings")"
pass "omarchy agent mcp adds and removes the server and its rules, leaving the user's settings as they were"

agent_mcp add --quiet claude
[[ $(adds) == 1 ]] || fail "once removed by hand, installing or choosing an agent doesn't add the tools back" "$(cat "$calls")"
agent_mcp add claude >/dev/null
[[ $(adds) == 2 ]] || fail "adding by hand adds them again" "$(cat "$calls")"
echo 'not json' >"$settings"
agent_mcp add claude >/dev/null 2>&1 || true
[[ $(cat "$settings") == "not json" ]] || fail "a settings file that isn't JSON is left as it was"
pass "omarchy agent mcp remembers it was turned off, and never rewrites settings it can't read"
