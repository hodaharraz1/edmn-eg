import { readdirSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';

/**
 * OWASP Top 10:2025 — A03 (Software Supply Chain Failures) / A02 (Security Misconfiguration): GitHub Actions.
 *
 * Two properties of every workflow in .github/workflows:
 *   1. An explicit top-level `permissions:` block granting `contents: read`. Without one, the job inherits the
 *      repository default, which can be read/write for all scopes — a compromised or malicious step then holds a
 *      token that can push commits or change releases. (native-ci.yml was the one workflow missing it.)
 *   2. Every `uses:` is pinned to a 40-character commit SHA, so a moved tag cannot change what CI executes.
 */

const dir = path.resolve('.github/workflows');
const files = readdirSync(dir).filter((f) => f.endsWith('.yml') || f.endsWith('.yaml'));

const read = (f: string) => readFileSync(path.join(dir, f), 'utf8');

describe('.github/workflows — least privilege and pinned actions', () => {
  it('finds the workflow files', () => {
    expect(files.length).toBeGreaterThan(0);
  });

  it.each(files)('%s declares an explicit top-level permissions block with contents: read', (f) => {
    const text = read(f);
    const block = /^permissions:\n((?:[ \t]+.*\n|\n)*)/m.exec(text);
    expect(block, `${f} has no top-level permissions: block`).not.toBeNull();
    expect(block![1]).toMatch(/^\s+contents:\s*read\s*$/m);
  });

  it.each(files)('%s pins every action to a commit SHA', (f) => {
    const uses = [...read(f).matchAll(/^\s*(?:-\s*)?uses:\s*([^\s#]+)/gm)].map((m) => m[1]);
    expect(uses.length).toBeGreaterThan(0);
    for (const u of uses) {
      // A local action (./path) or a docker image reference is not a tag that can move under us.
      if (u.startsWith('./') || u.startsWith('docker://')) continue;
      expect(u, `${f}: ${u} is not pinned to a 40-character SHA`).toMatch(/@[0-9a-f]{40}$/);
    }
  });
});
