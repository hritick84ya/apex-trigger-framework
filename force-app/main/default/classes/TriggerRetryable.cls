/**
 * Implement on a handler whose error mode is "Log and Continue" to let TriggerRetryJob
 * re-run failed work. Receives the Ids of the records in the failed batch (deleted records
 * included, so query them with ALL ROWS when needed). Must be safe to run more than once.
 */
public interface TriggerRetryable {
    void retry(Set<Id> recordIds);
}
