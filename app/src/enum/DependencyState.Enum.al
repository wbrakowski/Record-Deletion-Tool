namespace RecordDeletionTool;

enum 50015 "Dependency State"
{
    Access = Internal;
    Extensible = false;

    value(0; " ")
    {
        Caption = ' ', Locked = true;
    }
    value(5; "Unknown")
    {
        Caption = 'Not checked';
    }
    value(1; "Blocked")
    {
        Caption = 'Selected but blocked';
    }
    value(2; "Selected")
    {
        Caption = 'Selected';
    }
    value(3; "Empty")
    {
        Caption = 'No visible records';
    }
    value(4; "Review")
    {
        Caption = 'Not selected';
    }
}
