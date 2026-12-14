# 3. Log failures through a Publish Immediately platform event

- Status: accepted
- Date: 2026-12-14

## Context

The failures most worth logging are the ones that roll back the transaction. An `insert` of a log record in that transaction rolls back with it, leaving no trace.

## Decision

`PlatformEventTriggerLogger` publishes `Trigger_Error__e` with publish behaviour **Publish Immediately**, which is delivered even if the transaction rolls back. A trigger on the event saves it as `Trigger_Error_Log__c` in a separate transaction.

## Consequences

- Failures in Throw mode are still recorded.
- Log records appear asynchronously (usually within seconds) and are created by the Automated Process user; `Running_User__c` keeps the real user.
- Each failure uses one event from the org's daily platform event allocation.
