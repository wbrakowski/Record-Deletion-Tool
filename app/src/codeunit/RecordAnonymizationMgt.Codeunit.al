namespace RecordDeletionTool;

using Microsoft.CRM.Contact;
using Microsoft.HumanResources.Employee;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Archive;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using System.Diagnostics;
using System.Reflection;
using System.Security.Encryption;
using System.Utilities;

/// <summary>
/// Provides the anonymization workflow: field suggestion, validation of the flagged fields and the run that replaces the values.
/// </summary>
codeunit 50002 "Record Anonymization Mgt."
{
    Permissions = tabledata "Change Log Entry" = r,
                  tabledata Contact = rm,
                  tabledata Customer = rm,
                  tabledata "Customer Bank Account" = rm,
                  tabledata Employee = rm,
                  tabledata "Order Address" = rm,
                  tabledata "Purch. Cr. Memo Hdr." = rm,
                  tabledata "Purch. Inv. Header" = rm,
                  tabledata "Purch. Rcpt. Header" = rm,
                  tabledata "Purchase Header" = rm,
                  tabledata "Purchase Header Archive" = rm,
                  tabledata "Record Anonymization Field" = rimd,
                  tabledata "Record Deletion Log" = ri,
                  tabledata "Return Receipt Header" = rm,
                  tabledata "Return Shipment Header" = rm,
                  tabledata "Sales Cr.Memo Header" = rm,
                  tabledata "Sales Header" = rm,
                  tabledata "Sales Header Archive" = rm,
                  tabledata "Sales Invoice Header" = rm,
                  tabledata "Sales Shipment Header" = rm,
                  tabledata "Ship-to Address" = rm,
                  tabledata "Table Backup" = r,
                  tabledata Vendor = rm,
                  tabledata "Vendor Bank Account" = rm;

    var
        RecordDeletionMgt: Codeunit "Record Deletion Mgt.";
        RunSalt: Text;

    internal procedure AnonymizeRecords()
    var
        ConfirmManagement: Codeunit "Confirm Management";
        TableIDs: List of [Integer];
        RunStartedAt: DateTime;
        AnonymizeRecordsQst: Label 'Anonymize the flagged fields in %1 table(s)?\\The original values are overwritten and cannot be restored.', Comment = '%1 = number of tables';
        NoFieldsFlaggedMsg: Label 'No field is flagged for anonymization.';
        RecordsAnonymizedMsg: Label 'Records in %1 table(s) were anonymized.', Comment = '%1 = number of tables';
    begin
        // Fail before any dialog so the user is not asked to confirm something that cannot run.
        CheckAnonymizationAllowed(CompanyName());

        TableIDs := GetFlaggedTableIDs(CompanyName());
        if TableIDs.Count() = 0 then begin
            Message(NoFieldsFlaggedMsg);
            exit;
        end;

        if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(AnonymizeRecordsQst, TableIDs.Count()), false) then
            exit;
        if not ConfirmExistingBackups(TableIDs) then
            exit;

        RunStartedAt := CurrentDateTime();
        PerformAnonymization(CompanyName());

        Message(RecordsAnonymizedMsg, TableIDs.Count());
        WarnAboutChangeLogEntries(TableIDs, RunStartedAt);
    end;

    // internal (not local) so the test app and the environment copy subscriber can run it without the confirm dialogs.
    // Keep every table and its log in the caller's transaction. Propagate failures to roll back the run.
    [CommitBehavior(CommitBehavior::Error)]
    internal procedure PerformAnonymization(CompanyNameToUse: Text)
    var
        TempRecordAnonymizationField: Record "Record Anonymization Field" temporary;
        UpdateDialog: Dialog;
        TableIDs: List of [Integer];
        TableID: Integer;
        NoOfRecords: Integer;
        AnonymizingRecordsTxt: Label 'Anonymizing Records!\Table: #1#######\Records: #2##########', Comment = '#1 = Table ID, #2 = number of processed records';
    begin
        // Repeated here (not only in AnonymizeRecords) so the internal entry point cannot bypass the guards.
        CheckAnonymizationAllowed(CompanyNameToUse);

        CollectFlaggedFields(CompanyNameToUse, TempRecordAnonymizationField);
        TableIDs := GetDistinctTableIDs(TempRecordAnonymizationField);
        if TableIDs.Count() = 0 then
            exit;

        NewRunSalt();
        if GuiAllowed() then
            UpdateDialog.Open(AnonymizingRecordsTxt);

        foreach TableID in TableIDs do begin
            if GuiAllowed() then
                UpdateDialog.Update(1, Format(TableID));
            NoOfRecords := AnonymizeTable(CompanyNameToUse, TableID, TempRecordAnonymizationField, UpdateDialog);
            RecordDeletionMgt.InsertDeletionLog(TableID, NoOfRecords, false, Enum::"Record Deletion Log Operation"::Anonymization, CompanyNameToUse);
        end;

        if GuiAllowed() then
            UpdateDialog.Close();
    end;

    local procedure AnonymizeTable(CompanyNameToUse: Text; TableID: Integer; var TempRecordAnonymizationField: Record "Record Anonymization Field" temporary; var UpdateDialog: Dialog): Integer
    var
        RecordRef: RecordRef;
        NoOfRecords: Integer;
        ProcessedCount: Integer;
    begin
        TempRecordAnonymizationField.SetRange("Table ID", TableID);

        RecordRef.Open(TableID, false, CompanyNameToUse);
        RecordRef.ReadIsolation(IsolationLevel::UpdLock);
        if RecordRef.FindSet(true) then
            repeat
                ProcessedCount += 1;
                if GuiAllowed() and (ProcessedCount mod 100 = 0) then
                    UpdateDialog.Update(2, Format(ProcessedCount));
                if AnonymizeRecord(RecordRef, TempRecordAnonymizationField) then begin
                    RecordRef.Modify(false);
                    NoOfRecords += 1;
                end;
            until RecordRef.Next() = 0;
        RecordRef.Close();

        TempRecordAnonymizationField.SetRange("Table ID");
        exit(NoOfRecords);
    end;

    local procedure AnonymizeRecord(var RecordRef: RecordRef; var TempRecordAnonymizationField: Record "Record Anonymization Field" temporary) Modified: Boolean
    var
        FieldRef: FieldRef;
        OriginalValue: Text;
        NewValue: Text;
    begin
        if not TempRecordAnonymizationField.FindSet() then
            exit(false);
        repeat
            FieldRef := RecordRef.Field(TempRecordAnonymizationField."Field No.");
            OriginalValue := Format(FieldRef.Value());
            NewValue := GetReplacementValue(OriginalValue, TempRecordAnonymizationField.Method, FieldRef.Length(), FieldRef.Type() = FieldType::Code);
            if NewValue <> OriginalValue then begin
                FieldRef.Value(NewValue);
                Modified := true;
            end;
        until TempRecordAnonymizationField.Next() = 0;
    end;

    local procedure GetReplacementValue(OriginalValue: Text; Method: Enum "Anonymization Method"; MaxLength: Integer; IsCodeField: Boolean): Text
    var
        Hash: Text;
        NewValue: Text;
    begin
        // Blank values stay blank, otherwise an empty field would get a replacement and look as if it had data
        if OriginalValue = '' then
            exit('');
        if Method = Method::Blank then
            exit('');

        Hash := GetHash(OriginalValue);
        case Method of
            Method::" ", Method::"Replacement Text":
                NewValue := BuildReplacementText(Hash, MaxLength);
            Method::"E-Mail":
                NewValue := BuildEmail(Hash, MaxLength);
            Method::Digits:
                NewValue := BuildDigits(Hash, StrLen(OriginalValue));
        end;

        if IsCodeField then
            NewValue := UpperCase(NewValue);
        exit(CopyStr(NewValue, 1, MaxLength));
    end;

    local procedure NewRunSalt()
    begin
        // Only kept in memory for this run: without the salt nobody can recompute which original a replacement belongs to
        RunSalt := Format(CreateGuid()) + Format(CurrentDateTime(), 0, 9);
    end;

    local procedure GetHash(OriginalValue: Text): Text
    var
        CryptographyManagement: Codeunit "Cryptography Management";
    begin
        // Case-insensitive so that e.g. Name and Search Name of the same customer still match after the run
        exit(UpperCase(CryptographyManagement.GenerateHash(RunSalt + UpperCase(OriginalValue), Enum::"Hash Algorithm"::SHA256.AsInteger())));
    end;

    local procedure BuildReplacementText(Hash: Text; MaxLength: Integer): Text
    var
        HashLength: Integer;
        PrefixTok: Label 'ANON-', Locked = true;
    begin
        HashLength := MaxLength - StrLen(PrefixTok);
        if HashLength > 16 then
            HashLength := 16;
        // Very short field: the prefix would leave too few characters to keep the replacements distinct
        if HashLength < 8 then
            exit(CopyStr(Hash, 1, MaxLength));
        exit(PrefixTok + CopyStr(Hash, 1, HashLength));
    end;

    local procedure BuildEmail(Hash: Text; MaxLength: Integer): Text
    var
        LocalPartLength: Integer;
        DomainTok: Label '@example.com', Locked = true;
    begin
        LocalPartLength := MaxLength - StrLen(DomainTok);
        if LocalPartLength > 16 then
            LocalPartLength := 16;
        if LocalPartLength < 4 then
            exit(LowerCase(CopyStr(Hash, 1, MaxLength)));
        exit(LowerCase(CopyStr(Hash, 1, LocalPartLength)) + DomainTok);
    end;

    local procedure BuildDigits(Hash: Text; Length: Integer): Text
    var
        Digits: Text;
        Index: Integer;
        HexValue: Integer;
        HexDigitsTok: Label '0123456789ABCDEF', Locked = true;
    begin
        for Index := 1 to Length do begin
            HexValue := StrPos(HexDigitsTok, CopyStr(Hash, ((Index - 1) mod StrLen(Hash)) + 1, 1)) - 1;
            Digits += Format(HexValue mod 10);
        end;
        exit(Digits);
    end;

    local procedure CheckAnonymizationAllowed(CompanyNameToUse: Text)
    var
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        RecordDeletionMgt.CheckNotProductionEnvironment();

        // Re-validates every flagged row, because rows can be written without validation (e.g. by configuration packages)
        RecordAnonymizationField.ChangeCompany(CompanyNameToUse);
        RecordAnonymizationField.SetRange(Anonymize, true);
        if RecordAnonymizationField.FindSet() then
            repeat
                CheckTableAllowed(RecordAnonymizationField."Table ID");
                CheckFieldAllowed(RecordAnonymizationField."Table ID", RecordAnonymizationField."Field No.", RecordAnonymizationField.Method);
            until RecordAnonymizationField.Next() = 0;
    end;

    internal procedure CheckTableAllowed(TableID: Integer)
    var
        TableBackupMgt: Codeunit "Table Backup Mgt.";
        ProtectedTableErr: Label 'Table %1 %2 belongs to the Record Deletion Tool or to the system and cannot be anonymized.', Comment = '%1 = Table ID, %2 = Table Caption';
        NotNormalTableErr: Label 'Table %1 %2 cannot be anonymized because it is not a normal table.', Comment = '%1 = Table ID, %2 = Table Caption';
    begin
        if TableID = 0 then
            exit;
        if RecordDeletionMgt.IsTableProtected(TableID) then
            Error(ProtectedTableErr, TableID, TableBackupMgt.GetTableCaption(TableID));
        if not RecordDeletionMgt.IsNormalTable(TableID) then
            Error(NotNormalTableErr, TableID, TableBackupMgt.GetTableCaption(TableID));
    end;

    internal procedure CheckFieldAllowed(TableID: Integer; FieldNo: Integer; Method: Enum "Anonymization Method")
    var
        Field: Record Field;
        TableBackupMgt: Codeunit "Table Backup Mgt.";
        RejectionReason: Text;
        FieldNotFoundErr: Label 'Field %1 does not exist in table %2.', Comment = '%1 = Field No., %2 = Table ID';
        FieldNotAllowedErr: Label 'Field %1 of table %2 cannot be anonymized: %3', Comment = '%1 = Field Caption, %2 = Table Name, %3 = reason';
    begin
        if FieldNo = 0 then
            exit;
        if not Field.Get(TableID, FieldNo) then
            Error(FieldNotFoundErr, FieldNo, TableID);
        RejectionReason := GetFieldRejectionReason(Field, Method);
        if RejectionReason <> '' then
            Error(FieldNotAllowedErr, Field."Field Caption", TableBackupMgt.GetTableCaption(TableID), RejectionReason);
    end;

    local procedure GetFieldRejectionReason(Field: Record Field; Method: Enum "Anonymization Method"): Text
    var
        NotTextOrCodeTxt: Label 'only fields of type Text or Code can be anonymized.';
        NotNormalFieldTxt: Label 'only normal fields can be anonymized, no FlowFields or FlowFilters.';
        ObsoleteFieldTxt: Label 'the field is obsolete.';
        PrimaryKeyFieldTxt: Label 'the field is part of the primary key.';
        RelationFieldTxt: Label 'a Code field with a table relation can only be blanked. Use the method Blank.';
    begin
        if not (Field.Type in [Field.Type::Text, Field.Type::Code]) then
            exit(NotTextOrCodeTxt);
        if Field.Class <> Field.Class::Normal then
            exit(NotNormalFieldTxt);
        if Field.ObsoleteState <> Field.ObsoleteState::No then
            exit(ObsoleteFieldTxt);
        if Field.IsPartOfPrimaryKey then
            exit(PrimaryKeyFieldTxt);
        if IsRelationCodeFieldWithReplacement(Field, Method) then
            exit(RelationFieldTxt);
        exit('');
    end;

    // Code fields with a relation are keys into another table (e.g. Post Code); a replacement would point nowhere.
    // Text fields with a relation (City, Sell-to Customer Name) are lookup helpers only and may be replaced.
    local procedure IsRelationCodeFieldWithReplacement(Field: Record Field; Method: Enum "Anonymization Method"): Boolean
    begin
        if Field.Type <> Field.Type::Code then
            exit(false);
        if Field.RelationTableNo = 0 then
            exit(false);
        exit(Method <> Method::Blank);
    end;

    local procedure CollectFlaggedFields(CompanyNameToUse: Text; var TempRecordAnonymizationField: Record "Record Anonymization Field" temporary)
    var
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        RecordAnonymizationField.ChangeCompany(CompanyNameToUse);
        RecordAnonymizationField.SetRange(Anonymize, true);
        if RecordAnonymizationField.FindSet() then
            repeat
                TempRecordAnonymizationField := RecordAnonymizationField;
                TempRecordAnonymizationField.Insert(false);
            until RecordAnonymizationField.Next() = 0;
    end;

    local procedure GetDistinctTableIDs(var TempRecordAnonymizationField: Record "Record Anonymization Field" temporary) TableIDs: List of [Integer]
    begin
        if TempRecordAnonymizationField.FindSet() then
            repeat
                if not TableIDs.Contains(TempRecordAnonymizationField."Table ID") then
                    TableIDs.Add(TempRecordAnonymizationField."Table ID");
            until TempRecordAnonymizationField.Next() = 0;
    end;

    local procedure GetFlaggedTableIDs(CompanyNameToUse: Text): List of [Integer]
    var
        TempRecordAnonymizationField: Record "Record Anonymization Field" temporary;
    begin
        CollectFlaggedFields(CompanyNameToUse, TempRecordAnonymizationField);
        exit(GetDistinctTableIDs(TempRecordAnonymizationField));
    end;

    // No backup is taken before the run (it would contain the original data), but older backups may still hold it.
    local procedure ConfirmExistingBackups(TableIDs: List of [Integer]): Boolean
    var
        TableBackup: Record "Table Backup";
        TableBackupMgt: Codeunit "Table Backup Mgt.";
        ConfirmManagement: Codeunit "Confirm Management";
        TableID: Integer;
        AffectedTablesText: Text;
        BackupsExistQst: Label 'Backups with the original data exist for the following table(s):\\%1\\The anonymization does not change these backups, so the original values remain readable there.\\Do you want to continue?', Comment = '%1 = Comma-separated list of tables';
    begin
        foreach TableID in TableIDs do begin
            TableBackup.SetRange("Table ID", TableID);
            if not TableBackup.IsEmpty() then
                AffectedTablesText := RecordDeletionMgt.AddToAffectedTablesText(AffectedTablesText, TableID, TableBackupMgt.GetTableCaption(TableID));
        end;

        if AffectedTablesText = '' then
            exit(true);
        exit(ConfirmManagement.GetResponseOrDefault(StrSubstNo(BackupsExistQst, AffectedTablesText), false));
    end;

    local procedure WarnAboutChangeLogEntries(TableIDs: List of [Integer]; RunStartedAt: DateTime)
    var
        ChangeLogEntry: Record "Change Log Entry";
        TableID: Integer;
        ChangeLogHoldsOriginalValuesMsg: Label 'The change log recorded the anonymized changes, so the original values are still stored in the Change Log Entry table.\\Use the Record Deletion page to delete that table if the change log is not needed in this environment.';
    begin
        if not GuiAllowed() then
            exit;
        ChangeLogEntry.SetFilter("Date and Time", '>=%1', RunStartedAt);
        foreach TableID in TableIDs do begin
            ChangeLogEntry.SetRange("Table No.", TableID);
            if not ChangeLogEntry.IsEmpty() then begin
                Message(ChangeLogHoldsOriginalValuesMsg);
                exit;
            end;
        end;
    end;

    internal procedure ClearFieldsToAnonymize()
    var
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        RecordAnonymizationField.ModifyAll(Anonymize, false, true);
    end;

    internal procedure SuggestFields()
    var
        RecordAnonymizationField: Record "Record Anonymization Field";
        BeforeSuggestionCount: Integer;
        AfterSuggestionCount: Integer;
        FieldsWereSuggestedMsg: Label '%1 fields to anonymize were suggested.', Comment = '%1 = number of suggested fields';
    begin
        RecordAnonymizationField.SetRange(Anonymize, true);
        BeforeSuggestionCount := RecordAnonymizationField.Count();

        SuggestCustomerFields();
        SuggestVendorFields();
        SuggestContactFields();
        SuggestEmployeeFields();
        SuggestBankAccountFields(Database::"Customer Bank Account");
        SuggestBankAccountFields(Database::"Vendor Bank Account");
        SuggestAddressFields(Database::"Ship-to Address");
        SuggestAddressFields(Database::"Order Address");
        SuggestSalesDocumentFields();
        SuggestPurchaseDocumentFields();

        AfterSuggestionCount := RecordAnonymizationField.Count();
        Message(FieldsWereSuggestedMsg, AfterSuggestionCount - BeforeSuggestionCount);
    end;

    local procedure SuggestCustomerFields()
    var
        Customer: Record Customer;
    begin
        SuggestField(Database::Customer, Customer.FieldNo(Name), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Customer, Customer.FieldNo("Search Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Customer, Customer.FieldNo("Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Customer, Customer.FieldNo(Address), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Customer, Customer.FieldNo("Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Customer, Customer.FieldNo(City), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Customer, Customer.FieldNo(County), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Customer, Customer.FieldNo("Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Customer, Customer.FieldNo(Contact), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Customer, Customer.FieldNo("Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Customer, Customer.FieldNo("Mobile Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Customer, Customer.FieldNo("Fax No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Customer, Customer.FieldNo("E-Mail"), Enum::"Anonymization Method"::"E-Mail");
        SuggestField(Database::Customer, Customer.FieldNo("Home Page"), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Customer, Customer.FieldNo("VAT Registration No."), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Customer, Customer.FieldNo("Registration Number"), Enum::"Anonymization Method"::"Replacement Text");
    end;

    local procedure SuggestVendorFields()
    var
        Vendor: Record Vendor;
    begin
        SuggestField(Database::Vendor, Vendor.FieldNo(Name), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Vendor, Vendor.FieldNo("Search Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Vendor, Vendor.FieldNo("Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Vendor, Vendor.FieldNo(Address), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Vendor, Vendor.FieldNo("Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Vendor, Vendor.FieldNo(City), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Vendor, Vendor.FieldNo(County), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Vendor, Vendor.FieldNo("Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Vendor, Vendor.FieldNo(Contact), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Vendor, Vendor.FieldNo("Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Vendor, Vendor.FieldNo("Mobile Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Vendor, Vendor.FieldNo("Fax No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Vendor, Vendor.FieldNo("E-Mail"), Enum::"Anonymization Method"::"E-Mail");
        SuggestField(Database::Vendor, Vendor.FieldNo("Home Page"), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Vendor, Vendor.FieldNo("VAT Registration No."), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Vendor, Vendor.FieldNo("Registration Number"), Enum::"Anonymization Method"::"Replacement Text");
    end;

    local procedure SuggestContactFields()
    var
        Contact: Record Contact;
    begin
        SuggestField(Database::Contact, Contact.FieldNo(Name), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo("Search Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo("Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo("First Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo("Middle Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo(Surname), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo(Initials), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo("Company Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo(Address), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo("Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo(City), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Contact, Contact.FieldNo(County), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Contact, Contact.FieldNo("Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Contact, Contact.FieldNo("Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Contact, Contact.FieldNo("Mobile Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Contact, Contact.FieldNo("Fax No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Contact, Contact.FieldNo("E-Mail"), Enum::"Anonymization Method"::"E-Mail");
        SuggestField(Database::Contact, Contact.FieldNo("E-Mail 2"), Enum::"Anonymization Method"::"E-Mail");
        SuggestField(Database::Contact, Contact.FieldNo("Search E-Mail"), Enum::"Anonymization Method"::"E-Mail");
        SuggestField(Database::Contact, Contact.FieldNo("Home Page"), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Contact, Contact.FieldNo("VAT Registration No."), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Contact, Contact.FieldNo("Registration Number"), Enum::"Anonymization Method"::"Replacement Text");
    end;

    local procedure SuggestEmployeeFields()
    var
        Employee: Record Employee;
    begin
        SuggestField(Database::Employee, Employee.FieldNo("First Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Employee, Employee.FieldNo("Middle Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Employee, Employee.FieldNo("Last Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Employee, Employee.FieldNo(Initials), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Employee, Employee.FieldNo("Search Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Employee, Employee.FieldNo(Address), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Employee, Employee.FieldNo("Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(Database::Employee, Employee.FieldNo(City), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Employee, Employee.FieldNo(County), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Employee, Employee.FieldNo("Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(Database::Employee, Employee.FieldNo("Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Employee, Employee.FieldNo("Mobile Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Employee, Employee.FieldNo("Fax No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Employee, Employee.FieldNo(Extension), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Employee, Employee.FieldNo(Pager), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Employee, Employee.FieldNo("E-Mail"), Enum::"Anonymization Method"::"E-Mail");
        SuggestField(Database::Employee, Employee.FieldNo("Company E-Mail"), Enum::"Anonymization Method"::"E-Mail");
        SuggestField(Database::Employee, Employee.FieldNo("Social Security No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Employee, Employee.FieldNo("Bank Account No."), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Employee, Employee.FieldNo(IBAN), Enum::"Anonymization Method"::Digits);
        SuggestField(Database::Employee, Employee.FieldNo("SWIFT Code"), Enum::"Anonymization Method"::Blank);
    end;

    // Customer Bank Account and Vendor Bank Account share the same field numbers
    local procedure SuggestBankAccountFields(TableID: Integer)
    var
        CustomerBankAccount: Record "Customer Bank Account";
    begin
        SuggestField(TableID, CustomerBankAccount.FieldNo(Name), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, CustomerBankAccount.FieldNo("Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, CustomerBankAccount.FieldNo(Address), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, CustomerBankAccount.FieldNo("Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, CustomerBankAccount.FieldNo(City), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, CustomerBankAccount.FieldNo(County), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, CustomerBankAccount.FieldNo("Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, CustomerBankAccount.FieldNo(Contact), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, CustomerBankAccount.FieldNo("Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(TableID, CustomerBankAccount.FieldNo("Fax No."), Enum::"Anonymization Method"::Digits);
        SuggestField(TableID, CustomerBankAccount.FieldNo("E-Mail"), Enum::"Anonymization Method"::"E-Mail");
        SuggestField(TableID, CustomerBankAccount.FieldNo("Home Page"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, CustomerBankAccount.FieldNo("Bank Branch No."), Enum::"Anonymization Method"::Digits);
        SuggestField(TableID, CustomerBankAccount.FieldNo("Bank Account No."), Enum::"Anonymization Method"::Digits);
        SuggestField(TableID, CustomerBankAccount.FieldNo(IBAN), Enum::"Anonymization Method"::Digits);
        SuggestField(TableID, CustomerBankAccount.FieldNo("SWIFT Code"), Enum::"Anonymization Method"::Blank);
    end;

    // Ship-to Address and Order Address share the same field numbers
    local procedure SuggestAddressFields(TableID: Integer)
    var
        ShipToAddress: Record "Ship-to Address";
    begin
        SuggestField(TableID, ShipToAddress.FieldNo(Name), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, ShipToAddress.FieldNo("Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, ShipToAddress.FieldNo(Address), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, ShipToAddress.FieldNo("Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, ShipToAddress.FieldNo(City), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, ShipToAddress.FieldNo(County), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, ShipToAddress.FieldNo("Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, ShipToAddress.FieldNo(Contact), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, ShipToAddress.FieldNo("Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(TableID, ShipToAddress.FieldNo("Fax No."), Enum::"Anonymization Method"::Digits);
        SuggestField(TableID, ShipToAddress.FieldNo("E-Mail"), Enum::"Anonymization Method"::"E-Mail");
        SuggestField(TableID, ShipToAddress.FieldNo("Home Page"), Enum::"Anonymization Method"::Blank);
    end;

    local procedure SuggestSalesDocumentFields()
    begin
        SuggestSalesHeaderFields(Database::"Sales Header");
        SuggestSalesHeaderFields(Database::"Sales Header Archive");
        SuggestSalesHeaderFields(Database::"Sales Shipment Header");
        SuggestSalesHeaderFields(Database::"Sales Invoice Header");
        SuggestSalesHeaderFields(Database::"Sales Cr.Memo Header");
        SuggestSalesHeaderFields(Database::"Return Receipt Header");
    end;

    // Open, archived and posted sales documents share the field numbers of the Sales Header; fields missing in a table are skipped
    local procedure SuggestSalesHeaderFields(TableID: Integer)
    var
        SalesHeader: Record "Sales Header";
    begin
        SuggestField(TableID, SalesHeader.FieldNo("Sell-to Customer Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Sell-to Customer Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Sell-to Address"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Sell-to Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Sell-to City"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, SalesHeader.FieldNo("Sell-to County"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, SalesHeader.FieldNo("Sell-to Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, SalesHeader.FieldNo("Sell-to Contact"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Sell-to Phone No."), Enum::"Anonymization Method"::Digits);
        SuggestField(TableID, SalesHeader.FieldNo("Sell-to E-Mail"), Enum::"Anonymization Method"::"E-Mail");
        SuggestField(TableID, SalesHeader.FieldNo("Bill-to Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Bill-to Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Bill-to Address"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Bill-to Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Bill-to City"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, SalesHeader.FieldNo("Bill-to County"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, SalesHeader.FieldNo("Bill-to Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, SalesHeader.FieldNo("Bill-to Contact"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Ship-to Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Ship-to Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Ship-to Address"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Ship-to Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("Ship-to City"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, SalesHeader.FieldNo("Ship-to County"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, SalesHeader.FieldNo("Ship-to Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, SalesHeader.FieldNo("Ship-to Contact"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, SalesHeader.FieldNo("VAT Registration No."), Enum::"Anonymization Method"::"Replacement Text");
    end;

    local procedure SuggestPurchaseDocumentFields()
    begin
        SuggestPurchaseHeaderFields(Database::"Purchase Header");
        SuggestPurchaseHeaderFields(Database::"Purchase Header Archive");
        SuggestPurchaseHeaderFields(Database::"Purch. Rcpt. Header");
        SuggestPurchaseHeaderFields(Database::"Purch. Inv. Header");
        SuggestPurchaseHeaderFields(Database::"Purch. Cr. Memo Hdr.");
        SuggestPurchaseHeaderFields(Database::"Return Shipment Header");
    end;

    // Open, archived and posted purchase documents share the field numbers of the Purchase Header; fields missing in a table are skipped
    local procedure SuggestPurchaseHeaderFields(TableID: Integer)
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        SuggestField(TableID, PurchaseHeader.FieldNo("Buy-from Vendor Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Buy-from Vendor Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Buy-from Address"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Buy-from Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Buy-from City"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, PurchaseHeader.FieldNo("Buy-from County"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, PurchaseHeader.FieldNo("Buy-from Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, PurchaseHeader.FieldNo("Buy-from Contact"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Pay-to Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Pay-to Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Pay-to Address"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Pay-to Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Pay-to City"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, PurchaseHeader.FieldNo("Pay-to County"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, PurchaseHeader.FieldNo("Pay-to Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, PurchaseHeader.FieldNo("Pay-to Contact"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Ship-to Name"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Ship-to Name 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Ship-to Address"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Ship-to Address 2"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("Ship-to City"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, PurchaseHeader.FieldNo("Ship-to County"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, PurchaseHeader.FieldNo("Ship-to Post Code"), Enum::"Anonymization Method"::Blank);
        SuggestField(TableID, PurchaseHeader.FieldNo("Ship-to Contact"), Enum::"Anonymization Method"::"Replacement Text");
        SuggestField(TableID, PurchaseHeader.FieldNo("VAT Registration No."), Enum::"Anonymization Method"::"Replacement Text");
    end;

    // internal (not local) so the test app can verify the suggestion rules on its own table
    internal procedure SuggestField(TableID: Integer; FieldNo: Integer; SuggestedMethod: Enum "Anonymization Method")
    var
        Field: Record Field;
        RecordAnonymizationField: Record "Record Anonymization Field";
    begin
        if not Field.Get(TableID, FieldNo) then
            exit;
        if (Field.Type = Field.Type::Code) and (Field.RelationTableNo <> 0) then
            SuggestedMethod := SuggestedMethod::Blank;
        if GetFieldRejectionReason(Field, SuggestedMethod) <> '' then
            exit;

        if not RecordAnonymizationField.Get(TableID, FieldNo) then begin
            RecordAnonymizationField.Init();
            RecordAnonymizationField."Table ID" := TableID;
            RecordAnonymizationField."Field No." := FieldNo;
            RecordAnonymizationField.Method := SuggestedMethod;
            RecordAnonymizationField.Anonymize := true;
            RecordAnonymizationField.Insert(true);
            exit;
        end;

        // An existing row keeps the method chosen by the user, only the flag is set again
        if RecordAnonymizationField.Anonymize then
            exit;
        RecordAnonymizationField.Anonymize := true;
        RecordAnonymizationField.Modify(true);
    end;
}
