namespace RecordDeletionTool;

using System.Reflection;
using System.Utilities;

/// <summary>
/// Creates, restores, exports and imports backups of table data.
/// </summary>
codeunit 50001 "Table Backup Mgt."
{
    Permissions = tabledata "Table Backup" = rimd;

    internal procedure CreateBackup(TableID: Integer; BackupType: Enum "Backup Type"; OperationType: Enum "Backup Operation Type"; BackupDescription: Text[250]; ConfirmUnsupportedFields: Boolean): Integer
    var
        TableBackup: Record "Table Backup";
        ProgressDialog: Dialog;
        BackupTypeToUse: Enum "Backup Type";
    begin
        // AL does not short-circuit "and" - ConfirmBackupWithBlobFields must only be called (it has the
        // side effect of showing a dialog) when ConfirmUnsupportedFields is actually true.
        if ConfirmUnsupportedFields then
            if not ConfirmBackupWithBlobFields(TableID) then
                exit(0);

        BackupTypeToUse := GetBackupTypeToUse(BackupType);

        TableBackup.Init();
        TableBackup.Validate("Table ID", TableID);
        TableBackup.Validate("Backup Type", BackupTypeToUse);
        TableBackup.Validate("Operation Type", OperationType);
        TableBackup.Validate(Description, BackupDescription);
        TableBackup.Insert(true);

        OpenBackupProgressDialog(ProgressDialog, TableBackup, 'Converting data to backup format...');
        if BackupTypeToUse = BackupTypeToUse::Snapshot then
            AssignSnapshotTableId(TableBackup);
        ExportTableToJSON(TableBackup, ProgressDialog);
        CloseProgressDialogIfAllowed(ProgressDialog);

        TableBackup.Modify(true);
        exit(TableBackup."Entry No.");
    end;

    internal procedure CreateBackupWithFilter(TableID: Integer; BackupType: Enum "Backup Type"; OperationType: Enum "Backup Operation Type"; BackupDescription: Text[250]; FilterView: Text; ConfirmUnsupportedFields: Boolean): Integer
    var
        TableBackup: Record "Table Backup";
        ProgressDialog: Dialog;
        BackupTypeToUse: Enum "Backup Type";
    begin
        // AL does not short-circuit "and" - ConfirmBackupWithBlobFields must only be called (it has the
        // side effect of showing a dialog) when ConfirmUnsupportedFields is actually true.
        if ConfirmUnsupportedFields then
            if not ConfirmBackupWithBlobFields(TableID) then
                exit(0);

        BackupTypeToUse := GetBackupTypeToUse(BackupType);

        TableBackup.Init();
        TableBackup.Validate("Table ID", TableID);
        TableBackup.Validate("Backup Type", BackupTypeToUse);
        TableBackup.Validate("Operation Type", OperationType);
        TableBackup.Validate(Description, BackupDescription);
        TableBackup.Validate("Filter View", CopyStr(FilterView, 1, MaxStrLen(TableBackup."Filter View")));
        TableBackup.Insert(true);

        OpenBackupProgressDialog(ProgressDialog, TableBackup, 'Converting filtered data to backup format...');
        ExportTableToJSONWithFilter(TableBackup, FilterView, ProgressDialog);
        CloseProgressDialogIfAllowed(ProgressDialog);

        TableBackup.Modify(true);
        exit(TableBackup."Entry No.");
    end;

    /// <summary>
    /// Validates the view against the table and returns it, or an empty text if the view sets no filter (e.g. only a sort order).
    /// </summary>
    internal procedure NormalizeFilterView(TableID: Integer; FilterView: Text): Text
    var
        RecordRef: RecordRef;
    begin
        if FilterView = '' then
            exit('');

        RecordRef.Open(TableID);
        RecordRef.SetView(FilterView);
        if not RecordRef.HasFilter() then
            exit('');

        exit(FilterView);
    end;

    local procedure GetBackupTypeToUse(BackupType: Enum "Backup Type"): Enum "Backup Type"
    begin
        // Ensure a valid backup type is used (fallback to JSON Export if 0)
        if BackupType.AsInteger() = 0 then
            exit(BackupType::"JSON Export");
        exit(BackupType);
    end;

    local procedure OpenBackupProgressDialog(var ProgressDialog: Dialog; TableBackup: Record "Table Backup"; StatusText: Text)
    var
        CreatingBackupTxt: Label 'Creating Backup...\\Table ID: #1######\\Records: #2######\\Status: #3##################', Comment = '%1 = Table ID, %2 = No. of Records, %3 = Status';
    begin
        if not GuiAllowed() then
            exit;
        ProgressDialog.Open(CreatingBackupTxt);
        ProgressDialog.Update(1, TableBackup."Table ID");
        ProgressDialog.Update(3, StatusText);
    end;

    local procedure CloseProgressDialogIfAllowed(var ProgressDialog: Dialog)
    begin
        if GuiAllowed() then
            ProgressDialog.Close();
    end;

    local procedure ExportTableToJSON(var TableBackup: Record "Table Backup"; var ProgressDialog: Dialog)
    var
        RecordRef: RecordRef;
    begin
        if GuiAllowed() then
            ProgressDialog.Update(3, 'Reading table data...');

        RecordRef.Open(TableBackup."Table ID");
        WriteTableToBackupBlob(TableBackup, RecordRef, ProgressDialog);
        RecordRef.Close();
    end;

    local procedure ExportTableToJSONWithFilter(var TableBackup: Record "Table Backup"; FilterView: Text; var ProgressDialog: Dialog)
    var
        RecordRef: RecordRef;
    begin
        if GuiAllowed() then
            ProgressDialog.Update(3, 'Reading filtered table data...');

        RecordRef.Open(TableBackup."Table ID");
        RecordRef.SetView(FilterView);
        WriteTableToBackupBlob(TableBackup, RecordRef, ProgressDialog);
        RecordRef.Close();
    end;

    local procedure WriteTableToBackupBlob(var TableBackup: Record "Table Backup"; var RecordRef: RecordRef; var ProgressDialog: Dialog)
    var
        OutStream: OutStream;
        WrittenChars: BigInteger;
    begin
        TableBackup."Backup Data".CreateOutStream(OutStream, TextEncoding::UTF8);
        WrittenChars := WriteRecordsAsJSON(RecordRef, OutStream, ProgressDialog, TableBackup."No. of Records");

        TableBackup.Validate("Backup Size (KB)", Round(WrittenChars / 1024, 0.01));
        TableBackup.Validate("File Name", CopyStr(GetBackupFileName(TableBackup), 1, MaxStrLen(TableBackup."File Name")));

        if GuiAllowed() then
            ProgressDialog.Update(3, 'Backup completed');
    end;

    // Writes the JSON array record by record, so neither the whole array nor its text lives in memory.
    // Write the actual count last so a concurrent change cannot invalidate the header.
    local procedure WriteRecordsAsJSON(var RecordRef: RecordRef; var OutStream: OutStream; var ProgressDialog: Dialog; var CurrentRecord: Integer): BigInteger
    var
        TempExportField: Record Field temporary;
        JSONObject: JsonObject;
        Boundary: Text;
        RecordCount: Integer;
        WrittenChars: BigInteger;
        RecordJSONText: Text;
    begin
        CollectTableFields(RecordRef.Number(), TempExportField);
        RecordCount := RecordRef.Count();
        if GuiAllowed() then
            ProgressDialog.Update(2, RecordCount);

        CurrentRecord := 0;
        Boundary := '{"formatVersion":2,"tableId":' + Format(RecordRef.Number(), 0, 9) + ',"records":[';
        OutStream.WriteText(Boundary);
        WrittenChars := StrLen(Boundary);

        if RecordRef.FindSet() then
            repeat
                CurrentRecord += 1;
                UpdateProgressIfNeeded(ProgressDialog, CurrentRecord, RecordCount);

                JSONObject := ConvertRecordToJSON(RecordRef, TempExportField);
                JSONObject.WriteTo(RecordJSONText);
                if CurrentRecord > 1 then begin
                    OutStream.WriteText(',');
                    WrittenChars += 1;
                end;
                OutStream.WriteText(RecordJSONText);
                WrittenChars += StrLen(RecordJSONText);
            until RecordRef.Next() = 0;

        Boundary := '],"recordCount":' + Format(CurrentRecord, 0, 9) + '}';
        OutStream.WriteText(Boundary);
        exit(WrittenChars + StrLen(Boundary));
    end;

    // Loads the field metadata once per table instead of re-querying the Field system table for every
    // single data record (major performance gain on large tables). Shared by export and restore.
    local procedure CollectTableFields(TableID: Integer; var TempCachedField: Record Field temporary)
    var
        Field: Record Field;
    begin
        Field.SetRange(TableNo, TableID);
        Field.SetRange(Class, Field.Class::Normal);
        Field.SetRange(ObsoleteState, Field.ObsoleteState::No);

        if Field.FindSet() then
            repeat
                TempCachedField := Field;
                TempCachedField.Insert(false);
            until Field.Next() = 0;
    end;

    local procedure UpdateProgressIfNeeded(var ProgressDialog: Dialog; CurrentRecord: Integer; RecordCount: Integer)
    var
        ProcessingRecordLbl: Label 'Processing record %1 of %2...', Comment = 'DEU="Verarbeite Datensatz %1 von %2...",ESP="Procesando registro %1 de %2...",PLACEHOLDER="%1 = Current record number, %2 = Total records"';
    begin
        if not GuiAllowed() then
            exit;

        if (CurrentRecord mod 100 = 0) or (CurrentRecord = RecordCount) then
            ProgressDialog.Update(3, StrSubstNo(ProcessingRecordLbl, CurrentRecord, RecordCount));
    end;

    local procedure ConvertRecordToJSON(var RecordRef: RecordRef; var TempExportField: Record Field temporary): JsonObject
    var
        JSONObject: JsonObject;
    begin
        Clear(JSONObject);

        if TempExportField.FindSet() then
            repeat
                AddRecordFieldToJSON(RecordRef, TempExportField, JSONObject);
            until TempExportField.Next() = 0;

        exit(JSONObject);
    end;

    local procedure AddRecordFieldToJSON(var RecordRef: RecordRef; Field: Record Field; var JSONObject: JsonObject)
    var
        FieldRef: FieldRef;
    begin
        // Only field types with a known-safe, round-trippable text representation are exported - anything
        // else (BLOB, Media, MediaSet, RecordID, etc.) is skipped entirely, both here and on restore.
        if not IsFieldTypeSupportedForBackup(Field.Type) then
            exit;

        FieldRef := RecordRef.Field(Field."No.");
        AddFieldToJSON(JSONObject, Field.FieldName, GetFieldValueAsText(FieldRef, Field.Type));
    end;

#pragma warning disable LC0010, LC0088
    local procedure IsFieldTypeSupportedForBackup(FieldType: Option): Boolean
    var
        Field: Record Field;
    begin
        exit(FieldType in [
            Field.Type::Integer, Field.Type::BigInteger, Field.Type::Decimal, Field.Type::Boolean,
            Field.Type::Date, Field.Type::Time, Field.Type::DateTime, Field.Type::GUID,
            Field.Type::Option, Field.Type::Text, Field.Type::Code,
            Field.Type::Duration, Field.Type::DateFormula]);
    end;
#pragma warning restore LC0010, LC0088

#pragma warning disable LC0010, LC0088
    local procedure GetFieldValueAsText(var FieldRef: FieldRef; FieldType: Option): Text
    var
        Field: Record Field;
    begin
        // Every non-text value is stored in the culture-invariant XML format (Format 9), so a backup created
        // under one regional setting can be restored under another. Text and Code are written verbatim.
        if FieldType in [Field.Type::Text, Field.Type::Code] then
            exit(Format(FieldRef.Value()));
        if FieldType = Field.Type::Date then
            exit(GetDateAsText(FieldRef));
        exit(Format(FieldRef.Value(), 0, 9));
    end;
#pragma warning restore LC0010, LC0088

    local procedure GetDateAsText(var FieldRef: FieldRef): Text
    var
        DateValue: Date;
    begin
        // Format 9 drops the closing date flag, so a closing date is stored as the prefix C plus the normal date.
        DateValue := FieldRef.Value();
        if DateValue = 0D then
            exit('');

        if DateValue <> NormalDate(DateValue) then
            exit(ClosingDatePrefixTok + Format(NormalDate(DateValue), 0, 9));
        exit(Format(DateValue, 0, 9));
    end;

    local procedure AddFieldToJSON(var JSONObject: JsonObject; FieldName: Text; FieldValue: Text)
    var
        JSONValue: JsonValue;
    begin
        JSONValue.SetValue(FieldValue);
        JSONObject.Add(FieldName, JSONValue);
    end;

    local procedure AssignSnapshotTableId(var TableBackup: Record "Table Backup")
    begin
        // Snapshots are stored as JSON like every other backup type; only the ID is reserved (nothing else is stored under it).
        TableBackup.Validate("Snapshot Table ID", GetNextSnapshotTableId());
    end;

    internal procedure RestoreBackup(var TableBackup: Record "Table Backup")
    var
        ConfirmManagement: Codeunit "Confirm Management";
        RestoreConfirmQst: Label 'Do you want to restore %1 records to table %2? This will INSERT the backed up records.\\Warning: This may create duplicate records if they still exist!', Comment = '%1 = No. of Records, %2 = Table ID';
    begin
        TableBackup.CalcFields("Table Name");
        if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(RestoreConfirmQst, TableBackup."No. of Records", TableBackup."Table Name"), false) then
            exit;

        // Every backup type is stored as JSON
        RestoreFromJSON(TableBackup);

        // RestoreFromJSON already shows the appropriate result message (success or partial, via
        // ValidateRestoreResult) - showing another one here would just duplicate it.
        TableBackup.Validate(Restored, true);
        TableBackup.Validate("Restore Date Time", CurrentDateTime());
        TableBackup.Modify(true);
    end;

#pragma warning disable LC0010, LC0090
    // internal (not local) so the test app can exercise the restore logic directly, bypassing the interactive confirm dialog
    internal procedure RestoreFromJSON(var TableBackup: Record "Table Backup")
    var
        TempRestoreField: Record Field temporary;
        RecordRef: RecordRef;
        InStream: InStream;
        i: Integer;
        InsertedCount: Integer;
        FailedCount: Integer;
        JSONArray: JsonArray;
        Root: JsonToken;
        Legacy: Boolean;
        ProgressDialog: Dialog;
        RestoringTxt: Label 'Restoring records...\\Processed: #1######\\Inserted: #2######\\Failed: #3######', Comment = '#1 = Processed count, #2 = Inserted count, #3 = Failed count';
        NoRecordsInBackupErr: Label 'No records found in backup data.';
    begin
        TableBackup.CalcFields("Backup Data", "Table Name");
        TableBackup."Backup Data".CreateInStream(InStream, TextEncoding::UTF8);
        Legacy := ReadBackup(InStream, TableBackup."Table ID", JSONArray, Root);

        if JSONArray.Count() = 0 then
            Error(NoRecordsInBackupErr);

        CollectTableFields(TableBackup."Table ID", TempRestoreField);
        CheckRows(TableBackup."Table ID", JSONArray, Legacy, true, TempRestoreField);
        RecordRef.Open(TableBackup."Table ID");

        if GuiAllowed() then
            InitializeProgressDialog(ProgressDialog, RestoringTxt);

        for i := 0 to JSONArray.Count() - 1 do
            ProcessRestoreRecord(RecordRef, TempRestoreField, JSONArray, i, InsertedCount, FailedCount, ProgressDialog);

        RecordRef.Close();

        if GuiAllowed() then
            FinalizeProgressDialog(ProgressDialog, JSONArray.Count(), InsertedCount, FailedCount);

        ValidateRestoreResult(InsertedCount, FailedCount, JSONArray.Count(), TableBackup."Table Name");
    end;
#pragma warning restore LC0010, LC0090

    local procedure InitializeProgressDialog(var ProgressDialog: Dialog; ProgressText: Text)
    begin
        ProgressDialog.Open(ProgressText);
        ProgressDialog.Update(1, 0);
        ProgressDialog.Update(2, 0);
        ProgressDialog.Update(3, 0);
    end;

    local procedure ProcessRestoreRecord(var RecordRef: RecordRef; var TempRestoreField: Record Field temporary; var JSONArray: JsonArray; Index: Integer; var InsertedCount: Integer; var FailedCount: Integer; var ProgressDialog: Dialog)
    var
        JSONToken: JsonToken;
    begin
        JSONArray.Get(Index, JSONToken);
        if not JSONToken.IsObject() then
            exit;

        if InsertRecordFromJSON(RecordRef, TempRestoreField, JSONToken.AsObject()) then
            InsertedCount += 1
        else
            FailedCount += 1;

        if GuiAllowed() and ((Index mod 10) = 0) then
            UpdateProgressDialog(ProgressDialog, Index + 1, InsertedCount, FailedCount);
    end;

    local procedure UpdateProgressDialog(var ProgressDialog: Dialog; Processed: Integer; Inserted: Integer; Failed: Integer)
    begin
        ProgressDialog.Update(1, Processed);
        ProgressDialog.Update(2, Inserted);
        ProgressDialog.Update(3, Failed);
    end;

    local procedure FinalizeProgressDialog(var ProgressDialog: Dialog; TotalCount: Integer; InsertedCount: Integer; FailedCount: Integer)
    begin
        UpdateProgressDialog(ProgressDialog, TotalCount, InsertedCount, FailedCount);
        ProgressDialog.Close();
    end;

    local procedure ValidateRestoreResult(InsertedCount: Integer; FailedCount: Integer; TotalCount: Integer; TableName: Text)
    var
        AllInsertFailedErr: Label 'No records could be inserted. All %1 attempts failed.', Comment = '%1 = Number of failed attempts';
        PartialRestoreMsg: Label 'Restored %1 of %2 records. %3 records failed to insert (possibly due to duplicates or validation errors).', Comment = '%1 = Inserted count, %2 = Total count, %3 = Failed count';
    begin
        if InsertedCount = 0 then
            Error(AllInsertFailedErr, FailedCount);

        if FailedCount > 0 then
            Message(PartialRestoreMsg, InsertedCount, TotalCount, FailedCount)
        else
            Message(StrSubstNo(BackupRestoredMsg, InsertedCount, TableName));
    end;

    local procedure InsertRecordFromJSON(var RecordRef: RecordRef; var TempRestoreField: Record Field temporary; JSONObject: JsonObject): Boolean
    var
        InsertResult: Boolean;
    begin
        RecordRef.Init();

        // A single field with a value that cannot be parsed into its target type (e.g. a malformed
        // GUID/RecordID) must fail only this one record, not abort the whole restore operation.
        if not TryPopulateRecordFieldsFromJSON(RecordRef, TempRestoreField, JSONObject) then
            exit(false);

        // Use Insert(true) to ensure system fields like SystemId are properly set
        InsertResult := RecordRef.Insert(true);

        exit(InsertResult);
    end;

    // Wrapped as a TryFunction: field-by-field population is pure in-memory work on RecordRef (no DB
    // write happens until the caller's later Insert()), so catching failures here is safe on SaaS.
    [TryFunction]
    local procedure TryPopulateRecordFieldsFromJSON(var RecordRef: RecordRef; var TempRestoreField: Record Field temporary; JSONObject: JsonObject)
    begin
        PopulateRecordFieldsFromJSON(RecordRef, TempRestoreField, JSONObject);
    end;

    local procedure PopulateRecordFieldsFromJSON(var RecordRef: RecordRef; var TempRestoreField: Record Field temporary; JSONObject: JsonObject): Integer
    var
        FieldsSet: Integer;
    begin
        FieldsSet := 0;

        if TempRestoreField.FindSet() then
            repeat
                SetFieldValueFromJSON(RecordRef, TempRestoreField, JSONObject);
                FieldsSet += 1;
            until TempRestoreField.Next() = 0;

        exit(FieldsSet);
    end;

    local procedure SetFieldValueFromJSON(var RecordRef: RecordRef; Field: Record Field; JSONObject: JsonObject)
    var
        JSONToken: JsonToken;
        FieldValue: Text;
    begin
        if not JSONObject.Get(Field.FieldName, JSONToken) then
            exit;

        if JSONToken.AsValue().IsNull() then
            exit;

        FieldValue := JSONToken.AsValue().AsText();
        // Init keeps the primary key. Explicitly assign empty text and code components.
        if FieldValue = '' then
            if not (Field.Type in [Field.Type::Text, Field.Type::Code]) then
                exit;

        // A failed FieldRef.Value() call for an unsupported type can corrupt the whole record buffer,
        // so such values are never attempted at all.
        if not IsFieldTypeSupportedForBackup(Field.Type) then
            exit;

        AssignFieldValueToRecord(RecordRef, Field, FieldValue);
    end;

    local procedure AssignFieldValueToRecord(var RecordRef: RecordRef; Field: Record Field; FieldValue: Text)
    var
        FieldRef: FieldRef;
    begin
        FieldRef := RecordRef.Field(Field."No.");
        AssignFieldValue(FieldRef, FieldValue, Field.Type);
    end;

#pragma warning disable LC0010, LC0088
    local procedure AssignFieldValue(var FieldRef: FieldRef; FieldValue: Text; FieldType: Option)
    var
        Field: Record Field;
    begin
        case FieldType of
            Field.Type::Integer, Field.Type::BigInteger:
                AssignIntegerValue(FieldRef, FieldValue);
            Field.Type::Decimal:
                AssignDecimalValue(FieldRef, FieldValue);
            Field.Type::Boolean:
                AssignBooleanValue(FieldRef, FieldValue);
            Field.Type::Date:
                AssignDateValue(FieldRef, FieldValue);
            Field.Type::Time:
                AssignTimeValue(FieldRef, FieldValue);
            Field.Type::DateTime:
                AssignDateTimeValue(FieldRef, FieldValue);
            Field.Type::GUID:
                AssignGuidValue(FieldRef, FieldValue);
            Field.Type::Option:
                AssignOptionValue(FieldRef, FieldValue);
            Field.Type::Duration:
                AssignDurationValue(FieldRef, FieldValue);
            Field.Type::DateFormula:
                AssignDateFormulaValue(FieldRef, FieldValue);
            else
                AssignTextValue(FieldRef, FieldValue);
        end;
    end;
#pragma warning restore LC0010, LC0088

    // The Assign*Value procedures first parse the culture-invariant representation written by GetFieldValueAsText
    // (Format 9). The plain Evaluate is a fallback for backups created before invariant serialization existed.
    local procedure AssignIntegerValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        IntegerValue: BigInteger;
    begin
        if not Evaluate(IntegerValue, FieldValue, 9) then
            if not Evaluate(IntegerValue, FieldValue) then
                ErrorInvalidFieldValue(FieldRef, FieldValue);
        FieldRef.Value(IntegerValue);
    end;

    local procedure AssignDecimalValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        DecimalValue: Decimal;
    begin
        if not Evaluate(DecimalValue, FieldValue, 9) then
            if not Evaluate(DecimalValue, FieldValue) then
                ErrorInvalidFieldValue(FieldRef, FieldValue);
        FieldRef.Value(DecimalValue);
    end;

    local procedure AssignBooleanValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        BooleanValue: Boolean;
    begin
        if not Evaluate(BooleanValue, FieldValue, 9) then
            if not Evaluate(BooleanValue, FieldValue) then
                ErrorInvalidFieldValue(FieldRef, FieldValue);
        FieldRef.Value(BooleanValue);
    end;

    local procedure AssignDateValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        DateValue: Date;
    begin
        if CopyStr(FieldValue, 1, 1) = ClosingDatePrefixTok then
            if Evaluate(DateValue, CopyStr(FieldValue, 2), 9) then begin
                FieldRef.Value(ClosingDate(DateValue));
                exit;
            end;

        if not Evaluate(DateValue, FieldValue, 9) then
            if not Evaluate(DateValue, FieldValue) then
                ErrorInvalidFieldValue(FieldRef, FieldValue);
        FieldRef.Value(DateValue);
    end;

    local procedure AssignTimeValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        TimeValue: Time;
    begin
        if not Evaluate(TimeValue, FieldValue, 9) then
            if not Evaluate(TimeValue, FieldValue) then
                ErrorInvalidFieldValue(FieldRef, FieldValue);
        FieldRef.Value(TimeValue);
    end;

    local procedure AssignDateTimeValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        DateTimeValue: DateTime;
    begin
        if not Evaluate(DateTimeValue, FieldValue, 9) then
            if not Evaluate(DateTimeValue, FieldValue) then
                ErrorInvalidFieldValue(FieldRef, FieldValue);
        FieldRef.Value(DateTimeValue);
    end;

    local procedure AssignGuidValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        GuidValue: Guid;
    begin
        if not Evaluate(GuidValue, FieldValue, 9) then
            if not Evaluate(GuidValue, FieldValue) then
                ErrorInvalidFieldValue(FieldRef, FieldValue);
        FieldRef.Value(GuidValue);
    end;

    local procedure AssignDurationValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        DurationValue: Duration;
    begin
        if not Evaluate(DurationValue, FieldValue, 9) then
            if not Evaluate(DurationValue, FieldValue) then
                ErrorInvalidFieldValue(FieldRef, FieldValue);
        FieldRef.Value(DurationValue);
    end;

    local procedure AssignDateFormulaValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        DateFormulaValue: DateFormula;
    begin
        if not Evaluate(DateFormulaValue, FieldValue, 9) then
            if not Evaluate(DateFormulaValue, FieldValue) then
                ErrorInvalidFieldValue(FieldRef, FieldValue);
        FieldRef.Value(DateFormulaValue);
    end;

    local procedure AssignOptionValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        OptionOrdinal: Integer;
    begin
        // Options and enums are exported as their ordinal value, so assign it directly instead of matching a locale-dependent caption.
        // Backups from before that format hold the caption, which Evaluate resolves in the language of the session.
        if Evaluate(OptionOrdinal, FieldValue) then begin
            FieldRef.Value(OptionOrdinal);
            exit;
        end;

        if not Evaluate(FieldRef, FieldValue) then
            ErrorInvalidFieldValue(FieldRef, FieldValue);
    end;

    // The value cannot be converted: fail the record instead of restoring it with a default value.
    local procedure ErrorInvalidFieldValue(var FieldRef: FieldRef; FieldValue: Text)
    var
        InvalidFieldValueErr: Label 'The value ''%1'' cannot be converted for the field ''%2''.', Comment = '%1 = Value from the backup, %2 = Field Name';
    begin
        Error(InvalidFieldValueErr, FieldValue, FieldRef.Name());
    end;

    local procedure AssignTextValue(var FieldRef: FieldRef; FieldValue: Text)
    begin
        if FieldRef.Length() > 0 then
            FieldRef.Value(CopyStr(FieldValue, 1, FieldRef.Length()))
        else
            FieldRef.Value(FieldValue);
    end;

    internal procedure ExportBackupToFile(var TableBackup: Record "Table Backup")
    var
        InStream: InStream;
        FileName: Text;
    begin
        TableBackup.CalcFields("Backup Data", "Table Name");

        if not TableBackup."Backup Data".HasValue() then
            Error(NoBackupDataErr);

        FileName := GetBackupFileName(TableBackup);
        TableBackup."Backup Data".CreateInStream(InStream);

        DownloadFromStream(InStream, ExportBackupTxt, '', FileFilterTxt, FileName);
    end;

    internal procedure ViewBackupData(var TableBackup: Record "Table Backup")
    var
        InStream: InStream;
        JSONText: Text;
    begin
        TableBackup.CalcFields("Backup Data");

        if not TableBackup."Backup Data".HasValue() then
            Error(NoBackupDataErr);

        TableBackup."Backup Data".CreateInStream(InStream, TextEncoding::UTF8);
        InStream.ReadText(JSONText);

        Message(ViewBackupDataMsg, TableBackup."Entry No.", CopyStr(JSONText, 1, 1000));
    end;

    internal procedure DeleteSnapshotTable(SnapshotTableID: Integer)
    begin
        // Cleanup of snapshot resources if needed - no-op if there is nothing to clean up
        if SnapshotTableID = 0 then
            exit;
        // In this implementation, snapshots are stored as JSON
    end;

    local procedure ConfirmBackupWithBlobFields(TableID: Integer): Boolean
    var
        ConfirmManagement: Codeunit "Confirm Management";
        TableContainsUnsupportedFieldsQst: Label 'Table %1 %2 contains field type(s) that cannot be backed up (e.g. BLOB, Media, RecordID) and will be skipped during backup and cannot be restored.\\Do you want to continue?', Comment = '%1 = Table ID, %2 = Table Name';
    begin
        if not TableHasBlobFields(TableID) then
            exit(true);
        if not GuiAllowed() then
            exit(true);
        exit(ConfirmManagement.GetResponseOrDefault(StrSubstNo(TableContainsUnsupportedFieldsQst, TableID, GetTableCaption(TableID)), true));
    end;

    // internal (not local) so callers can build their own aggregate messages listing table names
    internal procedure GetTableCaption(TableID: Integer): Text
    var
        AllObjWithCaption: Record AllObjWithCaption;
    begin
        AllObjWithCaption.SetRange("Object Type", AllObjWithCaption."Object Type"::Table);
        AllObjWithCaption.SetRange("Object ID", TableID);
        AllObjWithCaption.SetLoadFields("Object Caption");
        if AllObjWithCaption.FindFirst() then
            exit(AllObjWithCaption."Object Caption");
        exit('');
    end;

    // internal (not local) so the test app can verify the unsupported-field-type detection directly, without GuiAllowed() interference
    internal procedure TableHasBlobFields(TableID: Integer): Boolean
    var
        Field: Record Field;
    begin
        Field.SetRange(TableNo, TableID);
        Field.SetRange(Class, Field.Class::Normal);
        Field.SetRange(ObsoleteState, Field.ObsoleteState::No);
        Field.SetLoadFields(Type);

        if Field.FindSet() then
            repeat
                if not IsFieldTypeSupportedForBackup(Field.Type) then
                    exit(true);
            until Field.Next() = 0;

        exit(false);
    end;

    local procedure GetNextSnapshotTableId(): Integer
    var
        TableBackup: Record "Table Backup";
    begin
        TableBackup.SetFilter("Snapshot Table ID", '<>0');
        TableBackup.SetLoadFields("Snapshot Table ID");
        if TableBackup.FindLast() then
            exit(TableBackup."Snapshot Table ID" + 1);
        exit(99000001); // Starting point for snapshot table IDs
    end;

    local procedure GetBackupFileName(TableBackup: Record "Table Backup"): Text
    var
        FileNameTxt: Label 'Backup_Table_%1_%2_%3.json', Comment = '%1 = Table ID, %2 = Table Name, %3 = DateTime';
        DateTimeText: Text;
    begin
        TableBackup.CalcFields("Table Name");
        DateTimeText := Format(TableBackup."Backup Date Time", 0, '<Year4><Month,2><Day,2>_<Hours24><Minutes,2><Seconds,2>');
        exit(StrSubstNo(FileNameTxt, TableBackup."Table ID", DelChr(TableBackup."Table Name", '=', ' /\*?<>|":'), DateTimeText));
    end;

    internal procedure ImportBackupFromFile(TableID: Integer): Integer
    var
        InStream: InStream;
        FileName: Text;
    begin
        if not UploadIntoStream(ImportBackupTxt, '', FileFilterTxt, FileName, InStream) then
            exit(0);
        exit(ImportBackupStream(TableID, FileName, InStream));
    end;

    // Internal so the test app can bypass the upload dialog.
    internal procedure ImportBackupStream(TableID: Integer; FileName: Text; var Input: InStream): Integer
    var
        TableBackup: Record "Table Backup";
        TempFields: Record Field temporary;
        OutStream: OutStream;
        Root: JsonToken;
        Rows: JsonArray;
        Legacy: Boolean;
    begin
        Legacy := ReadBackup(Input, TableID, Rows, Root);
        CollectTableFields(TableID, TempFields);
        CheckRows(TableID, Rows, Legacy, false, TempFields);

        TableBackup.Init();
        TableBackup.Validate("Table ID", TableID);
        TableBackup.Validate("Backup Type", TableBackup."Backup Type"::"JSON Export");
        TableBackup.Validate("Operation Type", TableBackup."Operation Type"::"Manual Backup");
        TableBackup.Validate(Description, CopyStr(StrSubstNo(ImportedFromFileTxt, FileName), 1, MaxStrLen(TableBackup.Description)));
        TableBackup.Validate("File Name", CopyStr(FileName, 1, MaxStrLen(TableBackup."File Name")));
        TableBackup.Insert(true);

        TableBackup."Backup Data".CreateOutStream(OutStream, TextEncoding::UTF8);
        Root.WriteTo(OutStream);
        TableBackup.Validate("Backup Size (KB)", Round(TableBackup."Backup Data".Length() / 1024, 0.01));
        TableBackup.Validate("No. of Records", Rows.Count());
        TableBackup.Modify(true);

        Message(ImportSuccessMsg, TableBackup."No. of Records", FileName);
        exit(TableBackup."Entry No.");
    end;

    local procedure ReadBackup(var Input: InStream; TableID: Integer; var Rows: JsonArray; var Root: JsonToken): Boolean
    var
    begin
        if not Root.ReadFrom(Input) then
            Error(InvalidJSONErr);
        if Root.IsArray() then begin
            Rows := Root.AsArray();
            exit(true);
        end;
        if not Root.IsObject() then
            Error(InvalidJSONErr);
        ReadVersionedRows(Root.AsObject(), TableID, Rows);
        exit(false);
    end;

    local procedure ReadVersionedRows(Header: JsonObject; TableID: Integer; var Rows: JsonArray)
    var
        Value: JsonToken;
        VersionErr: Label 'Unsupported or missing backup format version. Expected version 2.';
        TableErr: Label 'The backup does not match the selected table %1.', Comment = '%1 = Target table ID';
        CountErr: Label 'The backup record count is missing or does not match the data.';
    begin
        if not MatchesNumber(Header, 'formatVersion', 2) then
            Error(VersionErr);
        if not MatchesNumber(Header, 'tableId', TableID) then
            Error(TableErr);
        if not Header.Get('records', Value) then
            Error(InvalidJSONErr);
        if not Value.IsArray() then
            Error(InvalidJSONErr);
        Rows := Value.AsArray();
        if not MatchesNumber(Header, 'recordCount', Rows.Count()) then
            Error(CountErr);
    end;

    local procedure MatchesNumber(Header: JsonObject; PropertyName: Text; Expected: Integer): Boolean
    var
        Value: JsonToken;
        Serialized: Text;
    begin
        if not Header.Get(PropertyName, Value) then
            exit(false);
        Value.WriteTo(Serialized);
        exit(Serialized = Format(Expected, 0, 9));
    end;

    // Check the entire document before calling Insert(true). Legacy conversion errors
    // retain the original per-record behavior. Structural errors always stop the run.
    local procedure CheckRows(TableID: Integer; Rows: JsonArray; Legacy: Boolean; ForRestore: Boolean; var TempFields: Record Field temporary)
    var
        Buffer: RecordRef;
        PrimaryKey: KeyRef;
        Item: JsonToken;
        Row: JsonObject;
        FieldNumbers: Dictionary of [Text, Integer];
        RowNo: Integer;
        DecimalChoice: Integer;
        RowErr: Label 'Record %1 must be a JSON object.', Comment = '%1 = Record number';
    begin
        Buffer.Open(TableID, true);
        PrimaryKey := Buffer.KeyIndex(1);
        if TempFields.FindSet() then
            repeat
                if IsFieldTypeSupportedForBackup(TempFields.Type) then
                    FieldNumbers.Add(TempFields.FieldName, TempFields."No.");
            until TempFields.Next() = 0;
        foreach Item in Rows do begin
            RowNo += 1;
            if not Item.IsObject() then
                Error(RowErr, RowNo);
            Row := Item.AsObject();
            CheckPrimaryKey(PrimaryKey, Row, RowNo);
            CheckRowFields(Buffer, TempFields, FieldNumbers, Row, RowNo, Legacy, ForRestore, DecimalChoice);
        end;
        Buffer.Close();
    end;

    local procedure CheckRowFields(var Buffer: RecordRef; var TempFields: Record Field temporary; FieldNumbers: Dictionary of [Text, Integer]; Row: JsonObject; RowNo: Integer; Legacy: Boolean; ForRestore: Boolean; var DecimalChoice: Integer)
    var
        Name: Text;
        Number: Integer;
        Value: JsonToken;
        UnknownFieldErr: Label 'Record %1 contains field %2, which cannot be restored in the selected table.', Comment = '%1 = Record number, %2 = Field name';
    begin
        foreach Name in Row.Keys() do
            if FieldNumbers.Get(Name, Number) then begin
                if not TempFields.Get(Buffer.Number(), Number) then
                    Error(UnknownFieldErr, RowNo, Name);
                Row.Get(Name, Value);
                CheckValue(Buffer, TempFields, Row, Value, RowNo, Legacy, ForRestore, DecimalChoice);
            end else
                if not Legacy then
                    Error(UnknownFieldErr, RowNo, Name);
    end;

    local procedure CheckPrimaryKey(PrimaryKey: KeyRef; Row: JsonObject; RowNo: Integer)
    var
        KeyIndex: Integer;
        KeyName: Text;
        Value: JsonToken;
        KeyErr: Label 'Record %1 is missing the primary key field %2.', Comment = '%1 = Record number, %2 = Field name';
    begin
        for KeyIndex := 1 to PrimaryKey.FieldCount() do begin
            KeyName := PrimaryKey.FieldIndex(KeyIndex).Name();
            if not Row.Get(KeyName, Value) then
                Error(KeyErr, RowNo, KeyName);
            if not Value.IsValue() then
                Error(KeyErr, RowNo, KeyName);
            if Value.AsValue().IsNull() then
                Error(KeyErr, RowNo, KeyName);
        end;
    end;

    local procedure CheckValue(var Buffer: RecordRef; Field: Record Field; Row: JsonObject; Value: JsonToken; RowNo: Integer; Legacy: Boolean; ForRestore: Boolean; var DecimalChoice: Integer)
    var
        Target: FieldRef;
        Raw: Text;
        BadFieldErr: Label 'Record %1 contains an invalid value for field %2.', Comment = '%1 = Record number, %2 = Field name';
    begin
        Target := Buffer.Field(Field."No.");
        if not IsValidScalar(Value, Field, Target, Legacy) then
            Error(BadFieldErr, RowNo, Target.Caption());
        if Value.AsValue().IsNull() then
            exit;
        Raw := Value.AsValue().AsText();
        if Legacy then begin
            if ForRestore and (Field.Type = Field.Type::Decimal) then
                NormalizeLegacyDecimal(Row, Field.FieldName, Raw, DecimalChoice);
            exit;
        end;
        if not TryCheckValue(Buffer, Field, Row) then
            Error(BadFieldErr, RowNo, Target.Caption());
    end;

    local procedure IsValidScalar(Value: JsonToken; Field: Record Field; Target: FieldRef; Legacy: Boolean): Boolean
    var
        Raw: Text;
    begin
        if not Value.IsValue() then
            exit(false);
        if Value.AsValue().IsNull() then
            exit(Legacy);
        Raw := Value.AsValue().AsText();
        if Field.Type in [Field.Type::Text, Field.Type::Code] then
            exit(StrLen(Raw) <= Target.Length());
        if Legacy then
            exit(true);
        if Field.Type = Field.Type::Decimal then
            exit(IsInvariantDecimal(Raw));
        exit(true);
    end;

    local procedure IsInvariantDecimal(Raw: Text): Boolean
    var
        Amount: Decimal;
    begin
        if Raw.Contains(',') then
            exit(false);
        exit(Evaluate(Amount, Raw, 9));
    end;

    [TryFunction]
    local procedure TryCheckValue(var Buffer: RecordRef; Field: Record Field; Row: JsonObject)
    begin
        SetFieldValueFromJSON(Buffer, Field, Row);
    end;

    local procedure NormalizeLegacyDecimal(Row: JsonObject; FieldName: Text; Raw: Text; var Choice: Integer)
    var
        Parts: List of [Text];
        Separator: Text;
        Amount: Decimal;
    begin
        Separator := GetSingleSeparator(Raw);
        if Separator = '' then
            exit;
        if not Evaluate(Amount, Raw.Replace(Separator, '.'), 9) then
            exit;

        Parts := Raw.Split(Separator);
        if IsAmbiguousDecimal(Parts) then begin
            ChooseSeparator(Choice, Raw, FieldName);
            if IsGroupingSeparator(Choice, Separator) then
                Evaluate(Amount, Raw.Replace(Separator, ''), 9);
        end;
        Row.Replace(FieldName, Format(Amount, 0, 9));
    end;

    local procedure GetSingleSeparator(Raw: Text): Text
    begin
        if Raw.Contains('.') and Raw.Contains(',') then
            exit('');
        if Raw.Split('.').Count() = 2 then
            exit('.');
        if Raw.Split(',').Count() = 2 then
            exit(',');
        exit('');
    end;

    local procedure IsAmbiguousDecimal(Parts: List of [Text]): Boolean
    var
        Whole: Text;
    begin
        Whole := DelChr(Parts.Get(1), '=', '+-');
        exit((StrLen(Parts.Get(2)) = 3) and (StrLen(Whole) in [1 .. 3]) and (Whole <> '0'));
    end;

    local procedure IsGroupingSeparator(Choice: Integer; Separator: Text): Boolean
    begin
        exit(((Choice = 2) and (Separator = ',')) or ((Choice = 3) and (Separator = '.')));
    end;

    local procedure ChooseSeparator(var Choice: Integer; Raw: Text; FieldName: Text)
    var
        ChoicesLbl: Label 'Cancel,Point as decimal separator,Comma as decimal separator', Comment = 'Keep exactly three comma-separated items.';
        QuestionLbl: Label 'The legacy value %1 in field %2 is ambiguous. Which decimal separator was used for this backup?', Comment = '%1 = Decimal value, %2 = Field name';
        AmbiguousErr: Label 'Restore stopped. Specify the decimal separator for the legacy backup.';
    begin
        if (Choice = 0) and GuiAllowed() then
            Choice := StrMenu(ChoicesLbl, 1, StrSubstNo(QuestionLbl, Raw, FieldName));
        if Choice < 2 then
            Error(AmbiguousErr);
    end;

    var
        BackupRestoredMsg: Label '%1 records have been restored to table %2.', Comment = '%1 = No. of Records, %2 = Table Name';
        ClosingDatePrefixTok: Label 'C', Locked = true;
        ExportBackupTxt: Label 'Export Backup';
        FileFilterTxt: Label 'JSON Files (*.json)|*.json|All Files (*.*)|*.*';
        ImportBackupTxt: Label 'Import Backup';
        ImportedFromFileTxt: Label 'Imported from file: %1', Comment = '%1 = File Name';
        ImportSuccessMsg: Label '%1 records were imported from file %2.', Comment = '%1 = Record Count, %2 = File Name';
        InvalidJSONErr: Label 'The backup data contains invalid JSON format.';
        NoBackupDataErr: Label 'No backup data found for this entry.';
        ViewBackupDataMsg: Label 'Backup Entry No.: %1\\Data Preview (first 1000 chars):\\%2', Comment = '%1 = Entry No., %2 = JSON Preview';
}
