<img src="Previews/Macemo-Light.png" width="78" alt="Macemo">

# Macemo

Find an emoji even when you don’t know its name. Try **puppy eyes** for 🥺, **namaste** for 🙏, or paste an emoji to learn its shortcut. Macemo runs offline in your Mac’s menu bar.

[**Download Macemo v0 for macOS (.dmg)**](https://github.com/icode100/macemo/releases/download/v0/Macemo-v0-universal.dmg) · [SHA-256 checksum](https://github.com/icode100/macemo/releases/download/v0/SHA256SUMS.txt) · [Release notes](https://github.com/icode100/macemo/releases/tag/v0) · [Uninstall](#uninstall)

<img src="Previews/Browser.png" width="360" alt="Macemo’s emoji picker and keyword menu"> <img src="Previews/Suggestions.png" width="256" alt="Suggestions for the heart shortcut">

## Install

Macemo v0 runs on **macOS 13 or later** on both Apple silicon and Intel.

1. Quit Macemo if it’s already running. Open `Macemo-v0-universal.dmg`.
2. Drag **Macemo** onto the **Applications** shortcut. If you’re updating, replace the old copy.
3. Eject the Macemo disk image and open **Applications → Macemo**. Click `:)` in the menu bar or press **Control–Command–E**.

The DMG is unsigned. Macemo has an ad hoc signature and Apple hasn’t notarized it. If macOS blocks the app, see [Apple’s guidance](https://support.apple.com/en-in/102445) or [build from source](#build-and-test).

To check the download, save the [checksum file](https://github.com/icode100/macemo/releases/download/v0/SHA256SUMS.txt) next to the DMG and run this in that folder.

```sh
shasum -a 256 -c SHA256SUMS.txt
```

Look for `Macemo-v0-universal.dmg: OK`. If the check fails, discard the download.

## Use it

On first launch, the picker opens in copy mode.

- **Find an emoji** by typing a word like `salute`, `puppy eyes`, `namaste`, `chai`, or `happy tears`. Paste an emoji into search for reverse lookup. Browse categories using the icons above the grid.
- **See every mapping** by right-clicking any emoji or choosing **All keywords** below the grid. The highlighted result shows its primary shortcut. Terms can match more than one emoji.
- **Add your own shortcut** through **All keywords → Add shortcut**. Pick an unused name. Remove it from the same menu.
- **Copy** by clicking an emoji or pressing Return. Choose a default skin tone with the waving hand. Right-click a result and open **Skin tones** to see its variants.
- **Open from the keyboard** with Control–Command–E when available. With autocomplete on, this inserts the selected emoji into the app that had focus. The menu bar picker always copies.
- **Pause or quit** via the gear or by right-clicking the menu bar icon. Open at login is optional.

## Inline autocomplete

If you run Rocket, pause it before enabling Macemo so the two shortcuts don’t compete. Select **Enable…** in Macemo and grant access in **System Settings → Privacy & Security → Accessibility**. Reopen the menu bar picker after granting permission if needed.

Start a word with a colon and type a term. Try `:fir` for 🔥 or `:puppy_eyes` for 🥺. Use ↑ and ↓ to browse, Return or Tab to insert, and Escape to leave your text alone. An exact shortcut like `:thumbsup:` also expands on the closing colon. Use underscores for spaces while typing inline.

The popup uses the text caret where available and the pointer otherwise. Macemo checks the typed shortcut when the editor exposes its text range. For editors without that support it uses Shift–Left to select the shortcut, then sends Unicode text. Some apps handle these events themselves or provide limited Accessibility support. Use the menu bar picker to copy in those cases. Emoji appearance depends on the installed macOS font.

## Privacy

The picker needs no permissions to search or copy. When enabled, autocomplete uses a macOS event tap to detect shortcut boundaries and track the current colon query. It skips macOS secure input and recognized password fields. Focus changes, navigating away, and 12 seconds of inactivity cancel the query. No typed history is saved. Preferences, personal shortcuts, and up to 32 recently used emoji are stored locally. **Clear recent emoji** is in the gear menu. Pausing removes the event tap.

## Uninstall

To keep your shortcuts for a future install, quit Macemo and move **Macemo.app** to Trash. For a full cleanup, follow the steps below. **Clearing preferences permanently erases personal shortcuts, recent emoji, the selected skin tone and settings.**

1. Open the gear menu, turn off **Open at login** if checked, then choose **Quit Macemo**. If the app is already gone, check **System Settings → General → Login Items**.
2. If you enabled autocomplete, remove Macemo from **System Settings → Privacy & Security → Accessibility**.
3. Reopen the DMG and double-click [Uninstall Macemo.command](Uninstall%20Macemo.command). Review the listed paths. Type `UNINSTALL` to confirm or press Return to cancel. The script moves matching apps and support files to Trash and clears Macemo preferences for your account. It checks the app’s bundle ID and refuses to run as root.
4. Eject the DMG. Review Trash before emptying it. You can delete the downloaded DMG and checksum separately.

To preview the cleanup in Terminal without making changes, run this with the DMG mounted.

```sh
"/Volumes/Macemo/Uninstall Macemo.command" --dry-run
```

### Manual cleanup and file locations

If you prefer manual removal or macOS blocks the script, follow steps 1 and 2 above. In Finder, press **Shift–Command–G** and paste a path below. Move only the listed Macemo items to Trash. Missing folders are normal.

| Path | What it contains |
| --- | --- |
| `/Applications/Macemo.app` or `~/Applications/Macemo.app` | The app and its bundled emoji catalog. If you put it elsewhere, remove that copy manually. |
| `~/Library/Preferences/app.macemo.Macemo.plist` | Your shortcuts, recent emoji and settings. Clear them with the command below after quitting the app. |
| `~/Library/Caches/app.macemo.Macemo` | Temporary data, if present. |
| `~/Library/Saved Application State/app.macemo.Macemo.savedState` | Window state, if macOS saved it. |
| `~/Library/Application Support/app.macemo.Macemo` | Macemo v0 keeps its catalog in the app. The cleanup script checks this exact folder in case it exists. |

Macemo v0 runs without App Sandbox and creates no app container in `~/Library/Containers`. There’s no need to delete anything there. The script leaves login items, Accessibility permissions and other users’ preferences to macOS.

To clear preferences using Terminal, run this once after quitting Macemo. If the domain doesn’t exist, there are no saved preferences to remove.

```sh
defaults delete app.macemo.Macemo
```

## Build and test

macOS 13 or newer, with Apple’s Command Line Tools. Builds use the host architecture. The app is signed locally with an ad hoc signature by default. Rebuilding or moving it can require granting access again. Set `MACEMO_SIGN_IDENTITY` to use a local signing identity.

```sh
./build.sh --test
open build/Macemo.app
```

Run `./build.sh` for the app alone. Run `./package.sh` with Python 3 available to build both architectures and create `build/Macemo-v0-universal.dmg` and `build/SHA256SUMS.txt`. The packaging tool resets file ownership to `root:wheel`, verifies the compressed image and compares its decompressed bytes with the original volume. Run `./Tests/preview.sh` in a graphical session to exercise the AppKit picker and a private text editor. It renders test screenshots to `.build/`. These tests do not require Accessibility and do not exercise a live global event tap.

## Data and artwork

The generated [catalog](Resources/Emoji.tsv) includes 1,923 base entries, 2,030 tone variants, and 21,557 shortcut and keyword mappings. Data comes from [Unicode Emoji 17](https://www.unicode.org/Public/17.0.0/emoji/emoji-test.txt), [CLDR 48](https://github.com/unicode-org/cldr/tree/release-48/common/annotations), [gemoji](https://github.com/github/gemoji), [emoji-data](https://github.com/iamcal/emoji-data), [emojilib](https://github.com/muan/emojilib), and a small curated list. See [attributions and licenses](Resources/Notices.txt). This is an independent dictionary. Exact search terms and ranking may differ from Rocket.

The build uses the checked-in resources. Optional regeneration with `python3 Tools/catalog.py` uses the downloads cached in `.build/data` or fetches public sources when missing.

On macOS 26 and newer the app icon follows the Mac’s icon appearance, even when Macemo is closed. Choose Automatic under **System Settings → Appearance** to follow Light and Dark Mode. The picker logo follows the window’s appearance, and AppKit adjusts the menu bar symbol for contrast. Older macOS versions use the original yellow app icon.

[Assets.car](Resources/Assets.car) contains the light, dark, and tintable icon layers. The optional [catalog generator](Tools/icon_catalog.py) writes the macOS 26 icon format and validates it with Apple’s `assetutil`. To regenerate, run `python3 Tools/icon_catalog.py` on macOS 26 or newer. Keep its SVG smile in sync with the picker and standalone icon paths in [Artwork.swift](Sources/Artwork.swift).

To regenerate the standalone light and dark icons, run

```sh
mkdir -p .build
swiftc Sources/Artwork.swift Tools/MakeIcon.swift -o .build/make-icon
.build/make-icon
iconutil --convert icns --output Resources/Macemo.icns .build/Macemo.iconset
iconutil --convert icns --output Resources/MacemoDark.icns .build/MacemoDark.iconset
```

## License

Macemo is an independent project by [icode100](https://github.com/icode100), released under the [MIT License](LICENSE). The bundled emoji data retains its [third-party licenses](Resources/Notices.txt).
