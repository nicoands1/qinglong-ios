#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
ver_line="$(grep -E '^version:' pubspec.yaml | head -1)"
full_ver="$(echo "$ver_line" | sed -E 's/^version:[[:space:]]*//')"
bname="${full_ver%%+*}"
if [[ "$full_ver" == *"+"* ]]; then
  bnum="${full_ver##*+}"
else
  bnum="1"
fi
echo "Building version $bname ($bnum)"
flutter pub get --enforce-lockfile
rm -f ios/Flutter/Generated.xcconfig ios/Flutter/flutter_export_environment.sh
flutter build ios --config-only --release --no-codesign --no-pub
(cd ios && pod install)
flutter build ios --release --no-codesign --no-pub --build-name="$bname" --build-number="$bnum"
app="build/ios/iphoneos/Runner.app"
test -f "$app/Runner"
plist="$app/Info.plist"
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion MinimumOSVersion; do
  /usr/libexec/PlistBuddy -c "Print :${key}" "$plist"
done
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")" == "$bname" ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")" == "$bnum" ]]
mkdir -p build/export
out="$(pwd)/build/export"
rm -f "$out"/*.ipa "$out"/*.sha256
stage="$(mktemp -d)"
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/Runner.app"
name="Qinglong-${bname}-unsigned.ipa"
(cd "$stage" && zip -qry "$name" Payload -x '*.DS_Store' && unzip -tq "$name" && cp "$name" "$out/$name")
(cd "$out" && shasum -a 256 "$name" > "$name.sha256")
echo "$out/$name"
