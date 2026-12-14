# 5. Recursion guard per handler, operation and record

- Status: accepted
- Date: 2026-12-14

## Context

A common pattern, a static `Boolean hasRun`, blocks the second batch of a 400-record save and every later save in the same transaction. Not guarding at all lets workflows, flows and handlers that update their own records loop until "maximum trigger depth exceeded".

## Decision

The dispatcher tracks record Ids per handler and operation. Records are marked before the handler runs, because the handler's own DML re-fires the trigger first. In Log and Continue mode, records whose handler failed are unmarked. Handlers can opt out with `allowRecursion()`.

## Consequences

- Second and later batches of a large save are processed normally.
- A record updated twice in one transaction by unrelated logic is processed once per handler. Usually that is the intent; when it is not, override `allowRecursion()` or call `TriggerDispatcher.resetRecursionGuard()`.
- Records in `before insert` have no Id and are never filtered.
