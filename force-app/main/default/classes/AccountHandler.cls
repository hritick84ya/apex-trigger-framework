/**
 * Example handler (error mode: Throw). Tidies data before save so it is consistent everywhere:
 *  - Website: trimmed, lower case, https:// added when no scheme, trailing slash removed
 *  - Phone: extra spaces collapsed
 * Only records where the field changed are touched.
 */
public inherited sharing class AccountHandler extends TriggerHandler {
    public override void beforeInsert(TriggerContext ctx) {
        normalise(ctx);
    }

    public override void beforeUpdate(TriggerContext ctx) {
        normalise(ctx);
    }

    private static void normalise(TriggerContext ctx) {
        for (SObject row : ctx.changed(Account.Website)) {
            Account a = (Account) row;
            a.Website = normaliseWebsite(a.Website);
        }
        for (SObject row : ctx.changed(Account.Phone)) {
            Account a = (Account) row;
            a.Phone = a.Phone == null ? null : a.Phone.normalizeSpace();
        }
    }

    @TestVisible
    private static String normaliseWebsite(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        String site = value.trim().toLowerCase();
        if (!site.startsWith('http://') && !site.startsWith('https://')) {
            site = 'https://' + site;
        }
        return site.removeEnd('/');
    }
}
