# Amrchy feature roadmap

Decided 2026-12-03: Amrchy is a feature-rich desktop. Where upstream Omarchy stays minimal and keyboard-first, Amrchy adds the standard desktop features people expect from other Linux distributions (GNOME, KDE Plasma, Cinnamon, COSMIC), by absorbing existing packages, plugins and extensions where they exist and building shell plugins where they don't. The OS keeps evolving: this file is the queue, and the loop below works through it.

## How a feature lands

Every feature follows the same rules, so the fork keeps syncing with upstream and keeps working:

- **Absorb before building.** Prefer an Arch package, an existing app, or a third-party shell plugin, wired into the menu, the bar and the manual, over new code. Build a shell plugin only for what has no good existing piece.
- **Fork-owned and separable.** New code lives in its own files (`shell/plugins/<feature>/`, `bin/omarchy-<feature>`, `default/hypr/toggles/<feature>.lua`), listed under `fork_owned` in `default/upstream.toml`. An edit to an upstream file is kept to the smallest hook and marked `amrchy:` in a comment, so an upstream sync can see it.
- **On by default, with a way out.** A feature that changes how the desktop behaves ships with a toggle or a menu row to turn it off (as the titlebars on every window have).
- **Documented.** A user-facing feature gets its sentence or section in `manual/`, in the chapter where a user would look.
- **Tested and audited.** Logic gets a test in `test/shell.d/`; anything visible or clickable gets checks in `test/ui-audit` (opens, closes on Escape and a click away, does what its menu says, reads in a light and a dark theme). A feature is not done until the audit covers it.

## The loop

1. **Sync** — `bin/upstream-sync` brings upstream in, daily, as a pull request (see `agents/skills/upstream-sync.md`).
2. **Pick** — take the first item marked _next_ below.
3. **Build** — on a branch, in the dev VM with `bin/dev-vm watch`, so every save shows on the desktop (`docs/dev-vm.md`).
4. **Check** — the area's tests, then `bin/dev-vm audit`; fix and rerun until clean.
5. **Ship** — one pull request per feature, with the audit's report; a person merges.
6. **Feed back** — anything the audit turns up becomes an issue and a row below, an upstream bug labelled `upstream`.

## Queue

Each row is an issue on GitHub; the pinned issue [#37](https://github.com/bamr87/amrchy/issues/37) tracks them by milestone (Next, Later, Agents, Rebrand to Amrchy), and a _done_ row links the pull request that built it. Status: _done_, _next_ (the next to build, in order), _later_, _decide_ (needs a call first, labelled `needs-decision`).

| Feature | What other desktops have | Amrchy today | Approach | Status | Issue |
| --- | --- | --- | --- | --- | --- |
| Titlebars on every window | Close, minimize, maximize on every window | Done, with an opt-out toggle | Upstream's titlebar plugin, unrestricted | _done_ | [#11](https://github.com/bamr87/amrchy/pull/11) |
| Desktop icons | App icons on the desktop, with a right-click menu | Done: `omarchy desktop`, open / remove menu | Shell plugin | _done_ | [#10](https://github.com/bamr87/amrchy/pull/10) |
| Floated windows in view | A window floated stays on screen | Done: Super + T places it | `o.toggle_floating` | _done_ | [#11](https://github.com/bamr87/amrchy/pull/11) |
| Menus fit their labels | Menus as wide as their longest entry | Done | `Menu.qml` | _done_ | [#12](https://github.com/bamr87/amrchy/pull/12) |
| Desktop right-click menu | Change background, display settings, open terminal, desktop icons | Right double-click opens the theme picker | Shell plugin on the background | _next_ | [#15](https://github.com/bamr87/amrchy/issues/15) |
| Window switcher | Alt + Tab with window previews | Alt + Tab cycles focus with no preview | Shell overlay with Quickshell screencopy | _next_ | [#16](https://github.com/bamr87/amrchy/issues/16) |
| Accessibility | Screen reader, zoom, high contrast, on-screen keyboard | None | Absorb Orca, Hyprland's cursor zoom, a high-contrast theme, wvkbd; a menu section and toggles | _next_ | [#17](https://github.com/bamr87/amrchy/issues/17) |
| Plugin catalog | Browse and install extensions (GNOME Extensions, KDE Store) | Plugins are added by hand from a git URL | A curated catalog of shell plugins, browsable from the menu, installed with `omarchy plugin add` | _next_ | [#18](https://github.com/bamr87/amrchy/issues/18) |
| UI audit in CI | — | The audit runs by hand on a machine with KVM | A workflow job on the VM image, uploading the report | _next_ | [#20](https://github.com/bamr87/amrchy/issues/20) |
| Software center | Graphical app store with Flathub | Install menu (pacman/AUR/web apps) | Absorb Flatpak + Flathub and a store app (GNOME Software or Bazaar), beside the Install menu | _decide_ | [#30](https://github.com/bamr87/amrchy/issues/30) |
| Settings window | One window with every setting | Menu, bar panels and commands | Gather the panels into one settings window | _decide_ | [#31](https://github.com/bamr87/amrchy/issues/31) |
| Overview | All windows and workspaces at a glance | None | Shell overlay of workspaces with window previews | _later_ | [#21](https://github.com/bamr87/amrchy/issues/21) |
| Quick settings | One panel of toggles (Wi-Fi, Bluetooth, Do Not Disturb, night light) | Separate panels and indicators | Shell panel reusing the existing toggles | _later_ | [#22](https://github.com/bamr87/amrchy/issues/22) |
| Hot corners | Pointer in a corner opens the overview or menu | None | Hyprland hot corners, configurable | _later_ | [#23](https://github.com/bamr87/amrchy/issues/23) |
| Phone integration | KDE Connect / GSConnect | None | Absorb KDE Connect, with a bar widget | _later_ | [#24](https://github.com/bamr87/amrchy/issues/24) |
| File search | Launcher finds files as well as apps | Apps and menu entries | A file provider for the menu (plocate or localsearch) | _later_ | [#25](https://github.com/bamr87/amrchy/issues/25) |
| Backups | Scheduled file backups (Déjà Dup) | System snapshots only | Absorb Déjà Dup or restic with a setup flow | _later_ | [#26](https://github.com/bamr87/amrchy/issues/26) |
| Online accounts | Calendar, contacts and mail accounts | None | Absorb GNOME Online Accounts | _later_ | [#27](https://github.com/bamr87/amrchy/issues/27) |
| Browser window buttons | Every window closes with the pointer | Chromium has no window buttons (Omarchy's empty GTK button layout) | Chromium's system title bar, which gets the titlebar | _decide_ | [#32](https://github.com/bamr87/amrchy/issues/32) |
| Panels over notifications | — | A bar panel cuts a notification card in half | Notifications move below an open panel | _next_ | [#19](https://github.com/bamr87/amrchy/issues/19) |
| Tray chevron | — | The chevron runs from the pointer as the tray opens | Keep it under the pointer | _later_ | [#28](https://github.com/bamr87/amrchy/issues/28) |
| Dock menus and Escape | Every menu closes on Escape | The dock's menus ignore Escape | Give the dock the keyboard on demand, so Escape closes its menus | _later_ | [#29](https://github.com/bamr87/amrchy/issues/29) |
| Agent tools over MCP | — | Done: `omarchy-mcp`, registered with Claude Code and Codex | Fork-owned MCP server ([plans/agent-os.md](agent-os.md)) | _done_ | [#43](https://github.com/bamr87/amrchy/issues/43) |
| Claude Code on a local model | — | Local models open in pi only, on 64 GB+ machines | `omarchy agent backend`, Ollama first | _next_ | [#44](https://github.com/bamr87/amrchy/issues/44) |
| Background agent tasks | — | Agents run only in a terminal someone watches | `omarchy agent task`, transient systemd units | _next_ | [#45](https://github.com/bamr87/amrchy/issues/45) |
| Agent caretaker | — | Crash hand-off only | Collector, then a read-only task when something needs a look | _decide_ | [#46](https://github.com/bamr87/amrchy/issues/46) |
| Agent dev loop | — | The roadmap loop is run by hand | `agent:ready` issue to worktree task to pull request | _later_ | [#47](https://github.com/bamr87/amrchy/issues/47) |

Known upstream bugs the audit found are labelled `upstream`; reporting them to Omarchy is [#33](https://github.com/bamr87/amrchy/issues/33). When upstream fixes one, the fork's fix is dropped.
