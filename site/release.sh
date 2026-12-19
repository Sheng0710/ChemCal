#!/usr/bin/env bash
# Builds the split release APKs, publishes them as a GitHub Release, and
# deploys the website (download page, link page, assetlinks.json) to
# GitHub Pages at https://unknown051007.github.io/.
#
#   bash site/release.sh            build + publish
#   bash site/release.sh --no-build publish the APKs already built
#
# Needs: flutter, gh (with the UNKNOWN051007 account signed in; the script
# switches to it and back), and app/android/key.properties pointing at
# the release keystore. Without that key the APKs could not update existing
# installs and links would not open the app, so the script refuses.
set -euo pipefail

REPO=UNKNOWN051007/UNKNOWN051007.github.io
ROOT=$(cd "$(dirname "$0")/.." && pwd)
APP=$ROOT/app
OUT=$APP/build/app/outputs/flutter-apk
DIST=$ROOT/build/release
ABIS=(arm64-v8a armeabi-v7a x86_64)

[ -f "$APP/android/key.properties" ] || { echo "app/android/key.properties is missing: refusing to publish a debug-signed APK." >&2; exit 1; }

VERSION=$(sed -n 's/^version: *\([^+]*\).*/\1/p' "$APP/pubspec.yaml")
TAG=v$VERSION

if [ "${1:-}" != "--no-build" ]; then
  (cd "$APP" && flutter build apk --release --split-per-abi)
fi

rm -rf "$DIST" && mkdir -p "$DIST/apk" "$DIST/site"
for abi in "${ABIS[@]}"; do
  cp "$OUT/app-$abi-release.apk" "$DIST/apk/ChemCal-$abi.apk"
done

sha() { sha256sum "$1" | cut -d' ' -f1; }
size() { awk -v b="$(wc -c < "$1")" 'BEGIN { printf "%.1f MB", b / 1048576 }'; }

cp -r "$ROOT/site/." "$DIST/site/"
rm -f "$DIST/site/release.sh"
page=$DIST/site/chemcal/index.html
sed -i \
  -e "s/{{VERSION}}/$VERSION/" \
  -e "s/{{SIZE_ARM64}}/$(size "$DIST/apk/ChemCal-arm64-v8a.apk")/" \
  -e "s/{{SIZE_ARMV7}}/$(size "$DIST/apk/ChemCal-armeabi-v7a.apk")/" \
  -e "s/{{SIZE_X86}}/$(size "$DIST/apk/ChemCal-x86_64.apk")/" \
  -e "s/{{SHA_ARM64}}/$(sha "$DIST/apk/ChemCal-arm64-v8a.apk")/" \
  -e "s/{{SHA_ARMV7}}/$(sha "$DIST/apk/ChemCal-armeabi-v7a.apk")/" \
  -e "s/{{SHA_X86}}/$(sha "$DIST/apk/ChemCal-x86_64.apk")/" \
  "$page"
if grep -q '{{' "$page"; then echo "unfilled placeholder in $page" >&2; exit 1; fi

# The site lives under the account that owns it; the code repo may be pushed
# from another one. Publish as the site's owner, then switch back, even if a
# step below fails.
OWNER=${REPO%%/*}
previous=$(gh api user -q .login 2>/dev/null || true)
if [ "$previous" != "$OWNER" ]; then
  gh auth switch -h github.com -u "$OWNER" || { echo "Sign in as $OWNER first: gh auth login" >&2; exit 1; }
  [ -n "$previous" ] && trap 'gh auth switch -h github.com -u "$previous" >/dev/null 2>&1 || true' EXIT
fi

# Pages repo: create on first run, then replace its contents with the site.
if ! gh repo view "$REPO" >/dev/null 2>&1; then
  gh repo create "$REPO" --public --description "ChemCal download page and formula links"
fi
work=$ROOT/build/pages-repo
rm -rf "$work"
if ! gh repo clone "$REPO" "$work" 2>/dev/null || [ ! -d "$work/.git" ]; then
  mkdir -p "$work" && git -C "$work" init -b main
  git -C "$work" remote add origin "https://github.com/$REPO.git"
fi
find "$work" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
cp -r "$DIST/site/." "$work/"
git -C "$work" add -A
if ! git -C "$work" diff --cached --quiet; then
  git -C "$work" commit -m "ChemCal $VERSION site"
  git -C "$work" push -u origin main
fi
gh api -X POST "repos/$REPO/pages" -f "source[branch]=main" -f "source[path]=/" >/dev/null 2>&1 || true

# Release: replace the APKs if this version was already published.
if gh release view "$TAG" -R "$REPO" >/dev/null 2>&1; then
  gh release upload "$TAG" "$DIST"/apk/*.apk -R "$REPO" --clobber
else
  gh release create "$TAG" "$DIST"/apk/*.apk -R "$REPO" --title "ChemCal $VERSION" \
    --notes "Download page: https://unknown051007.github.io/chemcal/"
fi

echo
echo "Published ChemCal $VERSION"
echo "  Download page: https://unknown051007.github.io/chemcal/"
echo "  Verify links:  https://unknown051007.github.io/.well-known/assetlinks.json"
