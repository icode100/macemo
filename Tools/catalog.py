#!/usr/bin/env python3
"""Regenerate the offline catalog. Normal builds need neither Python nor a network."""
import json
import re
import unicodedata
import urllib.request
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / ".build/data"
CACHE.mkdir(parents=True, exist_ok=True)
CLDR = "https://raw.githubusercontent.com/unicode-org/cldr/release-48/common/"
SOURCES = {
    "emoji-test.txt": "https://www.unicode.org/Public/17.0.0/emoji/emoji-test.txt",
    "unicode-license.txt": "https://www.unicode.org/license.txt",
    "en.xml": CLDR + "annotations/en.xml",
    "derived.xml": CLDR + "annotationsDerived/en.xml",
    "gemoji.json": "https://raw.githubusercontent.com/github/gemoji/master/db/emoji.json",
    "gemoji-license.txt": "https://raw.githubusercontent.com/github/gemoji/master/LICENSE",
    "emoji-data.json": "https://raw.githubusercontent.com/iamcal/emoji-data/master/emoji.json",
    "emoji-data-license.txt": "https://raw.githubusercontent.com/iamcal/emoji-data/master/LICENSE",
    "emojilib.json": "https://raw.githubusercontent.com/muan/emojilib/main/dist/emoji-en-US.json",
    "emojilib-license.txt": "https://raw.githubusercontent.com/muan/emojilib/main/LICENSE",
}
for filename, url in SOURCES.items():
    if not (CACHE / filename).exists():
        (CACHE / filename).write_bytes(urllib.request.urlopen(url, timeout=60).read())

def key(glyph):
    return glyph.replace("\ufe0f", "")

def slug(word):
    if word in ("+1", "-1"):
        return word
    ascii_word = unicodedata.normalize("NFKD", word.lower()).encode("ascii", "ignore").decode()
    return re.sub("[^a-z0-9]+", "_", ascii_word.replace("'", "")).strip("_")

def unique(items):
    return list(dict.fromkeys(x for x in items if x))

# Extra terms that people use in chat, including familiar Indian English and Hindi.
extra = {
    "🥺": "puppy_eyes puppy_dog_eyes pretty_please pleading",
    "🥹": "happy_cry happy_tears touched aww",
    "😂": "lol lmao laughing_crying haha",
    "🤣": "rofl lmfao rolling_laugh",
    "😭": "ugly_cry bawling rona",
    "😅": "nervous_laugh awkward",
    "🙃": "sarcasm upside_down",
    "🥲": "bittersweet happy_sad",
    "😮‍💨": "sigh relieved_face exhale",
    "🫠": "melt melting awkward embarrassed",
    "🫡": "salute yes_sir respect",
    "🤌": "chefs_kiss italian fingers",
    "🫶": "hand_heart love_hands",
    "👏": "applause clapping taali",
    "🙏": "thank_you thanks please namaste dhanyavad dhanyawaad shukriya pranam",
    "❤️": "love dil pyaar pyar",
    "🔥": "lit aag hot",
    "💯": "hundred perfect",
    "💀": "dead dying ded",
    "👀": "looking watching see",
    "🤔": "thinking hmm soch",
    "👍": "thumbsup yes good sahi",
    "👎": "thumbsdown nope",
    "💡": "idea lightbulb",
    "🤗": "hug hugs jhappi",
    "✅": "done tick green_tick complete",
    "❌": "wrong red_cross cancel",
    "✨": "sparkle shiny glitter",
    "🎉": "party congrats congratulations celebration",
    "🇮🇳": "india bharat tiranga indian flag_india",
    "🪔": "diwali deepavali diya lamp",
    "☕": "chai coffee tea",
    "🫓": "roti naan chapati",
    "🍛": "curry biryani rice",
    "🏏": "cricket ipl",
    "🛺": "rickshaw auto",
}
extra = {key(k): v.split() for k, v in extra.items()}
aliases = defaultdict(list)
tags = defaultdict(list)
for row in json.loads((CACHE / "gemoji.json").read_text()):
    e = key(row["emoji"])
    aliases[e].extend(row["aliases"])
    tags[e].extend(row["tags"])
for row in json.loads((CACHE / "emoji-data.json").read_text()):
    e = key("".join(chr(int(n, 16)) for n in row["unified"].split("-")))
    aliases[e].extend(row["short_names"])
for e, words in json.loads((CACHE / "emojilib.json").read_text()).items():
    tags[key(e)].extend(words)
for file in ("en.xml", "derived.xml"):
    for item in ET.parse(CACHE / file).iter("annotation"):
        tags[key(item.attrib["cp"])].extend((item.text or "").split(" | "))

# Group variants by name. Mixed-tone sequences are not always adjacent to their base.
# Store actual sequences, including mixed tones and special cases like handshakes.
groups, rows, by_name = [], [], {}
for line in (CACHE / "emoji-test.txt").read_text().splitlines():
    if line.startswith("# group: "):
        group = line[9:]
        if group == "Component":
            group = "People & Body"
        if group not in groups:
            groups.append(group)
    if not re.search(r"; (fully-qualified|component)\s+# ", line):
        continue
    emoji, version, title = line.split("# ", 1)[1].split(" ", 2)
    if "skin tone" in title and "; component" not in line:
        tones = "".join(str(ord(s) - 0x1F3FA) for s in emoji if 0x1F3FB <= ord(s) <= 0x1F3FF)
        if len(tones) == 2 and tones[0] == tones[1]:
            tones = tones[0]
        base = re.sub(r"(?:: |, )(?:medium-)?(?:dark|medium|light) skin tone", "", title)
        base = base.replace(", ", ": ", 1) if ":" not in base else base
        base = base.removesuffix(": person, person")
        variants = by_name[base][-1]
        assert tones and tones not in variants, (line, base)
        variants[tones] = emoji
        continue
    e = key(emoji)
    codes = unique(map(slug, aliases[e] + [title]))
    if e in ("👍", "👎"):
        codes.insert(0, "thumbsup" if e == "👍" else "thumbsdown")
    # Preserve the established spelling of multiword shortcuts. Hyphens and spaces
    # normalize to underscores in both the index and the query.
    words = unique(map(slug, extra.get(e, []) + tags[e]))
    words = [w for w in words if w not in codes]
    rows.append([emoji, groups.index(group), title, unique(codes), words, {}])
    by_name[title] = rows[-1]

# Every displayed primary shortcut must lead back to its own glyph.
used = set()
for glyph, group, name, codes, words, variants in rows:
    primary = next((c for c in codes if c not in used), None)
    if primary is None:
        primary = slug(name) + "_" + format(ord(glyph[0]), "x")
    assert primary not in used and primary
    used.add(primary)
    codes[:] = unique([primary] + codes)

out = ROOT / "Resources"
with (out / "Emoji.tsv").open("w") as db:
    for glyph, group, name, codes, words, variants in rows:
        values = [glyph, str(group), name, " ".join(codes), " ".join(words),
                  " ".join(t + ":" + g for t, g in variants.items())]
        assert not any("\t" in v or "\n" in v for v in values)
        print(*values, sep="\t", file=db)
with (out / "Notices.txt").open("w") as notices:
    for title, src in [("Unicode Emoji 17 and CLDR 48", "unicode"), ("GitHub gemoji", "gemoji"),
                       ("Cal Henderson emoji-data", "emoji-data"), ("Emojilib", "emojilib")]:
        print(title, file=notices)
        for file, url in SOURCES.items():
            if file.startswith(src) or (src == "unicode" and file in ("emoji-test.txt", "en.xml", "derived.xml")):
                print(url, file=notices)
        print("\n" + (CACHE / (src + "-license.txt")).read_text() + "\n", file=notices)
print(groups)
print(len(rows), "base entries,", sum(1 + len(r[5]) for r in rows), "glyphs,",
      sum(len(r[3]) + len(r[4]) for r in rows), "shortcut and keyword mappings")
