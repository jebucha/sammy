---
name: archive-change
description: Merge a validated change into the living specs and move it to the archive, showing the full spec diff and waiting for approval before writing. Runs only when the user asks for it.
license: MIT
metadata:
  author: jebucha
  version: "1.0"
---

Archive a completed change: merge its spec deltas into the living specs under `changes/specs/`, check the result, and move the change folder to `changes/archive/` last.

This skill runs only when the user asks for it. No other workflow skill runs it — the `validate-change` skill names it as a next step and stops.

---

<!-- workspace-contract:start -->
## Workspace contract

All workflow files live under `changes/` in the project root:

```
changes/
  active/<name>/
    proposal.md
    design.md
    tasks.md
    run.md                             run record, when a run happened
    specs/<capability>/spec.md       deltas
    baseline/<capability>/spec.md    living specs as they were at proposal time
    audits/
    validations/
  archive/YYYY-MM-DD-<name>/
  specs/<capability>/spec.md         living specs
  config.yaml                        model roles, when configured
  explorations/
```

**Naming rule.** A change name or capability path segment is accepted only if it matches `^[a-z0-9]+(-[a-z0-9]+)*$`. Reject anything else before using it in a path or command, and never write or move anything that resolves outside `changes/`.

**Selection rule.** Use the change name given, or the only active change. Otherwise list the folders in `changes/active/` and ask the user to choose. Announce the selected change.

**Folder rule.** Create only the folders a write needs, and tell the user when creating `changes/` in a project that does not have it yet.

**Report rule.** A report counts only at the top level of `audits/` or `validations/`; files inside a `round-<n>/` subfolder are merge input, not an audit or validation record. A change folder's `run.md` and a `changes/`-root `config.yaml` are known workflow files, never clutter to remove.

**Status rule.** Derive status from files; no separate status record exists. A `run.md` run record may hold run metadata — the handover, the models used, fallbacks, and the stop reason — but status and progress still come only from the artifacts, and the record never contradicts them:

| Question | Source |
|---|---|
| Which changes are active? | folders in `changes/active/` |
| Which artifacts exist? | files in the change folder |
| How far along is it? | `- [ ]` and `- [x]` lines in `tasks.md` |
| Is an audit pending? | no `## Resolved` header at the start of the file |
| Is it validated? | verdict in the newest file in `validations/` |
<!-- workspace-contract:end -->

**Steps**

1. **Select the change and check preconditions**

   Select the change per the workspace contract. Then check, in order:
   - **Validation exists** — the newest file in `changes/active/<name>/validations/` holds the verdict. No validation → stop: the change should be validated first.
   - **Verdict** — Fail → report it and change nothing. Conditional → show the warnings and continue to the spec diff. Pass → continue.
   - **Tasks** — unchecked `- [ ]` lines in `tasks.md` → list them and stop.

   Stop means: report the reason and change nothing, unless the user explicitly overrides after seeing it. Record any override in the archive summary.

2. **Work out the merge plan**

   For each spec delta in `changes/active/<name>/specs/<capability>/spec.md`:
   - If the change states `Spec impact: none` and has no `specs/` folder, say there is nothing to merge, change no living spec, and continue to the move.
   - Read the current living spec at `changes/specs/<capability>/spec.md`, if it exists.
   - Read the baseline at `changes/active/<name>/baseline/<capability>/spec.md`, if it exists.
   - Plan the operations in this order: **RENAMED, REMOVED, MODIFIED, ADDED**. Delta headings themselves never reach the living spec.

3. **Check for conflicts against the baseline**

   Before planning to write, compare versions for every requirement the delta renames, removes, or modifies:
   - Baseline and living spec agree → the delta applies cleanly.
   - They differ → another change got there first. **Stop** and show the baseline, living, and proposed versions; ask the user how to resolve them.
   - The delta adds a requirement whose name already exists in the living spec with different content → **stop** and show both versions.
   - An operation an earlier, interrupted run already applied does not count as a conflict — recognize it and skip it (see step 5).
   - A delta modifies a living spec but the change has no baseline for it → say you cannot check for conflicts and ask the user to review the difference carefully before approving.

4. **Show the full difference and wait for approval**

   Show the complete difference this archive will make to the living specs — every requirement added, modified, renamed, or removed, and every scenario touched. A scenario that will be dropped must be pointed out explicitly in the difference. Requirements the delta does not mention are kept unchanged.

   Wait for the user's approval. If the user does not approve, no living spec changes and the change stays active.

   If applying the delta would remove the last requirement of a living spec, name the spec that would be deleted and wait for a separate confirmation. Never leave an empty living spec behind.

5. **Apply the merge, then check it**

   Apply the approved operations in order: RENAMED, REMOVED, MODIFIED, ADDED. A new capability with no living spec gets one created, with the purpose and requirements from the delta.

   If an earlier run was interrupted, re-derive which operations are already applied by comparing the living spec with the approved difference, and skip those — never apply an operation twice.

   After writing, check the merged specs against the approved difference. A merged spec that does not match → report the mismatch and leave the change in `changes/active/`.

6. **Move the change last**

   Only after the merged specs check out, move `changes/active/<name>/` to `changes/archive/YYYY-MM-DD-<name>/` (today's date). Refuse to overwrite an existing archive folder — stop and report it without moving. Never write or move anything that resolves outside `changes/`.

   Announce: "Change <name> archived to changes/archive/<date>-<name>/".

**Guardrails**

- **User-started only** — this skill runs when the user asks; no other skill runs it
- **Preconditions before writes** — validation verdict and task checkboxes are checked before anything is written
- **Approval before writing** — the full living-spec difference is shown and approved first; declining changes nothing
- **Merge order is fixed** — RENAMED, REMOVED, MODIFIED, ADDED
- **Nothing is lost silently** — every requirement the delta does not mention survives; dropped scenarios are pointed out in the difference; delta headings never reach a living spec
- **Conflicts stop the run** — a baseline/living divergence or a name collision halts the archive until the user resolves it
- **Re-runs are safe** — already-applied operations are recognized and skipped
- **The move is last** — the folder moves only after the merged specs are checked; an interruption leaves the change active