---
name: propose-change
description: Turn an idea into a complete plan — proposal, spec deltas, design, and tasks — using the templates shipped with this skill. Edits planning artifacts only and stops before implementation; use apply-change to implement the code.
license: MIT
metadata:
  author: jebucha
  version: "1.0"
---

Write a change's planning artifacts: `proposal.md`, a spec delta for each listed capability, `design.md`, and `tasks.md`. End after presenting the plan — this skill never implements.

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

**Templates**

The four artifact templates ship with this skill in `templates/`:

- `templates/proposal.md` — the `## Intent` section, why, what changes, capabilities, impact
- `templates/spec.md` — a spec delta with the ADDED / MODIFIED / REMOVED / RENAMED operations and Test Requirement blocks
- `templates/design.md` — context, goals, decisions, risks, and the `## Test Strategy` section
- `templates/tasks.md` — ordered task sections with checkboxes

Fill them in; delete the comment blocks and unused sections.

**Steps**

1. **Choose the change name**

   Derive a kebab-case name from the request and check it against the naming rule. If `changes/active/<name>/` already exists, ask the user whether to continue that change or pick another name — overwrite nothing. Announce the chosen name.

2. **Settle the intent before writing anything**

   - If the user confirmed an intent summary while exploring (with the `explore-change` skill), use it and do not ask the same questions again.
   - Without a confirmed summary, ask only the questions that would change the plan — one at a time, with the reason and a recommended answer where the evidence supports one — then show the summary (outcome, in scope, out of scope, success, decisions, assumptions) and ask the user to confirm or correct it before writing files. Silence does not count as agreement.

3. **Decide the spec impact**

   - The change alters behavior → write a spec delta for every capability listed in the proposal.
   - The change alters no behavior → state `Spec impact: none` and a reason in `proposal.md`, and create no `specs/` folder.

4. **Capture baselines for modified specs**

   When the change modifies, renames, or removes living requirements, copy each affected living spec from `changes/specs/<capability>/spec.md` — unchanged — to `changes/active/<name>/baseline/<capability>/spec.md`. Baselines record what the living spec said at proposal time so a later archive can detect conflicts.

5. **Write the artifacts**

   Using the templates, write into `changes/active/<name>/`:
   - `proposal.md` — including the confirmed `## Intent` section, keeping assumptions separate from decisions
   - `specs/<capability>/spec.md` — one delta per listed capability; every capability listed in the proposal has a matching spec delta
   - `design.md` — including the `## Test Strategy` section
   - `tasks.md` — ordered, small, actionable tasks

6. **Write the test conventions into the plan**

   - Add a Test Requirement block (ID, File, Command, Pass) to each spec scenario that describes runtime behavior
   - The `## Test Strategy` section in `design.md` declares the runner, the full-suite command, and typed prerequisites
   - Never add `regression:` or `suite-timeout:` fields — both are author-set only

7. **Stop before implementation**

   End after presenting the plan. Summarize what was written, name the next stages (the `audit-change` skill reviews the artifacts; the `apply-change` skill implements them later), and stop. Never edit project code, even when the original request asks for the change to be built.

   **Launcher mode.** When a launcher skill — `run-change`, or `explore-change`'s chain — runs this proposal, return to the launcher after presenting the plan — the launcher presents the plan to the user for acceptance, so this skill does not ask for acceptance itself. Run alone, presenting the plan and stopping is the end of the skill, exactly as before.

**Guardrails**

- **Planning artifacts only** — never edit, create, or delete project code
- **Templates, not memory** — use the templates shipped with this skill for the four artifact types
- **Intent confirmed first** — no files are written until the user confirms or corrects the summary
- **Assumptions stay separate** — the `## Intent` section keeps assumptions apart from decisions
- **Name collision stops the write** — an existing change with the same name is continued or renamed by the user's choice; nothing is overwritten
- **Baselines are copies** — a baseline is the living spec copied unchanged, never an edited version
- **No gate fields** — `regression:` and `suite-timeout:` are never written by this skill
- **Stop at the plan** — present the plan and the next stages, then end