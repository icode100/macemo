<img src="Previews/Macemo-Light.png" width="78" alt="Macemo">

# Macemo

Find an emoji even when you don’t know its name. Try **puppy eyes** for 🥺, **namaste** for 🙏, or paste an emoji to learn its shortcut. Macemo searches locally in your Mac’s menu bar. Version 1 adds stickers, GIFs and optional [update checks](#checking-for-updates).

[**Download Macemo v1 for macOS (.dmg)**](https://github.com/icode100/macemo/releases/download/v1/Macemo-v1-universal.dmg) · [SHA-256 checksum](https://github.com/icode100/macemo/releases/download/v1/SHA256SUMS.txt) · [Release notes](https://github.com/icode100/macemo/releases/tag/v1) · [Uninstall](#uninstall)

<img src="Previews/Browser.png" width="360" alt="Macemo’s emoji picker and keyword menu"> <img src="Previews/Suggestions.png" width="256" alt="Suggestions for the heart shortcut">

## Install

Macemo v1 runs on **macOS 13 or later** on both Apple silicon and Intel.

1. Quit Macemo if it’s already running. Open `Macemo-v1-universal.dmg`.
2. Drag **Macemo** onto the **Applications** shortcut. If you’re updating, replace the old copy.
3. Eject the Macemo disk image and open **Applications → Macemo**. Click `:)` in the menu bar or press **Control–Command–E**.

The DMG comes with a detached Macemo release signature. The app is ad hoc signed, without Apple Developer ID signing or notarization. If macOS blocks the app, see [Apple’s guidance](https://support.apple.com/en-in/102445) or [build from source](#build-and-test).

To check the download, save the [checksum file](https://github.com/icode100/macemo/releases/download/v1/SHA256SUMS.txt) next to the DMG and run this in that folder.

```sh
shasum -a 256 -c SHA256SUMS.txt
```

Look for `Macemo-v1-universal.dmg: OK`. If the check fails, discard the download.

### Verify the release signature

Download the [signature](https://github.com/icode100/macemo/releases/download/v1/Macemo-v1-universal.dmg.sig) and [public key](https://github.com/icode100/macemo/releases/download/v1/Macemo-release.pub) alongside the DMG. Verify the public key fingerprint against a trusted copy before using it. The Macemo v0 and v1 fingerprint is `SHA256:of8ZeNLdu7XSNIAkF0kCr7mrkqBohYVfWJxni89rMDY`.

```sh
ssh-keygen -lf Macemo-release.pub
```

If the fingerprint matches, run the following from that folder in the Mac’s default zsh shell.

```sh
ssh-keygen -Y verify -f <(awk 'NR == 1 {print "macemo", $1, $2}' Macemo-release.pub) -I macemo -n macemo-release -s Macemo-v1-universal.dmg.sig < Macemo-v1-universal.dmg
```

Look for a good signature for `macemo` with the trusted fingerprint. Stop if either check fails.

## Use it

On first launch, the picker opens in copy mode.

- **Find an emoji** by typing a word like `salute`, `puppy eyes`, `namaste`, `chai`, or `happy tears`. Paste an emoji into search for reverse lookup. Browse categories using the icons above the grid.
- **See every mapping** by right-clicking any emoji or choosing **All keywords** below the grid. The highlighted result shows its primary shortcut. Terms can match more than one emoji.
- **Add your own shortcut** through **All keywords → Add shortcut**. Pick an unused name. Remove it from the same menu.
- **Copy** by clicking an emoji or pressing Return. Choose a default skin tone with the waving hand. Right-click a result and open **Skin tones** to see its variants.
- **Open from the keyboard** with Control–Command–E when available. With autocomplete on, this inserts the selected emoji into the app that had focus. The menu bar picker always copies.
- **Pause or quit** via the gear or by right-clicking the menu bar icon. Open at login is optional.

## Stickers and GIFs

Open Macemo and select **Stickers** (⌘2). Return to **Emoji** with ⌘1. The starter pack includes 12 original reactions.

<img src="Previews/Stickers.png" width="320" alt="Light mode sticker picker with twelve original reactions"> <img src="Previews/Stickers-Dark.png" width="320" alt="Dark mode sticker picker with the crying face selected">

- **Import** with **+** or ⌘I. Select PNG, WebP, GIF or short MP4 files and choose a pack or type a new pack name. You can also drop files or paste an image with ⌘V in Stickers. Direct paste and drop use the **My stickers** pack.
- **Browse GIFs** using the **GIFs** filter. Only the selected animation plays. Reduce Motion in macOS stops automatic previews.
- **Organize** by right-clicking a sticker or choosing the pencil. Edit the name, pack and keywords. Try searching for `cat love`. Use the heart or Option-click to favorite a sticker. **Packs → Clear recent stickers** resets the recents list.
- **Share** by clicking a sticker or pressing Return, then paste with ⌘V in an app that accepts images. You can also drag a sticker into a compatible app. Macemo offers a PNG for still stickers and a GIF for animations. The destination app decides whether it accepts images or preserves animation. Macemo never presses Send.
- **Use a typing shortcut** with autocomplete enabled. In a compatible text field, type `:s` followed by Space, then search for `laugh`. Macemo selects the exact `:s` marker and opens Stickers. Press Return to copy, then ⌘V to replace the selection. Escape dismisses the picker. If the editor can’t verify and select the marker, open Macemo with Control–Command–E and press ⌘2.
- **Remove** an imported sticker by right-clicking, choosing **Remove…** and confirming. Macemo deletes its own copy and keeps the original file intact.

### Add stickers and GIFs from WhatsApp

Choose **Stickers → From WhatsApp…**. Use whichever option your version of WhatsApp supports.

1. **Copy an image.** If WhatsApp offers an image copy action for a sticker or GIF, copy it, then choose **Paste Image** in the WhatsApp dialog.
2. **Select files.** Choose **Choose Files or Folder…** and select saved PNG, WebP or GIF files. If an animation was saved as an MP4, select the clip directly to turn it into a silent GIF. The default pack is **WhatsApp**.
3. **Import a batch.** If you have a [chat export with media](https://faq.whatsapp.com/1180414079177245/), unzip it locally first. Choose the folder containing the WebP and GIF files and review the count before importing. The importer includes every top-level WebP and GIF image, even if unrelated to stickers. Choose individual files for finer control. An export may omit stickers. Keep any export private and remove it when you’re done.

Macemo only uses the images you supply. It skips chat transcripts and nested folders, never opens WhatsApp’s private storage and doesn’t sync with your account. Sharing produces a regular image. Macemo does not register a native WhatsApp sticker pack. Other apps can supply images through the same file, drag and paste options. If copying gives you a still image, import the original animated file instead.

Import up to 256 files per batch and 8 MiB per file. You can add more batches. Macemo removes source metadata and skips identical normalized copies.

| Input | Stored copy |
| --- | --- |
| PNG and still WebP up to 4,096 pixels per side | Transparent PNG up to 1,024 pixels on its longest side |
| GIF or animated WebP up to 180 frames, 2,048 pixels per side and 64 million total pixels | Looping GIF up to 480 pixels on its longest side. GIF conversion may change colors, timing or edge transparency. |
| MP4 up to 10 seconds, 1,920 pixels per side and 2,073,600 pixels per frame | Silent GIF at about 12 frames per second. Select clips individually. Folder import skips videos. |

Very large animations may exceed the 8 MiB output limit. For privacy, the folder importer skips everything except top-level WebP and GIF files. Clipboard imports also accept TIFF images.

## Checking for updates

**Macemo v0 users need to install a version with the updater once from a DMG.** The v1 updater requires a writable copy of `Macemo.app` in `/Applications` or `~/Applications`.

1. Open the gear menu and select **Check for Updates…**. The review window shows your installed version, the latest stable version and that release’s change notes. These come from [Macemo’s GitHub releases](https://github.com/icode100/macemo/releases). A push to a branch alone never triggers an update.
2. Choose **Later** or close the window to keep your current version. **Check automatically each day** is off by default. Enabling it only checks availability while Macemo runs.
3. Only **Update & Restart** downloads the selected release, checks the DMG against the bundled release key, verifies the app identity and newer build, then replaces Macemo and reopens it. Your stickers and preferences stay in place. macOS may require Accessibility approval again. If the app’s location prevents replacement, use the release DMG.

[See an example of the review window](Previews/Update-Example.png) with sample change notes.

The updater requires an immutable release with notes, a universal DMG and its matching detached signature. A missing or invalid signature blocks installation. The project release signature is separate from Apple Developer ID signing and notarization.

## Inline autocomplete

If you run Rocket, pause it before enabling Macemo so the two shortcuts don’t compete. Select **Enable…** in Macemo and grant access in **System Settings → Privacy & Security → Accessibility**. Reopen the menu bar picker after granting permission if needed.

Start a word with a colon and type a term. Try `:fir` for 🔥 or `:puppy_eyes` for 🥺. Use ↑ and ↓ to browse, Return or Tab to insert, and Escape to leave your text alone. An exact shortcut like `:thumbsup:` also expands on the closing colon. Use underscores for spaces while typing inline.

The popup uses the text caret where available and the pointer otherwise. Macemo checks the typed shortcut when the editor exposes its text range. For editors without that support it uses Shift–Left to select the shortcut, then sends Unicode text. Some apps handle these events themselves or provide limited Accessibility support. Use the menu bar picker to copy in those cases. Emoji appearance depends on the installed macOS font.

## Privacy

The picker needs no permissions to search or copy. When enabled, autocomplete uses a macOS event tap to detect shortcut boundaries and track the current colon query. It skips macOS secure input and recognized password fields. Focus changes, navigating away, and 12 seconds of inactivity cancel the query. No typed history is saved. Preferences, personal shortcuts, and up to 32 recently used emoji are stored locally. **Clear recent emoji** is in the gear menu. Pausing removes the event tap.

Search and import work offline. Update checks contact GitHub for public release information. Confirmed updates also fetch the DMG and signature from GitHub’s release servers. These requests never include search terms, clipboard contents, sticker data or account credentials. Like any web request they expose your connection’s IP address to the service.

Sticker search and import need no Accessibility access. Macemo reads images from the clipboard only on an explicit paste or drop. Copying replaces the current clipboard contents. The local sticker library stores normalized images, names, packs, keywords, favorites and up to 32 recent stickers. Short video conversion uses a private temporary copy that is removed after conversion. Back up the **Stickers** folder while Macemo is closed to keep these across a full uninstall.

## Uninstall

To keep your shortcuts for a future install, quit Macemo and move **Macemo.app** to Trash. For a full cleanup, follow the steps below. **Clearing preferences permanently erases personal shortcuts, recent emoji, the selected skin tone and settings. A full cleanup also moves the local sticker library to Trash.**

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
| `~/Library/Preferences/app.macemo.Macemo.plist` | Your shortcuts, recent emoji, update check preference and other settings. Clear them with the command below after quitting the app. |
| `~/Library/Caches/app.macemo.Macemo` | Temporary data, if present. |
| `~/Library/Saved Application State/app.macemo.Macemo.savedState` | Window state, if macOS saved it. |
| `~/Library/Application Support/app.macemo.Macemo` | Macemo v1 keeps imported images and sticker settings in the `Stickers/Library.sqlite` database here. The cleanup script includes this folder. Macemo v0 keeps the emoji catalog in the app. |

Macemo runs without App Sandbox and creates no app container in `~/Library/Containers`. There’s no need to delete anything there. The script leaves login items, Accessibility permissions and other users’ preferences to macOS.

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

Run `./build.sh` for the app alone. Run `./package.sh` with Python 3 available to build both architectures and create `build/Macemo-v1-universal.dmg` and `build/SHA256SUMS.txt`. The packaging tool resets file ownership to `root:wheel`, verifies the compressed image and compares its decompressed bytes with the original volume. Run `./Tests/preview.sh` in a graphical session to exercise the AppKit picker, private clipboard, local video conversion, update review window and a private text editor. It renders test screenshots to `.build/`. These tests do not require Accessibility and do not exercise a live global event tap.

## Data and artwork

The starter stickers are drawn by [StickerArt.swift](Sources/StickerArt.swift) and distributed with the project under the MIT license. Your imported stickers stay in your local library.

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
