namespace RecordDeletionTool;

page 50010 "Deletion Profile Lines"
{
    ApplicationArea = All;
    Caption = 'Tables';
    PageType = ListPart;
    SourceTable = "Deletion Profile Line";
    DelayedInsert = true;

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field("Table ID"; Rec."Table ID") { }
                field("Table Name"; Rec."Table Name") { }
                field(Available; Rec.IsAvailable())
                {
                    Caption = 'Available';
                    ToolTip = 'Specifies whether the original table still exists and is not protected.';
                    Editable = false;
                }
                field("App ID"; Rec."App ID") { }
            }
        }
    }
}
