# Design: <change-name-kebab-case>

## Context

<what the change touches and why the approach below fits the codebase>

## Goals / Non-Goals

**Goals:**
- <goal>

**Non-Goals:**
- <what this change deliberately does not do>

## Decisions

### 1. <Decision title>
<the decision and its rationale>

## Risks / Trade-offs

- <risk> → <mitigation>

## Migration Plan

<rollout or rollback notes, or "none needed">

## Test Strategy

**Runner:** <test framework or runner, e.g. bash, pytest, jest>
**Full-suite command:** `<command that runs the whole suite from the project root>`
**Prerequisites:**
- `cmd: <probe command that must exit 0>`

<!-- Prerequisites are typed and machine-checkable: `env: <VAR>`, `file: <path>`,
     or `cmd: <probe>`. Do not add `regression:` or `suite-timeout:` fields —
     both are author-set only and are never written by a workflow skill. -->