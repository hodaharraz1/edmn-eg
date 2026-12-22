import { z } from 'zod';
import { validation } from '@/server/core/errors';
import { requirePermission } from '@/server/core/actor';
import {
  getSetting,
  SAFE_DEALS_SETTING_KEYS,
  SAFE_DEALS_SETTING_META,
  updateSetting,
  type SafeDealsSettingKey,
} from '@/server/modules/settings';
import { defineRoute } from '../http';

/**
 * Admin App — the SAFE-DEALS settings.
 *
 * The mandate puts the settings in both admin apps, so they get a contract of their own instead of being reachable only
 * from the web console's server action. The rules are not new: `updateSetting` already demands `settings.manage`, a
 * step-up for every SENSITIVE key (all six of these are), a written reason of at least three characters, and it audits
 * the old and the new value. This route only narrows the surface to the six SAFE-DEALS keys, so a mobile client can
 * never reach the rest of the settings table through it.
 *
 * The bounds come from `SAFE_DEALS_SETTING_META`, which mirrors the zod schema; the screen shows them, and a value
 * outside them is refused by `updateSetting` itself.
 */
/**
 * The key is a plain string on the wire and validated here, not a schema enum: the six values carry dots, and a
 * generated enum of dotted values is a different Swift/Kotlin case name on every platform — a name no client can be
 * sure of until CI builds it. A string plus this check is the same rule with no generated-name risk.
 */
const key = z.string().min(1).max(60);

const settingView = z.object({
  key,
  kind: z.enum(['int', 'enum']),
  intValue: z.number().int().nullable(),
  enumValue: z.string().nullable(),
  min: z.number().int().nullable(),
  max: z.number().int().nullable(),
  options: z.array(z.string()),
});

type SettingView = z.infer<typeof settingView>;

/** The six keys, and only those: anything else is refused before `updateSetting` ever sees it. */
function safeDealsKey(raw: string): SafeDealsSettingKey {
  if (!(SAFE_DEALS_SETTING_KEYS as readonly string[]).includes(raw)) throw validation('إعداد غير معروف');
  return raw as SafeDealsSettingKey;
}

async function readOne(settingKey: SafeDealsSettingKey): Promise<SettingView> {
  const meta = SAFE_DEALS_SETTING_META[settingKey];
  const value = await getSetting(settingKey);
  return {
    key: settingKey,
    kind: meta.kind,
    intValue: typeof value === 'number' ? value : null,
    enumValue: typeof value === 'string' ? value : null,
    min: meta.min,
    max: meta.max,
    options: [...meta.options],
  };
}

export const adminSafeDealsSettings = defineRoute({
  id: 'adminSafeDealsSettings',
  api: 'admin',
  method: 'GET',
  path: '/api/v1/admin/settings/safe-deals',
  summary: 'SAFE-DEALS settings with the bounds the server enforces (settings.manage)',
  tags: ['Admin Settings'],
  auth: 'admin',
  rate: 'read',
  errors: ['forbidden'],
  response: z.object({ items: z.array(settingView) }),
  handler: async ({ actor }) => {
    requirePermission(actor!, 'settings.manage');
    const items: SettingView[] = [];
    for (const settingKey of SAFE_DEALS_SETTING_KEYS) items.push(await readOne(settingKey));
    return { items };
  },
});

export const adminUpdateSafeDealsSetting = defineRoute({
  id: 'adminUpdateSafeDealsSetting',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/settings/safe-deals',
  summary: 'Change one SAFE-DEALS setting: settings.manage + step-up + a written reason, audited (never moves money by itself)',
  tags: ['Admin Settings'],
  auth: 'admin',
  rate: 'write',
  idempotency: 'required',
  errors: ['forbidden', 'validation_failed'],
  body: z.object({
    key,
    intValue: z.number().int().nullable(),
    enumValue: z.string().max(20).nullable(),
    reason: z.string().trim().min(3).max(500),
  }),
  response: settingView,
  handler: async ({ actor, body }) => {
    const settingKey = safeDealsKey(body.key);
    const meta = SAFE_DEALS_SETTING_META[settingKey];
    const value = meta.kind === 'enum' ? body.enumValue : body.intValue;
    // The schema refuses a missing or out-of-range value with its own message; this only catches the empty case so the
    // answer names the field rather than "invalid value".
    if (value === null || value === undefined) throw validation('قيمة غير صالحة لهذا الإعداد');
    await updateSetting(actor!, settingKey, value, body.reason);
    return readOne(settingKey);
  },
});

export const adminSettingsRoutes = [adminSafeDealsSettings, adminUpdateSafeDealsSetting];
