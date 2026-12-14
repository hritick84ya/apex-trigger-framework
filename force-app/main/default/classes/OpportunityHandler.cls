/**
 * Example handler (error mode: Log and Continue, retryable). Keeps Account.Open_Pipeline__c equal
 * to the sum of the account's open opportunity amounts.
 *
 * A roll-up is a side effect: if updating the account fails (a validation rule, a lock), the
 * opportunity should still save. The framework then logs the failure and TriggerRetryJob calls
 * retry() later.
 *
 * Declared without sharing on purpose: a roll-up must count every opportunity, not just the ones
 * the user who saved can see.
 */
public without sharing class OpportunityHandler extends TriggerHandler implements TriggerRetryable {
    public override void afterInsert(TriggerContext ctx) {
        recalculate(accountIdsOf(ctx.records(), null));
    }

    public override void afterUpdate(TriggerContext ctx) {
        List<SObject> relevant = ctx.changedAny(
            new List<SObjectField>{ Opportunity.AccountId, Opportunity.Amount, Opportunity.StageName }
        );
        recalculate(accountIdsOf(relevant, ctx));
    }

    public override void afterDelete(TriggerContext ctx) {
        recalculate(accountIdsOf(ctx.records(), null));
    }

    public override void afterUndelete(TriggerContext ctx) {
        recalculate(accountIdsOf(ctx.records(), null));
    }

    /** Called by TriggerRetryJob with the Ids of the opportunities in the failed batch. */
    public void retry(Set<Id> opportunityIds) {
        Set<Id> accountIds = new Set<Id>();
        for (Opportunity o : [SELECT AccountId FROM Opportunity WHERE Id IN :opportunityIds ALL ROWS]) {
            accountIds.add(o.AccountId);
        }
        recalculate(accountIds);
    }

    /** Recalculates the roll-up for the given accounts. Also usable for a one-off backfill. */
    public static void recalculate(Set<Id> accountIds) {
        accountIds.remove(null);
        if (accountIds.isEmpty()) {
            return;
        }
        Map<Id, Decimal> totals = new Map<Id, Decimal>();
        for (AggregateResult row : [
            SELECT AccountId accountId, SUM(Amount) total
            FROM Opportunity
            WHERE AccountId IN :accountIds AND IsClosed = false
            GROUP BY AccountId
        ]) {
            totals.put((Id) row.get('accountId'), (Decimal) row.get('total'));
        }
        List<Account> updates = new List<Account>();
        for (Id accountId : accountIds) {
            Decimal total = totals.get(accountId);
            updates.add(new Account(Id = accountId, Open_Pipeline__c = total == null ? 0 : total));
        }
        update updates;
    }

    private static Set<Id> accountIdsOf(List<SObject> rows, TriggerContext ctx) {
        Set<Id> ids = new Set<Id>();
        for (SObject row : rows) {
            ids.add((Id) row.get('AccountId'));
            SObject old = ctx == null ? null : ctx.oldVersion(row);
            if (old != null) {
                ids.add((Id) old.get('AccountId'));
            }
        }
        return ids;
    }
}
