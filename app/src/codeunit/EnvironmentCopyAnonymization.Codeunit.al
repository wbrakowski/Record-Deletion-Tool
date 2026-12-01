namespace RecordDeletionTool;

using System.DataAdministration;

/// <summary>
/// Runs the anonymization automatically in the sandbox created by an environment copy, if enabled in the setup.
/// </summary>
codeunit 50003 "Environment Copy Anonymization"
{
    Permissions = tabledata "Record Anonymization Setup" = r;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Environment Cleanup", 'OnClearCompanyConfig', '', false, false)]
    local procedure AnonymizeOnClearCompanyConfig(CompanyName: Text; SourceEnv: Enum "Environment Type"; DestinationEnv: Enum "Environment Type")
    begin
        RunIfEnabled(CompanyName, DestinationEnv);
    end;

    // internal (not local) so the test app can exercise the decision; the event itself belongs to the System Application and cannot be raised from a test
    internal procedure RunIfEnabled(CompanyNameToUse: Text; DestinationEnv: Enum "Environment Type"): Boolean
    var
        RecordAnonymizationSetup: Record "Record Anonymization Setup";
        RecordAnonymizationMgt: Codeunit "Record Anonymization Mgt.";
    begin
        // A copy that becomes a production environment keeps its data; only sandboxes are anonymized without a user.
        if DestinationEnv <> DestinationEnv::Sandbox then
            exit(false);

        RecordAnonymizationSetup.ChangeCompany(CompanyNameToUse);
        if not RecordAnonymizationSetup.Get() then
            exit(false);
        if not RecordAnonymizationSetup."Anonymize on Environment Copy" then
            exit(false);

        RecordAnonymizationMgt.PerformAnonymization(CompanyNameToUse, true);
        exit(true);
    end;
}
