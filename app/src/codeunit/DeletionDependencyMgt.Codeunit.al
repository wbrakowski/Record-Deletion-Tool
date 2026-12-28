namespace RecordDeletionTool;

using System.Reflection;

codeunit 50015 "Deletion Dependency Mgt."
{
    Access = Internal;

    internal procedure Analyze(var TempPreview: Record "Deletion Preview Buffer" temporary; var TempDetails: Record "Deletion Dependency Buffer" temporary)
    var
        TempTargets: Record "Deletion Preview Buffer" temporary;
        Relation: Record "Table Relations Metadata";
        SourceStates: Dictionary of [Integer, Enum "Dependency State"];
    begin
        TempDetails.Reset();
        TempDetails.DeleteAll(false);
        TempTargets.Copy(TempPreview, true);
        TempTargets.Reset();
        TempTargets.ModifyAll("Dependency Count", 0, false);
        TempTargets.ModifyAll("Review Dependencies", false, false);
        if TempTargets.IsEmpty() then
            exit;

        // One metadata scan across all marks. Conditions and alternative clauses may repeat the same field.
        if Relation.FindSet() then
            repeat
                if TempTargets.Get(Relation."Related Table ID") then
                    AddRelation(TempTargets, TempDetails, Relation, SourceStates);
            until Relation.Next() = 0;
    end;

    local procedure AddRelation(var TempTarget: Record "Deletion Preview Buffer" temporary; var TempDetails: Record "Deletion Dependency Buffer" temporary; Relation: Record "Table Relations Metadata"; var SourceStates: Dictionary of [Integer, Enum "Dependency State"])
    var
        SourceField: Record Field;
        State: Enum "Dependency State";
    begin
        if TempDetails.Get(TempTarget."Table ID", Relation."Table ID", Relation."Field No.") then
            exit;
        if not SourceField.Get(Relation."Table ID", Relation."Field No.") then
            exit;
        if (SourceField.Class <> SourceField.Class::Normal) or (SourceField.ObsoleteState = SourceField.ObsoleteState::Removed) or not SourceField.Enabled then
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
