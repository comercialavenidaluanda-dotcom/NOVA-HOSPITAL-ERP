# GitHub reconciliation — NOVA HOSPITAL ERP
Date: 2026-12-19
Status: inventory and preservation checkpoint; no production code merged.

## Safety checkpoint
- Default branch: main (left unchanged).
- Recovery branch: backup/pre-reconciliation-2026-12-19 (created from main).
- Working branch: reconciliation/github-audit-2026-12-19 (created from the recovery branch).
- No branches deleted, no force-pushes, no merges, and no deployment triggered by this work.

## Items requiring reconciliation
1. Migration history: previous audit observed a material difference between SQL migration files in GitHub and migration records in Supabase. Reconcile by exact version/name and SHA-256 content before applying or rewriting any migration.
2. OT-040 and OT-034: compare their migration inventories and reconciliation notes. Preserve both histories; do not overwrite payloads.
3. Psychology and HR: compare the production-workspaces and functional-workspaces branches and related PRs. Select changes by file-level review, not by branch age or commit count.
4. Pull requests: review PRs #79, #80, #81 and #82 for overlapping files, migration duplication, generated artifacts, security implications and test coverage.
5. Main protection: branch protection/ruleset state was not fully verifiable through the current GitHub connection. Do not assume protections are enabled.

## Proposed sequence
- Export/record current refs and commit SHAs for main and all candidate branches.
- Produce a migration manifest: version, filename, Git blob SHA, SHA-256 of decoded SQL, and matching Supabase migration version.
- Classify each migration as exact match, missing in GitHub, missing in Supabase, or same version/different content.
- Review the 29 reported divergent migration pairs individually; do not choose a winner automatically.
- Review RH/Psychology PR changes file-by-file and run available checks.
- Open focused pull requests into main only after the diff and tests are understood.
- Merge only after explicit review and successful required checks.

## Non-goals / safeguards
- No changes to Supabase schema or data.
- No production deployment.
- No merge to main in this checkpoint.
- No deletion or rewriting of existing branches or migration files.
- No secrets, credentials, patient data, or production records belong in this report.

## Evidence caveat
Counts and PR observations are a snapshot from the initial audit and must be refreshed against GitHub and Supabase before any migration reconciliation decision.
