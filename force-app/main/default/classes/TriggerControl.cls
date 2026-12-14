/**
 * Decides whether a handler should be skipped. In order:
 *  1. TriggerControl.bypassAll() in this transaction
 *  2. Trigger_Settings__c.Disable_All_Triggers__c (org, profile or user level)
 *  3. the Bypass_All_Triggers custom permission
 *  4. Trigger_Settings__c.Disabled_Handlers__c lists the handler
 *  5. TriggerControl.bypass('<HandlerClass>') in this transaction
 *  6. the handler's own Bypass_Permission__c custom permission
 */
public inherited sharing class TriggerControl {
    public static final String BYPASS_ALL_PERMISSION = 'Bypass_All_Triggers';

    private static Boolean allBypassed = false;
    private static Set<String> bypassed = new Set<String>();
    private static Map<String, Boolean> permissionCache = new Map<String, Boolean>();

    /** Skip one handler for the rest of the transaction, or until clearBypass. */
    public static void bypass(String handlerClass) {
        bypassed.add(handlerClass.toLowerCase());
    }

    public static void clearBypass(String handlerClass) {
        bypassed.remove(handlerClass.toLowerCase());
    }

    /** Skip every handler, for example around a bulk data fix in Apex. */
    public static void bypassAll() {
        allBypassed = true;
    }

    /** Ends bypassAll() and clears every single-handler bypass. */
    public static void clearAllBypasses() {
        allBypassed = false;
        bypassed.clear();
    }

    public static Boolean isBypassed(String handlerClass) {
        return bypassed.contains(handlerClass.toLowerCase());
    }

    /** True when the handler must not run in this transaction for this user. */
    public static Boolean shouldSkip(Trigger_Handler__mdt cfg) {
        if (allBypassed) {
            return true;
        }
        Trigger_Settings__c settings = Trigger_Settings__c.getInstance();
        if (settings != null && settings.Disable_All_Triggers__c == true) {
            return true;
        }
        if (hasPermission(BYPASS_ALL_PERMISSION)) {
            return true;
        }
        String handler = cfg.Handler_Class__c == null ? '' : cfg.Handler_Class__c.trim();
        if (settings != null && String.isNotBlank(settings.Disabled_Handlers__c)) {
            for (String name : settings.Disabled_Handlers__c.split(',')) {
                if (name.trim().equalsIgnoreCase(handler)) {
                    return true;
                }
            }
        }
        if (isBypassed(handler)) {
            return true;
        }
        return String.isNotBlank(cfg.Bypass_Permission__c) && hasPermission(cfg.Bypass_Permission__c.trim());
    }

    private static Boolean hasPermission(String permissionName) {
        if (!permissionCache.containsKey(permissionName)) {
            Boolean granted = false;
            try {
                granted = FeatureManagement.checkPermission(permissionName);
            } catch (Exception e) {
                // An unknown permission name must not break saves; treat it as not granted.
                granted = false;
            }
            permissionCache.put(permissionName, granted);
        }
        return permissionCache.get(permissionName);
    }
}
