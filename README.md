<img src="Previews/Macemo-Light.png" width="78" alt="Macemo">

# Macemo

Find an emoji even when you don’t know its name. Try **puppy eyes** for 🥺, **namaste** for 🙏, or paste an emoji to learn its shortcut. Macemo runs offline in your Mac’s menu bar.

[**Download Macemo v0 for macOS**](https://github.com/icode100/macemo/releases/download/v0/Macemo-v0-universal.pkg) · [Release notes and checksum](https://github.com/icode100/macemo/releases/tag/v0)

<img src="Previews/Browser.png" width="360" alt="Macemo’s emoji picker and keyword menu"> <img src="Previews/Suggestions.png" width="256" alt="Suggestions for the heart shortcut">

## Install

Macemo v0 requires **macOS 13 or later**. The universal installer contains both Apple silicon and Intel builds.

1. Quit any running copy of Macemo.
2. Open `Macemo-v0-universal.pkg` and follow the installer. It puts the app in Applications and runs no installation scripts.
3. Open **Applications → Macemo**. Look for the `:)` symbol in the menu bar or press **Control–Command–E**.

**Signing status** — The installer is unsigned. The app has an ad hoc signature and has not been notarized by Apple. macOS may block installation. You can also [build from source](#build-and-test). To verify your download, place the installer and `SHA256SUMS.txt` in the same folder and run `shasum -a 256 -c SHA256SUMS.txt` there.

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

## Build and test

macOS 13 or newer, with Apple’s Command Line Tools. Builds use the host architecture. The app is signed locally with an ad hoc signature by default. Rebuilding or moving it can require granting access again. Set `MACEMO_SIGN_IDENTITY` to use a local signing identity.

```sh
./build.sh --test
open build/Macemo.app
```

Run `./build.sh` for the app alone. Run `./package.sh` to build both architectures, create the unsigned installer, compare its extracted payload to the original app, and generate the checksum in `build/`. Run `./Tests/preview.sh` in a graphical session to exercise the AppKit picker and a private text editor. It renders test screenshots to `.build/`. These tests do not require Accessibility and do not exercise a live global event tap.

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
