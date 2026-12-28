namespace RecordDeletionTool;

table 50008 "Deletion Preview Buffer"
{
    Access = Internal;
    Caption = 'Deletion Preview';
    TableType = Temporary;

    fields
    {
        field(1; "Table ID"; Integer)
        {
            Caption = 'Table ID';
            ToolTip = 'Specifies the table selected for deletion.';
        }
        field(2; "Table Name"; Text[250])
        {
            Caption = 'Table Name';
            ToolTip = 'Specifies the name of the selected table.';
        }
        field(3; "Record Count"; Integer)
        {
            AllowInCustomizations = Never;
            Caption = 'Record Count';
            ToolTip = 'Specifies the number of visible records at the last refresh.';
        }
        field(4; "Status"; Text[100])
        {
            Caption = 'Status';
            ToolTip = 'Specifies the count result or the reason the count is unavailable.';
        }
        field(5; "Blocked"; Boolean)
        {
            AllowInCustomizations = Never;
            Caption = 'Blocked';
            ToolTip = 'Specifies whether the preview detected an issue.';
        }
    }

    keys
    {
        key(PK; "Table ID")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Table ID", "Table Name", Status)
        {
        }
        fieldgroup(Brick; "Table ID", "Table Name", Status)
        {
        }
    }
}
