namespace RecordDeletionTool.Test;

using RecordDeletionTool;
using System.DataAdministration;
using System.TestLibraries.Utilities;

codeunit 60002 "RecordAnonymizationMgt Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        RecordAnonymizationMgt: Codeunit "Record Anonymization Mgt.";
        AbortOtherFieldsFlaggedTxt: Label 'Aborting: another field is already flagged for anonymization in this environment.', Locked = true;

    [Test]
    procedure EmptyMethodKeepsLegacyReplacement()
    var
        RecordAnonymizationField: Record "Record Anonymization Field";
        TestBuffer: Record "Test Buffer";
    begin
        // [GIVEN] A valid field with an explicitly cleared method
        PrepareTestBufferRun();
        RecordAnonymizationField.Init();
        RecordAnonymizationField.Validate("Table ID", Database::"Test Buffer");
        RecordAnonymizationField.Validate("Field No.", TestBuffer.FieldNo(Description));
        RecordAnonymizationField.Validate(Method, RecordAnonymizationField.Method::" ");
        Assert.AreEqual(4, RecordAnonymizationField.Method.AsInteger(), 'Validation should restore Replacement Text.');

        // [WHEN] A legacy caller bypasses method validation
        InsertTestBufferRecord('A001', 'Original');
        FlagTestBufferField(TestBuffer.FieldNo(Description), Enum::"Anonymization Method"::" ");
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());

        // [THEN] The result still uses Replacement Text
        Assert.IsTrue(TestBuffer.Get('A001'), 'Expected test record.');
        Assert.IsTrue(TestBuffer.Description.StartsWith('ANON-'), 'Expected replacement prefix.');
        CleanUpTestBufferRun();
    end;

    [Test]
    procedure UpgradeMethodPreservesOtherValuesAndDefaults()
    var
        TempSelection: Record "Record Anonymization Field" temporary;
        DataUpgrade: Codeunit "Record Deletion Upgrade";
        Ordinal: Integer;
    begin
        Assert.IsTrue(DataUpgrade.NeedsMigration(Version.Create(1, 1, 0, 0)), 'Expected legacy upgrade.');
        Assert.IsFalse(DataUpgrade.NeedsMigration(Version.Create(1, 2, 0, 0)), 'Do not migrate new empty values.');

        // [GIVEN] One row per historical value and one using the new default
        for Ordinal := 0 to 4 do begin
            TempSelection.Init();
            Assert.AreEqual(4, TempSelection.Method.AsInteger(), 'Expected Replacement Text before upgrade.');
            TempSelection."Field No." := Ordinal + 1;
            if Ordinal < 4 then
                TempSelection.Method := Enum::"Anonymization Method".FromInteger(Ordinal);
            TempSelection.Insert(false);
        end;

        // [WHEN] The company migration runs twice
        DataUpgrade.MigrateMethod(TempSelection);
        DataUpgrade.MigrateMethod(TempSelection);

        // [THEN] Only the old zero changes, matching the default for new records
        Assert.AreEqual(5, TempSelection.Count(), 'Unexpected row count.');
        for Ordinal := 0 to 4 do begin
            Assert.IsTrue(TempSelection.Get(0, Ordinal + 1), 'Missing row.');
            if Ordinal = 0 then
                Assert.AreEqual(4, TempSelection.Method.AsInteger(), 'Legacy value was not migrated.')
            else
                Assert.AreEqual(Ordinal, TempSelection.Method.AsInteger(), 'Unexpected value after upgrade.');
        end;
    end;

    [Test]
    procedure UpgradeOperationPreservesOtherValuesAndDefaults()
    var
        TempHistory: Record "Record Deletion Log" temporary;
        DataUpgrade: Codeunit "Record Deletion Upgrade";
        Ordinal: Integer;
    begin
        // [GIVEN] One row per historical value and one using the new default
        for Ordinal := 0 to 2 do begin
            TempHistory.Init();
            Assert.AreEqual(2, TempHistory.Operation.AsInteger(), 'Expected Deletion before upgrade.');
            TempHistory."Entry No." := Ordinal + 1;
            if Ordinal < 2 then
                TempHistory.Operation := Enum::"Record Deletion Log Operation".FromInteger(Ordinal);
            TempHistory.Insert(false);
        end;

        // [WHEN] The company migration runs twice
        DataUpgrade.MigrateOperation(TempHistory);
        DataUpgrade.MigrateOperation(TempHistory);

        // [THEN] Only the old zero changes, matching the default for new records
        Assert.AreEqual(3, TempHistory.Count(), 'Unexpected row count.');
        for Ordinal := 0 to 2 do begin
            Assert.IsTrue(TempHistory.Get(Ordinal + 1), 'Missing row.');
            if Ordinal = 0 then
                Assert.AreEqual(2, TempHistory.Operation.AsInteger(), 'Legacy value was not migrated.')
            else
                Assert.AreEqual(Ordinal, TempHistory.Operation.AsInteger(), 'Unexpected value after upgrade.');
        end;
    end;

    [Test]
    procedure SameTextGetsSameReplacementAndDifferentTextGetsDifferentReplacement()
    var
        TestBuffer: Record "Test Buffer";
        TestBuffer2: Record "Test Buffer";
        TestBuffer3: Record "Test Buffer";
    begin
        // [GIVEN] No other field is flagged (safety net, the run touches every flagged table), three records, two with the same description
        PrepareTestBufferRun();
        InsertTestBufferRecord('A001', 'Adatum Corporation');
        InsertTestBufferRecord('A002', 'Adatum Corporation');
        InsertTestBufferRecord('A003', 'Contoso Ltd.');
        FlagTestBufferField(TestBuffer.FieldNo(Description), Enum::"Anonymization Method"::"Replacement Text");

        // [WHEN] The anonymization runs
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());

        // [THEN] Equal originals get the same replacement, different originals get different ones, nothing keeps the original
        Assert.IsTrue(TestBuffer.Get('A001'), 'Record A001 should exist.');
        Assert.IsTrue(TestBuffer2.Get('A002'), 'Record A002 should exist.');
        Assert.IsTrue(TestBuffer3.Get('A003'), 'Record A003 should exist.');
        Assert.AreEqual(TestBuffer.Description, TestBuffer2.Description, 'The same original text must get the same replacement.');
        Assert.AreNotEqual(TestBuffer.Description, TestBuffer3.Description, 'Different original texts must get different replacements.');
        Assert.AreNotEqual('Adatum Corporation', TestBuffer.Description, 'The original text must be replaced.');
        Assert.IsTrue(TestBuffer.Description.StartsWith('ANON-'), 'The replacement should start with the ANON- prefix.');

        CleanUpTestBufferRun();
    end;

    [Test]
    procedure SecondRunGivesDifferentReplacement()
    var
        TestBuffer: Record "Test Buffer";
        FirstRunDescription: Text;
    begin
        // [GIVEN] A record that was anonymized once and then reset to its original text
        PrepareTestBufferRun();
        InsertTestBufferRecord('B001', 'Adatum Corporation');
        FlagTestBufferField(TestBuffer.FieldNo(Description), Enum::"Anonymization Method"::"Replacement Text");
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());
        Assert.IsTrue(TestBuffer.Get('B001'), 'Record B001 should exist.');
        FirstRunDescription := TestBuffer.Description;
        TestBuffer.Description := 'Adatum Corporation';
        TestBuffer.Modify(false);

        // [WHEN] The anonymization runs again
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());

        // [THEN] The replacement differs, because every run uses a new secret salt
        Assert.IsTrue(TestBuffer.Get('B001'), 'Record B001 should exist.');
        Assert.AreNotEqual(FirstRunDescription, TestBuffer.Description, 'A second run must not reproduce the replacements of the first run.');

        CleanUpTestBufferRun();
    end;

    [Test]
    procedure ReplacementDoesNotExceedFieldLength()
    var
        TestBuffer: Record "Test Buffer";
    begin
        // [GIVEN] A record with a value in a Code[10] field, too short for prefix plus hash
        PrepareTestBufferRun();
        InsertTestBufferRecord('C001', '');
        Assert.IsTrue(TestBuffer.Get('C001'), 'Test record C001 should exist before modifying it.');
        TestBuffer."Short Code" := 'ABCDEFGHIJ';
        TestBuffer.Modify(false);
        FlagTestBufferField(TestBuffer.FieldNo("Short Code"), Enum::"Anonymization Method"::"Replacement Text");

        // [WHEN] The anonymization runs
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());

        // [THEN] The value is replaced and fits into the field
        Assert.IsTrue(TestBuffer.Get('C001'), 'Record C001 should exist.');
        Assert.AreNotEqual('ABCDEFGHIJ', TestBuffer."Short Code", 'The original value must be replaced.');
        Assert.AreNotEqual('', TestBuffer."Short Code", 'A non-blank value must not become blank with the Replacement Text method.');
        Assert.IsTrue(StrLen(TestBuffer."Short Code") <= MaxStrLen(TestBuffer."Short Code"), 'The replacement must not exceed the field length.');

        CleanUpTestBufferRun();
    end;

    [Test]
    procedure BlankValueStaysBlankAndIsNotCounted()
    var
        TestBuffer: Record "Test Buffer";
        RecordDeletionLog: Record "Record Deletion Log";
    begin
        // [GIVEN] A record whose flagged fields are all blank
        PrepareTestBufferRun();
        InsertTestBufferRecord('D001', '');
        FlagTestBufferField(TestBuffer.FieldNo(Description), Enum::"Anonymization Method"::"Replacement Text");
        FlagTestBufferField(TestBuffer.FieldNo("E-Mail"), Enum::"Anonymization Method"::"E-Mail");
        FlagTestBufferField(TestBuffer.FieldNo("Phone No."), Enum::"Anonymization Method"::Digits);

        // [WHEN] The anonymization runs
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());

        // [THEN] The fields stay blank and the table is not logged, because no record was changed
        Assert.IsTrue(TestBuffer.Get('D001'), 'Record D001 should exist.');
        Assert.AreEqual('', TestBuffer.Description, 'A blank description must stay blank.');
        Assert.AreEqual('', TestBuffer."E-Mail", 'A blank e-mail must stay blank.');
        Assert.AreEqual('', TestBuffer."Phone No.", 'A blank phone number must stay blank.');
        RecordDeletionLog.SetRange("Table ID", Database::"Test Buffer");
        Assert.IsTrue(RecordDeletionLog.IsEmpty(), 'A table without changed records must not be logged.');

        CleanUpTestBufferRun();
    end;

    [Test]
    procedure EmailMethodReplacesWithExampleDomain()
    var
        TestBuffer: Record "Test Buffer";
    begin
        // [GIVEN] A record with an e-mail address
        PrepareTestBufferRun();
        InsertTestBufferRecord('E001', '');
        Assert.IsTrue(TestBuffer.Get('E001'), 'Test record E001 should exist before modifying it.');
        TestBuffer."E-Mail" := 'john.doe@contoso.com';
        TestBuffer.Modify(false);
        FlagTestBufferField(TestBuffer.FieldNo("E-Mail"), Enum::"Anonymization Method"::"E-Mail");

        // [WHEN] The anonymization runs
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());

        // [THEN] The address points to the reserved example.com domain
        Assert.IsTrue(TestBuffer.Get('E001'), 'Record E001 should exist.');
        Assert.IsTrue(TestBuffer."E-Mail".EndsWith('@example.com'), 'The replacement must end with @example.com.');
        Assert.AreNotEqual('john.doe@contoso.com', TestBuffer."E-Mail", 'The original address must be replaced.');
        Assert.IsFalse(TestBuffer."E-Mail".Contains('john'), 'The replacement must not contain parts of the original address.');

        CleanUpTestBufferRun();
    end;

    [Test]
    procedure DigitsMethodKeepsLengthAndUsesDigitsOnly()
    var
        TestBuffer: Record "Test Buffer";
        Index: Integer;
    begin
        // [GIVEN] A record with a phone number containing spaces and a plus sign
        PrepareTestBufferRun();
        InsertTestBufferRecord('F001', '');
        Assert.IsTrue(TestBuffer.Get('F001'), 'Test record F001 should exist before modifying it.');
        TestBuffer."Phone No." := '+49 30 1234567';
        TestBuffer.Modify(false);
        FlagTestBufferField(TestBuffer.FieldNo("Phone No."), Enum::"Anonymization Method"::Digits);

        // [WHEN] The anonymization runs
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());

        // [THEN] The replacement has the same length and consists of digits only
        Assert.IsTrue(TestBuffer.Get('F001'), 'Record F001 should exist.');
        Assert.AreEqual(StrLen('+49 30 1234567'), StrLen(TestBuffer."Phone No."), 'The Digits method must keep the length.');
        Assert.AreNotEqual('+49 30 1234567', TestBuffer."Phone No.", 'The original number must be replaced.');
        for Index := 1 to StrLen(TestBuffer."Phone No.") do
            Assert.IsTrue(TestBuffer."Phone No."[Index] in ['0' .. '9'], 'The replacement must consist of digits only.');

        CleanUpTestBufferRun();
    end;

    [Test]
    procedure BlankMethodClearsValue()
    var
        TestBuffer: Record "Test Buffer";
    begin
        // [GIVEN] A record with a description, flagged with the Blank method
        PrepareTestBufferRun();
        InsertTestBufferRecord('G001', 'Adatum Corporation');
        FlagTestBufferField(TestBuffer.FieldNo(Description), Enum::"Anonymization Method"::Blank);

        // [WHEN] The anonymization runs
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());

        // [THEN] The description is blank
        Assert.IsTrue(TestBuffer.Get('G001'), 'Record G001 should exist.');
        Assert.AreEqual('', TestBuffer.Description, 'The Blank method must clear the value.');

        CleanUpTestBufferRun();
    end;

    [Test]
    procedure PrimaryKeyFieldIsRejected()
    var
        TestBuffer: Record "Test Buffer";
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        // [GIVEN] A new field row for the test table
        RecordAnonymizationField.Init();
        RecordAnonymizationField.Validate("Table ID", Database::"Test Buffer");

        // [WHEN] The primary key field is entered
        asserterror RecordAnonymizationField.Validate("Field No.", TestBuffer.FieldNo("No."));

        // [THEN] It is rejected
        Assert.ExpectedError('part of the primary key');
    end;

    [Test]
    procedure CodeFieldWithTableRelationOnlyAcceptsBlankMethod()
    var
        TestBuffer: Record "Test Buffer";
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        // [GIVEN] A field row for a Code field with a table relation, using the Blank method
        RecordAnonymizationField.Init();
        RecordAnonymizationField.Validate("Table ID", Database::"Test Buffer");
        RecordAnonymizationField.Method := RecordAnonymizationField.Method::Blank;
        RecordAnonymizationField.Validate("Field No.", TestBuffer.FieldNo("Related No."));

        // [WHEN] The method is changed to Replacement Text
        asserterror RecordAnonymizationField.Validate(Method, RecordAnonymizationField.Method::"Replacement Text");

        // [THEN] It is rejected, because a replacement would point to a non-existing related record
        Assert.ExpectedError('table relation');
    end;

    [Test]
    procedure ProtectedTableIsRejected()
    var
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        // [GIVEN] A new field row
        RecordAnonymizationField.Init();

        // [WHEN] One of the tool's own tables is entered
        asserterror RecordAnonymizationField.Validate("Table ID", Database::"Table Backup");

        // [THEN] It is rejected
        Assert.ExpectedError('belongs to the Record Deletion Tool or to the system');
    end;

    [Test]
    procedure PerformAnonymizationRejectsProtectedTableFlaggedWithoutValidation()
    var
        TableBackup: Record "Table Backup";
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        // [GIVEN] No other field is flagged, and a protected table flagged directly (bypassing the validation)
        PrepareTestBufferRun();
        RecordAnonymizationField.Init();
        RecordAnonymizationField."Table ID" := Database::"Table Backup";
        RecordAnonymizationField."Field No." := TableBackup.FieldNo(Description);
        RecordAnonymizationField.Anonymize := true;
        RecordAnonymizationField.Insert(false);

        // [WHEN] The anonymization runs
        asserterror RecordAnonymizationMgt.PerformAnonymization(CompanyName());

        // [THEN] The run is rejected before anything is changed
        Assert.ExpectedError('belongs to the Record Deletion Tool or to the system');

        RecordAnonymizationField.SetRange("Table ID", Database::"Table Backup");
        RecordAnonymizationField.DeleteAll(false);
        CleanUpTestBufferRun();
    end;

    [Test]
    procedure PerformAnonymizationWritesLogEntryWithOperationAnonymization()
    var
        TestBuffer: Record "Test Buffer";
        RecordDeletionLog: Record "Record Deletion Log";
    begin
        // [GIVEN] Two records with a description and one with a blank description
        PrepareTestBufferRun();
        InsertTestBufferRecord('L001', 'Adatum Corporation');
        InsertTestBufferRecord('L002', 'Contoso Ltd.');
        InsertTestBufferRecord('L003', '');
        FlagTestBufferField(TestBuffer.FieldNo(Description), Enum::"Anonymization Method"::"Replacement Text");

        // [WHEN] The anonymization runs
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());

        // [THEN] One log entry with operation Anonymization and the number of changed records exists
        RecordDeletionLog.SetRange("Table ID", Database::"Test Buffer");
        Assert.RecordCount(RecordDeletionLog, 1);
        Assert.IsTrue(RecordDeletionLog.FindFirst(), 'A log entry should exist.');
        Assert.AreEqual(RecordDeletionLog.Operation::Anonymization, RecordDeletionLog.Operation, 'The log entry should have the operation Anonymization.');
        Assert.AreEqual(2, RecordDeletionLog."No. of Records", 'Only records with a changed value should be counted.');
        Assert.IsFalse(RecordDeletionLog."Run Trigger", 'An anonymization never runs triggers.');
        Assert.AreEqual(CompanyName(), RecordDeletionLog."Company Name", 'The log entry should name the current company.');

        CleanUpTestBufferRun();
    end;

    [Test]
    procedure SuggestFieldAppliesTheFieldRules()
    var
        TestBuffer: Record "Test Buffer";
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        // [GIVEN] No field rows for the test table
        DeleteTestBufferFieldRows();

        // [WHEN] A primary key field, a Code field with a relation and a plain text field are suggested
        RecordAnonymizationMgt.SuggestField(Database::"Test Buffer", TestBuffer.FieldNo("No."), Enum::"Anonymization Method"::"Replacement Text");
        RecordAnonymizationMgt.SuggestField(Database::"Test Buffer", TestBuffer.FieldNo("Related No."), Enum::"Anonymization Method"::"Replacement Text");
        RecordAnonymizationMgt.SuggestField(Database::"Test Buffer", TestBuffer.FieldNo(Description), Enum::"Anonymization Method"::"Replacement Text");
        RecordAnonymizationMgt.SuggestField(Database::"Test Buffer", TestBuffer.FieldNo("Integer Value"), Enum::"Anonymization Method"::"Replacement Text");

        // [THEN] The primary key and the integer field are skipped, the relation field gets Blank, the text field keeps Replacement Text
        Assert.IsFalse(RecordAnonymizationField.Get(Database::"Test Buffer", TestBuffer.FieldNo("No.")), 'A primary key field must not be suggested.');
        Assert.IsFalse(RecordAnonymizationField.Get(Database::"Test Buffer", TestBuffer.FieldNo("Integer Value")), 'A non-text field must not be suggested.');
        Assert.IsTrue(RecordAnonymizationField.Get(Database::"Test Buffer", TestBuffer.FieldNo("Related No.")), 'A Code field with a relation should be suggested.');
        Assert.AreEqual(RecordAnonymizationField.Method::Blank, RecordAnonymizationField.Method, 'A Code field with a relation must be suggested with the Blank method.');
        Assert.IsTrue(RecordAnonymizationField.Anonymize, 'A suggested field should be flagged.');
        Assert.IsTrue(RecordAnonymizationField.Get(Database::"Test Buffer", TestBuffer.FieldNo(Description)), 'A text field should be suggested.');
        Assert.AreEqual(RecordAnonymizationField.Method::"Replacement Text", RecordAnonymizationField.Method, 'A text field should keep the suggested method.');

        DeleteTestBufferFieldRows();
    end;

    [Test]
    procedure RunIfEnabledSkipsWhenDisabledOrWhenDestinationIsProduction()
    var
        TestBuffer: Record "Test Buffer";
        RecordAnonymizationSetup: Record "Record Anonymization Setup";
        EnvironmentCopyAnonymization: Codeunit "Environment Copy Anonymization";
    begin
        // [GIVEN] A flagged record and the automatic run switched off
        PrepareTestBufferRun();
        InsertTestBufferRecord('S001', 'Adatum Corporation');
        FlagTestBufferField(TestBuffer.FieldNo(Description), Enum::"Anonymization Method"::"Replacement Text");
        SetAnonymizeOnEnvironmentCopy(false);

        // [WHEN] The environment copy decision runs for a sandbox
        // [THEN] Nothing happens
        Assert.IsFalse(EnvironmentCopyAnonymization.RunIfEnabled(CompanyName(), Enum::"Environment Type"::Sandbox), 'The run must be skipped when the setup is switched off.');
        Assert.IsTrue(TestBuffer.Get('S001'), 'Record S001 should exist.');
        Assert.AreEqual('Adatum Corporation', TestBuffer.Description, 'The record must not be changed when the setup is switched off.');

        // [WHEN] The automatic run is switched on, but the destination is a production environment
        // [THEN] Nothing happens either
        SetAnonymizeOnEnvironmentCopy(true);
        Assert.IsFalse(EnvironmentCopyAnonymization.RunIfEnabled(CompanyName(), Enum::"Environment Type"::Production), 'The run must be skipped for a production destination.');
        Assert.IsTrue(TestBuffer.Get('S001'), 'Record S001 should exist.');
        Assert.AreEqual('Adatum Corporation', TestBuffer.Description, 'The record must not be changed for a production destination.');

        RecordAnonymizationSetup.DeleteAll(false);
        CleanUpTestBufferRun();
    end;

    [Test]
    procedure RunIfEnabledAnonymizesWhenEnabledForSandbox()
    var
        TestBuffer: Record "Test Buffer";
        RecordAnonymizationSetup: Record "Record Anonymization Setup";
        RecordDeletionLog: Record "Record Deletion Log";
        EnvironmentCopyAnonymization: Codeunit "Environment Copy Anonymization";
    begin
        // [GIVEN] A flagged record and the automatic run switched on
        PrepareTestBufferRun();
        InsertTestBufferRecord('T001', 'Adatum Corporation');
        FlagTestBufferField(TestBuffer.FieldNo(Description), Enum::"Anonymization Method"::"Replacement Text");
        SetAnonymizeOnEnvironmentCopy(true);

        // [WHEN] The environment copy decision runs for a sandbox
        // [THEN] The record is anonymized and logged
        Assert.IsTrue(EnvironmentCopyAnonymization.RunIfEnabled(CompanyName(), Enum::"Environment Type"::Sandbox), 'The run must happen for a sandbox destination when the setup is switched on.');
        Assert.IsTrue(TestBuffer.Get('T001'), 'Record T001 should exist.');
        Assert.AreNotEqual('Adatum Corporation', TestBuffer.Description, 'The record must be anonymized.');
        RecordDeletionLog.SetRange("Table ID", Database::"Test Buffer");
        Assert.RecordCount(RecordDeletionLog, 1);

        RecordAnonymizationSetup.DeleteAll(false);
        CleanUpTestBufferRun();
    end;

    [Test]
    procedure SuccessfulRunUsesOneReplacementAcrossTables()
    var
        TestBuffer: Record "Test Buffer";
        Target: Record "Test PK Target";
        RecordAnonymizationField: Record "Record Anonymization Field";
        RecordDeletionLog: Record "Record Deletion Log";
        LastEntryNo: Integer;
    begin
        PrepareTwoTables(RecordAnonymizationField);
        RecordDeletionLog.SetRange("Table ID", Database::"Test PK Target");
        RecordDeletionLog.SetRange(Operation, Enum::"Record Deletion Log Operation"::Anonymization);
        if RecordDeletionLog.FindLast() then
            LastEntryNo := RecordDeletionLog."Entry No.";
        RecordAnonymizationMgt.PerformAnonymization(CompanyName());
        Assert.IsTrue(TestBuffer.Get('ATOMIC1'), 'Missing first test record.');
        Assert.IsTrue(Target.Get('ATOMIC2'), 'Missing second test record.');
        Assert.IsTrue(TestBuffer.Description.StartsWith('ANON-'), 'Original text must be replaced.');
        Assert.AreEqual(TestBuffer.Description, Target.Description, 'Both tables must use the same replacement.');
        RecordDeletionLog.SetFilter("Entry No.", '>%1', LastEntryNo);
        Assert.RecordCount(RecordDeletionLog, 1);
        RecordDeletionLog.DeleteAll(false);
        CleanUpTarget();
        CleanUpTestBufferRun();
    end;

    local procedure PrepareTwoTables(var RecordAnonymizationField: Record "Record Anonymization Field")
    var
        TestBuffer: Record "Test Buffer";
        Target: Record "Test PK Target";
    begin
        PrepareTestBufferRun();
        CleanUpTarget();
        InsertTestBufferRecord('ATOMIC1', 'Original');
        FlagTestBufferField(TestBuffer.FieldNo(Description), Enum::"Anonymization Method"::"Replacement Text");
        Target."Code & No. (Key)" := 'ATOMIC2';
        Target.Description := 'Original';
        Target.Insert(false);
        RecordAnonymizationField.Validate("Table ID", Database::"Test PK Target");
        RecordAnonymizationField.Method := Enum::"Anonymization Method"::"Replacement Text";
        RecordAnonymizationField.Validate("Field No.", Target.FieldNo(Description));
        RecordAnonymizationField.Anonymize := true;
        RecordAnonymizationField.Insert(true);
        RecordAnonymizationField.SetFilter("Table ID", '%1|%2', Database::"Test Buffer", Database::"Test PK Target");
        RecordAnonymizationField.SetRange(Anonymize, true);
        Assert.RecordCount(RecordAnonymizationField, 2);
    end;

    local procedure CleanUpTarget()
    var
        Target: Record "Test PK Target";
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        Target.SetRange("Code & No. (Key)", 'ATOMIC2');
        Target.DeleteAll(false);
        RecordAnonymizationField.SetRange("Table ID", Database::"Test PK Target");
        RecordAnonymizationField.SetRange("Field No.", Target.FieldNo(Description));
        RecordAnonymizationField.DeleteAll(false);
    end;

    local procedure PrepareTestBufferRun()
    var
        TestBuffer: Record "Test Buffer";
        RecordAnonymizationField: Record "Record Anonymization Field";
        RecordDeletionLog: Record "Record Deletion Log";
    begin
        // Safety net: PerformAnonymization touches every flagged table, so a flag left from interactive use could
        // anonymize real data of this environment.
        RecordAnonymizationField.SetRange(Anonymize, true);
        Assert.IsTrue(RecordAnonymizationField.IsEmpty(), AbortOtherFieldsFlaggedTxt);

        TestBuffer.DeleteAll(false);
        DeleteTestBufferFieldRows();
        RecordDeletionLog.SetRange("Table ID", Database::"Test Buffer");
        RecordDeletionLog.DeleteAll(false);
    end;

    local procedure CleanUpTestBufferRun()
    var
        TestBuffer: Record "Test Buffer";
        RecordDeletionLog: Record "Record Deletion Log";
    begin
        TestBuffer.DeleteAll(false);
        DeleteTestBufferFieldRows();
        RecordDeletionLog.SetRange("Table ID", Database::"Test Buffer");
        RecordDeletionLog.DeleteAll(false);
    end;

    local procedure DeleteTestBufferFieldRows()
    var
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        RecordAnonymizationField.SetRange("Table ID", Database::"Test Buffer");
        RecordAnonymizationField.DeleteAll(false);
    end;

    local procedure FlagTestBufferField(FieldNo: Integer; Method: Enum "Anonymization Method")
    var
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        RecordAnonymizationField.Init();
        RecordAnonymizationField.Validate("Table ID", Database::"Test Buffer");
        RecordAnonymizationField.Method := Method;
        RecordAnonymizationField.Validate("Field No.", FieldNo);
        RecordAnonymizationField.Anonymize := true;
        RecordAnonymizationField.Insert(true);
    end;

    local procedure InsertTestBufferRecord(BufferNo: Code[20]; Description: Text[100])
    var
        TestBuffer: Record "Test Buffer";
    begin
        TestBuffer.Init();
        TestBuffer."No." := BufferNo;
        TestBuffer.Description := Description;
        TestBuffer.Insert(false);
    end;

    local procedure SetAnonymizeOnEnvironmentCopy(Enabled: Boolean)
    var
        RecordAnonymizationSetup: Record "Record Anonymization Setup";
    begin
        if not RecordAnonymizationSetup.Get() then begin
            RecordAnonymizationSetup.Init();
            RecordAnonymizationSetup.Insert(false);
        end;
        RecordAnonymizationSetup."Anonymize on Environment Copy" := Enabled;
        RecordAnonymizationSetup.Modify(false);
    end;
}
