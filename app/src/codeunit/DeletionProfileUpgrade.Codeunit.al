namespace RecordDeletionTool;

codeunit 50013 "Deletion Profile Upgrade"
{
    Subtype = Upgrade;
    Access = Internal;

    trigger OnUpgradePerDatabase()
    var
        Profiles: Codeunit "Deletion Profile Mgt.";
    begin
        Profiles.CreateDefaults();
    end;
}
