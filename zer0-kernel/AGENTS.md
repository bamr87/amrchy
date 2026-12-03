<!-- kit: sdlc v0.2.0 · AGENTS.md is the CANONICAL agent instructions file (decision D4, UPS-AGENT-07/08).
     Keep these six `##` headings (UPS-AGENT-07 checks they exist, in any order; add your own headings as needed). CLAUDE.md is a pointer to this file and carries no rules of its own. -->

# zer0-kernel

> zer0-kernel's direction is to become the ultimate open home for all things hobby operating-system kernels: data, tools, resources and transparency, with a freestanding C kernel taught from the boot sector up and reproducible under QEMU for everyone ([constitution](docs/constitution.md) §1).

## What this repo is

A hobby operating-system kernel in C, booted with Multiboot2 on QEMU. From the boot sector up: a freestanding C kernel that boots under QEMU, then grows memory management, interrupts, a scheduler and a tiny shell.

**Read [docs/constitution.md](docs/constitution.md) first.** "Done" for a change means: CI green, the feature catalog entry and PRD block updated in the same PR, and a human merged it.

## Stack & commands

```bash
make                  # in this directory
make -C zer0-kernel   # from the root of bamr87/amrchy
```

## Layout

This directory is a project inside [bamr87/amrchy](https://github.com/bamr87/amrchy); the paths below are relative to it.

- `docs/` — constitution, amendments, ADRs
- `features/features.yml` — the feature catalog (prefix `ZK-`)
- `PRD.md` — requirements (FRn/NFRn) and the phased roadmap
- `.github/` — the issue forms, PR template and SDLC declaration of the original repository; GitHub reads none of them from here. CI is `.github/workflows/zer0-kernel.yml` at the repository root.
- `.claude/agents/builder.md` — the incremental-builder role; its `evolve` lane (off) was not carried over, so run it in a local session
- everything else — the c, osdev skeleton

## Conventions

- **Backlog of record:** [bamr87/amrchy's GitHub Issues](https://github.com/bamr87/amrchy/issues) about the kernel. The original repository's three open issues (bamr87/zer0-kernel#7–#9, still readable there) were closed with a pointer here; refile one in amrchy, linking back, to pick it up. Pick up issues labelled `agent:ready`; never touch `agent:hold` or `human-review`.
- **Definition of Done:** the build in `.github/workflows/zer0-kernel.yml` at the repository root is green, the feature catalog entry and PRD block are updated in the same PR, and a human merged it.
- **Decisions:** ADRs in `docs/adr/NNNN-slug.md`, indexed in `docs/adr/README.md`. Add one for anything hard to reverse.
- **Commits:** Conventional Commits (`feat fix docs style refactor test chore perf ci build`). The PR title is the squash subject.
- **Branches:** `feature/`, `fix/`, `docs/`, `refactor/`, `test/` or `chore/` off `main`.
- **Changelog:** `CHANGELOG.md` is the original repository's, and no release tooling writes it here. Never edit it, or a version number, by hand.
- **Never:** push to `main` directly, commit lockfiles or secrets, suppress type errors, leave empty exception handlers, or edit generated files by hand.

## Fleet context

Until 2026-12-03 this kernel was its own fleet repository, bamr87/zer0-kernel. It moved into bamr87/amrchy with its full history (`git log` and `git blame` work here), and the original is archived ([amendment 0003](docs/amendments/0003-home-in-amrchy.md)). The hub's evolution loop, backlog fan-out and the `evolve` lane no longer reach it.

The fleet standards still describe how it is built: <https://github.com/bamr87/bamr87/tree/main/specs> (the Universal Project Standard).

## Standard deviations

none
<!-- Or one line per waived row, matching .github/sdlc.yml `deviations:`:
- UPS-WORK-07 waived until 2027-01-01: reason -->
