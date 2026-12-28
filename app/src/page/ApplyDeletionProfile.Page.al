namespace RecordDeletionTool;

page 50012 "Apply Deletion Profile"
{
    ApplicationArea = All;
    Caption = 'Apply Deletion Profile';
    PageType = StandardDialog;
    Permissions = tabledata "Deletion Profile" = r;

    layout
    {
        area(Content)
        {
            field(ProfileCode; SelectedCode)
            {
                Caption = 'Profile Code';
                TableRelation = "Deletion Profile".Code;
                ToolTip = 'Specifies the shared profile to apply to the current company.';

                trigger OnValidate()
                begin
                    Clear(Profile);
                    if SelectedCode = '' then
                        exit;
                    Profile.SetAutoCalcFields("No. of Tables");
                    if not Profile.Get(SelectedCode) then
                        Error(SelectErr);
                    CurrPage.Update(false);
                end;
            }
            field(Description; Profile.Description)
            {
                Caption = 'Description';
                Editable = false;
                ToolTip = 'Specifies the description of the selected profile.';
            }
            field(TableCount; Profile."No. of Tables")
            {
                Caption = 'No. of Tables';
                Editable = false;
                ToolTip = 'Specifies how many tables the profile contains.';
            }
            field(ApplyMode; Mode)
            {
                Caption = 'Apply Mode';
                ToolTip = 'Specifies whether to replace or extend the marked tables in this company. Neither option deletes records.';
            }
        }
    }

    var
        Profile: Record "Deletion Profile";
        SelectedCode: Code[20];
        Mode: Enum "Deletion Profile Apply Mode";
        SelectErr: Label 'Select a deletion profile.';

    trigger OnOpenPage()
    begin
        Mode := Mode::Replace;
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    begin
        if (CloseAction = Action::OK) and (SelectedCode = '') then
            Error(SelectErr);
        exit(true);
    end;

    internal procedure ApplySelection()
    var
        Profiles: Codeunit "Deletion Profile Mgt.";
    begin
        Profiles.ApplyProfile(SelectedCode, Mode = Mode::Replace);
    end;
}
