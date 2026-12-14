/**
 * Base class for trigger handlers. Override only the events you need; each receives a
 * TriggerContext holding just the records this handler has not processed yet in the transaction.
 *
 * Register a handler with a Trigger_Handler__mdt record (object, class, order, error mode).
 */
public inherited sharing virtual class TriggerHandler {
    /**
     * By default a handler processes each record once per operation per transaction, so a
     * workflow, flow or another handler updating the same records does not run it again.
     * Return true to process every pass.
     */
    public virtual Boolean allowRecursion() {
        return false;
    }

    public virtual void beforeInsert(TriggerContext ctx) {
    }
    public virtual void beforeUpdate(TriggerContext ctx) {
    }
    public virtual void beforeDelete(TriggerContext ctx) {
    }
    public virtual void afterInsert(TriggerContext ctx) {
    }
    public virtual void afterUpdate(TriggerContext ctx) {
    }
    public virtual void afterDelete(TriggerContext ctx) {
    }
    public virtual void afterUndelete(TriggerContext ctx) {
    }
}
