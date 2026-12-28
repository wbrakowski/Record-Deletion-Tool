namespace RecordDeletionTool;

using System.Reflection;
using System.Utilities;

codeunit 50015 "Deletion Dependency Mgt."
{
    Access = Internal;
    Permissions = tabledata "Record Deletion" = r;

    internal procedure Analyze(var TempPreview: Record "Deletion Preview Buffer" temporary; var TempDetails: Record "Deletion Dependency Buffer" temporary)
    var
        TempTargets: Record "Deletion Preview Buffer" temporary;
        Relation: Record "Table Relations Metadata";
        Progress: Dialog;
        Total: Integer;
        ProgressLbl: Label 'Analyzing dependencies...\Source table ID: #1########\Relations checked: #2####################\Progress: #3########', Comment = '%1 = table ID, %2 = checked / total, %3 = percent';
    begin
        TempDetails.Reset();
        TempDetails.DeleteAll(false);
        TempTargets.Copy(TempPreview, true);
        TempTargets.Reset();
        TempTargets.ModifyAll("Dependency Count", 0, false);
        TempTargets.ModifyAll("Review Dependencies", false, false);
        if TempTargets.IsEmpty() then
            exit;

        if GuiAllowed() then begin
            Progress.Open(ProgressLbl);
            Total := Relation.Count();
        end;
        ScanRelations(TempTargets, TempDetails, Relation, Progress, Total);
        if GuiAllowed() then
            Progress.Close();
    end;

    local procedure ScanRelations(var TempTargets: Record "Deletion Preview Buffer" temporary; var TempDetails: Record "Deletion Dependency Buffer" temporary; var Relation: Record "Table Relations Metadata"; var Progress: Dialog; Total: Integer)
    var
        Processed: Integer;
        SourceStates: Dictionary of [Integer, Enum "Dependency State"];
    begin
        // One metadata scan across all marks. Conditions and alternative clauses may repeat the same field.
        if Relation.FindSet() then
            repeat
                Processed += 1;
                if GuiAllowed() then
                    UpdateProgress(Progress, Relation."Table ID", Processed, Total);
                if TempTargets.Get(Relation."Related Table ID") then
                    AddRelation(TempTargets, TempDetails, Relation, SourceStates);
            until Relation.Next() = 0;
    end;

    local procedure UpdateProgress(var Progress: Dialog; TableID: Integer; Processed: Integer; Total: Integer)
    begin
        if (Processed <> 1) and (Processed <> Total) and (Processed mod 250 <> 0) then
            exit;
        Progress.Update(1, Format(TableID));
        Progress.Update(2, Format(Processed) + ' / ' + Format(Total));
        if Total > 0 then
            Progress.Update(3, Format(Processed * 100 div Total) + '%');
    end;

    local procedure AddRelation(var TempTarget: Record "Deletion Preview Buffer" temporary; var TempDetails: Record "Deletion Dependency Buffer" temporary; Relation: Record "Table Relations Metadata"; var SourceStates: Dictionary of [Integer, Enum "Dependency State"])
    var
        SourceField: Record Field;
        State: Enum "Dependency State";
    begin
        if TempDetails.Get(TempTarget."Table ID", Relation."Table ID", Relation."Field No.") then
            exit;
        if not IsActiveField(Relation, SourceField) then
            exit;

        TempDetails.Init();
        TempDetails."Target ID" := TempTarget."Table ID";
        TempDetails."Source ID" := SourceField.TableNo;
        TempDetails."Field No." := SourceField."No.";
        TempDetails."Source Table" := SourceField.TableName;
        TempDetails."Source Field" := SourceField.FieldName;
        if not SourceStates.Get(SourceField.TableNo, State) then begin
            State := GetSourceState(TempTarget, SourceField.TableNo);
            SourceStates.Add(SourceField.TableNo, State);
        end;
        SetStatus(TempDetails, State, TempTarget."All Companies");
        TempDetails.Insert(false);
        TempTarget."Dependency Count" += 1;
        TempTarget."Review Dependencies" := TempTarget."Review Dependencies" or TempDetails.Attention;
        TempTarget.Modify(false);
    end;

    local procedure IsActiveField(Relation: Record "Table Relations Metadata"; var SourceField: Record Field): Boolean
    begin
        if not SourceField.Get(Relation."Table ID", Relation."Field No.") then
            exit(false);
        exit((SourceField.Class = SourceField.Class::Normal) and (SourceField.ObsoleteState <> SourceField.ObsoleteState::Removed) and SourceField.Enabled);
    end;

    local procedure GetSourceState(var TempTarget: Record "Deletion Preview Buffer" temporary; SourceID: Integer): Enum "Dependency State"
    var
        TempSource: Record "Deletion Preview Buffer" temporary;
        Deletion: Codeunit "Record Deletion Mgt.";
        Empty: Boolean;
    begin
        TempSource.Copy(TempTarget, true);
        if TempSource.Get(SourceID) then begin
            if TempSource.Blocked then
                exit(Enum::"Dependency State"::"Blocked");
            exit(Enum::"Dependency State"::"Selected");
        end;
        if Deletion.IsTableProtected(SourceID) or not Deletion.IsNormalTable(SourceID) then
            exit(Enum::"Dependency State"::"Unknown");
        if not TryIsEmpty(SourceID, Empty) then
            exit(Enum::"Dependency State"::"Unknown");
        if Empty then
            exit(Enum::"Dependency State"::"Empty");
        exit(Enum::"Dependency State"::"Review");
    end;

    local procedure SetStatus(var TempDetails: Record "Deletion Dependency Buffer" temporary; State: Enum "Dependency State"; SharedTarget: Boolean)
    var
        SharedLbl: Label '%1 (review across companies)', Comment = '%1 = selection or visibility of the referencing table';
    begin
        TempDetails.Attention := SharedTarget or not (State in [Enum::"Dependency State"::"Selected", Enum::"Dependency State"::"Empty"]);
        if SharedTarget then
            TempDetails.Status := CopyStr(StrSubstNo(SharedLbl, Format(State)), 1, MaxStrLen(TempDetails.Status))
        else
            TempDetails.Status := CopyStr(Format(State), 1, MaxStrLen(TempDetails.Status));
    end;

    internal procedure FindMatches(Detail: Record "Deletion Dependency Buffer" temporary; var TempMatches: Record "Dependency Match" temporary): Text
    var
        Relation: Record "Table Relations Metadata";
        Source: RecordRef;
        Target: RecordRef;
        SourceField: FieldRef;
        TargetField: FieldRef;
        TargetKey: KeyRef;
        Issue: Text;
        ConditionalLbl: Label 'The field can refer to different records depending on other fields. Check the rows manually.';
        CompositeLbl: Label 'Identifying a record in the marked table requires several fields. This field alone is not enough.';
        IncompatibleLbl: Label 'This field cannot be compared directly with the identifier of the marked table.';
    begin
        TempMatches.Reset();
        TempMatches.DeleteAll(false);
        Issue := PairIssue(Detail);
        if Issue <> '' then
            exit(Issue);
        Relation.SetRange("Table ID", Detail."Source ID");
        Relation.SetRange("Field No.", Detail."Field No.");
        if not IsSimpleRelation(Relation, Detail."Target ID") then
            exit(ConditionalLbl);

        Source.Open(Detail."Source ID");
        Target.Open(Detail."Target ID");
        TargetKey := Target.KeyIndex(1);
        if TargetKey.FieldCount() <> 1 then
            exit(CompositeLbl);
        TargetField := TargetKey.FieldIndex(1);
        SourceField := Source.Field(Detail."Field No.");
        if not CanCompare(Relation, TargetField, SourceField) then
            exit(IncompatibleLbl);

        CollectMatches(Source, Target, SourceField, TargetField, TempMatches);
        Target.Close();
        Source.Close();
    end;

    local procedure IsSimpleRelation(var Relation: Record "Table Relations Metadata"; TargetID: Integer): Boolean
    begin
        if (Relation.Count() <> 1) or not Relation.FindFirst() then
            exit(false);
        exit((Relation."Related Table ID" = TargetID) and (Relation."Condition Field No." = 0) and (Relation."Condition Value" = ''));
    end;

    local procedure CanCompare(Relation: Record "Table Relations Metadata"; TargetField: FieldRef; SourceField: FieldRef): Boolean
    begin
        if (Relation."Related Field No." <> 0) and (Relation."Related Field No." <> TargetField.Number()) then
            exit(false);
        exit((TargetField.Type() = SourceField.Type()) and (SourceField.Type() in [FieldType::Code, FieldType::Text, FieldType::Integer, FieldType::BigInteger, FieldType::Guid]));
    end;

    local procedure CollectMatches(var Source: RecordRef; var Target: RecordRef; var SourceField: FieldRef; var TargetField: FieldRef; var TempMatches: Record "Dependency Match" temporary)
    var
        LineNo: Integer;
    begin
        // A missing target is an existing integrity problem, not an effect of this selection.
        Source.SetLoadFields(SourceField.Number());
        if Source.FindSet() then
            repeat
                if HasValue(SourceField) then begin
                    TargetField.SetRange(SourceField.Value());
                    if not Target.IsEmpty() then begin
                        LineNo += 1;
                        TempMatches.Init();
                        TempMatches."Line No." := LineNo;
                        TempMatches."Source Record" := Source.RecordId();
                        TempMatches."Record Key" := CopyStr(DescribeKey(Source), 1, MaxStrLen(TempMatches."Record Key"));
                        TempMatches."Reference Value" := CopyStr(Format(SourceField.Value()), 1, MaxStrLen(TempMatches."Reference Value"));
                        TempMatches.Insert(false);
                    end;
                end;
            until Source.Next() = 0;
    end;

    local procedure DescribeKey(var Source: RecordRef): Text
    var
        KeyField: FieldRef;
        PrimaryKey: KeyRef;
        Position: Integer;
        Description: Text;
    begin
        PrimaryKey := Source.KeyIndex(1);
        for Position := 1 to PrimaryKey.FieldCount() do begin
            KeyField := Source.Field(PrimaryKey.FieldIndex(Position).Number());
            if Position > 1 then
                Description += ' · ';
            Description += KeyField.Caption() + ' = ' + Format(KeyField.Value());
        end;
        exit(Description);
    end;

    local procedure HasValue(var SourceField: FieldRef): Boolean
    var
        Id: Guid;
    begin
        if SourceField.Type() = FieldType::Guid then begin
            Id := SourceField.Value();
            exit(not IsNullGuid(Id));
        end;
        exit(Format(SourceField.Value()) <> '');
    end;

    local procedure IsMarked(TableID: Integer): Boolean
    var
        Selection: Record "Record Deletion";
    begin
        if not Selection.Get(TableID) then
            exit(false);
        exit(Selection."Delete Records");
    end;

    local procedure PairIssue(Detail: Record "Deletion Dependency Buffer" temporary): Text
    var
        Relation: Record "Table Relations Metadata";
        Issue: Text;
        TargetLbl: Label 'Refresh the preview. The target must still be marked.';
        SelectedLbl: Label 'This table is already on the deletion list. Choose a table that will be kept.';
        ChangedLbl: Label 'This field no longer refers to the marked table. Refresh the preview.';
    begin
        if not IsMarked(Detail."Target ID") then
            exit(TargetLbl);
        if IsMarked(Detail."Source ID") then
            exit(SelectedLbl);
        Issue := InspectionIssue(Detail."Target ID");
        if Issue <> '' then
            exit(Issue);
        Issue := InspectionIssue(Detail."Source ID");
        if Issue <> '' then
            exit(Issue);
        Relation.SetRange("Table ID", Detail."Source ID");
        Relation.SetRange("Field No.", Detail."Field No.");
        Relation.SetRange("Related Table ID", Detail."Target ID");
        if Relation.IsEmpty() then
            exit(ChangedLbl);
        exit('');
    end;

    local procedure InspectionIssue(TableID: Integer): Text
    var
        Deletion: Codeunit "Record Deletion Mgt.";
        Empty: Boolean;
        ProtectedLbl: Label 'Table %1 is protected.', Comment = '%1 = table ID';
        UnsupportedLbl: Label 'Table %1 is not a regular data table.', Comment = '%1 = table ID';
        UnreadableLbl: Label 'Table %1 could not be read. Check access and availability.', Comment = '%1 = table ID';
    begin
        if Deletion.IsTableProtected(TableID) then
            exit(StrSubstNo(ProtectedLbl, TableID));
        if not Deletion.IsNormalTable(TableID) then
            exit(StrSubstNo(UnsupportedLbl, TableID));
        if not TryIsEmpty(TableID, Empty) then
            exit(StrSubstNo(UnreadableLbl, TableID));
        exit('');
    end;


    // Keep the single-row entry point for callers installed before the multi-select upgrade.
    internal procedure AddSource(Detail: Record "Deletion Dependency Buffer" temporary): Boolean
    var
        TempSelected: Record "Deletion Dependency Buffer" temporary;
    begin
        TempSelected := Detail;
        TempSelected.Insert(false);
        exit(AddSources(TempSelected));
    end;

    internal procedure AddSources(var TempSelected: Record "Deletion Dependency Buffer" temporary): Boolean
    var
        ConfirmManagement: Codeunit "Confirm Management";
        Deletion: Codeunit "Record Deletion Mgt.";
        Sources: List of [Integer];
        TargetID: Integer;
        StaleErr: Label 'Refresh the preview. The target must still be marked.';
        Names: Text;
        Skipped: Text;
        SkippedLbl: Label 'Not added: %1', Comment = '%1 = tables and reasons';
        AddQst: Label 'Add %1 entire table(s) to the deletion list?\\%2\\A later deletion affects ALL records in these tables, including unrelated records. Shared tables affect all companies. No records will be deleted now.', Comment = '%1 = number of tables, %2 = table IDs and names';
        AlreadySelectedMsg: Label 'All selected tables are already on the deletion list.';
    begin
        Deletion.CheckNotProductionEnvironment();
        if not TempSelected.FindSet() then
            exit(false);
        TargetID := TempSelected."Target ID";
        if not IsMarked(TargetID) then
            Error(StaleErr);
        CollectSelection(TempSelected, TargetID, Sources, Names, Skipped);

        if Sources.Count() = 0 then begin
            if Skipped = '' then
                Message(AlreadySelectedMsg)
            else
                Message(SkippedLbl, Skipped);
            exit(false);
        end;
        if Skipped <> '' then
            Names += '\\' + StrSubstNo(SkippedLbl, Skipped);
        if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(AddQst, Sources.Count(), Names), false) then
            exit(false);

        MarkSources(TargetID, Sources);
        exit(true);
    end;

    local procedure CollectSelection(var TempSelected: Record "Deletion Dependency Buffer" temporary; TargetID: Integer; var Sources: List of [Integer]; var Names: Text; var Skipped: Text)
    var
        Seen: List of [Integer];
    begin
        repeat
            if not Seen.Contains(TempSelected."Source ID") then begin
                Seen.Add(TempSelected."Source ID");
                CollectSource(TempSelected, TargetID, Sources, Names, Skipped);
            end;
        until TempSelected.Next() = 0;
    end;

    local procedure CollectSource(Detail: Record "Deletion Dependency Buffer" temporary; TargetID: Integer; var Sources: List of [Integer]; var Names: Text; var Skipped: Text)
    var
        Selection: Record "Record Deletion";
        Issue: Text;
        TableName: Text;
        StaleErr: Label 'Refresh the preview and select dependencies of the same target table.';
        MissingErr: Label 'Update the table list before adding this source.';
    begin
        if Detail."Target ID" <> TargetID then
            Error(StaleErr);
        if Selection.Get(Detail."Source ID") then begin
            if Selection."Delete Records" then
                exit;
        end else
            Issue := MissingErr;
        if Issue = '' then
            Issue := PairIssue(Detail);
        TableName := Format(Detail."Source ID") + ' (' + Detail."Source Table" + ')';
        if Issue <> '' then begin
            Skipped += '\' + TableName + ' - ' + Issue;
            exit;
        end;
        Sources.Add(Detail."Source ID");
        if Names <> '' then
            Names += ', ';
        Names += TableName;
    end;


    local procedure MarkSources(TargetID: Integer; Sources: List of [Integer])
    var
        Selection: Record "Record Deletion";
        Deletion: Codeunit "Record Deletion Mgt.";
        SourceID: Integer;
        StaleErr: Label 'Refresh the preview. The selection has changed.';
    begin
        Selection.ReadIsolation(IsolationLevel::UpdLock);
        if not Selection.Get(TargetID) or not Selection."Delete Records" then
            Error(StaleErr);
        foreach SourceID in Sources do begin
            if not Selection.Get(SourceID) or Selection."Delete Records" then
                Error(StaleErr);
            Deletion.SetSuggestedTable(SourceID);
        end;
    end;


    [TryFunction]
    local procedure TryIsEmpty(SourceID: Integer; var Empty: Boolean)
    var
        Source: RecordRef;
        NoReadErr: Label 'Read permission is required.';
    begin
        Source.Open(SourceID);
        if not Source.ReadPermission() then
            Error(NoReadErr);
        Empty := Source.IsEmpty();
        Source.Close();
    end;
}
