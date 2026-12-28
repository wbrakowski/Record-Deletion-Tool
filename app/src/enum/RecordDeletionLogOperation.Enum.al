namespace RecordDeletionTool;

/// <summary>
/// Specifies which operation of the Record Deletion Tool a log entry belongs to.
/// </summary>
enum 50003 "Record Deletion Log Operation"
{
    Extensible = false;

    value(0; " ")
    {
        Caption = ' ', Locked = true;
    }
    value(2; Deletion)
    {
        Caption = 'Deletion';
    }
    value(1; Anonymization)
    {
        Caption = 'Anonymization';
    }
}
