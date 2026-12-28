namespace RecordDeletionTool;

codeunit 50012 "Deletion Profile Install"
{
    Subtype = Install;
    Access = Internal;

    trigger OnInstallAppPerDatabase()
    var
        Profiles: Codeunit "Deletion Profile Mgt.";
    begin
        Profiles.CreateDefaults();
    end;
}
