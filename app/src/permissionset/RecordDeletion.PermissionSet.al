namespace RecordDeletionTool;

/// <summary>
/// Grants access to all objects of the Record Deletion Tool extension.
/// </summary>
permissionset 50000 "Record Deletion"
{
    Assignable = true;
    Caption = 'Record Deletion', Locked = true;

    Permissions =
        table "Deletion Dependency Buffer" = X,
        table "Deletion Preview Buffer" = X,
        table "Deletion Profile" = X,
        tabledata "Deletion Profile" = RIMD,
        table "Deletion Profile Line" = X,
        tabledata "Deletion Profile Line" = RIMD,
        table "Dependency Match" = X,
        table "Record Anonymization Field" = X,
        tabledata "Record Anonymization Field" = RIMD,
        table "Record Anonymization Setup" = X,
        tabledata "Record Anonymization Setup" = RIMD,
        table "Record Deletion" = X,
        tabledata "Record Deletion" = RIMD,
        table "Record Deletion Log" = X,
        tabledata "Record Deletion Log" = RIMD,
        table "Record Deletion Rel. Error" = X,
        tabledata "Record Deletion Rel. Error" = RIMD,
        table "Table Backup" = X,
        tabledata "Table Backup" = RIMD,
        codeunit "Deletion Dependency Mgt." = X,
        codeunit "Deletion Preview Mgt." = X,
        codeunit "Deletion Profile Install" = X,
        codeunit "Deletion Profile JSON" = X,
        codeunit "Deletion Profile Mgt." = X,
        codeunit "Deletion Profile Upgrade" = X,
        codeunit "Environment Copy Anonymization" = X,
        codeunit "Record Anonymization Mgt." = X,
        codeunit "Record Deletion Mgt." = X,
        codeunit "Record Deletion Upgrade" = X,
        codeunit "Table Backup Mgt." = X,
        page "Apply Deletion Profile" = X,
        page "Create Table Backup" = X,
        page "Deletion Dependencies" = X,
        page "Deletion Preview" = X,
        page "Deletion Profile Card" = X,
        page "Deletion Profile Lines" = X,
        page "Deletion Profiles" = X,
        page "Dependency Matches" = X,
        page "New Deletion Profile" = X,
        page "Record Anonymization Fields" = X,
        page "Record Anonymization Setup" = X,
        page "Record Deletion" = X,
        page "Record Deletion Log" = X,
        page "Record Deletion Rel. Error" = X,
        page "Table Backup Card" = X,
        page "Table Backup List" = X;
}
