# 4. The logger is pluggable

- Status: accepted
- Date: 2026-12-14

## Context

Many orgs already use a logging framework, such as Nebula Logger, and do not want a second log object. Others want no log records at all.

## Decision

A `TriggerLogger` interface, chosen by `Trigger_Settings__c.Logger_Class__c`:

- `PlatformEventTriggerLogger` (default): `Trigger_Error_Log__c` records, retry supported
- `DebugTriggerLogger`: debug log only
- `NebulaTriggerLogger`: in `optional/nebula`, deployed only when Nebula Logger is installed

## Consequences

- Teams keep one place for logs.
- Retry depends on `Trigger_Error_Log__c`, so it works only with the default logger.
- A wrong class name falls back to `DebugTriggerLogger`, so a setting mistake never hides the original failure.
