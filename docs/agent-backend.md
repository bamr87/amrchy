# Claude Code on a local model

`bin/omarchy-agent-backend` (`omarchy agent backend`) decides where Claude Code's requests go: the user's Claude subscription, as upstream always does, or a model running on this machine. Upstream's local models open in pi and need 64 GB or more; this puts Claude Code itself on any local server that speaks Anthropic's Messages API, starting with Ollama on an ordinary machine. It is part 2 of [`plans/agent-os.md`](../plans/agent-os.md).

## The choice

`~/.config/omarchy/agents/claude-backend.json` holds it: `{mode, url, model, context, keyFile?}`. No file means the subscription; `omarchy agent backend cloud` removes it. It is written to a temporary file and moved into place, so it is never half there. A file that can't be read, or that names no mode, URL or model, may have said `local`, so it starts nothing: the launch fails and says so on the desktop (`agents.backendBroken`) until a backend is chosen again.

- `local`: Claude Code always uses the model. When nothing answers at its URL, a launch fails and says so on the desktop (`agents.backendDown`); it never falls back to the subscription, since local was chosen to keep the work on the machine.
- `auto`: the model while its server answers, the subscription when it doesn't, decided at each launch with a 2-second check of the URL.

`local` and `auto` set the choice up before saving it. On Ollama (detected by `/api/version`) the model must exist and list the `tools` capability. Its window is read from the Modelfile's `num_ctx`: Ollama runs a model in a small window unless that says otherwise, so a model without `num_ctx`, or with less than `--context` (default 32768, capped at the model's trained length, refused under 16K), gets a sibling `<name>-claude` made with `/api/create` from the same weights with `num_ctx` set. Any server gets the same final check Claude Code's first turn would make: a one-token `POST /v1/messages` with the model, which must answer an Anthropic `message`. A server that isn't Ollama needs `--model`, and `--key-file` when it wants a bearer key (sent as `ANTHROPIC_AUTH_TOKEN`, which Claude Code puts in `Authorization: Bearer`). The key is never in a command's arguments, which other users can read.

## The launch

`omarchy agent backend exec <command...>` runs a command that starts Claude Code with the backend's environment, and `omarchy-agent`'s Claude line runs through it once a backend file exists (one line marked `amrchy:`), so the hotkey, the menu, `omarchy agent prompt`, crash hand-offs and anything else that launches through it follow the choice. With no file, the launch is upstream's, unchanged. For the local model it sets:

| Variable | Value | Why |
|---|---|---|
| `CLAUDE_CONFIG_DIR` | `~/.local/state/omarchy/agents/claude-local` | A home of its own: the user's plugins, hooks and MCP servers would fill a small window. It links `~/.claude/themes` and takes the Omarchy theme setting, so it looks like the user's Claude |
| `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN` | the URL; the key, or `local` | Where requests go; Ollama ignores the token, others check it |
| `ANTHROPIC_MODEL`, `ANTHROPIC_DEFAULT_{FABLE,OPUS,SONNET,HAIKU}_MODEL`, `CLAUDE_CODE_SUBAGENT_MODEL` | the model | Claude Code's background calls (titles, summaries) and subagents ask for Claude's smaller models by name, which the local server doesn't have |
| `CLAUDE_CODE_MAX_CONTEXT_TOKENS` | the window | So auto-compaction fires before the window overflows |
| `CLAUDE_CODE_MAX_OUTPUT_TOKENS` | a quarter of the window, at most 8192 | An unknown model gets a 32K output reserve, which leaves a 32K window nothing: sessions end in "Autocompact is thrashing" |
| `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` | `1` | Claude Code's telemetry and update checks stay off |
| `NO_PROXY`, `no_proxy` | the user's, plus the URL's host | Claude Code sends even a loopback request through `HTTP_PROXY`, which would see every prompt |

Every other variable named `ANTHROPIC_*`, `CLAUDE_CODE_USE_*`, `CLAUDE_CODE_OAUTH_*` or `CLAUDE_CODE_API_*` is removed first. Claude Code takes its provider and credentials from those, so an inherited `CLAUDE_CODE_USE_BEDROCK` would send a local session to the cloud, and `ANTHROPIC_API_KEY` or `ANTHROPIC_CUSTOM_HEADERS` would hand a cloud key to the local server. A repository's `.claude/settings.json` can set the same variables over the environment's, so `claude` is also given `--settings` with the URL, `NO_PROXY` and the known provider switches turned off, which come after the repository's. Managed settings still win over all of it.

The home of its own also leaves out the user's permission rules, hooks and skills, while the launcher still starts Claude Code in auto mode. Sessions stay in the home they began in, so one started on the local model can't be resumed on the subscription, or the other way round, and a session armed with `omarchy agent resume set` from a local one opens in the local home even after `cloud`.

Claude Code prints `[claude-code:unrecognized_model]` once for a model it doesn't know; it's harmless.

## What a local model is for

Measured here with Ollama 0.40 and Claude Code 2.1.333: an 8B model (qwen3) answers a turn in about 10 seconds and uses MCP tools it is given, but reaches for Bash over a purpose-built tool when it has both. It suits narrow, private work (triage, summaries, small edits); the subscription suits the open-ended kind. `auto` lets a machine use the model when it's running and the subscription when it isn't.

## Tests

`test/shell.d/agent-backend-test.sh` runs the real launcher with a stand-in `claude` that reports where it was pointed: unchanged with no choice; every model variable, its own home, no API key, cloud provider or proxy on a local backend; the subscription on `auto` while nothing answers; nothing started on `local` while nothing answers, with a notification; the output cap following the window; settings that can't be read starting nothing; and setting up asking for a model, writing the choice whole and keeping the key out of the process list. Setting up against a real Ollama (deriving a window, refusing a model that can't call tools, the Messages API check) was verified by hand, as was a real Claude Code turn through `exec`.
