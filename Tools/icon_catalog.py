#!/usr/bin/env python3
"""Regenerate Macemo's tiny, vector-only macOS 26+ icon catalog.

This standalone writer targets the CoreUI v17 layout for a single icon with
two layers. It requires macOS assetutil, but no Xcode installation. Normal
builds ship the checked-in catalog. No platform-private code runs in Macemo.
"""
import json
from pathlib import Path
from struct import pack
import subprocess
import tempfile

DESTINATION = Path(__file__).resolve().parents[1] / "Resources/Assets.car"
VECTOR, COLOR, ICON, STACK, GROUP = 181, 217, 220, 245, 246
KEY_FIELDS = (7, 1, 2, 17, 9, 10, 14, 12, 19, 18)
APPEARANCES = {
    "NSAppearanceNameDarkAqua": (1, "Dark", (0.098, 0.098, 0.098), "#ffcd2f"),
    "NSAppearanceNameAqua": (8, "Light", (1, 0.802, 0.185), "#1b1811"),
    "ISAppearanceTintable": (10, "Tint", (0.1, 0.1, 0.1), "#ffffff"),
}


def smile(ink):
    # Same 100-unit path and inset as Artwork.swift. The system clips the tile.
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 100 100">
<g transform="translate(5.7 5.7) scale(.886)" fill="{ink}">
<circle cx="28.5" cy="32" r="8.5"/><circle cx="28.5" cy="68" r="8.5"/>
<path d="M58 17 C80 34 80 66 58 83" fill="none" stroke="{ink}" stroke-width="13.5" stroke-linecap="round"/>
</g></svg>'''.encode()


# The BOM container is big-endian. CoreUI keys and payloads are little-endian.
def big(*values):
    return pack(f">{len(values)}I", *values)


def words(*values):
    return pack(f"<{len(values)}I", *values)


def shorts(*values):
    return pack(f"<{len(values)}H", *values)


def archive(sections):
    data = bytearray(512)
    blocks = [big(0, 0)]
    names = bytearray(big(len(sections)))

    def block(payload):
        data.extend(bytes(-len(data) % 16))
        blocks.append(big(len(data), len(payload)))
        data.extend(payload)
        return len(blocks) - 1

    def tree(entries, fixed_keys):
        rows = sorted(entries.items())
        leaf = bytearray(pack(">HHII", 1, len(rows), 0, 0))
        for key, value in rows:
            key_id = block(key)
            leaf += big(block(value), key_id)
        # Fixed-size rendition keys also have an inline lookup table.
        extra = b"".join(key for key, _ in rows) if fixed_keys else b""
        key_size = 2 * len(KEY_FIELDS) if fixed_keys else 0xffffffff
        assert len(leaf) + 4 <= 4096
        index = block((leaf + bytes(4) + extra).ljust(4096 + len(extra), b"\0"))
        return b"tree" + big(1, index, 4096, len(rows)) + b"\0" + big(key_size, 0)

    for name, body in sections.items():
        if isinstance(body, dict):
            body = tree(body, name == "RENDITIONS")
        names += big(block(body)) + bytes([len(name)]) + name.encode()
    names_offset = len(data)
    data += names
    data.extend(bytes(-len(data) % 16))
    index = len(data)
    data += big(len(blocks)) + b"".join(blocks) + big(0, 0)
    data[:32] = b"BOMStore" + big(1, len(blocks) - 1, index, len(data) - index, names_offset, len(names))
    return data


def property_data(tag, data):
    return words(tag, len(data)) + data


def raw(data=b""):
    return b"DWAR" + words(0, len(data)) + data


def reference(part, identifier):
    return shorts(1, 85, 2, part, 17, identifier)


def layers(references):
    # The icon stack holds the background and a group. The group holds the smile.
    records, material, lighting = bytearray(), bytearray(), bytearray()
    for part, identifier in references:
        size = 1024 if part == VECTOR else 0
        records += pack("<6IfI", 0, 0, 0, size, size, 0, 1.0, 16)
        records += reference(part, identifier) + words(0)
        if part == GROUP:
            material += pack("<IfBI", 2, 0.5, 1, 0)
            lighting += pack("<IfIfI", 1, 0.25, 3, 0.35, 0)
        else:
            material += pack("<IfBI", int(part == VECTOR), 0, 1, 0)
            lighting += bytes(20)
    count = len(references)
    fields = [(1012, records), (1020, material), (1021, lighting), (1022, bytes(count * 12))]
    return b"".join(property_data(tag, words(count, 0) + payload) for tag, payload in fields)


def catalog():
    renditions, facets = {}, {}
    appearances = {b"NSAppearanceNameSystem": shorts(0)}

    def item(part, identifier, name, layout, body, *, look=0, kind=b"", size=0,
             scale=0, flags=0, properties=b"", file=None):
        key = shorts(look, 85, part, identifier, 0, 0, 0, 1, 0, 0)
        facets[name.encode()] = shorts(0, 0, 3) + reference(ICON if part == STACK else part, identifier)
        properties += property_data(1004, pack("<If", 0, 1 if kind else 0))
        if part == STACK:
            properties += property_data(1005, words(20, 0) + b"public.layeredimage\0")
        properties += property_data(1006, words(1))
        header = pack("<4s5I4s3I128s", b"ISTC", 1, flags, size, size, scale,
                      kind, 0, 0, layout, (file or name).encode())
        renditions[key] = header + words(len(properties), 1, 0, len(body)) + properties + body

    for appearance, (mode, suffix, background, ink) in APPEARANCES.items():
        appearances[appearance.encode()] = shorts(mode)
        bg, fg = mode + 10, mode + 20
        rgb = b"RLOC" + words(1, 1, 4) + pack("<4d", *background, 1)
        item(COLOR, bg, "Macemo/Color" + suffix, 1009, rgb)
        item(VECTOR, fg, "Macemo/Smile" + suffix, 9, raw(smile(ink)), kind=b" GVS", flags=4, file="smile.svg")
        item(GROUP, 2, "Macemo/Group", 1020, raw(), look=mode, kind=b"ATAD",
             scale=100, properties=layers([(VECTOR, fg)]), file="IconGroup")
        item(STACK, 1, "Macemo", 1019, raw(), look=mode, kind=b"ATAD", size=1024,
             scale=100, properties=layers([(COLOR, bg), (GROUP, 2)]), file="Macemo.iconstack")

    header = b"RATC" + words(1011, 17, 0, len(renditions))
    header += pack("128s256s20x", b"Macemo", b"Macemo") + words(2, 1, 1)
    return archive({
        "CARHEADER": header,
        "RENDITIONS": renditions,
        "FACETKEYS": facets,
        "APPEARANCEKEYS": appearances,
        "KEYFORMAT": b"tmfk" + words(0, len(KEY_FIELDS), *KEY_FIELDS),
        "EXTENDED_METADATA": pack("4s256x256s256s256s", b"META", b"26.0", b"macosx", b"Macemo"),
    })


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "Assets.car"
        path.write_bytes(catalog())
        subprocess.run(["assetutil", "--update-bitmap", path], check=True)
        subprocess.run(["assetutil", "--validate-file", path], check=True)
        info = json.loads(subprocess.check_output(["assetutil", "--info", path]))
        styles = {r["Appearance"] for r in info
                  if r.get("AssetType") == "IconImageStack" and r["Name"] == "Macemo"}
        if styles != set(APPEARANCES):
            raise ValueError(f"Unexpected icon appearances: {styles}")
        DESTINATION.write_bytes(path.read_bytes())
