---
name: validate-change
description: Validate a completed change's implementation against its proposal, specs, design, and audit findings. Use after apply-change to verify the implementation is correct and complete before archiving.
license: MIT
metadata:
  author: jebucha
  version: "1.3"
---

Validate a change's implementation against its proposal, specs, design, and audit findings.

After `apply-change` implements a change, this skill independently verifies that the implementation is correct, complete, and ready for archive. It examines the actual code changes against the spec requirements, checks test coverage, verifies task completion, and detects regressions.

---

**Output Constraints:**
- Cap findings at **50 total**. If more are detected, include the top 50 by severity (Errors first, then Warnings, then Info) and add an overflow summary line: "N additional findings omitted (X warnings, Y info)."
- Assign each finding a **stable ID** prefixed with `VD-` (Validation). Number sequentially: `VD-1`, `VD-2`, etc. Same input should produce same IDs on re-run.

**Launcher mode.** When the `run-change` skill runs this validation, the launcher may supply the declared test output, the changed-file list, and the diff — use what it supplies instead of obtaining those yourself, and say in the report which agent ran the tests. Return the full report as text and let the launcher persist it: skip persisting the report (step 12) and offering follow-up actions (step 13). Every check is unchanged. Run alone, the skill behaves exactly as before.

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

   Always announce: "Validating change: <name>".

2. **Check change status**

   Derive status from the files in `changes/active/<name>/` (see the Status rule in the workspace contract): which artifact files exist, and how far along `tasks.md` is.

   **If no artifacts exist:** Report that the change has no artifacts to validate. Suggest using the `propose-change` skill first.

3. **Read all change artifact files**

   Read every artifact file that exists for the change:
   - `changes/active/<name>/proposal.md`
   - `changes/active/<name>/design.md`
   - `changes/active/<name>/specs/**/*.md` (use glob to find all spec files)
   - `changes/active/<name>/tasks.md`

   Skip files that don't exist — note missing artifacts as Info findings.

4. **Determine the scope of code to validate**

   Identify which source files were modified or created by this change:
   - Scan the design.md and tasks.md for referenced file paths
   - Run `git diff --name-only` (or `git status --porcelain`) to find changed files
   - Cross-reference: files mentioned in tasks AND files actually changed
   - If no git changes exist (change not yet implemented), flag as Error and skip to step 9

   Read the changed source files to understand what was implemented.

5. **Run Spec Compliance Checks**

   **Changes with no spec impact:** if the change has no spec deltas and its proposal states `Spec impact: none` with a reason, raise no missing-spec or spec-compliance finding and continue with the other checks. If the change has no spec deltas and the proposal states neither `Spec impact: none` nor a reason, raise an Error for the missing specs.

   For each spec requirement (from spec files):
   - Determine what behavior the requirement specifies
   - Search the changed code for evidence of that behavior
   - Classify each requirement as:
     - **Satisfied**: Code clearly implements the required behavior
     - **Partially satisfied**: Code addresses the requirement but with gaps (Warning)
     - **Not satisfied**: No evidence the requirement is implemented (Error)

   For each finding, include:
   - The requirement text
   - Evidence: file path, function/class name, or description of what's missing

   **Evidence-based:** Every finding must cite specific code (or absence thereof). Don't speculate.

6. **Run Test Coverage Checks**

   **6a. Structural Test Coverage**

   For each spec requirement, apply the structural check to its scenarios that carry no Test Requirement block (scenarios verified by 6b are excluded). Classify coverage per requirement from its unblocked scenarios:
   - Search for test files that test the new functionality
   - Look for test files in common locations: `tests/`, `__tests__/`, `*.test.*`, `*.spec.*`
   - Check that tests cover:
     - Happy path (basic functionality)
     - Edge cases described in spec scenarios
   - Classify coverage as:
     - **Covered**: Tests exist and cover happy path + edge cases
     - **Partially covered**: Tests exist but miss edge cases (Warning)
     - **Not covered**: No tests found for the requirement (Error)

   For each finding, include:
   - The requirement text
   - Evidence: test file path, test names, or description of what's missing

   **6b. Run Executable Test Requirements**

   A spec scenario that carries a **Test Requirement** block is verified by execution, not structural inspection — the structural check (6a) does not apply to it. A block is a bullet list directly under the `#### Scenario:` with four fields: `ID` (format `T-<CAPABILITY-UPPERCASE>-<NNN>`), `File` (test file path and test ID joined by `::`, e.g. `tests/foo.test.ts::test_name`), `Command` (exact runnable invocation from the project root), and `Pass` (machine-checkable criterion).

   - **Parse**: collect every Test Requirement block from the change's spec files, in spec order, and read the `## Test Strategy` section from design.md (runner, full-suite command, prerequisites)
   - **Zero-block change**: if the change's spec files contain no blocks, skip execution, validate structurally (6a) as before, and add one Info finding: "No executable test requirements declared"
   - **Check typed prerequisites**: each Test Strategy prerequisite is a typed, machine-checkable entry — `env: <VAR>` (the variable is set), `file: <path>` (the file exists), or `cmd: <probe>` (the probe command exits 0). Any unmet prerequisite → **Error** "prerequisite unmet", reported distinctly from a test failure; do not run the block. Untyped prose prerequisites → an Info note ("not machine-checkable") and proceed to execution
   - **Verify existence**: the block's `File` must exist and the named test ID must exist in it. Missing → **Error** "missing file or test ID", reported distinctly from a test failure
   - **Execute**: run the block's `Command` verbatim from the project root — declared-only; never synthesized, broadened (e.g., to a full-suite run), or edited. Hard 120-second timeout per command: terminate and record an **Error** with partial output. At most 25 commands per execution, prioritized by spec order; summarize the remainder in the report
   - **Classify** by the declared `Pass` criterion, evaluated against the full captured output. The default criterion ("exit code 0, no skipped tests") is evaluated with per-runner-family skip markers: pytest (`skipped`, `deselected`), jest (`skipped`), go (`--- SKIP`), cargo (`ignored`). Unrecognized runner → exit code only, noted in evidence:
     - Exit 0 and no skipped/xfail tests → **Satisfied**, no finding
     - Non-zero exit → **Error**, citing the requirement ID and the exit code
     - Any skipped or xfail test → **Error** — a skipped test asserts nothing, so the requirement is not satisfied
   - **Findings**: use Category "Executable: tests" with the normal VD- sequence. Evidence: exit code + last 20 lines of output (plus the runner or timeout note where applicable)

   A scenario without a block falls back to the structural check (6a) unchanged.

   **6c. Run Full-Suite Regression Gate**

   Runs only when the `## Test Strategy` section declares `regression: enabled`; a `regression:` value that is not exactly `enabled` is treated as absent. Gate absent → no step, no `Full suite` row, no finding — the report is identical to the pre-gate behavior.

   - **Check typed prerequisites first**: the Test Strategy's typed prerequisites (`env: <VAR>`, `file: <path>`, `cmd: <probe>`) must be met before the suite runs. Any unmet prerequisite → **Error** "prerequisite unmet"; the suite is not run; Coverage Metrics row `Full suite | Not run`
   - **Execute**: run the Test Strategy's full-suite command verbatim from the project root — declared-only and read-only (no installs, no config or environment edits). 600-second default timeout, overridable by `suite-timeout: <seconds>` (a malformed `suite-timeout:` falls back to the 600-second default, noted in the evidence). Timeout → terminate and record an **Error** with partial output. The suite runs even if step 6b block commands failed
   - **Classify**:
     - Non-zero exit → **Error**, Category "Executable: suite" with the normal VD- sequence. Evidence: exit code + last 20 lines of output. Row: `Full suite | Fail`
     - Exit 0 with skipped tests → one **Info** finding with the skip count (suite skips are not Errors). Row: `Full suite | Pass`
     - Exit 0 with no skipped tests → no finding. Row: `Full suite | Pass`

   The Coverage Metrics row `Full suite | Pass/Fail/Not run` is present only when the gate is enabled; `Not run` means the gate is enabled but the suite did not run for an unmet prerequisite.

7. **Run Task Completion Checks**

   Parse tasks.md for task status:
   - Count `- [x]` (complete) vs `- [ ]` (incomplete)
   - **If incomplete tasks exist:** Raise Error listing each incomplete task
   - **For each completed task:** Verify the expected code changes exist in the codebase
     - Cross-reference the task description with actual file changes
     - If a task is marked complete but no corresponding code changes exist, raise Error

   For each finding, include:
   - The task description
   - Evidence: task number, checkbox state, and whether code changes are present

8. **Run Code Quality and Security Checks**

   **8a. Code quality** (best-effort)

   For changed source files, check for obvious issues:
   - Unused imports
   - Dead code (commented-out blocks, unreachable code)
   - Obvious type mismatches or syntax errors
   - Inconsistent patterns with surrounding code

   These are Info-level findings — not blocking, but worth noting.

   **Scope:** Only check files touched by this change. Don't audit the entire codebase.

   **8b. Security** (best-effort; carries its own severities — not bound to Code quality's Info-only rule)

   - **Secret scan (Error, Category `Security`)** — every change: scan the added lines of the changed files (obtained via `git diff -U0`) and newly added files (read in full) from step 4's changed-file set against the secret pattern set. Flag newly added credential files (`.env`, `.env.*`, `*.pem`, `*.key`, `id_rsa*`, `*.p12`, `*.pfx`); template variants (`.env.example`, `.env.sample`, `.env.template`) are exempt. Each hit is an Error citing the file, line, and pattern type only — never the value
   - **Secret pattern set** (shared with the `audit-change` skill's step 9a — keep this block verbatim in both skills):
     - Private-key headers, matched strictly as `-----BEGIN[A-Z ]*PRIVATE KEY-----`
     - Provider-prefixed tokens: `AKIA`, `ghp_`, `github_pat_`, `xox[baprs]-`, `sk_live_`, `sk-ant-`
     - Credential-named assignments (`password`, `secret`, `token`, `api_key`, `private_key`) with a literal value of 8+ characters
     - Embedded-credential URLs (`scheme://user:pass@`)
   - **Placeholder exemptions** (never match): `<…>`, `${…}`, `$VAR`, environment lookups, `changeme`, and values containing `example`, `dummy`, `xxx`, or `redacted`
   - **Code-level checks (Warning, Category `Security`)** — on files the change touches: untrusted input concatenated into shell, SQL, eval, or file paths; disabled TLS verification or bypassed auth checks; new dependencies without pinned versions; remote scripts piped to a shell
   - **Plan follow-through (Warning, Category `Security`)** — verify the code delivers what the design promised: the stated secret source (environment variable or secrets manager, not a literal or committed config file) and the planned input validation. Also check the `SC-` findings of the newest audit in `changes/active/<name>/audits/` without a `## Resolved` header — one the code still doesn't address is a Warning citing the finding next to the code location. If no audit exists, only the design comparison runs
   - **Escalation (one Info per change, Category `Security`)** — when the changed files touch auth, crypto, permissions, or secrets, recommend the `security-audit` skill for exhaustive analysis
   - **Scanner** — an already-installed secret scanner (e.g., `gitleaks`) may supplement the scan, run only with its redaction enabled. Never install, download, or update a scanner; a missing scanner produces no finding

9. **Run Regression Safety Checks (best-effort)**

   For changed files, check:
   - Do modifications to existing functions preserve their public interface?
   - Are existing callers still compatible with the changes?
   - Were existing tests modified or removed?

   These are Warning-level findings — flag potential regressions without being alarmist.

   **Scope:** Only check files touched by this change and their immediate callers.

10. **Detect regressions from prior validations**

    Before producing the final report, check if any prior validations in `changes/active/<name>/validations/` have resolved findings.

    **10a. Parse resolved findings from prior validations**
    - Look in `changes/active/<name>/validations/` for validation files with a `## Resolved` header
    - From each, extract finding IDs listed under `### Resolved` (e.g., `- VD-3: ...`)
    - Build a set of resolved finding IDs mapped to their source validation filename

    **10b. Compare against new findings**
    - For each finding in the new validation, check if its ID (e.g., `VD-3`) appears in the resolved set
    - A match indicates a regression — the issue was fixed but reappeared

    **10c. Generate Regressions section**
    - If regressions are found, insert a `### Regressions` section between `### Findings` and `### Coverage Metrics`
    - Format as a table:

    ```
    ### Regressions

    | ID | Description | Source Validation |
    |----|-------------|-------------------|
    | VD-3 | Missing tests for X | `2026-07-15T10-30-model.md` — was resolved, reappeared |
    ```

    - Classify each regression as a **Warning** severity
    - Include regressions in the overall warning count
    - If no regressions, skip the section

    **10d. No prior validations**
    - If no validation files exist, skip regression detection

11. **Produce structured report**

    Display the validation results:

    ```
    ## Validation Report: <change-name>

    **Model:** <model that performed the validation>
    **Artifacts checked:** <list of artifacts that were read>

    ### Summary
    - Errors: <count>
    - Warnings: <count>
    - Info: <count>

    ---

    ### Findings

    | ID | Category | Severity | Description | Evidence |
    |----|----------|----------|-------------|----------|
    | VD-1 | Spec compliance | Error | Requirement "User can export" not implemented | No code at `src/export.ts` matching spec requirement |
    | VD-2 | Test coverage | Warning | Edge case not tested | `tests/export.test.ts` — missing invalid input scenario |
    | ... | ... | ... | ... | ... |

    ### Coverage Metrics

    | Metric | Value |
    |--------|-------|
    | Total requirements | <count> |
    | Requirements satisfied | <count> (<percent>%) |
    | Requirements with tests | <count> (<percent>%) |
    | Executable tests passed | <count>/<total> (<percent>%) |
    | Full suite | Pass / Fail / Not run (present only when the regression gate is enabled) |
    | Tasks complete | <count>/<total> (<percent>%) |
    | Changed files examined | <count> |

    ---

    ### Verdict
    ```

    **Verdict rules:**
    - 0 errors → **Pass**: "Implementation validated. Ready for archive."
    - 0 errors, ≥1 warning → **Conditional**: "Proceed with caution. Review warnings before archiving."
    - ≥1 error → **Fail**: "Cannot proceed. Resolve errors before archiving."

12. **Persist the validation report**

    Save the structured output to a file:

    ```
    changes/active/<name>/validations/<timestamp>-<model>.md
    ```

    - Create the `validations/` directory if it doesn't exist
    - Timestamp format: `YYYY-MM-DDTHH-MM` in UTC, taken from `date -u +%Y-%m-%dT%H-%M` and never estimated, so the newest report sorts last whichever model wrote it (e.g., `2026-07-15T10-30`)
    - Model: short identifier (e.g., `claude-opus`, `gpt-4o`, `gemini-pro`)
    - Example: `changes/active/add-user-auth/validations/2026-07-15T10-30-claude-opus.md`

    Announce: "Validation saved to `<path>`"

13. **Offer follow-up actions**

    After displaying the report, frame this as a checkpoint — the user decides — and offer, in order:
    - "Fix the findings (continuing the implementation), then re-run the `validate-change` skill in a fresh session with a model that did not write the code."
    - "Run the `validate-change` skill again in a fresh session with a different model for a second opinion."
    - "Run the `archive-change` skill to archive (if Pass or Conditional verdict)."

**Output Examples**

**Pass verdict:**
```
## Validation Report: add-user-auth

**Model:** claude-sonnet
**Artifacts checked:** proposal.md, design.md, specs/user-auth/spec.md, tasks.md

### Summary
- Errors: 0
- Warnings: 1
- Info: 3

### Findings

| ID | Category | Severity | Description | Evidence |
|----|----------|----------|-------------|----------|
| VD-1 | Test coverage | Warning | Edge case not tested | `tests/auth.test.ts` — missing token expiry scenario |
| VD-2 | Code quality | Info | New dependency | `bcrypt` not in package.json |
| VD-3 | Task completion | Info | Task has no direct code change | Task 2.3 — documentation update |
| VD-4 | Executable: tests | Info | No executable test requirements declared | No Test Requirement blocks in spec files |

### Coverage Metrics

| Metric | Value |
|--------|-------|
| Total requirements | 5 |
| Requirements satisfied | 5 (100%) |
| Requirements with tests | 5 (100%) |
| Executable tests passed | 0/0 |
| Tasks complete | 7/7 (100%) |
| Changed files examined | 4 |

### Verdict
**Conditional** — Proceed with caution. Review warnings before archiving.
```

**Fail verdict:**
```
## Validation Report: add-data-export

**Model:** gpt-4o
**Artifacts checked:** proposal.md, design.md, specs/csv-export/spec.md, tasks.md

### Summary
- Errors: 6
- Warnings: 2
- Info: 1

### Findings

| ID | Category | Severity | Description | Evidence |
|----|----------|----------|-------------|----------|
| VD-1 | Spec compliance | Error | "Export supports pagination" not implemented | No pagination logic in `src/export.ts` |
| VD-2 | Test coverage | Error | No tests for CSV export | No test files found for `src/export.ts` |
| VD-3 | Task completion | Error | Task 3.2 incomplete | `tasks.md` line 15 — `- [ ]` still unchecked |
| VD-4 | Test coverage | Warning | Edge case not tested | `tests/utils.test.ts` — missing empty dataset scenario |
| VD-5 | Regression safety | Warning | Existing `formatDate` signature changed | `src/utils.ts:45` — added required `locale` param |
| VD-6 | Executable: tests | Error | Test command failed | `T-CSV-EXPORT-001` — exit 1; last 20 lines end with "1 failed, 4 passed" |
| VD-7 | Executable: suite | Error | Full suite failed | exit 1; last 20 lines end with "3 failed, 112 passed" |
| VD-8 | Security | Error | Secret in added line | `src/config.ts:12`, pattern type: credential-named assignment |

### Coverage Metrics

| Metric | Value |
|--------|-------|
| Total requirements | 8 |
| Requirements satisfied | 6 (75%) |
| Requirements with tests | 4 (50%) |
| Executable tests passed | 3/4 (75%) |
| Full suite | Fail |
| Tasks complete | 10/12 (83%) |
| Changed files examined | 5 |

### Verdict
**Fail** — Cannot proceed. Resolve errors before archiving.
```

**Guardrails**

- **Read-only** — Never modify code during validation. Flag issues; don't fix them.
- **Evidence-based** — Every finding must include specific evidence (file path, line reference, quoted text)
- **Stable IDs** — Finding IDs must be deterministic. Same input should produce same IDs on re-run.
- **Capped output** — Maximum 50 findings. Prioritize by severity. Summarize overflow.
- **Scope to change** — Only examine files touched by the change and their immediate dependencies. Don't audit the entire codebase.
- **Don't be prescriptive** — Focus on structural issues and spec gaps. Use Info level for subjective observations.
- **Handle missing artifacts gracefully** — If an artifact doesn't exist, note it but continue validating what's available.
- **Code quality is best-effort** — Basic checks only. Don't replace linters or type checkers.
- **Security check is best-effort and scoped to changed files** — Step 8b covers only the files the change touches and is a floor, not exhaustive vulnerability analysis. Exhaustive analysis belongs to the `security-audit` skill.
- **Never reproduce secret values** — A secrets finding's evidence is the file, line, and pattern type only. Never echo any part of the matched value in the report, the persisted validation file, or chat.
- **Regression safety is best-effort** — Check public interfaces and callers. Don't perform exhaustive impact analysis.
- **Declared-only execution** — Step 6b runs the block's `Command` verbatim from the Test Requirement block. Never synthesize, broaden, or edit a declared command. The Test Strategy's full-suite command is the sole opt-in exception to the never-broaden rule: it runs only when the regression gate is enabled (step 6c), once, and is never used to broaden a block run.
- **Read-only with respect to the codebase** — Running a block or the suite must never require installing a dependency or editing config or environment state; report the unmet prerequisite instead of changing anything. This also covers secret scanners: step 8b never installs, downloads, or updates one — an already-installed scanner may be used with redaction enabled only, and a missing scanner produces no finding.
- **Bounded execution** — The 120-second timeout and the 25-command cap are scoped to step 6b block commands: hard 120-second timeout per command (terminate; record an Error with partial output), at most 25 commands per execution, prioritized by spec order, remainder summarized. The opt-in full-suite run (step 6c) does not count against the cap and runs under a 600-second default timeout, overridable by `suite-timeout: <seconds>`.
- **Exit-code evidence** — Executable test and suite findings cite the exit code and the last 20 lines of output; skip detection uses the declared Pass criterion with per-runner-family skip markers.
- **Stable IDs for executable findings** — Executable findings use Category "Executable: tests" for block commands and "Executable: suite" for the full-suite run, both with the normal VD- sequence so regression detection continues to work.
- **Backward compatible** — Validation files without lifecycle headers function normally.
- **Header parsing is position-sensitive** — Only parse `## Resolved` headers at the very start of the file.

**Fluid Workflow Integration**

This skill supports the "actions on a change" model:

- **Can be invoked anytime** after implementation has begun
- **Pairs with the `apply-change` skill**: implement changes, then validate
- **Iterative**: Can be run multiple times as implementation progresses
- **Gates the `archive-change` skill**: Advises whether change is ready for archive
- **Non-destructive**: Read-only analysis — the validator itself never modifies code or artifacts. Step 6b runs the author's declared commands verbatim (declared-only execution: no installs, no config or environment edits by the validator); any side effects of a declared command are the author's, not the validator's
