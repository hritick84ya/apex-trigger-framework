/**
 * Where failures go. Choose the implementation in Trigger_Settings__c.Logger_Class__c:
 *  - PlatformEventTriggerLogger (default): Trigger Error Log records, survive rollback, retryable
 *  - DebugTriggerLogger: debug log only, no records (no retry)
 *  - NebulaTriggerLogger: Nebula Logger (optional/nebula, needs the Nebula package)
 */
public interface TriggerLogger {
    void logFailure(TriggerFailure failure);
}
