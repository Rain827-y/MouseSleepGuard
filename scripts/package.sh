#!/bin/bash
# Package the release that was tested, without rebuilding or re-signing the app.
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/dist/MouseSleepGuard.app"
info="$app/Contents/Info.plist"
if [[ ! -f "$info" ]]; then
  echo 'Run ./scripts/build.sh first.' >&2
  exit 1
fi
codesign --verify --strict --verbose "$app"
version="$(plutil -extract CFBundleShortVersionString raw "$info")"
minos="$(plutil -extract LSMinimumSystemVersion raw "$info")"
bundle="$(plutil -extract CFBundleIdentifier raw "$info")"
arch="$(lipo -archs "$app/Contents/MacOS/MouseSleepGuard")"
[[ "$arch" == arm64 && "$bundle" == local.mousesleepguard.app ]]
dest="$PWD/dist/MouseSleepGuard-$version-$arch.pkg"
work="$(mktemp -d -t MouseSleepGuard-pkg)"
mkdir -p "$work/root" "$work/resources"
ditto --norsrc --noextattr --noacl "$app" "$work/root/MouseSleepGuard.app"
pkgbuild --analyze --root "$work/root" "$work/components.plist"
plutil -replace 0.BundleIsRelocatable -bool NO "$work/components.plist"
plutil -replace 0.BundleIsVersionChecked -bool YES "$work/components.plist"
plutil -replace 0.BundleHasStrictIdentifier -bool YES "$work/components.plist"
plutil -replace 0.BundleOverwriteAction -string upgrade "$work/components.plist"
pkgbuild --root "$work/root" --install-location /Applications \
    --identifier "$bundle.pkg" --version "$version" --component-plist "$work/components.plist" \
    "$work/MouseSleepGuardComponent.pkg"
cat > "$work/resources/Welcome.html" <<EOF
<!DOCTYPE html><html lang="zh-CN"><head><meta charset="UTF-8">
<style>body {font: 13px -apple-system; line-height: 1.55} h2 {font-size:18px}</style></head>
<body><h2>MouseSleepGuard $version</h2>
<p>Mac 睡眠时临时断开罗技 Bolt 接收器，用 EVO80 键盘唤醒并解锁后，鼠标自动恢复。</p>
<p>适用于 Apple 芯片 Mac、macOS $minos 或更高版本，以及使用独立 2.4G 接收器的 EVO80 键盘。共用同一只 Bolt 接收器的设备会一起断开。</p>
<p>应用仅安装到当前用户的“应用程序”文件夹。</p>
</body></html>
EOF
cat > "$work/resources/Finish.html" <<EOF
<!DOCTYPE html><html lang="zh-CN"><head><meta charset="UTF-8">
<style>body {font: 13px -apple-system; line-height: 1.55} h2 {font-size:18px}</style></head>
<body><h2>打开 MouseSleepGuard</h2>
<p>在访达中按 ⇧⌘H 打开个人文件夹，进入“应用程序”，双击 MouseSleepGuard。</p>
<p>点菜单栏的鼠标图标，即可设置“禁止鼠标唤醒”和“登录时启动”。</p>
</body></html>
EOF
cat > "$work/Distribution" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
    <title>MouseSleepGuard $version</title>
    <welcome file="Welcome.html" mime-type="text/html"/>
    <conclusion file="Finish.html" mime-type="text/html"/>
    <options customize="never" require-scripts="false" hostArchitectures="$arch"/>
    <domains enable_anywhere="false" enable_currentUserHome="true" enable_localSystem="false"/>
    <volume-check><allowed-os-versions><os-version min="$minos"/></allowed-os-versions></volume-check>
    <choices-outline><line choice="app"/></choices-outline>
    <choice id="app" title="MouseSleepGuard" visible="false">
        <pkg-ref id="$bundle.pkg"/>
    </choice>
    <pkg-ref id="$bundle.pkg" version="$version" auth="none" onConclusion="none">MouseSleepGuardComponent.pkg</pkg-ref>
</installer-gui-script>
EOF
productbuild --distribution "$work/Distribution" --resources "$work/resources" \
    --package-path "$work" --version "$version" --identifier "$bundle.installer" "$work/Release.pkg"
pkgutil --expand-full "$work/Release.pkg" "$work/expanded"
payload="$work/expanded/MouseSleepGuardComponent.pkg/Payload/MouseSleepGuard.app"
codesign --verify --strict --verbose "$payload"
diff -qr "$app" "$payload"
test -x "$payload/Contents/MacOS/MouseSleepGuard"
installer -dominfo -pkg "$work/Release.pkg" | tee "$work/domains.txt"
grep -q 'CurrentUserHomeDirectory' "$work/domains.txt"
installer -showChoicesXML -pkg "$work/Release.pkg" -target CurrentUserHomeDirectory > "$work/choices.plist"
plutil -lint "$work/choices.plist"
mv "$work/Release.pkg" "$dest"
echo "$dest"
