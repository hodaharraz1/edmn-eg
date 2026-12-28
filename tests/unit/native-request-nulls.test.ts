import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

// The Android client leaves out a null request field unless the contract declares it nullable (RequestNulls.kt).
// This keeps that list equal to what the two contracts say, so a new nullable field is never silently dropped.

type Schema = Record<string, unknown>;

function nullableRequestFields(specPath: string): Set<string> {
  const spec = JSON.parse(readFileSync(specPath, 'utf8')) as {
    paths: Record<string, Record<string, { requestBody?: { content?: Record<string, { schema?: Schema }> } }>>;
    components?: { schemas?: Record<string, Schema> };
  };
  const schemas = spec.components?.schemas ?? {};
  const resolve = (node: unknown): Schema | undefined => {
    let current = node as Schema | undefined;
    const seen = new Set<string>();
    while (current && typeof current.$ref === 'string') {
      const name = current.$ref.split('/').pop()!;
      if (seen.has(name)) return undefined;
      seen.add(name);
      current = schemas[name];
    }
    return current;
  };
  const isNullable = (node: Schema): boolean => {
    const type = node.type;
    if (node.nullable === true || (Array.isArray(type) && type.includes('null'))) return true;
    const options = [...((node.anyOf as unknown[]) ?? []), ...((node.oneOf as unknown[]) ?? [])];
    return options.some((option) => resolve(option)?.type === 'null');
  };
  const found = new Set<string>();
  const walk = (node: unknown, visited: Set<Schema>) => {
    const schema = resolve(node);
    if (!schema || visited.has(schema)) return;
    const next = new Set(visited).add(schema);
    for (const [key, value] of Object.entries((schema.properties as Record<string, unknown>) ?? {})) {
      const property = resolve(value);
      if (property && isNullable(property)) found.add(key);
      walk(value, next);
    }
    if (schema.items) walk(schema.items, next);
    for (const key of ['allOf', 'anyOf', 'oneOf']) for (const part of (schema[key] as unknown[]) ?? []) walk(part, next);
  };
  for (const operations of Object.values(spec.paths)) {
    for (const operation of Object.values(operations)) {
      for (const media of Object.values(operation?.requestBody?.content ?? {})) walk(media.schema, new Set());
    }
  }
  return found;
}

describe('Android request nulls', () => {
  it('keeps exactly the request fields the contracts declare nullable', () => {
    const root = process.cwd();
    const fromContracts = new Set([
      ...nullableRequestFields(join(root, 'openapi/mobile.v1.json')),
      ...nullableRequestFields(join(root, 'openapi/admin.v1.json')),
    ]);
    const kotlin = readFileSync(
      join(root, 'native/android/core/network/src/main/kotlin/eg/edmn/azmn/core/network/RequestNulls.kt'),
      'utf8',
    );
    const block = kotlin.slice(kotlin.indexOf('nullableFields'), kotlin.indexOf(')', kotlin.indexOf('setOf(')));
    const inKotlin = new Set([...block.matchAll(/"([A-Za-z0-9_]+)"/g)].map((match) => match[1]));
    expect(fromContracts.size).toBeGreaterThan(0);
    expect([...inKotlin].sort()).toEqual([...fromContracts].sort());
  });
});
