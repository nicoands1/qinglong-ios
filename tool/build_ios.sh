#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get --enforce-lockfile
rm -f ios/Flutter/Generated.xcconfig ios/Flutter/flutter_export_environment.sh
flutter build ios --config-only --release --no-codesign --no-pub
(cd ios && pod install)
flutter build ios --release --no-codesign --no-pub --build-name=4.1.2 --build-number=412
app="build/ios/iphoneos/Runner.app"
test -f "$app/Runner"
plist="$app/Info.plist"
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion MinimumOSVersion; do
  /usr/libexec/PlistBuddy -c "Print :${key}" "$plist"
done
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")" == '4.1.2' ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")" == '412' ]]
mkdir -p build/export
out="$(pwd)/build/export"
stage="$(mktemp -d)"
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/Runner.app"
name='Qinglong-4.1.2-unsigned.ipa'
(cd "$stage" && zip -qry "$name" Payload -x '*.DS_Store' && unzip -tq "$name" && cp "$name" "$out/$name")
(cd "$out" && shasum -a 256 "$name" > "$name.sha256")
echo "$out/$name"
