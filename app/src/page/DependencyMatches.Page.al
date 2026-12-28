namespace RecordDeletionTool;

page 50016 "Dependency Matches"
{
    ApplicationArea = All;
    Caption = 'Affected Records';
    Editable = false;
    LinksAllowed = false;
    PageType = List;
    SourceTable = "Dependency Match";
    SourceTableTemporary = true;
    UsageCategory = None;

    layout
    {
        area(Content)
        {
            repeater(Lines)
            {
                field("Record Key"; Rec."Record Key")
                {
                    Width = 45;
                }
                field("Reference Value"; Rec."Reference Value")
                {
                    Width = 22;
                }
            }
        }
    }

    internal procedure SetMatches(var TempMatches: Record "Dependency Match" temporary; SourceField: Text)
    var
        MatchesLbl: Label '%1: %2 affected records', Comment = '%1 = field, %2 = count';
    begin
        Rec.Copy(TempMatches, true);
        CurrPage.Caption(StrSubstNo(MatchesLbl, SourceField, Rec.Count()));
    end;
}
