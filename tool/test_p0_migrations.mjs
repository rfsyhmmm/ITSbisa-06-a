// Standalone verification script for P0 SQL migrations (007 & 008) and Supabase function config.
// Run: node tool/test_p0_migrations.mjs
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
// 1. Verify 007_lifecycle_reports_payments.sql
// ---------------------------------------------------------------------------
const m007Path = 'supabase/migrations/007_lifecycle_reports_payments.sql';
const m007 = readProjectFile(m007Path);
verifyCommonMigrationStructure(m007, m007Path);
pass('007: file exists, begin/commit wrapped, reload schema present, balanced $$');

const getMoneyCampaigns = extractFunctionBlock(m007, 'public.get_money_campaigns');
assert.match(
  getMoneyCampaigns,
  /c\.deadline\s*>\s*now\(\)/i,
  '007: get_money_campaigns must filter c.deadline > now()',
);
assert.match(
  getMoneyCampaigns,
  /c\.collected_amount\s*<\s*c\.target_amount/i,
  '007: get_money_campaigns must filter c.collected_amount < c.target_amount',
);
pass('007: get_money_campaigns filters deadline > now() and collected_amount < target_amount');

const closeDueCampaigns = extractFunctionBlock(m007, 'itsbisa_private.close_due_campaigns_impl');
assert.match(
  closeDueCampaigns,
  /p\.status\s*=\s*'pending'[\s\S]*?p\.expiry_time\s*<=\s*now\(\)/i,
  '007: close_due_campaigns_impl must select expired pending payment_transactions',
);
assert.match(
  closeDueCampaigns,
  /update\s+public\.payment_transactions[\s\S]*?set\s+status\s*=\s*'expire'/i,
  '007: close_due_campaigns_impl must update payment_transactions status to expire',
);
assert.match(
  closeDueCampaigns,
  /update\s+public\.donations[\s\S]*?set\s+status\s*=\s*'expired'/i,
  '007: close_due_campaigns_impl must update donations status to expired',
);
pass('007: close_due_campaigns_impl expires due pending transactions');

extractFunctionBlock(m007, 'public.cancel_pending_donation_local');
const revokeStatements007 = [...m007.matchAll(/revoke\s+all\s+on\s+function[\s\S]*?from\s+([^;]+);/gi)];
assert.ok(
  revokeStatements007.some(
    (m) =>
      /public\.cancel_pending_donation_local\s*\(\s*text\s*,\s*text\s*\)/i.test(m[0]) &&
      /\bpublic\b/i.test(m[1]) &&
      /\banon\b/i.test(m[1]) &&
      /\bauthenticated\b/i.test(m[1]),
  ),
  '007: cancel_pending_donation_local must be revoked from public, anon, authenticated',
);

const grantStatements007 = [...m007.matchAll(/grant\s+execute\s+on\s+function([\s\S]*?)to\s+([^;]+);/gi)];
const cancelGrantTargets = grantStatements007
  .filter((m) => /public\.cancel_pending_donation_local\s*\(\s*text\s*,\s*text\s*\)/i.test(m[1]))
  .flatMap((m) => m[2].split(',').map((role) => role.trim().toLowerCase()));
assert.deepEqual(
  cancelGrantTargets,
  ['service_role'],
  `007: cancel_pending_donation_local must be granted ONLY to service_role, got: ${cancelGrantTargets.join(', ')}`,
);
pass('007: cancel_pending_donation_local exists and is granted only to service_role');

assert.match(
  m007,
  /alter\s+table\s+public\.fund_usage_reports\s+drop\s+constraint\s+if\s+exists\s+fund_usage_reports_campaign_id_key\s*;/i,
  '007: must drop fund_usage_reports_campaign_id_key with if exists',
);
pass('007: drops fund_usage_reports_campaign_id_key with if exists');

const submitFundReport = extractFunctionBlock(m007, 'public.submit_fund_report');
assert.match(
  submitFundReport,
  /status\s+not\s+in\s*\(\s*'disbursed'\s*,\s*'reported'\s*\)/i,
  "007: submit_fund_report must allow ('disbursed', 'reported') statuses",
);
assert.match(
  submitFundReport,
  /sum\s*\(\s*r\.total_used\s*\)[\s\S]*?from\s+public\.fund_usage_reports/i,
  '007: submit_fund_report must compute cumulative reported amount',
);
assert.match(
  submitFundReport,
  /v_already_reported\s*>=\s*disb\.amount[\s\S]*?p_total_used\s*>\s*\(\s*disb\.amount\s*-\s*v_already_reported\s*\)/i,
  '007: submit_fund_report must enforce cumulative reported amount <= disb.amount',
);
pass('007: submit_fund_report supports multi-report and enforces cumulative cap <= disb.amount');

const getCampaignFundSummary = extractFunctionBlock(m007, 'public.get_campaign_fund_summary');
assert.ok(
  grantStatements007.some(
    (m) =>
      /public\.get_campaign_fund_summary\s*\(\s*uuid\s*\)/i.test(m[1]) &&
      /\bauthenticated\b/i.test(m[2]),
  ),
  '007: get_campaign_fund_summary must be granted to authenticated',
);
for (const forbiddenCol of ['account_number', 'bank_name', 'account_holder']) {
  assert.ok(
    !new RegExp(`\\b${forbiddenCol}\\b`, 'i').test(getCampaignFundSummary),
    `007: get_campaign_fund_summary must not expose sensitive column ${forbiddenCol}`,
  );
}
pass('007: get_campaign_fund_summary granted to authenticated and excludes bank/account columns');

// ---------------------------------------------------------------------------
// 2. Verify 008_goods_integrity.sql
// ---------------------------------------------------------------------------
const m008Path = 'supabase/migrations/008_goods_integrity.sql';
const m008 = readProjectFile(m008Path);
verifyCommonMigrationStructure(m008, m008Path);
pass('008: file exists, begin/commit wrapped, reload schema present, balanced $$');

const reviewGoods = extractFunctionBlock(m008, 'itsbisa_private.review_goods_donation_impl');
assert.match(
  reviewGoods,
  /from\s+public\.campaigns\s+c[\s\S]*?for\s+update\s*;/i,
  '008: review_goods_donation_impl must lock campaigns row',
);
assert.match(
  reviewGoods,
  /from\s+public\.campaign_goods_needs\s+n[\s\S]*?for\s+update\s*;/i,
  '008: review_goods_donation_impl must lock campaign_goods_needs row',
);
assert.match(
  reviewGoods,
  /if\s+p_approve\s+then[\s\S]*?v_campaign\.status\s*<>\s*'active'\s+or\s+v_campaign\.deadline\s*<=\s*now\(\)/i,
  '008: review_goods_donation_impl must check active status and deadline on approve',
);
assert.match(
  reviewGoods,
  /sum\s*\(\s*g\.quantity\s*\)[\s\S]*?g\.status\s+in\s*\(\s*'accepted'\s*,\s*'received'\s*\)[\s\S]*?v_committed\s*\+\s*v_goods\.quantity\s*>\s*v_need\.target_quantity/i,
  '008: review_goods_donation_impl must enforce accepted + received + quantity <= target_quantity',
);
pass('008: review_goods_donation_impl locks campaigns & needs, guards active+deadline, enforces quota');

const scheduleHandover = extractFunctionBlock(m008, 'itsbisa_private.schedule_goods_handover_impl');
assert.match(
  scheduleHandover,
  /v_campaign\.status\s+not\s+in\s*\(\s*'active'\s*,\s*'completed'\s*\)/i,
  "008: schedule_goods_handover_impl must require campaign status in ('active', 'completed')",
);
assert.match(
  scheduleHandover,
  /from\s+public\.goods_delivery_reports\s+r[\s\S]*?r\.published_at\s+is\s+not\s+null/i,
  '008: schedule_goods_handover_impl must block when delivery report is published',
);
pass("008: schedule_goods_handover_impl checks status in ('active', 'completed') and blocks published report");

const confirmReceipt = extractFunctionBlock(m008, 'itsbisa_private.confirm_goods_receipt_impl');
assert.match(
  confirmReceipt,
  /v_campaign\.status\s+not\s+in\s*\(\s*'active'\s*,\s*'completed'\s*\)/i,
  "008: confirm_goods_receipt_impl must require campaign status in ('active', 'completed')",
);
assert.match(
  confirmReceipt,
  /sum\s*\(\s*g\.quantity\s*\)[\s\S]*?g\.status\s*=\s*'received'[\s\S]*?v_received\s*\+\s*v_goods\.quantity\s*>\s*v_need\.target_quantity/i,
  '008: confirm_goods_receipt_impl must enforce received + quantity <= target_quantity',
);
pass("008: confirm_goods_receipt_impl checks status in ('active', 'completed') and enforces received quota");

extractFunctionBlock(m008, 'public.get_goods_need_quotas');
assert.match(
  m008,
  /grant\s+execute\s+on\s+function\s+public\.get_goods_need_quotas\s*\(\s*uuid\s*\)\s+to\s+authenticated\s*;/i,
  '008: get_goods_need_quotas must be granted to authenticated',
);
pass('008: get_goods_need_quotas exists and is granted to authenticated');

// ---------------------------------------------------------------------------
// 3. Verify supabase/config.toml
// ---------------------------------------------------------------------------
const configTomlPath = 'supabase/config.toml';
const configToml = readProjectFile(configTomlPath);
const cancelSectionMatch = configToml.match(/\[functions\.cancel-donation\]([\s\S]*?)(?=\n\[|$)/);
assert.ok(cancelSectionMatch, 'config.toml: missing [functions.cancel-donation] section');
assert.match(
  cancelSectionMatch[1],
  /^\s*verify_jwt\s*=\s*false\b/m,
  'config.toml: [functions.cancel-donation] must set verify_jwt = false',
);
pass('config.toml: [functions.cancel-donation] sets verify_jwt = false');

console.log(`\nALL ${checks.length} P0 MIGRATION & CONFIG CHECKS PASSED.`);
