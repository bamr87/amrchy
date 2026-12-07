#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT
export HOME="$TMPDIR/home"
export XDG_STATE_HOME="$TMPDIR/state"
mkdir -p "$HOME" "$TMPDIR/work"

mock_bin="$TMPDIR/bin"
mkdir -p "$mock_bin"
# The user manager starts a unit from an environment of its own: only what
# the command passes with --setenv reaches the task, as here, where it runs at
# once rather than in the background.
cat >"$mock_bin/systemd-run" <<'SCRIPT'
#!/bin/bash
env=(HOME="$HOME")
while [[ $1 != "--" ]]; do
  case $1 in
  --setenv=*) env+=("${1#--setenv=}") ;;
  --working-directory=*) cd "${1#*=}" ;;
  esac
  shift
done
shift
env -i "${env[@]}" "$@"
SCRIPT
# Claude Code, headless: says what it was asked, as stream-json, and how it
# was started. A prompt saying "fail" fails, and one saying "killed" ends in
# the middle of a message.
cat >"$mock_bin/claude" <<SCRIPT
#!/bin/bash
echo "\$*" >"$TMPDIR/claude-args"
prompt=\$(cat)
if [[ \$prompt == *fail* ]]; then
  echo '{"type":"result","subtype":"error_during_execution","is_error":true,"num_turns":1}'
  exit 1
fi
if [[ \$prompt == *killed* ]]; then
  printf '%s\n%s' '{"type":"system","subtype":"init","cwd":"'"\$PWD"'","model":"stand-in"}' '{"type":"assist'
  exit 137
fi
printf '%s\n' '{"type":"system","subtype":"init","cwd":"'"\$PWD"'","model":"stand-in"}' \
  '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Glob","input":{"pattern":"*.sh"}}]}}' \
  '{"type":"result","subtype":"success","is_error":false,"num_turns":2,"result":"Answered: '"\$prompt"'"}'
SCRIPT
printf '#!/bin/bash\necho "$*" >>"%s/notified"\n' "$TMPDIR" >"$mock_bin/omarchy-notification-send"
printf '#!/bin/bash\necho "cwd=$PWD args=$*"\n' >"$mock_bin/omarchy-agent"
printf '#!/bin/bash\n[[ $* == *is-active* && -e "%s/active" ]]\n' "$TMPDIR" >"$mock_bin/systemctl"
chmod +x "$mock_bin"/*
task() { (cd "$TMPDIR/work" && PATH="$mock_bin:$ROOT/bin:$PATH" omarchy-agent-task "$@"); }

id=$(task run --name "Count things" "How many scripts are there?") ||
  fail "a task finds itself from the unit's own environment, where the command that started it wrote it down"
[[ $(task list) == "$id  done     Count things" ]] || fail "a task runs where its folder is, from the unit's own environment, and is listed done" "$(task list)"
task show "${id:0:15}" | grep -x 'Answered: How many scripts are there?' >/dev/null || fail "a task is found by the start of its id and shows its answer" "$(task show "${id:0:15}")"
[[ $(task log) == *"→ Glob {\"pattern\":\"*.sh\"}"* ]] || fail "the log shows each step the agent took" "$(task log)"
grep -q -- "--exec omarchy-agent-task resume $id" "$TMPDIR/notified" || fail "a finished task says so, and the notification opens its session" "$(cat "$TMPDIR/notified")"
args=$(cat "$TMPDIR/claude-args")
[[ $args == *"--permission-mode auto"* && $args == *"--permission-prompts none"* && $args == *"--session-id $(jq -r .session "$XDG_STATE_HOME/omarchy/agent-tasks/$id/task.json")"* ]] ||
  fail "a task runs in auto mode with nobody to ask, in a session it can be resumed from" "$args"
pass "omarchy agent task runs a task in the background and keeps its answer, steps and session"

task run --read-only "Read only" >/dev/null
args=$(cat "$TMPDIR/claude-args")
allowed=$(sed -n 's/.*--allowedTools \([^ ]*\).*/\1/p' <<<"$args")
[[ $args == *"--permission-mode dontAsk"* && -n $allowed && ! $allowed =~ (Write|Edit|Bash|mcp__omarchy__run|dispatch|shell_ipc|notify) ]] ||
  fail "a read-only task may use only tools that read, and is never asked about the rest" "$args"
[[ $args == *" --tools Read,Grep,Glob --"* && $args == *"--disallowedTools mcp__omarchy__run,"* && $args == *"--setting-sources user --strict-mcp-config --mcp-config {"*"} --disable-slash-commands"* ]] ||
  fail "a read-only task has no other tools, whatever the user's or the repository's settings allow" "$args"
! task run --read-only --worktree "Both" &>/dev/null || fail "a read-only task makes no worktree"
failed=$(task run "please fail")
[[ $(task list | head -n1) == "$failed  failed   please fail" ]] || fail "a task the agent didn't finish is listed failed" "$(task list)"
pass "omarchy agent task keeps read-only tasks to reading, and tells a failure from an answer"

# A task that made its own worktree carries on there, as its transcript says.
mkdir -p "$TMPDIR/tree"
jq -c '.cwd = "'"$TMPDIR/tree"'"' <<<'{"type":"system","subtype":"init"}' >"$XDG_STATE_HOME/omarchy/agent-tasks/$id/transcript.jsonl"
[[ $(task resume "$id") == "cwd=$TMPDIR/tree args=--agent claude --session $(jq -r .session "$XDG_STATE_HOME/omarchy/agent-tasks/$id/task.json")" ]] ||
  fail "resume opens the task's session where it ran" "$(task resume "$id")"
pass "omarchy agent task resumes a session where it ran"

tasks="$XDG_STATE_HOME/omarchy/agent-tasks"
killed=$(task run "killed halfway") || fail "a task killed in the middle of a message still ends"
[[ $(task list | head -n1) == "$killed  failed   killed halfway" ]] || fail "a task killed in the middle of a message is listed failed" "$(task list)"
[[ $(task log "$killed") == "· started in $TMPDIR/work on stand-in" ]] || fail "the log shows a killed task's steps" "$(task log "$killed")"
[[ $(task resume "$killed") == "cwd=$TMPDIR/work args="* ]] || fail "a killed task can be resumed"
mkdir "$TMPDIR/gone"
gone=$(task run --dir "$TMPDIR/gone" "Folder")
rm -r "$TMPDIR/gone" "$tasks/$gone/"{transcript.jsonl,result.json} "$TMPDIR/notified"
task _run "$gone" || fail "a task whose folder is gone still ends"
[[ $(task list | head -n1) == "$gone  failed   Folder" ]] && grep -q "The folder $TMPDIR/gone is gone" "$TMPDIR/notified" ||
  fail "a task whose folder is gone is listed failed, and says why" "$(task list)"
rm "$tasks/$gone/result.json"
touch "$TMPDIR/active"
! out=$(task resume "$gone" 2>&1) && [[ $out == *"still running"* ]] || fail "a running task's session isn't opened a second time" "$out"
pass "omarchy agent task ends, shows and resumes a task that left no transcript, or half of one"

# An odd byte first, so a cut by bytes would land inside a character.
task run "x$(printf 'é%.0s' {1..300})" >/dev/null
jq -e '.name | length == 60 and (contains("�") | not)' "$tasks/$(task list | head -n1 | cut -d' ' -f1)/task.json" >/dev/null &&
  iconv -f UTF-8 -t UTF-8 "$TMPDIR/notified" >/dev/null || fail "a long name and answer are cut between characters" "$(tail -n1 "$TMPDIR/notified")"
pass "omarchy agent task cuts text between characters"
