#!/usr/bin/env bash
# LOCAL-BUILD-01: prepares a Mac checkout to build the iOS apps in Xcode, the way native-ios-testflight.yml prepares
# its runner. The strings, the staged OpenAPI specs, the brand images and the category photos are generated and
# gitignored (see the native block in .gitignore); without them a local build either fails (no openapi.json for
# AzmnAPI) or runs showing raw string keys instead of Arabic. Run from anywhere; safe to run again.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$root"

if ! command -v node >/dev/null 2>&1; then
  echo "prepare-ios-local: Node.js 22 or later is required (node not found)." >&2
  exit 1
fi
node_major="$(node -p 'process.versions.node.split(".")[0]')"
if [ "$node_major" -lt 22 ]; then
  echo "prepare-ios-local: Node.js 22 or later is required (found $(node -v))." >&2
  exit 1
fi
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "prepare-ios-local: xcodegen is required (brew install xcodegen)." >&2
  exit 1
fi

# Same order as the "Generated sources" step of native-ios-testflight.yml.
node --experimental-strip-types scripts/native/generate-native-tokens.ts
node --experimental-strip-types scripts/native/generate-native-l10n.ts
node --experimental-strip-types scripts/native/generate-native-brand.ts
node --experimental-strip-types scripts/native/generate-native-api.ts --stage
bash scripts/native/copy-category-photos.sh

for app in AzmnCustomer AzmnAdmin; do
  (cd "native/ios/Apps/$app" && xcodegen generate)
done

echo "prepare-ios-local: done. Open native/ios/Apps/<App>/<App>.xcodeproj, pick an iPhone Simulator, then Run."
