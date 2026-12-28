namespace RecordDeletionTool;

codeunit 50010 "Deletion Profile Mgt."
{
    Permissions = tabledata "Deletion Profile" = ri,
                  tabledata "Deletion Profile Line" = rid,
                  tabledata "Record Deletion" = r;

    var
        Deletion: Codeunit "Record Deletion Mgt.";
        EmptyErr: Label 'Select at least one table.';
        MissingErr: Label 'Table %1 is not in this company''s list. Run Insert/Update Tables first.', Comment = '%1 = table ID';

    internal procedure CreateDefaults()
    begin
        CreateDefault('GO-LIVE', "Deletion Profile Source"::"All");
        CreateDefault('SALES', "Deletion Profile Source"::Sales);
        CreateDefault('PURCHASE', "Deletion Profile Source"::Purchase);
        CreateDefault('FINANCE', "Deletion Profile Source"::Finance);
        CreateDefault('INVENTORY', "Deletion Profile Source"::Inventory);
    end;

    local procedure CreateDefault(ProfileCode: Code[20]; Source: Enum "Deletion Profile Source")
    var
        Profile: Record "Deletion Profile";
    begin
        if not Profile.Get(ProfileCode) then
            Generate(ProfileCode, Format(Source), Source);
    end;

    internal procedure CreateHeader(ProfileCode: Code[20]; Description: Text[100])
    var
        Profile: Record "Deletion Profile";
        ExistsErr: Label 'Profile %1 already exists. Choose another code.', Comment = '%1 = code';
    begin
        if Profile.Get(ProfileCode) then
            Error(ExistsErr, ProfileCode);
        Profile.Validate(Code, ProfileCode);
        Profile.TestField(Code);
        Profile.Validate(Description, Description);
        Profile.Insert(true);
    end;

    internal procedure Generate(ProfileCode: Code[20]; Description: Text[100]; Source: Enum "Deletion Profile Source")
    var
        Line: Record "Deletion Profile Line";
        TableIDs: List of [Integer];
        TableID: Integer;
    begin
        Deletion.GetSuggestions(Source, TableIDs);
        if TableIDs.Count() = 0 then
            Error(EmptyErr);
        CreateHeader(ProfileCode, Description);
        // Legacy suggestions include temporary buffers such as Document Entry.
        foreach TableID in TableIDs do
            if Deletion.IsNormalTable(TableID) then
                AddTable(ProfileCode, TableID);
        Line.SetRange("Profile Code", ProfileCode);
        if Line.IsEmpty() then
            Error(EmptyErr);
    end;

    local procedure AddTable(ProfileCode: Code[20]; TableID: Integer)
    var
        Line: Record "Deletion Profile Line";
    begin
        if Line.Get(ProfileCode, TableID) then
            exit;
        Line.Validate("Profile Code", ProfileCode);
        Line.Validate("Table ID", TableID);
        Line.Insert(true);
    end;

    internal procedure SaveSelection(ProfileCode: Code[20]; Description: Text[100]; UpdateExisting: Boolean)
    var
        Profile: Record "Deletion Profile";
        Line: Record "Deletion Profile Line";
        Selection: Record "Record Deletion";
    begin
        Selection.ReadIsolation(IsolationLevel::ReadCommitted);
        Selection.SetRange("Delete Records", true);
        if not Selection.FindSet() then
            Error(EmptyErr);
        if UpdateExisting then begin
            if not Profile.Get(ProfileCode) then
                Error(EmptyErr);
            Line.SetRange("Profile Code", ProfileCode);
            Line.DeleteAll(true);
        end else
            CreateHeader(ProfileCode, Description);
        repeat
            AddTable(ProfileCode, Selection."Table ID");
        until Selection.Next() = 0;
    end;

    internal procedure CopyProfile(SourceCode: Code[20]; TargetCode: Code[20]; Description: Text[100])
    var
        Source: Record "Deletion Profile Line";
        Target: Record "Deletion Profile Line";
    begin
        Source.ReadIsolation(IsolationLevel::ReadCommitted);
        Source.SetRange("Profile Code", SourceCode);
        if not Source.FindSet() then
            Error(EmptyErr);
        CreateHeader(TargetCode, Description);
        repeat
            Target := Source;
            Target."Profile Code" := TargetCode;
            Target.Insert(true);
        until Source.Next() = 0;
    end;

    internal procedure ValidateProfile(ProfileCode: Code[20]; var TableIDs: List of [Integer])
    var
        Line: Record "Deletion Profile Line";
        Selection: Record "Record Deletion";
    begin
        Line.ReadIsolation(IsolationLevel::ReadCommitted);
        Selection.ReadIsolation(IsolationLevel::UpdLock);
        Clear(TableIDs);
        Line.SetRange("Profile Code", ProfileCode);
        if not Line.FindSet() then
            Error(EmptyErr);
        repeat
            Line.CheckIdentity();
            if not Selection.Get(Line."Table ID") then
                Error(MissingErr, Line."Table ID");
            TableIDs.Add(Line."Table ID");
        until Line.Next() = 0;
    end;

    internal procedure ApplyProfile(ProfileCode: Code[20]; ReplaceSelection: Boolean)
    var
        TableIDs: List of [Integer];
        TableID: Integer;
    begin
        ValidateProfile(ProfileCode, TableIDs);
        if ReplaceSelection then
            Deletion.ClearRecordsToDelete();
        foreach TableID in TableIDs do
            Deletion.SetSuggestedTable(TableID);
    end;
}
