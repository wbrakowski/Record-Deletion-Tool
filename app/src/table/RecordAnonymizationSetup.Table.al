namespace RecordDeletionTool;

/// <summary>
/// Setup for the automatic anonymization run after an environment copy.
/// </summary>
table 50005 "Record Anonymization Setup"
{
    Caption = 'Record Anonymization Setup';
    DataClassification = SystemMetadata;
    DrillDownPageId = "Record Anonymization Setup";
    LookupPageId = "Record Anonymization Setup";

    fields
    {
        field(1; "Primary Key"; Code[10])
        {
            AllowInCustomizations = Never;
            Caption = 'Primary Key';
            ToolTip = 'Specifies the primary key of the setup record.';
        }
        field(2; "Anonymize on Environment Copy"; Boolean)
        {
            Caption = 'Anonymize on Environment Copy';
            ToolTip = 'Specifies whether the flagged fields are anonymized automatically when this environment is copied to a sandbox. The run happens in the new sandbox without user interaction.';
        }
    }

    keys
    {
        key(PK; "Primary Key")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Primary Key", "Anonymize on Environment Copy")
        {
        }
        fieldgroup(Brick; "Anonymize on Environment Copy")
        {
        }
    }
}
