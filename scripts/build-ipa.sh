#!/bin/bash
set -euo pipefail
: "${P12_BASE64:?Missing certificate}" "${PROFILE_BASE64:?Missing profile}" "${P12_PASSWORD?Missing password}"
work=$(mktemp -d)
keychain="$work/signing.keychain-db"
password=$(openssl rand -hex 24)
trap 'security delete-keychain "$keychain" || true; rm -rf "$work"' EXIT
printf '%s' "$P12_BASE64" | base64 -D > "$work/cert.p12"
printf '%s' "$PROFILE_BASE64" | base64 -D > "$work/profile.mobileprovision"
security cms -D -i "$work/profile.mobileprovision" > "$work/profile.plist"
read_plist() { /usr/libexec/PlistBuddy -c "Print $1" "$work/profile.plist"; }
team=$(read_plist :TeamIdentifier:0)
appid=$(read_plist :Entitlements:application-identifier)
bundle=${appid#*.}
[[ "$bundle" != *'*'* ]] || { echo 'An explicit App ID profile is required'; exit 1; }
uuid=$(read_plist :UUID)
name=$(read_plist :Name)
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 21600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$work/cert.p12" -k "$keychain" -P "$P12_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain"
security list-keychains -d user -s "$keychain"
identity=$(security find-identity -v -p codesigning "$keychain" | awk 'length($2)==40 {print $2; exit}')
[[ -n "$identity" ]] || { echo 'No valid signing identity'; exit 1; }
mkdir -p "$HOME/Library/MobileDevice/Provisioning Profiles" "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
for dir in "$HOME/Library/MobileDevice/Provisioning Profiles" "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"; do cp "$work/profile.mobileprovision" "$dir/$uuid.mobileprovision"; done
xcodegen generate
xcodebuild -project ViolinScaleStudio.xcodeproj -scheme ViolinScaleStudio -configuration Release -destination 'generic/platform=iOS' -archivePath "$work/App.xcarchive" PRODUCT_BUNDLE_IDENTIFIER="$bundle" DEVELOPMENT_TEAM="$team" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$identity" PROVISIONING_PROFILE_SPECIFIER="$name" CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-1}" archive
mkdir -p output
output_dir="$PWD/output"
app="$work/App.xcarchive/Products/Applications/ViolinScaleStudio.app"
codesign --verify --deep --strict "$app"
mkdir "$work/Payload"
cp -R "$app" "$work/Payload/"
(cd "$work" && zip -qry "$output_dir/ViolinScaleStudio.ipa" Payload)
