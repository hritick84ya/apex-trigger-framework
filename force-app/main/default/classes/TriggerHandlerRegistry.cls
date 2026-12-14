/**
 * Reads Trigger_Handler__mdt: the active handlers for an object, in run order.
 * Custom metadata is cached by the platform, so this costs no SOQL queries.
 */
public inherited sharing class TriggerHandlerRegistry {
    /** Tests set this to run their own handlers instead of the deployed records. */
    @TestVisible
    private static List<Trigger_Handler__mdt> testConfigs;

    public static List<Trigger_Handler__mdt> forObject(String sObjectName) {
        List<Trigger_Handler__mdt> source = testConfigs != null ? testConfigs : Trigger_Handler__mdt.getAll().values();
        List<Trigger_Handler__mdt> result = new List<Trigger_Handler__mdt>();
        for (Trigger_Handler__mdt cfg : source) {
            if (cfg.Active__c && cfg.SObject__c != null && cfg.SObject__c.equalsIgnoreCase(sObjectName)) {
                result.add(cfg);
            }
        }
        result.sort(new ByOrder());
        return result;
    }

    /** Lowest Order__c first; blanks last; ties by handler class name for a stable order. */
    private class ByOrder implements System.Comparator<Trigger_Handler__mdt> {
        public Integer compare(Trigger_Handler__mdt a, Trigger_Handler__mdt b) {
            Decimal x = a.Order__c == null ? 999999 : a.Order__c;
            Decimal y = b.Order__c == null ? 999999 : b.Order__c;
            if (x != y) {
                return x < y ? -1 : 1;
            }
            return (a.Handler_Class__c == null ? '' : a.Handler_Class__c).compareTo(b.Handler_Class__c == null ? '' : b.Handler_Class__c);
        }
    }
}
