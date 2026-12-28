namespace RecordDeletionTool.Test;

using RecordDeletionTool;
using System.Reflection;
using System.TestLibraries.Utilities;

codeunit 60010 "Deletion Profile Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Profiles: Codeunit "Deletion Profile Mgt.";
        Transfer: Codeunit "Deletion Profile JSON";
        Deletion: Codeunit "Record Deletion Mgt.";
        Assert: Codeunit "Library Assert";
        CreatedEntries: List of [Integer];
        DialogStep: Integer;

    [Test]
    [HandlerFunctions('GenerateSalesHandler')]
    procedure GenerateProfileFromDeletionPage()
    var
        Profile: Record "Deletion Profile";
        Line: Record "Deletion Profile Line";
        DeletionPage: TestPage "Record Deletion";
        TableIDs: List of [Integer];
        TableID: Integer;
        ExpectedCount: Integer;
    begin
        DeletionPage.OpenEdit();
        DeletionPage.GenerateProfile.Invoke();
        DeletionPage.Close();
        Assert.IsTrue(Profile.Get('TEST-DIALOG'), 'Generator did not create a profile.');
        Assert.AreEqual('Sales only', Profile.Description, 'Description not retained.');
        Deletion.GetSuggestions("Deletion Profile Source"::Sales, TableIDs);
        foreach TableID in TableIDs do
            if Deletion.IsNormalTable(TableID) then begin
                Assert.IsTrue(Line.Get(Profile.Code, TableID), 'Missing sales table.');
                ExpectedCount += 1;
            end;
        Profile.CalcFields("No. of Tables");
        Assert.AreEqual(ExpectedCount, Profile."No. of Tables", 'Unexpected category.');
        Profile.Delete(true);
    end;

    [ModalPageHandler]
    procedure GenerateSalesHandler(var DialogPage: TestPage "New Deletion Profile")
    begin
        DialogPage.Code.SetValue('TEST-DIALOG');
        DialogPage.Description.SetValue('Sales only');
        DialogPage.Template.SetValue("Deletion Profile Source"::Sales);
        DialogPage.OK().Invoke();
    end;

    [Test]
    [HandlerFunctions('ApplyDialogHandler')]
    procedure ApplyFromMainPageReplacesAddsAndCancels()
    var
        Selection: Record "Record Deletion";
        DeletionPage: TestPage "Record Deletion";
    begin
        PrepareSelection();
        Profiles.SaveSelection('TEST-UI', 'UI test', false);
        Deletion.ClearRecordsToDelete();
        Deletion.SetSuggestedTable(Database::"Test PK Target");
        DeletionPage.OpenEdit();
        DialogStep := 0;
        DeletionPage.ApplyProfile.Invoke();
        Assert.AreEqual(1, SelectedCount(), 'Cancel changed the selection.');
        Assert.IsTrue(Selection.Get(Database::"Test PK Target"), 'Missing initial row.');
        Assert.IsTrue(Selection."Delete Records", 'Cancel replaced the selection.');
        DeletionPage.ApplyProfile.Invoke();
        Assert.AreEqual(2, SelectedCount(), 'Add must preserve existing marks.');
        DeletionPage.ApplyProfile.Invoke();
        Assert.AreEqual(1, SelectedCount(), 'Replace must remove previous marks.');
        Assert.IsTrue(Selection.Get(Database::"Test Buffer"), 'Missing selection.');
        Assert.IsTrue(Selection."Delete Records", 'Profile table not marked.');
        DeletionPage.Close();
        CleanupFixture('TEST-UI');
    end;

    [ModalPageHandler]
    procedure ApplyDialogHandler(var ApplyDialog: TestPage "Apply Deletion Profile")
    begin
        DialogStep += 1;
        ApplyDialog.ProfileCode.SetValue('TEST-UI');
        ApplyDialog.Description.AssertEquals('UI test');
        ApplyDialog.TableCount.AssertEquals(1);
        if DialogStep = 1 then begin
            ApplyDialog.Cancel().Invoke();
            exit;
        end;
        if DialogStep = 2 then
            ApplyDialog.ApplyMode.SetValue('Add to Selection');
        ApplyDialog.OK().Invoke();
    end;

    [Test]
    procedure GeneratedProfilesMatchSuggestionsWithoutApplyingThem()
    var
        Profile: Record "Deletion Profile";
        Line: Record "Deletion Profile Line";
        Metadata: Record "Table Metadata";
        Source: Enum "Deletion Profile Source";
        TableIDs: List of [Integer];
        TableID: Integer;
        Ordinal: Integer;
        BeforeCount: Integer;
    begin
        BeforeCount := SelectedCount();
        foreach Ordinal in Source.Ordinals() do begin
            Source := Enum::"Deletion Profile Source".FromInteger(Ordinal);
            if Ordinal = 0 then
                continue;
            Profiles.Generate('TEST-GEN', 'Test', Source);
            Deletion.GetSuggestions(Source, TableIDs);
            Assert.IsTrue(TableIDs.Count() > 0, 'Empty category.');
            foreach TableID in TableIDs do
                if Metadata.Get(TableID) then
                    Assert.AreEqual(Metadata.TableType = Metadata.TableType::Normal, Line.Get('TEST-GEN', TableID), 'Unexpected suggestion.');
            Assert.IsTrue(Profile.Get('TEST-GEN'), 'Expected Profile record.');
            Profile.Delete(true);
            Line.SetRange("Profile Code", 'TEST-GEN');
            Assert.IsTrue(Line.IsEmpty(), 'Orphan lines.');
        end;
        Assert.AreEqual(BeforeCount, SelectedCount(), 'Generator modified the selection.');
    end;

    [Test]
    procedure DefaultProfilesPreserveExistingChanges()
    var
        Profile: Record "Deletion Profile";
        OriginalDescription: Text[100];
    begin
        Profiles.CreateDefaults();
        Assert.IsTrue(Profile.Get('SALES'), 'Expected Profile record.');
        OriginalDescription := Profile.Description;
        Profile.Validate(Description, 'Do not overwrite');
        Profile.Modify(true);
        Profiles.CreateDefaults();
        Assert.IsTrue(Profile.Get('SALES'), 'Expected Profile record.');
        Assert.AreEqual('Do not overwrite', Profile.Description, 'Custom changes lost.');
        Profile.Validate(Description, OriginalDescription);
        Profile.Modify(true);
        Assert.IsTrue(Profile.Get('GO-LIVE'), 'Missing combined default.');
        Assert.IsTrue(Profile.Get('FINANCE'), 'Missing finance default.');
        Assert.IsTrue(Profile.Get('INVENTORY'), 'Missing inventory default.');
        Assert.IsTrue(Profile.Get('PURCHASE'), 'Missing purchase default.');
    end;

    [Test]
    procedure SaveCopyUpdateAndApplyOnlyChangeMarks()
    var
        Buffer: Record "Test Buffer";
        Selection: Record "Record Deletion";
    begin
        PrepareSelection();
        Buffer."No." := 'PROFILE-SAFETY';
        Buffer.Insert(true);
        Profiles.SaveSelection('TEST-A', 'Test', false);
        Profiles.CopyProfile('TEST-A', 'TEST-B', 'Copy');
        Deletion.ClearRecordsToDelete();
        Deletion.SetSuggestedTable(Database::"Test PK Target");
        Profiles.SaveSelection('TEST-A', '', true);
        Profiles.ApplyProfile('TEST-B', false);
        Assert.AreEqual(2, SelectedCount(), 'Add must retain existing marks.');
        Profiles.ApplyProfile('TEST-A', true);
        Assert.AreEqual(1, SelectedCount(), 'Replace must clear prior marks.');
        Assert.IsTrue(Selection.Get(Database::"Test PK Target"), 'Expected Selection record.');
        Assert.IsTrue(Selection."Delete Records", 'Updated profile not applied.');
        Assert.IsTrue(Buffer.Get('PROFILE-SAFETY'), 'Profile application deleted data.');
        Buffer.Delete(true);
        CleanupFixture('TEST-A');
        CleanupFixture('TEST-B');
    end;

    [Test]
    procedure InvalidProfileDoesNotClearSelection()
    var
        Line: Record "Deletion Profile Line";
    begin
        PrepareSelection();
        Profiles.SaveSelection('TEST-BAD', '', false);
        Assert.IsTrue(Line.Get('TEST-BAD', Database::"Test Buffer"), 'Expected Line record.');
        Line."App ID" := CreateGuid();
        Line.Modify(true);
        Assert.IsFalse(TryReplace('TEST-BAD'), 'Expected profile validation to fail.');
        Assert.ExpectedError('belongs to a different object');
        Assert.AreEqual(1, SelectedCount(), 'Invalid profile changed selection.');
        CleanupFixture('TEST-BAD');
    end;

    [Test]
    procedure EmptySelectionAndProtectedTablesAreRejected()
    var
        Line: Record "Deletion Profile Line";
    begin
        GuardSelection();
        asserterror Profiles.SaveSelection('TEST-EMPTY', '', false);
        Assert.ExpectedError('Select at least one table');
        Assert.IsTrue(Deletion.IsTableProtected(Database::"Deletion Profile"), 'Header not protected.');
        Assert.IsTrue(Deletion.IsTableProtected(Database::"Deletion Profile Line"), 'Lines not protected.');
        asserterror Line.Validate("Table ID", Database::"Deletion Profile");
        Assert.ExpectedError('protected');
    end;

    [Test]
    procedure ProfileJsonRoundTripAndDuplicateCode()
    var
        Profile: Record "Deletion Profile";
        Data: JsonObject;
        TableIDs: List of [Integer];
    begin
        PrepareSelection();
        Profiles.SaveSelection('TEST-JSON', 'Original', false);
        Assert.IsTrue(Profile.Get('TEST-JSON'), 'Expected Profile record.');
        Data := Transfer.Serialize(Profile);
        Profile.Delete(true);
        Transfer.ImportProfile(Data);
        Profiles.ValidateProfile('TEST-JSON', TableIDs);
        Assert.AreEqual(Database::"Test Buffer", TableIDs.Get(1), 'Wrong ID.');
        asserterror Transfer.ImportProfile(Data);
        Assert.ExpectedError('already exists');
    end;

    [Test]
    procedure RejectUnknownVersionAndDuplicateLines()
    var
        Profile: Record "Deletion Profile";
        Data: JsonObject;
        Tables: JsonArray;
        Item: JsonToken;
    begin
        PrepareSelection();
        Profiles.SaveSelection('TEST-JSON', 'Original', false);
        Assert.IsTrue(Profile.Get('TEST-JSON'), 'Expected Profile record.');
        Data := Transfer.Serialize(Profile);
        Data.Replace('code', 'TEST-IMPORT');
        Data.Replace('formatVersion', 2);
        asserterror Transfer.ImportProfile(Data);
        Assert.ExpectedError('Invalid deletion profile');
        Data.Replace('formatVersion', 1);
        Tables := Data.GetArray('tables');
        Tables.Get(0, Item);
        Tables.Add(Item);
        asserterror Transfer.ImportProfile(Data);
        Assert.ExpectedError('Invalid deletion profile');
        Assert.IsFalse(Profile.Get('TEST-IMPORT'), 'Partial import.');
    end;

    [Test]
    procedure ImportMissingTableKeepsLineButBlocksApply()
    var
        Line: Record "Deletion Profile Line";
        Data: JsonObject;
        Tables: JsonArray;
        Item: JsonObject;
    begin
        PrepareSelection();
        Data.Add('formatVersion', 1);
        Data.Add('code', 'TEST-MISSING');
        Data.Add('description', 'Test');
        Item.Add('tableId', 1999999999);
        Item.Add('tableName', 'Uninstalled Table');
        Item.Add('appId', Format(CreateGuid(), 0, 4));
        Tables.Add(Item);
        Data.Add('tables', Tables);
        Transfer.ImportProfile(Data);
        Assert.IsTrue(Line.Get('TEST-MISSING', 1999999999), 'Missing table should remain visible.');
        Assert.IsFalse(Line.IsAvailable(), 'Missing table should be unavailable.');
        Assert.IsFalse(TryReplace('TEST-MISSING'), 'Expected profile validation to fail.');
        Assert.ExpectedError('missing');
        Assert.AreEqual(1, SelectedCount(), 'Missing table changed marks.');
        CleanupFixture('TEST-MISSING');
    end;

    [Test]
    procedure ImportRefusesProtectedTableAndMismatchedOwner()
    var
        Data: JsonObject;
        Item: JsonObject;
        Tables: JsonArray;
    begin
        Data.Add('formatVersion', 1);
        Data.Add('code', 'TEST-OWNER');
        Data.Add('description', 'Test');
        Item.Add('tableId', Database::"Deletion Profile Line");
        Item.Add('tableName', 'Test Buffer');
        Item.Add('appId', Format(CreateGuid(), 0, 4));
        Tables.Add(Item);
        Data.Add('tables', Tables);
        asserterror Transfer.ImportProfile(Data);
        Assert.ExpectedError('Protected table');
        Item.Replace('tableId', Database::"Test Buffer");
        asserterror Transfer.ImportProfile(Data);
        Assert.ExpectedError('belongs to a different object');
    end;

    [Test]
    procedure MissingCompanyEntryBlocksReplace()
    var
        Selection: Record "Record Deletion";
    begin
        PrepareSelection();
        Profiles.SaveSelection('TEST-ENTRY', '', false);
        Assert.IsTrue(Selection.Get(Database::"Test Buffer"), 'Missing test selection.');
        Selection.Delete(true);
        Deletion.SetSuggestedTable(Database::"Test PK Target");
        Assert.IsFalse(TryReplace('TEST-ENTRY'), 'Expected profile validation to fail.');
        Assert.ExpectedError('Insert/Update Tables');
        Assert.AreEqual(1, SelectedCount(), 'Existing marks lost.');
        Selection."Delete Records" := false;
        Selection.Insert(true, true);
        CleanupFixture('TEST-ENTRY');
    end;

    // AssertError would also roll back this test's uncommitted initial selection.
    // These invalid inputs must fail during validation, before any write.
    [TryFunction]
    local procedure TryReplace(ProfileCode: Code[20])
    begin
        Profiles.ApplyProfile(ProfileCode, true);
    end;

    local procedure CleanupFixture(ProfileCode: Code[20])
    var
        Profile: Record "Deletion Profile";
        Selection: Record "Record Deletion";
        TableID: Integer;
    begin
        if Profile.Get(ProfileCode) then
            Profile.Delete(true);
        Selection.SetFilter("Table ID", '%1|%2', Database::"Test Buffer", Database::"Test PK Target");
        Selection.ModifyAll("Delete Records", false, true);
        foreach TableID in CreatedEntries do
            if Selection.Get(TableID) then
                Selection.Delete(true);
        Clear(CreatedEntries);
    end;

    local procedure GuardSelection()
    begin
        Assert.AreEqual(0, SelectedCount(), 'Use a demo company without existing selections.');
    end;

    local procedure SelectedCount(): Integer
    var
        Selection: Record "Record Deletion";
    begin
        Selection.SetRange("Delete Records", true);
        exit(Selection.Count());
    end;

    local procedure PrepareSelection()
    var
        Selection: Record "Record Deletion";
        TableIDs: List of [Integer];
        TableID: Integer;
    begin
        GuardSelection();
        Clear(CreatedEntries);
        TableIDs.Add(Database::"Test Buffer");
        TableIDs.Add(Database::"Test PK Target");
        foreach TableID in TableIDs do
            if not Selection.Get(TableID) then begin
                Selection.Init();
                Selection.Validate("Table ID", TableID);
                Selection.Insert(true);
                CreatedEntries.Add(TableID);
            end;
        Deletion.SetSuggestedTable(Database::"Test Buffer");
    end;
}
