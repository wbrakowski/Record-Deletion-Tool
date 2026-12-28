namespace RecordDeletionTool;

enum 50005 "Deletion Profile Apply Mode"
{
    Extensible = false;

    value(1; Replace)
    {
        Caption = 'Replace Selection';
    }
    value(2; Add)
    {
        Caption = 'Add to Selection';
    }
}
