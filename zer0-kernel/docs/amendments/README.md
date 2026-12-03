<!-- kit: governance v0.1.1 -->
# Amendments — zer0-kernel

> The append-only log of changes to [the constitution](../constitution.md), one numbered record per amendment.

Process: constitution § 8.

- File name: `NNNN-kebab-slug.md`, next free number, never reused. Copy [0000-template.md](0000-template.md).
- Status: `proposed` → `ratified` (PR merged) | `rejected` | `withdrawn` | `superseded`.
- Validate: `python3 <bamr87/bamr87>/tools/governance_lint.py check .`

| # | Title | Status | Affects |
| --- | --- | --- | --- |
| [0001](0001-ratify-constitution.md) | Ratify the constitution | ratified on merge | whole constitution |
| [0002](0002-mission-statement.md) | Missions | proposed | constitution §1; PRD §1.1; feature ZK-008 |
| [0003](0003-home-in-amrchy.md) | A new home in bamr87/amrchy | proposed | constitution §2, §5, §7; PRD NFR1; feature ZK-007 |
