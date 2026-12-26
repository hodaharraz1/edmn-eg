import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { beforeAll, describe, expect, it } from 'vitest';

/**
 * swift-openapi-generator drops a schema that lists `type: null` as an anyOf/oneOf branch
 * (apple/swift-openapi-generator#817, open), so the property never reaches the generated Swift struct and the app
 * cannot read it. `scripts/native/generate-native-api.ts` rewrites those schemas into the staged copy the two Swift
 * targets build from. This pins the outcome: no null branch survives in either staged spec, and the four `$ref` fields
 * the inline rewrite used to skip are there, as an optional reference, so the Swift property exists.
 */
type Doc = { components: { schemas: Record<string, unknown> } };

const STAGED = {
  mobile: join(process.cwd(), 'native/ios/Packages/AzmnAPI/Sources/AzmnAPIMobile/openapi.json'),
  admin: join(process.cwd(), 'native/ios/Packages/AzmnAPI/Sources/AzmnAPIAdmin/openapi.json'),
};

function isNullBranch(branch: unknown): boolean {
  return !!branch && typeof branch === 'object' && !Array.isArray(branch) && (branch as Record<string, unknown>).type === 'null';
}

function countNullBranches(node: unknown): number {
  if (Array.isArray(node)) return node.reduce<number>((sum, item) => sum + countNullBranches(item), 0);
  if (!node || typeof node !== 'object') return 0;
  const record = node as Record<string, unknown>;
  let count = 0;
  for (const keyword of ['anyOf', 'oneOf']) {
    const branches = record[keyword];
    if (Array.isArray(branches)) count += branches.filter((branch) => isNullBranch(branch)).length;
  }
  for (const value of Object.values(record)) count += countNullBranches(value);
  return count;
}

/** Walk a schema by keys, where a numeric step indexes an array. */
function at(doc: Doc, path: Array<string | number>): unknown {
  let node: unknown = doc.components.schemas;
  for (const step of path) {
    if (typeof step === 'number') node = (node as unknown[])[step];
    else node = (node as Record<string, unknown>)[step];
  }
  return node;
}

describe('staged native API specs', () => {
  const docs = { mobile: { components: { schemas: {} } } as Doc, admin: { components: { schemas: {} } } as Doc };

  beforeAll(() => {
    execFileSync('npx', ['tsx', 'scripts/native/generate-native-api.ts', '--stage'], { cwd: process.cwd(), stdio: 'pipe' });
    for (const name of ['mobile', 'admin'] as const) {
      docs[name] = JSON.parse(readFileSync(STAGED[name], 'utf8')) as Doc;
    }
  });

  it('leaves no null branch for the Swift generator to skip', () => {
    expect(countNullBranches(docs.mobile)).toBe(0);
    expect(countNullBranches(docs.admin)).toBe(0);
  });

  it('stages the admin spec whole, so an empty one cannot pass the null-branch check', () => {
    const source = JSON.parse(readFileSync(join(process.cwd(), 'openapi/admin.v1.json'), 'utf8')) as Doc;
    const staged = Object.keys(docs.admin.components.schemas);
    const original = Object.keys(source.components.schemas);
    expect(original.length).toBeGreaterThan(0);
    expect(staged.length).toBe(original.length);
    expect(staged.sort()).toEqual(original.sort());
  });

  it('keeps the four $ref fields as an optional reference', () => {
    const cases: Array<[string, Array<string | number>]> = [
      ['Order.payment', ['Order', 'properties', 'payment']],
      ['SocialSignInResult.session', ['SocialSignInResult', 'properties', 'session']],
      [
        'Cart line returnPolicy',
        ['Cart', 'properties', 'groups', 'items', 'properties', 'lines', 'items', 'properties', 'returnPolicy'],
      ],
      [
        'Order item returnPolicy',
        ['Order', 'properties', 'sellerOrders', 'items', 'properties', 'items', 'items', 'properties', 'returnPolicy'],
      ],
    ];
    for (const [label, path] of cases) {
      const schema = at(docs.mobile, path) as Record<string, unknown>;
      expect(Object.keys(schema), label).toEqual(['$ref']);
    }
    // Required and nullable became optional: absence from `required` is what makes the Swift property Optional.
    expect(at(docs.mobile, ['Order', 'required']) as string[]).not.toContain('payment');
    expect(at(docs.mobile, ['SocialSignInResult', 'required']) as string[]).not.toContain('session');
  });
});
