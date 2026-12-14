# 2. Two error modes: Throw and Log and Continue

- Status: accepted
- Date: 2026-12-14

## Context

Some handler failures must stop the save (an invalid value). Others must not: if a roll-up on the parent fails because the parent is locked, users should still be able to save the child.

## Decision

`Error_Mode__c` per handler:

- **Throw** (default): log, then `addError` on the batch so the save fails with `Could not save: <message> [<Handler>]`.
- **Log and Continue**: roll back the handler's own work to a savepoint, log the failure (as retryable when possible), and let the save continue.

## Consequences

- The choice is explicit and visible in configuration, not buried in try/catch blocks.
- Log and Continue costs a savepoint (one DML statement) per call.
- Data can be temporarily inconsistent in Log and Continue mode, which is why it pairs with logging and retry.
