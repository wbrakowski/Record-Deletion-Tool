namespace RecordDeletionTool.Test;

using RecordDeletionTool;
using System.TestLibraries.Utilities;

// Isolate the fixture commit from every other test. Only dummy data is committed.
codeunit 60004 "RDT Anonymization Rollback"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ErrorOnSecondTableRollsBackChangesAndLog()
    var
        TestBuffer: Record "Test Buffer";
        Target: Record "Test PK Target";
        RunLog: Record "Record Deletion Log";
        RecordAnonymizationField: Record "Record Anonymization Field";
        AbortAnonymization: Codeunit "RDT Abort Anonymization";
        RecordAnonymizationMgt: Codeunit "Record Anonymization Mgt.";
        LastEntryNo: Integer;
    begin
        CheckNoFlags();
        TestBuffer.SetRange("No.", 'ATOMIC1');
        TestBuffer.DeleteAll(false);
        Target.SetRange("Code & No. (Key)", 'ATOMIC2');
        Target.DeleteAll(false);
        TestBuffer."No." := 'ATOMIC1';
        TestBuffer.Description := 'Original';
        TestBuffer.Insert(false);
        Target."Code & No. (Key)" := 'ATOMIC2';
        Target.Description := 'Original';
        Target.Insert(false);
        Commit();

        // Never persist flags. Recheck after the fixture transaction.
        CheckNoFlags();
        FlagDescription(Database::"Test Buffer", TestBuffer.FieldNo(Description));
        FlagDescription(Database::"Test PK Target", Target.FieldNo(Description));
        RecordAnonymizationField.SetRange(Anonymize, true);
        Assert.RecordCount(RecordAnonymizationField, 2);
        if RunLog.FindLast() then
            LastEntryNo := RunLog."Entry No.";

        BindSubscription(AbortAnonymization);
        asserterror RecordAnonymizationMgt.PerformAnonymization(CompanyName());
        Assert.ExpectedError('Test interruption after both changes.');
        UnbindSubscription(AbortAnonymization);

        Assert.IsTrue(TestBuffer.Get('ATOMIC1'), 'The first row must survive rollback.');
        Assert.IsTrue(Target.Get('ATOMIC2'), 'The second row must survive rollback.');
        Assert.AreEqual('Original', TestBuffer.Description, 'The first table was partially anonymized.');
        Assert.AreEqual('Original', Target.Description, 'The second table was partially anonymized.');
        RunLog.SetFilter("Entry No.", '>%1', LastEntryNo);
        RunLog.SetFilter("Table ID", '%1|%2', Database::"Test Buffer", Database::"Test PK Target");
        Assert.IsTrue(RunLog.IsEmpty(), 'The interrupted run left a log entry.');
        RecordAnonymizationField.SetFilter("Table ID", '%1|%2', Database::"Test Buffer", Database::"Test PK Target");
        RecordAnonymizationField.SetRange("Field No.", TestBuffer.FieldNo(Description));
        RecordAnonymizationField.DeleteAll(false);
        TestBuffer.Delete(false);
        Target.Delete(false);
    end;

    local procedure CheckNoFlags()
    var
        FieldSelection: Record "Record Anonymization Field";
    begin
        FieldSelection.SetRange(Anonymize, true);
        Assert.IsTrue(FieldSelection.IsEmpty(), 'Aborting: another field is flagged for anonymization.');
    end;

    local procedure FlagDescription(TableID: Integer; FieldNo: Integer)
    var
        FieldSelection: Record "Record Anonymization Field";
    begin
        FieldSelection.SetRange("Table ID", TableID);
        FieldSelection.SetRange("Field No.", FieldNo);
        FieldSelection.DeleteAll(false);
        FieldSelection.Validate("Table ID", TableID);
        FieldSelection.Method := Enum::"Anonymization Method"::"Replacement Text";
        FieldSelection.Validate("Field No.", FieldNo);
        FieldSelection.Anonymize := true;
        FieldSelection.Insert(true);
    end;
}
