---
name: apply-audit-change
description: Apply audit findings to a change's planning artifacts. Use after audit-change to resolve errors, warnings, and recommendations before implementation; edits planning artifacts, not code — use apply-change to implement the code.
license: MIT
metadata:
  author: jebucha
  version: "1.3"
---

Apply audit findings and recommendations to a change's artifacts.

After the `audit-change` skill identifies issues in a change's artifacts (proposal, design, specs, tasks), this skill resolves them — creating missing specs, adding scenarios, fixing references, and ensuring artifacts are consistent and complete before implementation begins.

---

**Input**: Optionally specify a change name. If omitted, check if it can be inferred from conversation context. If vague or ambiguous you MUST prompt for available changes.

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

1. **Select the change**

   If a name is provided, use it. Otherwise:
   - Infer from conversation context if the user mentioned a change
   - Auto-select if only one active change exists
   - If ambiguous, list the folders in `changes/active/` and ask the user to choose

   Always announce: "Applying audit findings to change: <name>".

2. **Check change status**

   Derive status from the files in `changes/active/<name>/` (see the Status rule in the workspace contract): which artifact files exist, and how far along `tasks.md` is.

   **If no artifacts exist yet:** Report that the change has no artifacts to fix. Suggest using the `propose-change` skill first.

3. **Locate the audit report**

    Look for audit results in the following order of priority:

    **3a. Check for persisted audit files**
    - Look in `changes/active/<name>/audits/` for saved audit reports
    - Use glob to find all `.md` files in the directory
     - **Derive state for each audit file:**
       - **Pending**: No `## Resolved` header at the start of the file
       - **Resolved**: Has a `## Resolved` header at the start
       - Legacy audit files without any lifecycle headers are treated as **Pending**
     - **Prefer Pending audits.** If a Pending audit exists, select it automatically.
     - If no Pending audit exists but Resolved audits exist, inform the user: "No pending audits found. All existing audits are resolved." Offer to run a new audit: "Want me to run the `audit-change` skill to generate a fresh audit?"
    - If multiple Pending audits exist, list them with timestamp, model, and summary (errors/warnings count from each), then ask the user to select one
    - If exactly one audit exists and it is Pending, use it automatically

    **3b. Fall back to session context**
    - If no persisted audits exist, check conversation context for a prior `audit-change` run in this session
    - If no audit is available anywhere, inform the user and suggest:
      "No audit report found. Want me to run the `audit-change` skill first?"

    **If the selected audit verdict is clean** (0 errors, 0 warnings): Report that no fixes are needed. Suggest proceeding with `apply-change`.

    Parse the audit report to extract:
    - Error findings (must fix)
    - Warning findings (should fix)
    - Info findings (optional)

    Announce which audit is being used: "Using audit: `<filename>`" (or "Using audit from current session" if from context).

4. **Read all change artifact files**

   Read every artifact file that exists for the change:
   - `changes/active/<name>/proposal.md`
   - `changes/active/<name>/design.md`
   - `changes/active/<name>/specs/**/*.md` (use glob to find all spec files)
   - `changes/active/<name>/tasks.md`

   These are the files that will be modified to resolve findings.

5. **Plan remediation from audit findings**

   Parse findings by their stable IDs (AC-1, CM-1, SC-1, etc.) from the audit report.

   For each audit finding, determine the appropriate fix:

   **Errors (must fix):**

   *Accuracy:*
   - Missing spec for listed capability → Create the spec file with proper structure (requirements + scenarios) derived from the proposal description
   - Contradictory specs → Resolve the conflict by aligning to proposal intent; if ambiguous, ask user

   *Completeness:*
   - Missing required artifact → Create the artifact with appropriate content derived from existing artifacts
   - Missing requirement scenarios → Add scenarios that validate the requirement behavior

   *Validity:*
   - Broken task dependencies → Fix cross-references to valid task numbers

   *Feasibility:*
   - Design references non-existent functions/classes → Update design to reference actual codebase symbols, or add a task to create the missing symbol first
   - Design assumes wrong file structure → Correct file paths and module references in design

   *Coherence:*
   - Design exceeds proposal scope → Remove out-of-scope elements from design, or ask user if proposal should be expanded
   - Task ordering makes implementation impossible → Reorder tasks so dependencies are satisfied before dependents
   - Overly coarse tasks → Break into smaller actionable sub-tasks

   *Security:*
   - Secret in an artifact → Replace the literal with an environment-variable or secrets-manager reference (e.g., `$SERVICE_API_KEY`), and tell the user to rotate the exposed credential — it was written to disk and possibly committed. Never echo the value in the plan, diff summary, or any output

   **Warnings (should fix):**

   *Accuracy:*
   - Referenced source file does not exist → Update path references in design/tasks or remove stale references
   - Near-duplicate requirements → Consolidate into a single requirement, keeping the more precise phrasing; update references in tasks

   *Completeness:*
   - Empty or placeholder sections → Fill in content derived from proposal and design context
   - Missing scenarios → Add meaningful scenarios covering happy path and edge cases
   - Requirements with zero task coverage → Add a task that addresses the requirement, placed in buildable order

   *Validity:*
   - Non-testable requirements / vague qualifiers → Rewrite with measurable/observable criteria while preserving intent (e.g., "fast" → "responds within 200ms under normal load")
   - Unresolved placeholders → Replace with concrete content derived from context, or ask user if unclear
   - Test requirement findings (6d):
     - **Level selection rule** — applies to both the missing-block generation branch and the fake-block rewrite branch: choose the lowest test level that genuinely exercises the declared outcome — a single function or module produces the outcome → unit test; a process, network, or persistence boundary is crossed → integration or e2e test. The generated Command is expected to finish within the 120-second per-block timeout; otherwise split the scenario or flag it for the human at the audit checkpoint. The level is a generation rule, not a block field
     - "missing test requirement" → Generate a complete Test Requirement block under the scenario from its WHEN/THEN: derive `File` (test file path + test ID) and `Command` (runnable invocation from the project root) from the Test Strategy's runner and naming conventions; `Pass` is a machine-checkable criterion (default: "exit code 0"). If design.md has no `## Test Strategy` section, create it first (runner, full-suite command, typed prerequisites) before generating any block — never add `regression: enabled` or `suite-timeout:` to a Test Strategy you create; both fields are author-set only
     - "incomplete block" / "malformed ID" → Fill in the missing fields from the scenario and the Test Strategy; correct a malformed ID to `T-<CAPABILITY-UPPERCASE>-<NNN>`, keeping the existing capability prefix and number where possible
     - "not a runtime behavior assertion" (fake block) → Dual branch: if the scenario has runtime behavior, replace the block with a genuine assertion that verifies the scenario's declared outcome; if the scenario is actually exempt (docs, config, contract-preserving refactor), delete the block and note the exemption. For a Pattern D finding (mocked subject), rewrite the block so the subject runs for real (dependencies may remain mocked), or raise the test level

   *Feasibility:*
   - Design proposes patterns inconsistent with codebase → Update design to follow established patterns, noting the convention observed

   *Coherence:*
   - Spec requirements with no design support → Add design mechanism to satisfy the requirement
   - Scope creep in design (minor) → Flag and trim, or ask user
   - Plan-to-intent difference (8d) → Correct the plan to match the confirmed intent. Only the user may change the `## Intent` section — if resolving the finding would require new intent wording, ask the user and leave the section unchanged until they agree

   *Security:*
   - Secret handling not planned → Name the credential's runtime source (environment variable or secrets manager) in the design and add a task to wire it up
   - Untrusted input without planned validation → Add a validation task and a design note for the new entry point
   - Weakened security control → Ask the user whether to justify the weakening in the design or remove it — never decide on their behalf

   **Info (optional, apply if straightforward):**
   - Naming convention violations → Rename to kebab-case, update all references
   - Tasks without spec coverage → Add a note linking to relevant requirement, or flag as implementation detail
   - New dependencies introduced → No fix needed, but note in tasks if installation step is missing
   - Trivially fine-grained tasks → Merge into parent task
   - Terminology drift → Standardize on the canonical term (first-used or most precise) across all artifacts
   - Minor duplications → Consolidate if straightforward; leave if they serve different contexts
   - Security escalation to the `security-audit` skill → No fix needed. Note it in the follow-up offers

   Present the full remediation plan to the user before applying any changes.

6. **Apply fixes (loop through findings)**

   For each finding being remediated:
   - Show which finding is being fixed
   - Make the artifact change
   - Keep changes minimal, consistent with existing artifact style and formatting
   - Announce completion of each fix

   **Pause if:**
   - A fix is ambiguous (multiple valid resolutions) → ask user to choose
   - A fix would significantly alter the design intent → confirm with user before proceeding
   - A fix would require changing the `## Intent` section → only the user changes it; ask and leave the section unchanged until they agree to the new wording
   - Fixing one issue would create a new inconsistency → flag it and propose resolution
   - User interrupts

   **Launcher mode.** When the `run-change` skill runs this application inside an accepted run, accepting the plan is the confirmation: apply the clear fixes — a finding with one clear fix that agrees with the stated intent — without asking again. When a fix has several valid resolutions and the confirmed intent settles which one is right, apply that one and say so in the resolution header; when the intent does not settle it, stop and return to the launcher, which asks the user. The other pause bullets still hold: a change to design intent, a fix touching `## Intent`, or a fix that creates a new inconsistency also stops the skill and returns to the launcher. Run alone, this skill behaves exactly as before — it presents the remediation plan and gets user confirmation.

   **When creating new spec files:**
   - Follow the structure of existing spec files in the change
   - Include `## Capability: <name>` header
   - Add `### Requirement:` blocks with `#### Scenario:` sub-blocks
   - Derive content from the proposal's capability description

   **When adding scenarios:**
   - Use Given/When/Then format if existing specs use it
   - Include at least one happy-path scenario and one edge case
   - Keep scenarios focused and testable

   **When populating empty sections:**
   - Derive content from related artifacts (proposal informs design, design informs tasks)
   - Keep content concise and consistent with the overall change scope

7. **Re-validate after fixes**

   After all fixes are applied, perform a quick consistency check:
   - Verify capability names still align between proposal and spec files
   - Verify task references are intact (no broken cross-references)
   - Verify no new empty sections were introduced
   - Verify new spec files follow naming conventions

   If new issues are found, report them and offer to fix immediately.

8. **Show summary and next steps**

    Display:
    - Findings resolved this session (with brief description of each fix)
    - Any remaining warnings or info items not addressed
    - Validation result (pass/new issues)
    - Suggest next action, framed as a checkpoint — the user decides — in order:
      - "Run the `audit-change` skill in a fresh session with a different model (Model C) to re-audit the fixed artifacts."
      - "Run the `apply-change` skill to start implementing."

9. **Persist resolution header to audit file**

    If the audit being applied is a persisted file (not from session context), prepend a resolution header to the audit file. This creates a lifecycle record inline with the audit report.

    **9a. Generate the resolution header**

    Construct a header block with the following fields:

    ```
    ## Resolved: <timestamp>
    ## Resolver: apply-audit-change
    ## Model: <model that performed the apply>
    ## Status: <Fully Resolved | Partially Resolved (N/M findings addressed)>

    ### Resolved
    - <finding-ID>: <brief description of fix applied>
    - ...

    ### Deferred
    - <finding-ID> [<severity>]: <brief description — why not addressed>
    - ...

    ---

    ```

    - Timestamp format: `YYYY-MM-DDTHH-MM` in UTC, taken from `date -u +%Y-%m-%dT%H-%M` and never estimated, so the newest report sorts last whichever model wrote it (e.g., `2026-07-09T16-30`)
    - Include only findings that were actually fixed or explicitly deferred in the "Resolved" and "Deferred" sections
    - If all findings from the audit were addressed, status is "Fully Resolved"
    - If some findings were skipped or not addressed, status is "Partially Resolved (N/M findings addressed)"

    **9b. Prepend to the audit file**

    Read the audit file, prepend the resolution header, and write it back. The original audit report content must remain unchanged below the `---` separator.

    **Important:** Parse lifecycle headers only at the very start of the file. The resolution header is prepended before any existing content. This preserves the full lifecycle chain.

    Announce: "Resolution header written to `<path>`"

**Output During Remediation**

```
## Applying Audit Fixes: <change-name>

### Remediation Plan
- [Error] Missing spec for `pdf-export` → Will create specs/pdf-export/spec.md
- [Error] Requirement "User can filter exports" has no scenarios → Will add scenarios
- [Warning] Section "Goals / Non-Goals" in design.md is empty → Will populate

Proceed? (y/n)

Fixing 1/3: Creating specs/pdf-export/spec.md...
✓ Spec created with 2 requirements and 4 scenarios

Fixing 2/3: Adding scenarios to "User can filter exports"...
✓ 2 scenarios added (happy path + invalid filter edge case)

Fixing 3/3: Populating "Goals / Non-Goals" in design.md...
✓ Section populated based on proposal scope
```

**Output On Completion**

```
## Audit Fixes Applied: <change-name>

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

### Resolution Header
✓ Resolution header written to audits/2026-07-09T15-42-claude-opus.md

Artifacts are clean. Checkpoint — the user decides: re-audit in a fresh session with a different model (Model C) via the `audit-change` skill, or proceed to the `apply-change` skill to start implementing.
```

**Output On Pause (Ambiguous Fix)**

```
## Remediation Paused: <change-name>

**Progress:** 2/3 findings fixed

### Ambiguous Finding
**[Error]** Contradictory specs: `user-auth/spec.md` says sessions expire in 30m, `admin-panel/spec.md` says sessions expire in 8h.

**Options:**
1. Align both to 30m (stricter security posture)
2. Use 30m for users, 8h for admins (role-based differentiation)
3. Defer — what's the intended behavior?

What would you like to do?
```

**Guardrails**
- Always present the remediation plan before making changes — get user confirmation
- Never alter design intent — fixes should align artifacts to stated goals, not rewrite goals
- The `## Intent` section belongs to the user — never change it without the user agreeing to the new wording; resolve intent findings by correcting the plan or by asking
- Keep changes minimal and scoped to each finding
- If a fix is ambiguous, pause and ask — don't guess at intent
- Maintain existing artifact style and formatting conventions
- Do not introduce new capabilities or requirements not present in the proposal
- After fixing, validate that fixes don't create new inconsistencies
- Only address findings from the audit — don't expand scope to unrelated improvements
- Preserve all existing content that isn't directly related to a finding
- Use existing spec files as style reference when creating new ones
- **Audit state is derived, not stored** — determine Pending/Resolved from headers, never from explicit status fields
- **Backward compatible** — audit files without lifecycle headers are always treated as Pending
- **Header parsing is position-sensitive** — only parse `## Resolved` headers at the very start of the file; do not match these patterns in the body of the audit report
- **Prepend-only mutations** — when writing a resolution header, always prepend to the file; never modify or delete existing content
- **Never reproduce secret values in the plan, diff summary, or resolution header** — a secrets fix is described by the file, line, and pattern type only

**Fluid Workflow Integration**

This skill supports the "actions on a change" model:

- **Can be invoked anytime** after an audit has been run
- **Pairs with the `audit-change` skill**: audit identifies issues, apply-audit resolves them
- **Iterative**: Can be run multiple times if new issues surface after fixes
- **Gates the `apply-change` skill**: Ensures artifacts are clean before implementation begins
- **Non-destructive intent**: Fixes artifacts to match stated goals — never changes the goals themselves
