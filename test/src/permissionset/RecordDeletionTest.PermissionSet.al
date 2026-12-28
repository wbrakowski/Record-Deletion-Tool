namespace RecordDeletionTool.Test;

permissionset 60000 "Record Deletion Test"
{
    Assignable = true;
    Caption = 'Record Deletion Tests', Locked = true;

    Permissions =
        table "Test Buffer" = X,
        tabledata "Test Buffer" = RIMD,
        table "Test PK Target" = X,
        tabledata "Test PK Target" = RIMD,
        codeunit "Deletion Preview Test" = X,
        codeunit "Deletion Profile Test" = X,
        codeunit "RDT Abort Anonymization" = X,
        codeunit "RDT Anonymization Rollback" = X,
        codeunit "RecordAnonymizationMgt Test" = X,
        codeunit "RecordDeletionMgt Test" = X,
        codeunit "TableBackupMgt Test" = X;
}
