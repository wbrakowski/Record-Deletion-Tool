namespace RecordDeletionTool;

using System.Utilities;

/// <summary>
/// List page used to select tables and manage the record deletion workflow.
/// </summary>
page 50000 "Record Deletion"
{
    ApplicationArea = All;
    Caption = 'Record Deletion';
    PageType = List;
    SourceTable = "Record Deletion";
    UsageCategory = Lists;

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field("Table ID"; Rec."Table ID")
                {
                }
                field("Table Name"; Rec."Table Name")
                {
                }
                field(NoOfRecords; RecordDeletionMgt.CalcRecordsInTable(Rec."Table ID"))
                {
                    Caption = 'No. of Records';
                    ToolTip = 'Specifies the number of records in the table.';
                }
                field("No. of Table Relation Errors"; Rec."No. of Table Relation Errors")
                {
                }
                field("Delete Records"; Rec."Delete Records")
                {
                }
            }
        }
    }
    actions
    {
        area(Processing)
        {
            action(ApplyProfile)
            {
                Caption = 'Apply Profile';
                Image = Apply;
                ToolTip = 'Select a profile and replace or extend the marked tables without deleting records.';

                trigger OnAction()
                var
                    ApplyDialog: Page "Apply Deletion Profile";
                begin
                    if ApplyDialog.RunModal() <> Action::OK then
                        exit;
                    ApplyDialog.ApplySelection();
                    CurrPage.Update(false);
                end;
            }
            action(SaveSelection)
            {
                Caption = 'Save as Profile';
                Image = Save;
                ToolTip = 'Save all marked tables in this company as a new shared profile.';

                trigger OnAction()
                var
                    DialogPage: Page "New Deletion Profile";
                    Source: Enum "Deletion Profile Source";
                    NewCode: Code[20];
                    Description: Text[100];
                begin
                    if DialogPage.RequestNew(false, NewCode, Description, Source) then
                        Profiles.SaveSelection(NewCode, Description, false);
                end;
            }
            action(UpdateSelection)
            {
                Caption = 'Update Profile';
                Image = Refresh;
                ToolTip = 'Replace the profile contents across all companies with the marked tables.';

                trigger OnAction()
                var
                    Profile: Record "Deletion Profile";
                    ConfirmManagement: Codeunit "Confirm Management";
                    ProfileLookup: Page "Deletion Profiles";
                    UpdateQst: Label 'Replace all tables in profile %1 for every company with this company''s selection?', Comment = '%1 = profile code';
                begin
                    ProfileLookup.LookupMode(true);
                    if ProfileLookup.RunModal() <> Action::LookupOK then
                        exit;
                    ProfileLookup.GetRecord(Profile);
                    Profile.TestField(Code);
                    if ConfirmManagement.GetResponseOrDefault(StrSubstNo(UpdateQst, Profile.Code), false) then
                        Profiles.SaveSelection(Profile.Code, Profile.Description, true);
                end;
            }
            action(GenerateProfile)
            {
                Caption = 'Generate Profile';
                Image = Suggest;
                ToolTip = 'Generate a new profile from standard suggestions for one area or all areas.';

                trigger OnAction()
                var
                    DialogPage: Page "New Deletion Profile";
                    Source: Enum "Deletion Profile Source";
                    NewCode: Code[20];
                    Description: Text[100];
                begin
                    if DialogPage.RequestNew(true, NewCode, Description, Source) then
                        Profiles.Generate(NewCode, Description, Source);
                end;
            }
            action(ManageProfiles)
            {
                Caption = 'Manage Profiles';
                Image = List;
                ToolTip = 'Edit, copy, validate, import, export or delete shared profiles.';

                trigger OnAction()
                begin
                    CurrPage.SaveRecord();
                    Commit();
                    Page.RunModal(Page::"Deletion Profiles");
                    CurrPage.Update(false);
                end;
            }
            action(InsertUpdateTables)
            {
                Caption = 'Insert/Update Tables';
                Image = Refresh;
                ToolTip = 'Adds all tables of the environment to the list that are not protected.';
                trigger OnAction()
                begin
                    RecordDeletionMgt.InsertUpdateTables();
                end;
            }
            action(SuggestsRecords)
            {
                Caption = 'Suggest Records to Delete';
                Image = Suggest;
                ToolTip = 'Flags the standard tables that usually contain transaction data for deletion.';
                trigger OnAction()
                begin
                    RecordDeletionMgt.SuggestRecordsToDelete();
                end;
            }
            action(SuggestsUnlicensedPartnerOrCustomRecords)
            {
                Caption = 'Suggest Unlicensed Partner or Custom Records to Delete';
                Image = Suggest;
                ToolTip = 'Flags custom tables that are not covered by your license for deletion.';
                trigger OnAction()
                begin
                    RecordDeletionMgt.SuggestUnlicensedPartnerOrCustomRecordsToDelete();
                end;
            }
            action(ClearRecords)
            {
                Caption = 'Clear Records to Delete';
                Image = ClearLog;
                ToolTip = 'Clears the Delete Records flag on all tables.';
                trigger OnAction()
                begin
                    RecordDeletionMgt.ClearRecordsToDelete();
                end;
            }
            action(PreviewDeletion)
            {
                Caption = 'Preview Deletion';
                Image = View;
                ToolTip = 'Counts records in all marked tables without deleting data or running triggers.';

                trigger OnAction()
                begin
                    Page.RunModal(Page::"Deletion Preview");
                end;
            }
            action(DeleteRecords)
            {
                Caption = 'Delete Records (no trigger!)';
                Image = Delete;
                ToolTip = 'Deletes all records of the flagged tables without running the delete triggers. A backup can be created first.';
                trigger OnAction()
                begin
                    RecordDeletionMgt.DeleteRecords(false);
                end;
            }
            action(DeleteRecordsWithTrigger)
            {
                Caption = 'Delete Records (with trigger!)';
                Image = Delete;
                ToolTip = 'Deletes all records of the flagged tables and runs the delete triggers. A backup can be created first.';
                trigger OnAction()
                begin
                    RecordDeletionMgt.DeleteRecords(true);
                end;
            }
            action(CheckTableRelations)
            {
                Caption = 'Check Table Relations';
                Image = Relationship;
                ToolTip = 'Checks whether records point to related records that do not exist and lists the errors per table.';
                trigger OnAction()
                begin
                    RecordDeletionMgt.CheckTableRelations();
                end;
            }
            action(ViewRecords)
            {
                Caption = 'View Records';
                Image = Table;
                ToolTip = 'Opens the records of the selected table.';
                trigger OnAction()
                begin
                    RecordDeletionMgt.ViewRecords(Rec);
                end;
            }
            action(ManageBackups)
            {
                AboutText = 'View, create, restore and manage backups of your table data.';
                AboutTitle = 'Manage Table Backups';
                Caption = 'Manage Backups';
                Image = Archive;
                ToolTip = 'Opens the table backup management where you can view, create, restore and export/import backups.';

                trigger OnAction()
                begin
                    Page.Run(Page::"Table Backup List");
                end;
            }
            action(DeletionLog)
            {
                Caption = 'Deletion Log';
                Image = Log;
                ToolTip = 'Opens the log of the tables whose records were deleted or anonymized with this tool.';

                trigger OnAction()
                begin
                    Page.Run(Page::"Record Deletion Log");
                end;
            }
            action(Anonymization)
            {
                AboutText = 'Replace names, addresses, e-mail addresses, phone numbers and bank data in a sandbox with anonymous values.';
                AboutTitle = 'Anonymize Records';
                Caption = 'Anonymization';
                Image = Lock;
                RunObject = page "Record Anonymization Fields";
                ToolTip = 'Opens the list of fields to anonymize, where you can also start the anonymization run.';
            }
        }
        area(Promoted)
        {
            group(Category_Tables)
            {
                Caption = 'Tables';

                actionref(InsertUpdateTables_Promoted; InsertUpdateTables)
                {
                }
                actionref(CheckTableRelations_Promoted; CheckTableRelations)
                {
                }
                actionref(ViewRecords_Promoted; ViewRecords)
                {
                }
            }
            group(Category_Suggest)
            {
                Caption = 'Suggest';

                actionref(SuggestsRecords_Promoted; SuggestsRecords)
                {
                }
                actionref(SuggestsUnlicensedPartnerOrCustomRecords_Promoted; SuggestsUnlicensedPartnerOrCustomRecords)
                {
                }
            }
            group(Category_Profiles)
            {
                Caption = 'Profiles';

                actionref(ApplyProfile_Promoted; ApplyProfile) { }
                actionref(SaveSelection_Promoted; SaveSelection) { }
                actionref(UpdateSelection_Promoted; UpdateSelection) { }
                actionref(GenerateProfile_Promoted; GenerateProfile) { }
                actionref(ManageProfiles_Promoted; ManageProfiles) { }
            }
            group(Category_Deletion)
            {
                Caption = 'Deletion';

                actionref(ClearRecords_Promoted; ClearRecords)
                {
                }
                actionref(PreviewDeletion_Promoted; PreviewDeletion)
                {
                }
                actionref(DeleteRecords_Promoted; DeleteRecords)
                {
                }
                actionref(DeleteRecordsWithTrigger_Promoted; DeleteRecordsWithTrigger)
                {
                }
            }
            group(Category_Backup)
            {
                Caption = 'Backup';

                actionref(ManageBackups_Promoted; ManageBackups)
                {
                }
                actionref(DeletionLog_Promoted; DeletionLog)
                {
                }
            }
            group(Category_Anonymization)
            {
                Caption = 'Anonymization';

                actionref(Anonymization_Promoted; Anonymization)
                {
                }
            }
        }
    }
    var
        Profiles: Codeunit "Deletion Profile Mgt.";
        RecordDeletionMgt: Codeunit "Record Deletion Mgt.";
}
