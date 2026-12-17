---
name: apply-change
description: Implement a planned change by working through its task list in order. Edits project code, not planning artifacts — use apply-audit-change to resolve audit findings in the planning artifacts.
license: MIT
metadata:
  author: jebucha
  version: "1.0"
---

Implement a change: read every planning artifact, work through the unchecked tasks in order, and keep progress visible in `tasks.md`.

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

1. **Select the change and read every planning artifact**

   Select the change per the workspace contract, then read all of its artifacts before touching code:
   - `proposal.md` — including the `## Intent` section: the confirmed goal the implementation serves
   - `design.md` — including the `## Test Strategy` section
   - every spec delta in `specs/`
   - `tasks.md`

   Announce: "Implementing change: <name>".

2. **Check for unresolved audit errors first**

   Look in `changes/active/<name>/audits/` for audit files without a `## Resolved` header at the start (Pending). If a pending audit contains Error findings, list them and ask the user whether to continue before editing any code. If the change has never been audited, say so and continue.

3. **Work through the tasks in order**

   Derive progress from the `- [ ]` and `- [x]` lines in `tasks.md`. Interrupted work resumes automatically: continue from the first unchecked task.

   For each task:
   - Implement exactly what the task and the design specify
   - Run the verification the task or the Test Strategy names, when one exists
   - Change the checkbox to `- [x]` only when the specified behavior is fully implemented, and before the next task starts

   Never mark a task complete on partial work, and never silently narrow or defer specified behavior — if a task cannot be done as specified, pause (step 4).

4. **Pause when the plan does not fit**

   Pause and ask the user when:
   - a task is unclear or its acceptance is ambiguous
   - the design proves wrong — implementation shows a design decision cannot work; stop, explain the conflict, and offer options
   - the work goes beyond the plan — a needed change is not in the tasks or design

   A pause never means narrowing the spec to fit the code: options may include updating the planning artifacts (through the user or the `apply-audit-change` skill) or changing the approach.

   **Launcher mode.** When the `run-change` skill runs this implementation, the pause returns the blocking question to the launcher instead of asking the user directly — the launcher decides whether it is a stop condition (a task cannot be done as planned) and asks there. Run alone, this skill pauses and asks the user exactly as before.

5. **Report progress and hand off**

   When all tasks are checked, summarize what was implemented, any tasks or findings that were deferred with the user's agreement, and name the next stage: the `validate-change` skill verifies the implementation before archive. If the run stops early, report which tasks remain unchecked.

**Guardrails**

- **Code, not plans** — this skill edits project code; planning-artifact fixes belong to `apply-audit-change`
- **Artifacts first** — every planning artifact is read before the first code edit
- **Audit errors gate the start** — pending Error findings are listed and the user decides before code is edited
- **Order and visibility** — tasks are worked in order; each checkbox flips only on fully implemented, verified behavior
- **Resume from files** — an interrupted run continues from the first unchecked task; no separate progress record
- **Pause, don't narrow** — unclear tasks, wrong designs, and scope growth stop the run and ask; specified behavior is never silently narrowed or deferred
- **Intent is fixed** — implementation serves the confirmed `## Intent`; changing it is the user's decision alone