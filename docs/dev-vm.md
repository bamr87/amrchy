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
- `bin/dev-vm status` and `bin/dev-vm down`.

## How the VM runs the worktree

The first sync runs the checkout's `omarchy-dev-link ~/omarchy`, the command behind Omarchy's dev channel: it points `/etc/omarchy.conf` at the checkout and lets `sudo` find its commands, and the VM then reboots so Hyprland, the shell, and every command start from the checkout. That covers everything read through `$OMARCHY_PATH`: `bin/`, `default/`, `shell/`, `themes/`, `applications/`, `config/`. Files a package installs at fixed system paths (`/etc`, systemd units, udev rules) stay as the image has them; testing those needs a package built from the checkout.

The images ask for the account password on `sudo`. The VM is a throwaway for development, so `up` grants the account passwordless `sudo` on its first boot (`/etc/sudoers.d/zz-dev-vm`), which the unattended link and reboot need.

## Viewing it from another machine

The VNC port listens on this machine's localhost only. From a Mac connected through VS Code's Remote-SSH, forward port 5905 in the Ports view and open `vnc://localhost:5905`; without VS Code, `ssh -N -L 5905:localhost:5905 <this machine>` does the same.
