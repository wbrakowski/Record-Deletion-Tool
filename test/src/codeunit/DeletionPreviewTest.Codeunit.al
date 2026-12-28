namespace RecordDeletionTool.Test;

using Microsoft.Foundation.Company;
using RecordDeletionTool;
using System.Globalization;
using System.TestLibraries.Utilities;

codeunit 60011 "Deletion Preview Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        TempBuffer: Record "Deletion Preview Buffer" temporary;
        Preview: Codeunit "Deletion Preview Mgt.";
        Assert: Codeunit "Library Assert";
        MarkedTables: List of [Integer];
        CreatedTables: List of [Integer];
        Total: BigInteger;
        EmptyCount: Integer;
        BlockedCount: Integer;
        AcceptSource: Boolean;

    [Test]
    procedure CountsOnlyMarkedTablesWithoutSideEffects()
    var
        Data: Record "Test Buffer";
        Selection: Record "Record Deletion";
        Backup: Record "Table Backup";
        Log: Record "Record Deletion Log";
        BeforeBackups: Integer;
        BeforeLogs: Integer;
    begin
        GuardSelection();
        Data."No." := 'PREVIEW';
        Data.Insert(true);
        MarkTable(Database::"Test Buffer");
        BeforeBackups := Backup.Count();
        BeforeLogs := Log.Count();

        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);

        Assert.AreEqual(1, TempBuffer.Count(), 'Only marked tables belong in the preview.');
        Assert.IsTrue(TempBuffer.Get(Database::"Test Buffer"), 'Expected the table to exist.');
        Assert.IsFalse(TempBuffer.Blocked, 'The test table is readable.');
        Assert.AreEqual(Data.Count(), TempBuffer."Record Count", 'Unexpected row count.');
        Assert.AreEqual(Format(Data.Count()), Format(Total), 'Unexpected total.');
        Assert.IsTrue(Selection.Get(Database::"Test Buffer"), 'Expected the table to exist.');
        Assert.IsTrue(Selection."Delete Records", 'The selection must not change.');
        Assert.IsTrue(Data.Get('PREVIEW'), 'The preview must not delete data.');
        Assert.AreEqual(BeforeBackups, Backup.Count(), 'Unexpected backup.');
        Assert.AreEqual(BeforeLogs, Log.Count(), 'Unexpected log.');
        Data.Delete(true);
        RestoreSelection();
    end;

    [Test]
    procedure RefreshReplacesFilteredRowsAndResetsTotals()
    var
        Data: Record "Test Buffer";
    begin
        GuardSelection();
        Assert.IsTrue(Data.IsEmpty(), 'Use an empty test buffer.');
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Assert.IsTrue(TempBuffer.IsEmpty(), 'No selection should produce no rows.');
        MarkTable(Database::"Test Buffer");
        MarkTable(Database::"Record Deletion Log");
        MarkTable(-1);
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Assert.AreEqual(1, EmptyCount, 'Unknown counts are not empty tables.');
        Assert.AreEqual(2, BlockedCount, 'Missing and protected tables must be blocked.');
        TempBuffer.SetRange(Blocked, true);
        Assert.AreEqual(2, TempBuffer.Count(), 'Issue filter should hide empty tables.');

        Data."No." := 'REFRESH';
        Data.Insert(true);
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Assert.AreEqual(3, TempBuffer.Count(), 'Refresh must rebuild the full selection.');
        Assert.AreEqual(0, EmptyCount, 'Stale empty count.');
        Assert.AreEqual(2, BlockedCount, 'Stale issue count.');
        Assert.AreEqual('1', Format(Total), 'Only readable records count.');
        Data.Delete(true);
        RestoreSelection();
    end;

    [Test]
    [HandlerFunctions('PreviewHandler')]
    procedure MainActionOpensReadOnlyPreview()
    var
        Main: TestPage "Record Deletion";
    begin
        GuardSelection();
        MarkTable(Database::"Test Buffer");
        MarkTable(Database::"Record Deletion");
        Main.OpenEdit();
        Main.PreviewDeletion.Invoke();
        Main.Close();
        RestoreSelection();
    end;

    [ModalPageHandler]
    procedure PreviewHandler(var PreviewPage: TestPage "Deletion Preview")
    begin
        PreviewPage.SelectedTables.AssertEquals(2);
        PreviewPage.BlockedCount.AssertEquals(1);
        PreviewPage.ShowIssues.Invoke();
        Assert.IsTrue(PreviewPage.First(), 'Expected one issue.');
        PreviewPage."Table ID".AssertEquals(Database::"Record Deletion");
        Assert.IsFalse(PreviewPage.ViewRecords.Enabled(), 'Protected records cannot be opened.');
        Assert.IsFalse(PreviewPage.Next(), 'Only one issue expected.');
        PreviewPage.RefreshPreview.Invoke();
        PreviewPage.SelectedTables.AssertEquals(2);
        PreviewPage.ShowIssues.Invoke();
        Assert.IsTrue(PreviewPage.Last(), 'Expected a readable table.');
        PreviewPage."Table ID".AssertEquals(Database::"Test Buffer");
        Assert.IsTrue(PreviewPage.ViewRecords.Enabled(), 'Expected drilldown.');
    end;

    [Test]
    procedure DetectSharedTablesAndUnsupportedFields()
    begin
        GuardSelection();
        MarkTable(Database::"Allowed Language");
        MarkTable(Database::"Company Information");

        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);

        Assert.IsTrue(TempBuffer.Get(Database::"Allowed Language"), 'Shared table missing.');
        Assert.IsTrue(TempBuffer."All Companies" and TempBuffer.Warning, 'Expected a shared data warning.');
        Assert.IsTrue(TempBuffer.Get(Database::"Company Information"), 'Company table missing.');
        Assert.IsFalse(TempBuffer."All Companies", 'Company information is company-specific.');
        Assert.AreEqual('Unsupported fields skipped', TempBuffer.Coverage, 'The picture cannot be backed up.');
        RestoreSelection();
    end;

    [Test]
    procedure RefreshShowsLatestFilteredBackup()
    var
        OlderBackup: Record "Table Backup";
        Backup: Record "Table Backup";
    begin
        GuardSelection();
        MarkTable(Database::"Test Buffer");
        Backup.SetRange("Table ID", Database::"Test Buffer");
        Assert.IsTrue(Backup.IsEmpty(), 'Use a test buffer without backups.');
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Assert.IsTrue(TempBuffer.Get(Database::"Test Buffer"), 'Missing preview.');
        Assert.AreEqual('No backup', TempBuffer."Backup Status", 'Missing backup expected.');
        Assert.AreEqual('Direct', TempBuffer."Delete Access", 'Expected direct delete permission.');

        Backup.Init();
        Backup."Table ID" := Database::"Test Buffer";
        Backup.Insert(true);
        OlderBackup := Backup;
        OlderBackup."Backup Date Time" := Backup."Backup Date Time" - 60000;
        OlderBackup.Modify(false);
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Assert.IsTrue(TempBuffer.Get(Database::"Test Buffer"), 'Missing preview.');
        Assert.AreEqual('Unfiltered backup', TempBuffer."Backup Status", 'Check backup type.');
        Assert.AreEqual(OlderBackup."Backup Date Time", TempBuffer."Last Backup", 'Expected the only backup.');
        Backup."Entry No." := 0;
        Backup."Filter View" := 'WHERE';
        Backup.Insert(true);
        Assert.IsTrue(Backup."Backup Date Time" > OlderBackup."Backup Date Time", 'Expected distinct timestamps.');
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Assert.IsTrue(TempBuffer.Get(Database::"Test Buffer"), 'Missing preview.');
        Assert.AreEqual(Backup."Backup Date Time", TempBuffer."Last Backup", 'Check backup date.');
        Assert.AreEqual('Filtered backup', TempBuffer."Backup Status", 'Expected filtered backup.');
        Assert.IsTrue(TempBuffer.Warning, 'A partial backup needs review.');
        Backup.Delete(false);
        OlderBackup.Delete(false);
        RestoreSelection();
    end;

    [Test]
    procedure DirectDependenciesRespectSelectionAndRefresh()
    var
        TempDetails: Record "Deletion Dependency Buffer" temporary;
        Data: Record "Test Buffer";
        Dependencies: Codeunit "Deletion Dependency Mgt.";
    begin
        TempBuffer.Reset();
        TempBuffer.DeleteAll(false);
        TempBuffer.Init();
        TempBuffer."Table ID" := Database::"Test PK Target";
        TempBuffer.Insert(false);
        Assert.IsTrue(Data.IsEmpty(), 'Use an empty test buffer.');
        Dependencies.Analyze(TempBuffer, TempDetails);
        Assert.IsTrue(TempDetails.Get(Database::"Test PK Target", Database::"Test Buffer", 16), 'Missing inbound field.');
        Assert.IsFalse(TempDetails.Attention, 'An empty source has no visible rows.');
        Assert.AreEqual(1, TempDetails.Count(), 'Unexpected inbound fields.');

        Data."No." := 'DEPENDENCY';
        Data.Insert(true);
        Dependencies.Analyze(TempBuffer, TempDetails);
        Assert.IsTrue(TempBuffer.Get(Database::"Test PK Target"), 'Missing target.');
        Assert.AreEqual(1, TempBuffer."Dependency Count", 'Refresh should not duplicate fields.');
        Assert.IsTrue(TempBuffer."Review Dependencies", 'Nonempty unmarked sources need review.');

        TempBuffer.Init();
        TempBuffer."Table ID" := Database::"Test Buffer";
        TempBuffer.Insert(false);
        TempBuffer.SetRange("Table ID", Database::"Test PK Target");
        Dependencies.Analyze(TempBuffer, TempDetails);
        Assert.AreEqual(1, TempBuffer.Count(), 'The input view must be preserved.');
        Assert.IsTrue(TempDetails.Get(Database::"Test PK Target", Database::"Test Buffer", 16), 'Missing selected source.');
        Assert.IsFalse(TempDetails.Attention, 'Marked source outside the filter should be recognized.');
        Assert.IsTrue(TempBuffer.Get(Database::"Test PK Target"), 'Missing target after refresh.');
        Assert.IsFalse(TempBuffer."Review Dependencies", 'Refresh should clear old warnings.');
        TempBuffer."All Companies" := true;
        TempBuffer.Modify(false);
        Dependencies.Analyze(TempBuffer, TempDetails);
        Assert.IsTrue(TempDetails.Get(Database::"Test PK Target", Database::"Test Buffer", 16), 'Missing shared target.');
        Assert.IsTrue(TempDetails.Attention, 'Shared targets require cross-company review.');
        Assert.IsTrue(TempDetails.Status.Contains(Format(Enum::"Dependency State"::Selected)), 'Shared scope must preserve the selected state.');
        Data.Delete(true);
        TempBuffer.Reset();
        TempBuffer.DeleteAll(false);
        Dependencies.Analyze(TempBuffer, TempDetails);
        Assert.IsTrue(TempDetails.IsEmpty(), 'No selection must clear stale details.');
    end;

    [Test]
    [HandlerFunctions('DependenciesHandler')]
    procedure AnalyzeAndOpenDirectDependencies()
    var
        PreviewPage: TestPage "Deletion Preview";
    begin
        GuardSelection();
        MarkTable(Database::"Test PK Target");
        PreviewPage.OpenView();
        Assert.IsFalse(PreviewPage.ViewDependencies.Enabled(), 'Run the analysis first.');
        PreviewPage.AnalyzeDependencies.Invoke();
        PreviewPage."Dependency Count".AssertEquals(1);
        PreviewPage.RefreshPreview.Invoke();
        PreviewPage."Dependency Count".AssertEquals(1);
        PreviewPage.ViewDependencies.Invoke();
        PreviewPage.Close();
        RestoreSelection();
    end;

    [ModalPageHandler]
    procedure DependenciesHandler(var Details: TestPage "Deletion Dependencies")
    begin
        Assert.IsTrue(Details.First(), 'Dependency list is empty.');
        Details."Source ID".AssertEquals(Database::"Test Buffer");
        Details."Source Field".AssertEquals('Related Special PK No.');
        Assert.IsFalse(Details.Next(), 'Unexpected additional field.');
    end;

    [Test]
    procedure SelfReferencesAndBlockedSourcesRemainVisible()
    var
        TempDetails: Record "Deletion Dependency Buffer" temporary;
        Dependencies: Codeunit "Deletion Dependency Mgt.";
    begin
        TempBuffer.Reset();
        TempBuffer.DeleteAll(false);
        TempBuffer.Init();
        TempBuffer."Table ID" := Database::"Test Buffer";
        TempBuffer.Blocked := true;
        TempBuffer.Insert(false);
        TempBuffer.Init();
        TempBuffer."Table ID" := Database::"Test PK Target";
        TempBuffer.Insert(false);

        Dependencies.Analyze(TempBuffer, TempDetails);
        Assert.IsTrue(TempDetails.Get(Database::"Test PK Target", Database::"Test Buffer", 16), 'Missing reference from a blocked table.');
        Assert.IsTrue(TempDetails.Attention, 'A blocked source cannot be treated as covered.');
        TempDetails.SetRange("Target ID", Database::"Test Buffer");
        TempDetails.SetRange("Source ID", Database::"Test Buffer");
        Assert.AreEqual(3, TempDetails.Count(), 'Expected explicit, implicit and GUID self-references.');
    end;

    [Test]
    procedure MatchesExcludeBlanksAndExistingOrphans()
    var
        TempDetails: Record "Deletion Dependency Buffer" temporary;
        TempMatches: Record "Dependency Match" temporary;
        Data: Record "Test Buffer";
        Target: Record "Test PK Target";
        Dependencies: Codeunit "Deletion Dependency Mgt.";
    begin
        GuardSelection();
        Assert.IsTrue(Data.IsEmpty() and Target.IsEmpty(), 'Use empty test tables.');
        MarkTable(Database::"Test PK Target");
        Target."Code & No. (Key)" := '0';
        Target.Insert(true);
        Data."No." := 'MATCH';
        Data."Related Special PK No." := Target."Code & No. (Key)";
        Data.Insert(true);
        Data."No." := 'ORPHAN';
        Data."Related Special PK No." := 'MISSING';
        Data.Insert(true);
        Data."No." := 'BLANK';
        Data."Related Special PK No." := '';
        Data.Insert(true);
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Dependencies.Analyze(TempBuffer, TempDetails);
        Assert.IsTrue(TempDetails.Get(Database::"Test PK Target", Database::"Test Buffer", 16), 'Missing field.');

        Dependencies.FindMatches(TempDetails, TempMatches);
        Assert.AreEqual(1, TempMatches.Count(), 'Only a live reference should be reported.');
        Assert.IsTrue(Data.Get('MATCH') and TempMatches.FindFirst(), 'Expected a matching record.');
        Assert.AreEqual(Data.RecordId(), TempMatches."Source Record", 'Unexpected source.');
        Target.Delete(true);
        Dependencies.FindMatches(TempDetails, TempMatches);
        Assert.IsTrue(TempMatches.IsEmpty(), 'Old results must be cleared.');
        Data.DeleteAll(false);
        RestoreSelection();
    end;

    [Test]
    [HandlerFunctions('ConfirmSource')]
    procedure AddSourceRequiresConfirmationAndRevalidatesTarget()
    var
        TempDetails: Record "Deletion Dependency Buffer" temporary;
        Selection: Record "Record Deletion";
        Dependencies: Codeunit "Deletion Dependency Mgt.";
    begin
        GuardSelection();
        MarkTable(Database::"Test PK Target");
        MarkTable(Database::"Test Buffer");
        Assert.IsTrue(Selection.Get(Database::"Test Buffer"), 'Missing source.');
        Selection."Delete Records" := false;
        Selection.Modify(false);
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Dependencies.Analyze(TempBuffer, TempDetails);
        Assert.IsTrue(TempDetails.Get(Database::"Test PK Target", Database::"Test Buffer", 16), 'Missing field.');
        AcceptSource := false;
        Assert.IsFalse(Dependencies.AddSource(TempDetails), 'Cancel should preserve the selection.');
        Assert.IsTrue(Selection.Get(Database::"Test Buffer") and not Selection."Delete Records", 'Cancellation changed a mark.');
        AcceptSource := true;
        Assert.IsTrue(Dependencies.AddSource(TempDetails), 'Expected a new mark.');
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Dependencies.Analyze(TempBuffer, TempDetails);
        Assert.IsTrue(TempDetails.Get(Database::"Test PK Target", Database::"Test Buffer", 16), 'Missing selected field.');
        Assert.IsFalse(TempDetails.Attention, 'The referencing table is selected.');
        RestoreSelection();
        asserterror Dependencies.AddSource(TempDetails);
        Assert.ExpectedError('Refresh the preview');
    end;

    [ConfirmHandler]
    procedure ConfirmSource(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.IsTrue(Question.Contains('ALL records'), 'Warn about the full table.');
        Reply := AcceptSource;
    end;

    [Test]
    [HandlerFunctions('SelectDependencyHandler,MatchesHandler,ConfirmSource')]
    procedure MarkFromDetailsRefreshesPreview()
    var
        Selection: Record "Record Deletion";
        PreviewPage: TestPage "Deletion Preview";
    begin
        GuardSelection();
        MarkTable(Database::"Test PK Target");
        MarkTable(Database::"Test Buffer");
        Assert.IsTrue(Selection.Get(Database::"Test Buffer"), 'Missing source.');
        Selection."Delete Records" := false;
        Selection.Modify(false);
        AcceptSource := true;
        PreviewPage.OpenView();
        PreviewPage.AnalyzeDependencies.Invoke();
        PreviewPage.SelectedTables.AssertEquals(1);
        PreviewPage.ViewDependencies.Invoke();
        PreviewPage.SelectedTables.AssertEquals(2);
        PreviewPage.Close();
        RestoreSelection();
    end;

    [ModalPageHandler]
    procedure SelectDependencyHandler(var Details: TestPage "Deletion Dependencies")
    begin
        Assert.IsTrue(Details.First(), 'Missing referencing table.');
        Details.CheckReferences.Invoke();
        Details.AddSourceTable.Invoke();
    end;

    [ModalPageHandler]
    procedure MatchesHandler(var Matches: TestPage "Dependency Matches")
    begin
        Assert.IsFalse(Matches.First(), 'Unexpected reference in empty test tables.');
    end;

    [Test]
    [HandlerFunctions('ConfirmSource')]
    procedure AddDistinctSelectedSourcesOnce()
    var
        TempDetails: Record "Deletion Dependency Buffer" temporary;
        Selection: Record "Record Deletion";
        Dependencies: Codeunit "Deletion Dependency Mgt.";
    begin
        GuardSelection();
        MarkTable(18);
        PrepareUnmarkedSource(21);
        PrepareUnmarkedSource(36);
        PrepareUnmarkedSource(37);
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Dependencies.Analyze(TempBuffer, TempDetails);
        TempDetails.SetRange("Target ID", 18);
        TempDetails.SetFilter("Source ID", '21|36');
        Assert.IsTrue(TempDetails.Count() > 2, 'Expected multiple references from a single table.');
        AcceptSource := false;
        Assert.IsFalse(Dependencies.AddSources(TempDetails), 'Cancel should preserve both source marks.');
        Assert.IsTrue(Selection.Get(21) and not Selection."Delete Records", 'Cancellation changed a mark.');
        Assert.IsTrue(Selection.Get(36) and not Selection."Delete Records", 'Cancellation changed a mark.');
        AcceptSource := true;
        Assert.IsTrue(Dependencies.AddSources(TempDetails), 'Both source tables should be added.');
        Assert.IsTrue(Selection.Get(21) and Selection."Delete Records", 'First source was skipped.');
        Assert.IsTrue(Selection.Get(36) and Selection."Delete Records", 'Second source was skipped.');
        Assert.IsTrue(Selection.Get(37) and not Selection."Delete Records", 'Unselected source changed.');
        RestoreSelection();
    end;

    [Test]
    [HandlerFunctions('ConfirmMixedSources')]
    procedure MixedSourcesExcludeProtectedTables()
    var
        TempDetails: Record "Deletion Dependency Buffer" temporary;
        Selection: Record "Record Deletion";
        Dependencies: Codeunit "Deletion Dependency Mgt.";
    begin
        GuardSelection();
        MarkTable(18);
        PrepareUnmarkedSource(21);
        PrepareUnmarkedSource(Database::"Record Deletion");
        Preview.Build(TempBuffer, Total, EmptyCount, BlockedCount);
        Dependencies.Analyze(TempBuffer, TempDetails);
        TempDetails.Init();
        TempDetails."Target ID" := 18;
        TempDetails."Source ID" := Database::"Record Deletion";
        TempDetails."Field No." := 1;
        TempDetails."Source Table" := 'Protected fixture';
        TempDetails.Insert(false);
        TempDetails.SetRange("Target ID", 18);
        TempDetails.SetFilter("Source ID", '%1|%2', 21, Database::"Record Deletion");
        AcceptSource := false;
        Assert.IsFalse(Dependencies.AddSources(TempDetails), 'Cancel should preserve the marks.');
        Assert.IsTrue(Selection.Get(21) and not Selection."Delete Records", 'Cancellation added the eligible table.');
        AcceptSource := true;
        Assert.IsTrue(Dependencies.AddSources(TempDetails), 'Expected only the eligible source.');
        Assert.IsTrue(Selection.Get(21) and Selection."Delete Records", 'Eligible table missing.');
        Assert.IsTrue(Selection.Get(Database::"Record Deletion") and not Selection."Delete Records", 'Protected table marked.');
        RestoreSelection();
    end;

    [ConfirmHandler]
    procedure ConfirmMixedSources(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.IsTrue(Question.Contains('Add 1 entire') and Question.Contains('Not added:') and Question.Contains('Protected fixture') and Question.Contains('is protected'), 'Missing eligible count or reason.');
        Reply := AcceptSource;
    end;

    [Test]
    procedure ConditionalFieldExplainsWhyRowsCannotBeChecked()
    var
        TempDetails: Record "Deletion Dependency Buffer" temporary;
        TempMatches: Record "Dependency Match" temporary;
        Dependencies: Codeunit "Deletion Dependency Mgt.";
        Issue: Text;
    begin
        GuardSelection();
        MarkTable(27);
        TempDetails."Target ID" := 27;
        TempDetails."Source ID" := 37;
        TempDetails."Field No." := 6;
        TempMatches."Line No." := 1;
        TempMatches.Insert(false);
        Issue := Dependencies.FindMatches(TempDetails, TempMatches);
        Assert.IsTrue(Issue.Contains('depending on other fields'), 'Sales Line No. depends on Type.');
        Assert.IsTrue(TempMatches.IsEmpty(), 'Stale matches must not be shown.');
        RestoreSelection();
    end;


    local procedure PrepareUnmarkedSource(TableID: Integer)
    var
        Selection: Record "Record Deletion";
    begin
        MarkTable(TableID);
        Assert.IsTrue(Selection.Get(TableID), 'Missing fixture.');
        Selection."Delete Records" := false;
        Selection.Modify(false);
    end;


    [Test]
    [HandlerFunctions('VisibleRowsHandler')]
    procedure AffectedRowsDisplayDistinctKeysAndReferences()
    var
        TempDetails: Record "Deletion Dependency Buffer" temporary;
        TempMatches: Record "Dependency Match" temporary;
        Data: Record "Test Buffer";
        Target: Record "Test PK Target";
        Dependencies: Codeunit "Deletion Dependency Mgt.";
        Results: Page "Dependency Matches";
    begin
        GuardSelection();
        Assert.IsTrue(Data.IsEmpty() and Target.IsEmpty(), 'Use empty test tables.');
        MarkTable(Database::"Test PK Target");
        Target."Code & No. (Key)" := 'C100';
        Target.Insert(true);
        Data."Related Special PK No." := Target."Code & No. (Key)";
        Data."No." := 'ORDER-01';
        Data.Insert(true);
        Data."No." := 'ORDER-02';
        Data.Insert(true);
        TempDetails."Target ID" := Database::"Test PK Target";
        TempDetails."Source ID" := Database::"Test Buffer";
        TempDetails."Field No." := 16;
        Assert.AreEqual('', Dependencies.FindMatches(TempDetails, TempMatches), 'Expected a direct relation.');
        Results.SetMatches(TempMatches, 'Test');
        Results.RunModal();
        Data.DeleteAll(false);
        Target.Delete(true);
        RestoreSelection();
    end;

    [ModalPageHandler]
    procedure VisibleRowsHandler(var Matches: TestPage "Dependency Matches")
    begin
        Assert.IsTrue(Matches.First(), 'Missing first row.');
        Assert.IsTrue(Matches."Record Key".Value().Contains('ORDER-01'), 'Missing first record key.');
        Matches."Reference Value".AssertEquals('C100');
        Assert.IsTrue(Matches.Next(), 'Missing second row.');
        Assert.IsTrue(Matches."Record Key".Value().Contains('ORDER-02'), 'Missing second record key.');
        Matches."Reference Value".AssertEquals('C100');
        Assert.IsFalse(Matches.Next(), 'Unexpected extra row.');
    end;


    local procedure RestoreSelection()
    var
        Selection: Record "Record Deletion";
        TableID: Integer;
    begin
        foreach TableID in MarkedTables do begin
            Assert.IsTrue(Selection.Get(TableID), 'Expected the table to exist.');
            if CreatedTables.Contains(TableID) then
                Selection.Delete(true)
            else begin
                Selection."Delete Records" := false;
                Selection.Modify(true);
            end;
        end;
        Clear(MarkedTables);
        Clear(CreatedTables);
    end;

    local procedure GuardSelection()
    var
        Selection: Record "Record Deletion";
    begin
        Selection.SetRange("Delete Records", true);
        Assert.IsTrue(Selection.IsEmpty(), 'Use a demo company without existing selections.');
    end;

    local procedure MarkTable(TableID: Integer)
    var
        Selection: Record "Record Deletion";
    begin
        if not Selection.Get(TableID) then begin
            Selection.Init();
            Selection."Table ID" := TableID;
            Selection.Insert(true);
            CreatedTables.Add(TableID);
        end;
        MarkedTables.Add(TableID);
        Selection."Delete Records" := true;
        Selection.Modify(true);
    end;
}
