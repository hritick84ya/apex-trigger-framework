/**
 * Saves Trigger_Error__e events as Trigger_Error_Log__c records. Runs as the Automated Process
 * user in its own transaction, after the failed one has finished.
 */
public without sharing class TriggerErrorEventHandler {
    public static void saveLogs(List<Trigger_Error__e> events) {
        List<Trigger_Error_Log__c> logs = new List<Trigger_Error_Log__c>();
        for (Trigger_Error__e event : events) {
            Id userId = null;
            try {
                userId = String.isBlank(event.User_Id__c) ? null : Id.valueOf(event.User_Id__c);
            } catch (Exception e) {
                userId = null;
            }
            logs.add(new Trigger_Error_Log__c(
                Handler__c = event.Handler__c,
                SObject__c = event.SObject__c,
                Operation__c = event.Operation__c,
                Exception_Type__c = event.Exception_Type__c,
                Record_Ids__c = event.Record_Ids__c,
                Message__c = event.Message__c,
                Stack_Trace__c = event.Stack_Trace__c,
                Retryable__c = event.Retryable__c,
                Running_User__c = userId,
                Attempts__c = 0,
                Status__c = event.Retryable__c ? 'New' : 'Not Retryable'
            ));
        }
        Database.insert(logs, false);
    }
}
