# Deletion preview and dependencies

Candidates for a later version, shared by Record-Deletion-Tool and Admin-Toolbox-OnPrem. No release commitment. See the [current workflow](README.md).

## Before adding features

- Collect feedback from real deletion previews. Can users identify the affected document and explain which rows a subsequent deletion would remove?
- Repeat the German and English web client check with Customer and Sell-to Customer No. Verify distinct document keys and customer numbers against the source data. Include multiple selections, already marked tables and cancellation. Confirm that adding a table includes unrelated rows and that cancelling leaves marks unchanged.
- Measure analysis time on large tables before considering performance changes. Record table sizes, relation counts and elapsed time.

## Candidates in priority order

1. **Explain the impact before adding tables.** Compare matched rows with total rows per table. Count each row once across selected fields. Show unknown when checks are incomplete. Keep full-table deletion explicit.
2. **Make manual checks easier.** For unsupported relations, show the exact reason and the table and field to inspect. Never present an unchecked relation as zero matches.
3. **Explore indirect dependencies on demand.** Start with a read-only second level. Show the path, stop cycles and distinguish possible relationships from verified matches. Do not mark additional tables automatically.

Before implementation, check the target Business Central version and both projects for existing functionality. Implement shared behavior once, adapt it to the other project and run both quality gates.
