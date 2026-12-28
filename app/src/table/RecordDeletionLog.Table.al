namespace RecordDeletionTool;

using System.Reflection;

/// <summary>
/// Logs every table whose records were deleted or anonymized by the Record Deletion Tool.
/// </summary>
table 50003 "Record Deletion Log"
{
    Caption = 'Record Deletion Log';
    DataClassification = SystemMetadata;
    DrillDownPageId = "Record Deletion Log";
    LookupPageId = "Record Deletion Log";

    fields
    {
        field(1; "Entry No."; Integer)
        {
            AutoIncrement = true;
            Caption = 'Entry No.';
            Editable = false;
            ToolTip = 'Specifies the entry number of the log entry.';
        }
        field(2; "Table ID"; Integer)
        {
            Caption = 'Table ID';
            Editable = false;
            ToolTip = 'Specifies the ID of the table whose records were deleted or anonymized.';
        }
        field(3; "Table Name"; Text[249])
        {
            CalcFormula = lookup(AllObjWithCaption."Object Caption" where("Object Type" = const(Table), "Object ID" = field("Table ID")));
            Caption = 'Table Name';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the name of the table whose records were deleted or anonymized.';
        }
        field(4; "Deletion Date Time"; DateTime)
        {
            Caption = 'Deletion Date Time';
            Editable = false;
            ToolTip = 'Specifies when the records were deleted or anonymized.';
        }
        field(5; "User ID"; Code[50])
        {
            Caption = 'User ID';
            DataClassification = EndUserIdentifiableInformation;
            Editable = false;
            ToolTip = 'Specifies who deleted or anonymized the records.';
        }
        field(6; "Company Name"; Text[30])
        {
            Caption = 'Company Name';
            Editable = false;
            ToolTip = 'Specifies the company in which the records were deleted or anonymized.';
        }
        field(7; "No. of Records"; Integer)
        {
            Caption = 'No. of Records';
            Editable = false;
            ToolTip = 'Specifies the number of records that were deleted or anonymized.';
        }
        field(8; "Run Trigger"; Boolean)
        {
            Caption = 'Run Trigger';
            Editable = false;
            ToolTip = 'Specifies whether the table triggers were executed. An anonymization never runs triggers.';
        }
        field(9; Operation; Enum "Record Deletion Log Operation")
        {
            Caption = 'Operation';
            InitValue = Deletion;
            Editable = false;
            ToolTip = 'Specifies whether the records were deleted or anonymized.';
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Entry No.", "Table ID", "Table Name", "Deletion Date Time", "No. of Records")
        {
        }
        fieldgroup(Brick; "Entry No.", "Table Name", "Deletion Date Time", "No. of Records")
        {
        }
    }

    trigger OnInsert()
    begin
        "Deletion Date Time" := CurrentDateTime();
        "User ID" := CopyStr(UserId(), 1, MaxStrLen("User ID"));
        // Preset by the caller when the run is triggered by an environment copy in another company
        if "Company Name" = '' then
            "Company Name" := CopyStr(CompanyName(), 1, MaxStrLen("Company Name"));
    end;
}
