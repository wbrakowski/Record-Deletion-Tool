namespace RecordDeletionTool;

codeunit 50014 "Deletion Preview Mgt."
{
    Access = Internal;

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
                if TempBuffer."Record Count" = 0 then
                    TempBuffer.Status := EmptyLbl
                else
                    TempBuffer.Status := ReadyLbl;
            end;
        end;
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
