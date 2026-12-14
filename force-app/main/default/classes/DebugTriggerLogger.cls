/** Writes failures to the debug log only. For orgs that do not want log records. No retry. */
public inherited sharing class DebugTriggerLogger implements TriggerLogger {
    @TestVisible
    private static List<String> lines = new List<String>();

    public void logFailure(TriggerFailure failure) {
        String line = failure.summary() + '\n' + failure.stackTrace;
        lines.add(line);
        System.debug(LoggingLevel.ERROR, line);
    }
}
