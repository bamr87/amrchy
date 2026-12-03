<!-- kit: governance v0.1.1 -->
# 0003 — A new home in bamr87/amrchy

- **Status:** proposed
- **Date:** 2026-12-03
- **Proposed by:** Claude Code (agent), at the maintainer's request
- **Ratified by:**
- **Affects:** constitution §2, §5, §7; PRD NFR1; feature ZK-007
- **Supersedes:** none
- **Related:** bamr87/bamr87 `docs/CONSOLIDATION.md` (the consolidation recipe); bamr87/bamr87 constitution § 22 (repository cap and consolidation)

## Context

The maintainer asked for bamr87/zer0-kernel to be absorbed into bamr87/amrchy and then archived. The kernel now lives in amrchy under `zer0-kernel/`, with its full history: `git filter-repo --to-subdirectory-filter zer0-kernel`, merged with `--allow-unrelated-histories`. A nested `.github/workflows/` never runs, so the repository's CI, `@claude` handler, conformance, prose gate, PR review and `evolve` lane (off) stop at the move. Its one bespoke job, the `make` build, moves to `.github/workflows/zer0-kernel.yml` at amrchy's root. The constitution still names `.github/workflows/ci.yml`, the fleet standard gate, the `EVOLVE_ENABLED` switch and release-please, none of which exists for the kernel any more.

## Amendment

In §2, replace the CI and autonomous-lane invariants with:

- CI (`.github/workflows/zer0-kernel.yml` at the root of bamr87/amrchy) is green before merge.
- Autonomous lanes stay off until the maintainer turns them on.

In §5, replace the `CHANGELOG.md` row with:

| `CHANGELOG.md` | What shipped before the move to bamr87/amrchy | The original repository | Frozen at the move; never hand-edit |

In §7, replace "plus the shared fleet gate `bamr87/bamr87/.github/workflows/standard-ci.yml@v2`" with:

run in this directory, and by `.github/workflows/zer0-kernel.yml` at the root of bamr87/amrchy on every pull request and push that touches it.

## Consequences

The kernel's gate is its own build, run only when `zer0-kernel/` or its workflow changes. The fleet-wide checks the standard gate ran (conformance, the one-paragraph-per-line prose check) no longer run on it. No autonomous lane reaches the kernel until one is added at amrchy's root and switched on. In the same PR, PRD NFR1 names the new workflow, feature ZK-007 becomes the kernel build gate linked to it, and README.md, AGENTS.md and docs/README.md point at amrchy's issues and root workflow. The original repository's three open issues (bamr87/zer0-kernel#7–#9) were closed with a pointer to this home, and the repository was archived on 2026-12-03. Merging this PR ratifies amendment 0003. Until then the record stays `Status: proposed`.
