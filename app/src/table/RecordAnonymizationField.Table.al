namespace RecordDeletionTool;

using System.Reflection;

/// <summary>
/// Holds the fields whose values are replaced when records are anonymized.
/// </summary>
table 50004 "Record Anonymization Field"
{
    Caption = 'Record Anonymization Field';
    DataClassification = SystemMetadata;
    DrillDownPageId = "Record Anonymization Fields";
    LookupPageId = "Record Anonymization Fields";

    fields
    {
        field(1; "Table ID"; Integer)
        {
            Caption = 'Table ID';
            TableRelation = AllObjWithCaption."Object ID" where("Object Type" = const(Table));
            ToolTip = 'Specifies the ID of the table that contains the field.';

            trigger OnValidate()
            var
                RecordAnonymizationMgt: Codeunit "Record Anonymization Mgt.";
            begin
                RecordAnonymizationMgt.CheckTableAllowed("Table ID");
            end;
        }
        field(2; "Field No."; Integer)
        {
            Caption = 'Field No.';
            TableRelation = Field."No." where(TableNo = field("Table ID"), Class = const(Normal), Type = filter(Text | Code), ObsoleteState = const(No));
            ToolTip = 'Specifies the number of the field whose value is replaced. Only Text and Code fields outside the primary key are allowed.';

            trigger OnValidate()
            var
                RecordAnonymizationMgt: Codeunit "Record Anonymization Mgt.";
            begin
                RecordAnonymizationMgt.CheckFieldAllowed("Table ID", "Field No.", Method);
            end;
        }
        field(3; "Table Name"; Text[249])
        {
            CalcFormula = lookup(AllObjWithCaption."Object Caption" where("Object Type" = const(Table), "Object ID" = field("Table ID")));
            Caption = 'Table Name';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the name of the table that contains the field.';
        }
        field(4; "Field Name"; Text[80])
        {
            CalcFormula = lookup(Field."Field Caption" where(TableNo = field("Table ID"), "No." = field("Field No.")));
            Caption = 'Field Name';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the name of the field whose value is replaced.';
        }
        field(5; Anonymize; Boolean)
        {
            Caption = 'Anonymize';
            ToolTip = 'Specifies whether the field is included in the next anonymization run.';
        }
        field(6; Method; Enum "Anonymization Method")
        {
            Caption = 'Method';
            InitValue = "Replacement Text";
            ToolTip = 'Specifies how the value is replaced: by a replacement text, by a blank value, by an e-mail address at example.com or by digits of the same length.';

            trigger OnValidate()
            var
                RecordAnonymizationMgt: Codeunit "Record Anonymization Mgt.";
            begin
                if Method = Method::" " then
                    Method := Method::"Replacement Text";
                RecordAnonymizationMgt.CheckFieldAllowed("Table ID", "Field No.", Method);
            end;
        }
    }

    keys
    {
        key(PK; "Table ID", "Field No.")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Table ID", "Table Name", "Field No.", "Field Name")
        {
        }
        fieldgroup(Brick; "Table Name", "Field Name", Method)
        {
        }
    }
}
