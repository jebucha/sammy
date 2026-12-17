# Spec Delta: <capability-name>

<!-- One delta file per capability: changes/active/<name>/specs/<capability>/spec.md.
     Keep only the operation sections you need; delete the rest.
     Requirement names do not change when a requirement is modified — the delta
     carries the full new text of each touched requirement. -->

## Purpose

<why this capability changes; one or two sentences>

## ADDED Requirements

### Requirement: <Requirement Name>
The system SHALL <measurable, observable statement of behavior>.

#### Scenario: <happy path>
- **WHEN** <trigger>
- **THEN** <expected outcome>

**Test Requirement**
- **ID:** T-<CAPABILITY-UPPERCASE>-001
- **File:** <test file path>::<test id>
- **Command:** <runnable invocation from the project root>
- **Pass:** exit code 0

#### Scenario: <edge case or failure>
- **WHEN** <bad input or failure trigger>
- **THEN** <expected outcome>

## MODIFIED Requirements

### Requirement: <existing Requirement Name>
<full replacement text of the existing requirement>

#### Scenario: <scenario>
- **WHEN** <trigger>
- **THEN** <expected outcome>

## REMOVED Requirements

### Requirement: <existing Requirement Name>
**Reason**: <why it is removed>
**Migration**: <what replaces it, or "none">

## RENAMED Requirements

- **FROM:** `### Requirement: <old name>`
- **TO:** `### Requirement: <new name>`