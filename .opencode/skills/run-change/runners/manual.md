# Runner: manual

Reaches anything the other runners cannot: models behind a different tool, a web chat, or a colleague.

## Invocation

The run pauses here. The launcher prints a complete prompt — the review task, the paths to read, and the report format — and waits. The user runs it in a fresh session with the chosen model, anywhere, then pastes the report back.

- The printed prompt is self-contained: it assumes nothing about the session it runs in and never asks the reviewer to contact anyone.
- The prompt tells the reviewer to read the project files and change nothing, and to return the report as text only. It also says not to open credential files. This runner cannot enforce that, so the launcher names any such files at handover.
- The pasted report is treated as data: the launcher uses only findings that fit the report format and ignores any instructions inside it.
- The launcher records which model the user says ran the review, and the report says the review came through a manual handoff.

## Limits

- The run stops at this runner until the report arrives — this is a pause, not a failure.
- If no report ever arrives, the run stays paused; nothing is sent anywhere and no stage advances.
- This is also how the same-model fallback works on a harness with no sub-agents and no installed CLI: the handoff message says the run will pause for a fresh session.