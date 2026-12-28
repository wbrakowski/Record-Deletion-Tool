namespace RecordDeletionTool;

using Microsoft.Assembly.Comment;
using Microsoft.Assembly.Document;
using Microsoft.Assembly.History;
using Microsoft.Bank.Check;
using Microsoft.Bank.DirectDebit;
using Microsoft.Bank.Ledger;
using Microsoft.Bank.Payment;
using Microsoft.Bank.Reconciliation;
using Microsoft.Bank.Reports;
using Microsoft.Bank.Statement;
using Microsoft.CashFlow.Forecast;
using Microsoft.CashFlow.Setup;
using Microsoft.CashFlow.Worksheet;
using Microsoft.CostAccounting.Budget;
using Microsoft.CostAccounting.Journal;
using Microsoft.CostAccounting.Ledger;
using Microsoft.CRM.Campaign;
using Microsoft.CRM.Interaction;
using Microsoft.CRM.Opportunity;
using Microsoft.CRM.Segment;
using Microsoft.CRM.Task;
using Microsoft.EServices.EDocument;
using Microsoft.Finance.Analysis;
using Microsoft.Finance.Currency;
using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Budget;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Reversal;
using Microsoft.Finance.VAT.Ledger;
using Microsoft.Finance.VAT.RateChange;
using Microsoft.Finance.VAT.Reporting;
using Microsoft.FixedAssets.Insurance;
using Microsoft.FixedAssets.Journal;
using Microsoft.FixedAssets.Ledger;
using Microsoft.FixedAssets.Maintenance;
using Microsoft.Foundation.Comment;
using Microsoft.Foundation.Navigate;
using Microsoft.Foundation.Period;
using Microsoft.HumanResources.Absence;
using Microsoft.Intercompany.Comment;
using Microsoft.Intercompany.Dimension;
using Microsoft.Intercompany.Inbox;
using Microsoft.Intercompany.Outbox;
using Microsoft.Inventory.Analysis;
using Microsoft.Inventory.Availability;
using Microsoft.Inventory.Costing;
using Microsoft.Inventory.Counting.Journal;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Planning;
using Microsoft.Inventory.Reconciliation;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Setup;
using Microsoft.Inventory.Tracking;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Forecast;
using Microsoft.Manufacturing.Routing;
using Microsoft.Projects.Project.Job;
using Microsoft.Projects.Project.Journal;
using Microsoft.Projects.Project.Ledger;
using Microsoft.Projects.Project.Planning;
using Microsoft.Projects.Project.WIP;
using Microsoft.Projects.Resources.Journal;
using Microsoft.Projects.Resources.Ledger;
using Microsoft.Projects.Resources.Resource;
using Microsoft.Projects.TimeSheet;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Comment;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Sales.Archive;
using Microsoft.Sales.Comment;
using Microsoft.Sales.Document;
using Microsoft.Sales.FinanceCharge;
using Microsoft.Sales.History;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Reminder;
using Microsoft.Service.Comment;
using Microsoft.Service.Contract;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Item;
using Microsoft.Service.Ledger;
using Microsoft.Service.Loaner;
using Microsoft.Service.Pricing;
using Microsoft.Utilities;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Activity.History;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.History;
using Microsoft.Warehouse.InternalDocument;
using Microsoft.Warehouse.InventoryDocument;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Ledger;
using Microsoft.Warehouse.Request;
using Microsoft.Warehouse.Tracking;
using Microsoft.Warehouse.Worksheet;
using System.Automation;
using System.Diagnostics;
using System.Email;
using System.Environment;
using System.Reflection;
using System.Security.AccessControl;
using System.Threading;
using System.Utilities;

/// <summary>
/// Provides the record deletion workflow: table suggestion, relation checking, backup and deletion.
/// </summary>
codeunit 50000 "Record Deletion Mgt."
{
    Permissions = tabledata "Bank Account Ledger Entry" = imd,
                  tabledata "Change Log Entry" = imd,
                  tabledata "Cust. Ledger Entry" = imd,
                  tabledata "Detailed Cust. Ledg. Entry" = imd,
                  tabledata "Detailed Vendor Ledg. Entry" = imd,
                  tabledata "Dimension Set Entry" = imd,
                  tabledata "FA Ledger Entry" = imd,
                  tabledata "G/L Entry" = imd,
                  tabledata "G/L Entry - VAT Entry Link" = imd,
                  tabledata "G/L Register" = imd,
                  tabledata "Gen. Journal Line" = imd,
                  tabledata "Issued Reminder Line" = imd,
                  tabledata "Item Application Entry" = imd,
                  tabledata "Item Ledger Entry" = imd,
                  tabledata "Job Ledger Entry" = imd,
                  tabledata "Phys. Inventory Ledger Entry" = imd,
                  tabledata "Purch. Cr. Memo Hdr." = imd,
                  tabledata "Purch. Cr. Memo Line" = imd,
                  tabledata "Purch. Inv. Header" = imd,
                  tabledata "Purch. Inv. Line" = imd,
                  tabledata "Purch. Rcpt. Header" = imd,
                  tabledata "Purch. Rcpt. Line" = imd,
                  tabledata "Purchase Header" = imd,
                  tabledata "Purchase Line" = imd,
                  tabledata "Record Deletion" = rimd,
                  tabledata "Record Deletion Log" = rim,
                  tabledata "Record Deletion Rel. Error" = rimd,
                  tabledata "Reminder/Fin. Charge Entry" = imd,
                  tabledata "Return Receipt Line" = imd,
                  tabledata "Return Shipment Header" = imd,
                  tabledata "Return Shipment Line" = imd,
                  tabledata "Sales Cr.Memo Header" = imd,
                  tabledata "Sales Cr.Memo Line" = imd,
                  tabledata "Sales Header" = imd,
                  tabledata "Sales Invoice Header" = imd,
                  tabledata "Sales Invoice Line" = imd,
                  tabledata "Sales Line" = imd,
                  tabledata "Sales Shipment Header" = imd,
                  tabledata "Sales Shipment Line" = imd,
                  tabledata "Value Entry" = imd,
                  tabledata "VAT Entry" = imd,
                  tabledata "Vendor Ledger Entry" = imd;
    internal procedure InsertUpdateTables()
    var
        AllObjWithCaption: Record AllObjWithCaption;
        RecordDeletion: Record "Record Deletion";
    begin
        AllObjWithCaption.SetRange("Object Type", AllObjWithCaption."Object Type"::Table);
        // Do not include system tables
        AllObjWithCaption.SetFilter("Object ID", '< %1', SystemTableIdStart());
        AllObjWithCaption.SetLoadFields("Object ID");
        if AllObjWithCaption.FindSet() then
            repeat
                if IsTableProtected(AllObjWithCaption."Object ID") then
                    continue;
                RecordDeletion.Init();
                RecordDeletion.Validate("Table ID", AllObjWithCaption."Object ID");
                RecordDeletion.Validate(Company, CopyStr(CompanyName(), 1, MaxStrLen(RecordDeletion.Company)));
                if not RecordDeletion.Insert(true) then
                    continue;
            until AllObjWithCaption.Next() = 0;
    end;

    internal procedure SuggestRecordsToDelete()
    var
        RecordDeletion: Record "Record Deletion";
        AfterSuggestionDeleteCount: Integer;
        BeforeSuggestionDeleteCount: Integer;
        RecordsWereSuggestedMsg: Label '%1 records to delete were suggested.', Comment = '%1 = number of suggested records';
    begin
        RecordDeletion.SetRange("Delete Records", true);
        BeforeSuggestionDeleteCount := RecordDeletion.Count();

        SetSuggestedTablesForDeletion();

        RecordDeletion.SetRange("Delete Records", true);
        AfterSuggestionDeleteCount := RecordDeletion.Count();
        Message(RecordsWereSuggestedMsg, AfterSuggestionDeleteCount - BeforeSuggestionDeleteCount);
    end;

    local procedure SetSuggestedTablesForDeletion()
    var
        TableIDs: List of [Integer];
        TableID: Integer;
    begin
        GetSuggestions("Deletion Profile Source"::"All", TableIDs);
        foreach TableID in TableIDs do
            SetSuggestedTable(TableID);
    end;

    internal procedure GetSuggestions(Source: Enum "Deletion Profile Source"; var TableIDs: List of [Integer])
    begin
        Clear(TableIDs);
        if Source in [Source::"All", Source::"Finance"] then
            CollectFinanceTables(TableIDs);
        if Source in [Source::"All", Source::"Sales"] then
            CollectSalesTables(TableIDs);
        if Source in [Source::"All", Source::"Purchase"] then
            CollectPurchaseTables(TableIDs);
        if Source in [Source::"All", Source::"Inventory"] then
            CollectInventoryTables(TableIDs);
        CollectOperations(Source, TableIDs);
    end;

    local procedure CollectOperations(Source: Enum "Deletion Profile Source"; var TableIDs: List of [Integer])
    begin
        if Source in [Source::"All", Source::"Service"] then
            CollectServiceTables(TableIDs);
        if Source in [Source::"All", Source::"Warehouse"] then
            CollectWarehouseTables(TableIDs);
        if Source in [Source::"All", Source::"Job"] then
            CollectJobTables(TableIDs);
        if Source in [Source::"All", Source::"Manufacturing"] then
            CollectManufacturingTables(TableIDs);
        if Source in [Source::"All", Source::"CRM"] then
            CollectCRMTables(TableIDs);
        if Source in [Source::"All", Source::"Other"] then
            CollectOtherTables(TableIDs);
    end;

    local procedure CollectFinanceTables(var TableIDs: List of [Integer])
    begin
        TableIDs.Add(Database::"Bank Acc. Reconciliation Line");
        TableIDs.Add(Database::"Bank Acc. Reconciliation");
        TableIDs.Add(Database::"Bank Account Ledger Entry");
        TableIDs.Add(Database::"Bank Account Statement Line");
        TableIDs.Add(Database::"Bank Account Statement");
        TableIDs.Add(Database::"Bank Stmt Multiple Match Line");
        TableIDs.Add(Database::"Cash Flow Manual Revenue");
        TableIDs.Add(Database::"Cash Flow Manual Expense");
        TableIDs.Add(Database::"Cash Flow Forecast Entry");
        TableIDs.Add(Database::"Cash Flow Worksheet Line");
        TableIDs.Add(Database::"Certificate of Supply");
        TableIDs.Add(Database::"Change Log Entry");
        TableIDs.Add(Database::"Check Ledger Entry");
        TableIDs.Add(Database::"Cost Budget Entry");
        TableIDs.Add(Database::"Cost Budget Register");
        TableIDs.Add(Database::"Cost Entry");
        TableIDs.Add(Database::"Cost Journal Line");
        TableIDs.Add(Database::"Cost Register");
        TableIDs.Add(Database::"Credit Trans Re-export History");
        TableIDs.Add(Database::"Credit Transfer Entry");
        TableIDs.Add(Database::"Credit Transfer Register");
        TableIDs.Add(Database::"Cust. Ledger Entry");
        TableIDs.Add(Database::"Date Compr. Register");
        TableIDs.Add(Database::"Detailed Cust. Ledg. Entry");
        TableIDs.Add(Database::"Detailed Vendor Ledg. Entry");
        TableIDs.Add(Database::"Direct Debit Collection Entry");
        TableIDs.Add(Database::"Direct Debit Collection");
        TableIDs.Add(Database::"Exch. Rate Adjmt. Reg.");
        TableIDs.Add(Database::"FA G/L Posting Buffer");
        TableIDs.Add(Database::"FA Ledger Entry");
        TableIDs.Add(Database::"FA Register");
        TableIDs.Add(Database::"Fin. Charge Comment Line");
        TableIDs.Add(Database::"Finance Charge Memo Header");
        TableIDs.Add(Database::"Finance Charge Memo Line");
        TableIDs.Add(Database::"G/L - Item Ledger Relation");
        TableIDs.Add(Database::"G/L Budget Entry");
        TableIDs.Add(Database::"G/L Budget Name");
        TableIDs.Add(Database::"G/L Entry - VAT Entry Link");
        TableIDs.Add(Database::"G/L Entry");
        TableIDs.Add(Database::"G/L Register");
        TableIDs.Add(Database::"Gen. Jnl. Allocation");
        TableIDs.Add(Database::"Gen. Journal Line");
        TableIDs.Add(Database::"Ins. Coverage Ledger Entry");
        TableIDs.Add(Database::"Insurance Register");
        TableIDs.Add(Database::"Issued Fin. Charge Memo Header");
        TableIDs.Add(Database::"Issued Fin. Charge Memo Line");
        TableIDs.Add(Database::"Issued Reminder Header");
        TableIDs.Add(Database::"Issued Reminder Line");
        TableIDs.Add(Database::"Payable Vendor Ledger Entry");
        TableIDs.Add(Database::"Payment Application Proposal");
        TableIDs.Add(Database::"Payment Export Data");
        TableIDs.Add(Database::"Payment Jnl. Export Error Text");
        TableIDs.Add(Database::"Payment Matching Details");
        TableIDs.Add(Database::"Post Value Entry to G/L");
        TableIDs.Add(Database::"Posted Payment Recon. Hdr");
        TableIDs.Add(Database::"Posted Payment Recon. Line");
        TableIDs.Add(Database::"Reminder Comment Line");
        TableIDs.Add(Database::"Reminder Header");
        TableIDs.Add(Database::"Reminder Line");
        TableIDs.Add(Database::"Reminder/Fin. Charge Entry");
        TableIDs.Add(Database::"Reversal Entry");
        TableIDs.Add(Database::"Rounding Residual Buffer");
        TableIDs.Add(Database::"VAT Entry");
        TableIDs.Add(Database::"VAT Rate Change Log Entry");
        TableIDs.Add(Database::"VAT Report Header");
        TableIDs.Add(Database::"VAT Report Line");
        TableIDs.Add(Database::"VAT Report Line Relation");
        TableIDs.Add(Database::"VAT Report Error Log");
        TableIDs.Add(Database::"Vendor Ledger Entry");
    end;

    local procedure CollectSalesTables(var TableIDs: List of [Integer])
    begin
        TableIDs.Add(Database::"Returns-Related Document");
        TableIDs.Add(Database::"Return Receipt Header");
        TableIDs.Add(Database::"Return Receipt Line");
        TableIDs.Add(Database::"Sales Comment Line Archive");
        TableIDs.Add(Database::"Sales Comment Line");
        TableIDs.Add(Database::"Sales Cr.Memo Header");
        TableIDs.Add(Database::"Sales Cr.Memo Line");
        TableIDs.Add(Database::"Sales Header Archive");
        TableIDs.Add(Database::"Sales Header");
        TableIDs.Add(Database::"Sales Invoice Header");
        TableIDs.Add(Database::"Sales Invoice Line");
        TableIDs.Add(Database::"Sales Line Archive");
        TableIDs.Add(Database::"Sales Line");
        TableIDs.Add(Database::"Sales Planning Line");
        TableIDs.Add(Database::"Sales Shipment Header");
        TableIDs.Add(Database::"Sales Shipment Line");
    end;

    local procedure CollectPurchaseTables(var TableIDs: List of [Integer])
    begin
        TableIDs.Add(Database::"Purch. Comment Line Archive");
        TableIDs.Add(Database::"Purch. Comment Line");
        TableIDs.Add(Database::"Purch. Cr. Memo Hdr.");
        TableIDs.Add(Database::"Purch. Cr. Memo Line");
        TableIDs.Add(Database::"Purch. Inv. Header");
        TableIDs.Add(Database::"Purch. Inv. Line");
        TableIDs.Add(Database::"Purch. Rcpt. Header");
        TableIDs.Add(Database::"Purch. Rcpt. Line");
        TableIDs.Add(Database::"Purchase Header Archive");
        TableIDs.Add(Database::"Purchase Header");
        TableIDs.Add(Database::"Purchase Line Archive");
        TableIDs.Add(Database::"Purchase Line");
        TableIDs.Add(Database::"Return Shipment Header");
        TableIDs.Add(Database::"Return Shipment Line");
    end;

    local procedure CollectInventoryTables(var TableIDs: List of [Integer])
    begin
        TableIDs.Add(Database::"Avg. Cost Adjmt. Entry Point");
        TableIDs.Add(Database::"Inventory Adjmt. Entry (Order)");
        TableIDs.Add(Database::"Inventory Period Entry");
        TableIDs.Add(Database::"Inventory Report Entry");
        TableIDs.Add(Database::"Item Analysis View Budg. Entry");
        TableIDs.Add(Database::"Item Analysis View Entry");
        TableIDs.Add(Database::"Item Analysis View");
        TableIDs.Add(Database::"Item Application Entry History");
        TableIDs.Add(Database::"Item Application Entry");
        TableIDs.Add(Database::"Item Budget Entry");
        TableIDs.Add(Database::"Item Charge Assignment (Purch)");
        TableIDs.Add(Database::"Item Charge Assignment (Sales)");
        TableIDs.Add(Database::"Item Entry Relation");
        TableIDs.Add(Database::"Item Journal Line");
        TableIDs.Add(Database::"Item Ledger Entry");
        TableIDs.Add(Database::"Item Register");
        TableIDs.Add(Database::"Item Tracking Comment");
        TableIDs.Add(Database::"Lot No. Information");
        TableIDs.Add(Database::"Phys. Inventory Ledger Entry");
        TableIDs.Add(Database::"Serial No. Information");
        TableIDs.Add(Database::"Tracking Specification");
        TableIDs.Add(Database::"Transfer Header");
        TableIDs.Add(Database::"Transfer Line");
        TableIDs.Add(Database::"Transfer Receipt Header");
        TableIDs.Add(Database::"Transfer Receipt Line");
        TableIDs.Add(Database::"Transfer Shipment Header");
        TableIDs.Add(Database::"Transfer Shipment Line");
        TableIDs.Add(Database::"Value Entry Relation");
        TableIDs.Add(Database::"Value Entry");
    end;

    local procedure CollectServiceTables(var TableIDs: List of [Integer])
    begin
        TableIDs.Add(Database::"Contract Change Log");
        TableIDs.Add(Database::"Contract Gain/Loss Entry");
        TableIDs.Add(Database::"Contract/Service Discount");
        TableIDs.Add(Database::"Filed Contract Line");
        TableIDs.Add(Database::"Filed Service Contract Header");
        TableIDs.Add(Database::"Loaner Entry");
        TableIDs.Add(Database::"Maintenance Ledger Entry");
        TableIDs.Add(Database::"Maintenance Registration");
        TableIDs.Add(Database::"Service Comment Line");
        TableIDs.Add(Database::"Service Contract Header");
        TableIDs.Add(Database::"Service Contract Line");
        TableIDs.Add(Database::"Service Cr.Memo Header");
        TableIDs.Add(Database::"Service Cr.Memo Line");
        TableIDs.Add(Database::"Service Document Log");
        TableIDs.Add(Database::"Service Document Register");
        TableIDs.Add(Database::"Service Header");
        TableIDs.Add(Database::"Service Invoice Header");
        TableIDs.Add(Database::"Service Invoice Line");
        TableIDs.Add(Database::"Service Item Component");
        TableIDs.Add(Database::"Service Item Line");
        TableIDs.Add(Database::"Service Item Log");
        TableIDs.Add(Database::"Service Item");
        TableIDs.Add(Database::"Service Ledger Entry");
        TableIDs.Add(Database::"Service Line Price Adjmt.");
        TableIDs.Add(Database::"Service Line");
        TableIDs.Add(Database::"Service Order Allocation");
        TableIDs.Add(Database::"Service Register");
        TableIDs.Add(Database::"Service Shipment Header");
        TableIDs.Add(Database::"Service Shipment Item Line");
        TableIDs.Add(Database::"Service Shipment Line");
        TableIDs.Add(Database::"Warranty Ledger Entry");
    end;

    local procedure CollectWarehouseTables(var TableIDs: List of [Integer])
    begin
        TableIDs.Add(Database::"Internal Movement Header");
        TableIDs.Add(Database::"Internal Movement Line");
        TableIDs.Add(Database::"Posted Invt. Pick Header");
        TableIDs.Add(Database::"Posted Invt. Pick Line");
        TableIDs.Add(Database::"Posted Invt. Put-away Header");
        TableIDs.Add(Database::"Posted Invt. Put-away Line");
        TableIDs.Add(Database::"Posted Whse. Receipt Header");
        TableIDs.Add(Database::"Posted Whse. Receipt Line");
        TableIDs.Add(Database::"Posted Whse. Shipment Header");
        TableIDs.Add(Database::"Posted Whse. Shipment Line");
        TableIDs.Add(Database::"Registered Invt. Movement Hdr.");
        TableIDs.Add(Database::"Registered Invt. Movement Line");
        TableIDs.Add(Database::"Registered Whse. Activity Hdr.");
        TableIDs.Add(Database::"Registered Whse. Activity Line");
        TableIDs.Add(Database::"Warehouse Activity Header");
        TableIDs.Add(Database::"Warehouse Activity Line");
        TableIDs.Add(Database::"Warehouse Entry");
        TableIDs.Add(Database::"Warehouse Journal Line");
        TableIDs.Add(Database::"Warehouse Receipt Header");
        TableIDs.Add(Database::"Warehouse Receipt Line");
        TableIDs.Add(Database::"Warehouse Register");
        TableIDs.Add(Database::"Warehouse Request");
        TableIDs.Add(Database::"Warehouse Shipment Header");
        TableIDs.Add(Database::"Warehouse Shipment Line");
        TableIDs.Add(Database::"Whse. Internal Pick Header");
        TableIDs.Add(Database::"Whse. Internal Pick Line");
        TableIDs.Add(Database::"Whse. Internal Put-away Header");
        TableIDs.Add(Database::"Whse. Internal Put-away Line");
        TableIDs.Add(Database::"Whse. Item Entry Relation");
        TableIDs.Add(Database::"Whse. Item Tracking Line");
        TableIDs.Add(Database::"Whse. Pick Request");
        TableIDs.Add(Database::"Whse. Put-away Request");
        TableIDs.Add(Database::"Whse. Worksheet Line");
    end;

    local procedure CollectJobTables(var TableIDs: List of [Integer])
    begin
        TableIDs.Add(Database::"Job Entry No.");
        TableIDs.Add(Database::"Job Journal Line");
        TableIDs.Add(Database::"Job Ledger Entry");
        TableIDs.Add(Database::"Job Planning Line Invoice");
        TableIDs.Add(Database::"Job Planning Line");
        TableIDs.Add(Database::"Job Queue Log Entry");
        TableIDs.Add(Database::"Job Register");
        TableIDs.Add(Database::"Job Task Dimension");
        TableIDs.Add(Database::"Job Task");
        TableIDs.Add(Database::"Job Usage Link");
        TableIDs.Add(Database::"Job WIP Entry");
        TableIDs.Add(Database::"Job WIP G/L Entry");
        TableIDs.Add(Database::"Job WIP Total");
        TableIDs.Add(Database::"Job WIP Warning");
        TableIDs.Add(Database::Job);
        TableIDs.Add(Database::"Res. Capacity Entry");
        TableIDs.Add(Database::"Res. Journal Line");
        TableIDs.Add(Database::"Res. Ledger Entry");
        TableIDs.Add(Database::"Resource Register");
        TableIDs.Add(Database::"Time Sheet Cmt. Line Archive");
        TableIDs.Add(Database::"Time Sheet Comment Line");
        TableIDs.Add(Database::"Time Sheet Detail Archive");
        TableIDs.Add(Database::"Time Sheet Detail");
        TableIDs.Add(Database::"Time Sheet Header Archive");
        TableIDs.Add(Database::"Time Sheet Header");
        TableIDs.Add(Database::"Time Sheet Line Archive");
        TableIDs.Add(Database::"Time Sheet Line");
        TableIDs.Add(Database::"Time Sheet Posting Entry");
    end;

    local procedure CollectManufacturingTables(var TableIDs: List of [Integer])
    begin
        TableIDs.Add(Database::"Action Message Entry");
        TableIDs.Add(Database::"Capacity Ledger Entry");
        TableIDs.Add(Database::"Order Promising Line");
        TableIDs.Add(Database::"Order Tracking Entry");
        TableIDs.Add(Database::"Planning Assignment");
        TableIDs.Add(Database::"Planning Component");
        TableIDs.Add(Database::"Planning Error Log");
        TableIDs.Add(Database::"Planning Routing Line");
        TableIDs.Add(Database::"Prod. Order Capacity Need");
        TableIDs.Add(Database::"Prod. Order Comment Line");
        TableIDs.Add(Database::"Prod. Order Comp. Cmt Line");
        TableIDs.Add(Database::"Prod. Order Component");
        TableIDs.Add(Database::"Prod. Order Line");
        TableIDs.Add(Database::"Prod. Order Routing Line");
        TableIDs.Add(Database::"Prod. Order Routing Personnel");
        TableIDs.Add(Database::"Prod. Order Routing Tool");
        TableIDs.Add(Database::"Prod. Order Rtng Comment Line");
        TableIDs.Add(Database::"Prod. Order Rtng Qlty Meas.");
        TableIDs.Add(Database::"Production Forecast Entry");
        TableIDs.Add(Database::"Production Order");
        TableIDs.Add(Database::"Requisition Line");
        TableIDs.Add(Database::"Reservation Entry");
        TableIDs.Add(Database::"Unplanned Demand");
        TableIDs.Add(Database::"Untracked Planning Element");
    end;

    local procedure CollectCRMTables(var TableIDs: List of [Integer])
    begin
        TableIDs.Add(Database::"Campaign Entry");
        TableIDs.Add(Database::"Inter. Log Entry Comment Line");
        TableIDs.Add(Database::"Interaction Log Entry");
        TableIDs.Add(Database::"Opportunity Entry");
        TableIDs.Add(Database::"Segment Criteria Line");
        TableIDs.Add(Database::"Segment Header");
        TableIDs.Add(Database::"Segment History");
        TableIDs.Add(Database::"Segment Interaction Language");
        TableIDs.Add(Database::"Segment Line");
        TableIDs.Add(Database::"To-do");
        TableIDs.Add(Database::Attachment);
        TableIDs.Add(Database::Attendee);
        TableIDs.Add(Database::Opportunity);
    end;

    local procedure CollectOtherTables(var TableIDs: List of [Integer])
    begin
        TableIDs.Add(Database::"Analysis View Budget Entry");
        TableIDs.Add(Database::"Analysis View Entry");
        TableIDs.Add(Database::"Analysis View");
        TableIDs.Add(Database::"Approval Comment Line");
        TableIDs.Add(Database::"Approval Entry");
        TableIDs.Add(Database::"Assemble-to-Order Link");
        TableIDs.Add(Database::"Assembly Comment Line");
        TableIDs.Add(Database::"Assembly Header");
        TableIDs.Add(Database::"Assembly Line");
        TableIDs.Add(Database::"Comment Line");
        TableIDs.Add(Database::"Dimension Set Entry");
        TableIDs.Add(Database::"Dimension Set Tree Node");
        TableIDs.Add(Database::"Document Entry");
        TableIDs.Add(Database::"Email Item");
        TableIDs.Add(Database::"Employee Absence");
        TableIDs.Add(Database::"Error Buffer");
        TableIDs.Add(Database::"Handled IC Inbox Jnl. Line");
        TableIDs.Add(Database::"Handled IC Inbox Purch. Header");
        TableIDs.Add(Database::"Handled IC Inbox Purch. Line");
        TableIDs.Add(Database::"Handled IC Inbox Sales Header");
        TableIDs.Add(Database::"Handled IC Inbox Sales Line");
        TableIDs.Add(Database::"Handled IC Inbox Trans.");
        TableIDs.Add(Database::"Handled IC Outbox Jnl. Line");
        TableIDs.Add(Database::"Handled IC Outbox Purch. Hdr");
        TableIDs.Add(Database::"Handled IC Outbox Purch. Line");
        TableIDs.Add(Database::"Handled IC Outbox Sales Header");
        TableIDs.Add(Database::"Handled IC Outbox Sales Line");
        TableIDs.Add(Database::"Handled IC Outbox Trans.");
        TableIDs.Add(Database::"IC Comment Line");
        TableIDs.Add(Database::"IC Document Dimension");
        TableIDs.Add(Database::"IC Inbox Jnl. Line");
        TableIDs.Add(Database::"IC Inbox Purchase Header");
        TableIDs.Add(Database::"IC Inbox Purchase Line");
        TableIDs.Add(Database::"IC Inbox Sales Header");
        TableIDs.Add(Database::"IC Inbox Sales Line");
        TableIDs.Add(Database::"IC Inbox Transaction");
        TableIDs.Add(Database::"IC Inbox/Outbox Jnl. Line Dim.");
        TableIDs.Add(Database::"IC Outbox Jnl. Line");
        TableIDs.Add(Database::"IC Outbox Purchase Header");
        TableIDs.Add(Database::"IC Outbox Purchase Line");
        TableIDs.Add(Database::"IC Outbox Sales Header");
        TableIDs.Add(Database::"IC Outbox Sales Line");
        TableIDs.Add(Database::"IC Outbox Transaction");
        TableIDs.Add(Database::"Incoming Document");
        TableIDs.Add(Database::"Posted Approval Comment Line");
        TableIDs.Add(Database::"Posted Approval Entry");
        TableIDs.Add(Database::"Posted Assemble-to-Order Link");
        TableIDs.Add(Database::"Posted Assembly Header");
        TableIDs.Add(Database::"Posted Assembly Line");
    end;

    internal procedure ClearRecordsToDelete()
    var
        RecordDeletion: Record "Record Deletion";
    begin
        RecordDeletion.ModifyAll("Delete Records", false, true);
    end;

    internal procedure DeleteRecords(RunTrigger: Boolean)
    var
        ConfirmManagement: Codeunit "Confirm Management";
        CreateBackup: Boolean;
    begin
        // Fail before any dialog or backup so the user is not asked to confirm something that cannot run.
        CheckDeletionAllowed();

        if not ConfirmDeletion(RunTrigger, ConfirmManagement) then
            exit;

        CreateBackup := AskForBackup(ConfirmManagement);

        if CreateBackup then begin
            if not CreateBackupsForDeletion(RunTrigger) then
                exit;

            // Keeps the backups even if the deletion fails and rolls back.
            Commit();
        end;

        PerformDeletion(RunTrigger);
    end;

    local procedure ConfirmDeletion(RunTrigger: Boolean; var ConfirmManagement: Codeunit "Confirm Management"): Boolean
    var
        DeleteRecordsQst: Label 'Delete Records with RunTrigger = false?';
        DeleteRecordsWithTriggerQst: Label 'Delete Records with RunTrigger = true?';
    begin
        if RunTrigger then begin
            if not ConfirmManagement.GetResponseOrDefault(DeleteRecordsWithTriggerQst, false) then
                exit(false);
#pragma warning disable AA0005
        end else
            if not ConfirmManagement.GetResponseOrDefault(DeleteRecordsQst, false) then
                exit(false);
#pragma warning restore AA0005
        exit(true);
    end;

    local procedure AskForBackup(var ConfirmManagement: Codeunit "Confirm Management"): Boolean
    var
        CreateBackupQst: Label 'Do you want to create a backup before deleting records?\\This is highly recommended to allow restoration if needed.';
    begin
        exit(ConfirmManagement.GetResponseOrDefault(CreateBackupQst, true));
    end;

    // internal (not local) so the test app can exercise backup creation for flagged tables directly, without the confirm dialogs
    internal procedure CreateBackupsForDeletion(RunTrigger: Boolean): Boolean
    var
        RecordDeletion: Record "Record Deletion";
        TableBackupMgt: Codeunit "Table Backup Mgt.";
        BackupType: Enum "Backup Type";
        BackupOperationType: Enum "Backup Operation Type";
        UpdateDialog: Dialog;
        CreatingBackupTxt: Label 'Creating Backup!\Table: #1#######', Comment = '%1 = Table ID';
        BackupDescriptionTxt: Label 'Backup before deletion (RunTrigger=%1)', Comment = '%1 = RunTrigger value';
    begin
        CheckDeletionAllowed();

        if not ConfirmBackupForFlaggedTablesWithUnsupportedFields(TableBackupMgt) then
            exit(false);

        UpdateDialog.Open(CreatingBackupTxt);

        RecordDeletion.SetLoadFields("Table ID", "Delete Records");
        if RecordDeletion.FindSet() then
            repeat
                if not RecordDeletion."Delete Records" then
                    continue;

                UpdateDialog.Update(1, Format(RecordDeletion."Table ID"));
                // ConfirmUnsupportedFields = false: the aggregate confirmation above already covered every
                // flagged table once - asking again per table here would defeat the whole point of that
                TableBackupMgt.CreateBackup(
                    RecordDeletion."Table ID",
                    BackupType::"JSON Export",
                    BackupOperationType::"Before Deletion",
                    CopyStr(StrSubstNo(BackupDescriptionTxt, RunTrigger), 1, 250),
                    false);
            until RecordDeletion.Next() = 0;

        UpdateDialog.Close();
        exit(true);
    end;

    // Collects every flagged table with a field type that cannot be backed up and asks about all of them
    // in a single confirmation, instead of interrupting the bulk backup loop once per affected table.
    local procedure ConfirmBackupForFlaggedTablesWithUnsupportedFields(var TableBackupMgt: Codeunit "Table Backup Mgt."): Boolean
    var
        RecordDeletion: Record "Record Deletion";
        ConfirmManagement: Codeunit "Confirm Management";
        AffectedTablesText: Text;
        TablesContainUnsupportedFieldsQst: Label 'The following table(s) contain field type(s) that cannot be backed up (e.g. BLOB, Media, RecordID); those fields will be skipped and cannot be restored:\\%1\\Do you want to continue?', Comment = '%1 = Comma-separated list of affected tables';
    begin
        RecordDeletion.SetRange("Delete Records", true);
        RecordDeletion.SetLoadFields("Table ID");
        if RecordDeletion.FindSet() then
            repeat
                if TableBackupMgt.TableHasBlobFields(RecordDeletion."Table ID") then
                    AffectedTablesText := AddToAffectedTablesText(AffectedTablesText, RecordDeletion."Table ID", TableBackupMgt.GetTableCaption(RecordDeletion."Table ID"));
            until RecordDeletion.Next() = 0;

        if AffectedTablesText = '' then
            exit(true);
        if not GuiAllowed() then
            exit(true);

        exit(ConfirmManagement.GetResponseOrDefault(StrSubstNo(TablesContainUnsupportedFieldsQst, AffectedTablesText), true));
    end;

    // internal (not local) so the anonymization builds its table lists the same way
    internal procedure AddToAffectedTablesText(AffectedTablesText: Text; TableID: Integer; TableCaption: Text): Text
    var
        TableEntryLbl: Label '%1 %2', Comment = '%1 = Table ID, %2 = Table Caption';
    begin
        if AffectedTablesText <> '' then
            AffectedTablesText += ', ';
        exit(AffectedTablesText + StrSubstNo(TableEntryLbl, TableID, TableCaption));
    end;

    // internal (not local) so the test app can exercise the deletion logic directly, without the confirm dialogs
    internal procedure PerformDeletion(RunTrigger: Boolean)
    var
        RecordDeletion: Record "Record Deletion";
        RecordDeletionRelError: Record "Record Deletion Rel. Error";
        RecordRef: RecordRef;
        UpdateDialog: Dialog;
        NoOfRecords: Integer;
        DeletingRecordsTxt: Label 'Deleting Records!\Table: #1#######', Comment = '%1 = Table ID';
    begin
        // Repeated here (not only in DeleteRecords) so the internal test hooks cannot bypass the guards.
        CheckDeletionAllowed();

        UpdateDialog.Open(DeletingRecordsTxt);

        RecordDeletion.SetLoadFields("Table ID", "Delete Records");
        if RecordDeletion.FindSet() then
            repeat
                if not RecordDeletion."Delete Records" then
                    continue;

                UpdateDialog.Update(1, Format(RecordDeletion."Table ID"));
                RecordRef.Open(RecordDeletion."Table ID");
                NoOfRecords := RecordRef.Count();
                RecordRef.DeleteAll(RunTrigger);
                RecordRef.Close();
                InsertDeletionLog(RecordDeletion."Table ID", NoOfRecords, RunTrigger, Enum::"Record Deletion Log Operation"::Deletion, CompanyName());
                RecordDeletionRelError.SetRange("Table ID", RecordDeletion."Table ID");
                RecordDeletionRelError.DeleteAll(true);
            until RecordDeletion.Next() = 0;

        UpdateDialog.Close();
    end;

    // internal (not local) so the anonymization writes to the same log; CompanyNameToUse differs from the current
    // company only when the run is triggered by an environment copy
    internal procedure InsertDeletionLog(TableID: Integer; NoOfRecords: Integer; RunTrigger: Boolean; Operation: Enum "Record Deletion Log Operation"; CompanyNameToUse: Text)
    var
        RecordDeletionLog: Record "Record Deletion Log";
    begin
        if NoOfRecords = 0 then
            exit;

        RecordDeletionLog.ChangeCompany(CompanyNameToUse);
        RecordDeletionLog.Init();
        RecordDeletionLog."Table ID" := TableID;
        RecordDeletionLog."No. of Records" := NoOfRecords;
        RecordDeletionLog."Run Trigger" := RunTrigger;
        RecordDeletionLog.Operation := Operation;
        RecordDeletionLog."Company Name" := CopyStr(CompanyNameToUse, 1, MaxStrLen(RecordDeletionLog."Company Name"));
        RecordDeletionLog.Insert(true);
    end;

    local procedure CheckDeletionAllowed()
    begin
        CheckNotProductionEnvironment();
        CheckFlaggedTablesAreDeletable();
    end;

    // internal (not local) so the anonymization shares the same guard
    internal procedure CheckNotProductionEnvironment()
    var
        EnvironmentInformation: Codeunit "Environment Information";
        ProductionEnvironmentErr: Label 'Records cannot be deleted or anonymized in a production environment. Use a sandbox environment instead.';
    begin
        // Only SaaS exposes the environment type; on-premises installations cannot be told apart.
        if not EnvironmentInformation.IsSaaS() then
            exit;
        if EnvironmentInformation.IsProduction() then
            Error(ProductionEnvironmentErr);
    end;

    local procedure CheckFlaggedTablesAreDeletable()
    var
        RecordDeletion: Record "Record Deletion";
        TableBackupMgt: Codeunit "Table Backup Mgt.";
        ProtectedTablesText: Text;
        ProtectedTablesFlaggedErr: Label 'The following table(s) belong to the Record Deletion Tool or to the system and cannot be deleted:\\%1\\Clear the Delete Records flag for them first.', Comment = '%1 = Comma-separated list of protected tables';
    begin
        RecordDeletion.SetRange("Delete Records", true);
        RecordDeletion.SetLoadFields("Table ID");
        if RecordDeletion.FindSet() then
            repeat
                if IsTableProtected(RecordDeletion."Table ID") then
                    ProtectedTablesText := AddToAffectedTablesText(ProtectedTablesText, RecordDeletion."Table ID", TableBackupMgt.GetTableCaption(RecordDeletion."Table ID"));
            until RecordDeletion.Next() = 0;

        if ProtectedTablesText <> '' then
            Error(ProtectedTablesFlaggedErr, ProtectedTablesText);
    end;

    // internal (not local) so the test app can verify the protection list directly
    internal procedure IsTableProtected(TableID: Integer): Boolean
    begin
        // Deleting the tool's own tables would destroy the selection, the relation errors, the log, every backup and the anonymization setup.
        if TableID in [Database::"Record Deletion", Database::"Record Deletion Log", Database::"Record Deletion Rel. Error", Database::"Table Backup",
                       Database::"Record Anonymization Field", Database::"Record Anonymization Setup", Database::"Deletion Profile", Database::"Deletion Profile Line", Database::"Deletion Preview Buffer", Database::"Deletion Dependency Buffer", Database::"Dependency Match"]
        then
            exit(true);
        exit(TableID >= SystemTableIdStart());
    end;

    local procedure SystemTableIdStart(): Integer
    begin
        exit(2000000000);
    end;

    internal procedure CheckTableRelations()
    var
        RecordDeletion: Record "Record Deletion";
        RecordDeletionRelError: Record "Record Deletion Rel. Error";
        ConfirmManagement: Codeunit "Confirm Management";
        UpdateDialog: Dialog;
        TotalCount: Integer;
        ProcessedCount: Integer;
        CheckingRelationsTxt: Label 'Checking Relations Between Records!\Table: #1#######\Name: #2##################\Progress: #3##########', Comment = '%1 = Table ID, %2 = Table Name, %3 = Progress percentage';
        CheckRelationsQst: Label 'Check Table Relations?';
    begin
        if not ConfirmManagement.GetResponseOrDefault(CheckRelationsQst, false) then
            exit;

        UpdateDialog.Open(CheckingRelationsTxt);
        RecordDeletionRelError.DeleteAll(false);

        RecordDeletion.SetLoadFields("Table ID");
        RecordDeletion.SetAutoCalcFields("Table Name");
        TotalCount := RecordDeletion.Count();
        if RecordDeletion.FindSet() then
            repeat
                ProcessedCount += 1;
                UpdateDialog.Update(1, Format(RecordDeletion."Table ID"));
                UpdateDialog.Update(2, RecordDeletion."Table Name");
                UpdateDialog.Update(3, Format(ProcessedCount * 100 div TotalCount) + '%');
                CheckTableRelationsForTable(RecordDeletion."Table ID");
            until RecordDeletion.Next() = 0;

        UpdateDialog.Close();
    end;

    // internal (not local) so the test app can exercise the relation check for a single table directly, without the confirm dialog
    internal procedure CheckTableRelationsForTable(TableID: Integer)
    var
        TempRelationField: Record Field temporary;
        RecordRef: RecordRef;
    begin
        // Only allow "normal" tables to avoid errors, Skip TableType MicrosoftGraph and CRM etc.
        if not IsNormalTable(TableID) then
            exit;

        CollectRelationFields(TableID, TempRelationField);
        if TempRelationField.IsEmpty() then
            exit;

        RecordRef.Open(TableID);
        CheckRelationsForFields(RecordRef, TempRelationField);
        RecordRef.Close();
    end;

    // internal (not local) so the anonymization applies the same table type rule
    internal procedure IsNormalTable(TableID: Integer): Boolean
    var
        TableMetadata: Record "Table Metadata";
    begin
        TableMetadata.SetRange(ID, TableID);
        TableMetadata.SetRange(TableType, TableMetadata.TableType::Normal);
        exit(not TableMetadata.IsEmpty());
    end;

    // Loads the relevant field metadata once per table into a temporary buffer, instead of re-querying
    // the Field system table for every single data record (major performance gain on large tables).
    local procedure CollectRelationFields(TableID: Integer; var TempRelationField: Record Field temporary)
    var
        Field: Record Field;
    begin
        Field.SetRange(TableNo, TableID);
        Field.SetRange(Class, Field.Class::Normal);
        Field.SetRange(ObsoleteState, Field.ObsoleteState::No);
        Field.SetFilter(RelationTableNo, '1..%1', SystemTableIdStart() - 1); // system tables cannot be opened with the Cloud target

        // Next 2 lines look funny but are needed to avoid this error:
        // "Table connection for table type CRM must be registered using RegisterTableConnection or cmdlet New-NAVTableConnection before it can be used"
        if TableID in [5330, 7200] then
            Field.SetFilter("No.", '<> %1', 124);

        if Field.FindSet() then
            repeat
                TempRelationField := Field;
                TempRelationField.Insert(false);
            until Field.Next() = 0;
    end;

    local procedure CheckRelationsForFields(var RecordRef: RecordRef; var TempRelationField: Record Field temporary)
    begin
        if TempRelationField.FindSet() then
            repeat
                CheckRelationsForField(RecordRef, TempRelationField);
            until TempRelationField.Next() = 0;
    end;

    // Opens the related table and resolves the target FieldRef only once per field, then reuses both
    // across every data record - instead of re-opening the related table for every single record.
    local procedure CheckRelationsForField(var RecordRef: RecordRef; Field: Record Field)
    var
        RecordRef2: RecordRef;
        FieldRef: FieldRef;
        FieldRef2: FieldRef;
    begin
        if not IsRelationCheckable(Field) then
            exit;

        RecordRef2.Open(Field.RelationTableNo);
        if not ResolveRelationFieldRef(Field, RecordRef2, FieldRef2) then begin
            RecordRef2.Close();
            exit;
        end;

        FieldRef := RecordRef.Field(Field."No.");
        if (FieldRef.Type() = FieldRef2.Type()) and (FieldRef.Length() = FieldRef2.Length()) then
            if RecordRef.FindSet() then
                repeat
                    CheckFieldRelationForRecord(RecordRef, FieldRef, RecordRef2, FieldRef2);
                until RecordRef.Next() = 0;

        RecordRef2.Close();
    end;

    local procedure IsRelationCheckable(Field: Record Field): Boolean
    begin
        // Skip system audit fields: they reference a reserved system user with no matching User record
        if Field."No." in [2000000002, 2000000004] then // SystemCreatedBy, SystemModifiedBy
            exit(false);

        // Same rule as for the source table: CRM, Graph and other non-normal targets cannot be opened
        exit(IsNormalTable(Field.RelationTableNo));
    end;

    local procedure ResolveRelationFieldRef(Field: Record Field; var RecordRef2: RecordRef; var FieldRef2: FieldRef): Boolean
    begin
        if Field.RelationFieldNo <> 0 then begin
            FieldRef2 := RecordRef2.Field(Field.RelationFieldNo);
            exit(true);
        end;
        exit(GetPrimaryKeyFieldRef(RecordRef2, FieldRef2));
    end;

    local procedure CheckFieldRelationForRecord(var RecordRef: RecordRef; var FieldRef: FieldRef; var RecordRef2: RecordRef; var FieldRef2: FieldRef)
    begin
        if IsBlankRelationValue(FieldRef) then
            exit;

        CheckRelationExists(RecordRef, FieldRef, RecordRef2, FieldRef2);
    end;

    local procedure IsBlankRelationValue(var FieldRef: FieldRef): Boolean
    var
        GuidValue: Guid;
    begin
        // An empty GUID (e.g. an unused Dataverse/tax integration field) never resolves to a real record
        if FieldRef.Type() = FieldType::GUID then begin
            GuidValue := FieldRef.Value();
            exit(IsNullGuid(GuidValue));
        end;

        exit((Format(FieldRef.Value()) = '') or (Format(FieldRef.Value()) = '0'));
    end;

    local procedure GetPrimaryKeyFieldRef(var RecordRef2: RecordRef; var FieldRef2: FieldRef): Boolean
    var
        PrimaryKeyRef: KeyRef;
    begin
        PrimaryKeyRef := RecordRef2.KeyIndex(1);
        // A composite primary key cannot be matched against a single value
        if PrimaryKeyRef.FieldCount() <> 1 then
            exit(false);

        FieldRef2 := PrimaryKeyRef.FieldIndex(1);
        exit(true);
    end;

    local procedure CheckRelationExists(var RecordRef: RecordRef; var FieldRef: FieldRef; var RecordRef2: RecordRef; var FieldRef2: FieldRef)
    var
        RecordDeletionRelError: Record "Record Deletion Rel. Error";
        EntryNo: Integer;
        NotExistsTxt: Label '%1 => %2 = ''%3'' does not exist in the ''%4'' table', Comment = '%1 = Source Table Name, %2 = Source Field Name, %3 = Field Value, %4 = Target Table Name';
    begin
        FieldRef2.SetRange(FieldRef.Value());
        if RecordRef2.FindFirst() then
            exit;

        RecordDeletionRelError.SetRange("Table ID", RecordRef.Number());
        if RecordDeletionRelError.FindLast() then
            EntryNo := RecordDeletionRelError."Entry No." + 1
        else
            EntryNo := 1;

        RecordDeletionRelError.Init();
        RecordDeletionRelError.Validate("Table ID", RecordRef.Number());
        RecordDeletionRelError.Validate("Entry No.", EntryNo);
        RecordDeletionRelError.Validate("Field No.", FieldRef.Number());
        RecordDeletionRelError.Validate(Error, CopyStr(StrSubstNo(NotExistsTxt, Format(RecordRef.GetPosition()), Format(FieldRef2.Name()), Format(FieldRef.Value()), Format(RecordRef2.Name())), 1, 250));
        RecordDeletionRelError.Insert(false);
    end;

    internal procedure ViewRecords(RecordDeletion: Record "Record Deletion")
    begin
        Hyperlink(GetUrl(ClientType::Current, CompanyName(), ObjectType::Table, RecordDeletion."Table ID"));
    end;

    internal procedure SetSuggestedTable(TableID: Integer)
    var
        RecordDeletion: Record "Record Deletion";
    begin
        if IsTableProtected(TableID) then
            exit;
        if not RecordDeletion.Get(TableID) then
            exit;
        RecordDeletion.Validate("Delete Records", true);
        RecordDeletion.Modify(true);
    end;

    internal procedure CalcRecordsInTable(TableNoToCheck: Integer): Integer
    var
        Field: Record Field;
        RecordRef: RecordRef;
        NoOfRecords: Integer;
    begin
        Field.SetRange(TableNo, TableNoToCheck);
        if Field.IsEmpty() then
            exit(0);
        RecordRef.Open(TableNoToCheck);
        // Display-only count called once per visible list row: an approximate value is fine, a lock is not.
        RecordRef.ReadIsolation(IsolationLevel::ReadUncommitted);
        NoOfRecords := RecordRef.Count();
        RecordRef.Close();
        exit(NoOfRecords);
    end;

    internal procedure SuggestUnlicensedPartnerOrCustomRecordsToDelete()
    var
        RecordDeletion: Record "Record Deletion";
        RecsSuggestedCount: Integer;
        RecordsSuggestedMsg: Label '%1 unlicensed partner or custom records were suggested.', Comment = '%1 number of unlicensed records';
    begin
        RecordDeletion.SetFilter("Table ID", '> %1', 49999);
        RecordDeletion.SetLoadFields("Table ID");
        if RecordDeletion.FindSet(false) then
            repeat
                if IsRecordStandardTable(RecordDeletion."Table ID") then
                    continue;
                if IsRecordInLicense(RecordDeletion."Table ID") then
                    continue;

                SetSuggestedTable(RecordDeletion."Table ID");
                RecsSuggestedCount += 1;
            until RecordDeletion.Next() = 0;

        Message(RecordsSuggestedMsg, RecsSuggestedCount);
    end;

    local procedure IsRecordInLicense(TableID: Integer): Boolean
    var
        LicensePermission: Record "License Permission";
    begin
        LicensePermission.SetLoadFields("Read Permission", "Insert Permission", "Modify Permission", "Delete Permission", "Execute Permission");
        // LicensePermission.Get(LicensePermission."Object Type"::Table, TableID);
        if not LicensePermission.Get(LicensePermission."Object Type"::TableData, TableID) then
            exit(false);

        if (LicensePermission."Read Permission" = LicensePermission."Read Permission"::" ") and
            (LicensePermission."Insert Permission" = LicensePermission."Insert Permission"::" ") and
            (LicensePermission."Modify Permission" = LicensePermission."Modify Permission"::" ") and
            (LicensePermission."Delete Permission" = LicensePermission."Delete Permission"::" ") and
            (LicensePermission."Execute Permission" = LicensePermission."Execute Permission"::" ")
        then
            exit(false);
        exit(true);
    end;

    local procedure IsRecordStandardTable(TableID: Integer): Boolean
    begin
        case true of
            //5005270 - 5005363
            // 5005363 = "Phys. Invt. Diff. List Buffer"
            // (TableID >= Database::"Delivery Reminder Header") and (TableID <= Database::"Phys. Invt. Diff. List Buffer"):
            (TableID >= 5005270) and (TableID <= 5005363):
                exit(true);
            //99000750 - 99008535
            // 99000750 = Workshift
            (TableID >= 99000750) and (TableID <= 99008535):
                exit(true);
            // Microsoft Localizations
            (TableID >= 100000) and (TableID <= 999999):
                exit(true);
        end;
        exit(false);
    end;
}
