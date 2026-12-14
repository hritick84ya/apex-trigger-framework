/**
 * Optional logger for orgs that use Nebula Logger (https://github.com/jongpie/NebulaLogger).
 * Not deployed by default because it needs the Nebula package. To use it:
 *   1. Install Nebula Logger.
 *   2. Deploy this folder: sf project deploy start --source-dir optional/nebula
 *   3. Set Trigger_Settings__c.Logger_Class__c to NebulaTriggerLogger.
 * Nebula saves through its own platform event, so entries also survive rollback. Retries are
 * not available with this logger (they need Trigger_Error_Log__c records).
 */
public inherited sharing class NebulaTriggerLogger implements TriggerLogger {
    public void logFailure(TriggerFailure failure) {
        Logger.error(failure.summary() + '\nRecord Ids: ' + String.join(failure.recordIds, ', ') + '\n' + failure.stackTrace)
            .addTag('trigger-framework')
            .addTag(failure.handlerClass);
        Logger.saveLog();
    }
}
