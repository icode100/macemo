"""Build a Macemo HFS+ image without saving the developer's file ownership."""
from pathlib import Path
import struct
import subprocess
import sys


def normalize_owners(image):
    # Only handle the uncompressed, single-extent HFS+ image made below.
    # Refuse unexpected layouts before writing anything to disk.
    def read(fmt, offset):
        return struct.unpack_from(">" + fmt, image, offset)

    def require(ok):
        if not ok:
            raise ValueError("Unexpected HFS+ image layout. Packaging stopped.")

    require(image[1024:1026] == b"PM" and image[1072:1082] == b"Apple_HFS\0")
    volume = read("I", 1032)[0] * 512
    header = volume + 1024
    require(image[header:header + 4] == b"H+\0\4")
    files, folders, block_size = read("III", header + 32)
    # HFSPlusVolumeHeader.catalogFile, followed by the attributes file.
    length, _, blocks, start, count = read("QIIII", header + 272)
    require(count == blocks and length <= blocks * block_size)
    require(read("Q", header + 352)[0] == 0)  # No extended attributes or ACLs.
    catalog = volume + block_size * start
    require(catalog + length <= len(image))

    # Walk the catalog leaf nodes. The offset table grows backwards from
    # the end of each node. Skip thread records, which don't have owners.
    first, last, size = read("IIH", catalog + 24)
    require(first and size >= 512)
    seen = set()
    entries = 0
    index = first
    while index:
        require(index not in seen and (index + 1) * size <= length)
        seen.add(index)
        node = catalog + index * size
        following, _, kind, _, records = read("IIbBH", node)
        require(kind == -1 and (index == last) == (following == 0))
        for i in range(records):
            end, offset = read("HH", node + size - 2 * (i + 2))
            require(14 <= offset < end <= size - 2 * (records + 1))
            record = node + offset + 2 + read("H", node + offset)[0]
            record_type = read("H", record)[0]
            require(record_type in (1, 2, 3, 4))
            if record_type in (1, 2):
                require(record + 80 <= node + end)
                # HFSPlusBSDInfo.ownerID and groupID. Preserve modes and flags.
                struct.pack_into(">II", image, record + 32, 0, 0)
                # makehybrid adds FinderInfo coordinates even to plain files.
                # Signed resources must be clean. Keep the Applications alias.
                if read("H", record + 42)[0] & 0xF000 != 0xA000:
                    image[record + 48:record + 80] = bytes(32)
                entries += 1
        index = following
    require(entries == files + folders + 1)  # Include the volume root.
    print(f"Set all {entries} file and folder owners to root:wheel")


def main(folder, destination):
    raw = destination.with_name("volume.dmg")
    subprocess.run(["hdiutil", "makehybrid", "-hfs", "-hfs-volume-name", "Macemo",
                    "-hfs-openfolder", folder, "-o", raw, folder], check=True)
    image = bytearray(raw.read_bytes())
    normalize_owners(image)
    raw.write_bytes(image)
    subprocess.run(["hdiutil", "convert", raw, "-format", "UDZO", "-o", destination,
                    "-quiet"], check=True)
    subprocess.run(["hdiutil", "verify", "-quiet", destination], check=True)
    # Verify that decompressing the final DMG reproduces the sanitized volume.
    check = destination.with_name("check.cdr")
    subprocess.run(["hdiutil", "convert", destination, "-format", "UDTO", "-o", check,
                    "-quiet"], check=True)
    if check.read_bytes() != image:
        raise ValueError("The compressed disk image failed its round-trip check.")


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
