#!/bin/bash
# Optional cleanup for the current macOS account. Never run as root.
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
if [[ $EUID == 0 ]]; then
    echo "Run this as your normal user, without sudo." >&2
    exit 1
fi
if [[ $# -gt 1 || ( $# == 1 && "$1" != --dry-run ) ]]; then
    echo "Usage: $0 [--dry-run]" >&2
    exit 2
fi

bundle=app.macemo.Macemo
library="$HOME/Library"
targets=()
for app in /Applications/Macemo.app "$HOME/Applications/Macemo.app"; do
    [[ -d "$app" ]] || continue
    if [[ -L "$app" || -L "${app%/*}" ]] ||
       [[ "$(plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist" 2>/dev/null)" != "$bundle" ]]; then
        echo "Skipping unrecognized app or link at $app" >&2
        continue
    fi
    targets+=("$app")
done

for item in "$library/Caches/$bundle" "$library/Application Support/$bundle" \
            "$library/Saved Application State/$bundle.savedState"; do
    if [[ -e "$item" && ! -L "$item" && ! -L "${item%/*}" && ! -L "$library" ]]; then
        targets+=("$item")
    fi
done

echo "This will erase your Macemo shortcuts, recent emoji and settings."
echo "The support folder includes any imported stickers and their keywords, packs and favorites."
echo "Preferences domain: $bundle"
if (( ${#targets[@]} )); then
    echo "The following items will move to Trash:"
    printf '  %s\n' "${targets[@]}"
fi
if [[ "${1:-}" == --dry-run ]]; then
    echo "Preview only. No changes made."
    exit 0
fi
echo "First turn off Open at login in Macemo, quit it, and remove its"
echo "Accessibility permission in System Settings if you enabled it."
read -r -p 'Type UNINSTALL to continue, or press Return to cancel: ' answer || exit 1
if [[ "$answer" != UNINSTALL ]]; then
    echo "Cancelled. No changes made."
    exit 0
fi

# Use the macOS Trash API. Do not automate Finder or permanently delete files.
# macOS Bash 3.2 treats an empty array as unset under nounset.
osascript -l JavaScript - ${targets[@]+"${targets[@]}"} <<'JS'
ObjC.import("AppKit")
function run(paths) {
    if ($.NSRunningApplication.runningApplicationsWithBundleIdentifier("app.macemo.Macemo").count > 0) {
        throw Error("Quit Macemo from its menu bar icon, then try again.")
    }
    const manager = $.NSFileManager.defaultManager
    for (const path of paths) {
        if (!manager.trashItemAtURLResultingItemURLError($.NSURL.fileURLWithPath(path), Ref(), Ref())) {
            throw Error("Could not move " + path + " to Trash. Check your permissions and try again.")
        }
        console.log("Moved to Trash: " + path)
    }
}
JS
if defaults read "$bundle" >/dev/null 2>&1 || [[ -f "$library/Preferences/$bundle.plist" ]]; then
    defaults delete "$bundle"
fi
echo "Macemo cleanup complete. Check Trash before emptying it."
