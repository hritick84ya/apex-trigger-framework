trigger TriggerErrorEventTrigger on Trigger_Error__e (after insert) {
    TriggerErrorEventHandler.saveLogs(Trigger.new);
}
