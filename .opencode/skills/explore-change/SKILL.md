---
name: explore-change
description: Investigate and discuss an idea before committing to a plan. Use when the user wants to think something through, weigh options, or clarify what to build. Explores and discusses without changing project code; a confirmed intent continues automatically into proposal and run.
license: MIT
metadata:
  author: jebucha
  version: "1.0"
---

Explore an idea with the user: read the project, weigh options, and shape a plan — without implementing anything.

This skill investigates and discusses without changing project code. It writes workflow files only after the user agrees to the files it names. If the user asks for an implementation during exploration, offer to capture the work as a change (with the `propose-change` skill) and edit no project code.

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

1. **Understand the request**

   Read what the user described. If they named an existing change or area of the project, read those files first.

2. **Read the project before asking anything**

   Read the code and the living specs in `changes/specs/` that are relevant to the topic. Questions the code or specs already answer are not asked: state what you found instead, and cite the files.

3. **Investigate and discuss**

   Explore the codebase, trace how the relevant behavior works today, and weigh options with the user. Never change project code during exploration. When the user asks for an implementation, offer to capture the work as a change and hand off to the `propose-change` skill; edit no project code.

4. **Ask about the six intent topics — one question at a time**

   Ask about any of these that are unclear and would affect the plan:

   | Topic | What it settles |
   |---|---|
   | Outcome | what will be different, and for whom |
   | Scope | what the change deliberately leaves out |
   | Behavior | failure cases and bad input |
   | Constraints | compatibility, security, dependencies |
   | Priorities | which goal wins when two conflict |
   | Success | what the user would check to call it done |

   Rules for asking:
   - Ask **one question at a time**, because each answer can change the next question. Use the reply to choose the next question.
   - Say **why the question matters** for the plan.
   - **Recommend an answer** when the evidence in the project supports one, and say what the evidence is.
   - The topics are a checklist for you, not a script. A small change may need no questions: if the request already settles everything that affects the plan, ask nothing and go to the intent summary.
   - If the user wants to think through a topic without planning a change, follow the conversation and do not start the questions.

5. **Stop asking when the plan is clear**

   Stop asking when the remaining answers would not change the plan, or when the user asks to move on (including saying "enough"). When the user ends the questions, stop and list the open points as assumptions. Record every unanswered point that affects the plan as an assumption in the summary.

6. **Confirm the intent summary**

   Before any proposal is written, show a summary of:

   - **Outcome**
   - **In scope**
   - **Out of scope**
   - **Success** checks
   - **Decisions** made along the way
   - **Assumptions** — points the user did not settle

   Ask the user to confirm or correct it. When they correct an item, update the summary and ask for confirmation again. **Silence or an unanswered question does not count as agreement.**

   When the confirmation leads into a run that needs tooling, the same message also carries the tooling: the setup choices — the runners found and a recommended model for each role, and when no config exists the finished config preview filled in from those recommendations, following `run-change`'s Setup and Config rules, including validating an existing config and naming its problem before anything starts — and every provider that will receive project content, named by provider, with the plain approval question, the credential-file disclosure (reviewers can read the project's files, and the names of any credential files the chosen runner cannot block), any manual pauses, and any uncommitted work. One confirmation covers the intent and the tooling. When the discussion produced something worth keeping, the message also names the exploration file and its short kebab-case name under `changes/explorations/`, so the confirmation covers the save too.

7. **Chain into the run — only on confirmation**

   **Launcher mode.** When `run-change` calls this skill as a stage, exploration ends at the confirmed intent summary and returns control to the launcher — no chain, no second proposal, no handover.

   Otherwise, on the user's explicit confirmation of the intent summary, proceed without further input:

   1. Announce the change name — the naming rule is checked, and the Selection rule applies.
   2. Write the exploration file under `changes/explorations/` when the gate message named one; a declined or unnamed exploration simply is not saved.
   3. Call `propose-change` in launcher mode: it writes the plan — proposal, design, tasks, spec deltas, and baselines — and returns control here.
   4. Present the full plan for acceptance. If the user asks for changes, revise it and ask again; the run does not proceed until the plan is accepted.
   5. On acceptance, write `run.md` in the change folder — when the intent was confirmed, when the plan was accepted, the entry (explore-change chain), the models per role, and the approved providers — and hand the change to `run-change`, which continues at the first unfinished stage.

   A declined confirmation ends the flow: nothing is written beyond the files the user agreed to, and the conversation stays in exploration. Open-ended exploration never chains — the chain fires only on the explicit confirmation above.

8. **Offer to save the exploration**

   When the chain does not fire — the user is still exploring, or declined the confirmation — and the discussion produced something worth keeping, offer to save it under `changes/explorations/` with a short kebab-case name. Write the file only after the user agrees to the file and its name. Otherwise continue in conversation.

**Guardrails**

- **No implementation** — never edit, create, or delete project code during exploration
- **Writes need agreement** — write workflow files only after the user agrees to the files you name; the gate confirmation is that agreement for the chain's files
- **The chain fires only on explicit confirmation** — open-ended exploration never chains
- **Project first, questions second** — read the code and living specs before asking; never ask what they already answer
- **One question at a time** — with the reason it matters and a recommended answer where the evidence supports one
- **Small changes need no questions** — when the request settles the plan, go straight to the summary
- **Silence is not agreement** — the confirmed summary requires an explicit yes or a correction
- **Assumptions stay visible** — unanswered points that affect the plan are recorded as assumptions, never dropped