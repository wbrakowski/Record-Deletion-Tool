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

    var
        TitleLbl: Label 'Direct Dependencies for %1 %2', Comment = '%1 = table ID, %2 = table name';

    internal procedure SetTarget(var TempDetails: Record "Deletion Dependency Buffer" temporary; TargetID: Integer; TargetName: Text)
    begin
        Rec.Copy(TempDetails, true);
        Rec.FilterGroup(2);
        Rec.SetRange("Target ID", TargetID);
        Rec.FilterGroup(0);
        CurrPage.Caption(StrSubstNo(TitleLbl, TargetID, TargetName));
    end;

}
