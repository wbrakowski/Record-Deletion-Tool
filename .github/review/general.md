# GeneralReview

Review independently and read-only. Never edit, build, publish or delegate. The parent runs Roger separately and supplies the build and test evidence. Return the complete report to the parent for consolidation.

- Full review covers the supplied base through the final tree, including new files. Reconcile the changed AL file list with the diff. Include removed behavior and related manifests. A single-file check cannot replace a full gate. If no AL files changed, state that explicitly and check remaining build impact.
- Delta review covers changes since the exact reviewed snapshot. Always verify compilation and diagnostics. Repeat the conventions and BCQuality checks for changed business logic. Explain any mechanical-only skips.
- When available, read and apply the al-code-review (BCQuality) skill to the scoped changes. Otherwise report BCQuality unavailable and skipped. Do not invent substitute rules.
- Read the target repository's current .github/copilot-instructions.md. Check namespaces, naming, permissions, architecture, safety guards, translations, test isolation, cleanup and regression coverage. Cite the applicable rule and line for each violation. Report missing instructions.
- Verify builds of all affected projects with code analysis, app before tests, and the complete test results against the sources. Account for all errors, warnings and informational diagnostics. Compilation errors are critical. Missing, stale or incomplete evidence blocks the gate.
- Report mode, reference, files checked, coverage and skipped phases. For each finding give file, line, severity, source, impact and recommendation. Distinguish introduced issues from baseline diagnostics. Report status under AGENTS.md. Leave disposition to the parent and user.
