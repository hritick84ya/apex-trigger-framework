# 1. Handler configuration lives in Custom Metadata

- Status: accepted
- Date: 2026-12-14

## Context

Handlers must be added, reordered and switched off. Options: hard-code the list in each trigger or a handler factory, use a Custom Setting, or use Custom Metadata.

## Decision

`Trigger_Handler__mdt`, one record per handler: object, class, order, active, error mode, bypass permission.

## Consequences

- Admins can reorder or deactivate a handler in Setup without a deploy, and the change can still be deployed between orgs like code.
- Reads are cached by the platform: no SOQL per trigger.
- Records are visible in tests, so tests run against the real configuration by default. `TriggerHandlerRegistry.testConfigs` lets a test replace it.
- A wrong class name is only caught at runtime. The dispatcher fails loudly with the record name, and CI checks that every configured class exists.
