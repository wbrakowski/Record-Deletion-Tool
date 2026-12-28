namespace RecordDeletionTool;

table 50016 "Dependency Match"
{
    Access = Internal;
    Caption = 'Matching Reference';
    DrillDownPageId = "Dependency Matches";
    LookupPageId = "Dependency Matches";
    TableType = Temporary;

    fields
    {
        field(1; "Line No."; Integer)
        {
            AllowInCustomizations = Never;
            Caption = 'Line No.';
            ToolTip = 'Specifies the position in this result.';
        }
        field(2; "Source Record"; RecordId)
        {
            AllowInCustomizations = Never;
            Caption = 'Source Record';
            ToolTip = 'Specifies the visible record that currently points to the marked table.';
        }
        field(3; "Record Key"; Text[2048])
        {
            Caption = 'Record Key';
            ToolTip = 'Specifies the fields and values that identify the affected record.';
        }
        field(4; "Reference Value"; Text[2048])
        {
            Caption = 'Reference Value';
            ToolTip = 'Specifies the value linking this record to the marked table.';
        }
    }

    keys
    {
        key(PK; "Line No.")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Record Key", "Reference Value") { }
        fieldgroup(Brick; "Record Key", "Reference Value") { }
    }
}
