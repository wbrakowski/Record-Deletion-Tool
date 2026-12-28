# Changelog

All notable changes to the Record Deletion Tool are documented in this file. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.3.0.0] - Unreleased

### Added

- Show the record key and reference value in each affected row instead of a repeated field caption.
- Explain why a field cannot be checked automatically. List unavailable sources separately before adding eligible tables to the deletion list.
- Analyze incoming references, inspect matching records and add multiple selected source tables to the deletion list after one confirmation. A progress dialog tracks the analysis.

- Preview Deletion shows counts, shared tables, effective delete permissions, backup timestamps and field limitations without changing data.

- Added a Profiles action group on Record Deletion. Apply, save, update and generate profiles directly. The apply dialog previews the description and table count and offers replace or add.

- Added shared deletion profiles, five starting profiles, a generator based on the existing ten suggestion groups, and JSON import and export.
- Added validation before applying a selection, protection of both profile tables, and German and Spanish translations.

### Changed

- The upgrade migrates Anonymization Method 0 (Replacement Text) to 4 and Record Deletion Log Operation 0 (Deletion) to 2 in each company. Zero is now empty. Other numbers and field defaults are unchanged. Recompile dependent extensions and update numeric mappings before deployment. Use a data upgrade for existing installations.

### Fixed

- An interrupted anonymization rolls back changes and log entries for the whole run in the current company. Restart the run after correcting the error.

### Changed

- Validate version 2 JSON backups before import and restore. Keep legacy arrays readable and prompt for ambiguous decimal separators. Multi-line imports, large integers, durations, date formulas, closing dates and legacy option captions are supported.
- Handle backup confirmations and messages in automated tests. Keep the original table and object IDs.

## [1.1.0.0] - 2026-12-01

### Added

- Added a Profiles action group on Record Deletion. Apply, save, update and generate profiles directly. The apply dialog previews the description and table count and offers replace or add.

- Record anonymization for sandboxes: the page **Record Anonymization Fields** (action **Anonymization** on the Record Deletion page) lists the fields whose values are replaced. **Suggest Fields** flags the name, address, contact, e-mail, phone and bank fields of customers, vendors, contacts, employees, customer and vendor bank accounts, ship-to and order addresses and of open, archived and posted sales and purchase documents. **Anonymize Records** replaces the values with the methods Replacement Text (`ANON-` plus a hash), Blank, E-Mail (hash plus `@example.com`) or Digits (same length). Within one run the same original value gets the same replacement in every table; the replacement is derived from a secret value per run and cannot be traced back. Only Text and Code fields outside the primary key are allowed, Code fields with a table relation can only be blanked. The run is refused in a Business Central online production environment, is committed per table and is logged per table in the Record Deletion Log with the operation Anonymization. Before the run the app warns about existing backups of the affected tables, after the run about change log entries that still hold the original values.
- Automatic anonymization after an environment copy (Business Central online): the setup **Record Anonymization Setup** with the switch **Anonymize on Environment Copy**. The app subscribes to `OnClearCompanyConfig` of codeunit "Environment Cleanup" and anonymizes the new sandbox without user interaction; a copy to a production environment is never anonymized.
- Field **Operation** (Deletion, Anonymization) in the Record Deletion Log.
- Test codeunit `RecordAnonymizationMgt Test` (object ID 60002).

### Changed

- The protected tables of the tool include the new tables `Record Anonymization Field` and `Record Anonymization Setup`.
- The obsolete values Before Modification and Scheduled Backup of the enum Backup Operation Type carry this version as obsolete tag.

## Earlier releases (1.0.0.0)

- Bulk deletion of records from many tables at once, with suggestions for the transactional tables of all functional areas and for unlicensed partner or custom tables, with or without table triggers.
- Table relation check that finds records referring to related records that do not exist.
- Table backups in JSON format with restore, filtered backups, export and import, created automatically before a deletion.
- Deletion log per table.
- Production lock for Business Central online, protected tables of the tool and the system.
- Namespaces for BC 29, automated test app under `test/`.
