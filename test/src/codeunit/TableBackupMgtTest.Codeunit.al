namespace RecordDeletionTool.Test;

using RecordDeletionTool;
using System.TestLibraries.Utilities;
using System.Utilities;

codeunit 60000 "TableBackupMgt Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        TableBackupMgt: Codeunit "Table Backup Mgt.";
        DecimalChoice: Integer;
        LastMessage: Text;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
        LastMessage := Message;
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.IsTrue(Question.Contains('cannot be backed up'), 'Unexpected confirmation: ' + Question);
        Reply := true;
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure CreateBackupStoresExpectedRecordCountAndData()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        EntryNo: Integer;
    begin
        // [GIVEN] Three records in the source table
        CreateTestBufferRecord('T001', 'First', 1, 1.1, true, 20260101D);
        CreateTestBufferRecord('T002', 'Second', 2, 2.2, false, 20260102D);
        CreateTestBufferRecord('T003', 'Third', 3, 3.3, true, 20260103D);

        // [WHEN] A JSON export backup is created for the table
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Unit test backup', true);

        // [THEN] The backup entry reflects the source data
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        Assert.AreEqual(3, TableBackup."No. of Records", 'Unexpected number of backed up records.');
        Assert.AreEqual(Enum::"Backup Type"::"JSON Export".AsInteger(), TableBackup."Backup Type".AsInteger(), 'Unexpected backup type.');

        TableBackup.CalcFields("Backup Data");
        Assert.IsTrue(TableBackup."Backup Data".HasValue(), 'Backup Data blob should not be empty.');

        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,MessageHandler')]
    procedure BackupAndRestoreRoundTripRestoresAllFields()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        EntryNo: Integer;
    begin
        // [GIVEN] Two records in the source table
        CreateTestBufferRecord('T101', 'Alpha', 10, 10.5, true, 20260201D);
        CreateTestBufferRecord('T102', 'Beta', 20, 20.75, false, 20260202D);

        // [GIVEN] A JSON export backup of the source table
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Round-trip test backup', true);

        // [GIVEN] All source records have been deleted
        TestBuffer.DeleteAll(false);
        Assert.IsTrue(TestBuffer.IsEmpty(), 'Test buffer should be empty before restore.');

        // [WHEN] The backup is restored directly (bypassing the interactive confirm dialog)
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        TableBackupMgt.RestoreFromJSON(TableBackup);

        // [THEN] Both records are restored with their original field values
        Assert.AreEqual(2, TestBuffer.Count(), 'Unexpected number of restored records.');

        Assert.IsTrue(TestBuffer.Get('T101'), 'Record T101 should exist after restore.');
        Assert.AreEqual('Alpha', TestBuffer.Description, 'Description does not match for T101.');
        Assert.AreEqual(10, TestBuffer."Integer Value", 'Integer Value does not match for T101.');
        Assert.AreEqual(10.5, TestBuffer."Decimal Value", 'Decimal Value does not match for T101.');
        Assert.IsTrue(TestBuffer."Boolean Value", 'Boolean Value does not match for T101.');
        Assert.AreEqual(20260201D, TestBuffer."Date Value", 'Date Value does not match for T101.');

        Assert.IsTrue(TestBuffer.Get('T102'), 'Record T102 should exist after restore.');
        Assert.AreEqual('Beta', TestBuffer.Description, 'Description does not match for T102.');
        Assert.AreEqual(20, TestBuffer."Integer Value", 'Integer Value does not match for T102.');
        Assert.AreEqual(20.75, TestBuffer."Decimal Value", 'Decimal Value does not match for T102.');
        Assert.IsFalse(TestBuffer."Boolean Value", 'Boolean Value does not match for T102.');
        Assert.AreEqual(20260202D, TestBuffer."Date Value", 'Date Value does not match for T102.');

        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure CreateBackupWithFilterOnlyBacksUpMatchingRecords()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        FilterView: Text;
        EntryNo: Integer;
    begin
        // [GIVEN] Three records, only some of which match a filter on Integer Value
        CreateTestBufferRecord('F001', 'First', 1, 1.1, true, 20260101D);
        CreateTestBufferRecord('F002', 'Second', 2, 2.2, false, 20260102D);
        CreateTestBufferRecord('F003', 'Third', 3, 3.3, true, 20260103D);

        TestBuffer.SetFilter("Integer Value", '>%1', 1);
        FilterView := TestBuffer.GetView(false);

        // [WHEN] A filtered JSON export backup is created
        EntryNo := TableBackupMgt.CreateBackupWithFilter(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Filtered backup', FilterView, true);

        // [THEN] Only the records matching the filter were backed up
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        Assert.AreEqual(2, TableBackup."No. of Records", 'Unexpected number of backed up records for the filtered backup.');

        TestBuffer.SetRange("Integer Value");
        TestBuffer.DeleteAll(false);
    end;

    [Test]
    procedure NormalizeFilterViewKeepsViewWithFilter()
    var
        TestBuffer: Record "Test Buffer";
        FilterView: Text;
    begin
        // [GIVEN] A view that filters on Integer Value
        TestBuffer.SetFilter("Integer Value", '>%1', 1);
        FilterView := TestBuffer.GetView(false);

        // [WHEN/THEN] The view is returned unchanged
        Assert.AreEqual(FilterView, TableBackupMgt.NormalizeFilterView(Database::"Test Buffer", FilterView), 'A view with a filter should be returned unchanged.');
    end;

    [Test]
    procedure NormalizeFilterViewReturnsEmptyForViewWithoutFilter()
    var
        TestBuffer: Record "Test Buffer";
    begin
        // [GIVEN] A view that only carries the sort order, as returned by the filter page for an untouched filter
        // [WHEN/THEN] No filter remains, so the result is empty
        Assert.AreEqual('', TableBackupMgt.NormalizeFilterView(Database::"Test Buffer", TestBuffer.GetView(false)), 'A sort-only view should be normalized to an empty text.');
        Assert.AreEqual('', TableBackupMgt.NormalizeFilterView(Database::"Test Buffer", ''), 'An empty view should stay empty.');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure CreateBackupWithFilterForSnapshotTypeDoesNotAssignSnapshotTableId()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        EntryNo: Integer;
    begin
        // [GIVEN] A record and a filtered snapshot backup request
        CreateTestBufferRecord('F101', 'First', 1, 1.1, true, 20260101D);
        TestBuffer.SetFilter("Integer Value", '>=%1', 1);

        // [WHEN] A filtered snapshot backup is created
        EntryNo := TableBackupMgt.CreateBackupWithFilter(Database::"Test Buffer", Enum::"Backup Type"::Snapshot, Enum::"Backup Operation Type"::"Manual Backup", 'Filtered snapshot', TestBuffer.GetView(false), true);

        // [THEN] The backup is stored as a snapshot without a snapshot table ID, as filtered snapshots always were
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        Assert.AreEqual(Enum::"Backup Type"::Snapshot.AsInteger(), TableBackup."Backup Type".AsInteger(), 'Unexpected backup type.');
        Assert.AreEqual(0, TableBackup."Snapshot Table ID", 'A filtered snapshot should not reserve a snapshot table ID.');

        TestBuffer.SetRange("Integer Value");
        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure CreateBackupWithSnapshotTypeAssignsSnapshotTableId()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        EntryNo: Integer;
    begin
        // [GIVEN] A record in the source table
        TestBuffer.DeleteAll(false);
        CreateTestBufferRecord('S001', 'Snap', 1, 1.1, true, 20260101D);

        // [WHEN] A snapshot backup is created
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::Snapshot, Enum::"Backup Operation Type"::"Manual Backup", 'Snapshot backup', true);

        // [THEN] A snapshot table ID is assigned and the record count is correct
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        Assert.AreEqual(Enum::"Backup Type"::Snapshot.AsInteger(), TableBackup."Backup Type".AsInteger(), 'Unexpected backup type.');
        Assert.AreNotEqual(0, TableBackup."Snapshot Table ID", 'Snapshot Table ID should have been assigned.');
        Assert.AreEqual(1, TableBackup."No. of Records", 'Unexpected number of backed up records.');

        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure CreateBackupWithFullBackupTypeStoresExpectedData()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        EntryNo: Integer;
    begin
        // [GIVEN] A record in the source table
        TestBuffer.DeleteAll(false);
        CreateTestBufferRecord('F101', 'Full', 1, 1.1, true, 20260101D);

        // [WHEN] A full backup is created
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"Full Backup", Enum::"Backup Operation Type"::"Manual Backup", 'Full backup', true);

        // [THEN] The backup entry reflects the source data
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        Assert.AreEqual(Enum::"Backup Type"::"Full Backup".AsInteger(), TableBackup."Backup Type".AsInteger(), 'Unexpected backup type.');
        Assert.AreEqual(1, TableBackup."No. of Records", 'Unexpected number of backed up records.');

        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,MessageHandler')]
    procedure BackupAndRestoreRoundTripRestoresTimeDateTimeAndGuidFields()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        ExpectedGuid: Guid;
        ExpectedDateTime: DateTime;
        EntryNo: Integer;
    begin
        // [GIVEN] A record using Time, DateTime and Guid fields
        TestBuffer.DeleteAll(false);
        ExpectedGuid := CreateGuid();
        ExpectedDateTime := CreateDateTime(20260301D, 083000T);

        TestBuffer.Init();
        TestBuffer."No." := 'T201';
        TestBuffer."Time Value" := 083000T;
        TestBuffer."DateTime Value" := ExpectedDateTime;
        TestBuffer."Guid Value" := ExpectedGuid;
        TestBuffer.Insert(false);

        // [GIVEN] A JSON export backup of the source table
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Time/DateTime/Guid backup', true);

        // [GIVEN] The source record has been deleted
        TestBuffer.DeleteAll(false);

        // [WHEN] The backup is restored directly
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        TableBackupMgt.RestoreFromJSON(TableBackup);

        // [THEN] Time, DateTime and Guid values are restored correctly
        Assert.IsTrue(TestBuffer.Get('T201'), 'Record T201 should exist after restore.');
        Assert.AreEqual(083000T, TestBuffer."Time Value", 'Time Value does not match.');
        Assert.AreEqual(ExpectedDateTime, TestBuffer."DateTime Value", 'DateTime Value does not match.');
        Assert.AreEqual(ExpectedGuid, TestBuffer."Guid Value", 'Guid Value does not match.');

        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,MessageHandler')]
    procedure BackupAndRestoreRoundTripRestoresEnumFieldAsOrdinal()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        EntryNo: Integer;
    begin
        // [GIVEN] A record with a non-default enum value
        TestBuffer.DeleteAll(false);
        TestBuffer.Init();
        TestBuffer."No." := 'E001';
        TestBuffer."Operation Type Value" := Enum::"Backup Operation Type"::"Before Deletion";
        TestBuffer.Insert(false);

        // [GIVEN] A JSON export backup of the source table
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Enum round-trip test backup', true);

        // [GIVEN] The source record has been deleted
        TestBuffer.DeleteAll(false);

        // [WHEN] The backup is restored directly
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        TableBackupMgt.RestoreFromJSON(TableBackup);

        // [THEN] The enum value is restored correctly via its ordinal, not its (locale-dependent) caption
        Assert.IsTrue(TestBuffer.Get('E001'), 'Record E001 should exist after restore.');
        Assert.AreEqual(Enum::"Backup Operation Type"::"Before Deletion".AsInteger(), TestBuffer."Operation Type Value".AsInteger(), 'Operation Type Value does not match after restore.');

        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure CreateBackupWithSnapshotTypeIncrementsSnapshotTableId()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        FirstEntryNo: Integer;
        SecondEntryNo: Integer;
        FirstSnapshotId: Integer;
    begin
        // [GIVEN] A record in the source table
        TestBuffer.DeleteAll(false);
        CreateTestBufferRecord('S101', 'Snap1', 1, 1.1, true, 20260101D);

        // [WHEN] Two snapshot backups are created in sequence
        FirstEntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::Snapshot, Enum::"Backup Operation Type"::"Manual Backup", 'Snapshot 1', true);
        SecondEntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::Snapshot, Enum::"Backup Operation Type"::"Manual Backup", 'Snapshot 2', true);

        // [THEN] The second snapshot gets the next sequential snapshot table ID
        Assert.IsTrue(TableBackup.Get(FirstEntryNo), 'First backup entry should exist.');
        FirstSnapshotId := TableBackup."Snapshot Table ID";
        Assert.IsTrue(TableBackup.Get(SecondEntryNo), 'Second backup entry should exist.');
        Assert.AreEqual(FirstSnapshotId + 1, TableBackup."Snapshot Table ID", 'Snapshot Table ID should increment sequentially.');

        TableBackup.SetFilter("Entry No.", '%1|%2', FirstEntryNo, SecondEntryNo);
        TableBackup.DeleteAll(false);
        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,MessageHandler')]
    procedure ViewBackupDataSucceedsWhenBackupDataExists()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        EntryNo: Integer;
    begin
        // [GIVEN] A backup with data
        TestBuffer.DeleteAll(false);
        CreateTestBufferRecord('V001', 'View', 1, 1.1, true, 20260101D);
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'View backup', true);

        // [WHEN/THEN] Viewing the backup data does not raise an error
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        TableBackupMgt.ViewBackupData(TableBackup);

        TableBackup.Delete(false);
        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ViewBackupDataErrorsWhenNoBackupDataExists()
    var
        TableBackup: Record "Table Backup";
    begin
        // [GIVEN] A backup entry without any backup data
        TableBackup.Init();
        TableBackup."Table ID" := Database::"Test Buffer";
        TableBackup.Insert(true);
        // CalcFields on a Blob field requires the row to be committed, not just visible in this transaction
        Commit();

        // [WHEN/THEN] Viewing the backup data raises the specific "no backup data" error
        asserterror TableBackupMgt.ViewBackupData(TableBackup);
        Assert.ExpectedError('No backup data found for this entry.');

        TableBackup.Delete(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ExportBackupToFileErrorsWhenNoBackupDataExists()
    var
        TableBackup: Record "Table Backup";
    begin
        // [GIVEN] A backup entry without any backup data
        TableBackup.Init();
        TableBackup."Table ID" := Database::"Test Buffer";
        TableBackup.Insert(true);
        // CalcFields on a Blob field requires the row to be committed, not just visible in this transaction
        Commit();

        // [WHEN/THEN] Exporting to file raises the specific "no backup data" error (the actual client download is not exercised in automated tests)
        asserterror TableBackupMgt.ExportBackupToFile(TableBackup);
        Assert.ExpectedError('No backup data found for this entry.');

        TableBackup.Delete(false);
    end;

    [Test]
    procedure DeleteSnapshotTableDoesNotErrorForAnyId()
    begin
        // [WHEN/THEN] Deleting a snapshot table never errors, regardless of the ID (no-op cleanup)
        TableBackupMgt.DeleteSnapshotTable(0);
        TableBackupMgt.DeleteSnapshotTable(99000001);
    end;

    [Test]
    procedure TableHasBlobFieldsReturnsTrueForTableWithBlobField()
    begin
        // [WHEN/THEN] A table known to contain a BLOB field (Table Backup itself, "Backup Data") is detected
        Assert.IsTrue(TableBackupMgt.TableHasBlobFields(Database::"Table Backup"), 'Table Backup should be detected as containing a BLOB field.');
    end;

    [Test]
    procedure TableHasBlobFieldsReturnsTrueForTableWithMediaField()
    begin
        // [WHEN/THEN] A table known to contain a Media field (Test Buffer, "Media Value") is detected
        Assert.IsTrue(TableBackupMgt.TableHasBlobFields(Database::"Test Buffer"), 'Test Buffer should be detected as containing a Media field.');
    end;

    [Test]
    procedure TableHasBlobFieldsReturnsFalseForTableWithoutBlobField()
    begin
        // [WHEN/THEN] A table without any BLOB/Media fields (Record Deletion) is not detected as containing one
        Assert.IsFalse(TableBackupMgt.TableHasBlobFields(Database::"Record Deletion"), 'Record Deletion should not be detected as containing a BLOB/Media field.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure RestoreFromJSONSkipsUnsupportedFieldTypeButStillRestoresTheRecord()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        OutStream: OutStream;
        JSONText: Text;
    begin
        // [GIVEN] A backup with a value for an unsupported field type (RecordID) alongside a valid value
        // for another field. A failed FieldRef.Value() assignment for a type like RecordID can corrupt the
        // whole record buffer, so such values must never be attempted - only skipped - rather than merely
        // caught after the fact; this must not prevent the rest of the record from being restored.
        TestBuffer.DeleteAll(false);
        JSONText := '[{"No.":"RID01","Description":"Should still be restored","Record ID Value":"not-a-valid-recordid"}]';

        TableBackup.Init();
        TableBackup."Table ID" := Database::"Test Buffer";
        TableBackup."Backup Type" := TableBackup."Backup Type"::"JSON Export";
        TableBackup."No. of Records" := 1;
        TableBackup.Insert(true);
        TableBackup."Backup Data".CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(JSONText);
        TableBackup.Modify(true);

        // [WHEN] The backup is restored
        TableBackupMgt.RestoreFromJSON(TableBackup);

        // [THEN] The record was restored - the unsupported field type is simply skipped, other fields are intact
        Assert.IsTrue(TestBuffer.Get('RID01'), 'Record should be restored even though it has a value for an unsupported field type.');
        Assert.AreEqual('Should still be restored', TestBuffer.Description, 'Other fields on the record should still be restored correctly.');

        TestBuffer.DeleteAll(false);
        TableBackup.Delete(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,MessageHandler')]
    procedure BackupAndRestoreRoundTripSucceedsForTableWithMediaField()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        EntryNo: Integer;
    begin
        // [GIVEN] Two records in a table that has a Media-type field ("Media Value") - regression test for
        // the "0 of N records restored" bug where every record failed because a Media/MediaSet field
        // exported as a non-blank value (an internal GUID reference) that then failed to restore.
        TestBuffer.DeleteAll(false);
        CreateTestBufferRecord('MD01', 'MediaTest1', 1, 1.1, true, 20260101D);
        CreateTestBufferRecord('MD02', 'MediaTest2', 2, 2.2, false, 20260102D);

        // [WHEN] A JSON export backup is created and restored
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Media field backup', true);
        TestBuffer.DeleteAll(false);

        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        TableBackupMgt.RestoreFromJSON(TableBackup);

        // [THEN] Both records were restored - a Media-type field on the table must not prevent restoring any record
        Assert.AreEqual(2, TestBuffer.Count(), 'Both records should have been restored despite the table having a Media-type field.');

        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,MessageHandler')]
    procedure BackupAndRestoreRoundTripPreservesLocaleSensitiveValues()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        ExpectedGuid: Guid;
        ExpectedDateTime: DateTime;
        EntryNo: Integer;
    begin
        // [GIVEN] A record whose values render differently depending on the regional settings
        // (group/decimal separators, date order, 12/24h clock). This test pins the Format 9 to
        // Evaluate 9 symmetry for every such type; CreateBackupStoresValuesInCultureInvariantFormat
        // pins the stored representation itself, because a session cannot switch its region here.
        TestBuffer.DeleteAll(false);
        ExpectedGuid := CreateGuid();
        ExpectedDateTime := CreateDateTime(20261231D, 235958T);

        TestBuffer.Init();
        TestBuffer."No." := 'L001';
        TestBuffer."Decimal Value" := -1234567.89;
        TestBuffer."Date Value" := 20260201D;
        TestBuffer."Time Value" := 134507T;
        TestBuffer."DateTime Value" := ExpectedDateTime;
        TestBuffer."Guid Value" := ExpectedGuid;
        TestBuffer.Insert(false);

        // [GIVEN] A JSON export backup of the source table, and the source record deleted afterwards
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Locale round-trip backup', true);
        TestBuffer.DeleteAll(false);

        // [WHEN] The backup is restored directly
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        TableBackupMgt.RestoreFromJSON(TableBackup);

        // [THEN] Every locale-sensitive value is restored bit-for-bit
        Assert.IsTrue(TestBuffer.Get('L001'), 'Record L001 should exist after restore.');
        Assert.AreEqual(-1234567.89, TestBuffer."Decimal Value", 'Decimal Value does not match.');
        Assert.AreEqual(20260201D, TestBuffer."Date Value", 'Date Value does not match.');
        Assert.AreEqual(134507T, TestBuffer."Time Value", 'Time Value does not match.');
        Assert.AreEqual(ExpectedDateTime, TestBuffer."DateTime Value", 'DateTime Value does not match.');
        Assert.AreEqual(ExpectedGuid, TestBuffer."Guid Value", 'Guid Value does not match.');

        TestBuffer.DeleteAll(false);
        TableBackup.Delete(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure CreateBackupStoresValuesInCultureInvariantFormat()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        InStream: InStream;
        JSONText: Text;
        EntryNo: Integer;
    begin
        // [GIVEN] A record with a decimal (fraction and thousands), a date and a boolean value
        TestBuffer.DeleteAll(false);
        CreateTestBufferRecord('I001', 'Invariant', 7, 1234567.89, true, 20260201D);

        // [WHEN] A JSON export backup is created
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Invariant format backup', true);

        // [THEN] The stored JSON uses the culture-invariant representation (Format 9), not the user's regional format
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        TableBackup.CalcFields("Backup Data");
        TableBackup."Backup Data".CreateInStream(InStream, TextEncoding::UTF8);
        InStream.ReadText(JSONText);

        Assert.IsTrue(JSONText.Contains('"Decimal Value":"1234567.89"'), 'Decimal should be stored with a dot and without group separators. JSON: ' + JSONText);
        Assert.IsTrue(JSONText.Contains('"Date Value":"2026-02-01"'), 'Date should be stored as yyyy-MM-dd. JSON: ' + JSONText);
        Assert.IsTrue(JSONText.Contains('"Boolean Value":"true"'), 'Boolean should be stored as the invariant literal true. JSON: ' + JSONText);

        TestBuffer.DeleteAll(false);
        TableBackup.Delete(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure CreateBackupWritesValidJSONArrayWithOneObjectPerRecord()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        InStream: InStream;
        Header: JsonObject;
        JSONArray: JsonArray;
        JSONToken: JsonToken;
        JSONText: Text;
        EntryNo: Integer;
    begin
        // [GIVEN] Three records, one with characters that must be escaped inside the streamed JSON
        TestBuffer.DeleteAll(false);
        CreateTestBufferRecord('S001', 'Plain', 1, 1, true, 20260101D);
        CreateTestBufferRecord('S002', 'With "quotes", comma and ] bracket', 2, 2, false, 20260102D);
        CreateTestBufferRecord('S003', 'Third', 3, 3, true, 20260103D);

        // [WHEN] A JSON export backup is created
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Streamed JSON backup', true);

        // [THEN] The stored text is a valid JSON array with exactly one object per record
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        TableBackup.CalcFields("Backup Data");
        TableBackup."Backup Data".CreateInStream(InStream, TextEncoding::UTF8);
        InStream.ReadText(JSONText);

        Assert.IsTrue(Header.ReadFrom(JSONText), 'Backup must be a JSON object.');
        Assert.AreEqual(2, Header.GetInteger('formatVersion'), 'Unexpected backup version.');
        Assert.AreEqual(Database::"Test Buffer", Header.GetInteger('tableId'), 'Unexpected table.');
        Assert.AreEqual(3, Header.GetInteger('recordCount'), 'Unexpected record count.');
        JSONArray := Header.GetArray('records');
        Assert.AreEqual(3, JSONArray.Count(), 'Unexpected number of JSON objects.');
        JSONArray.Get(1, JSONToken);
        Assert.IsTrue(JSONToken.IsObject(), 'Array entries should be JSON objects.');
        Assert.AreEqual('S002', GetJSONObjectText(JSONToken, 'No.'), 'The second array entry should be the second record.');
        JSONArray.Get(2, JSONToken);
        Assert.AreEqual('S003', GetJSONObjectText(JSONToken, 'No.'), 'The third array entry should be the third record.');
        Assert.IsTrue(JSONText.Contains('With \"quotes\", comma and ] bracket'), 'Special characters should be escaped. JSON: ' + JSONText);
        Assert.IsTrue(TableBackup."Backup Size (KB)" > 0, 'Backup size should be set.');

        TestBuffer.DeleteAll(false);
        TableBackup.Delete(false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure CreateBackupOfEmptyTableWritesEmptyJSONArray()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        InStream: InStream;
        JSONText: Text;
        EntryNo: Integer;
    begin
        // [GIVEN] An empty source table
        TestBuffer.DeleteAll(false);

        // [WHEN] A JSON export backup is created
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Empty table backup', true);

        // [THEN] The stored text is an empty JSON array
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        TableBackup.CalcFields("Backup Data");
        TableBackup."Backup Data".CreateInStream(InStream, TextEncoding::UTF8);
        InStream.ReadText(JSONText);
        Assert.AreEqual('{"formatVersion":2,"tableId":' + Format(Database::"Test Buffer", 0, 9) + ',"records":[],"recordCount":0}', JSONText, 'An empty backup must include an empty array and its metadata.');

        TableBackup.Delete(false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure RestoreFromJSONStillReadsLegacyRegionalValues()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        OutStream: OutStream;
        JSONText: Text;
    begin
        // [GIVEN] A backup written by a version before invariant serialization: values are in the
        // regional format of the user who created it. "Yes" is rejected by the invariant (Format 9)
        // parser and only readable through the fallback; like the Assert.ExpectedError texts in this
        // suite, it assumes an English session language.
        TestBuffer.DeleteAll(false);
        JSONText := '[{"No.":"LEG01","Description":"Legacy","Integer Value":"42","Decimal Value":"42","Boolean Value":"Yes"}]';

        TableBackup.Init();
        TableBackup."Table ID" := Database::"Test Buffer";
        TableBackup."Backup Type" := TableBackup."Backup Type"::"JSON Export";
        TableBackup."No. of Records" := 1;
        TableBackup.Insert(true);
        TableBackup."Backup Data".CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(JSONText);
        TableBackup.Modify(true);

        // [WHEN] The legacy backup is restored
        TableBackupMgt.RestoreFromJSON(TableBackup);

        // [THEN] "Yes" (not an invariant boolean literal) is still restored via the fallback; the numeric
        // values are valid in both representations and must simply come through unchanged
        Assert.IsTrue(TestBuffer.Get('LEG01'), 'Legacy record should be restored.');
        Assert.AreEqual(42, TestBuffer."Integer Value", 'Integer Value does not match.');
        Assert.AreEqual(42, TestBuffer."Decimal Value", 'Decimal Value does not match.');
        Assert.IsTrue(TestBuffer."Boolean Value", 'Boolean Value "Yes" should be restored via the legacy fallback.');

        TestBuffer.DeleteAll(false);
        TableBackup.Delete(false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure BackupAndRestoreRoundTripRestoresDurationDateFormulaOptionAndClosingDate()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        ExpectedDateFormula: DateFormula;
        ExpectedDuration: Duration;
        InStream: InStream;
        EntryNo: Integer;
        JSONText: Text;
    begin
        // [GIVEN] A record with Duration, DateFormula, Option and closing date values
        TestBuffer.DeleteAll(false);
        ExpectedDuration := 90061000; // 1 day, 1 hour, 1 minute, 1 second
        Evaluate(ExpectedDateFormula, '<1M-CM>');

        TestBuffer.Init();
        TestBuffer."No." := 'X001';
        TestBuffer."Duration Value" := ExpectedDuration;
        TestBuffer."Date Formula Value" := ExpectedDateFormula;
        TestBuffer."Option Value" := TestBuffer."Option Value"::Second;
        TestBuffer."Closing Date Value" := ClosingDate(20261231D);
        TestBuffer.Insert(false);

        // [GIVEN] A JSON export backup of the source table and the source record deleted afterwards
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'Special types backup', false);
        TestBuffer.DeleteAll(false);

        // [THEN] The closing date is stored as the prefix C plus the invariant normal date
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup entry should exist.');
        TableBackup.CalcFields("Backup Data");
        TableBackup."Backup Data".CreateInStream(InStream, TextEncoding::UTF8);
        InStream.ReadText(JSONText);
        Assert.IsTrue(JSONText.Contains('"Closing Date Value":"C2026-12-31"'), 'A closing date should be stored with the prefix C. JSON: ' + JSONText);

        // [WHEN] The backup is restored directly
        TableBackupMgt.RestoreFromJSON(TableBackup);

        // [THEN] All four values are restored unchanged, the closing date keeps its closing flag
        Assert.IsTrue(TestBuffer.Get('X001'), 'Record X001 should exist after restore.');
        Assert.AreEqual(ExpectedDuration, TestBuffer."Duration Value", 'Duration Value does not match.');
        Assert.AreEqual(Format(ExpectedDateFormula, 0, 9), Format(TestBuffer."Date Formula Value", 0, 9), 'Date Formula Value does not match.');
        Assert.AreEqual(TestBuffer."Option Value"::Second, TestBuffer."Option Value", 'Option Value does not match.');
        Assert.AreEqual(ClosingDate(20261231D), TestBuffer."Closing Date Value", 'Closing Date Value does not match.');

        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure RestoreFromJSONFailsOnlyTheRecordWithAnUnparseableValue()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        OutStream: OutStream;
    begin
        // [GIVEN] A backup with one record whose Integer Value cannot be converted and one valid record
        TestBuffer.DeleteAll(false);
        TableBackup.Init();
        TableBackup."Table ID" := Database::"Test Buffer";
        TableBackup.Insert(true);
        TableBackup."Backup Data".CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText('[{"No.":"BAD01","Integer Value":"abc"},{"No.":"OK01","Integer Value":"5"}]');
        TableBackup.Modify(true);

        // [WHEN] The backup is restored
        TableBackupMgt.RestoreFromJSON(TableBackup);

        // [THEN] The broken record is not restored with a default value, it counts as failed; the valid record is restored
        Assert.AreEqual('Restored 1 of 2 records. 1 records failed to insert (possibly due to duplicates or validation errors).', LastMessage, 'Unexpected result message.');
        Assert.IsFalse(TestBuffer.Get('BAD01'), 'The record with the unparseable value must not be restored.');
        Assert.IsTrue(TestBuffer.Get('OK01'), 'The valid record should be restored.');
        Assert.AreEqual(5, TestBuffer."Integer Value", 'Unexpected Integer Value.');

        TestBuffer.DeleteAll(false);
    end;

    [Test]
    procedure RestoreFromJSONErrorsWhenNoRecordCanBeRestored()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        OutStream: OutStream;
    begin
        // [GIVEN] A backup whose only record has an unparseable value
        TestBuffer.DeleteAll(false);
        TableBackup.Init();
        TableBackup."Table ID" := Database::"Test Buffer";
        TableBackup.Insert(true);
        TableBackup."Backup Data".CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText('[{"No.":"BAD02","Decimal Value":"not a number"}]');
        TableBackup.Modify(true);

        // [WHEN/THEN] The restore raises the specific error
        asserterror TableBackupMgt.RestoreFromJSON(TableBackup);
        Assert.ExpectedError('No records could be inserted. All 1 attempts failed.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure RestoreFromJSONReadsLegacyOptionCaption()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        OutStream: OutStream;
    begin
        // [GIVEN] A backup from before the ordinal format: the option is stored as its caption (assumes an English session language)
        TestBuffer.DeleteAll(false);
        TableBackup.Init();
        TableBackup."Table ID" := Database::"Test Buffer";
        TableBackup.Insert(true);
        TableBackup."Backup Data".CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText('[{"No.":"LEGO1","Option Value":"Second"}]');
        TableBackup.Modify(true);

        // [WHEN] The backup is restored
        TableBackupMgt.RestoreFromJSON(TableBackup);

        // [THEN] The caption is resolved to the option
        Assert.IsTrue(TestBuffer.Get('LEGO1'), 'The record should be restored.');
        Assert.AreEqual(TestBuffer."Option Value"::Second, TestBuffer."Option Value", 'The option caption should be restored.');

        TestBuffer.DeleteAll(false);
    end;

    [StrMenuHandler]
    procedure DecimalSeparatorHandler(Options: Text[1024]; var Choice: Integer; Instruction: Text[1024])
    begin
        Choice := DecimalChoice;
    end;

    local procedure ImportText(Data: Text): Integer
    var
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        Output: OutStream;
    begin
        TempBlob.CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText(Data);
        TempBlob.CreateInStream(Input, TextEncoding::UTF8);
        exit(TableBackupMgt.ImportBackupStream(Database::"Test Buffer", 'test.json', Input));
    end;

    local procedure SetBackupData(var TableBackup: Record "Table Backup"; Data: Text)
    var
        Output: OutStream;
    begin
        TableBackup.Init();
        TableBackup."Table ID" := Database::"Test Buffer";
        TableBackup.Insert(true);
        TableBackup."Backup Data".CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText(Data);
        TableBackup.Modify(true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure ImportMultilineBackupRestoresInvariantDecimal()
    var
        TableBackup: Record "Table Backup";
        TestBuffer: Record "Test Buffer";
        Data: TextBuilder;
    begin
        TestBuffer.DeleteAll(false);
        Data.AppendLine('{"formatVersion":2,"tableId":' + Format(Database::"Test Buffer", 0, 9) + ',');
        Data.AppendLine('"records":[{"No.":"NEW","Decimal Value":"1.234"}],"recordCount":1}');
        Assert.IsTrue(TableBackup.Get(ImportText(Data.ToText())), 'Imported backup not found.');
        Assert.AreEqual(1, TableBackup."No. of Records", 'Incorrect import count.');
        TableBackupMgt.RestoreFromJSON(TableBackup);
        Assert.IsTrue(TestBuffer.Get('NEW'), 'Missing imported record.');
        Assert.AreEqual(1.234, TestBuffer."Decimal Value", 'Versioned decimals must use the invariant format.');
        TestBuffer.DeleteAll(false);
    end;

    [Test]
    procedure ImportRejectsUnknownVersion()
    var
        TableBackup: Record "Table Backup";
        BeforeCount: Integer;
    begin
        BeforeCount := TableBackup.Count();
        asserterror ImportText('{"formatVersion":3,"tableId":' + Format(Database::"Test Buffer", 0, 9) + ',"records":[],"recordCount":0}');
        Assert.ExpectedError('Unsupported or missing backup format version');
        Assert.AreEqual(BeforeCount, TableBackup.Count(), 'Invalid import left a backup.');
    end;

    [Test]
    procedure ImportRejectsWrongTable()
    var
        TableBackup: Record "Table Backup";
        BeforeCount: Integer;
    begin
        BeforeCount := TableBackup.Count();
        asserterror ImportText('{"formatVersion":2,"tableId":' + Format(Database::"Test PK Target", 0, 9) + ',"records":[],"recordCount":0}');
        Assert.ExpectedError('does not match the selected table');
        Assert.AreEqual(BeforeCount, TableBackup.Count(), 'Invalid import left a backup.');
    end;

    [Test]
    procedure ImportRejectsCountMismatch()
    var
        TableBackup: Record "Table Backup";
        BeforeCount: Integer;
    begin
        BeforeCount := TableBackup.Count();
        asserterror ImportText('{"formatVersion":2,"tableId":' + Format(Database::"Test Buffer", 0, 9) + ',"records":[],"recordCount":1}');
        Assert.ExpectedError('record count is missing');
        Assert.AreEqual(BeforeCount, TableBackup.Count(), 'Invalid import left a backup.');
    end;

    [Test]
    procedure ImportRejectsInvalidJSON()
    var
        TableBackup: Record "Table Backup";
        BeforeCount: Integer;
    begin
        BeforeCount := TableBackup.Count();
        asserterror ImportText('{');
        Assert.ExpectedError('invalid JSON format');
        Assert.AreEqual(BeforeCount, TableBackup.Count(), 'Invalid import left a backup.');
    end;

    [Test]
    procedure ImportRejectsInvalidRow()
    var
        TableBackup: Record "Table Backup";
        BeforeCount: Integer;
    begin
        BeforeCount := TableBackup.Count();
        asserterror ImportText('[{"No.":"A"},false]');
        Assert.ExpectedError('Record 2 must be a JSON object');
        Assert.AreEqual(BeforeCount, TableBackup.Count(), 'Invalid import left a backup.');
    end;

    [Test]
    procedure ImportRejectsMissingKey()
    var
        TableBackup: Record "Table Backup";
        BeforeCount: Integer;
    begin
        BeforeCount := TableBackup.Count();
        asserterror ImportText('[{"No.":"A"},{"Description":"B"}]');
        Assert.ExpectedError('Record 2 is missing the primary key field');
        Assert.AreEqual(BeforeCount, TableBackup.Count(), 'Invalid import left a backup.');
    end;

    [Test]
    procedure ImportRejectsNullKey()
    var
        TableBackup: Record "Table Backup";
        BeforeCount: Integer;
    begin
        BeforeCount := TableBackup.Count();
        asserterror ImportText('[{"No.":null}]');
        Assert.ExpectedError('missing the primary key field');
        Assert.AreEqual(BeforeCount, TableBackup.Count(), 'Invalid import left a backup.');
    end;

    [Test]
    procedure ImportRejectsLongKey()
    var
        TableBackup: Record "Table Backup";
        BeforeCount: Integer;
    begin
        BeforeCount := TableBackup.Count();
        asserterror ImportText('[{"No.":"123456789012345678901"}]');
        Assert.ExpectedError('invalid value for field');
        Assert.AreEqual(BeforeCount, TableBackup.Count(), 'Invalid import left a backup.');
    end;

    [Test]
    procedure ImportRejectsInvalidDecimal()
    var
        TableBackup: Record "Table Backup";
        BeforeCount: Integer;
    begin
        BeforeCount := TableBackup.Count();
        asserterror ImportText('{"formatVersion":2,"tableId":' + Format(Database::"Test Buffer", 0, 9) + ',"records":[{"No.":"D","Decimal Value":"bad"}],"recordCount":1}');
        Assert.ExpectedError('invalid value for field');
        Assert.AreEqual(BeforeCount, TableBackup.Count(), 'Invalid import left a backup.');
    end;

    [Test]
    procedure RestoreChecksLastRowBeforeInserting()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
    begin
        TestBuffer.DeleteAll(false);
        SetBackupData(TableBackup, '{"formatVersion":2,"tableId":' + Format(Database::"Test Buffer", 0, 9) + ',"records":[{"No.":"A"},{"No.":"B","Integer Value":"bad"}],"recordCount":2}');
        asserterror TableBackupMgt.RestoreFromJSON(TableBackup);
        Assert.ExpectedError('Record 2 contains an invalid value');
        Assert.IsTrue(TestBuffer.IsEmpty(), 'No record should be inserted.');
    end;

    [Test]
    [HandlerFunctions('DecimalSeparatorHandler,MessageHandler')]
    procedure RestoreLegacyDecimalComma()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
    begin
        TestBuffer.DeleteAll(false);
        DecimalChoice := 3;
        Assert.IsTrue(TableBackup.Get(ImportText('[{"No.":"OLD","Decimal Value":"1.234"},{"No.":"OLD2","Decimal Value":"2.345"}]')), 'Imported backup not found.');
        TableBackupMgt.RestoreFromJSON(TableBackup);
        Assert.IsTrue(TestBuffer.Get('OLD'), 'Missing legacy record.');
        Assert.AreEqual(1234, TestBuffer."Decimal Value", 'Wrong decimal interpretation.');
        Assert.IsTrue(TestBuffer.Get('OLD2'), 'Missing second legacy record.');
        Assert.AreEqual(2345, TestBuffer."Decimal Value", 'Choice must apply to the entire backup.');
        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('DecimalSeparatorHandler,MessageHandler')]
    procedure RestoreLegacyDecimalPoint()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
    begin
        TestBuffer.DeleteAll(false);
        DecimalChoice := 2;
        Assert.IsTrue(TableBackup.Get(ImportText('[{"No.":"OLD","Decimal Value":"1.234"},{"No.":"OLD2","Decimal Value":"2.345"}]')), 'Imported backup not found.');
        TableBackupMgt.RestoreFromJSON(TableBackup);
        Assert.IsTrue(TestBuffer.Get('OLD'), 'Missing legacy record.');
        Assert.AreEqual(1.234, TestBuffer."Decimal Value", 'Wrong decimal interpretation.');
        Assert.IsTrue(TestBuffer.Get('OLD2'), 'Missing second legacy record.');
        Assert.AreEqual(2.345, TestBuffer."Decimal Value", 'Choice must apply to the entire backup.');
        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('DecimalSeparatorHandler')]
    procedure RestoreLegacyDecimalCancel()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
    begin
        TestBuffer.DeleteAll(false);
        DecimalChoice := 1;
        SetBackupData(TableBackup, '[{"No.":"OLD","Decimal Value":"1.234"}]');
        asserterror TableBackupMgt.RestoreFromJSON(TableBackup);
        Assert.ExpectedError('Restore stopped.');
        Assert.IsTrue(TestBuffer.IsEmpty(), 'Cancel must prevent inserts.');
    end;

    [Test]
    procedure ImportRejectsUnknownVersionedField()
    begin
        asserterror ImportText('{"formatVersion":2,"tableId":' + Format(Database::"Test Buffer", 0, 9) + ',"records":[{"No.":"A","Removed Field":"X"}],"recordCount":1}');
        Assert.ExpectedError('Record 1 contains field Removed Field');
    end;

    [Test]
    procedure ImportRejectsRegionalDecimalInVersionedBackup()
    begin
        asserterror ImportText('{"formatVersion":2,"tableId":' + Format(Database::"Test Buffer", 0, 9) + ',"records":[{"No.":"A","Decimal Value":"1,234"}],"recordCount":1}');
        Assert.ExpectedError('Record 1 contains an invalid value');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure LegacyEmptyCodeDoesNotReusePreviousKey()
    var
        TableBackup: Record "Table Backup";
        TestBuffer: Record "Test Buffer";
    begin
        TestBuffer.DeleteAll(false);
        SetBackupData(TableBackup, '[{"No.":"FIRST"},{"No.":"","Description":"Empty key"}]');
        TableBackupMgt.RestoreFromJSON(TableBackup);
        Assert.IsTrue(TestBuffer.Get(''), 'An empty key must not reuse the previous key.');
        Assert.AreEqual('Empty key', TestBuffer.Description, 'Wrong record.');
        TestBuffer.DeleteAll(false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure BackupRestoresBigIntegerAboveIntegerRange()
    var
        TestBuffer: Record "Test Buffer";
        TableBackup: Record "Table Backup";
        Expected: BigInteger;
        EntryNo: Integer;
    begin
        TestBuffer.DeleteAll(false);
        Expected := 2147483647;
        Expected += 1;
        TestBuffer.Init();
        TestBuffer."No." := 'BIG';
        TestBuffer."Big Integer Value" := Expected;
        TestBuffer.Insert(false);
        EntryNo := TableBackupMgt.CreateBackup(Database::"Test Buffer", Enum::"Backup Type"::"JSON Export", Enum::"Backup Operation Type"::"Manual Backup", 'BigInteger', false);
        Assert.IsTrue(TableBackup.Get(EntryNo), 'Backup not found.');
        TestBuffer.DeleteAll(false);
        TableBackupMgt.RestoreFromJSON(TableBackup);
        Assert.IsTrue(TestBuffer.Get('BIG'), 'Missing record with a large integer.');
        Assert.AreEqual(Expected, TestBuffer."Big Integer Value", 'Large integer changed during restore.');
        TestBuffer.DeleteAll(false);
    end;

    local procedure GetJSONObjectText(JSONToken: JsonToken; PropertyName: Text): Text
    var
        PropertyToken: JsonToken;
    begin
        JSONToken.AsObject().Get(PropertyName, PropertyToken);
        exit(PropertyToken.AsValue().AsText());
    end;

    local procedure CreateTestBufferRecord(No: Code[20]; Description: Text[100]; IntegerValue: Integer; DecimalValue: Decimal; BooleanValue: Boolean; DateValue: Date)
    var
        TestBuffer: Record "Test Buffer";
    begin
        TestBuffer.Init();
        TestBuffer."No." := No;
        TestBuffer.Description := Description;
        TestBuffer."Integer Value" := IntegerValue;
        TestBuffer."Decimal Value" := DecimalValue;
        TestBuffer."Boolean Value" := BooleanValue;
        TestBuffer."Date Value" := DateValue;
        TestBuffer.Insert(false);
    end;
}
