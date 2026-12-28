namespace RecordDeletionTool;

page 50009 "Deletion Profile Card"
{
    ApplicationArea = All;
    Caption = 'Deletion Profile (All Companies)';
    PageType = Card;
    UsageCategory = None;
    SourceTable = "Deletion Profile";

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';
                field(Code; Rec.Code) { }
                field(Description; Rec.Description) { }
                field("No. of Tables"; Rec."No. of Tables") { }
            }
            part(Tables; "Deletion Profile Lines")
            {
                SubPageLink = "Profile Code" = field(Code);
                UpdatePropagation = Both;
            }
        }
    }
}
