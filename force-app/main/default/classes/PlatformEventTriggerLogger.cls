/**
 * Default logger. Publishes a Trigger_Error__e event, which is set to Publish Immediately, so it
 * is delivered even when the failed transaction rolls back. TriggerErrorEventTrigger turns each
 * event into a Trigger_Error_Log__c record.
 */
public inherited sharing class PlatformEventTriggerLogger implements TriggerLogger {
    private static final Integer MAX_LONG_TEXT = 131072;
    private static final Integer MAX_MESSAGE = 32768;

    public void logFailure(TriggerFailure failure) {
        Database.SaveResult result = EventBus.publish(new Trigger_Error__e(
            Handler__c = failure.handlerClass.left(255),
            SObject__c = failure.sObjectName.left(80),
            Operation__c = failure.operation.left(40),
            Exception_Type__c = failure.exceptionType == null ? null : failure.exceptionType.left(255),
            Record_Ids__c = String.join(failure.recordIds, ',').left(MAX_LONG_TEXT),
            Message__c = failure.message == null ? null : failure.message.left(MAX_MESSAGE),
            Stack_Trace__c = failure.stackTrace == null ? null : failure.stackTrace.left(MAX_MESSAGE),
            Retryable__c = failure.retryable,
            User_Id__c = failure.userId
        ));
        if (!result.isSuccess()) {
            System.debug(LoggingLevel.ERROR, 'Could not publish Trigger_Error__e: ' + result.getErrors() + ' / ' + failure.summary());
        }
    }
}
