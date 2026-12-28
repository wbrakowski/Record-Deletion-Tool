namespace RecordDeletionTool;

table 50006 "Deletion Profile"
{
    Caption = 'Deletion Profile';
    DataClassification = CustomerContent;
    DataPerCompany = false;
    Permissions = tabledata "Deletion Profile Line" = rd;
    DrillDownPageId = "Deletion Profiles";
    LookupPageId = "Deletion Profiles";

    fields
    {
        field(1; Code; Code[20])
        {
            Caption = 'Code';
            NotBlank = true;
            ToolTip = 'Specifies the unique profile code shared by all companies.';
        }
        field(2; Description; Text[100])
        {
            Caption = 'Description';
            ToolTip = 'Specifies the purpose of this selection.';
        }
        field(3; "No. of Tables"; Integer)
        {
            Caption = 'No. of Tables';
            FieldClass = FlowField;
            CalcFormula = count("Deletion Profile Line" where("Profile Code" = field(Code)));
            Editable = false;
            ToolTip = 'Specifies how many tables the profile selects.';
        }
    }

    keys
    {
        key(PK; Code)
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; Code, Description) { }
        fieldgroup(Brick; Code, Description) { }
    }

    trigger OnDelete()
    var
        Line: Record "Deletion Profile Line";
    begin
        Line.SetRange("Profile Code", Code);
        Line.DeleteAll(true);
    end;

    trigger OnRename()
    var
        RenameErr: Label 'Copy the profile to use a different code.';
    begin
        Error(RenameErr);
    end;
}
