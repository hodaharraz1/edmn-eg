#!/usr/bin/env bash
# Copies the category photos the Flutter app bundles into the native resources, so both native apps draw the same
# pictures the Flutter app does. The slug -> file map is read from the Flutter source, so the two cannot drift apart.
#
#   bash scripts/native/copy-category-photos.sh
#
# Android: native/android/app/customer/src/main/res/drawable-nodpi/cat_<slug>.jpg
# iOS:     native/ios/Apps/AzmnCustomer/Assets.xcassets/cat_<slug>.imageset/
#
# Until a slug has been copied the native apps draw the tile colour, which is Flutter's own fallback for a category with
# no bundled photo (`category_images.dart`), so a screen is correct before and after this runs.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$ROOT/apps/customer_mobile/assets/categories"
MAP="$ROOT/apps/customer_mobile/lib/src/common/category_images.dart"
ANDROID="$ROOT/native/android/app/customer/src/main/res/drawable-nodpi"
IOS="$ROOT/native/ios/Apps/AzmnCustomer/Assets.xcassets"

[ -f "$MAP" ] || { echo "missing $MAP" >&2; exit 1; }
[ -d "$SRC" ] || { echo "missing $SRC" >&2; exit 1; }
mkdir -p "$ANDROID" "$IOS"

copied=0
skipped=0
# `'slug': 'assets/categories/file.jpg',` -> slug<TAB>file.jpg
while IFS=$'\t' read -r slug file; do
  src="$SRC/$file"
  if [ ! -f "$src" ]; then
    echo "skip $slug: no $file" >&2
    skipped=$((skipped + 1))
    continue
  fi
  name="cat_${slug//-/_}"
  cp "$src" "$ANDROID/$name.jpg"
  set_dir="$IOS/$name.imageset"
  mkdir -p "$set_dir"
  cp "$src" "$set_dir/$file"
  cat > "$set_dir/Contents.json" <<JSON
{
  "images" : [
    {
      "filename" : "$file",
      "idiom" : "universal"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
JSON
  copied=$((copied + 1))
done < <(grep -oE "'[^']+': 'assets/categories/[^']+'" "$MAP" \
  | sed -E "s/'([^']+)': 'assets\/categories\/([^']+)'/\1\t\2/")

echo "category photos copied: $copied, skipped: $skipped"
