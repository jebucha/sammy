# Runner: native

Reaches the harness's own sub-agents. No CLI is involved.

## Invocation

Start a fresh sub-agent of this session with the review prompt. Where the harness supports choosing a model for a sub-agent, pass the configured model name; where it does not, the sub-agent runs the session's model and the report must say the review was not cross-model.

- The review prompt is passed as the sub-agent's task data — never built into a command string.
- The sub-agent gets read access to the project only: the prompt states it must not modify any project file, and the launcher verifies this with the before-and-after file check.
- The prompt tells the sub-agent not to open credential files. This runner cannot enforce that, so the launcher names any such files at handover when the sub-agent uses another provider.
- The sub-agent returns its report as text; the primary saves it. Sub-agents may be unable to start further sub-agents or to ask the user questions, so the prompt must be self-contained and must never rely on the reviewer asking anything.

## Limits

- One provider only: whatever models the harness's sub-agents can reach.
- If the harness has no sub-agents at all, `native` is unavailable — setup detects this, and the same-model fallback uses a `manual` handoff instead: the run pauses and the user runs the printed prompt in a fresh session.