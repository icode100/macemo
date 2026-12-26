#!/bin/bash
# Build and inspect the Macemo v0 universal Installer package without installing it.
set -euo pipefail
cd "$(dirname "$0")"
export COPYFILE_DISABLE=1
./build.sh --test
stage="$(mktemp -d "$PWD/.build/installer.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/root" "$stage/resources"
app="$stage/root/Macemo.app"
cp -R build/Macemo.app "$app"
for arch in arm64 x86_64; do
    if [[ "$arch" == "$(uname -m)" ]]; then
        cp "$app/Contents/MacOS/Macemo" "$stage/$arch"
        continue
    fi
    swiftc -swift-version 5 -module-cache-path .build/modules -target "$arch-apple-macosx13.0" \
        -O -whole-module-optimization Sources/*.swift -o "$stage/$arch"
done
lipo -create "$stage/arm64" "$stage/x86_64" -output "$stage/Macemo"
mv "$stage/Macemo" "$app/Contents/MacOS/Macemo"
codesign --force --sign "${MACEMO_SIGN_IDENTITY:--}" --timestamp=none "$app"
codesign --verify --strict --all-architectures "$app"
for arch in arm64 x86_64; do
    lipo -verify_arch "$arch" "$app/Contents/MacOS/Macemo"
done

pkgbuild --analyze --root "$stage/root" "$stage/components.plist"
plutil -replace 0.BundleIsRelocatable -bool NO "$stage/components.plist"
plutil -replace 0.BundleOverwriteAction -string upgrade "$stage/components.plist"
pkgbuild --root "$stage/root" --ownership recommended --install-location /Applications \
    --component-plist "$stage/components.plist" --identifier app.macemo.Macemo.pkg \
    --version 0.0.0 --min-os-version 13.0 "$stage/Macemo.pkg"
cat > "$stage/Distribution" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<installer-gui-script minSpecVersion="2">
    <title>Macemo v0</title>
    <welcome file="Welcome.html"/>
    <conclusion file="Finish.html"/>
    <options customize="never" require-scripts="false" hostArchitectures="arm64,x86_64"/>
    <domains enable_localSystem="true" enable_currentUserHome="false" enable_anywhere="false"/>
    <volume-check><allowed-os-versions><os-version min="13.0"/></allowed-os-versions></volume-check>
    <choices-outline><line choice="macemo"/></choices-outline>
    <choice id="macemo" title="Macemo" visible="false"><pkg-ref id="app.macemo.Macemo.pkg"/></choice>
    <pkg-ref id="app.macemo.Macemo.pkg" version="0.0.0" onConclusion="none">#Macemo.pkg</pkg-ref>
</installer-gui-script>
XML
cat > "$stage/resources/Welcome.html" <<'HTML'
<!doctype html><html lang="en"><meta charset="UTF-8"><style>
body {font: 14px -apple-system; line-height:1.5; padding:8px} h1{font-size:22px}
</style><h1>Welcome to Macemo</h1>
<p>Search emoji by keyword, paste one to learn its shortcut, or browse by category. Everything works offline.</p>
<p>This installer puts <b>Macemo.app</b> in Applications. Quit any running copy of Macemo before continuing.</p>
<p>The picker works immediately. Inline typing shortcuts are optional and require Accessibility access, which you can enable later in Macemo.</p></html>
HTML
cat > "$stage/resources/Finish.html" <<'HTML'
<!doctype html><html lang="en"><meta charset="UTF-8"><style>
body {font: 14px -apple-system; line-height:1.5; padding:8px} h1{font-size:22px}
</style><h1>Start using Macemo</h1>
<p>Open <b>Applications → Macemo</b>. Look for the <b>:)</b> symbol in your menu bar.</p>
<p>Press <b>Control–Command–E</b> and try searching for <b>puppy eyes</b>. Select an emoji to copy it. Right-click to see all its keywords.</p>
<p>For inline shortcuts like <b>:smile</b>, select <b>Enable…</b> in Macemo.</p></html>
HTML
installer="Macemo-v0-universal.pkg"
productbuild --distribution "$stage/Distribution" --resources "$stage/resources" \
    --package-path "$stage" "$stage/$installer"
pkgutil --expand-full "$stage/$installer" "$stage/expanded"
payload="$stage/expanded/Macemo.pkg/Payload/Macemo.app"
diff -qr "$app" "$payload"
codesign --verify --strict --all-architectures "$payload"
for arch in arm64 x86_64; do
    lipo -verify_arch "$arch" "$payload/Contents/MacOS/Macemo"
done
mv "$stage/$installer" build/
(cd build && shasum -a 256 "$installer" > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
