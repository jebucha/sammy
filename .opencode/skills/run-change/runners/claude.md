# Runner: claude

Reaches Claude models through the Claude Code CLI, headless.

Checked on Claude Code 2.1.345. In a trap project whose own settings, hooks, and MCP servers tried to allow editing, shell, and network, all three were denied, and no project hook or MCP server started.

## Invocation

```
claude --print \
  --model <model> \
  --tools "Read,Grep,Glob" \
  --disallowedTools "Read(**/.env)" "Read(**/.env.*)" "Read(**/*.pem)" "Read(**/*.key)" "Read(**/id_rsa*)" "Read(**/*.p12)" "Read(**/*.pfx)" \
  --restricted \
  --strict-mcp-config \
  --no-session-persistence \
  < <prompt-file>
```

- `<prompt-file>` holds the review prompt; the CLI reads it from stdin, so the prompt is passed as data and never interpolated into a command string. `<model>` is a separate argument, never inside a command string.
- `--print` runs headless and prints the report to stdout; the primary captures it.
- `--tools "Read,Grep,Glob"` limits the session to read tools — no file edits, no shell, no code execution.
- `--disallowedTools` blocks credential files. In a trap project, `Read`, `Grep`, and `Glob` all withheld them, including through a symlink.
- `--restricted` removes the built-in command-running and code-running tools and WebFetch, ignores user, project, and local settings files — so a cloned project's own hooks (defined in project settings) do not run — confines the file tools to the working directories, and refuses permission bypass. Managed (organization policy) settings still apply and are outside this skill's control.
- `--strict-mcp-config` uses only the MCP servers named in `--mcp-config`; the launcher passes none, so no project or global MCP server starts.
- `--no-session-persistence` keeps the review session off disk.

## Rules

- Never add `--dangerously-skip-permissions`, `--allow-dangerously-skip-permissions`, or any option that bypasses permission checks.
- Never remove a `--disallowedTools` entry.
- Never add `--allowedTools` entries beyond the read-only set above, and never pass `--settings` pointing at project files.
- The CLI uses its own existing login. If it is installed but not logged in, setup tells the user to log in with that tool; the launcher stores nothing.
- The report comes back as text — the report as text is the review's only output; the primary saves it. If the CLI exits non-zero or returns something that is not a report, the review counts as failed and the fallback rules apply.