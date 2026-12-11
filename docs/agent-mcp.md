# Omarchy's tools for agents (MCP)

`bin/omarchy-mcp` is a [Model Context Protocol](https://modelcontextprotocol.io) server that hands a coding agent this machine as tools. Upstream Omarchy gives agents skills (how to do things) and a terminal (a way to do them); this gives them a structured interface to the running desktop: its state, every Omarchy command with its help, the journal, Hyprland, the shell, the screen and notifications, with the ones that change something left for the harness to ask about and logged. It is the first piece of Amrchy's agent integration; [`plans/agent-os.md`](../plans/agent-os.md) is the whole plan.

## The server

A harness starts `omarchy-mcp` and speaks JSON-RPC 2.0 to it on standard input and output, one message per line (MCP's stdio transport). It is Python with the standard library only, so it needs nothing installed beyond what every Omarchy machine has. It answers `initialize` (protocol versions `2025-11-25`, `2025-06-18`, `2025-03-26` and `2024-11-05`; a client asking for another gets the newest), `ping`, `tools/list` and `tools/call`, and honours `notifications/cancelled` by stopping the call's command. Every request after `initialize` runs on a thread of its own, so a long command never holds up a ping or its own cancellation. Its `instructions` tell the agent what the tools are and the rules that matter (never edit `$OMARCHY_PATH`; a password needs `in_terminal`).

Commands run as argument lists, never through a shell, with no terminal and standard input closed, in a process group of their own that a timeout, a cancellation or the harness leaving (closed input, SIGINT, SIGTERM or SIGHUP) stops whole: SIGTERM first, SIGKILL two seconds later for whatever is left. A call cancelled before its command starts never starts it. An Omarchy command is the one under `$OMARCHY_PATH/bin`, so the server drives the tree the session runs (a package or a `omarchy dev link` checkout). A harness started outside the desktop session (over SSH, from a systemd unit) still reaches it: the server finds Hyprland's instance and the Wayland display in `$XDG_RUNTIME_DIR` when they aren't in its environment. Output is clipped to 40,000 characters, keeping the start and most of the end.

| Tool | Reads or acts | What it does |
|---|---|---|
| `status` | reads | Version, channel, branch, theme and default agent; host, kernel, platform, load and power profile; memory, disks and batteries; failed system and user units; monitors, the active window and whether the shell answers. `check_updates` adds `omarchy-update-available` (slow, uses the network) |
| `commands` | reads | Searches `omarchy commands --json --all` by words in a route, summary or arguments, and by group |
| `command_help` | reads | `omarchy <route> --help`, which the router answers without running the command |
| `journal` | reads | `journalctl` for a unit, the user's journal, a priority, a time range, a pattern, a boot or the kernel; every value is bound to its option (`--since=…`), so none can become another option |
| `diagnostics` | reads | `omarchy-debug --no-sudo --print` |
| `hyprland` | reads | `hyprctl -j` for monitors, workspaces, the active workspace or window, clients, devices, binds, layers, the version, the cursor, or one option |
| `screenshot` | reads, logged | `grim` of every monitor, the focused one, the active window or a monitor by name, kept under `~/.cache/omarchy/mcp` (the last 20), answered as a JPEG preview of at most 1568 pixels a side beside the full file's path |
| `notify` | acts, logged | `omarchy-notification-send`, under the app name `omarchy-agent` with the robot glyph |
| `run` | acts, logged | One Omarchy command by route (`omarchy theme set`, `theme set` or `omarchy-theme-set`) with its arguments, answering its exit code and output; an unknown route is refused with the nearest ones. `in_terminal` opens it in a floating terminal on the user's screen instead, for a password or a prompt, and returns at once |
| `hyprland_dispatch` | acts, logged | `hyprctl dispatch <expression>`, where the expression is a Lua dispatcher (`hl.dsp.focus({ workspace = "2" })`). Hyprland evaluates it as Lua, so only one call of a listed dispatcher passes, with that dispatcher's fields and plain strings, numbers and booleans as values. The list (`DISPATCHERS`) moves, sizes, shows and closes windows and workspaces. Dispatchers that run commands (`exec_cmd`, `exec_raw`), press keys (`send_shortcut`, `send_key_state`, `pass`, `global`), kill a process or end the session are refused, and so is any nested call, name or operator |
| `shell_ipc` | acts, logged | `omarchy-shell <target> <method> [args]` |

Read tools carry MCP's `readOnlyHint`, so a harness that honours it can allow them in its read-only modes. There is no tool for files or for a shell, but `run` is as strong as one: some Omarchy commands take a command line (`omarchy launch floating terminal with presentation`) or a program to start (`omarchy notification send --exec`). Always-allowing `run` in a harness grants a shell. `shell_ipc` is narrower, but it changes the shell's settings and can empty a file it is given the path of.

## The audit log

Every call of a tool marked logged, refused or not, is appended to `~/.local/state/omarchy/mcp/audit.jsonl` (mode 0600) twice. The line written before it runs has the time, the client's name from `initialize`, an id for the call, the tool and its arguments, so a command that logs the session out is still there. The line written after adds `result` (exit code, a refusal's reason, an unexpected error, a screenshot's path) and `ms`. The log moves to `audit.jsonl.1` past 1 MB. `omarchy agent mcp log [lines]` prints each action once, and says when no end was logged. Reading tools aren't logged.

## Registering it

`bin/omarchy-agent-mcp` (`omarchy agent mcp`) registers the server with the harnesses that start MCP servers for every session, through their own CLIs:

- Claude Code: `claude mcp add --scope user omarchy -- omarchy-mcp`, so every account and project has it, and `status`, `commands`, `command_help`, `hyprland` and `notify` appended to `permissions.allow` in `${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json`, after the user's own rules and leaving every other setting as it was. Of these, `status` and `hyprland` show the titles of open windows (a document's name, a page, a mail's subject), and `notify` puts a notification on the screen. `journal`, `diagnostics` and `screenshot` aren't allowed outright, since what they show is more private, and neither is anything else that acts. What happens to a tool that isn't allowed is the harness's permission mode: the default one asks, and `auto`, which `omarchy agent` starts Claude Code in, decides without asking. A settings file that can't be read as settings is never rewritten; the command says so, carries on with Codex and ends with an error. A linked settings.json stays a link: the file it points to is changed, and keeps its mode.
- Codex: `codex mcp add omarchy -- omarchy-mcp`.

`remove` takes both back out, and sets the `agent-mcp-off` toggle flag. Choosing Claude Code or Codex as the default agent (`omarchy-default-agent`) runs `add --quiet` for it in the background, which does nothing while that flag is set; `add` by hand clears it. That call, marked `amrchy:`, is the fork's only edit to an upstream file for this. Installing an agent doesn't register it: upstream holds that nothing runs a newly installed CLI before its first sign-in, which sets up its account homes (`agent-account-test.sh`). `migrations/1796317804.sh` runs `add --quiet` once on machines that already have Claude Code or Codex.

Other harnesses can start it by hand: it's a stdio server whose command is `omarchy-mcp`.

## The dev VM

`bin/dev-vm mcp` runs the checkout's server in the [dev VM](dev-vm.md)'s desktop session, its stdio carried over ssh, so an agent working on this tree reads and drives the desktop the code runs on:

```bash
claude mcp add dev-vm -- bin/dev-vm mcp
```

## Tests

`test/shell.d/agent-mcp-test.sh` holds the server to the protocol (version agreement, errors, notifications), to running only catalog commands with arguments that stay arguments, to handing Hyprland only dispatchers that can't run anything, to logging what acts (before it runs, and how it ended) and not what reads, to stopping a command and everything it started at its timeout, its cancellation or the server's end, and to never starting one cancelled first; and `omarchy agent mcp` to registering once, editing only its own permission rules, remembering it was turned off, keeping a linked settings file linked, and leaving unreadable settings alone while carrying on with the other agents. The tools that need a live session (Hyprland, the shell, the screen, notifications, `in_terminal`) are checked in the dev VM through `bin/dev-vm mcp`.
