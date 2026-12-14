/**
 * The records and operation a handler works on, with helpers for the common questions
 * ("which records changed field X?", "what was the old value?").
 */
public inherited sharing class TriggerContext {
    public final String sObjectName;
    public final System.TriggerOperation operation;
    /** Trigger.new (null for deletes). */
    public final List<SObject> newList;
    /** Trigger.oldMap (null for inserts and undeletes). */
    public final Map<Id, SObject> oldMap;
    /** True when built from a running trigger, so records accept addError(). */
    public final Boolean isTriggerExecution;

    public TriggerContext(String sObjectName, System.TriggerOperation operation, List<SObject> newList, Map<Id, SObject> oldMap) {
        this(sObjectName, operation, newList, oldMap, false);
    }

    private TriggerContext(String sObjectName, System.TriggerOperation operation, List<SObject> newList, Map<Id, SObject> oldMap, Boolean isTriggerExecution) {
        this.sObjectName = sObjectName;
        this.operation = operation;
        this.newList = newList;
        this.oldMap = oldMap;
        this.isTriggerExecution = isTriggerExecution;
    }

    /** Builds the context from the running trigger. */
    public static TriggerContext fromTrigger() {
        List<SObject> rows = Trigger.isDelete ? Trigger.old : Trigger.new;
        return new TriggerContext(String.valueOf(rows.getSObjectType()), Trigger.operationType, Trigger.new, Trigger.oldMap, true);
    }

    public Boolean isBefore() {
        return operation.name().startsWith('BEFORE');
    }

    public Boolean isAfter() {
        return !isBefore();
    }

    public Boolean isDelete() {
        return operation == System.TriggerOperation.BEFORE_DELETE || operation == System.TriggerOperation.AFTER_DELETE;
    }

    /** The records the trigger fired for: new versions, or old versions for deletes. */
    public List<SObject> records() {
        return isDelete() ? oldMap.values() : newList;
    }

    public Boolean isEmpty() {
        return records() == null || records().isEmpty();
    }

    /** Ids of the records (empty in before insert, where records have no Id yet). */
    public Set<Id> recordIds() {
        Set<Id> ids = new Set<Id>();
        for (SObject row : records()) {
            if (row.Id != null) {
                ids.add(row.Id);
            }
        }
        return ids;
    }

    /** The old version of a record, or null on insert. */
    public SObject oldVersion(SObject row) {
        return oldMap == null || row.Id == null ? null : oldMap.get(row.Id);
    }

    /**
     * Records whose field changed. On insert and undelete, records where the field is set.
     * On delete, none.
     */
    public List<SObject> changed(SObjectField field) {
        List<SObject> result = new List<SObject>();
        if (isDelete()) {
            return result;
        }
        for (SObject row : newList) {
            SObject old = oldVersion(row);
            Object now = row.get(field);
            if (old == null ? now != null : now != old.get(field)) {
                result.add(row);
            }
        }
        return result;
    }

    /** Records where any of the fields changed. */
    public List<SObject> changedAny(List<SObjectField> fields) {
        List<SObject> result = new List<SObject>();
        if (isDelete()) {
            return result;
        }
        for (SObject row : newList) {
            SObject old = oldVersion(row);
            for (SObjectField field : fields) {
                Object now = row.get(field);
                if (old == null ? now != null : now != old.get(field)) {
                    result.add(row);
                    break;
                }
            }
        }
        return result;
    }

    /** A copy holding only the records whose Id is not in the given set. */
    public TriggerContext without(Set<Id> exclude) {
        if (exclude == null || exclude.isEmpty() || (!isDelete() && newList != null && !newList.isEmpty() && newList[0].Id == null)) {
            return this;
        }
        List<SObject> keptNew = newList == null ? null : new List<SObject>();
        Map<Id, SObject> keptOld = oldMap == null ? null : new Map<Id, SObject>();
        for (SObject row : records()) {
            if (exclude.contains(row.Id)) {
                continue;
            }
            if (keptNew != null) {
                keptNew.add(row);
            }
            if (keptOld != null) {
                keptOld.put(row.Id, oldMap.get(row.Id));
            }
        }
        return new TriggerContext(sObjectName, operation, keptNew, keptOld, isTriggerExecution);
    }
}
