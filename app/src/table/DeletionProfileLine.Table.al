namespace RecordDeletionTool;

using System.Reflection;

table 50007 "Deletion Profile Line"
{
    Caption = 'Deletion Profile Line';
    DataClassification = CustomerContent;
    DataPerCompany = false;

    fields
    {
        field(1; "Profile Code"; Code[20])
        {
            Caption = 'Profile Code';
            AllowInCustomizations = Never;
            TableRelation = "Deletion Profile";
            ToolTip = 'Specifies the profile that includes this table.';
        }
        field(2; "Table ID"; Integer)
        {
            Caption = 'Table ID';
            TableRelation = "Table Metadata".ID where(TableType = const(Normal));
            ValidateTableRelation = false;
            ToolTip = 'Specifies the table to mark when applying this profile.';

            trigger OnValidate()
            var
                Metadata: Record "Table Metadata";
            begin
                if not Metadata.Get("Table ID") then
                    CheckIdentity();
                "Table Name" := Metadata.Name;
                "App ID" := Metadata."App ID";
                CheckIdentity();
            end;
        }
        field(3; "Table Name"; Text[250])
        {
            Caption = 'Table Name';
            Editable = false;
            ToolTip = 'Specifies the original object name, checked again before applying.';
        }
        field(4; "App ID"; Guid)
        {
            Caption = 'App ID';
            Editable = false;
            ToolTip = 'Specifies the application that owns the table.';
        }
    }

    keys
    {
        key(PK; "Profile Code", "Table ID")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Table ID", "Table Name") { }
        fieldgroup(Brick; "Table ID", "Table Name") { }
    }

    internal procedure CheckIdentity()
    var
        InvalidErr: Label 'Table %1 (%2) is missing, protected or belongs to a different object. Check the profile.', Comment = '%1 = table ID, %2 = name';
    begin
        if not IsAvailable() then
            Error(InvalidErr, "Table ID", "Table Name");
    end;

    internal procedure IsAvailable(): Boolean
    var
        Metadata: Record "Table Metadata";
        Deletion: Codeunit "Record Deletion Mgt.";
    begin
        if Deletion.IsTableProtected("Table ID") or not Metadata.Get("Table ID") then
            exit(false);
        exit((Metadata.TableType = Metadata.TableType::Normal) and (Metadata.Name = "Table Name") and
             (Metadata."App ID" = "App ID"));
    end;
}
