# The development VM

`bin/dev-vm` runs this checkout as a desktop you can watch: an installed Omarchy system boots in a VM on this machine, its screen is served over VNC, and the VM runs the worktree's code, which `bin/dev-vm watch` copies in on every save. It is a fork tool, for working on the shell and commands with the change in view rather than only in tests.

## What it needs

- Podman (or Docker) and read-write access to `/dev/kvm`. The VM runs in `ghcr.io/omacom/omarchy-ci-qemu`, the container the Tests workflow boots its VMs in; it brings QEMU and the OVMF firmware.
- An installed Omarchy disk image at `~/.local/share/dev-vm/base.qcow2` (`DEV_VM_DIR` moves the directory). The release VM images work: `https://nightly.omarchy.org/stable/latest.json` names the current stable one under `vm.url`, and `.../edge/latest.json` the nightly built from upstream's development branch, which is the closer match for this tree. The server limits each connection, so fetch the file in parallel ranges (`curl -r`) rather than in one stream. The images' account is `omarchy` with the password `omarchy`.

The image is never written: the VM's changes go to `disk.qcow2` on top of it, and its UEFI variables to `vars.fd`. Delete both to start over from the image.

## Commands

- `bin/dev-vm up` boots the VM through its own boot loader (UEFI, then whatever the disk boots), waits for the desktop session, and keeps it awake. The screen is on VNC at `localhost:5905`, behind the password `amrchy` (`DEV_VM_VNC_PASSWORD`), since macOS's Screen Sharing refuses a server without one. Both ports listen on localhost only.
- `bin/dev-vm sync` copies the worktree to `~/omarchy` in the VM, leaving out `.git` and what `.gitignore` ignores, and reloads what the changed files feed: the shell for `shell/`, Hyprland for its configuration, the menu for its definition, the shell's config for `config/omarchy/`. Commands under `bin/` run from the checkout each time and need nothing. Theme files are not re-applied on their own; run `bin/dev-vm ssh omarchy-theme-set <theme>`.
- `bin/dev-vm watch` syncs, then syncs again whenever a file under the worktree changes, once the burst of changes from a save has settled.
- `bin/dev-vm ssh` opens a shell in the VM's desktop session; `bin/dev-vm ssh <command>` runs one command there, so `hyprctl` and `omarchy-shell` reach the live desktop.
- `bin/dev-vm screenshot [file]` saves the screen as QEMU draws it, which includes the boot loader and login screens that no in-session tool can capture.
- `bin/dev-vm mcp` runs the checkout's `omarchy-mcp` in the VM's desktop session over stdio, so an agent working on this tree can see and drive the VM: `claude mcp add dev-vm -- bin/dev-vm mcp`. [`agent-mcp.md`](agent-mcp.md) describes the tools.
- `bin/dev-vm status` and `bin/dev-vm down`.

## How the VM runs the worktree

The first sync runs the checkout's `omarchy-dev-link ~/omarchy`, the command behind Omarchy's dev channel: it points `/etc/omarchy.conf` at the checkout and lets `sudo` find its commands, and the VM then reboots so Hyprland, the shell, and every command start from the checkout. That covers everything read through `$OMARCHY_PATH`: `bin/`, `default/`, `shell/`, `themes/`, `applications/`, `config/`. Files a package installs at fixed system paths (`/etc`, systemd units, udev rules) stay as the image has them; testing those needs a package built from the checkout.

The images ask for the account password on `sudo`. The VM is a throwaway for development, so `up` grants the account passwordless `sudo` on its first boot (`/etc/sudoers.d/zz-dev-vm`), which the unattended link and reboot need.

## Viewing it from another machine

The VNC port listens on this machine's localhost only. From a Mac connected through VS Code's Remote-SSH, forward port 5905 in the Ports view and open `vnc://localhost:5905`; without VS Code, `ssh -N -L 5905:localhost:5905 <this machine>` does the same.

## Auditing the desktop

`bin/dev-vm audit` (`test/ui-audit`) looks the desktop over the way a person would, with the VM's real pointer and keyboard: it opens every default app tiled and floating and closes it from its titlebar's close button, and opens every shell surface with its hotkey or command, checking that it appears and leaves on Escape, and on a click outside it for menus and panels. The shell surfaces are seen twice, in the current theme and in a light one. Every step leaves a screenshot. Results go to `results.tap` and `report.md` under `~/.local/share/dev-vm/audits/<time>/`, with `audits/latest` pointing at the newest; `code ~/.local/share/dev-vm/audits/latest/report.md` opens the report beside the screenshots. `--only <regex>` reruns the steps whose names match (`app-folio`, `surface-panel-`), and `--themes "<dark>,<light>"` picks the themes.

Each app is put in the state under test the way a user does it, with Super + T's toggle, since some open floating by a rule of their own, and is then closed by a click on its titlebar's close button, or on the close button it draws itself when it has no titlebar. Three kinds are reported for review rather than clicked: an app a rule opens full screen (Moonlight, RetroArch) has no window chrome by design; the Chromium browsers draw their own header; and an app whose launcher opens an overlay rather than a window (Omasnap's capture) is held to leaving on Escape. The power panel is skipped on a machine without a battery, where the bar does not show it.

The right and middle buttons, and the wheel, are checked against what the manual promises for them: each bar widget's right, middle, and scroll actions (`manual/05-the-top-bar.md`), the dock's and app grid's menus and middle-click (`manual/04-navigation.md`), dismissing a notification (`manual/10-notices.md`), the background's right double-click, and a desktop icon's menu. Widgets are found through the shell's own geometry (`omarchy-shell shell debugBarGeometry`, `omarchy-shell omarchy.dock debugGeometry`, `omarchy-shell omarchy.desktop-icons debugGeometry`) and text on screen through OCR (`test/ui-audit-ocr`, in the VM), so a check clicks what a person would see. Each menu opened is also held to leaving on Escape and on a click away. A problem known and left to upstream is listed as TAP's `# TODO`, so it shows on every run without failing it. The audit puts back what its clicks change, the clock's format and the volume.

The checks cover what a script can see. The screenshots are for the rest; each one is held to the same list:

- **Every window can be closed with the pointer.** Every window has a titlebar with minimize, maximize, tile, and close buttons, tiled or floating, unless it draws its own frame with its own close button (Chromium browsers). The manual says so in `manual/04-navigation.md`.
- **Every overlay can be left without the keyboard.** A menu or panel closes on Escape and on a click outside it, and nothing stays on screen once it is gone.
- **Text fits.** No label is clipped, overlaps another, or runs out of its box; long names elide with an ellipsis.
- **Every glyph draws.** No empty boxes or question marks where an icon belongs; the `omarchy` icon font and the Nerd Font glyphs render.
- **Colors follow the theme.** In the light theme as in the dark one, every surface takes the theme's colors: no dark panel left on a light theme, no text the same color as its background.
- **What is clickable looks clickable.** Buttons and rows show a hover state and a pointer cursor; nothing that acts on a click is indistinguishable from plain text.
- **The manual holds.** What the screenshot shows matches what the manual says about that surface.

The loop: run the audit, read `results.tap` and the screenshots against the list, fix what fails while `bin/dev-vm watch` puts each change in the VM, and rerun the failing steps with `--only` until they pass. Then run the whole audit once more, since a fix in shared code can move something else.
