namespace RecordDeletionTool;

using System.Reflection;
using System.Utilities;

codeunit 50011 "Deletion Profile JSON"
{
    Permissions = tabledata "Deletion Profile Line" = ri;

    var
        InvalidErr: Label 'Invalid deletion profile. Check the format version, profile code, table identities and duplicate IDs.';
        ProtectedErr: Label 'Protected table %1 cannot be imported.', Comment = '%1 = table ID';

    internal procedure ExportFile(Profile: Record "Deletion Profile")
    var
        TempBlob: Codeunit "Temp Blob";
        Data: JsonObject;
        Input: InStream;
        Output: OutStream;
        FileName: Text;
    begin
        Data := Serialize(Profile);
        TempBlob.CreateOutStream(Output, TextEncoding::UTF8);
        Data.WriteTo(Output);
        TempBlob.CreateInStream(Input, TextEncoding::UTF8);
        FileName := Profile.Code + '.json';
        DownloadFromStream(Input, '', '', '', FileName);
    end;

    internal procedure ImportFile()
    var
        Input: InStream;
        Data: JsonObject;
        FilterLbl: Label 'JSON files (*.json)|*.json', Locked = true;
    begin
        if not UploadIntoStream(FilterLbl, Input) then
            exit;
        if not Data.ReadFrom(Input) then
            Error(InvalidErr);
        ImportProfile(Data);
    end;

    internal procedure Serialize(Profile: Record "Deletion Profile") Data: JsonObject
    var
        Line: Record "Deletion Profile Line";
        Tables: JsonArray;
        Item: JsonObject;
    begin
        Data.Add('formatVersion', 1);
        Data.Add('code', Profile.Code);
        Data.Add('description', Profile.Description);
        Line.ReadIsolation(IsolationLevel::ReadCommitted);
        Line.SetRange("Profile Code", Profile.Code);
        if not Line.FindSet() then
            Error(InvalidErr);
        repeat
            Clear(Item);
            Item.Add('tableId', Line."Table ID");
            Item.Add('tableName', Line."Table Name");
            Item.Add('appId', Format(Line."App ID", 0, 4));
            Tables.Add(Item);
        until Line.Next() = 0;
        Data.Add('tables', Tables);
    end;

    internal procedure ImportProfile(Data: JsonObject)
    var
        Profiles: Codeunit "Deletion Profile Mgt.";
        Tables: JsonArray;
        Token: JsonToken;
        ProfileCode: Code[20];
        Description: Text[100];
    begin
        if Data.GetInteger('formatVersion') <> 1 then
            Error(InvalidErr);
        ProfileCode := CopyStr(ReadText(Data, 'code', MaxStrLen(ProfileCode)), 1, MaxStrLen(ProfileCode));
        Description := CopyStr(ReadText(Data, 'description', MaxStrLen(Description)), 1, MaxStrLen(Description));
        Tables := Data.GetArray('tables');
        if Tables.Count() = 0 then
            Error(InvalidErr);
        Profiles.CreateHeader(ProfileCode, Description);
        foreach Token in Tables do
            ImportLine(ProfileCode, Token.AsObject());
    end;

    local procedure ReadText(Data: JsonObject; KeyName: Text; MaxLength: Integer): Text
    var
        Token: JsonToken;
        Value: Text;
    begin
        if not Data.Get(KeyName, Token) or not Token.IsValue() then
            Error(InvalidErr);
        if Token.AsValue().IsNull() then
            Error(InvalidErr);
        Value := Token.AsValue().AsText();
        if StrLen(Value) > MaxLength then
            Error(InvalidErr);
        exit(Value);
    end;

    local procedure ImportLine(ProfileCode: Code[20]; Item: JsonObject)
    var
        Line: Record "Deletion Profile Line";
        Metadata: Record "Table Metadata";
        Deletion: Codeunit "Record Deletion Mgt.";
    begin
        Line."Profile Code" := ProfileCode;
        Line."Table ID" := Item.GetInteger('tableId');
        if (Line."Table ID" <= 0) or Deletion.IsTableProtected(Line."Table ID") then
            Error(ProtectedErr, Line."Table ID");
        Line."Table Name" := CopyStr(ReadText(Item, 'tableName', MaxStrLen(Line."Table Name")), 1, MaxStrLen(Line."Table Name"));
        Line.TestField("Table Name");
        if not Evaluate(Line."App ID", ReadText(Item, 'appId', 38)) then
            Error(InvalidErr);
        if Metadata.Get(Line."Table ID") then
            Line.CheckIdentity();
        if not Line.Insert(true) then
            Error(InvalidErr);
    end;
}
