namespace RecordDeletionTool;

/// <summary>
/// Preserves persisted enum values when zero becomes the empty choice.
/// </summary>
codeunit 50004 "Record Deletion Upgrade"
{
    Access = Internal;
    Subtype = Upgrade;
    Permissions = tabledata "Record Anonymization Field" = rm,
                  tabledata "Record Deletion Log" = rm;

    trigger OnUpgradePerCompany()
    var
        Selection: Record "Record Anonymization Field";
        History: Record "Record Deletion Log";
        CurrentModule: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(CurrentModule);
        if not NeedsMigration(CurrentModule.DataVersion()) then
            exit;

        MigrateMethod(Selection);
        MigrateOperation(History);
    end;

    internal procedure NeedsMigration(DataVersion: Version): Boolean
    begin
        exit(DataVersion < Version.Create(1, 2, 0, 0));
    end;

    internal procedure MigrateMethod(var Selection: Record "Record Anonymization Field")
    begin
        Selection.SetRange(Method, Selection.Method::" ");
        Selection.ModifyAll(Method, Selection.Method::"Replacement Text", false);
        Selection.SetRange(Method);
    end;

    internal procedure MigrateOperation(var History: Record "Record Deletion Log")
    begin
        History.SetRange(Operation, History.Operation::" ");
        History.ModifyAll(Operation, History.Operation::Deletion, false);
        History.SetRange(Operation);
    end;
}
