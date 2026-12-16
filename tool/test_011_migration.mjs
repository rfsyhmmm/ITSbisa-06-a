// Standalone verification script for 011_goods_auto_reject.sql migration.
// Run: node tool/test_011_migration.mjs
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

function extractDoBlock(sql, label) {
  const match = sql.match(/\bdo\s+\$\$[\s\S]*?\bend\s*;?\s*\$\$\s*;/i);
  assert.ok(match, `${label}: expected idempotent do $$ ... end; $$; block not found`);
  return match[0];
}

const checks = [];
function pass(label) {
  checks.push(label);
  console.log(`PASS: ${label}`);
}

const m011Path = 'supabase/migrations/011_goods_auto_reject.sql';
const m011 = readProjectFile(m011Path);
const stripped = stripLineComments(m011);

// 1. Common migration structure (begin/commit, schema reload, balanced $$)
assert.match(stripped, /^begin\s*;/i, `${m011Path}: must start with begin;`);
assert.match(stripped, /commit\s*;$/i, `${m011Path}: must end with commit;`);
assert.match(
  stripped,
  /(?:notify\s+pgrst\s*,\s*'reload schema'|perform\s+pg_notify\s*\(\s*'pgrst'\s*,\s*'reload schema'\s*\)|select\s+pg_notify\s*\(\s*'pgrst'\s*,\s*'reload schema'\s*\))\s*;\s*commit\s*;$/i,
  `${m011Path}: must reload PostgREST schema via notify/pg_notify('pgrst', 'reload schema') before commit;`,
);

const dollarDelimiters = m011.match(/\$\$/g) ?? [];
assert.ok(
  dollarDelimiters.length >= 8 && dollarDelimiters.length % 2 === 0,
  `${m011Path}: expected balanced $$ delimiters (>= 8), found ${dollarDelimiters.length}`,
);
pass('011: file exists, begin/commit wrapped, pgrst reload schema present, balanced $$');

// 2. Verify itsbisa_private.auto_reject_pending_goods_offers
const helperBlock = extractFunctionBlock(
  m011,
  'itsbisa_private.auto_reject_pending_goods_offers',
);
assert.match(
  helperBlock,
  /create\s+or\s+replace\s+function\s+itsbisa_private\.auto_reject_pending_goods_offers\s*\(\s*p_campaign_id\s+uuid\s*,\s*p_need_id\s+uuid\s+default\s+null(?:::uuid)?\s*,\s*p_reason\s+text\s+default\s+'[^']+'\s*\)\s*returns\s+integer\s+language\s+plpgsql\s+security\s+definer\s+set\s+search_path\s*(?:=|to)\s*''/i,
  '011: auto_reject_pending_goods_offers must define (uuid, uuid default null, text default ...) returns integer, security definer, set search_path empty',
);
assert.match(
  helperBlock,
  /v_reviewer\s*:=\s*coalesce\s*\(\s*auth\.uid\(\)\s*,\s*v_owner_id\s*\)\s*;/i,
  '011: auto_reject_pending_goods_offers must resolve non-null v_reviewer via coalesce(auth.uid(), v_owner_id)',
);
assert.match(
  helperBlock,
  /v_reason\s*:=\s*coalesce\s*\(\s*nullif\s*\(\s*btrim\s*\(\s*p_reason\s*\)\s*,\s*''\s*\)\s*,\s*'[^']+'\s*\)\s*;/i,
  '011: auto_reject_pending_goods_offers must guarantee non-empty v_reason (goods_donations_reject_reason_chk)',
);
assert.match(
  helperBlock,
  /update\s+public\.goods_donations\s+g\s+set\s+status\s*=\s*'rejected'\s*,\s*rejection_reason\s*=\s*v_reason\s*,\s*reviewed_by\s*=\s*v_reviewer\s*,\s*reviewed_at\s*=\s*now\(\)\s+where\s+g\.campaign_id\s*=\s*p_campaign_id\s+and\s+g\.status\s*=\s*'offered'\s+and\s+\(\s*p_need_id\s+is\s+null\s+or\s+g\.need_id\s*=\s*p_need_id\s*\)/i,
  '011: auto_reject_pending_goods_offers must update offered rows with status=rejected, non-empty rejection_reason, reviewed_by, reviewed_at (goods_donations_review_state_chk)',
);
assert.match(
  helperBlock,
  /insert\s+into\s+public\.notifications\s*\(\s*user_id\s*,\s*type\s*,\s*title\s*,\s*message\s*,\s*reference_id\s*\)[\s\S]*?'goods_review'[\s\S]*?where\s+r\.donor_id\s+is\s+not\s+null/i,
  "011: auto_reject_pending_goods_offers must insert donor notification with type = 'goods_review'",
);
pass('011: auto_reject_pending_goods_offers satisfies review/reason constraints and sends goods_review notification');

// 3. Verify itsbisa_private.complete_goods_if_target_met()
const triggerBlock = extractFunctionBlock(
  m011,
  'itsbisa_private.complete_goods_if_target_met',
);
assert.match(
  triggerBlock,
  /create\s+or\s+replace\s+function\s+itsbisa_private\.complete_goods_if_target_met\s*\(\s*\)\s*returns\s+trigger\s+language\s+plpgsql\s+security\s+definer\s+set\s+search_path\s*(?:=|to)\s*''/i,
  '011: complete_goods_if_target_met must be returns trigger, security definer, set search_path empty',
);
assert.match(
  triggerBlock,
  /from\s+public\.campaigns\s+c\s+where\s+c\.id\s*=\s*NEW\.campaign_id\s+for\s+update\s*;/i,
  '011: complete_goods_if_target_met must lock parent campaign row for update',
);
assert.match(
  triggerBlock,
  /NEW\.need_id\s+is\s+not\s+null[\s\S]*?sum\s*\(\s*g\.quantity\s*\)[\s\S]*?g\.status\s*=\s*'received'[\s\S]*?>=\s*n\.target_quantity[\s\S]*?perform\s+itsbisa_private\.auto_reject_pending_goods_offers\s*\(\s*NEW\.campaign_id\s*,\s*NEW\.need_id\s*,/i,
  '011: complete_goods_if_target_met must auto-reject pending offers for fulfilled need_id',
);
assert.match(
  triggerBlock,
  /update\s+public\.campaigns\s+set\s+status\s*=\s*'completed'\s+where\s+id\s*=\s*NEW\.campaign_id\s*;[\s\S]*?perform\s+itsbisa_private\.auto_reject_pending_goods_offers\s*\(\s*NEW\.campaign_id\s*,\s*null\s*,/i,
  '011: complete_goods_if_target_met must mark campaign completed and auto-reject remaining offers for the campaign',
);
pass('011: complete_goods_if_target_met auto-rejects pending offers per fulfilled need_id and per completed campaign');

// 4. Verify itsbisa_private.close_due_campaigns_impl()
const closeDueBlock = extractFunctionBlock(
  m011,
  'itsbisa_private.close_due_campaigns_impl',
);
assert.match(
  closeDueBlock,
  /create\s+or\s+replace\s+function\s+itsbisa_private\.close_due_campaigns_impl\s*\(\s*\)\s*returns\s+integer\s+language\s+plpgsql\s+security\s+definer\s+set\s+search_path\s*(?:=|to)\s*''/i,
  '011: close_due_campaigns_impl must be returns integer, security definer, set search_path empty',
);
assert.match(
  closeDueBlock,
  /update\s+public\.campaigns\s+set\s+status\s*=\s*'completed'\s+where\s+campaign_type\s*=\s*'money'\s+and\s+status\s*=\s*'active'\s+and\s+\(\s*deadline\s*<=\s*now\(\)\s+or\s+collected_amount\s*>=\s*target_amount\s*\)/i,
  '011: close_due_campaigns_impl must preserve money campaign completion',
);
assert.match(
  closeDueBlock,
  /insert\s+into\s+public\.notifications[\s\S]*?'campaign_completed'/i,
  "011: close_due_campaigns_impl must preserve 'campaign_completed' notifications for money campaigns",
);
assert.match(
  closeDueBlock,
  /update\s+public\.campaigns\s+set\s+status\s*=\s*'completed'\s+where\s+campaign_type\s*=\s*'goods'\s+and\s+status\s*=\s*'active'\s+and\s+deadline\s*<=\s*now\(\)/i,
  '011: close_due_campaigns_impl must complete expired active goods campaigns',
);
assert.match(
  closeDueBlock,
  /update\s+public\.goods_donations\s+g\s+set\s+status\s*=\s*'rejected'\s*,\s*rejection_reason\s*=\s*'[^']+'\s*,\s*reviewed_by\s*=\s*dg\.owner_id\s*,\s*reviewed_at\s*=\s*now\(\)[\s\S]*?g\.status\s*=\s*'offered'/i,
  "011: close_due_campaigns_impl must reject 'offered' goods offers on expired goods campaigns with non-empty reason, reviewed_by, reviewed_at",
);
assert.match(
  closeDueBlock,
  /insert\s+into\s+public\.notifications\s*\(\s*user_id\s*,\s*type\s*,\s*title\s*,\s*message\s*,\s*reference_id\s*\)[\s\S]*?'goods_review'[\s\S]*?where\s+ro\.donor_id\s+is\s+not\s+null/i,
  "011: close_due_campaigns_impl must notify donors with type = 'goods_review' when rejecting expired campaign offers",
);
assert.match(
  closeDueBlock,
  /for\s+update\s+of\s+c\s*,\s*d\s*,\s*p\s+skip\s+locked[\s\S]*?update\s+public\.payment_transactions\s+p\s+set\s+status\s*=\s*'expire'[\s\S]*?'reason'\s*,\s*'auto_expired_by_schedule'[\s\S]*?update\s+public\.donations\s+d\s+set\s+status\s*=\s*'expired'[\s\S]*?'payment_failed'/i,
  '011: close_due_campaigns_impl must preserve auto_expired_by_schedule pending-payment expiration',
);
assert.match(
  closeDueBlock,
  /return\s+closed\s*\+\s*goods_closed\s*;/i,
  '011: close_due_campaigns_impl must return closed + goods_closed',
);
pass('011: close_due_campaigns_impl preserves money completion + auto_expired_by_schedule while rejecting expired goods offers');

// 5. Verify idempotent backfill DO block
const backfillBlock = extractDoBlock(m011, '011');
assert.match(
  backfillBlock,
  /where\s+g\.status\s*=\s*'offered'[\s\S]*?c\.status\s+in\s*\(\s*'completed'\s*,\s*'reported'\s*\)[\s\S]*?sum\s*\(\s*gr\.quantity\s*\)[\s\S]*?gr\.status\s*=\s*'received'[\s\S]*?>=\s*n\.target_quantity/i,
  "011: backfill must target lingering 'offered' offers on completed/reported campaigns or fulfilled needs",
);
assert.match(
  backfillBlock,
  /update\s+public\.goods_donations\s+g\s+set\s+status\s*=\s*'rejected'\s*,\s*rejection_reason\s*=\s*s\.reason\s*,\s*reviewed_by\s*=\s*s\.owner_id\s*,\s*reviewed_at\s*=\s*now\(\)[\s\S]*?and\s+g\.status\s*=\s*'offered'/i,
  '011: backfill must idempotently reject stale offers with non-empty reason, reviewed_by, reviewed_at',
);
assert.match(
  backfillBlock,
  /insert\s+into\s+public\.notifications\s*\(\s*user_id\s*,\s*type\s*,\s*title\s*,\s*message\s*,\s*reference_id\s*\)[\s\S]*?'goods_review'[\s\S]*?where\s+u\.donor_id\s+is\s+not\s+null/i,
  "011: backfill must notify affected donors with type = 'goods_review'",
);
pass('011: idempotent backfill DO block rejects stale offers on completed/reported campaigns and fulfilled needs');

// 6. Explicit privileges: revoke execute on all private functions from public, anon, authenticated
const revokeStatements = [
  ...stripped.matchAll(/revoke\s+all\s+on\s+function([\s\S]*?)from\s+([^;]+);/gi),
];
const privateFunctions = [
  /itsbisa_private\.auto_reject_pending_goods_offers\s*\(\s*uuid\s*,\s*uuid\s*,\s*text\s*\)/i,
  /itsbisa_private\.complete_goods_if_target_met\s*\(\s*\)/i,
  /itsbisa_private\.close_due_campaigns_impl\s*\(\s*\)/i,
];
for (const fnPattern of privateFunctions) {
  assert.ok(
    revokeStatements.some(
      (m) =>
        fnPattern.test(m[1]) &&
        /\bpublic\b/i.test(m[2]) &&
        /\banon\b/i.test(m[2]) &&
        /\bauthenticated\b/i.test(m[2]),
    ),
    `011: missing revoke from public, anon, authenticated for ${fnPattern}`,
  );
}
assert.ok(
  !/grant\s+execute\s+on\s+function[\s\S]*?itsbisa_private\./i.test(stripped),
  '011: must not grant execute on itsbisa_private functions',
);
pass('011: execute revoked from public, anon, authenticated on all 3 private functions');

console.log(`\nALL ${checks.length} MIGRATION 011 CHECKS PASSED.`);
