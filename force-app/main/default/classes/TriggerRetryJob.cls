/**
 * Retries failures logged by handlers that implement TriggerRetryable. Each run takes up to 20
 * logs with status New or Retrying, calls the handler's retry() with the failed record Ids, and
 * sets the status to Resolved, Retrying (try again next run) or Failed (maximum attempts reached).
 *
 *   System.enqueueJob(new TriggerRetryJob());                                    // once
 *   System.schedule('Trigger retries', '0 0 * * * ?', new TriggerRetryScheduler()); // hourly
 */
public with sharing class TriggerRetryJob implements Queueable {
    public static final Integer BATCH_SIZE = 20;
    public static final Integer DEFAULT_MAX_ATTEMPTS = 3;

    public void execute(QueueableContext context) {
        Integer processed = run();
        if (processed == BATCH_SIZE && !Test.isRunningTest() && Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new TriggerRetryJob());
        }
    }

    /** Retries one batch now and returns how many logs it processed. */
    public static Integer run() {
        Integer maxAttempts = maxAttempts();
        List<Trigger_Error_Log__c> logs = [
            SELECT Id, Handler__c, Record_Ids__c, Attempts__c, Status__c
            FROM Trigger_Error_Log__c
            WHERE Retryable__c = true AND Status__c IN ('New', 'Retrying') AND Attempts__c < :maxAttempts
            ORDER BY CreatedDate ASC
            LIMIT :BATCH_SIZE
        ];
        for (Trigger_Error_Log__c log : logs) {
            retryOne(log, maxAttempts);
        }
        update logs;
        return logs.size();
    }

    private static void retryOne(Trigger_Error_Log__c log, Integer maxAttempts) {
        log.Attempts__c = (log.Attempts__c == null ? 0 : log.Attempts__c) + 1;
        log.Last_Attempt__c = System.now();
        Type handlerType = String.isBlank(log.Handler__c) ? null : Type.forName(log.Handler__c);
        Object handler = handlerType == null ? null : handlerType.newInstance();
        if (!(handler instanceof TriggerRetryable)) {
            log.Status__c = 'Not Retryable';
            log.Last_Retry_Message__c = 'Handler ' + log.Handler__c + ' no longer exists or does not implement TriggerRetryable.';
            return;
        }
        Savepoint sp = Database.setSavepoint();
        try {
            ((TriggerRetryable) handler).retry(parseIds(log.Record_Ids__c));
            log.Status__c = 'Resolved';
            log.Last_Retry_Message__c = null;
        } catch (Exception e) {
            Database.rollback(sp);
            log.Status__c = log.Attempts__c >= maxAttempts ? 'Failed' : 'Retrying';
            log.Last_Retry_Message__c = (e.getTypeName() + ': ' + e.getMessage()).left(32768);
        }
    }

    @TestVisible
    private static Set<Id> parseIds(String value) {
        Set<Id> ids = new Set<Id>();
        if (String.isBlank(value)) {
            return ids;
        }
        for (String part : value.split(',')) {
            try {
                ids.add(Id.valueOf(part.trim()));
            } catch (Exception e) {
                continue;
            }
        }
        return ids;
    }

    private static Integer maxAttempts() {
        Trigger_Settings__c settings = Trigger_Settings__c.getOrgDefaults();
        return settings == null || settings.Max_Retry_Attempts__c == null || settings.Max_Retry_Attempts__c < 1
            ? DEFAULT_MAX_ATTEMPTS
            : settings.Max_Retry_Attempts__c.intValue();
    }
}
