namespace RecordDeletionTool.Test;

// Bound only for the rollback test. Never subscribe to business tables.
codeunit 60003 "RDT Abort Anonymization"
{
    EventSubscriberInstance = Manual;
    Permissions = tabledata "Test Buffer" = r;

    [EventSubscriber(ObjectType::Table, Database::"Test PK Target", OnAfterModifyEvent, '', false, false)]
    local procedure "Test PK Target_OnAfterModifyEvent"(var Rec: Record "Test PK Target")
    var
        TestBuffer: Record "Test Buffer";
        InterruptedErr: Label 'Test interruption after both changes.', Locked = true;
    begin
        if Rec."Code & No. (Key)" <> 'ATOMIC2' then
            exit;
        if TestBuffer.Get('ATOMIC1') then
            if TestBuffer.Description.StartsWith('ANON-') and (TestBuffer.Description = Rec.Description) then
                Error(InterruptedErr);
    end;
}
