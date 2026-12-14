/**
 * Runs the registered handlers for the current trigger. A trigger needs one line:
 *
 *     trigger AccountTrigger on Account (before insert, before update, before delete,
 *         after insert, after update, after delete, after undelete) {
 *         TriggerDispatcher.run();
 *     }
 *
 * For each active handler, in order: skip it if TriggerControl says so, drop the records it
 * already processed (recursion guard), run the matching event method, and handle failures
 * by its Error_Mode__c:
 *   - Throw (default): the failure is logged and the save fails with a clear message.
 *   - Log and Continue: the handler's own changes roll back, the failure is logged (and
 *     marked retryable when the handler implements TriggerRetryable), the save continues.
 */
public inherited sharing class TriggerDispatcher {
    public static final String LOG_AND_CONTINUE = 'Log and Continue';

    /** Handler + operation -> record Ids already processed in this transaction. */
    private static Map<String, Set<Id>> processed = new Map<String, Set<Id>>();

    public static void run() {
        run(TriggerContext.fromTrigger());
    }

    public static void run(TriggerContext ctx) {
        if (ctx == null || ctx.isEmpty()) {
            return;
        }
        for (Trigger_Handler__mdt cfg : TriggerHandlerRegistry.forObject(ctx.sObjectName)) {
            if (TriggerControl.shouldSkip(cfg)) {
                continue;
            }
            TriggerHandler handler = instantiate(cfg);
            String key = cfg.Handler_Class__c.trim().toLowerCase() + '|' + ctx.operation.name();
            TriggerContext scoped = handler.allowRecursion() ? ctx : ctx.without(processed.get(key));
            if (scoped.isEmpty()) {
                continue;
            }
            Boolean continueOnError = cfg.Error_Mode__c == LOG_AND_CONTINUE;
            Savepoint sp = continueOnError ? Database.setSavepoint() : null;
            // Mark first: DML inside the handler re-fires this trigger before invoke() returns.
            Set<Id> marked = markProcessed(key, scoped);
            try {
                invoke(handler, scoped);
            } catch (Exception e) {
                if (sp != null) {
                    Database.rollback(sp);
                }
                if (continueOnError && processed.containsKey(key)) {
                    // The work was rolled back, so a later save of these records may try again.
                    processed.get(key).removeAll(marked);
                }
                Boolean retryable = continueOnError && handler instanceof TriggerRetryable && !scoped.recordIds().isEmpty();
                TriggerLogging.logger().logFailure(new TriggerFailure(cfg.Handler_Class__c.trim(), scoped, e, retryable));
                if (continueOnError) {
                    continue;
                }
                String message = 'Could not save: ' + e.getMessage() + ' [' + cfg.Handler_Class__c.trim() + ']';
                if (scoped.isTriggerExecution) {
                    for (SObject row : scoped.records()) {
                        row.addError(message);
                    }
                    return;
                }
                throw new TriggerFrameworkException(message, e);
            }
        }
    }

    @TestVisible
    private static TriggerHandler instantiate(Trigger_Handler__mdt cfg) {
        String className = cfg.Handler_Class__c == null ? '' : cfg.Handler_Class__c.trim();
        Type handlerType = Type.forName(className);
        if (handlerType == null) {
            throw new TriggerFrameworkException(
                'Handler class "' + className + '" in Trigger Handler "' + cfg.DeveloperName + '" does not exist.'
            );
        }
        Object instance = handlerType.newInstance();
        if (!(instance instanceof TriggerHandler)) {
            throw new TriggerFrameworkException('Class "' + className + '" must extend TriggerHandler.');
        }
        return (TriggerHandler) instance;
    }

    private static void invoke(TriggerHandler handler, TriggerContext ctx) {
        switch on ctx.operation {
            when BEFORE_INSERT {
                handler.beforeInsert(ctx);
            }
            when BEFORE_UPDATE {
                handler.beforeUpdate(ctx);
            }
            when BEFORE_DELETE {
                handler.beforeDelete(ctx);
            }
            when AFTER_INSERT {
                handler.afterInsert(ctx);
            }
            when AFTER_UPDATE {
                handler.afterUpdate(ctx);
            }
            when AFTER_DELETE {
                handler.afterDelete(ctx);
            }
            when AFTER_UNDELETE {
                handler.afterUndelete(ctx);
            }
        }
    }

    private static Set<Id> markProcessed(String key, TriggerContext ctx) {
        Set<Id> ids = ctx.recordIds();
        if (ids.isEmpty()) {
            return ids;
        }
        if (!processed.containsKey(key)) {
            processed.put(key, new Set<Id>());
        }
        processed.get(key).addAll(ids);
        return ids;
    }

    /** Forget which records were processed, for long-running jobs that reuse a transaction. */
    public static void resetRecursionGuard() {
        processed.clear();
    }
}
