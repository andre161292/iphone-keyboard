#!/usr/bin/env python3
"""Build the emoji list of the emoji panel from Unicode's emoji-test.txt.

Usage: build_emoji.py <path to emoji-test.txt>

  Get the file of the newest version from https://www.unicode.org/Public/emoji/latest/emoji-test.txt

Output: KeyboardCore/Sources/KeyboardCore/Resources/emoji.txt

  =people                 starts a category
  👋 👋🏻 👋🏼 👋🏽 👋🏾 👋🏿       an emoji, followed by its skin tones (5, or 25 for two people: rows by the
                          first person's tone, columns by the second's)
  ~🪏                      "~": newer than what every supported iOS has; shown if the system can draw it

The categories and what belongs in them follow Apple's emoji keyboard, which differs from Unicode's
groups (hearts are symbols, weather is nature, clothes go with people, …). Within a category the
order is Unicode's.
"""
import collections, os, re, sys

# Emoji 15.0 came with iOS 16.4; the deployment target is iOS 17.
ALWAYS_SUPPORTED = 15.0
CATEGORIES = ["people", "nature", "food", "activity", "travel", "objects", "symbols", "flags"]
GROUPS = {"Smileys & Emotion": "people", "People & Body": "people", "Animals & Nature": "nature", "Food & Drink": "food",
          "Activities": "activity", "Travel & Places": "travel", "Objects": "objects", "Symbols": "symbols", "Flags": "flags"}
SUBGROUPS = {"monkey-face": "nature", "heart": "symbols", "emotion": "symbols", "clothing": "people", "person-sport": "activity",
             "sky & weather": "nature", "music": "objects", "musical-instrument": "activity", "sound": "symbols", "hotel": "objects",
             "time": "objects"}
SINGLE = {"nature": "💥💫💦💨🎄🎋🎍✨", "people": "💋🎃🧳", "objects": "🎈🎉🎊🎎🎏🎐🧧🎀🎁🧨🔮🧿🧸🪅🪩🪆🖼📯🕳",
          "travel": "🎆🎇🎑🎢🎡🎠⛲🏟", "activity": "🎤🎧🎼🎨🎬🎪", "symbols": "🎵🎶🃏🎴🀄♠♥♦♣🕐🕑🕒🕓🕔🕕🕖🕗🕘🕙🕚🕛🕜🕝🕞🕟🕠🕡🕢🕣🕤🕥🕦🕧"}
TONE = re.compile("[\U0001F3FB-\U0001F3FF]")
bare = lambda s: TONE.sub("", s).replace("\uFE0F", "")
EXCEPTIONS = {bare(c): category for category, characters in SINGLE.items() for c in characters}


def main(path):
    group = subgroup = None
    version = None
    categories = collections.OrderedDict((c, []) for c in CATEGORIES)
    by_shape, by_name, toned = {}, {}, []
    for line in open(path, encoding="utf-8"):
        if line.startswith("# Version:"): version = line.split(":")[1].strip()
        elif line.startswith("# group:"): group = line.split(":", 1)[1].strip()
        elif line.startswith("# subgroup:"): subgroup = line.split(":", 1)[1].strip()
        m = re.match(r"^([0-9A-F ]+?)\s*; fully-qualified\s+# \S+ E([\d.]+) (.*)$", line)
        if not m or group == "Component": continue
        emoji = "".join(chr(int(x, 16)) for x in m[1].split())
        name = m[3].strip()
        if TONE.search(emoji):
            toned.append((emoji, name))
            continue
        # Drawn as the same few silhouettes since iOS 17.4 and gone from Apple's keyboard.
        if name.startswith("family: ") and float(m[2]) < 15.1: continue
        entry = {"emoji": emoji, "new": float(m[2]) > ALWAYS_SUPPORTED, "tones": []}
        by_shape[bare(emoji)] = by_name[name] = entry
        category = EXCEPTIONS.get(bare(emoji)) or SUBGROUPS.get(subgroup) or GROUPS[group]
        categories[category].append(entry)

    for emoji, name in toned:
        # Two people of different tones are often spelled as a sequence of their own ("👫" but
        # "👩🏻‍🤝‍👨🏼"): those are found by name.
        entry = by_shape.get(bare(emoji)) or by_name.get(re.sub(r"(: |, )[a-z-]+ skin tone(, [a-z-]+ skin tone)?$", "", name)) \
            or by_name.get(name.split(":")[0])
        if entry is None: sys.exit(f"no base for {emoji} {name}")
        entry["tones"].append(emoji)
    out = [f"; Unicode Emoji {version}, built by scripts/build_emoji.py"]
    for category, entries in categories.items():
        out.append("=" + category)
        for e in entries:
            def tones(s):
                t = TONE.findall(s)
                return t if len(t) == 2 else t * 2
            variants = sorted(e["tones"], key=tones)
            if len(variants) not in (0, 5, 25): sys.exit(f"{e['emoji']} has {len(variants)} skin tones")
            out.append(("~" if e["new"] else "") + " ".join([e["emoji"]] + variants))
    target = os.path.join(os.path.dirname(__file__), "../KeyboardCore/Sources/KeyboardCore/Resources/emoji.txt")
    open(target, "w", encoding="utf-8").write("\n".join(out) + "\n")
    print(version, {c: len(v) for c, v in categories.items()}, sum(map(len, categories.values())), os.path.getsize(target), "bytes")


if __name__ == "__main__":
    if len(sys.argv) != 2: sys.exit(__doc__)
    main(sys.argv[1])
