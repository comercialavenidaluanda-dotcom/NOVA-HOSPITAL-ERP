# NOVA HOSPITAL ERP — Migration Recovery Workstream

Status date: 2026-12-07  
Target branch: `recovery/supabase-migration-ledger-20261207`  
Base branch: `main`

## Safety boundary

This workstream is isolated from `main`. No production database migration was applied, no Supabase schema/data was modified, and no Vercel deployment was triggered.

## Verified baseline

- Supabase migration ledger: 262 rows.
- GitHub `supabase/migrations` archive at the time of audit: 56 SQL files.
- Exact version+name matches: 25.
- Same-name entries with version drift: 27.
- Supabase ledger entries without a matching filename in the GitHub archive: 210.
- GitHub SQL files without a matching migration name in the ledger: 4.
- Every ledger row inspected has a non-empty `statements` array; no empty or NULL statement payloads were found.
- No rollback statements were recorded in the ledger.

## Recovery rules

1. Treat the Supabase migration ledger as evidence, not as permission to replay migrations.
2. Preserve each original version, name, and SQL statement byte-for-byte when exporting.
3. Do not rename or rewrite the 27 version-drift entries until their SQL contents have been compared.
4. Do not reapply the four GitHub-only files; their related structures were found in the live schema, but exact SQL equivalence has not been established.
5. Do not run `db push`, migration replay, schema reset, branch merge, or production deployment as part of archival recovery.
6. Any recovered SQL must be stored as an archive only and must not be treated as an executable deployment plan.

## Current checkpoint

The recovery branch has been created from `main` and its existence verified. The initial audit found the ledger counts above. An archival export is in progress under `recovery/migration-ledger/sql-archive/`. At this checkpoint, 82 of the 237 non-exact ledger entries (210 ledger-only + 27 version-drift) have been exported from the preserved Supabase `statements` payloads. These files are archival evidence only, not executable migration candidates. Content-level comparison of the 27 version-drift pairs remains pending.

## Required completion evidence

- Complete export of the 210 ledger-only records and 27 version-drift SQL payloads (237 files total).
- Content comparison for all 27 version-drift pairs.
- Content review of the four GitHub-only files against the actual ledger SQL and live schema.
- A machine-readable reconciliation report with per-file SHA-256 checksums.
- Draft pull request for review only; never merge automatically.
