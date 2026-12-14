# Add a handler

## 1. The trigger (once per object)

```apex
trigger InvoiceTrigger on Invoice__c (before insert, before update, before delete,
        after insert, after update, after delete, after undelete) {
    TriggerDispatcher.run();
}
```

List every event, even unused ones. Which handler methods run is decided by configuration, so you never edit the trigger again.

## 2. The handler

```apex
public inherited sharing class InvoiceTotalsHandler extends TriggerHandler {
    public override void beforeUpdate(TriggerContext ctx) {
        for (SObject row : ctx.changed(Invoice__c.Status__c)) {
            Invoice__c inv = (Invoice__c) row;
            Invoice__c old = (Invoice__c) ctx.oldVersion(inv);
            // ...
        }
    }
}
```

- Override only the events you need.
- Work on `ctx.changed(...)` or `ctx.changedAny(...)` instead of every record: cheaper, and it avoids surprises when other automation updates records.
- Cast each record (`(Invoice__c) row`), not the list. Casting a `List<SObject>` to `List<Invoice__c>` fails at runtime.
- Keep queries and DML outside loops. The dispatcher hands you the whole batch (up to 200 records).

## 3. Register it

Setup → Custom Metadata Types → **Trigger Handler** → Manage Records → New. Or add a file:

```xml
<!-- customMetadata/Trigger_Handler.Invoice_Totals.md-meta.xml -->
<CustomMetadata xmlns="http://soap.sforce.com/2006/04/metadata"
        xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
    <label>Invoice: totals</label>
    <protected>false</protected>
    <values><field>SObject__c</field><value xsi:type="xsd:string">Invoice__c</value></values>
    <values><field>Handler_Class__c</field><value xsi:type="xsd:string">InvoiceTotalsHandler</value></values>
    <values><field>Order__c</field><value xsi:type="xsd:double">20</value></values>
    <values><field>Active__c</field><value xsi:type="xsd:boolean">true</value></values>
    <values><field>Error_Mode__c</field><value xsi:type="xsd:string">Throw</value></values>
</CustomMetadata>
```

## 4. Make side effects retryable (optional)

When the handler updates other records (roll-ups, integrations), set **Error Mode** to `Log and Continue` and implement `TriggerRetryable`:

```apex
public without sharing class InvoiceRollupHandler extends TriggerHandler implements TriggerRetryable {
    public override void afterInsert(TriggerContext ctx) { recalc(ctx.recordIds()); }
    public void retry(Set<Id> invoiceIds) { recalc(invoiceIds); }   // must be safe to run twice
    private static void recalc(Set<Id> invoiceIds) { /* ... */ }
}
```

`retry()` receives the Ids from the failed batch, deleted records included. Query with `ALL ROWS` when you need them.

## 5. Test it

```apex
@IsTest
static void totalsAreUpdated() {
    insert new Invoice__c(/* ... */);   // runs through the deployed metadata record
    // assert ...
}
```

To test the handler alone, inject its configuration and nothing else:

```apex
TriggerHandlerRegistry.testConfigs = new List<Trigger_Handler__mdt>{
    new Trigger_Handler__mdt(SObject__c = 'Invoice__c', Handler_Class__c = 'InvoiceTotalsHandler',
        Order__c = 1, Active__c = true, Error_Mode__c = 'Throw')
};
```

`TriggerHandlerRegistry.testConfigs` is `@TestVisible`, so this works only from test classes.
