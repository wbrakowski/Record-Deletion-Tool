namespace RecordDeletionTool;

enum 50004 "Deletion Profile Source"
{
    Extensible = false;

    value(0; " ")
    {
        Caption = ' ', Locked = true;
    }
    value(1; "All")
    {
        Caption = 'All standard suggestions';
    }
    value(2; "Finance")
    {
        Caption = 'Finance';
    }
    value(3; "Sales")
    {
        Caption = 'Sales';
    }
    value(4; "Purchase")
    {
        Caption = 'Purchase';
    }
    value(5; "Inventory")
    {
        Caption = 'Inventory';
    }
    value(6; "Service")
    {
        Caption = 'Service';
    }
    value(7; "Warehouse")
    {
        Caption = 'Warehouse';
    }
    value(8; "Job")
    {
        Caption = 'Job';
    }
    value(9; "Manufacturing")
    {
        Caption = 'Manufacturing';
    }
    value(10; "CRM")
    {
        Caption = 'CRM';
    }
    value(11; "Other")
    {
        Caption = 'Other';
    }
}
