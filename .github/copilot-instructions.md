# Record Deletion Tool - Copilot Instructions

## Project Overview
Business Central AL extension (v29.0, Cloud target) that enables bulk deletion of records across multiple tables with relationship validation and backup capabilities, plus anonymization of personal data in sandboxes. Built on Olof Simren's original tool, enhanced with comprehensive backup/restore system.

## After Every Change: Sibling Tool, Repository List, Blog
This tool has an OnPrem sibling with the same core features: **Admin-Toolbox-OnPrem** (`C:\Users\walde\Documents\AL\Github\Admin-Toolbox-OnPrem`, codeunit `AdminToolMgt`). After finishing any change here, always ask the user:
1. Should the same change go into Admin-Toolbox-OnPrem as well? (And the other way round when working there.)
2. If it is a significant new feature: update the tool's description in **Most-Useful-BC-Repositories** (`C:\Users\walde\Documents\AL\Github\Most-Useful-BC-Repositories\README.md`, section "Record-Deletion-Tool").
3. If it is a significant new feature: offer a blog post on the GitHub Pages blog (`C:\Users\walde\Documents\navinsights`, Hugo, `content/posts/<slug>.html`, deploys on push to `main`). Match the existing writing style: English, first person, short paragraphs, practical, HTML body in the WordPress block style of the existing posts (see `al-reports-dont-have-to-be-painful-10-tips-tricks-that-save-time-and-sanity.html`). Always let the user approve the draft before pushing.

## Public Repository: No Customer or Employer Internals
This repository is public. Nothing that belongs to a customer or to the author's employer may end up here, in any file (code, tests, comments, README, CHANGELOG, these instructions, commit messages, PR texts, screenshots):
- No customer names, employer names, project names, ticket numbers or names of people.
- No names, object IDs, table or field names of customer apps or of non-public partner apps; no table lists, profiles or rules written for them. Code and tests only refer to Microsoft standard objects and to this repo's own objects.
- No customer data, not even as test data or example values. Use `Test Buffer` and invented values.
- No internal paths, URLs, server, container or environment names.
- Anything customer-specific (for example profiles or settings for a customer app) lives as a configuration file outside this repo and is loaded at runtime. The repo only contains the generic mechanism.
- When a finding comes from customer work, describe it generically ("another app in the same id range") and leave out where it came from.

Before every commit, search the changed files for such names. If one is found, remove it and tell the user.

## Repo Layout
- **`app/`**: main app (`app/app.json`, `app/src/...`), id range 50000-50099, namespace `RecordDeletionTool`.
- **`test/`**: separate AL test app (`test/app.json`, `test/src/...`), id range 60000-60049, namespace `RecordDeletionTool.Test`, depends on `app` plus Microsoft's `Library Assert`/`Any` libraries.
- Both are true sibling folders under the repo root (neither is nested inside the other's directory tree), which is required so the AL compiler never merges their files/id ranges into a single project — see "Automated Testing" below for the history of why this matters.
- Open both together via **`Record-Deletion-Tool.code-workspace`** (multi-root workspace).

## Architecture & Data Flow

### Core Components
1. **Record Deletion System** (`RecordDeletion.Table.al`, `RecordDeletionMgt.Codeunit.al`)
   - Manages table selection and deletion workflow
   - Uses RecordRef/FieldRef for dynamic table operations
   - Validates table relationships before deletion to prevent orphaned records

2. **Backup System** (`TableBackup.Table.al`, `TableBackupMgt.Codeunit.al`)
   - JSON-based serialization of table data stored in BLOB fields
   - Three backup types: JSON Export, Snapshot, Full Backup (all use JSON internally; Snapshot additionally reserves a `Snapshot Table ID` that nothing else uses)
   - Operations tracked via `Backup Operation Type` enum (Manual, Before Deletion; `Before Modification` and `Scheduled Backup` are obsolete-pending because nothing creates them)
   - **Critical workflow**: Always create backup before deletion (integrated in `DeleteRecords()`)

3. **Deletion Log** (`RecordDeletionLog.Table.al`, page `Record Deletion Log`)
   - `PerformDeletion` inserts one log entry per table that actually had records (table, number of deleted records, RunTrigger, user, company, time); empty tables are not logged
   - Inserted in the deletion transaction, so a rolled-back deletion leaves no log entry
   - Field `Operation` (enum `Record Deletion Log Operation`: Deletion = 0, Anonymization) tells both features apart; `RecordDeletionMgt.InsertDeletionLog` is `internal` and takes the operation and the company name (the environment copy subscriber logs into the copied company via `ChangeCompany`, so `OnInsert` only fills `Company Name` when it is still blank)

4. **Relationship Validation** (`RecordDeletionRelError.Table.al`)
   - Scans Field table metadata for RelationTableNo/RelationFieldNo
   - Stores validation errors for user review before deletion
   - Skips problematic CRM/external table types (TableType::Normal only) as source and as relation target, and relations to system tables (>= 2000000000), which cannot be opened with the Cloud target (`RecordRef.Open` fails with "cannot open record N of datatype RecordRef when using the Cloud target")

5. **Record Anonymization** (`RecordAnonymizationField.Table.al`, `RecordAnonymizationSetup.Table.al`, `RecordAnonymizationMgt.Codeunit.al`, `EnvironmentCopyAnonymization.Codeunit.al`, pages `Record Anonymization Fields`/`Record Anonymization Setup`)
   - Table 50004 holds (Table ID, Field No., Method, Anonymize). `OnValidate` of Table ID/Field No./Method call `CheckTableAllowed`/`CheckFieldAllowed`; `PerformAnonymization` re-validates every flagged row, because rows can be written without validation
   - Field rules (`GetFieldRejectionReason`): Text/Code only, Class Normal, not obsolete, not `IsPartOfPrimaryKey`; a **Code** field with `RelationTableNo <> 0` only with method Blank (Text fields with a relation such as City or Sell-to Customer Name are lookup helpers and may be replaced). Table rules: not `IsTableProtected`, `IsNormalTable`
   - Replacement (`GetReplacementValue`): blank stays blank; otherwise SHA-256 (`Cryptography Management.GenerateHash`) over a per-run salt (`NewRunSalt`, GUID + time, memory only) plus the upper-cased original, so equal values map to the same replacement within a run and differently across runs. Methods: Replacement Text = `ANON-` + up to 16 hash chars (hash only if the field is shorter than 13), E-Mail = up to 16 lower-cased hash chars + `@example.com`, Digits = same length, hex digit mod 10, Blank. Code fields get upper case, everything is cut with `CopyStr`
   - Run (`PerformAnonymization(CompanyName, CommitPerTable)`): one `RecordRef` loop per table with `UpdLock`, `Modify(false)`, progress dialog every 100 records, one log entry per table with the number of *changed* records, `Commit()` after each table when `CommitPerTable` is true (the UI and the environment copy pass true, tests pass false). `AnonymizeRecords()` is the confirm-gated UI entry: production lock, confirm, `ConfirmExistingBackups` (older backups still hold the original data), run, then `WarnAboutChangeLogEntries` (change log entries written during the run hold the original values)
   - `SuggestFields()` = 10 area helpers (`SuggestCustomerFields`, `SuggestVendorFields`, `SuggestContactFields`, `SuggestEmployeeFields`, `SuggestBankAccountFields` for customer+vendor bank accounts, `SuggestAddressFields` for ship-to+order addresses, `SuggestSalesHeaderFields`/`SuggestPurchaseHeaderFields` for open, archived and posted headers) that all go through `SuggestField(TableID, FieldNo, Method)`: skips fields missing in the table, downgrades Code+relation fields to Blank, skips rejected fields, keeps the method of an existing row
   - Codeunit 50003 subscribes to `"Environment Cleanup".OnClearCompanyConfig` (System Application, `internal` integration event, subscribable; the Base App's own `Environment Cleanup Subs` does the same) and calls `RunIfEnabled(CompanyName, DestinationEnv)`: only `DestinationEnv = Sandbox` and only when `Record Anonymization Setup`.`Anonymize on Environment Copy` is true in that company. Everything company-specific uses `ChangeCompany`/`RecordRef.Open(TableID, false, CompanyName)` because the event may fire outside the copied company
   - Codeunit 50002 lists the suggested tables with `m` in `Permissions` (posted documents cannot be modified by normal users); freely chosen other tables need the user's own modify permission

### Key Data Flow Pattern
```
User Action → InsertUpdateTables() → Populates Record Deletion table (skips protected tables, see below)
           → SuggestRecordsToDelete() → Sets "Delete Records" flags (11 helper procedures by BC area)
           → CheckTableRelations() → Validates foreign keys → Logs errors
           → DeleteRecords(RunTrigger) → CheckDeletionAllowed() → AskForBackup() → CreateBackupsForDeletion() → Commit() (only if backups were made) → PerformDeletion()
```

### Deletion Guards (`CheckDeletionAllowed`)
- Runs at the start of `DeleteRecords` (before any dialog) and again inside `CreateBackupsForDeletion` and `PerformDeletion`, so the `internal` test hooks cannot bypass it.
- `CheckNotProductionEnvironment`: errors when `Environment Information`.`IsSaaS()` and `IsProduction()`. On-premises installations cannot be told apart, so they are never blocked.
- `CheckFlaggedTablesAreDeletable`: errors (listing the tables) if any flagged table is protected. `IsTableProtected(TableID)` covers the tool's own tables (`Record Deletion`, `Record Deletion Log`, `Record Deletion Rel. Error`, `Table Backup`, `Record Anonymization Field`, `Record Anonymization Setup`) and the system range (`>= 2000000000`, see `SystemTableIdStart`). `InsertUpdateTables` and `SetSuggestedTable` skip protected tables as well.
- `CheckNotProductionEnvironment`, `IsTableProtected`, `IsNormalTable`, `InsertDeletionLog` and `AddToAffectedTablesText` are `internal` so that `Record Anonymization Mgt.` shares the same guards, log and message format instead of duplicating them.

## AL-Specific Patterns

### Namespaces (BC29+)
- All app files declare `namespace RecordDeletionTool;` (test app: `namespace RecordDeletionTool.Test;`) as the first line, per the AA0247 analyzer rule.
- Once a file declares a `namespace`, unqualified references outside that namespace tree need an explicit `using` statement (e.g. `using System.Reflection;`, `using System.Utilities;`, `using System.TestLibraries.Utilities;`, or `using RecordDeletionTool;` from the test app) — otherwise compilation fails with "X is missing"/"name does not exist". `using` statements must be alphabetically sorted (AA0477).

### RecordRef/FieldRef Dynamic Operations
- Use `RecordRef.Open(TableID)` for dynamic table access
- Use `RecordRef.ReadIsolation(...)` instead of deprecated `LockTable()`; pick the weakest level that fits (`ReadUncommitted` for display-only counts such as `CalcRecordsInTable`, `UpdLock` only when the rows are about to be modified)
- Always check `Get()` return values: `if not Rec.Get(...) then Error(...)`
- Set RunTrigger explicitly on all Insert/Modify/Delete operations: `.Insert(true)`, `.DeleteAll(false)`

### Code Quality Standards (Business Linter Corp)
- **Complexity thresholds**: Cyclomatic < 8, Cognitive < 15, Maintainability > 20
- **Refactoring pattern**: Split large procedures into focused helpers (see `SuggestRecordsToDelete()` → 11 area-specific procedures)
- **Variable ordering**: Record, Report, Codeunit, XmlPort, Page, Query, then RecordRef, FieldRef, Dialog, then primitives
- **Built-in methods**: Always use parentheses: `CompanyName()`, `IsEmpty()`, `Value()`, `Type()`, `Length()`, `Number()`, `Name()`
- **Confirmations**: Use `ConfirmManagement.GetResponseOrDefault()` instead of direct `Confirm()`
- **ToolTips**: Define on table fields only, not on page fields (LC0064); page actions and expression fields (e.g. `NoOfRecords`) carry their own ToolTip
- **Page actions**: Promote via `area(Promoted)` with `actionref` groups, never with the obsolete `Promoted`/`PromotedCategory`/`PromotedActionCategories` properties; use `Caption`, not `CaptionML`

### Critical LC Rules to Avoid
**FlowFields & Properties**
- LC0001: FlowFields must be Editable = false
- LC0019: Don't duplicate DataClassification on fields if set on table
- LC0042: Only use AutoCalcFields for FlowFields or Blob fields
- LC0064: All table fields must have ToolTip property
- LC0066: Don't duplicate ToolTip on both page and table fields
- LC0074: Set FlowFilter fields using filtering methods, not direct assignment

**Code Syntax & Best Practices**
- LC0004: Set DrillDownPageId and LookupPageId on tables used in list pages
- LC0005: Variable/method casing must match definition
- LC0010: Keep cyclomatic complexity < 8, maintainability > 20
- LC0015: All objects must be covered by permission sets
- LC0021: Use ConfirmManagement.GetResponseOrDefault() instead of Confirm()
- LC0023: Always provide DropDown and Brick fieldgroups on tables
- LC0024: Procedure declarations must not end with semicolon
- LC0031: Use ReadIsolation instead of deprecated LockTable()
- LC0035: Explicitly set AllowInCustomizations for fields omitted on pages
- LC0040: Explicitly set RunTrigger parameter on Insert/Modify/Delete
- LC0051: Don't assign text to target with smaller size (use CopyStr)
- LC0077: Always call methods with parentheses, even when no parameters
- LC0084: Check Get() return values: `if not Rec.Get(...) then Error(...)`
- LC0090: Keep Cognitive Complexity below threshold (typically 15)

**Data Operations**
- LC0008: Don't use filter operators in SetRange (use SetFilter instead)
- LC0032: Clear(All) doesn't affect single instance codeunit globals
- LC0044: Tables coupled with TransferFields must have matching fields
- LC0050: SetFilter with unsupported operator in filter expression
- LC0068: Missing permission to access tabledata (add to Permissions property)
- LC0075: Correct number/type of arguments in .Get() method
- LC0078: Temporary records should not trigger table triggers
- LC0081: Use Rec.IsEmpty() instead of Rec.Count() = 0

**Labels & Text**
- LC0016: All objects/fields need Caption property
- LC0026: ToolTip must end with a dot
- LC0036: ToolTip should start with "Specifies"
- LC0037: Don't use line breaks in ToolTip
- LC0038: ToolTip should not exceed 200 characters
- LC0041: Empty Captions should be Locked
- LC0046: Labels with suffix Tok must be locked
- LC0047: Locked labels must have suffix Tok

**Modern AL Features**
- LC0043: Use SecretText for credentials and sensitive values
- LC0083: Use new Date/Time/DateTime methods for extracting parts
- LC0086: Use PageStyle datatype instead of string literals
- LC0087: Use IsNullGuid() to check for empty GUID values
- LC0088: Use enum instead of Option types when applicable

### FlowFields & Metadata
- FlowFields (CalcFormula) always require `CalcFields()` before accessing
- Table metadata queries: `Field.SetRange(Class, Field.Class::Normal)` and `Field.SetRange(ObsoleteState, Field.ObsoleteState::No)` to filter active fields
- AllObjWithCaption used for dynamic table name lookups

### Permission Model
- Permission sets must cover ALL extension objects (LC0015 enforcement)
- Pattern: `table "X" = X` (execute), `tabledata "X" = RIMD` (Read Insert Modify Delete)
- Codeunit Permissions property lists required tabledata access

## Development Workflows

### Build & Deploy
- AL extension auto-compiles on save (no manual build command needed)
- Deploy via F5 with launch.json configurations (OnPrem environments defined)
- Object ID range: 50000-50099 (`app/app.json`)

### Manual Testing Pattern
- Manual testing via "Record Deletion" page (Tell Me: search "Record Deletion")
- Workflow: Insert/Update Tables → Suggest Records → Check Relations → Delete (with backup prompt; the "Deletion Log" action shows what was deleted)
- Restore from "Table Backup List" page (also reachable via the "Manage Backups" action)

### Automated Testing (AL Test Toolkit)
- Tests live in a **separate AL app** under `test/` (own `app.json`, `id`, `idRanges 60000-60049`), depending on the main app plus Microsoft's `Library Assert` and `Any` test libraries.
- The main app used to live directly at the repo root with `test/` nested inside it, which made the AL compiler's default build (e.g. `Ctrl+Shift+B`) recursively merge `test/`'s files into the main app's project — its object IDs then collided with the main app's `50000-50099` range and `Library Assert` couldn't resolve. Moving the main app into its own `app/` folder (sibling to `test/`, not a parent of it) fixes this permanently, regardless of which folder/workspace is open.
- Open both projects together via the **`Record-Deletion-Tool.code-workspace`** multi-root workspace file for convenience (IntelliSense across both, easy access to both Test Explorers) — this is no longer required to avoid the id-range merge bug, but is still the recommended way to work in this repo.
- After opening the workspace file, run `AL: Download Symbols` for both projects (or use `al_downloadsymbols`) before building/running tests. Build with `al_build scope='all'`, then publish each project separately (`al_publish`, focusing `app/app.json` then `test/app.json` first).
- Test codeunits use `Subtype = Test;`, `[Test]` procedures, and `Codeunit "Library Assert"` (`Assert.AreEqual`, `Assert.IsTrue`, `Assert.RecordCount`, `Assert.AreNotEqual`, ...) for assertions. `TestPermissions = Disabled` is used to avoid unrelated permission-set setup for these focused unit tests.
- Test files declare `namespace RecordDeletionTool.Test;` and need `using RecordDeletionTool;` (for main-app types like `Table Backup Mgt.`, `Record Deletion Mgt.`, `Table Backup`, `Record Deletion`) and `using System.TestLibraries.Utilities;` (for `Library Assert`).

**`internal` procedures exposed purely for testability** (all follow the same pattern: the public entry point is gated by `ConfirmManagement.GetResponseOrDefault(..., false)`, which always resolves to its default/no-op because `GuiAllowed()` is `false` during test execution — so tests call the underlying `internal` procedure directly, bypassing the interactive confirm dialog; each has an `internalsVisibleTo` entry in `app/app.json` pointing at the test app's id):
- `TableBackupMgt.RestoreFromJSON` (was `local`) — exercised by `RestoreBackup()` normally.
- `RecordDeletionMgt.CheckTableRelationsForTable` (was `local`) — exercised by `CheckTableRelations()` normally.
- `RecordDeletionMgt.PerformDeletion` (was `local`) — exercised by `DeleteRecords()` normally.
- `RecordDeletionMgt.CreateBackupsForDeletion` (was `local`) — exercised by `DeleteRecords()` normally.
- `RecordDeletionMgt.IsTableProtected` — pure predicate, exposed so the protection list can be asserted directly.
- `RecordAnonymizationMgt.PerformAnonymization(CompanyName, CommitPerTable)` — exercised by `AnonymizeRecords()` normally; tests pass `CommitPerTable = false`.
- `RecordAnonymizationMgt.SuggestField` — exposed so the suggestion rules can be asserted on `Test Buffer` instead of flagging real tables.
- `EnvironmentCopyAnonymization.RunIfEnabled(CompanyName, DestinationEnv)` — the event `OnClearCompanyConfig` belongs to the System Application and cannot be raised from a test, so the decision logic is tested directly.

**Safety guard for destructive tests**: `PerformDeletion` and `CreateBackupsForDeletion` iterate over **every** `"Record Deletion"` row with `Delete Records = true`, not just the test's own row. A test calling them directly could delete real data if the sandbox already has other tables flagged from earlier interactive use of the tool. Tests for these two procedures therefore start with:
  ```al
  RecordDeletion.SetRange("Delete Records", true);
  Assert.IsTrue(RecordDeletion.IsEmpty(), 'Aborting: another table is already flagged for deletion in this environment.');
  ```
  before setting up their own test data. Apply this same guard to any new test that calls one of these two procedures. The same applies to `PerformAnonymization` and `RunIfEnabled`: `RecordAnonymizationMgtTest.PrepareTestBufferRun` aborts when any `"Record Anonymization Field"` row has `Anonymize = true`.

- `test/src/table/TestBuffer.Table.al` (id 60000) is the shared dummy table for all test codeunits. It intentionally carries extra fields beyond simple round-trip data so relation-check tests have something to exercise: `"Related No."` (Code, self `TableRelation` to `"No."`) and `"Related System ID"` (Guid, self `TableRelation` to `SystemId`) — used to verify `CheckTableRelationsForTable` detects both Code-based and GUID-based dangling references while ignoring valid/blank ones. `"Related PK No."` (relation to the own primary key without a target field) and `"Related Special PK No."` (relation to `test/src/table/TestPKTarget.Table.al`, id 60001, whose primary key field name contains `( ) &`) cover the primary-key resolution in `GetPrimaryKeyFieldRef`. `"E-Mail"` (Text[80]), `"Phone No."` (Text[30]) and `"Short Code"` (Code[10]) exist for the anonymization methods E-Mail, Digits and the field-length cut.
- Current test codeunits: `TableBackupMgtTest` (id 60000) covers all 3 backup types (JSON Export, Snapshot, Full Backup), filtered backups, full round-trip restore across every field type (Integer/Decimal/Boolean/Date/Time/DateTime/Guid/Text), culture-invariant storage (stored JSON uses Format 9 text), locale-sensitive round-trip and legacy-value fallback on restore, `ViewBackupData`/`ExportBackupToFile` error guards (via `asserterror`), and `DeleteSnapshotTable`. `RecordDeletionMgtTest` (id 60001) covers `SetSuggestedTable` (incl. ignoring protected tables), `ClearRecordsToDelete`, `CalcRecordsInTable`, `CheckTableRelationsForTable` (Code, GUID and primary-key relations without an explicit target field, via `Test Buffer`.`"Related PK No."`/`"Related Special PK No."`; relations to system tables are skipped, with a smoke test running the check on one real standard table per system table it relates to, because system tables cannot be opened with the Cloud target), `PerformDeletion` (incl. the protected-table error and the deletion log entries, none for an empty table), `CreateBackupsForDeletion`, and `IsTableProtected`. `RecordAnonymizationMgtTest` (id 60002) covers the replacement rules (same original = same replacement, different across runs, field length, blank stays blank, E-Mail/Digits/Blank methods), the field validation (primary key, Code field with relation only Blank, protected table, protected table flagged without validation), the log entry with operation Anonymization (none when nothing changed), `SuggestField` and `RunIfEnabled` (setup off, production destination, sandbox run with `[TransactionModel(TransactionModel::AutoCommit)]` because the run commits per table).
- **Deliberately NOT covered**, with reasons — don't attempt to test these without discussing the tradeoff first:
  - `InsertUpdateTables()`, `SuggestRecordsToDelete()`, all 11 `SetSuggestedXTables()` helpers — scan/flag every table in the environment or a large hardcoded list; too slow/environment-dependent for a unit test.
  - `SuggestUnlicensedPartnerOrCustomRecordsToDelete`, `IsRecordInLicense`, `IsRecordStandardTable` — depend on the environment's license/permission data, not deterministic.
  - `DeleteRecords()`, `RestoreBackup()` (the public, confirm-gated entry points) — thin orchestration already covered by testing their internal building blocks directly.
  - `ViewRecords` — just calls `Hyperlink()`, nothing to assert.
  - The `FilterPageBuilder.RunModal()` dialog in the `Create Table Backup` page (`SelectFilter`) — interactive, not automatable. Only the non-interactive `TableBackupMgt.NormalizeFilterView` (sort-only view → empty text) is tested; its invalid-view error path (raised by `RecordRef.SetView`) is not, because the exact runtime error text was not verified.
  - `CheckNotProductionEnvironment` — `IsProduction()` is always `false` where tests run (sandbox), the blocking branch cannot be reached.
  - `AnonymizeRecords()`, `SuggestFields()`, `ClearFieldsToAnonymize()` and the 10 `SuggestXFields` helpers — confirm-gated orchestration or flagging of real tables; `SuggestField` and `PerformAnonymization` are tested instead. The real `OnClearCompanyConfig` event cannot be raised from a test; only `RunIfEnabled` is covered.
  - `WarnAboutChangeLogEntries` and `ConfirmExistingBackups` — UI-only (`GuiAllowed()`/confirm), verified manually.
  - The "composite primary key" fallback branch in `GetPrimaryKeyFieldRef` (`KeyRef.FieldCount() <> 1`, relation silently skipped) and the `SystemCreatedBy`/`SystemModifiedBy` skip branch in `CheckFieldRelation` — not reliably forceable/verifiable without live test execution (see session notes if picking this up).
  - The real `DownloadFromStream` success path in `ExportBackupToFile` — only the `Error(NoBackupDataErr)` guard clause is tested; behavior of an actual client download when `GuiAllowed()` is `false` wasn't empirically verified.
- **AL test pitfall**: inserting a record and then immediately calling code that does `CalcFields` on a Blob field (e.g. `ViewBackupData`, `ExportBackupToFile`) can fail with "The X does not exist" even though the row was just inserted — `Get()`/`Find()` right after `Insert()` do NOT fix this. Call `Commit();` right after `Insert()` before invoking the code under test. Whenever a test calls `Commit()`, it MUST also carry `[TransactionModel(TransactionModel::AutoCommit)]` on the `[Test]` procedure (default test transaction model is `AutoRollback`, which doesn't match a test that commits) — and still manually clean up the row afterwards, since `Commit()` breaks the automatic rollback isolation for that data.
- **AL test pitfall**: a bare `asserterror SomeCall();` only proves *some* error occurred, not the *expected* one — a regression that throws a different error (e.g. a permission error instead of the intended validation error) would still pass. Always follow `asserterror` with `Assert.ExpectedError('<exact error text>');` (or `ExpectedErrorCode`) to pin down which error was expected.
- Pattern for new tests: create isolated test data (prefer `Test Buffer` over real business tables), exercise the public/internal procedure, assert on the result, clean up inserted records (and any `Record Deletion`/`Record Deletion Rel. Error`/`Table Backup` rows created) at the end of the test.
- Run tests from VS Code using the AL Test Tool (Test Explorer) or `Ctrl+Shift+P` → `AL: Run Test`/`AL: Run All Tests` after publishing the test app to the sandbox in `test/.vscode/launch.json`. `AL: Run All Tests with Coverage` additionally reports which lines of the main app were exercised, at the cost of a slower run.
- **Running the tests with `Run-TestsInBcContainer` (BcContainerHelper)** executes them through the web client, so `GuiAllowed()` is `true` and every `ConfirmManagement.GetResponseOrDefault`/`Message` in the code under test fails with "Unhandled UI". 18 backup tests (those calling `CreateBackup(..., true)` or `RestoreFromJSON`) fail there for this reason only; they pass in the VS Code AL Test Tool. The anonymization and deletion tests have no dialogs and pass in both runners. If the container also hosts other apps in 60000-60049, build the test app from a copy with shifted object IDs (`C:\Users\walde\Downloads\rdt-container\publish-and-test.ps1` does +20000); never change the IDs in the repo.

### Debugging RecordRef Operations
- Enable SQL Information Debugger in launch.json (`enableSqlInformationDebugger: true`)
- Use breakpoints in RecordRef loops to inspect `FieldRef.Value()` and `RecordRef.GetPosition()`
- Check Table Metadata TableType before operations to avoid CRM connection errors

## Critical Conventions

### JSON Serialization (TableBackupMgt)
- Only Normal class fields, skip BLOB fields and Obsolete fields
- Text/Code values are written verbatim; every other supported type is written culture-invariant with `Format(Value, 0, 9)` (decimal with dot and no group separators, date as `yyyy-MM-dd`, DateTime as UTC, option/enum as ordinal) so a backup created under one regional setting restores under another
- Restore uses type-specific `Evaluate(Var, Text, 9)` first and falls back to plain `Evaluate(Var, Text)` for legacy backups written before invariant serialization (known limitation: a legacy decimal like `"1.234"` meaning 1234 in a dot-grouping locale is valid Format 9 and is read as 1.234)
- Progress dialogs update every 100 records (mod 100 check)
- The JSON array is streamed record by record into the BLOB `OutStream` (`WriteRecordsAsJSON`), never built as one `JsonArray`/`Text` in memory; the output equals `JsonArray.WriteTo()`. `Backup Size (KB)` is derived from the characters written (not bytes). Restore still reads the whole text via `ReadText`.

### Table Suggestion Organization
11 functional area procedures in RecordDeletionMgt:
- SetSuggestedFinanceTables() - G/L, VAT, FA, Bank ledgers
- SetSuggestedSalesTables() - Sales documents, shipments, invoices
- SetSuggestedPurchaseTables() - Purchase documents
- SetSuggestedInventoryTables() - Item ledger, tracking, journals
- SetSuggestedServiceTables() - Service orders, contracts
- SetSuggestedWarehouseTables() - Warehouse activities, receipts
- SetSuggestedJobTables() - Job ledgers, time sheets
- SetSuggestedManufacturingTables() - Production orders, capacity
- SetSuggestedCRMTables() - Opportunities, campaigns
- SetSuggestedOtherTables() - IC, approvals, assemblies

### Error Handling Workarounds
- Field IDs 124 filtered out for tables 5330/7200 to avoid "Table connection for table type CRM must be registered" error
- TableType::Normal filter on the source table and on the relation target prevents errors on external/virtual tables; relations to system tables (>= 2000000000) are skipped because they cannot be opened with the Cloud target

## Files of Interest
- `app/src/codeunit/RecordDeletionMgt.Codeunit.al`: main business logic (suggestions, relation check, deletion guards, backup-before-delete, deletion log), heavily refactored for maintainability
- `app/src/codeunit/TableBackupMgt.Codeunit.al`: Complete JSON backup/restore implementation with type handling
- `app/src/table/RecordDeletionLog.Table.al` / `app/src/page/RecordDeletionLog.Page.al`: log of deleted and anonymized records per table (field `Operation`)
- `app/src/codeunit/RecordAnonymizationMgt.Codeunit.al`: anonymization (field rules, hash-based replacement, run, field suggestions)
- `app/src/codeunit/EnvironmentCopyAnonymization.Codeunit.al`: subscriber to `"Environment Cleanup".OnClearCompanyConfig` for the automatic run after an environment copy
- `app/src/table/RecordAnonymizationField.Table.al` / `app/src/page/RecordAnonymizationFields.Page.al`: field list and actions (Suggest Fields, Clear Anonymize Flags, Anonymize Records, Setup, Log)
- `app/src/table/RecordAnonymizationSetup.Table.al` / `app/src/page/RecordAnonymizationSetup.Page.al`: switch "Anonymize on Environment Copy"
- `app/src/page/CreateTableBackup.Page.al`: backup dialog incl. the `FilterPageBuilder` filter selection
- `app/src/permissionset/RecordDeletion.PermissionSet.al`: Security model reference for all extension objects
- `app/app.json`: Platform 29.0, NoImplicitWith feature, Cloud target, `internalsVisibleTo` the test app
- `test/src/codeunit/TableBackupMgtTest.Codeunit.al` (id 60000): backup/restore tests (all backup types, all field types, filtered backups)
- `test/src/codeunit/RecordDeletionMgtTest.Codeunit.al` (id 60001): deletion/relation-check tests
- `test/src/codeunit/RecordAnonymizationMgtTest.Codeunit.al` (id 60002): anonymization tests
- `test/src/table/TestBuffer.Table.al` (id 60000): dummy table used by all test codeunits, with self-relation fields for relation-check tests and text fields for the anonymization methods
- `test/`: Separate AL test app (open via `Record-Deletion-Tool.code-workspace`), object ID range 60000-60049
