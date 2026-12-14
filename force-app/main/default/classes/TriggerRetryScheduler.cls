/**
 * Schedules TriggerRetryJob. Salesforce does not allow one class to be both Queueable and
 * Schedulable, so this small class starts the queueable job on a schedule:
 *
 *   System.schedule('Trigger retries', '0 0 * * * ?', new TriggerRetryScheduler());
 */
public with sharing class TriggerRetryScheduler implements Schedulable {
    public void execute(SchedulableContext context) {
        System.enqueueJob(new TriggerRetryJob());
    }
}
