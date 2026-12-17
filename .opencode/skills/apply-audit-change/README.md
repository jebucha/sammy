# apply-audit-change

Apply audit findings and recommendations to a change's artifacts.

## Overview

`apply-audit-change` is the remediation step in the change workflow. After the `audit-change` skill identifies structural issues in a change's artifacts (proposal, design, specs, tasks), this skill resolves them — creating missing specs, adding scenarios, fixing references, and ensuring artifacts are consistent and complete before implementation begins.

## Workflow Position

```
propose-change  →  audit-change  →  apply-audit-change  →  apply-change
   (create)         (review)          (fix artifacts)      (implement code)
```

| Step | Skill | Purpose |
|------|---------|---------|
| 1 | `propose-change` | Generate change artifacts (proposal, design, specs, tasks) |
| 2 | `audit-change` | Review artifacts for accuracy, completeness, and validity (read-only) |
| 3 | `apply-audit-change` | Resolve errors and warnings found during audit |
| 4 | `apply-change` | Implement the actual source code changes described in the artifacts |

## Usage

Ask your agent to run the `apply-audit-change` skill, optionally naming a change.

If the change name is omitted, the skill will:
- Infer from conversation context
- Auto-select if only one active change exists
- Ask you to choose if ambiguous

## Prerequisites

- A change must exist with artifacts (run the `propose-change` skill first)
- An audit must exist — either as a persisted report in `changes/active/<name>/audits/` or, failing that, in the current session's context (run the `audit-change` skill first)
- The skill checks `changes/active/<name>/audits/` for saved reports, derives each file's state from its `## Resolved` lifecycle header (Pending vs Resolved), and prefers Pending audits; it falls back to session context only when no persisted file exists
- If no audit is found anywhere, the skill will suggest running one

## What It Does

### 1. Locates the Audit Report

Checks `changes/active/<name>/audits/` for persisted audit reports first. Each file's state is derived from its `## Resolved` lifecycle header — **Pending** (no header at the start of the file; legacy files without lifecycle headers count as Pending) or **Resolved** (header present). Pending audits are preferred: a single Pending audit is used automatically, and when multiple exist they are listed (timestamp, model, findings count) for you to pick from. If no Pending audit exists but Resolved ones do, the skill tells you all existing audits are resolved and offers to run a fresh audit with the `audit-change` skill. If no persisted audit exists, the skill falls back to a prior `audit-change` run in the current session. If there is no audit anywhere, it suggests running one.

The selected report's findings are then parsed by severity:
- **Errors** — must fix before implementation
- **Warnings** — should fix for quality
- **Info** — optional, applied if straightforward

### 2. Plans Remediation

For each finding, determines the appropriate fix:

| Finding Type | Resolution |
|---|---|
| Missing spec for listed capability | Creates spec file with requirements + scenarios |
| Contradictory specs | Resolves conflict aligned to proposal intent |
| Missing requirement scenarios | Adds Given/When/Then scenarios |
| Broken task dependencies | Fixes cross-references |
| Non-testable requirements | Rewrites with measurable criteria |
| Empty/placeholder sections | Populates from proposal/design context |
| Naming convention violations | Renames to kebab-case |
| Stale file references | Updates or removes invalid paths |
| Missing test requirement (6d) | Generates a Test Requirement block from the scenario's WHEN/THEN at the lowest test level that genuinely exercises the outcome (single function or module → unit test; process, network, or persistence boundary → integration or e2e test); `File` and `Command` derived from the Test Strategy; the `## Test Strategy` section is created first when absent — never adding `regression: enabled` or `suite-timeout:` (both fields are author-set only) |
| Incomplete / malformed test requirement block (6d) | Fills in the missing fields; corrects the ID to `T-<CAPABILITY-UPPERCASE>-<NNN>` |
| Fake test requirement block (6d) | Replaces the block with a genuine assertion, or deletes it (noting the exemption) when the scenario is actually exempt; for a Pattern D finding (mocked subject), rewrites the block so the subject runs for real (dependencies may remain mocked), or raises the test level |
| Secret in an artifact (Security) | Replaces the literal with an environment-variable or secrets-manager reference and tells the user to rotate the exposed credential; the value is never echoed |
| Secret handling not planned / untrusted input (Security) | Adds the credential's runtime source and the validation coverage to the design and tasks |
| Weakened security control (Security) | Asks the user whether to justify the weakening in the design or remove it — never decides on their behalf |

The full plan is presented to the user for confirmation before any changes are made.

### 3. Applies Fixes

Iterates through findings, making targeted changes to the affected artifact files:
- `changes/active/<name>/proposal.md`
- `changes/active/<name>/design.md`
- `changes/active/<name>/specs/**/*.md`
- `changes/active/<name>/tasks.md`

### 4. Re-validates

After fixes are applied, runs a quick consistency check:
- Capability names align between proposal and specs
- Task references are intact
- No new empty sections introduced
- New spec files follow conventions

### 5. Reports Results

Shows what was fixed, what remains, and suggests next steps. Framed as a checkpoint — the user decides — the next-action suggestion offers first a Model C re-audit of the fixed artifacts in a fresh session (the `audit-change` skill), then proceeding to implementation (the `apply-change` skill) as the alternative.

## Behavior on Ambiguity

The skill pauses and asks the user when:
- Multiple valid resolutions exist for a finding
- A fix would alter design intent
- Fixing one issue would create a new inconsistency

It will never guess at intent or silently change the goals of a change.

## Guardrails

- **Confirmation required** — Always presents the remediation plan before making changes
- **Intent preservation** — Fixes align artifacts to stated goals; never rewrites the goals
- **Minimal changes** — Each fix is scoped to its finding only
- **Style preservation** — Maintains existing artifact formatting and conventions
- **No scope expansion** — Only addresses audit findings; doesn't improve unrelated content
- **Post-fix validation** — Catches cascading issues introduced by fixes

## Iterative Use

The skill can be run multiple times:

```
audit-change        → finds 3 errors, 2 warnings
apply-audit-change  → fixes errors, 1 warning ambiguous (paused)
                     user provides guidance
apply-audit-change  → fixes remaining warning
audit-change        → clean (0 errors, 0 warnings)
apply-change        → begin implementation
```


## Example Output

### Clean Run

```
## Audit Fixes Applied: add-data-export

**Findings resolved:** 3/3

### Fixed This Session
- ✓ [Error] Created missing spec: specs/pdf-export/spec.md
- ✓ [Error] Added 2 scenarios to "User can filter exports"
- ✓ [Warning] Populated "Goals / Non-Goals" section

### Remaining (not addressed)
- [Info] Task 3.2 has no direct spec requirement (implementation detail — no fix needed)

### Quick Validation
✓ Capability names consistent between proposal and specs
✓ Task references intact
✓ No new empty sections introduced

Artifacts are clean. Run `apply-change` to start implementing.
```

### Paused (User Input Needed)

```
## Remediation Paused: add-user-auth

**Progress:** 2/3 findings fixed

### Ambiguous Finding
**[Error]** Contradictory specs: `user-auth/spec.md` says sessions expire in 30m,
`admin-panel/spec.md` says sessions expire in 8h.

**Options:**
1. Align both to 30m (stricter security posture)
2. Use 30m for users, 8h for admins (role-based differentiation)
3. Defer — what's the intended behavior?

What would you like to do?
```
