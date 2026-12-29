# Record Deletion Tool for Business Central

## Overview
A powerful Business Central AL extension that enables safe bulk deletion of records across multiple tables with built-in relationship validation and comprehensive backup capabilities, plus anonymization of personal data in sandboxes. Perfect for cleaning up test data, managing demo environments, or performing data maintenance in Business Central. See [CHANGELOG.md](CHANGELOG.md) for the release history.

**⚠️ Important**: For illustration purposes only, without warranty. Use at your own risk. Always test in a non-production environment first.

## What's new in Deletion Preview

What happens if you delete posted sales shipment headers and forget the lines? In CRONUS, **Show Affected Records** found 91 lines that would lose their link to a shipment.

[See the step-by-step walkthrough with screenshots](https://wbrakowski.github.io/2026/12/29/record-deletion-tool-admin-toolbox-preview-deletion/)

[![Deletion Preview in CRONUS showing 16 selected tables and 375 visible records](https://wbrakowski.github.io/wp-content/uploads/2026/12/rdt-preview-wide.png)](https://wbrakowski.github.io/2026/12/29/record-deletion-tool-admin-toolbox-preview-deletion/)

## Key Features

### Preview deletion

**Preview Deletion** reads every marked table in the current company, including marks hidden by page filters. It does not delete records, run delete triggers, change marks, log deletions or create backups. Select **Refresh Preview** to recount or **Show Blocked Tables** to filter unavailable and protected tables. Totals always cover the entire selection. Blank counts are excluded.

Review shared tables carefully. Deleting their rows affects all companies. Warnings also identify missing or indirect delete permissions, unsupported backup fields and missing or filtered backups. The timestamp describes the latest backup entry only. Check its age and contents before deleting. Counts and permissions are a snapshot. Security filters, concurrent writes, trigger effects and data dependencies can change the outcome. The preview does not verify recovery or predict broken relations.

### Incoming references before deletion

In **Preview Deletion**, choose **Analyze Dependencies** to refresh all marks and find direct inbound table relations. The count is the number of source fields, including self-references and conditional links. **Refresh Preview** repeats the analysis. Open **View Dependencies** to see which sources are unmarked, selected, empty, blocked or unavailable. Check other companies separately for shared data.

For an unmarked source, **Show Affected Records** scans the visible rows in this company on demand. Each row shows the source record key and the value linking it to the marked table. For example, two orders for one customer show distinct document numbers and the same customer number. This can take time on large tables. Blank text and null GUIDs are ignored. Conditions, alternatives, composite keys and unsupported types require manual review. The analysis cannot predict trigger effects, indirect links, hidden records or references implemented only in code.

During analysis, a progress dialog shows the source table ID, the number of relations checked and the percentage complete. Close **Affected Records** to return to **Direct Dependencies**. Select one or more rows and choose **Add Selected Tables to Deletion List**. The confirmation lists each new source table once and explains which sources were skipped. For example, when Customer is marked, choose the Customer No. field on Cust. Ledger Entry to see which entries would lose their customer link. Already marked tables are skipped. A later deletion affects every record in these tables, including unrelated records. Cancel to leave all marks unchanged. Review the expanded selection before deletion. The analysis itself never deletes records or changes profiles.

### Deletion profiles

On **Record Deletion**, run **Insert/Update Tables** in the target company, then open **Profiles** on the action bar. Choose **Apply Profile** directly. Select a code to see the description and table count, choose **Replace Selection** or **Add to Selection**, then confirm with **OK**. **Cancel** leaves your marks unchanged. A profile stores table identities across companies. The checkboxes it updates belong to the current company and are shared by its users. Applying a profile never deletes business data. Check the marks again immediately before using a deletion action.

| Starting profile | Suggested scope |
| --- | --- |
| GO-LIVE | All ten standard groups, including the groups below |
| FINANCE | Finance and ledger tables |
| SALES | Sales documents and history |
| PURCHASE | Purchase documents and history |
| INVENTORY | Inventory transactions |

These are starting points. Review every table with the process owner. A profile does not check whether a group is sufficient for a go-live or whether dependent records will remain. Run **Check Table Relations** separately.

- **Generate Profile** creates a fresh selection from one of the ten existing suggestion groups or from all groups. The generator skips temporary and non-normal tables. It does not change marks. Standard profiles are populated on installation and upgrade, preserving existing codes.
- **Save as Profile** captures all checked tables, including those hidden by page filters. **Update Profile** replaces a profile for every company after confirmation. Open **Manage Profiles** for validation, import, export and editing. Use **Copy Profile** to keep an independent variant. Open the card to edit the description or add and remove lines.
- **Validate** checks every table against the current installation and the company list. **Apply Profile** either replaces the full selection or adds the profile to it. Missing tables, protected tables and mismatched identities block application before marks change.
- **Export JSON** includes only format version 1, code, description and table identities (ID, object name and owning app ID). **Import JSON** creates a new code. Existing codes are rejected. Missing tables are retained for review. Resolve unavailable lines before applying. Review externally supplied profiles before use.

### 🗑️ Bulk Record Deletion
- Delete records from multiple tables simultaneously
- Organized by functional areas (Finance, Sales, Purchase, Inventory, etc.)
- Support for 200+ standard Business Central tables
- Option to run with or without table triggers
- **Deletion log**: every deletion is logged per table (number of records, trigger setting, user, time), see the "Deletion Log" action

### 🔍 Relationship Validation
- Checks existing table relationships on request before deletion
- Identifies records that would cause orphaned data
- Displays validation errors for review before proceeding
- Prevents accidental data integrity issues
- Relations to system tables and to tables that cannot be opened (e.g. CRM, external) are skipped

### 🛡️ Built-in Safeguards
- **Production lock**: deletion is refused in a Business Central online **production** environment (sandboxes and on-premises installations are not blocked)
- **Protected tables**: the tool's own tables (Record Deletion, Record Deletion Log, Record Deletion Rel. Error, Table Backup, Record Anonymization Field, Record Anonymization Setup) and system tables are never offered, suggested or deleted. If one of them is flagged anyway, the deletion stops before anything is touched

### 💾 Comprehensive Backup System
- **Automatic backup prompts** before deletion operations; the backups are saved before the deletion starts, so they are kept even if the deletion fails
- **Three backup types**: JSON Export, Snapshot, Full Backup (Snapshot and Full Backup currently use the same JSON-based storage as JSON Export)
- **JSON-based storage** for easy portability and inspection; large tables are written record by record, not held in memory as a whole
- **Filtered backups**: back up only some records, with the filter set in the standard filter dialog
- **One-click restore** to recover deleted data
- **Export/Import** backup files for archival or transfer
- **Backup metadata** tracking (user, date/time, operation type)
- **Note**: Only a fixed set of field types can be backed up (numbers, text, dates/times, GUID, options/enums, durations and date formulas). Fields with other types (BLOB, Media, MediaSet, RecordID, etc.) are skipped and cannot be restored. A confirmation is shown before backing up an affected table - once per table when creating a single backup, and once for the whole batch (listing all affected tables) when backing up multiple tables before a bulk deletion

### 🎯 Smart Table Suggestions
- Pre-configured suggestions for common deletion scenarios
- Grouped by functional areas:
  - Finance (G/L Entries, VAT, Bank, Fixed Assets)
  - Sales (Orders, Invoices, Shipments, Credit Memos)
  - Purchase (Orders, Invoices, Receipts)
  - Inventory (Item Ledger, Tracking, Journals)
  - Service Management
  - Warehouse Operations
  - Jobs & Time Sheets
  - Manufacturing
  - CRM & Marketing
  - Intercompany & Approvals
- Option to suggest unlicensed partner or custom tables

### 🕵️ Record Anonymization
- Replaces personal data (names, addresses, e-mail addresses, phone numbers, bank data) in a sandbox that was copied from production
- **Same original, same replacement**: within one run, equal values get the same replacement in every table ("Adatum Corporation" becomes e.g. `ANON-7F3A91C2` in the customer and in all posted invoices). The replacement is derived from a hash over a secret per-run value and the original, so it cannot be traced back, and a second run produces different replacements
- **Four methods**: Replacement Text (`ANON-` plus hash, cut to the field length), Blank, E-Mail (hash + `@example.com`, a domain reserved for examples), Digits (same length, digits only)
- **Suggest Fields** flags the name, address, contact, e-mail, phone and bank fields of customers, vendors, contacts, employees, customer/vendor bank accounts, ship-to and order addresses and of open, archived and posted sales and purchase documents
- **Field rules**: only Text and Code fields, no FlowFields, no obsolete fields, no primary key fields; Code fields with a table relation (e.g. Post Code) can only be blanked
- Blank values stay blank, triggers are not run, every table is logged in the "Record Deletion Log" with operation **Anonymization**
- **Automatic run after an environment copy** (optional): switch on "Anonymize on Environment Copy" in the "Record Anonymization Setup". When the environment is then copied to a sandbox, the flagged fields are anonymized in the new sandbox without user interaction (Business Central raises `OnClearCompanyConfig` of codeunit "Environment Cleanup" in the copy; a copy to a production environment is never anonymized)
- The same production lock and protected-table rules as for the deletion apply. No backup is taken before the run (it would contain the original data); if older backups of an affected table exist, a confirmation reminds you that they still hold the original values. If the change log is active for an affected table, a message after the run reminds you to delete the "Change Log Entry" table

## Installation

1. Download the latest `.app` file from the releases
2. Install via Business Central Extension Management:
   - Search for "Extension Management" in Tell Me
   - Click "Upload Extension"
   - Select the downloaded `.app` file
3. Grant the "Record Deletion" permission set to users who need access

## How to Use

### Basic Workflow

1. **Open the Record Deletion page**
   - Search "Record Deletion" in Tell Me (Alt+Q)
   - Or navigate via Extension Management

2. **Insert/Update Tables**
   - Click "Insert/Update Tables" to populate the list of available tables
   - This scans your Business Central environment for tables

3. **Suggest Records to Delete**
   - Click "Suggest Records to Delete" for standard BC tables
   - Or "Suggest Unlicensed Partner or Custom Records" for custom tables
   - Review the list and manually check/uncheck the "Delete Records" field

4. **Check Table Relations (Recommended)**
   - Click "Check Table Relations" to validate data integrity
   - Review any errors in the "No. of Table Relation Errors" column
   - Click the number to see detailed error messages
   - Fix issues or proceed with caution

5. **Create Backup (Optional but Recommended)**
   - Click "Manage Backups" to open the "Table Backup List" page
   - Click "Create Backup" to manually backup specific tables
   - To back up only some records, enable "Use Filter" and choose the assist-edit button of "Filter View" to set the filter on the table's fields; "Use Filter" without a filter is rejected
   - Or let the deletion process prompt you automatically

6. **Delete Records**
   - Click "Delete Records (no trigger!)" for faster deletion
   - Or "Delete Records (with trigger!)" to execute table triggers
   - **You will be prompted to create a backup** - highly recommended!
   - Confirm the deletion operation
   - Click "Deletion Log" afterwards to see which tables had how many records deleted

### Anonymizing Records in a Sandbox

1. Open "Record Anonymization Fields" (Tell Me, or the "Anonymization" action on the Record Deletion page)

   ![Anonymization action on the Record Deletion page](images/RecordDeletionAnonymizationAction.png)

2. Click "Suggest Fields" and review the list: add fields, remove fields, change the method or clear the "Anonymize" flag

   ![Record Anonymization Fields after Suggest Fields](images/AnonymizationFields.png)

3. Click "Anonymize Records" and confirm. The run is refused in a production environment. All selected tables and their log entries share the transaction of the caller for this company. If the run fails before commit, the changes roll back. Correct the cause and restart the entire run. No resume token or secret is stored. Schedule large runs during a quiet period because locks and transaction log usage can grow until completion. This does not undo earlier successful runs or repair partial runs from older releases. The same behavior applies to each company during automatic sandbox cleanup.

   ![Anonymization actions](images/AnonymizationActions.png)

4. Check the "Log" action: one entry per table with operation Anonymization and the number of changed records
5. Optional: open "Setup" and switch on "Anonymize on Environment Copy" so that every future copy of this environment to a sandbox is anonymized automatically (the field list is copied together with the data)

   ![Record Anonymization Setup](images/AnonymizationSetup.png)

### Restoring Deleted Data

1. Search "Table Backup List" in Tell Me
2. Find the backup you want to restore (use filters if needed)
3. Click "Restore Backup"
4. Confirm the restoration
5. Review the result. Existing records stay unchanged. Duplicate keys and failed inserts count as failures.

#### Backup compatibility

The tool checks the JSON structure, key fields and text lengths before inserting records. Version 2 also checks table ID, record count, field names and field conversions. These checks do not run insert triggers or predict duplicate keys.

New files contain `formatVersion`, `tableId`, `records` and `recordCount`. Upgrade older installations before importing a version 2 file. Older JSON arrays remain readable. Check the target table yourself for these files because they contain no table ID.

For ambiguous legacy values such as `1.234`, choose the decimal separator used when creating the backup. A decimal point means 1.234, a decimal comma means 1234. This choice applies to the whole restore. Cancel if unsure. Unattended restores stop on ambiguity. For other regional values and option captions use the original session region and language. A conversion failure in a legacy record now counts as a failed record instead of silently inserting a default value.

### Managing Backups

- **View Backup Data**: Inspect the JSON content of any backup
- **Export Backup**: Download backup as a JSON file for archival ("Export to File")
- **Import Backup**: Upload previously exported backup files ("Import from File")
- **Delete Old Backups**: Remove backups older than 30 days

## Screenshots

### Main Record Deletion Page
![Extension Page](images/ExtensionPage.png)

### Tell Me Integration
![Tell Me](images/TellMe.png)

### Records Overview
![Overview Records](images/OverviewRecords.png)

### Record Anonymization Fields
![Record Anonymization Fields](images/AnonymizationFields.png)

## Technical Details

- **Platform**: Business Central v29.0+
- **Target**: Cloud
- **Object ID Range**: 50000-50099
- **Dependencies**: None (uses standard BC base app)
- **Namespace**: `RecordDeletionTool`

### Components

- **Tables**: Record Deletion, Record Deletion Log, Record Deletion Rel. Error, Table Backup, Record Anonymization Field, Record Anonymization Setup
- **Pages**: Record Deletion, Record Deletion Log, Record Deletion Rel. Error, Table Backup List, Table Backup Card, Create Table Backup, Record Anonymization Fields, Record Anonymization Setup
- **Codeunits**: Record Deletion Mgt., Table Backup Mgt., Record Anonymization Mgt., Environment Copy Anonymization
- **Enums**: Backup Type, Backup Operation Type, Anonymization Method, Record Deletion Log Operation
- **Permission Set**: Record Deletion (assignable)

## Development & Testing

The repository is split into two sibling AL projects:

- **`app/`**: the main extension described above (id range 50000-50099).
- **`test/`**: a separate AL test app (id range 60000-60049) with an automated test suite built on the AL Test Toolkit (`Library Assert`), covering backup creation/restore (all backup types and field types), the deletion log, the deletion/relation-check logic and the anonymization (replacement rules, field validation, log, environment copy switch).

To work on this repo:

1. Open **`Record-Deletion-Tool.code-workspace`** in VS Code (multi-root workspace covering both `app/` and `test/`).
2. Run **AL: Download Symbols** for both projects.
3. Build both projects, publish `app/` first, then `test/` (it depends on the main app).
4. Run the automated tests via the AL Test Tool (Test Explorer) or **AL: Run All Tests**.

See [.github/copilot-instructions.md](.github/copilot-instructions.md) for detailed architecture notes and testing conventions.

## Best Practices

✅ **DO:**
- Always create backups before major deletion operations
- Test in a sandbox or test environment first
- Review table relationship errors before deleting
- Use "Check Table Relations" to validate data integrity
- Keep important backups exported to external storage
- Document why records were deleted (use backup descriptions)

❌ **DON'T:**
- Delete records in production without thorough testing
- Ignore relationship validation errors
- Delete system tables or master data without careful consideration
- Forget to verify restore functionality works before large deletions

## Troubleshooting

**Q: "No tables appear after clicking Insert/Update Tables"**  
A: Ensure you have proper permissions and the extension is fully installed.

**Q: "Table relation errors prevent deletion"**  
A: Review the errors by clicking on the error count. You may need to delete related records first or proceed with caution.

**Q: "Backup restoration fails"**  
A: Check that the table structure hasn't changed since the backup was created. Some records may fail if validation rules have been added.

**Q: "A field is empty after restoring a backup"**  
A: Fields with unsupported types (BLOB, Media, MediaSet, RecordID, etc.) are skipped during backup and cannot be restored. This is expected for any table containing such fields.

**Q: "Records cannot be deleted in a production environment"**  
A: By design. The tool refuses to delete in a Business Central online production environment. Use a sandbox (for example a copy of production) instead.

**Q: "Deletion is very slow"**  
A: Use "Delete Records (without Trigger)" for faster deletion. Triggers can significantly slow down bulk operations.

## Credits

Created in 2020 for Business Central by **Waldemar Brakowski**

### Original Project
This is an enhanced rebuild of the original record deletion tool by **Olof Simren**.  
You can find his explanations for the initial project on his blog:  
http://www.olofsimren.com/record-deletion-tool-for-dynamics-nav-2015/

### Enhancements
- Comprehensive backup/restore system with JSON serialization
- Relationship validation before deletion
- Support for BC Cloud (v27.0+)
- Modern AL patterns and code quality standards
- Enhanced user experience with progress dialogs
- Extensive table coverage across all BC functional areas
- Automated test suite (separate `test/` AL app) covering backup/restore and deletion logic
- Record anonymization for sandboxes (manual run and automatic run after an environment copy)

## License

Free to use as you want. No warranty provided. Use at your own risk.

## Repository

GitHub: https://github.com/wbrakowski/Record-Deletion-Tool

## Contributing

Issues and pull requests are welcome! Please test thoroughly before submitting changes, including running the automated test suite in `test/` (see [Development & Testing](#development--testing)).

## Upgrading to 1.2.0.0

The upgrade migrates Anonymization Method 0 (Replacement Text) to 4 and Record Deletion Log Operation 0 (Deletion) to 2 in each company. Zero is now empty. Other numbers and field defaults are unchanged. Recompile dependent extensions and update numeric mappings before deployment. Use a data upgrade for existing installations.
