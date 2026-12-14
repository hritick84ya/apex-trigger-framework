# How the framework works

```mermaid
flowchart TD
    T["AccountTrigger<br/>TriggerDispatcher.run()"] --> R["TriggerHandlerRegistry<br/>active Trigger_Handler__mdt<br/>for the object, by Order"]
    R --> C{"TriggerControl<br/>skip this handler?"}
    C -- "kill switch · disabled list ·<br/>bypass permission · bypass()" --> N[next handler]
    C -- run --> G["Recursion guard<br/>drop records already<br/>processed this transaction"]
    G --> H["Handler event method<br/>beforeInsert … afterUndelete"]
    H -- ok --> N
    H -- exception --> M{"Error_Mode__c"}
    M -- Throw --> L1["Log failure"] --> E["addError on the records<br/>save fails, clear message"]
    M -- "Log and Continue" --> S["Roll back the handler's<br/>own changes (savepoint)"] --> L2["Log failure<br/>retryable if TriggerRetryable"] --> N
    L1 & L2 --> P(["Trigger_Error__e<br/>publish immediately"])
    P --> X["Trigger_Error_Log__c"]
    X --> J["TriggerRetryJob<br/>retry() → Resolved / Retrying / Failed"]
```

## Pieces

| Piece | Type | Job |
| --- | --- | --- |
| `TriggerDispatcher` | Apex | Entry point. Runs the handlers for the current trigger. |
| `TriggerHandler` | Apex, virtual | Base class. Override `beforeInsert`, `afterUpdate` and the other events you need. |
| `TriggerContext` | Apex | The records and operation, plus `changed(field)`, `changedAny(fields)`, `oldVersion(record)`, `recordIds()`. |
| `TriggerHandlerRegistry` | Apex | Reads `Trigger_Handler__mdt`, filtered and sorted. No SOQL: custom metadata is cached. |
| `TriggerControl` | Apex | All the ways to skip a handler. |
| `TriggerLogger` | Interface | Where failures go: `PlatformEventTriggerLogger` (default), `DebugTriggerLogger`, `NebulaTriggerLogger` (optional). |
| `TriggerRetryable` | Interface | Opt-in for retries: `retry(Set<Id> recordIds)`. |
| `TriggerRetryJob` / `TriggerRetryScheduler` | Queueable / Schedulable | Retries logged failures. |
| `Trigger_Handler__mdt` | Custom metadata | Object, class, order, active, error mode, bypass permission. |
| `Trigger_Settings__c` | Hierarchy custom setting | Kill switch, disabled handlers, logger choice, max retries. Org, profile or user level. |
| `Trigger_Error__e` | Platform event | Carries a failure out of a transaction that is about to roll back. |
| `Trigger_Error_Log__c` | Custom object | The failure record that people review and the retry job processes. |

## Skipping a handler

`TriggerControl.shouldSkip` checks, in order:

1. `TriggerControl.bypassAll()` was called in this transaction
2. `Trigger_Settings__c.Disable_All_Triggers__c` for the user, their profile or the org
3. the user has the `Bypass_All_Triggers` custom permission (permission set **Trigger Bypass All**)
4. `Trigger_Settings__c.Disabled_Handlers__c` lists the class
5. `TriggerControl.bypass('<Class>')` was called in this transaction
6. the user has the handler's own `Bypass_Permission__c`

An unknown permission name counts as "not granted", so a typo never blocks saves.

## Recursion

By default each handler processes each record **once per operation per transaction**. Records are marked *before* the handler runs, because DML inside the handler fires the trigger again before the handler returns. In Log and Continue mode a failed handler's records are unmarked, since its work was rolled back. Override `allowRecursion()` to return `true` when a handler must see every pass.

Records in `before insert` have no Id, so they are never filtered.

## Errors

| | Throw (default) | Log and Continue |
| --- | --- | --- |
| Use for | Validation, data integrity | Side effects: roll-ups, sync, notifications |
| The save | Fails. Each record gets `Could not save: <message> [<Handler>]` | Succeeds |
| The handler's own changes | Roll back with the save | Roll back to a savepoint taken before the handler |
| Logged | Yes | Yes |
| Retry | No: the records were never saved | Yes, when the handler implements `TriggerRetryable` and the records have Ids |

Configuration mistakes (a class that does not exist or does not extend `TriggerHandler`) always fail loudly with a message naming the metadata record. They are bugs, not runtime failures.

## Logging

`PlatformEventTriggerLogger` publishes `Trigger_Error__e`, which is set to **Publish Immediately**. The event is delivered even when the transaction that published it rolls back, which ordinary inserts are not. `TriggerErrorEventTrigger` saves it as a `Trigger_Error_Log__c` record in a new transaction.

Choose another logger with `Trigger_Settings__c.Logger_Class__c`. A wrong class name falls back to `DebugTriggerLogger`, so a setting mistake never hides the original failure.

## Retry

`TriggerRetryJob` takes up to 20 logs with status `New` or `Retrying`, calls `retry()` with the failed record Ids, and sets each log to:

- `Resolved`: the retry succeeded
- `Retrying`: it failed and will run again
- `Failed`: `Max_Retry_Attempts__c` (default 3) was reached

Each retry runs inside its own savepoint, so a failed retry leaves no half-done work. When a batch is full, the job chains another run.

## Limits and costs

- Custom metadata reads are cached: **0 SOQL** per handler lookup.
- Log and Continue takes a savepoint per handler call, which counts as one DML statement.
- Logging publishes one platform event per failure.
- The recursion guard keeps Ids in a static map for the transaction. Call `TriggerDispatcher.resetRecursionGuard()` in long jobs that save the same records on purpose.
