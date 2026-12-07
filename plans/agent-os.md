# Agents that run the desktop

Decided 2026-12-03: Amrchy embeds Claude Code, with an optional local model, as a full interface to the whole system, for continuous development, maintenance, management and orchestration. An agent should be able to see the machine's state, use every Omarchy command, read its logs, look at and drive the desktop, run work in the background, and tell the person what it found, all inside limits the person can see and change. This file is the plan; each piece is a row in the [roadmap](amrchy-roadmap.md) and an issue in the _Agents_ milestone.

## What upstream already gives

Upstream Omarchy is agent-first already, and Amrchy builds on that rather than beside it:

- **Launching**: `omarchy agent` opens the default agent (any of 23 harnesses) in its no-approval mode, with a prompt, a session or `--continue`; a hotkey, the menu and the agents panel start it.
- **Accounts and usage**: several subscriptions per provider, switching, and the agents panel's limits and token counts for every provider.
- **Knowledge**: the omarchy skills (customising the system, making themes, plugins, apps and games, contributing, diagnosing a crash), linked into every harness, and one `~/.agents/AGENTS.md` for personal rules.
- **Hand-offs**: a crash's core dump goes to the default agent with the omarchy-diagnose-crash skill; _Make something_ hands starter prompts over.
- **Local models**: `omarchy models` runs curated open models (`omarchy-local-ai`, OpenAI-compatible, on machines with 64 to 128 GB) and opens them in pi.
- **In flight**: upstream draft [#20757](https://github.com/omacom/omarchy/pull/20757) adds lifecycle hooks to every harness, an Active Agents panel (needs you, working, done) with click-to-focus, and a sleep inhibitor while an agent works. Amrchy takes it when it lands instead of building its own.

What none of it gives is a structured way for an agent to work the running system, a local model for Claude Code on an ordinary machine, or agent work that runs without a person at a terminal. Those are the four pieces below.

## 1. Interface: Omarchy's tools over MCP (_done_)

`omarchy-mcp` serves the desktop to any MCP harness as tools: `status`, `commands`, `command_help`, `journal`, `diagnostics`, `hyprland` and `screenshot` look; `run` (any Omarchy command), `hyprland_dispatch`, `shell_ipc` and `notify` act. Looking is allowed outright except at logs, diagnostics and the screen; acting, other than a notification, goes through the harness's own permission mode, and every action lands in an audit log (`omarchy agent mcp log`). A password always goes through a terminal on the user's screen (`in_terminal`). `omarchy agent mcp` registers it with Claude Code and Codex, and choosing either as the default agent does so on its own, until the user takes it away. [`docs/agent-mcp.md`](../docs/agent-mcp.md) is the reference. `bin/dev-vm mcp` serves the dev VM's desktop the same way, so an agent working on this tree can see the change it made.

Verified: Claude Code 2.1.333 connects to it and calls it, with a cloud model and with a local 8B model through Ollama; in the dev VM every tool works against a live Hyprland session.

## 2. Models: Claude Code on a local model

`omarchy agent backend [cloud|local|auto]` decides where Claude Code's requests go: the user's subscription (the default), a model on this machine, or the local model when it answers and the subscription when it doesn't. The local server must speak Anthropic's Messages API: Ollama does natively (verified with 0.40), so it is the first backend; `omarchy-local-ai`'s llama.cpp runtimes are the next, once a probe of `/v1/messages` passes. The launcher's Claude line gets one `amrchy:` hook so the hotkey, the menu, crash hand-offs and background tasks all follow the choice.

What a local model needs from Claude Code, learned running one here: its own config directory, so the user's plugins, hooks and MCP servers don't fill a 32K context; the context and output caps set to the model's window (`CLAUDE_CODE_MAX_CONTEXT_TOKENS`, and an output cap of 8K, without which a 32K window thrashes on auto-compaction); the background and subagent models pointed at the same model; and an Ollama model created with a large enough `num_ctx`, since Ollama's default window is too small for Claude Code's system prompt. A small model reaches for Bash over a purpose-built tool, so the local backend suits narrow, private, cheap work (triage, summaries), and the subscription the open-ended kind.

## 3. Orchestration: background agent tasks

`omarchy agent task run [--local] [--read-only] [--dir <path>] [--worktree] "<prompt>"` runs a headless agent as a transient systemd user unit, so it survives the terminal, can run beside others, and is stopped like any service. Each task keeps its prompt, its transcript (`--output-format stream-json`) and its result under `~/.local/state/omarchy/agent-tasks/<id>/`. When it finishes, a notification says what came of it; clicking opens the session interactively (`claude --resume`) in the task's directory, where the person can take over. `list`, `show`, `stop` and `resume` manage them. Permissions are a profile, never a prompt nobody will answer: `--read-only` is `dontAsk` with an allow list of reading tools, the default is the launcher's `auto`, and a repository task with `--worktree` works on a branch of its own.

## 4. Continuous: the caretaker and the dev loop

**Caretaker** (opt-in at first): a collector, plain shell with no model, looks for what needs a look (failed units, errors in the journal since its last run, a disk filling, a crash, an update that left something broken), on a daily timer and from the `post-update` and `post-boot` hooks. Only when it finds something does it start a read-only task, on the local model when one is set up so nothing leaves the machine, asking for a short triage. The person gets a notification with the finding; clicking it opens the task's session, where "fix it" is one sentence away.

**Dev loop**: the same task runner pointed at this repository. An issue labelled `agent:ready` becomes a worktree task that follows `AGENTS.md`, checks visual changes in the dev VM through `bin/dev-vm mcp`, runs the area's tests and opens a pull request; a person reviews and merges. This is the [roadmap's loop](amrchy-roadmap.md#the-loop) with the build and check steps done by an agent.

## Limits that hold throughout

- **Acting asks, looking doesn't**, unless what is looked at can be private (logs, diagnostics, the screen). The harness's own permission system is the gate; Amrchy only sets which tools are allowed, and says so.
- **Everything an agent changes is written down**: the MCP audit log, each task's transcript.
- **A password is typed by the person**, in a terminal on their screen.
- **Each piece turns off**: `omarchy agent mcp remove`, `omarchy agent backend cloud`, the caretaker's toggle.
- **Private by default where it can be**: the caretaker prefers the local model, and nothing is sent anywhere a person didn't set up.
- **Fork-owned**: new files are listed in `default/upstream.toml`; an edit to an upstream file is one line marked `amrchy:`.

## Order

| Piece | Status | Issue |
| --- | --- | --- |
| Omarchy's tools over MCP | _done_ | [#43](https://github.com/bamr87/amrchy/issues/43) |
| Claude Code on a local model | _next_ | [#44](https://github.com/bamr87/amrchy/issues/44) |
| Background agent tasks | _next_ | [#45](https://github.com/bamr87/amrchy/issues/45) |
| Caretaker | _decide_: on by default, or opt-in | [#46](https://github.com/bamr87/amrchy/issues/46) |
| Dev loop | _later_, after tasks | [#47](https://github.com/bamr87/amrchy/issues/47) |
| Upstream's Active Agents panel | when #20757 merges | [#48](https://github.com/bamr87/amrchy/issues/48) |
