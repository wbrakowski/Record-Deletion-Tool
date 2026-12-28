namespace RecordDeletionTool;

page 50013 "Deletion Preview"
{
    ApplicationArea = All;
    Caption = 'Deletion Preview';
    PageType = Worksheet;
    UsageCategory = None;
    Permissions = tabledata "Record Deletion" = r;
    SourceTable = "Deletion Preview Buffer";
    SourceTableTemporary = true;
    Editable = false;
    LinksAllowed = false;
    SaveValues = false;

    layout
    {
        area(Content)
        {
            group(Summary)
            {
                Caption = 'All marked tables, including those hidden by filters';
                field(SelectedTables; SelectedTables)
                {
                    Caption = 'Selected Tables';
                    ToolTip = 'Specifies the number of marked tables in this company.';
                }
                field(Total; Total)
                {
                    Caption = 'Visible Records';
                    ToolTip = 'Specifies the sum of readable rows, excluding blocked tables and any trigger effects.';
                }
                field(EmptyCount; EmptyCount)
                {
                    Caption = 'Empty Tables';
                    ToolTip = 'Specifies the number of tables with no visible records.';
                }
                field(BlockedCount; BlockedCount)
                {
                    Caption = 'Blocked Tables';
                    ToolTip = 'Specifies the number of protected or unreadable tables.';
                }
                field(WarningCount; WarningCount)
                {
                    Caption = 'Tables with Warnings';
                    ToolTip = 'Specifies the number of counted tables with risks to review.';
                }
                label(Notice)
                {
                    Caption = 'Counts can change. Check shared data and backups. Trigger effects and recovery are not verified.';
                }
            }
            repeater(Tables)
            {
                field("Table ID"; Rec."Table ID")
                {
                }
                field("Table Name"; Rec."Table Name")
                {
                }
                field(Records; CountText)
                {
                    Caption = 'Records';
                    ToolTip = 'Specifies the visible record count. A blank means the count is unavailable.';
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        ShowRecords();
                    end;
                }
                field("All Companies"; Rec."All Companies")
                {
                    Style = Unfavorable;
                    StyleExpr = Rec."All Companies";
                }
                field("Delete Access"; Rec."Delete Access")
                {
                }
                field("Backup Status"; Rec."Backup Status")
                {
                }
                field("Last Backup"; Rec."Last Backup")
                {
                }
                field("Coverage"; Rec."Coverage")
                {
                }
                field("Dependency Count"; Rec."Dependency Count")
                {
                    Visible = Analyzed;
                    Style = Attention;
                    StyleExpr = Rec."Review Dependencies";
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        ShowDependencies();
                    end;
                }
                field("Review Dependencies"; Rec."Review Dependencies")
                {
                    Visible = Analyzed;
                }
                field(Status; Rec.Status)
                {
                    Style = Unfavorable;
                    StyleExpr = Rec.Blocked;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(AnalyzeDependencies)
            {
                Caption = 'Analyze Dependencies';
                Image = View;
                ToolTip = 'Refreshes the selection and finds fields that may reference marked tables. Highlighted counts need review. Individual references are not validated.';

                trigger OnAction()
                begin
                    Analyzed := true;
                    LoadPreview();
                    CurrPage.Update(false);
                end;
            }
            action(ViewDependencies)
            {
                Caption = 'View Dependencies';
                Image = View;
                Enabled = Analyzed;
                ToolTip = 'Shows referencing fields and the selection status of each source table.';

                trigger OnAction()
                begin
                    ShowDependencies();
                end;
            }
            action(ViewRecords)
            {
                Caption = 'View Records';
                ToolTip = 'Opens the records of the current table.';
                Image = Table;
                Enabled = CanView;

                trigger OnAction()
                begin
                    ShowRecords();
                end;
            }
            action(RefreshPreview)
            {
                Caption = 'Refresh Preview';
                ToolTip = 'Reads the current selection and counts the records again.';
                Image = Refresh;

                trigger OnAction()
                begin
                    LoadPreview();
                    CurrPage.Update(false);
                end;
            }
            action(ShowIssues)
            {
                Caption = 'Show Blocked Tables';
                ToolTip = 'Shows only protected or unreadable tables. Choose again to show all marked tables.';
                Image = Filter;

                trigger OnAction()
                begin
                    IssuesOnly := not IssuesOnly;
                    ApplyFilter();
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            actionref(AnalyzeDependencies_Promoted; AnalyzeDependencies)
            {
            }
            actionref(ViewDependencies_Promoted; ViewDependencies)
            {
            }
            actionref(ViewRecords_Promoted; ViewRecords)
            {
            }
            actionref(RefreshPreview_Promoted; RefreshPreview)
            {
            }
            actionref(ShowIssues_Promoted; ShowIssues)
            {
            }
        }
    }

    var
        TempDetails: Record "Deletion Dependency Buffer" temporary;
        Analyzed: Boolean;
        Total: BigInteger;
        SelectedTables: Integer;
        EmptyCount: Integer;
        BlockedCount: Integer;
        WarningCount: Integer;
        CountText: Text;
        CanView: Boolean;
        IssuesOnly: Boolean;

    trigger OnOpenPage()
    begin
        LoadPreview();
    end;

    trigger OnAfterGetRecord()
    begin
        CountText := '';
        if not Rec.Blocked then
            CountText := Format(Rec."Record Count");
    end;

    trigger OnAfterGetCurrRecord()
    begin
        CanView := (Rec."Table ID" > 0) and not Rec.Blocked;
    end;

    local procedure LoadPreview()
    var
        Dependencies: Codeunit "Deletion Dependency Mgt.";
        Preview: Codeunit "Deletion Preview Mgt.";
    begin
        Preview.Build(Rec, Total, EmptyCount, BlockedCount);
        if Analyzed then
            Dependencies.Analyze(Rec, TempDetails);
        SelectedTables := Rec.Count();
        Rec.SetRange(Warning, true);
        WarningCount := Rec.Count();
        Rec.SetRange(Warning);
        ApplyFilter();
    end;

    local procedure ApplyFilter()
    begin
        Rec.SetRange(Blocked);
        if IssuesOnly then
            Rec.SetRange(Blocked, true);
        if not Rec.FindFirst() then
            Clear(CanView);
    end;

    local procedure ShowDependencies()
    var
        Details: Page "Deletion Dependencies";
    begin
        if not Analyzed or (Rec."Table ID" <= 0) then
            exit;
        Details.SetTarget(TempDetails, Rec."Table ID", Rec."Table Name");
        Details.RunModal();
        if Details.SelectionChanged() then begin
            LoadPreview();
            CurrPage.Update(false);
        end;
    end;

    local procedure ShowRecords()
    var
        Selection: Record "Record Deletion";
        Deletion: Codeunit "Record Deletion Mgt.";
    begin
        if Rec.Blocked or (Rec."Table ID" <= 0) then
            exit;
        if Selection.Get(Rec."Table ID") then
            Deletion.ViewRecords(Selection);
    end;
}
