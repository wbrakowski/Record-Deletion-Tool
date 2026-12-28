namespace RecordDeletionTool;

using System.Reflection;
using System.Security.AccessControl;
using System.Security.User;

codeunit 50014 "Deletion Preview Mgt."
{
    Access = Internal;
    Permissions = tabledata "Record Deletion" = r,
                  tabledata "Table Backup" = r;

    internal procedure Build(var TempBuffer: Record "Deletion Preview Buffer" temporary; var Total: BigInteger; var EmptyCount: Integer; var BlockedCount: Integer)
    var
        Selection: Record "Record Deletion";
    begin
        TempBuffer.Reset();
        TempBuffer.DeleteAll(false);
        Total := 0;
        EmptyCount := 0;
        BlockedCount := 0;

        // Like PerformDeletion, include marks outside the current page filters.
        Selection.SetRange("Delete Records", true);
        Selection.SetAutoCalcFields("Table Name");
        if Selection.FindSet() then
            repeat
                TempBuffer.Init();
                TempBuffer."Table ID" := Selection."Table ID";
                TempBuffer."Table Name" := Selection."Table Name";
                EvaluateTable(TempBuffer);
                if not TempBuffer.Blocked then begin
                    Total += TempBuffer."Record Count";
                    if TempBuffer."Record Count" = 0 then
                        EmptyCount += 1;
                end;
                if TempBuffer.Blocked then
                    BlockedCount += 1;
                TempBuffer.Insert(false);
            until Selection.Next() = 0;
    end;

    local procedure EvaluateTable(var TempBuffer: Record "Deletion Preview Buffer" temporary)
    var
        Deletion: Codeunit "Record Deletion Mgt.";
        RiskLbl: Label 'Review';
        ProtectedLbl: Label 'Protected table';
        UnavailableLbl: Label 'Unavailable or no read permission';
        EmptyLbl: Label 'Empty';
        ReadyLbl: Label 'Ready';
    begin
        TempBuffer.Blocked := true;
        case true of
            Deletion.IsTableProtected(TempBuffer."Table ID"):
                TempBuffer.Status := ProtectedLbl;
            not Deletion.IsNormalTable(TempBuffer."Table ID"):
                TempBuffer.Status := UnavailableLbl;
            not TryCount(TempBuffer."Table ID", TempBuffer."Record Count"):
                TempBuffer.Status := UnavailableLbl;
            else begin
                TempBuffer.Blocked := false;
                InspectRisks(TempBuffer);
                if TempBuffer.Blocked then begin
                    TempBuffer.Status := UnavailableLbl;
                    exit;
                end;
                if TempBuffer.Warning then
                    TempBuffer.Status := RiskLbl
                else
                    if TempBuffer."Record Count" = 0 then
                        TempBuffer.Status := EmptyLbl
                    else
                        TempBuffer.Status := ReadyLbl;
            end;
        end;
    end;

    local procedure InspectRisks(var TempBuffer: Record "Deletion Preview Buffer" temporary)
    var
        Metadata: Record "Table Metadata";
        Backup: Record "Table Backup";
        BackupMgt: Codeunit "Table Backup Mgt.";
        MissingLbl: Label 'No backup';
        FilteredLbl: Label 'Filtered backup';
        FoundLbl: Label 'Unfiltered backup';
        PartialLbl: Label 'Unsupported fields skipped';
        SupportedLbl: Label 'Supported types';
        UnknownLbl: Label 'Unknown';
    begin
        if not Metadata.Get(TempBuffer."Table ID") then begin
            TempBuffer.Blocked := true;
            exit;
        end;
        TempBuffer."All Companies" := not Metadata.DataPerCompany;
        TempBuffer.Warning := TempBuffer."All Companies";
        if not TryDeleteAccess(TempBuffer) then begin
            TempBuffer."Delete Access" := UnknownLbl;
            TempBuffer.Warning := true;
        end;

        Backup.SetCurrentKey("Table ID", "Backup Date Time");
        Backup.SetRange("Table ID", TempBuffer."Table ID");
        if Backup.FindLast() then begin
            TempBuffer."Last Backup" := Backup."Backup Date Time";
            if Backup."Filter View" <> '' then begin
                TempBuffer."Backup Status" := FilteredLbl;
                TempBuffer.Warning := true;
            end else
                TempBuffer."Backup Status" := FoundLbl;
        end else begin
            TempBuffer."Backup Status" := MissingLbl;
            TempBuffer.Warning := true;
        end;
        if BackupMgt.TableHasBlobFields(TempBuffer."Table ID") then begin
            TempBuffer.Coverage := PartialLbl;
            TempBuffer.Warning := true;
        end else
            TempBuffer.Coverage := SupportedLbl;
    end;

    [TryFunction]
    local procedure TryDeleteAccess(var TempBuffer: Record "Deletion Preview Buffer" temporary)
    var
        TempPermission: Record "Expanded Permission" temporary;
        UserPermissions: Codeunit "User Permissions";
        DirectLbl: Label 'Direct';
        IndirectLbl: Label 'Indirect';
        NoneLbl: Label 'No delete permission';
    begin
        TempPermission := UserPermissions.GetEffectivePermission(TempPermission."Object Type"::"Table Data", TempBuffer."Table ID");
        case TempPermission."Delete Permission" of
            TempPermission."Delete Permission"::Yes:
                TempBuffer."Delete Access" := DirectLbl;
            TempPermission."Delete Permission"::Indirect:
                TempBuffer."Delete Access" := IndirectLbl;
            else
                TempBuffer."Delete Access" := NoneLbl;
        end;
        if TempPermission."Delete Permission" <> TempPermission."Delete Permission"::Yes then
            TempBuffer.Warning := true;
    end;

    [TryFunction]
    local procedure TryCount(TableID: Integer; var RecordCount: Integer)
    var
        Target: RecordRef;
        NoReadErr: Label 'Read permission is required.';
    begin
        Target.Open(TableID);
        if not Target.ReadPermission() then
            Error(NoReadErr);
        RecordCount := Target.Count();
        Target.Close();
    end;
}
