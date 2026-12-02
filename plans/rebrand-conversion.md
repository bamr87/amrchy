# Converting the tree to Amrchy

Decided 2026-12-02: the source on `main` is converted to Amrchy. The only `omarchy` left is a name upstream owns, each one matched by `[preserve]` in `default/brand.toml`, and `bin/rebrand --check` fails on any other. Nothing may break: an Amrchy machine still installs upstream's kernels, keyring, boot and platform packages from `pkgs.omarchy.org`.

This replaces the earlier rule that the source stays in upstream's naming and only builds are branded. It lands in three stages; stages 2 and 3 merge together, so the daily sync never runs against a half-converted tree.

## Stage 1: the keep-list and its checks (done)

- `[preserve]` covers every URL and git remote, upstream's domains and images, the `[omarchy]` pacman repository, the packages upstream builds in `omacom/omarchy-pkgs` with the commands and files named after them, `/usr/lib/omarchy/` (where platform packages put their lifecycle hooks), the keyring files, Omarchy Mac, and the `omarchy-<name>-theme` convention community repositories follow.
- `[packages] built_here` lists the four packages built from this tree (`omarchy`, `omarchy-settings`, `omarchy-dev`, `omarchy-settings-dev`); they take the brand.
- `bin/rebrand` renames files through `[preserve]` too, and every mode refuses a package name it would rewrite that is neither built here nor preserved.
- `bin/rebrand --against <omarchy-pkgs>` refuses to rewrite any name upstream's recipes define: package names, groups, provides, and the paths they install. `bin/upstream-sync check` runs it, so a sync that brings in a new upstream name fails until `[preserve]` covers it.
- `.upstream/` (the ledger of upstream's commit subjects) is never rewritten.

As of upstream `quattro@f0dc841c9`, a scratch conversion passes `--check` and `--against` (137 upstream-defined names): about 4,900 files rewritten and 1,180 renamed.

## Stage 2: sync through a rebranded mirror of upstream

Once `main` is converted, merging upstream as-is would conflict on nearly every line it touches. Instead, `bin/upstream-sync merge` first builds a rebranded mirror:

1. Keep a mirror branch (named in `default/upstream.toml`). Each sync adds one commit whose tree is `bin/rebrand --apply` run on upstream's new head, with two parents: the previous mirror commit and upstream's head. Upstream stays an ancestor of `main`, so `status`, `plan` and the ledger keep working unchanged.
2. Merge the mirror commit into the sync branch. The merge base is the previous mirror commit, so the diff is exactly upstream's new work in Amrchy's naming, and conflicts again mean only that this fork changed something.
3. `decline` reverts a change by rebranding its patch (`git diff <parent> <sha>` through the same rewrite) and applying it in reverse with `git apply -R --3way`.
4. Bootstrap: the conversion commit in stage 3 also merges the first mirror commit, built from the upstream head `main` already contains.

`test/shell.d/upstream-sync-test.sh` grows a case for the mirror merge and for a rebranded decline.

## Stage 3: the conversion

Run after the stage-1 PR and the open upstream sync have merged, so the conversion is based on the current `main`.

1. **Compatibility for names upstream's packages call into this tree.** These are this tree's own names, so they take the brand, but upstream's packages still use the old spelling. Ship them as aliases under the old names, generated from one list in `default/brand.toml` so the list is the only place they appear:
   - commands: `omarchy-boot-rebuild`, `omarchy-boot-switch`, `omarchy-boot-sync`, `omarchy-camera-tuning`, `omarchy-drive-password`, `omarchy-hibernation-setup`, `omarchy-hw-apple-silicon`, `omarchy-hw-platform`, `omarchy-install-browser`, `omarchy-install-hermes-cli`, `omarchy-install-openclaw-cli`, `omarchy-launch-screensaver`, `omarchy-lifecycle-dispatch`, `omarchy-powerprofiles-floor`, `omarchy-restart-trackpad`, `omarchy-restart-xcompose`, `omarchy-shell`, `omarchy-system-factory-reset`;
   - environment: `OMARCHY_PATH`, `OMARCHY_INSTALL_USER`, `OMARCHY_PROC_ROOT`, `OMARCHY_SYS_ROOT` and `OMARCHY_MKINITCPIO_CONF_DIR`, exported alongside their `AMRCHY_` names wherever this tree sets them for a hook;
   - theme backgrounds: `omarchy-themes-backgrounds`, `-intros` and `-loops` install into `/usr/share/omarchy/themes/<theme>/backgrounds/`, so background lookup reads there as well as under the Amrchy path.
   Re-derive this list from `omarchy-pkgs` just before the conversion; it changes with upstream.
2. **The icon font.** Menus and the shell name the glyph font by its family, `omarchy`, which lives inside `default/fonts/omarchy/omarchy.ttf`. Rename the family inside the font when the file is renamed (see `agents/skills/icon-font.md`), or every branded glyph goes blank.
3. **Convert.** `bin/rebrand --apply`, then `bin/rebrand --check` and `--against`. Commit renames so git records them as renames.
4. **Policy and docs.** Rewrite the Brand and Upstream sync sections of `AGENTS.md` and `agents/skills/upstream-sync.md` for the converted tree and the mirror; prose that names upstream Omarchy on purpose keeps the name through `[preserve]`.
5. **CI.** The Tests workflow boots upstream's Omarchy release image and copies this checkout in. Check that the converted suite runs on it, or move to an Amrchy image once one exists.

## Outside this repository

The four packages built from this tree become `amrchy`, `amrchy-settings`, `amrchy-dev` and `amrchy-settings-dev`. An Amrchy machine needs them published somewhere it can install from: recipes (a fork of the four in `omarchy-pkgs`), a build, a pacman repository, and a signing key. Until those exist, nothing installs the converted tree through pacman; that is the one piece of infrastructure the conversion itself requires.
