namespace RecordDeletionTool;

/// <summary>
/// Card page for the setup of the automatic anonymization after an environment copy.
/// </summary>
page 50007 "Record Anonymization Setup"
{
    ApplicationArea = All;
    Caption = 'Record Anonymization Setup';
    DeleteAllowed = false;
    InsertAllowed = false;
    PageType = Card;
    SourceTable = "Record Anonymization Setup";
    UsageCategory = Administration;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';

                field("Anonymize on Environment Copy"; Rec."Anonymize on Environment Copy")
                {
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.Reset();
        if not Rec.Get() then begin
            Rec.Init();
            Rec.Insert(true);
        end;
    end;
}
