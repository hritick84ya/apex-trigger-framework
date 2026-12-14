@IsTest
private class TriggerFrameworkTests {
    static List<String> calls = new List<String>();
    static Boolean failRetry = true;

    static final String RECORDING = 'TriggerFrameworkTests.RecordingHandler';
    static final String SECOND = 'TriggerFrameworkTests.SecondHandler';
    static final String FAILING = 'TriggerFrameworkTests.FailingHandler';

    // ---------- test handlers ----------
    public class RecordingHandler extends TriggerHandler {
        void note(TriggerContext ctx) {
            calls.add('A:' + ctx.operation.name() + ':' + ctx.records().size());
        }
        public override void beforeInsert(TriggerContext ctx) { note(ctx); }
        public override void beforeUpdate(TriggerContext ctx) { note(ctx); }
        public override void beforeDelete(TriggerContext ctx) { note(ctx); }
        public override void afterInsert(TriggerContext ctx) { note(ctx); }
        public override void afterUpdate(TriggerContext ctx) { note(ctx); }
        public override void afterDelete(TriggerContext ctx) { note(ctx); }
        public override void afterUndelete(TriggerContext ctx) { note(ctx); }
    }

    public class SecondHandler extends TriggerHandler {
        public override void beforeInsert(TriggerContext ctx) {
            calls.add('B:' + ctx.operation.name());
        }
    }

    /** Updates the same records again in after update: the guard must stop the loop. */
    public class RecursiveHandler extends TriggerHandler {
        public override void afterUpdate(TriggerContext ctx) {
            calls.add('R:' + ctx.records().size());
            List<Account> again = new List<Account>();
            for (Id accountId : ctx.recordIds()) {
                again.add(new Account(Id = accountId, Description = 'touched ' + calls.size()));
            }
            update again;
        }
    }

    public class FailingHandler extends TriggerHandler implements TriggerRetryable {
        public override void beforeInsert(TriggerContext ctx) {
            throw new IllegalArgumentException('boom before');
        }
        public override void afterInsert(TriggerContext ctx) {
            // Partial work that must be rolled back in Log and Continue mode.
            insert new Contact(LastName = 'Should be rolled back');
            throw new IllegalArgumentException('boom after');
        }
        public void retry(Set<Id> recordIds) {
            if (failRetry) {
                throw new TriggerFrameworkException('still failing');
            }
            calls.add('retried:' + recordIds.size());
        }
    }

    public class NotAHandler {
    }

    // ---------- helpers ----------
    static Trigger_Handler__mdt cfg(String handlerClass, Integer orderNo, String errorMode) {
        return new Trigger_Handler__mdt(
            SObject__c = 'Account', Handler_Class__c = handlerClass, Order__c = orderNo, Active__c = true, Error_Mode__c = errorMode
        );
    }

    static void use(List<Trigger_Handler__mdt> configs) {
        TriggerHandlerRegistry.testConfigs = configs;
        calls.clear();
    }

    static Integer count(String prefix) {
        Integer n = 0;
        for (String c : calls) {
            if (c.startsWith(prefix)) {
                n++;
            }
        }
        return n;
    }

    // ---------- dispatch ----------
    @IsTest
    static void runsEveryEventInConfiguredOrder() {
        use(new List<Trigger_Handler__mdt>{ cfg(RECORDING, 20, 'Throw'), cfg(SECOND, 10, 'Throw') });
        Account a = new Account(Name = 'Order test');
        insert a;
        Assert.areEqual('B:BEFORE_INSERT', calls[0], 'lower Order__c runs first: ' + calls);
        Assert.areEqual('A:BEFORE_INSERT:1', calls[1]);
        Assert.areEqual('A:AFTER_INSERT:1', calls[2]);
        update a;
        delete a;
        undelete a;
        for (String op : new List<String>{ 'BEFORE_UPDATE', 'AFTER_UPDATE', 'BEFORE_DELETE', 'AFTER_DELETE', 'AFTER_UNDELETE' }) {
            Assert.isTrue(calls.contains('A:' + op + ':1'), op + ' not dispatched: ' + calls);
        }
    }

    @IsTest
    static void ignoresInactiveHandlersAndOtherObjects() {
        Trigger_Handler__mdt inactive = cfg(RECORDING, 1, 'Throw');
        inactive.Active__c = false;
        Trigger_Handler__mdt contactOnly = cfg(SECOND, 1, 'Throw');
        contactOnly.SObject__c = 'Contact';
        use(new List<Trigger_Handler__mdt>{ inactive, contactOnly });
        insert new Account(Name = 'Nothing runs');
        Assert.areEqual(0, calls.size(), calls.toString());
    }

    @IsTest
    static void handlesBulkInsertsOf200() {
        use(new List<Trigger_Handler__mdt>{ cfg(RECORDING, 1, 'Throw') });
        List<Account> rows = new List<Account>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(new Account(Name = 'Bulk ' + i));
        }
        insert rows;
        Assert.isTrue(calls.contains('A:BEFORE_INSERT:200'), calls.toString());
        Assert.isTrue(calls.contains('A:AFTER_INSERT:200'), calls.toString());
    }

    @IsTest
    static void recursionGuardRunsEachRecordOnce() {
        use(new List<Trigger_Handler__mdt>{ cfg('TriggerFrameworkTests.RecursiveHandler', 1, 'Throw') });
        List<Account> rows = new List<Account>{ new Account(Name = 'R1'), new Account(Name = 'R2') };
        insert rows;
        update rows;
        Assert.areEqual(1, count('R:'), 'second pass must be skipped: ' + calls);
        Assert.areEqual('R:2', calls[0]);
    }

    // ---------- controls ----------
    @IsTest
    static void bypassFromCodeAndClear() {
        use(new List<Trigger_Handler__mdt>{ cfg(RECORDING, 1, 'Throw') });
        TriggerControl.bypass(RECORDING);
        Assert.isTrue(TriggerControl.isBypassed(RECORDING));
        insert new Account(Name = 'Bypassed');
        Assert.areEqual(0, calls.size());
        TriggerControl.clearBypass(RECORDING);
        insert new Account(Name = 'Runs');
        Assert.areEqual(2, calls.size());

        TriggerControl.bypassAll();
        insert new Account(Name = 'All bypassed');
        Assert.areEqual(2, calls.size());
        TriggerControl.clearAllBypasses();
        insert new Account(Name = 'Runs again');
        Assert.areEqual(4, calls.size());
    }

    @IsTest
    static void killSwitchAndDisabledListInSettings() {
        use(new List<Trigger_Handler__mdt>{ cfg(RECORDING, 1, 'Throw') });
        Trigger_Settings__c settings = new Trigger_Settings__c(SetupOwnerId = UserInfo.getOrganizationId(), Disable_All_Triggers__c = true);
        insert settings;
        insert new Account(Name = 'Kill switch');
        Assert.areEqual(0, calls.size());

        settings.Disable_All_Triggers__c = false;
        settings.Disabled_Handlers__c = 'SomethingElse, ' + RECORDING;
        update settings;
        insert new Account(Name = 'Disabled list');
        Assert.areEqual(0, calls.size());
    }

    @IsTest
    static void bypassAllPermissionSkipsEverything() {
        use(new List<Trigger_Handler__mdt>{ cfg(RECORDING, 1, 'Throw') });
        User loader = new User(
            ProfileId = UserInfo.getProfileId(), LastName = 'Loader', Alias = 'loader', Email = 'loader@trigger.test',
            Username = 'loader' + Datetime.now().getTime() + '@trigger.test', TimeZoneSidKey = 'GMT', LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'
        );
        insert loader;
        insert new PermissionSetAssignment(
            AssigneeId = loader.Id,
            PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'Trigger_Bypass_All'].Id
        );
        System.runAs(loader) {
            insert new Account(Name = 'Loaded');
        }
        Assert.areEqual(0, calls.size(), calls.toString());
    }

    @IsTest
    static void unknownBypassPermissionDoesNotBlockSaves() {
        Trigger_Handler__mdt c = cfg(RECORDING, 1, 'Throw');
        c.Bypass_Permission__c = 'No_Such_Permission';
        use(new List<Trigger_Handler__mdt>{ c });
        insert new Account(Name = 'Still runs');
        Assert.areEqual(2, calls.size());
    }

    // ---------- configuration errors ----------
    @IsTest
    static void misconfiguredHandlersFailLoudly() {
        use(new List<Trigger_Handler__mdt>{ cfg('DoesNotExistHandler', 1, 'Throw') });
        try {
            insert new Account(Name = 'x');
            Assert.fail('expected a failure');
        } catch (DmlException e) {
            Assert.isTrue(e.getMessage().contains('does not exist'), e.getMessage());
        }
        use(new List<Trigger_Handler__mdt>{ cfg('TriggerFrameworkTests.NotAHandler', 1, 'Throw') });
        try {
            insert new Account(Name = 'y');
            Assert.fail('expected a failure');
        } catch (DmlException e) {
            Assert.isTrue(e.getMessage().contains('must extend TriggerHandler'), e.getMessage());
        }
    }

    // ---------- error modes and logging ----------
    @IsTest
    static void throwModeFailsTheSaveButTheLogSurvivesRollback() {
        use(new List<Trigger_Handler__mdt>{ cfg(FAILING, 1, 'Throw') });
        Database.SaveResult result = Database.insert(new Account(Name = 'Will fail'), false);
        Test.getEventBus().deliver();

        Assert.isFalse(result.isSuccess());
        String error = result.getErrors()[0].getMessage();
        Assert.isTrue(error.contains('Could not save: boom before') && error.contains(FAILING), error);
        Assert.areEqual(0, [SELECT COUNT() FROM Account WHERE Name = 'Will fail']);

        Trigger_Error_Log__c log = [SELECT Handler__c, SObject__c, Operation__c, Message__c, Status__c, Retryable__c, Running_User__c FROM Trigger_Error_Log__c];
        Assert.areEqual(FAILING, log.Handler__c);
        Assert.areEqual('Account', log.SObject__c);
        Assert.areEqual('BEFORE_INSERT', log.Operation__c);
        Assert.areEqual('boom before', log.Message__c);
        Assert.areEqual('Not Retryable', log.Status__c);
        Assert.areEqual(UserInfo.getUserId(), log.Running_User__c);
    }

    @IsTest
    static void logAndContinueSavesRollsBackHandlerWorkAndLogsRetryable() {
        Trigger_Handler__mdt c = cfg(FAILING, 1, 'Log and Continue');
        use(new List<Trigger_Handler__mdt>{ c });
        Account a = new Account(Name = 'Saved anyway');
        // before insert also fails in this handler; Log and Continue keeps the save going.
        insert a;
        Test.getEventBus().deliver();

        Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Id = :a.Id]);
        Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE LastName = 'Should be rolled back'], 'handler work must roll back');
        Trigger_Error_Log__c afterLog = [SELECT Retryable__c, Status__c, Record_Ids__c FROM Trigger_Error_Log__c WHERE Operation__c = 'AFTER_INSERT'];
        Assert.isTrue(afterLog.Retryable__c);
        Assert.areEqual('New', afterLog.Status__c);
        Assert.areEqual(String.valueOf(a.Id), afterLog.Record_Ids__c);
        Trigger_Error_Log__c beforeLog = [SELECT Retryable__c, Status__c FROM Trigger_Error_Log__c WHERE Operation__c = 'BEFORE_INSERT'];
        Assert.isFalse(beforeLog.Retryable__c, 'before insert has no Ids to retry');
        Assert.areEqual('Not Retryable', beforeLog.Status__c);
    }

    @IsTest
    static void debugLoggerAndBadLoggerSettingWriteNoRecords() {
        use(new List<Trigger_Handler__mdt>{ cfg(FAILING, 1, 'Log and Continue') });
        insert new Trigger_Settings__c(SetupOwnerId = UserInfo.getOrganizationId(), Logger_Class__c = 'DebugTriggerLogger');
        insert new Account(Name = 'Debug only');
        Test.getEventBus().deliver();
        Assert.areEqual(2, DebugTriggerLogger.lines.size());
        Assert.areEqual(0, [SELECT COUNT() FROM Trigger_Error_Log__c]);

        Trigger_Settings__c s = Trigger_Settings__c.getOrgDefaults();
        s.Logger_Class__c = 'NotALogger';
        update s;
        Assert.isTrue(TriggerLogging.logger() instanceof DebugTriggerLogger, 'bad setting falls back to debug');
    }

    // ---------- retry ----------
    static Id logFailedAccount() {
        use(new List<Trigger_Handler__mdt>{ cfg(FAILING, 1, 'Log and Continue') });
        insert new Account(Name = 'Retry me');
        Test.getEventBus().deliver();
        return [SELECT Id FROM Trigger_Error_Log__c WHERE Retryable__c = true].Id;
    }

    @IsTest
    static void retryJobResolvesWhenTheRetrySucceeds() {
        Id logId = logFailedAccount();
        failRetry = false;
        calls.clear();
        Test.startTest();
        System.enqueueJob(new TriggerRetryJob());
        Test.stopTest();
        Trigger_Error_Log__c log = [SELECT Status__c, Attempts__c, Last_Attempt__c FROM Trigger_Error_Log__c WHERE Id = :logId];
        Assert.areEqual('Resolved', log.Status__c);
        Assert.areEqual(1, log.Attempts__c);
        Assert.isNotNull(log.Last_Attempt__c);
        Assert.isTrue(calls.contains('retried:1'), calls.toString());
    }

    @IsTest
    static void retryJobGivesUpAfterMaxAttempts() {
        Id logId = logFailedAccount();
        insert new Trigger_Settings__c(SetupOwnerId = UserInfo.getOrganizationId(), Max_Retry_Attempts__c = 2);
        failRetry = true;
        TriggerRetryJob.run();
        Trigger_Error_Log__c log = [SELECT Status__c, Attempts__c, Last_Retry_Message__c FROM Trigger_Error_Log__c WHERE Id = :logId];
        Assert.areEqual('Retrying', log.Status__c);
        Assert.isTrue(log.Last_Retry_Message__c.contains('still failing'));
        TriggerRetryJob.run();
        log = [SELECT Status__c, Attempts__c FROM Trigger_Error_Log__c WHERE Id = :logId];
        Assert.areEqual('Failed', log.Status__c);
        Assert.areEqual(2, log.Attempts__c);
        Assert.areEqual(0, TriggerRetryJob.run(), 'failed logs are not picked up again');
    }

    @IsTest
    static void retryJobMarksMissingOrNonRetryableHandlers() {
        insert new List<Trigger_Error_Log__c>{
            new Trigger_Error_Log__c(Handler__c = 'AccountHandler', Retryable__c = true, Status__c = 'New', Attempts__c = 0),
            new Trigger_Error_Log__c(Handler__c = 'Gone', Retryable__c = true, Status__c = 'New', Attempts__c = 0)
        };
        Assert.areEqual(2, TriggerRetryJob.run());
        Assert.areEqual(2, [SELECT COUNT() FROM Trigger_Error_Log__c WHERE Status__c = 'Not Retryable']);
    }

    @IsTest
    static void retryJobCanBeScheduled() {
        Test.startTest();
        Id jobId = System.schedule('Trigger retries test', '0 0 * * * ?', new TriggerRetryScheduler());
        Test.stopTest();
        Assert.areEqual(1, [SELECT COUNT() FROM CronTrigger WHERE Id = :jobId]);
    }

    @IsTest
    static void parseIdsSkipsJunk() {
        Id me = UserInfo.getUserId();
        Assert.areEqual(new Set<Id>{ me }, TriggerRetryJob.parseIds(me + ', not-an-id, '));
        Assert.isTrue(TriggerRetryJob.parseIds(null).isEmpty());
    }

    // ---------- context helpers ----------
    @IsTest
    static void contextHelpersReportChanges() {
        Id idA = '001000000000001AAA';
        Id idB = '001000000000002AAA';
        Account oldA = new Account(Id = idA, Name = 'A', Website = 'a.com');
        Account oldB = new Account(Id = idB, Name = 'B', Website = 'b.com');
        Account newA = new Account(Id = idA, Name = 'A', Website = 'a2.com');
        Account newB = new Account(Id = idB, Name = 'B2', Website = 'b.com');
        TriggerContext ctx = new TriggerContext(
            'Account', System.TriggerOperation.AFTER_UPDATE, new List<Account>{ newA, newB }, new Map<Id, SObject>{ idA => oldA, idB => oldB }
        );
        Assert.isTrue(ctx.isAfter());
        Assert.isFalse(ctx.isBefore());
        Assert.isFalse(ctx.isDelete());
        Assert.areEqual(new List<SObject>{ newA }, ctx.changed(Account.Website));
        Assert.areEqual(2, ctx.changedAny(new List<SObjectField>{ Account.Website, Account.Name }).size());
        Assert.areEqual(oldB, ctx.oldVersion(newB));
        Assert.areEqual(new Set<Id>{ idA, idB }, ctx.recordIds());
        TriggerContext rest = ctx.without(new Set<Id>{ idA });
        Assert.areEqual(1, rest.records().size());
        Assert.areEqual(idB, rest.records()[0].Id);

        TriggerContext deleted = new TriggerContext('Account', System.TriggerOperation.BEFORE_DELETE, null, new Map<Id, SObject>{ idA => oldA });
        Assert.isTrue(deleted.isDelete());
        Assert.isTrue(deleted.changed(Account.Name).isEmpty());
        Assert.isTrue(deleted.changedAny(new List<SObjectField>{ Account.Name }).isEmpty());
        Assert.areEqual(0, deleted.without(new Set<Id>{ idA }).records().size());

        TriggerContext inserted = new TriggerContext('Account', System.TriggerOperation.BEFORE_INSERT, new List<Account>{ new Account(Name = 'N') }, null);
        Assert.areEqual(1, inserted.changed(Account.Name).size());
        Assert.isTrue(inserted.recordIds().isEmpty());
        Assert.areEqual(inserted, inserted.without(new Set<Id>{ idA }), 'records without Ids are never filtered');
    }

    @IsTest
    static void dispatcherIgnoresEmptyContextsAndFailureSummaryReads() {
        TriggerDispatcher.run(null);
        TriggerDispatcher.run(new TriggerContext('Account', System.TriggerOperation.AFTER_INSERT, new List<Account>(), null));
        TriggerDispatcher.resetRecursionGuard();
        TriggerFailure f = new TriggerFailure(
            'X', new TriggerContext('Account', System.TriggerOperation.AFTER_INSERT, new List<Account>(), null), new IllegalArgumentException('bad'), false
        );
        Assert.isTrue(f.summary().startsWith('X failed on Account AFTER_INSERT (0 records): System.IllegalArgumentException: bad'), f.summary());
    }

    @IsTest
    static void dispatcherThrowsOutsideTriggers() {
        use(new List<Trigger_Handler__mdt>{ cfg(FAILING, 1, 'Throw') });
        TriggerHandlerRegistry.testConfigs[0].SObject__c = 'Account';
        try {
            TriggerDispatcher.run(new TriggerContext('Account', System.TriggerOperation.BEFORE_INSERT, new List<Account>{ new Account(Name = 'n') }, null));
            Assert.fail('expected TriggerFrameworkException');
        } catch (TriggerFrameworkException e) {
            Assert.isTrue(e.getMessage().contains('boom before'), e.getMessage());
        }
    }
}
