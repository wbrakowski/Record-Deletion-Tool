namespace RecordDeletionTool;

table 50009 "Deletion Dependency Buffer"
{
    Access = Internal;
    Caption = 'Deletion Dependency';
    DrillDownPageId = "Deletion Dependencies";
    LookupPageId = "Deletion Dependencies";
    TableType = Temporary;

    fields
    {
        field(1; "Target ID"; Integer)
        {
            AllowInCustomizations = Never;
            Caption = 'Target ID';
            ToolTip = 'Specifies the marked table being referenced.';
        }
        field(2; "Source ID"; Integer)
        {
            Caption = 'Source ID';
            ToolTip = 'Specifies the ID of the referencing table.';
        }
        field(3; "Field No."; Integer)
        {
            AllowInCustomizations = Never;
            Caption = 'Field No.';
            ToolTip = 'Specifies the number of the referencing field.';
        }
        field(4; "Source Table"; Text[250])
        {
            Caption = 'Source Table';
            ToolTip = 'Specifies the table containing the reference.';
        }
        field(5; "Source Field"; Text[250])
        {
            Caption = 'Source Field';
            ToolTip = 'Specifies the field that can reference the marked table.';
        }
        field(6; "Status"; Text[100])
        {
            Caption = 'Status';
            ToolTip = 'Specifies the selection and visibility of the referencing table.';
        }
        field(7; "Attention"; Boolean)
        {
            AllowInCustomizations = Never;
            Caption = 'Attention';
            ToolTip = 'Specifies the need for further review.';
        }
    }

    keys
    {
        key(PK; "Target ID", "Source ID", "Field No.")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Source Table", "Source Field", Status)
        {
        }
        fieldgroup(Brick; "Source Table", "Source Field", Status)
        {
        }
    }
}
