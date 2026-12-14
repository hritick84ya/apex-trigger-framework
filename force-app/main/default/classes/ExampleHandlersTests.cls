@IsTest
private class ExampleHandlersTests {
    // These tests run the handlers through the deployed Trigger_Handler__mdt records.

    @IsTest
    static void accountWebsiteAndPhoneAreNormalised() {
        Account a = new Account(Name = 'Acme', Website = '  WWW.Acme.Example/ ', Phone = ' +91   98765  43210 ');
        insert a;
        a = [SELECT Website, Phone FROM Account WHERE Id = :a.Id];
        Assert.areEqual('https://www.acme.example', a.Website);
        Assert.areEqual('+91 98765 43210', a.Phone);

        a.Website = 'http://acme.example/';
        update a;
        Assert.areEqual('http://acme.example', [SELECT Website FROM Account WHERE Id = :a.Id].Website);

        a.Website = '   ';
        update a;
        Assert.isNull([SELECT Website FROM Account WHERE Id = :a.Id].Website);
    }

    @IsTest
    static void openPipelineRollsUpInBulk() {
        Account north = new Account(Name = 'North');
        Account south = new Account(Name = 'South');
        insert new List<Account>{ north, south };
        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i = 0; i < 200; i++) {
            opps.add(new Opportunity(
                Name = 'Deal ' + i, AccountId = Math.mod(i, 2) == 0 ? north.Id : south.Id,
                StageName = 'Prospecting', CloseDate = Date.today().addDays(30), Amount = 100
            ));
        }
        Test.startTest();
        insert opps;
        Assert.areEqual(10000, pipeline(north.Id));
        Assert.areEqual(10000, pipeline(south.Id));

        // Close 10 of North's deals and move 5 of South's to North.
        List<Opportunity> changes = new List<Opportunity>();
        Integer closed = 0;
        Integer moved = 0;
        for (Opportunity o : opps) {
            if (o.AccountId == north.Id && closed < 10) {
                changes.add(new Opportunity(Id = o.Id, StageName = 'Closed Won'));
                closed++;
            } else if (o.AccountId == south.Id && moved < 5) {
                changes.add(new Opportunity(Id = o.Id, AccountId = north.Id));
                moved++;
            }
        }
        update changes;
        Assert.areEqual(10000 - 1000 + 500, pipeline(north.Id));
        Assert.areEqual(10000 - 500, pipeline(south.Id));

        List<Opportunity> southOpen = [SELECT Id FROM Opportunity WHERE AccountId = :south.Id];
        delete southOpen;
        Assert.areEqual(0, pipeline(south.Id));
        undelete southOpen;
        Assert.areEqual(9500, pipeline(south.Id));
        Test.stopTest();
    }

    @IsTest
    static void pipelineRetryRecalculatesFromOpportunityIds() {
        Account a = new Account(Name = 'Retry target');
        insert a;
        TriggerControl.bypass('OpportunityHandler');
        Opportunity o = new Opportunity(Name = 'Missed', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today(), Amount = 750);
        insert o;
        Assert.isNull(pipeline(a.Id), 'bypassed: roll-up not run');
        TriggerControl.clearBypass('OpportunityHandler');

        new OpportunityHandler().retry(new Set<Id>{ o.Id });
        Assert.areEqual(750, pipeline(a.Id));

        OpportunityHandler.recalculate(new Set<Id>{ null });
    }

    static Decimal pipeline(Id accountId) {
        return [SELECT Open_Pipeline__c FROM Account WHERE Id = :accountId].Open_Pipeline__c;
    }
}
