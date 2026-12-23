#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/Kage Notch.app" to="$HOME/Applications/Kage Notch.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$HOME/Applications"
voice="pocket-tts-3.3.0-$(uname -m | sed 's/arm64/aarch64/')-apple-darwin"
case "$voice" in
  *aarch64*) sum=ee9ca6c7c000ee72c5846e3a8ba01d08f56636d94a614d2259c3f12b8fd69afa ;;
  *) sum=f04baa94d4fc47a689cc9f11ca2b0ba869dc002f9e78e15d387c6ecaeb1d654b ;;
esac
curl -fsSL -o "$work/voice.tar.gz" "https://github.com/kyutai-labs/pocket-tts/releases/download/v4.0.1/$voice.tar.gz"
echo "$sum  $work/voice.tar.gz" | shasum -a 256 -c -
tar xzf "$work/voice.tar.gz" -C "$work"
cp "$work/$voice/pocket-tts" "$app/Contents/Resources/"
swiftc -O -target "$(uname -m)-apple-macosx26.0" -o "$app/Contents/MacOS/KageNotch" ./*.swift
"$app/Contents/MacOS/KageNotch" --check
cp Info.plist "$app/Contents/"
sips -s format icns -z 512 512 ../docs/brand/icon-mac.png --out "$app/Contents/Resources/AppIcon.icns" >/dev/null
say="$app/Contents/Resources/pocket-tts"
export say work
"$app/Contents/MacOS/KageNotch" --voices | tr ' ' '\n' | xargs -P 4 -I{} sh -c '"$say" generate --quiet --voice {} --text "Hello." --output-path "$work/{}.wav" || echo "The voice {} is not ready: run this again when you are online"'
codesign --force --sign - "$app/Contents/Resources/pocket-tts"
codesign --force --sign - "$app"
pkill -f "$to/Contents/MacOS/KageNotch" && sleep 1 || true
rm -rf "$to"
cp -R "$app" "$to"
open "$to"
echo "Installed $to"
