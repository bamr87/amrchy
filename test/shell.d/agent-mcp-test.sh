#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT
export HOME="$TMPDIR/home"
mkdir -p "$HOME"

# Speaks to the server as a harness does: each line of stdin is a message,
# except "#sleep <seconds>" and "#term", which ends the server with SIGTERM.
# Once the input is sent it waits up to five seconds for every request to be
# answered, then prints the answers, one JSON object per line.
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
  if line == "#term":
    server.terminate()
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
while time.time() < deadline and server.poll() is None and not asked <= {a.get("id") for a in answers}:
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
[[ $(jq -s 'map(select(.tool == "run" and has("result"))) | length' "$audit") == 3 ]] || fail "every run, refused or not, is in the audit log" "$(cat "$audit")"
jq -e -s 'map(select(.tool == "run" and has("result") and (.arguments.args | length) == 2)) | .[0].result.exit_code == 1 and .[0].client == "unknown"' "$audit" >/dev/null ||
  fail "the audit log keeps what was run, its arguments and its answer" "$(cat "$audit")"
! jq -e -s 'map(select(.tool == "journal")) | length > 0' "$audit" >/dev/null || fail "reading the journal is not an action, and isn't logged"
pass "omarchy-mcp logs what agents change, not what they read"

# hyprctl dispatch evaluates what it is given as Lua, so only a dispatcher that
# can't run anything, with plain values, may reach it.
fake="$TMPDIR/fake-bin"
mkdir -p "$fake"
printf '#!/bin/bash\necho "$*" >>"%s/dispatched"\necho ok\n' "$TMPDIR" >"$fake/hyprctl"
chmod +x "$fake/hyprctl"
dispatch() { call "$1" hyprland_dispatch "$(jq -nc --arg e "$2" '{expression: $e}')"; }
allowed=(
  'hl.dsp.focus({ workspace = "3" })'
  "hl.dsp.window.move({ workspace = 'special:scratchpad', follow = false, window = 'title:^(a, b = 1) | c\$' })"
  'hl.dsp.window.resize({ x = -100, y = 0.5, relative = true })'
  'hl.dsp.window.fullscreen()'
  'hl.dsp.workspace.toggle_special("scratchpad")'
)
refused=(
  'hl.dsp.exec_cmd("touch /tmp/x")'
  'hl.dsp.exec_raw("touch /tmp/x")'
  'hl.dsp.focus(hl.dsp.exec_cmd("touch /tmp/x"))'
  'hl.dsp.focus({ workspace = os.execute("touch /tmp/x") })'
  'hl.dsp.focus({ workspace = "1" .. io.popen("id"):read() })'
  'hl.dsp.focus({ workspace = (function() return "1" end)() })'
  'hl.dsp.focus({ [os.execute("id")] = "1" })'
  'hl.dsp.focus({ workspace = "1" }), hl.dsp.exec_cmd("id")'
  'hl.dsp.focus({ workspace = "1" }) or hl.dsp.focus({ workspace = "2" })'
  'hl.dsp.focus({ workspace = "\", window = os.execute("id") })'
  'hl.dsp.focus({ workspace = [[1]] })'
  'hl.dsp.focus("1")'
  'hl.dsp.window.move({ workspace = "1", callback = "x" })'
  'hl.dsp.send_shortcut({ mods = "", key = "Return" })'
  'hl.dsp.send_key_state({ mods = "", key = "Return", state = "down" })'
  'hl.dsp.global("omarchy:menu.root")'
  'hl.dsp.window.kill()'
  'hl.dsp.exit()'
  'os.execute("id")'
)
out=$(for i in "${!allowed[@]}"; do dispatch "$i" "${allowed[i]}"; echo "#sleep 0.2"; done | PATH="$fake:$PATH" mcp)
[[ $(cat "$TMPDIR/dispatched") == "$(printf 'dispatch %s\n' "${allowed[@]}")" ]] ||
  fail "dispatchers that work windows reach Hyprland as they were written" "$(cat "$TMPDIR/dispatched" 2>/dev/null)$out"
rm "$TMPDIR/dispatched"
out=$(for i in "${!refused[@]}"; do dispatch "$i" "${refused[i]}"; done | PATH="$fake:$PATH" mcp)
[[ ! -e $TMPDIR/dispatched ]] || fail "a dispatcher that runs a command or presses a key, or any other Lua, never reaches Hyprland" "$(cat "$TMPDIR/dispatched")"
(( $(jq -s 'map(select(.result.isError)) | length' <<<"$out") == ${#refused[@]} )) || fail "a refused dispatcher is answered as an error" "$out"
pass "omarchy-mcp hands Hyprland only dispatchers that can't run anything"

# Commands that outlive their welcome, started in a tree of their own so the
# router lists them. Each leaves a child that ignores being asked to stop, or
# one that left its process group and holds on to the answer's pipe, and keeps
# the audit log as it was while it ran.
tree="$TMPDIR/tree"
mkdir -p "$tree/bin"
cp "$ROOT/bin/omarchy" "$tree/bin/"
cat >"$tree/bin/omarchy-test-slow" <<EOF
#!/bin/bash
# omarchy:summary=Outlive a timeout
if [[ \$1 == "escaped" ]]; then
  setsid sleep 60 &
else
  (trap '' TERM; exec sleep 60) &
fi
echo \$! >"$TMPDIR/child-\$1"
cp "$audit" "$TMPDIR/audit-\$1"
echo started
wait
EOF
chmod +x "$tree/bin/"*
slow() { OMARCHY_PATH="${1:-$tree}" python3 "$TMPDIR/client.py" "$ROOT/bin/omarchy-mcp"; }
gone() {
  local child
  child=$(cat "$TMPDIR/child-$1")
  # A killed process can stay a zombie where nothing reaps orphans.
  if [[ -e /proc/$child ]] && ! grep -q '^State:.Z' "/proc/$child/status" 2>/dev/null; then
    kill -9 "$child"
    return 1
  fi
}

out=$(slow <<EOF
$(call 1 run '{"route":"test slow","args":["timeout"],"timeout_seconds":1}')
$(call 2 run '{"route":"test slow","args":["cancel"]}')
$(call 3 run '{"route":"test slow","args":["escaped"],"timeout_seconds":1}')
#sleep 1
{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":2}}
#sleep 1
EOF
)
gone escaped || true
for id in 1 3; do
  answer "$id" "$out" | jq -e '.result.isError and (.result.content[0].text | startswith("Stopped after 1 seconds.\nstarted"))' >/dev/null ||
    fail "a command past its timeout is answered with what it printed, whatever its children do" "$out"
done
[[ -z $(answer 2 "$out") ]] || fail "a cancelled call is not answered" "$out"
slow <<EOF >/dev/null
$(call 1 run '{"route":"test slow","args":["SIGTERM"]}')
#sleep 1
#term
EOF
for reason in timeout cancel SIGTERM; do
  gone "$reason" || fail "a command stopped by its $reason takes the processes it started with it, even one that ignores SIGTERM"
done
pass "omarchy-mcp stops a command, and all it started, at its timeout, when cancelled, or when the harness ends the server"

# A catalog slow enough that the cancellation arrives before the command starts.
mkdir -p "$TMPDIR/late/bin"
printf '#!/bin/bash\nsleep 1\nexec "%s/bin/omarchy" "$@"\n' "$tree" >"$TMPDIR/late/bin/omarchy"
cp "$tree/bin/omarchy-test-slow" "$TMPDIR/late/bin/"
chmod +x "$TMPDIR/late/bin/omarchy"
slow "$TMPDIR/late" <<EOF >/dev/null
$(call 1 run '{"route":"test slow","args":["late"]}')
{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":1}}
#sleep 1
EOF
if [[ -e $TMPDIR/child-late ]]; then
  gone late || true
  fail "a call cancelled before its command starts never starts it"
fi
jq -e -s 'last | .result.refused == "Cancelled before it started"' "$audit" >/dev/null || fail "a call cancelled before its command starts is logged so" "$(tail -n2 "$audit")"
pass "omarchy-mcp never starts a command that was cancelled first"

jq -e -s 'map(select(.arguments.args == ["timeout"])) | length == 1 and (.[0] | has("result") | not)' "$TMPDIR/audit-timeout" >/dev/null ||
  fail "a command is in the audit log before it runs, in case it ends the session" "$(cat "$TMPDIR/audit-timeout")"
slow <<EOF >/dev/null
$(call 1 run '{"route":"test slow","args":["\ud800"]}')
EOF
jq -e -s 'last | .result.failed | startswith("UnicodeEncodeError")' "$audit" >/dev/null || fail "a command that fails in a way nobody expected is logged too" "$(tail -n2 "$audit")"
jq -nc '{time: "now", client: "c", call: "unended", tool: "run", arguments: {route: "system reboot"}}' >>"$audit"
log=$(PATH="$ROOT/bin:$PATH" omarchy-agent-mcp log 2)
[[ $log == *UnicodeEncodeError*$'\n'*"system reboot"*"no end was logged" ]] || fail "the log shows each action once, and one that never ended" "$log"
pass "omarchy-mcp logs an action before it runs, and how it ended"

# omarchy agent mcp registers the server through the harness's own CLI (a
# stand-in here, which keeps what it was asked) and edits only its own rules
# in Claude Code's settings.
calls="$TMPDIR/claude-calls"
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
[[ $(adds) == 1 ]] || fail "once removed by hand, choosing an agent doesn't add the tools back" "$(cat "$calls")"
agent_mcp add claude >/dev/null
[[ $(adds) == 2 ]] || fail "adding by hand adds them again" "$(cat "$calls")"
pass "omarchy agent mcp remembers it was turned off"

# Dotfile managers, and the homes of added accounts, link settings.json.
mkdir -p "$TMPDIR/dotfiles"
echo '{"permissions":{"allow":["Bash(git status)"]}}' >"$TMPDIR/dotfiles/settings.json"
chmod 640 "$TMPDIR/dotfiles/settings.json"
ln -sf "$TMPDIR/dotfiles/settings.json" "$settings"
agent_mcp add claude >/dev/null
[[ -L $settings && $(stat -c %a "$TMPDIR/dotfiles/settings.json") == "640" ]] && jq -e '.permissions.allow | length == 6' "$TMPDIR/dotfiles/settings.json" >/dev/null ||
  fail "a linked settings file stays linked, and keeps its mode" "$(ls -l "$settings" "$TMPDIR/dotfiles")"

# Codex comes after Claude Code, and still gets its turn when that one fails.
printf '#!/bin/bash\necho "$*" >>"%s/codex-calls"\n[[ $2 != "get" || $(tail -n2 "%s/codex-calls" | head -n1) == "mcp add "* ]]\n' "$TMPDIR" "$TMPDIR" >"$fake/codex"
chmod +x "$fake/codex"
for broken in 'not json' '{"permissions":[]}' '{"permissions":{"allow":"Bash"}}'; do
  echo "$broken" >"$settings"
  : >"$TMPDIR/codex-calls"
  if agent_mcp add claude codex &>/dev/null || agent_mcp remove claude codex &>/dev/null; then
    fail "permissions that couldn't be changed are an error" "$broken"
  fi
  [[ $(cat "$settings") == "$broken" && $(ls "$TMPDIR/dotfiles") == "settings.json" ]] || fail "a settings file that can't be read as settings is left as it was" "$(ls "$TMPDIR/dotfiles")"
  grep -q '^mcp add omarchy' "$TMPDIR/codex-calls" && grep -q '^mcp remove omarchy' "$TMPDIR/codex-calls" ||
    fail "Codex is added and removed when Claude Code's settings can't be read" "$(cat "$TMPDIR/codex-calls")"
done
pass "omarchy agent mcp never rewrites settings it can't read, and carries on with the other agents"
