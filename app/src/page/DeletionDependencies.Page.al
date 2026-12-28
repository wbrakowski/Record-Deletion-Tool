namespace RecordDeletionTool;

page 50014 "Deletion Dependencies"
{
    ApplicationArea = All;
    Caption = 'Direct Dependencies';
    PageType = List;
    UsageCategory = None;
    SourceTable = "Deletion Dependency Buffer";
    SourceTableTemporary = true;
    Editable = false;
    LinksAllowed = false;

    layout
    {
        area(Content)
        {
            repeater(Dependencies)
            {
                field("Source ID"; Rec."Source ID")
                {
                }
                field("Source Table"; Rec."Source Table")
                {
                }
                field("Source Field"; Rec."Source Field")
                {
                }
                field(Status; Rec.Status)
                {
                    Style = Attention;
                    StyleExpr = Rec.Attention;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(CheckReferences)
            {
                Caption = 'Show Affected Records';
                Image = View;
                ToolTip = 'Shows records that would lose their link if you deleted the marked table. Checks only the current field and visible records in this company.';

                trigger OnAction()
                var
                    TempMatches: Record "Dependency Match" temporary;
                    Matches: Page "Dependency Matches";
                    Issue: Text;
                    CannotCheckMsg: Label 'Cannot check %1 (%2), field %3 automatically.\\%4', Comment = '%1 = source table name, %2 = ID, %3 = field, %4 = reason';
                begin
                    Issue := DependenciesMgt.FindMatches(Rec, TempMatches);
                    if Issue <> '' then begin
                        Message(CannotCheckMsg, Rec."Source Table", Rec."Source ID", Rec."Source Field", Issue);
                        exit;
                    end;
                    Matches.SetMatches(TempMatches, Rec."Source Table" + ' · ' + Rec."Source Field");
                    Matches.RunModal();
                end;
            }
            action(AddSourceTable)
            {
                Caption = 'Add Selected Tables to Deletion List';
                Image = Add;
                ToolTip = 'Select one or more rows. Each source table is added once. A later deletion affects every record in those tables, including unrelated records.';

                trigger OnAction()
                var
                    TempSelected: Record "Deletion Dependency Buffer" temporary;
                begin
                    TempSelected.Copy(Rec, true);
                    CurrPage.SetSelectionFilter(TempSelected);
                    if DependenciesMgt.AddSources(TempSelected) then begin
                        Changed := true;
                        CurrPage.Close();
                    end;
                end;
            }
        }
        area(Promoted)
        {
            actionref(CheckReferences_Promoted; CheckReferences) { }
            actionref(AddSourceTable_Promoted; AddSourceTable) { }
        }
    }

    var
        DependenciesMgt: Codeunit "Deletion Dependency Mgt.";
        Changed: Boolean;
        TitleLbl: Label 'Direct Dependencies for %1 %2', Comment = '%1 = table ID, %2 = table name';

    internal procedure SelectionChanged(): Boolean
    begin
        exit(Changed);
    end;

    internal procedure SetTarget(var TempDetails: Record "Deletion Dependency Buffer" temporary; TargetID: Integer; TargetName: Text)
    begin
        Rec.Copy(TempDetails, true);
        Rec.FilterGroup(2);
        Rec.SetRange("Target ID", TargetID);
        Rec.FilterGroup(0);
        CurrPage.Caption(StrSubstNo(TitleLbl, TargetID, TargetName));
    end;

}
