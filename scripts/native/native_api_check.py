#!/usr/bin/env python3
"""Check a native Kotlin source tree against the generated OpenAPI client.

Catches the errors that broke CI on this branch:
  1. an import of a generated model or api class that the generator does not produce;
  2. a generated model used as a type with no import at all (unresolved reference);
  3. a call to a `*WithHttpInfo` operation that does not exist;
  4. a Compose symbol used without its import.

No Gradle and no compiler: Python 3 standard library only, a few seconds per tree.

Usage:
  python3 native_api_check.py --gen <generated-kotlin-root> [--package <api-package>] --src <module-src-root> [--src ...]
  python3 native_api_check.py --spec <openapi.json>        [--package <api-package>] --src <module-src-root> [--src ...]

  --gen      the directory that holds `<api-package>/{models,apis,infrastructure}`: either the openapi-generator
             output (its `src/main/kotlin`) or the Gradle output (`build/generated/.../src/main/kotlin`).
  --spec     an OpenAPI document. Operations are read from it; models are NOT checked, because the generator derives
             model names the document never names. Use it when no client has been generated yet.
  --package  the generated client's package. The customer client lives in `eg.edmn.azmn.core.network.api`
             (default); the admin module generates its own in `eg.edmn.azmn.admin.api`.
  --src      a Kotlin source root to check, e.g. native/android/app/admin/src/main/kotlin (repeatable).

Exit code 0 = clean, 1 = problems found (printed one per line as `file:kind:name`), 2 = bad arguments.

What this does NOT catch: it compares names and imports, not types, so a `Double` passed where a `String` is expected
passes; and a mistyped type that resembles no generated name and carries no import is invisible to it. It is a cheap
pre-flight, not a build.
"""
import argparse, json, os, re, sys

# Only symbols imported as top-level functions, each with the package that declares it, so a wildcard import from that
# package counts as covering it. `weight` and friends are RowScope/ColumnScope members, so they never need an import
# and are left out on purpose.
LAYOUT = 'androidx.compose.foundation.layout'
COMPOSE_SYMBOLS = {
    'fillMaxWidth': LAYOUT, 'fillMaxHeight': LAYOUT, 'fillMaxSize': LAYOUT,
    'padding': LAYOUT, 'size': LAYOUT, 'width': LAYOUT, 'height': LAYOUT,
    'offset': LAYOUT, 'aspectRatio': LAYOUT,
    'background': 'androidx.compose.foundation',
    'border': 'androidx.compose.foundation',
    'clip': 'androidx.compose.ui.draw',
}

DEFAULT_PACKAGE = 'eg.edmn.azmn.core.network.api'


def kt_files(root):
    for dirpath, _, files in os.walk(root):
        for f in files:
            if f.endswith('.kt'):
                yield os.path.join(dirpath, f)


def generated_names(gen_root):
    """Model, api and infrastructure type names plus every generated operation, read from the generated client."""
    models, apis, infra = set(), set(), set()
    for path in kt_files(gen_root):
        norm = path.replace(os.sep, '/')
        if '/models/' in norm:
            target = models
        elif '/apis/' in norm:
            target = apis
        elif '/infrastructure/' in norm:
            target = infra
        else:
            continue
        src = open(path, encoding='utf-8').read()
        # A generated type is either the file's own name or one declared inside it (sealed hierarchies share a file).
        target.add(os.path.basename(path)[:-3])
        target |= set(re.findall(r'(?:class|interface|object)\s+(\w+)', src))
    ops = set()
    for path in kt_files(gen_root):
        if '/apis/' in path.replace(os.sep, '/'):
            ops |= set(re.findall(r'fun\s+(\w+?WithHttpInfo)\s*\(', open(path, encoding='utf-8').read()))
    return models, apis, infra, ops


def spec_operations(spec_path):
    """Operation names straight from the document: the generator names each one `<operationId>WithHttpInfo`."""
    with open(spec_path, encoding='utf-8') as fh:
        doc = json.load(fh)
    ops = set()
    for item in doc.get('paths', {}).values():
        for op in item.values():
            if isinstance(op, dict) and 'operationId' in op:
                ops.add(op['operationId'] + 'WithHttpInfo')
    return ops


def check(pkg, models, apis, infra, ops, src_roots, check_models):
    problems = []
    client_import = re.compile(r'import\s+' + re.escape(pkg) + r'\.(models|apis|infrastructure)\.([\w*]+)')
    any_import = re.compile(r'import\s+([\w.]+?)(?:\s+as\s+\w+)?\s*$', re.M)
    for root in src_roots:
        for path in kt_files(root):
            src = open(path, encoding='utf-8').read()
            wildcard = set()          # categories pulled in with `import <pkg>.models.*`
            imported = set()
            for match in client_import.finditer(src):
                category, name = match.group(1), match.group(2)
                if name == '*':
                    wildcard.add(category)
                    continue
                imported.add(name)
                known = {'models': models, 'apis': apis, 'infrastructure': infra}[category]
                if known and name not in known:
                    problems.append((path, 'missing-' + category, name))
            imported |= {m.group(1).rsplit('.', 1)[-1] for m in any_import.finditer(src)}

            for name in set(re.findall(r'\.(\w+WithHttpInfo)\s*\(', src)):
                if ops and 'apis' not in wildcard and name not in ops:
                    problems.append((path, 'missing-operation', name))

            # A generated model used as a type with no import at all: the compiler calls it an unresolved reference.
            if check_models and 'models' not in wildcard:
                declared_here = set(re.findall(r'(?:class|interface|object)\s+(\w+)', src))
                for name in models:
                    if not re.match(r'^[A-Z]\w{2,}$', name):   # generated types are PascalCase; skips stray `is`/`it`
                        continue
                    if name in imported or name in declared_here:
                        continue
                    if re.search(r'(?<![\w.])' + name + r'\s*[(<.:]', src):
                        problems.append((path, 'unimported-model', name))

            star_imports = set(re.findall(r'import\s+([\w.]+)\.\*\s*$', src, re.M))
            for symbol, package in COMPOSE_SYMBOLS.items():
                if symbol in imported or package in star_imports:
                    continue
                if re.search(r'\b' + symbol + r'\s*\(', src):
                    problems.append((path, 'missing-import', symbol))
    return problems


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--gen')
    ap.add_argument('--spec')
    ap.add_argument('--package', default=DEFAULT_PACKAGE)
    ap.add_argument('--src', required=True, action='append')
    args = ap.parse_args()
    if not args.gen and not args.spec:
        print('need --gen or --spec', file=sys.stderr)
        return 2

    if args.gen:
        models, apis, infra, ops = generated_names(args.gen)
        check_models = True
        if not models and not apis:
            print('--gen found no generated models or apis under ' + args.gen, file=sys.stderr)
            return 2
    else:
        models, apis, infra = set(), set(), set()
        ops = spec_operations(args.spec)
        check_models = False
        print('note: --spec mode checks operations and imports only; model names are not checked', file=sys.stderr)

    problems = sorted(set(check(args.package, models, apis, infra, ops, args.src, check_models)))
    if not problems:
        scope = 'types, operations' if check_models else 'operations'
        print('OK: no missing generated %s or Compose imports' % scope)
        return 0
    for path, kind, name in problems:
        print('%s:%s:%s' % (path, kind, name))
    print('%d problem(s)' % len(problems))
    return 1


if __name__ == '__main__':
    sys.exit(main())
