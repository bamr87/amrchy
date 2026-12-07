# Background agent tasks

`bin/omarchy-agent-task` (`omarchy agent task`) runs Claude Code without a person at a terminal: a prompt becomes a task that runs in the background, keeps everything it did, says how it went with a notification, and opens as an ordinary session to carry on. Upstream's agents run only in a terminal someone is watching; this is the piece the caretaker and the dev loop build on. It is part 3 of [`plans/agent-os.md`](../plans/agent-os.md).

## A task

`run` writes the task down in `~/.local/state/omarchy/agent-tasks/<id>/` (mode 0700), then starts it as a transient systemd user unit, `omarchy-agent-task-<id>.service`, so it outlives the terminal that started it, runs beside other tasks, and stops like any service. The id is the time it started, to a ten-thousandth of a second, so ids sort as tasks started; commands take any unique start of one, and `show`, `log` and `resume` the latest when none is given.

| File | What it holds |
|---|---|
| `prompt.txt` | The prompt, fed to Claude Code on standard input |
| `task.json` | `id`, `name` (the prompt's first line, or `--name`), `dir`, `model`, `session` (a UUID chosen up front), `readOnly`, `worktree`, `created` |
| `transcript.jsonl` | Claude Code's `--output-format stream-json --verbose`: every message, tool call and result |
| `stderr.log` | What Claude Code printed on standard error |
| `result.json` | Once it ends: `state` (`done`, `failed` or `stopped`), `exitCode`, `finished`, `result` (the answer, or the end of `stderr.log`), `turns`, `costUsd`, `durationMs` |

A transcript that is missing or cut short, from a task that was killed, is read as far as it goes. A task is `done` when Claude Code exited 0 with a `success` result, and `failed` otherwise. A task without `result.json` is `running` while its unit is active, and `stopped` once it isn't (`stop`, or a crash).

The unit starts from the user manager's environment, so `run` passes it the caller's `PATH` (where it found Claude Code) and, when set, `OMARCHY_PATH`, `XDG_STATE_HOME` and `XDG_CONFIG_HOME`, so the task runs the same tree and finds what was written down for it. The working directory is `--dir`, or the current one; `$HOME` becomes `~/Work` when it exists, as the launcher does, since agents won't remember trust for the home directory.

## How it runs

Inside the unit, `omarchy-agent-task _run <id>` runs:

```bash
claude -p --verbose --output-format stream-json --session-id <session> --permission-prompts none <profile> [--model <model>] [--worktree task-<id>] <prompt.txt
```

Nobody is there to answer a permission prompt, so none is asked (`--permission-prompts none` denies anything that would prompt), and the permission mode is a fixed profile:

- Default: `--permission-mode auto`, what the agent hotkey uses.
- `--read-only`: `--permission-mode dontAsk` with Claude Code's reading tools (`Read`, `Grep`, `Glob`) and Omarchy's (`status`, `commands`, `command_help`, `journal`, `diagnostics`, `hyprland`, where `omarchy-mcp` is installed and `omarchy agent mcp remove` didn't turn it off). `--allowedTools` only adds to what settings already allow, so the others are taken away: `--tools` leaves no other built-in tool, `--strict-mcp-config` no other MCP server, `--disallowedTools` none of Omarchy's that act, `--disable-slash-commands` no command that runs shell lines, and `--setting-sources user` none of the repository's settings, hooks included. The user's own settings still load, so files they deny stay unread, and the user's own hooks run. There is no Bash, so no `git log` either. `--worktree` is refused with it.

`--worktree` passes Claude Code's own `--worktree`, so a task in a repository works on a branch of its own. When `omarchy-agent-backend` is installed, the command runs through `omarchy agent backend exec`, so a task uses the backend the launcher does. The active Claude account's home (`omarchy-agent-account-home claude`) applies as it does to a launched session.

When Claude Code exits, `result.json` is written and a notification says the task is done (`agents.taskDone`) or didn't finish (`agents.taskFailed`), with the start of its answer; clicking it runs `omarchy agent task resume <id>`.

## Following tasks

- `list`: every task, newest first, with its state and name.
- `show [id]`: the folder, session, profile, prompt and answer.
- `log [id]`: the transcript as steps: `▸` what the agent said, `→` a tool it called, `←` what came back, `·` start and end.
- `stop <id>`: stops the unit and records `stopped`.
- `resume [id]`: opens the session (`omarchy agent --agent claude --session <session>`) where it ran, read from the transcript's first message, so a task that made a worktree carries on in it. In a terminal it opens inline; from the notification, in a new window. It is an ordinary session in the launcher's auto mode, so resuming a `--read-only` task lets it make changes. A task still running isn't resumed.
- `clean [days]`: forgets tasks finished more than 30 days (or `days`) ago.

## Tests

`test/shell.d/agent-task-test.sh` runs tasks through a stand-in `systemd-run` that starts the command from an empty environment with only what was passed, as the user manager does, and a stand-in `claude` that answers in stream-json. It checks that a task finds itself from the unit's environment, is listed `done` with its answer, steps and notification, runs in auto mode with nobody to ask and a resumable session; that `--read-only` leaves only reading tools; that a failure, a killed task and one whose folder is gone are listed `failed`; that `resume` opens the session where it ran, and not while the task runs; and that names and answers are cut between characters. On a real machine (Claude Code 2.1.333, the local backend on Ollama): a task ran as a unit and answered from a `Glob` call; a read-only task asked to write a file was refused under `dontAsk` and the file wasn't made; and the task's session resumed with what it had answered. With Claude Code 2.1.337 against a stand-in API that asked for them, `Bash`, `Write`, Omarchy's `run`, another MCP server's tool, a repository's hook and a slash command's shell line all ran under the allow list alone with a permissive `settings.json`, and none does with these flags.
