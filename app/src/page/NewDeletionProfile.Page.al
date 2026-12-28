namespace RecordDeletionTool;

page 50011 "New Deletion Profile"
{
    ApplicationArea = All;
    Caption = 'New Deletion Profile';
    PageType = StandardDialog;

    layout
    {
        area(Content)
        {
            field(Code; ProfileCode)
            {
                Caption = 'Code';
                ToolTip = 'Specifies a new code shared across companies.';
            }
            field(Description; ProfileDescription)
            {
                Caption = 'Description';
                ToolTip = 'Specifies what this profile is used for.';
            }
            field(Template; Source)
            {
                Caption = 'Standard Suggestions';
                ToolTip = 'Specifies the area to generate without changing the current selection.';
                Visible = ShowSource;
            }
        }
    }

    var
        ProfileCode: Code[20];
        ProfileDescription: Text[100];
        Source: Enum "Deletion Profile Source";
        ShowSource: Boolean;

    internal procedure RequestNew(Generate: Boolean; var NewCode: Code[20]; var NewDescription: Text[100]; var NewSource: Enum "Deletion Profile Source"): Boolean
    begin
        Source := Source::"All";
        ShowSource := Generate;
        ProfileDescription := NewDescription;
        if RunModal() <> Action::OK then
            exit(false);
        NewCode := ProfileCode;
        NewDescription := ProfileDescription;
        NewSource := Source;
        exit(true);
    end;
}
