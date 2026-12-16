// Standalone verification script for 010_goods_partial_approval.sql migration.
// Run: node tool/test_010_migration.mjs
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

const checks = [];
function pass(label) {
  checks.push(label);
  console.log(`PASS: ${label}`);
}

const m010Path = 'supabase/migrations/010_goods_partial_approval.sql';
const m010 = readProjectFile(m010Path);
const stripped = stripLineComments(m010);

// 1. Common migration structure
assert.match(stripped, /^begin\s*;/i, `${m010Path}: must start with begin;`);
assert.match(stripped, /commit\s*;$/i, `${m010Path}: must end with commit;`);
assert.match(
  stripped,
  /notify\s+pgrst\s*,\s*'reload schema'\s*;\s*commit\s*;$/i,
  `${m010Path}: must end with notify pgrst, 'reload schema'; before commit;`,
);

const dollarDelimiters = m010.match(/\$\$/g) ?? [];
assert.ok(
  dollarDelimiters.length >= 4 && dollarDelimiters.length % 2 === 0,
  `${m010Path}: expected balanced $$ delimiters (>= 4), found ${dollarDelimiters.length}`,
);
pass('010: file exists, begin/commit wrapped, reload schema present, balanced $$');

// 2. Drop old 3-arg overloads before creating 4-arg functions
const dropPublicMatch = stripped.match(
  /drop\s+function\s+if\s+exists\s+public\.review_goods_donation\s*\(\s*uuid\s*,\s*boolean\s*,\s*text\s*\)\s*;/i,
);
const dropImplMatch = stripped.match(
  /drop\s+function\s+if\s+exists\s+itsbisa_private\.review_goods_donation_impl\s*\(\s*uuid\s*,\s*boolean\s*,\s*text\s*\)\s*;/i,
);
assert.ok(dropPublicMatch, '010: must drop 3-arg public.review_goods_donation(uuid, boolean, text)');
assert.ok(dropImplMatch, '010: must drop 3-arg itsbisa_private.review_goods_donation_impl(uuid, boolean, text)');
assert.ok(
  dropPublicMatch.index < dropImplMatch.index,
  '010: must drop public.review_goods_donation before itsbisa_private.review_goods_donation_impl',
);
const firstCreateIdx = stripped.search(/create\s+or\s+replace\s+function/i);
assert.ok(
  dropImplMatch.index < firstCreateIdx,
  '010: drops must precede create or replace function statements',
);
pass('010: safely drops old 3-arg overloads in dependency order before creating 4-arg functions');

// 3. Verify 4-arg signatures
const implBlock = extractFunctionBlock(m010, 'itsbisa_private.review_goods_donation_impl');
assert.match(
  implBlock,
  /create\s+or\s+replace\s+function\s+itsbisa_private\.review_goods_donation_impl\s*\(\s*p_goods_donation_id\s+uuid\s*,\s*p_approve\s+boolean\s*,\s*p_reason\s+text\s+default\s+null(?:::text)?\s*,\s*p_approved_quantity\s+integer\s+default\s+null(?:::integer)?\s*\)\s*returns\s+uuid\s+language\s+plpgsql\s+security\s+definer\s+set\s+search_path\s+to\s+''/i,
  '010: review_goods_donation_impl must have 4-arg signature with p_approved_quantity integer default null, security definer, search_path empty',
);

const publicBlock = extractFunctionBlock(m010, 'public.review_goods_donation');
assert.match(
  publicBlock,
  /create\s+or\s+replace\s+function\s+public\.review_goods_donation\s*\(\s*p_goods_donation_id\s+uuid\s*,\s*p_approve\s+boolean\s*,\s*p_reason\s+text\s+default\s+null(?:::text)?\s*,\s*p_approved_quantity\s+integer\s+default\s+null(?:::integer)?\s*\)\s*returns\s+uuid\s+language\s+sql\s+set\s+search_path\s+to\s+''/i,
  '010: public.review_goods_donation must have 4-arg signature with p_approved_quantity integer default null',
);
assert.match(
  publicBlock,
  /select\s+itsbisa_private\.review_goods_donation_impl\s*\(\s*p_goods_donation_id\s*,\s*p_approve\s*,\s*p_reason\s*,\s*p_approved_quantity\s*\)\s*;/i,
  '010: public.review_goods_donation must forward all 4 arguments to itsbisa_private.review_goods_donation_impl',
);
pass('010: 4-arg signatures for impl and public wrapper verified');

// 4. Preserve locks and integrity guards from 008
const lockCampaignsIdx = implBlock.search(/from\s+public\.campaigns\s+c[^;]*?for\s+update\s*;/i);
const lockNeedsIdx = implBlock.search(/from\s+public\.campaign_goods_needs\s+n[^;]*?for\s+update\s*;/i);
const lockGoodsIdx = implBlock.search(/from\s+public\.goods_donations\s+g[^;]*?for\s+update\s*;/i);
assert.ok(lockCampaignsIdx !== -1, '010: must lock campaigns row for update');
assert.ok(lockNeedsIdx !== -1, '010: must lock campaign_goods_needs row for update');
assert.ok(lockGoodsIdx !== -1, '010: must lock goods_donations row for update');
assert.ok(
  lockCampaignsIdx < lockNeedsIdx && lockNeedsIdx < lockGoodsIdx,
  '010: lock ordering must be campaigns -> campaign_goods_needs -> goods_donations',
);

assert.match(implBlock, /itsbisa_private\.is_campaign_owner\s*\(\s*v_goods\.campaign_id\s*\)/i, '010: must verify campaign owner');
assert.match(implBlock, /v_goods\.status\s*<>\s*'offered'/i, '010: must require offer status offered');
assert.match(implBlock, /v_campaign\.campaign_type\s*<>\s*'goods'/i, '010: must require campaign_type goods');
assert.match(
  implBlock,
  /v_campaign\.status\s+not\s+in\s*\(\s*'active'\s*,\s*'completed'\s*\)[\s\S]*?from\s+public\.goods_delivery_reports\s+r[\s\S]*?r\.published_at\s+is\s+not\s+null/i,
  '010: must guard campaign status and published delivery report',
);
assert.match(
  implBlock,
  /if\s+p_approve\s+then[\s\S]*?v_campaign\.status\s*<>\s*'active'\s+or\s+v_campaign\.deadline\s*<=\s*now\(\)/i,
  '010: must require active status and future deadline on approve',
);
assert.match(
  implBlock,
  /from\s+public\.goods_donation_photos\s+p[\s\S]*?p\.goods_donation_id\s*=\s*v_goods\.id/i,
  '010: must require at least one photo on approve',
);
pass('010: lock ordering and all 008 integrity guards preserved');

// 5. Partial approval quantity validation & quota enforcement
assert.match(
  implBlock,
  /v_original_qty\s*:=\s*v_goods\.quantity\s*;/i,
  '010: must capture v_original_qty := v_goods.quantity',
);
assert.match(
  implBlock,
  /v_effective_qty\s*:=\s*coalesce\s*\(\s*p_approved_quantity\s*,\s*v_goods\.quantity\s*\)\s*;/i,
  '010: must compute v_effective_qty := coalesce(p_approved_quantity, v_goods.quantity)',
);
assert.match(
  implBlock,
  /v_effective_qty\s*<=\s*0[\s\S]*?raise\s+exception\s+'Jumlah yang disetujui harus lebih dari 0'/i,
  '010: must validate v_effective_qty > 0',
);
assert.match(
  implBlock,
  /v_effective_qty\s*>\s*v_original_qty[\s\S]*?raise\s+exception\s+'Jumlah yang disetujui tidak boleh melebihi jumlah tawaran \(% %\)'/i,
  '010: must validate v_effective_qty <= v_original_qty',
);
assert.match(
  implBlock,
  /v_committed\s*:=\s*coalesce\s*\([\s\S]*?sum\s*\(\s*g\.quantity\s*\)[\s\S]*?g\.status\s+in\s*\(\s*'accepted'\s*,\s*'received'\s*\)[\s\S]*?g\.id\s*<>\s*v_goods\.id[\s\S]*?v_committed\s*\+\s*v_effective_qty\s*>\s*v_need\.target_quantity[\s\S]*?raise\s+exception\s+'Jumlah tawaran melebihi sisa target kebutuhan \(% % tersisa\)'/i,
  '010: must validate v_committed + v_effective_qty <= v_need.target_quantity',
);
pass('010: partial quantity validations (> 0, <= v_original_qty, <= remaining quota) verified');

// 6. Update quantity on approve & preserve quantity on reject
assert.match(
  implBlock,
  /update\s+public\.goods_donations\s+set\s+status\s*=\s*'accepted'\s*,\s*quantity\s*=\s*v_effective_qty\s*,\s*rejection_reason\s*=\s*null\s*,\s*reviewed_by\s*=\s*auth\.uid\(\)\s*,\s*reviewed_at\s*=\s*now\(\)\s+where\s+id\s*=\s*p_goods_donation_id\s*;/i,
  '010: approve path must update status=accepted and quantity=v_effective_qty',
);

const rejectUpdateMatch = implBlock.match(
  /update\s+public\.goods_donations\s+set\s+status\s*=\s*'rejected'[\s\S]*?where\s+id\s*=\s*p_goods_donation_id\s*;/i,
);
assert.ok(rejectUpdateMatch, '010: reject path must update status=rejected');
assert.ok(
  !/\bquantity\s*=/i.test(rejectUpdateMatch[0]),
  '010: reject path must not alter quantity',
);
assert.match(
  implBlock,
  /if\s+v_reason\s+is\s+null\s+then[\s\S]*?raise\s+exception\s+'Penolakan wajib disertai alasan'/i,
  '010: reject path must require rejection reason',
);
pass('010: approve updates quantity = v_effective_qty; reject requires reason and preserves quantity');

// 7. Partial approval notification message
assert.match(
  implBlock,
  /when\s+v_effective_qty\s*<\s*v_original_qty\s+then[\s\S]*?disetujui sebanyak ' \|\| v_effective_qty \|\| ' ' \|\| v_goods\.unit \|\| ' \(menyesuaikan sisa kuota dari ' \|\| v_original_qty \|\| ' ' \|\| v_goods\.unit \|\| '\)\.'/i,
  '010: must send partial approval notification when v_effective_qty < v_original_qty',
);
assert.match(
  implBlock,
  /telah disetujui\.'/i,
  '010: must keep standard approval notification when full quantity approved',
);
pass('010: partial and full approval notification messages verified');

// 8. Explicit function privileges
assert.match(
  stripped,
  /revoke\s+all\s+on\s+function\s+itsbisa_private\.review_goods_donation_impl\s*\(\s*uuid\s*,\s*boolean\s*,\s*text\s*,\s*integer\s*\)\s+from\s+public\s*,\s*anon\s*;/i,
  '010: must revoke impl execute from public, anon',
);
assert.match(
  stripped,
  /grant\s+execute\s+on\s+function\s+itsbisa_private\.review_goods_donation_impl\s*\(\s*uuid\s*,\s*boolean\s*,\s*text\s*,\s*integer\s*\)\s+to\s+authenticated\s*;/i,
  '010: must grant impl execute to authenticated',
);
assert.match(
  stripped,
  /revoke\s+all\s+on\s+function\s+public\.review_goods_donation\s*\(\s*uuid\s*,\s*boolean\s*,\s*text\s*,\s*integer\s*\)\s+from\s+public\s*,\s*anon\s*,\s*authenticated\s*;/i,
  '010: must revoke public wrapper execute from public, anon, authenticated',
);
assert.match(
  stripped,
  /grant\s+execute\s+on\s+function\s+public\.review_goods_donation\s*\(\s*uuid\s*,\s*boolean\s*,\s*text\s*,\s*integer\s*\)\s+to\s+authenticated\s*;/i,
  '010: must grant public wrapper execute to authenticated',
);
pass('010: explicit revoke/grant privileges verified for both 4-arg functions');

console.log(`\nALL ${checks.length} MIGRATION 010 CHECKS PASSED.`);
