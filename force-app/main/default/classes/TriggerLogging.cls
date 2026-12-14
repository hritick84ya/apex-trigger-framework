/** Picks the TriggerLogger named in Trigger_Settings__c.Logger_Class__c. */
public inherited sharing class TriggerLogging {
    public static final String DEFAULT_LOGGER = 'PlatformEventTriggerLogger';

    @TestVisible
    private static TriggerLogger testLogger;

    public static TriggerLogger logger() {
        if (testLogger != null) {
            return testLogger;
        }
        Trigger_Settings__c settings = Trigger_Settings__c.getInstance();
        String className = settings == null || String.isBlank(settings.Logger_Class__c) ? DEFAULT_LOGGER : settings.Logger_Class__c.trim();
        Type loggerType = Type.forName(className);
        Object instance = loggerType == null ? null : loggerType.newInstance();
        if (instance instanceof TriggerLogger) {
            return (TriggerLogger) instance;
        }
        // A wrong setting must never hide the original failure: fall back to the debug log.
        System.debug(LoggingLevel.ERROR, 'Trigger_Settings__c.Logger_Class__c "' + className + '" is not a TriggerLogger. Using DebugTriggerLogger.');
        return new DebugTriggerLogger();
    }
}
