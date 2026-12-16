// Standalone verification script for P1 SQL migration (009_p1_realtime_and_draft_cleanup.sql).
// Run: node tool/test_p1_migrations.mjs
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), '..');

function readProjectFile(relativePath) {
  const fullPath = resolve(rootDir, relativePath);
  assert.ok(existsSync(fullPath), `Missing required file: ${relativePath}`);
  const content = readFileSync(fullPath, 'utf8').replaceAll('\r\n', '\n');
  assert.ok(content.trim().length > 0, `File must not be empty: ${relativePath}`);
  return content;
}

function stripLineComments(sql) {
  return sql
    .split('\n')
    .filter((line) => !line.trim().startsWith('--'))
    .join('\n')
    .trim();
}

function extractDoBlock(sql, label) {
  const match = sql.match(/\bdo\s+\$\$[\s\S]*?\$\$\s*;/i);
  assert.ok(match, `${label}: expected DO $$ ... $$; block not found`);
  return match[0];
}

function extractFunctionBlock(sql, qualifiedName) {
  const escaped = qualifiedName.replaceAll('.', '\\.');
  const pattern = new RegExp(
    `create\\s+or\\s+replace\\s+function\\s+${escaped}\\s*\\([\\s\\S]*?as\\s+\\$\\$[\\s\\S]*?\\$\\$\\s*;`,
    'i',
  );
  const match = sql.match(pattern);
  assert.ok(match, `Expected function definition not found: ${qualifiedName}`);
  return match[0];
}

function verifyCommonMigrationStructure(sql, label) {
  const stripped = stripLineComments(sql);
  assert.match(stripped, /^begin\s*;/i, `${label}: must start with begin;`);
  assert.match(stripped, /commit\s*;$/i, `${label}: must end with commit;`);
  assert.match(
    stripped,
    /notify\s+pgrst\s*,\s*'reload schema'\s*;\s*(?:commit\s*;)?$/i,
    `${label}: must end with notify pgrst, 'reload schema'; before commit;`,
  );

  const dollarDelimiters = sql.match(/\$\$/g) ?? [];
  assert.ok(
    dollarDelimiters.length >= 2 && dollarDelimiters.length % 2 === 0,
    `${label}: unbalanced $$ dollar-quote delimiters (found ${dollarDelimiters.length})`,
  );
}

const checks = [];
function pass(label) {
  checks.push(label);
  console.log(`PASS: ${label}`);
}

// ---------------------------------------------------------------------------
// 1. Verify common structure of 009_p1_realtime_and_draft_cleanup.sql
// ---------------------------------------------------------------------------
const m009Path = 'supabase/migrations/009_p1_realtime_and_draft_cleanup.sql';
const m009 = readProjectFile(m009Path);
verifyCommonMigrationStructure(m009, m009Path);
pass('009: file exists, non-empty, begin/commit wrapped, reload schema present, balanced $$');

// ---------------------------------------------------------------------------
// 2. Verify supabase_realtime publication block
// ---------------------------------------------------------------------------
const realtimeBlock = extractDoBlock(m009, '009');

assert.match(
  realtimeBlock,
  /from\s+pg_publication\b[\s\S]*?pubname\s*=\s*'supabase_realtime'/i,
  '009: realtime publication block must check pg_publication for supabase_realtime',
);
assert.match(
  realtimeBlock,
  /create\s+publication\s+supabase_realtime\s*;/i,
  '009: realtime publication block must create supabase_realtime when missing',
);
assert.match(
  realtimeBlock,
  /from\s+pg_publication\b[\s\S]*?pubname\s*=\s*'supabase_realtime'[\s\S]*?\bpuballtables\b/i,
  '009: realtime publication block must guard against puballtables',
);
assert.match(
  realtimeBlock,
  /from\s+information_schema\.tables\b[\s\S]*?table_schema\s*=\s*'public'[\s\S]*?table_type\s*=\s*'BASE TABLE'/i,
  '009: realtime publication block must check information_schema.tables for public BASE TABLE',
);
assert.match(
  realtimeBlock,
  /from\s+pg_publication_tables\b[\s\S]*?pubname\s*=\s*'supabase_realtime'[\s\S]*?schemaname\s*=\s*'public'/i,
  '009: realtime publication block must check pg_publication_tables idempotently',
);
assert.match(
  realtimeBlock,
  /alter\s+publication\s+supabase_realtime\s+add\s+table\s+public\.%I/i,
  '009: realtime publication block must add missing tables via alter publication',
);
pass('009: supabase_realtime block checks pg_publication, puballtables, information_schema.tables, pg_publication_tables');

const requiredRealtimeTables = [
  'campaigns',
  'donations',
  'profiles',
  'disbursements',
  'campaign_updates',
  'fund_usage_reports',
  'campaign_reviews',
  'campaign_beneficiaries',
  'campaign_documents',
  'campaign_drafts',
  'campaign_goods_needs',
  'goods_donations',
  'goods_handovers',
  'goods_distributions',
  'goods_distribution_items',
  'goods_delivery_reports',
  'user_badges',
];

const arrayMatch = realtimeBlock.match(/array\s*\[([\s\S]*?)\]/i);
assert.ok(arrayMatch, '009: realtime publication block must define an array[...] of tables');
const declaredTables = [...arrayMatch[1].matchAll(/'([a-z_][a-z0-9_]*)'/gi)].map((m) =>
  m[1].toLowerCase(),
);
const declaredSet = new Set(declaredTables);
assert.equal(
  declaredSet.size,
  declaredTables.length,
  '009: realtime publication table list must not contain duplicates',
);
for (const table of requiredRealtimeTables) {
  assert.ok(
    declaredSet.has(table),
    `009: realtime publication table list is missing required table: ${table}`,
  );
}
pass(`009: supabase_realtime publication includes all ${requiredRealtimeTables.length} required tables`);

// ---------------------------------------------------------------------------
// 3. Verify public.submit_campaign(p_campaign_id uuid)
// ---------------------------------------------------------------------------
const submitCampaign = extractFunctionBlock(m009, 'public.submit_campaign');

assert.match(
  submitCampaign,
  /create\s+or\s+replace\s+function\s+public\.submit_campaign\s*\(\s*p_campaign_id\s+uuid\s*\)/i,
  '009: submit_campaign must accept (p_campaign_id uuid)',
);
assert.match(
  submitCampaign,
  /\bsecurity\s+definer\b/i,
  '009: submit_campaign must declare security definer',
);
assert.match(
  submitCampaign,
  /\bset\s+search_path\s*=\s*''/i,
  "009: submit_campaign must declare set search_path = ''",
);
pass('009: submit_campaign(p_campaign_id uuid) uses security definer and set search_path');

assert.match(
  submitCampaign,
  /itsbisa_private\.is_verified_user\s*\(\s*\)/i,
  '009: submit_campaign must validate itsbisa_private.is_verified_user()',
);
assert.match(
  submitCampaign,
  /v_profile\.payout_method/i,
  '009: submit_campaign must validate payout_method for money campaigns',
);
assert.match(
  submitCampaign,
  /from\s+public\.campaign_goods_needs\b/i,
  '009: submit_campaign must validate campaign_goods_needs for goods campaigns',
);
assert.match(
  submitCampaign,
  /from\s+public\.campaign_beneficiaries\b/i,
  '009: submit_campaign must validate campaign_beneficiaries',
);
assert.match(
  submitCampaign,
  /from\s+public\.campaign_documents\b/i,
  '009: submit_campaign must validate campaign_documents',
);
assert.match(
  submitCampaign,
  /d\.document_type\s*=\s*'consent'/i,
  "009: submit_campaign must validate 'consent' document when not self",
);
pass('009: submit_campaign preserves all required validations (verified user, payout_method, goods_needs, beneficiaries, documents, consent)');

assert.match(
  submitCampaign,
  /update\s+public\.campaigns\s+set\s+status\s*=\s*'pending_review'\s+where\s+id\s*=\s*p_campaign_id\s*;/i,
  "009: submit_campaign must update public.campaigns status to 'pending_review'",
);
assert.match(
  submitCampaign,
  /to_regclass\s*\(\s*'public\.campaign_drafts'\s*\)\s+is\s+not\s+null[\s\S]*?delete\s+from\s+public\.campaign_drafts\s+where\s+owner_id\s*=\s*v_campaign\.owner_id\s+and\s+campaign_type\s*=\s*v_campaign\.campaign_type\s*;/i,
  '009: submit_campaign must atomically delete from public.campaign_drafts for (owner_id, campaign_type)',
);
pass("009: submit_campaign transitions status to 'pending_review' and atomically deletes campaign_drafts for (owner_id, campaign_type)");

const revokeStatements009 = [
  ...m009.matchAll(/revoke\s+all\s+on\s+function[\s\S]*?from\s+([^;]+);/gi),
];
assert.ok(
  revokeStatements009.some(
    (m) =>
      /public\.submit_campaign\s*\(\s*uuid\s*\)/i.test(m[0]) &&
      /\bpublic\b/i.test(m[1]) &&
      /\banon\b/i.test(m[1]) &&
      /\bauthenticated\b/i.test(m[1]),
  ),
  '009: submit_campaign(uuid) must be revoked from public, anon, authenticated',
);

const grantStatements009 = [
  ...m009.matchAll(/grant\s+execute\s+on\s+function([\s\S]*?)to\s+([^;]+);/gi),
];
const submitGrantTargets = grantStatements009
  .filter((m) => /public\.submit_campaign\s*\(\s*uuid\s*\)/i.test(m[1]))
  .flatMap((m) => m[2].split(',').map((role) => role.trim().toLowerCase()));
assert.deepEqual(
  submitGrantTargets,
  ['authenticated'],
  `009: submit_campaign(uuid) must be granted execute ONLY to authenticated, got: ${submitGrantTargets.join(', ')}`,
);
pass('009: submit_campaign(uuid) revokes public/anon/authenticated and grants execute to authenticated');

console.log(`\nALL ${checks.length} P1 MIGRATION CHECKS PASSED.`);
