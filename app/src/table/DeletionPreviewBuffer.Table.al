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
        field(6; "All Companies"; Boolean)
        {
            Caption = 'Shared Data';
            ToolTip = 'Specifies whether deletion affects all companies.';
        }
        field(7; "Delete Access"; Text[50])
        {
            Caption = 'Delete Permission';
            ToolTip = 'Specifies the effective table permission. Security filters and triggers can still restrict deletion.';
        }
        field(8; "Backup Status"; Text[80])
        {
            Caption = 'Backup Status';
            ToolTip = 'Specifies whether the latest backup used a filter. A backup entry does not guarantee recovery.';
        }
        field(9; "Last Backup"; DateTime)
        {
            Caption = 'Last Backup';
            ToolTip = 'Specifies the latest backup time for this table in this company.';
        }
        field(10; "Coverage"; Text[80])
        {
            Caption = 'Backup Fields';
            ToolTip = 'Specifies whether backup skips unsupported field types.';
        }
        field(11; "Warning"; Boolean)
        {
            AllowInCustomizations = Never;
            Caption = 'Warning';
            ToolTip = 'Specifies whether scope, permissions or backup risks need review.';
        }
        field(12; "Dependency Count"; Integer)
        {
            Caption = 'Dependencies';
            ToolTip = 'Specifies the number of fields that can reference this table. Choose the count for details.';
        }
        field(13; "Review Dependencies"; Boolean)
        {
            Caption = 'Review Dependencies';
            ToolTip = 'Specifies whether a direct dependency needs review.';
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
