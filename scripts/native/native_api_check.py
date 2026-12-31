#!/usr/bin/env python3
"""Check a native Kotlin source tree against the generated OpenAPI client.

Catches the errors that broke CI on this branch:
  1. an import of a generated model or api class that the generator does not produce;
  2. a generated model used as a type with no import at all (unresolved reference);
  3. a call to a `*WithHttpInfo` operation that does not exist;
  4. a Compose symbol used without its import;
  5. the same public function declared twice in one package (a `Conflicting overloads` compile error, which is how
     NATIVE-ANDREPORT-1 broke the Android build: it re-declared `AzmnApi.createReport` that AzmnApiSupport.kt already had);
  6. the same `const val` (Kotlin) or `static let` (Swift) declared twice in one object or enum, which is how
     PRODUCT-TILE-1 plus STACK-2 part 2 declared `AddShoppingCartRounded` twice and NOTICE-1 plus ORDERS-TIMELINE
     declared `CloseRounded` twice: a `Conflicting declarations` / `invalid redeclaration` error on both platforms.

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

            # The symbol scan reads the code with comments and string contents blanked: a comment that says
            # "offset (0, 4)" is not a call, and it used to be reported as a missing import (AzmnShadow.kt).
            code = _code_only(src)
            star_imports = set(re.findall(r'import\s+([\w.]+)\.\*\s*$', src, re.M))
            for symbol, package in COMPOSE_SYMBOLS.items():
                if symbol in imported or package in star_imports:
                    continue
                if re.search(r'\b' + symbol + r'\s*\(', code):
                    problems.append((path, 'missing-import', symbol))
    return problems


DECL = re.compile(r'^\s*(?:(private|internal|public|protected)\s+)?(?:suspend\s+)?fun\s+(?:<[^>]*>\s*)?([\w.]+)\s*\(', re.M)


def _param_types(params: str) -> tuple:
    """The parameter types of a declaration, in order, with names, defaults and annotations dropped.

    Overloads that differ only by name are legal, so only the types decide whether two declarations collide.
    """
    depth = 0
    part = ''
    parts = []
    for ch in params:
        if ch in '(<[':
            depth += 1
        elif ch in ')>]':
            depth -= 1
        if ch == ',' and depth == 0:
            parts.append(part)
            part = ''
        else:
            part += ch
    parts.append(part)
    types = []
    for raw in parts:
        text = raw.strip()
        if not text:
            continue
        text = re.sub(r'@\w+(?:\([^)]*\))?\s*', '', text)  # annotations
        text = text.split('=')[0]  # default value
        if ':' not in text:
            continue
        text = text.split(':', 1)[1].strip()
        types.append(re.sub(r'\s+', '', text))
    return tuple(types)


def _code_only(text: str) -> str:
    """The file with comment bodies and string contents blanked out, keeping every offset.

    A brace inside a comment or a string must not move the nesting depth.
    """
    out = list(text)
    i, n = 0, len(text)
    while i < n:
        if text.startswith('//', i):
            while i < n and text[i] != '\n':
                out[i] = ' '
                i += 1
        elif text.startswith('/*', i):
            while i < n and not text.startswith('*/', i):
                if text[i] != '\n':
                    out[i] = ' '
                i += 1
            for _ in range(2):
                if i < n:
                    out[i] = ' '
                    i += 1
        elif text.startswith('"""', i):
            i += 3
            while i < n and not text.startswith('"""', i):
                if text[i] != '\n':
                    out[i] = ' '
                i += 1
            i += 3
        elif text[i] == '"' or text[i] == "'":
            quote = text[i]
            i += 1
            while i < n and text[i] != quote:
                if text[i] == '\\':
                    out[i] = ' '
                    i += 1
                if i < n and text[i] != '\n':
                    out[i] = ' '
                i += 1
            i += 1
        else:
            i += 1
    return ''.join(out)


def check_duplicate_declarations(src_roots):
    """Two public top-level functions with the same name and parameter types in one package cannot compile.

    Kotlin reports it as `Conflicting overloads`. A function declared inside a class or object belongs to that
    class, so the same name in two classes is legal; a private top-level function is file-scoped, so it is
    skipped too.
    """
    seen = {}
    problems = []
    for root in src_roots:
        for dirpath, _, files in os.walk(root):
            for name in files:
                if not name.endswith('.kt'):
                    continue
                path = os.path.join(dirpath, name)
                text = open(path, encoding='utf-8', errors='replace').read()
                code = _code_only(text)
                pkg = re.search(r'^package\s+([\w.]+)', code, re.M)
                package = pkg.group(1) if pkg else ''
                depth_at = [0] * (len(code) + 1)
                running = 0
                for idx, ch in enumerate(code):
                    if ch == '{':
                        running += 1
                    elif ch == '}':
                        running -= 1
                    depth_at[idx] = running
                for m in DECL.finditer(code):
                    if depth_at[m.start()] != 0:
                        continue  # a member of a class or object, not a top-level declaration
                    visibility, fname = m.group(1), m.group(2)
                    if visibility == 'private':
                        continue
                    tail = code[m.end():]
                    depth, buf = 1, ''
                    for ch in tail:
                        if ch == '(':
                            depth += 1
                        elif ch == ')':
                            depth -= 1
                            if depth == 0:
                                break
                        buf += ch
                    key = (package, fname, _param_types(buf))
                    seen.setdefault(key, []).append(path)
    for (package, fname, _), paths in seen.items():
        if len(paths) > 1:
            for path in paths[1:]:
                problems.append((path, 'duplicate-declaration', fname))
    return problems


KT_CONTAINER = re.compile(
    r'^\s*(?:public\s+|internal\s+|private\s+|final\s+|open\s+|abstract\s+|sealed\s+)*'
    r'(?:object|class|interface|enum\s+class|value\s+class)\s+([A-Za-z_]\w*)'
)
KT_PROPERTY = re.compile(r'^\s*(?:public\s+|internal\s+|private\s+)?const\s+val\s+([A-Za-z_]\w*)')
SWIFT_CONTAINER = re.compile(
    r'^\s*(?:public\s+|internal\s+|private\s+|fileprivate\s+|final\s+)*'
    r'(?:enum|struct|class|actor|extension)\s+([A-Za-z_]\w*)'
)
SWIFT_PROPERTY = re.compile(
    r'^\s*(?:public\s+|internal\s+|private\s+|fileprivate\s+)?static\s+let\s+([A-Za-z_]\w*)'
)


def _properties(path, container_re, property_re):
    """Yield (container path, property name, line number) for one source file.

    A property is only in conflict with another in the same enclosing type, so the enclosing declarations are kept
    on a stack keyed by brace depth; a property at file scope has an empty container path.
    """
    stack = []
    depth = 0
    with open(path, encoding='utf-8', errors='replace') as handle:
        for lineno, line in enumerate(handle, 1):
            while stack and depth < stack[-1][0]:
                stack.pop()
            stripped = line.lstrip()
            if stripped.startswith(('//', '///', '/*', '*')):
                continue
            match = property_re.match(line)
            if match:
                yield '.'.join(name for _, name in stack), match.group(1), lineno
            container = container_re.match(line)
            if container and '{' in line:
                stack.append((depth + 1, container.group(1)))
            depth += line.count('{') - line.count('}')


def check_duplicate_properties(src_roots):
    """A constant declared twice in the same object (Kotlin) or enum (Swift) does not compile.

    Kotlin: `Conflicting declarations`. Swift: `invalid redeclaration`. Both broke this branch once, in
    AzmnIcons, and `git apply` says nothing about it.
    """
    problems = []
    for root in src_roots:
        for dirpath, _, files in os.walk(root):
            for name in sorted(files):
                if name.endswith('.kt'):
                    container_re, property_re = KT_CONTAINER, KT_PROPERTY
                elif name.endswith('.swift'):
                    container_re, property_re = SWIFT_CONTAINER, SWIFT_PROPERTY
                else:
                    continue
                path = os.path.join(dirpath, name)
                seen = {}
                for container, prop, lineno in _properties(path, container_re, property_re):
                    key = (container, prop)
                    if key in seen:
                        problems.append((
                            path,
                            'duplicate-property',
                            '%s (%s, lines %d and %d)' % (prop, container or 'file scope', seen[key], lineno),
                        ))
                    else:
                        seen[key] = lineno
    return problems



AZMN_DECL = re.compile(
    r'^\s*(?:public\s+|internal\s+|private\s+)?(?:const\s+)?'
    r'(?:val|var|fun|object|class|interface|data\s+class|enum\s+class)\s+(Azmn[A-Za-z0-9_]*)',
    re.M,
)


def check_unimported_design_symbols(src_roots):
    """An `Azmn*` symbol from another package used with no import at all is an unresolved reference.

    Kotlin has no implicit imports across packages, so `AzmnSizes` written in `eg.edmn.azmn.customer` without
    `import eg.edmn.azmn.core.design.AzmnSizes` cannot compile. A wildcard import of the declaring package covers it.
    This is how three references went missing in the native tree (a design symbol added to a screen by a later part).
    """
    declarations = {}
    for root in src_roots:
        for path in kt_files(root):
            text = open(path, encoding='utf-8', errors='replace').read()
            pkg = re.search(r'^package\s+([\w.]+)', text, re.M)
            if not pkg:
                continue
            for name in AZMN_DECL.findall(_code_only(text)):
                declarations.setdefault(name, set()).add(pkg.group(1))

    problems = []
    for root in src_roots:
        for path in kt_files(root):
            text = open(path, encoding='utf-8', errors='replace').read()
            pkg = re.search(r'^package\s+([\w.]+)', text, re.M)
            package = pkg.group(1) if pkg else ''
            code = _code_only(text)
            imported = {m.rsplit('.', 1)[-1] for m in re.findall(r'^import\s+([\w.]+)', text, re.M)}
            wildcards = set(re.findall(r'^import\s+([\w.]+)\.\*', text, re.M))
            declared = set(AZMN_DECL.findall(code))
            for name, packages in declarations.items():
                if name in imported or name in declared:
                    continue
                if packages <= {package} or packages & wildcards:
                    continue
                if re.search(r'(?<![\w.])' + name + r'\b', code):
                    problems.append((path, 'unimported-design-symbol', name))
    return problems


TOP_LEVEL_CLASS = re.compile(
    r'^(?:@\w+(?:\([^)]*\))?\s*)*'
    r'(?:public\s+|internal\s+|private\s+|protected\s+|open\s+|abstract\s+|sealed\s+|data\s+|value\s+|'
    r'annotation\s+|enum\s+)*(?:class|interface|object)\s+([A-Za-z_]\w*)',
    re.M,
)
TOP_LEVEL_FUN = re.compile(
    r'^(?:@\w+(?:\([^)]*\))?\s*)*'
    r'(?:public\s+|internal\s+|private\s+|protected\s+|inline\s+|suspend\s+|operator\s+|infix\s+|tailrec\s+)*'
    r'fun\s+(?:<[^>]*>\s*)?(?:[A-Za-z_][\w.<>?, ]*\.)?([A-Za-z_]\w*)\s*\(',
    re.M,
)
TOP_LEVEL_TYPEALIAS = re.compile(r'^typealias\s+([A-Za-z_]\w*)', re.M)


def check_wrong_package_imports(src_roots):
    """An import that names a symbol from a package the symbol is not declared in is an unresolved reference.

    Kotlin resolves `import a.b.C` against the package, not against the name: if `C` is declared in another package the
    import fails even though the name looks right. This is how `RemoteImage` was imported from the design module while it
    is declared in the customer package (`OrderScreens.kt:53`). Only names the tree itself declares are checked, so an
    import of a generated or platform symbol is never flagged.
    """
    declared = {}
    for root in src_roots:
        for path in kt_files(root):
            text = open(path, encoding='utf-8', errors='replace').read()
            pkg = re.search(r'^package\s+([\w.]+)', text, re.M)
            if not pkg:
                continue
            code = _code_only(text)
            names = set()
            for rx in (TOP_LEVEL_CLASS, TOP_LEVEL_FUN, TOP_LEVEL_TYPEALIAS):
                names |= set(rx.findall(code))
            for name in names:
                declared.setdefault(name, set()).add(pkg.group(1))

    problems = []
    for root in src_roots:
        for path in kt_files(root):
            text = open(path, encoding='utf-8', errors='replace').read()
            for line in re.findall(r'^import\s+([\w.]+)\s*$', text, re.M):
                if line.endswith('.*'):
                    continue
                pkg, _, name = line.rpartition('.')
                if not name[:1].isupper():
                    continue
                where = declared.get(name)
                if not where or pkg in where:
                    continue
                problems.append((path, 'wrong-package-import',
                                 '%s -> %s (declared in %s)' % (name, pkg, ', '.join(sorted(where)))))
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
    problems = sorted(
        set(problems)
        | set(check_duplicate_declarations(args.src))
        | set(check_duplicate_properties(args.src))
        | set(check_unimported_design_symbols(args.src))
        | set(check_wrong_package_imports(args.src))
    )
    if not problems:
        scope = 'types, operations' if check_models else 'operations'
        print('OK: no missing generated %s, Compose imports, duplicate declarations, duplicate constants, unimported design symbols or wrong-package imports' % scope)
        return 0
    for path, kind, name in problems:
        print('%s:%s:%s' % (path, kind, name))
    print('%d problem(s)' % len(problems))
    return 1


if __name__ == '__main__':
    sys.exit(main())
