<div align="center">

<img src="docs/assets/hero.svg" alt="apex-trigger-framework: configurable Salesforce trigger framework with error logging and retry" width="100%"/>

[![CI](https://github.com/hritick84ya/apex-trigger-framework/actions/workflows/ci.yml/badge.svg)](https://github.com/hritick84ya/apex-trigger-framework/actions/workflows/ci.yml)
![Salesforce API](https://img.shields.io/badge/Salesforce%20API-66.0-00A1E0?logo=salesforce&logoColor=white)
![Apex tests](https://img.shields.io/badge/Apex%20tests-23%20passing-2E844A)
![Coverage](https://img.shields.io/badge/coverage-98%25-2E844A)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**A small trigger framework for real orgs: one-line triggers, handlers configured without deploys, and failures that are logged and retried instead of lost.**

[Quick start](#-quick-start) · [How it works](docs/design.md) · [Add a handler](docs/adding-a-handler.md) · [Decisions](docs/adr)

</div>

---

## ✨ Why another trigger framework

Most frameworks solve "one trigger per object" and stop. The problems that hurt in production come after that:

- 🔁 **Recursion guards that drop records.** A static `hasRun` flag silently skips the second batch of a 400-record load. This framework tracks **each record per handler and operation**, so every batch is processed exactly once.
- 💥 **Errors that vanish.** A failure that rolls back the transaction also rolls back any log you wrote. Here failures go out through a **Publish Immediately platform event**, so they're recorded even when the save fails.
- 🧯 **Side effects that block saves.** A roll-up that fails because the parent is locked shouldn't stop users saving the child. Mark that handler **Log and Continue**: its work rolls back to a savepoint, the save goes through, and the failure is **retried** later.
- 🎛️ **Switching things off means a deploy.** Order, on/off, error mode and bypass permission live in **Custom Metadata**, with a kill switch and per-user bypass in a **Custom Setting**.

## 🧩 Features

| | |
| --- | --- |
| **One-line triggers** | `TriggerDispatcher.run();` for every event; handlers decide what they need |
| **Configuration** | `Trigger_Handler__mdt`: object, class, order, active, error mode, bypass permission |
| **Helpers** | `ctx.changed(field)`, `ctx.changedAny(fields)`, `ctx.oldVersion(record)`, `ctx.recordIds()` |
| **Six ways to skip** | Org/profile/user kill switch · disabled-handler list · `Bypass_All_Triggers` permission · per-handler permission · `TriggerControl.bypass()` · `bypassAll()` |
| **Recursion guard** | Per handler, operation and record; opt out with `allowRecursion()` |
| **Two error modes** | **Throw**: the save fails with `Could not save: … [Handler]`. **Log and Continue**: the save succeeds and the failure is logged. |
| **Logging that survives rollback** | `Trigger_Error__e` → `Trigger_Error_Log__c`, with a **Trigger Error Logs** tab and a "Needs attention" list view |
| **Retry** | Handlers implement `TriggerRetryable`; `TriggerRetryJob` retries with max attempts: Resolved / Retrying / Failed |
| **Pluggable logger** | Platform event (default), debug log only, or [Nebula Logger](optional/nebula/NebulaTriggerLogger.cls) (optional; untested here, as it needs the Nebula package) |
| **Examples** | `AccountHandler` (normalise website and phone, Throw) and `OpportunityHandler` (open-pipeline roll-up, Log and Continue, retryable) |

## 🚀 Quick start

```bash
git clone https://github.com/hritick84ya/apex-trigger-framework.git
cd apex-trigger-framework
sf org login web --alias my-org
scripts/setup.sh my-org --schedule-retries
```

The script:
- deploys everything and runs the 23 tests
- assigns you **Trigger Framework Admin**
- backfills the example roll-up
- schedules hourly retries

Then:

1. Edit an Account website to `WWW.Example.com/`. It saves as `https://www.example.com`.
2. Open the **Open Pipeline** field on an Account with open opportunities.
3. Check the **Trigger Error Logs** tab, which should be empty for now.

To use only the framework, delete the two example handlers, their triggers, their `Trigger_Handler__mdt` records and `Account.Open_Pipeline__c` before deploying.

## 🛠️ Write a handler

```apex
public inherited sharing class InvoiceHandler extends TriggerHandler {
    public override void beforeUpdate(TriggerContext ctx) {
        for (SObject row : ctx.changed(Invoice__c.Status__c)) {
            Invoice__c inv = (Invoice__c) row;
            if (inv.Status__c == 'Paid') {
                inv.Paid_On__c = Date.today();
            }
        }
    }
}
```

Register it with a `Trigger_Handler__mdt` record. The full walkthrough, including retryable side effects and tests, is in [docs/adding-a-handler.md](docs/adding-a-handler.md).

## 🧯 When a handler fails

```mermaid
flowchart LR
    H[Handler throws] --> M{Error mode}
    M -- Throw --> A["Save fails<br/>Could not save: … [Handler]"]
    M -- Log and Continue --> S["Handler's work rolled back<br/>save continues"]
    A & S --> E(["Trigger_Error__e<br/>publish immediately"]) --> L[Trigger_Error_Log__c]
    L --> R["TriggerRetryJob<br/>Resolved · Retrying · Failed"]
```

The log keeps:
- handler, object and operation
- record Ids
- exception type, message and stack trace
- the user whose save failed
- retry attempts and status

## 🎛️ Switching handlers off

| Need | Do this |
| --- | --- |
| Data migration, all triggers off | `Trigger_Settings__c` → **Disable All Triggers**, at org, profile or user level |
| Integration user skips everything | Assign the **Trigger Bypass All** permission set |
| One handler off for everyone | Untick **Active** on its `Trigger_Handler__mdt` record |
| One handler off for some users | Its **Bypass Permission** field + a permission set with that custom permission |
| Skip a handler inside Apex | `TriggerControl.bypass('AccountHandler'); … TriggerControl.clearBypass('AccountHandler');` |

## 🧪 Tests

**23 Apex tests**, 98% coverage. They include:

- every trigger event, in configured order
- **200-record** bulk inserts and roll-ups
- recursion
- all six bypass paths
- configuration errors that must fail loudly
- Throw mode: the log **survives a rolled-back save**
- Log and Continue: the handler's partial work **rolls back** and the save succeeds
- retries that succeed, keep failing and give up
- the scheduler
- logger fallback

The test suite injects its own handlers through `TriggerHandlerRegistry.testConfigs`, so it never depends on the deployed configuration.

## 📐 Design decisions

Each decision has a short ADR in [docs/adr](docs/adr):

1. [Configuration in Custom Metadata](docs/adr/0001-configuration-in-custom-metadata.md)
2. [Two error modes](docs/adr/0002-two-error-modes.md)
3. [Logging through a Publish Immediately platform event](docs/adr/0003-log-through-platform-events.md)
4. [A pluggable logger](docs/adr/0004-pluggable-logger.md)
5. [A recursion guard per record](docs/adr/0005-recursion-guard-per-record.md)

## 📁 Project layout

```
force-app/main/default/
├── classes/          TriggerDispatcher, TriggerHandler, TriggerContext, TriggerControl,
│                     TriggerHandlerRegistry, loggers, TriggerRetryJob, examples, tests
├── triggers/         AccountTrigger, OpportunityTrigger (one line each), TriggerErrorEventTrigger
├── objects/          Trigger_Handler__mdt, Trigger_Settings__c, Trigger_Error__e,
│                     Trigger_Error_Log__c, Account.Open_Pipeline__c (example)
├── customMetadata/   handler records for the two examples
└── permissionsets/   Trigger Framework Admin, Trigger Bypass All
optional/nebula/      NebulaTriggerLogger (needs Nebula Logger; not compiled or tested in this repo)
docs/                 design, how-to, ADRs
```

## 📄 License

[MIT](LICENSE)
