# Runner: opencode

Reaches any provider configured in the OpenCode CLI, headless, using the read-only config shipped in this folder: `reviewer-config.json`.

Checked on opencode v2.5.1. In a trap project whose own settings, hooks, MCP servers, and agent config tried to allow editing, shell, and network, all three were denied and no project hook or MCP server started. In a second trap project, reads of credential files and of paths outside the project were denied, except through symlinks (see Limits).

## Invocation

```
OPENCODE_CONFIG=<this folder>/reviewer-config.json \
OPENCODE_DISABLE_PROJECT_CONFIG=1 \
opencode run --standalone --model <provider/model> --agent reviewer --format json \
  < <prompt-file>
```

- `--standalone` is required: without it the CLI talks to the background service, and the environment settings below are ignored — the project's own configuration would then apply.
- `OPENCODE_CONFIG` points the CLI at the shipped config, and `OPENCODE_DISABLE_PROJECT_CONFIG=1` turns project configuration off — the project's own agent config, MCP servers, and permissions do not apply to the reviewer.
- `<provider/model>` is the model name in the runner's own vocabulary, passed as a separate argument — never inside a command string.
- `<prompt-file>` holds the review prompt; the CLI reads it from stdin, so the prompt is passed as data. Never pass the prompt as an argument: it can carry diffs and test output, and project text must not reach the shell. Write the file outside the project, so the before-and-after file check stays clean, and delete it after the review.
- `--agent reviewer` selects the shipped agent.
- `--format json` makes the output machine-readable; the primary extracts the report text from it.

## The shipped config

`reviewer-config.json` holds a top-level ordered `permissions` ruleset. The **last matching rule wins**, so the order is:

1. deny everything (`*`) — this also covers MCP tools and any tool a later version adds
2. allow the read tools: `read`, `glob`, `list`
3. deny by name, as a second layer: `edit`, `write`, `patch`, `bash`, `shell`, `webfetch`, `websearch`, `execute`, `codemode`, `task`, `subagent`, and `grep`
4. deny paths outside the project (`external_directory`) and reads of credential files: `.env`, `.env.*`, `*.pem`, `*.key`, `id_rsa*`, `*.p12`, `*.pfx`

An allow rule placed **after** a deny re-opens what the deny closed. `grep` is denied because its permission does not check which files it searches: in the trial it printed the contents of files that `read` refused. Agent-level `tools`/`permission` maps were verified not to enforce the deny set on this version; the top-level ruleset does.

## Limits

- **Symlinks are followed.** A link inside the project to a credential file, or to a path outside the project, is readable despite the deny rules. Before starting this runner, list the project's symlinks and resolve each one. If any resolves to a credential file or outside the project, do not start this runner: treat the review as failed and apply the fallback rules with a different runner, since another model here has the same limit.
- **The user's global configuration still loads**, because it holds their providers. MCP servers defined there may start, but the reviewer is denied their tools.

## Rules

- Never edit `reviewer-config.json` per project, remove a deny rule, or add a tool to it — the deny set is fixed.
- Never add `--auto` or any option that auto-approves permissions.
- The CLI uses its own existing logins per provider. If a provider is not logged in, setup tells the user to log in with that tool; the launcher stores nothing.
- The report as text is the review's only output; the primary saves it. A non-zero exit or output that is not a report counts as a failed review, and the fallback rules apply.