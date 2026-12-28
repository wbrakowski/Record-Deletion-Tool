namespace RecordDeletionTool;

using System.Utilities;

page 50008 "Deletion Profiles"
{
    ApplicationArea = All;
    Caption = 'Deletion Profiles (All Companies)';
    PageType = List;
    SourceTable = "Deletion Profile";
    UsageCategory = Lists;
    CardPageId = "Deletion Profile Card";
    Editable = false;

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field(Code; Rec.Code) { }
                field(Description; Rec.Description) { }
                field("No. of Tables"; Rec."No. of Tables") { }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(CheckProfile)
            {
                Caption = 'Validate';
                Image = CheckList;
                ToolTip = 'Check all table identities and their availability in this company.';

                trigger OnAction()
                var
                    TableIDs: List of [Integer];
                    ValidMsg: Label '%1 tables are available.', Comment = '%1 = number of tables';
                begin
                    Profiles.ValidateProfile(Rec.Code, TableIDs);
                    Message(ValidMsg, TableIDs.Count());
                end;
            }
            action(CopyProfile)
            {
                Caption = 'Copy Profile';
                Image = Copy;
                ToolTip = 'Create a separate copy of the selected profile.';

                trigger OnAction()
                var
                    DialogPage: Page "New Deletion Profile";
                    Source: Enum "Deletion Profile Source";
                    NewCode: Code[20];
                    Description: Text[100];
                begin
                    Description := Rec.Description;
                    if DialogPage.RequestNew(false, NewCode, Description, Source) then
                        Profiles.CopyProfile(Rec.Code, NewCode, Description);
                end;
            }
            action(ImportProfile)
            {
                Caption = 'Import JSON';
                Image = Import;
                ToolTip = 'Import a new profile. Existing codes are never overwritten.';

                trigger OnAction()
                begin
                    Transfer.ImportFile();
                end;
            }
            action(ExportProfile)
            {
                Caption = 'Export JSON';
                Image = Export;
                ToolTip = 'Download the selected profile without business data.';

                trigger OnAction()
                begin
                    Transfer.ExportFile(Rec);
                end;
            }
        }
        area(Promoted)
        {
            group(ProfileActions)
            {
                Caption = 'Profiles';
                actionref(CheckProfile_Promoted; CheckProfile) { }
                actionref(CopyProfile_Promoted; CopyProfile) { }
                actionref(ImportProfile_Promoted; ImportProfile) { }
                actionref(ExportProfile_Promoted; ExportProfile) { }
            }
        }
    }

    var
        Profiles: Codeunit "Deletion Profile Mgt.";
        Transfer: Codeunit "Deletion Profile JSON";
}
