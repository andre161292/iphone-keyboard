#!/usr/bin/env python3
"""Build the search terms of the emoji panel, in German and English.

Usage: build_emoji_keywords.py <de.dict> <en.dict>

  The names and keywords are Unicode's (CLDR annotations). They are read from the files KDE's emoji
  picker ships them in: /usr/share/plasma/emoji/<language>.dict. Run build_emoji.py first.

Output: KeyboardCore/Sources/KeyboardCore/Resources/emoji_keywords.txt, in the order of emoji.txt:

  ❤️<tab>;rotes herz;herz;liebe;<tab>;red heart;emotion;heart;love;

The first term is the name. Terms are lower case without accents ("ä" is "a", "ß" is "ss"), just as
`EmojiSearch` reads what is typed.
"""
import os, re, struct, sys, unicodedata, zlib


def read(path):
    """The dictionary's emoji, each with its name and keywords."""
    raw = open(path, "rb").read()
    data = zlib.decompress(raw[4:])     # Qt puts the size in front
    position = 0

    def number():
        nonlocal position
        position += 4
        return struct.unpack_from("<I", data, position - 4)[0]

    def text():
        nonlocal position
        length = number()
        position += length
        return data[position - length:position].decode("utf-8")

    result = {}
    for _ in range(number()):
        emoji, name = text(), text()
        number()        # category
        result[emoji.replace("\uFE0F", "")] = [name] + [text() for _ in range(number())]
    if position != len(data): sys.exit(f"{path}: {len(data) - position} bytes left over")
    return result


def plain(term):
    folded = unicodedata.normalize("NFKD", term.casefold())
    folded = "".join(c for c in folded if not unicodedata.combining(c))
    return " ".join(re.findall(r"\w+", folded))


def main(german, english):
    resources = os.path.join(os.path.dirname(__file__), "../KeyboardCore/Sources/KeyboardCore/Resources")
    languages = [read(german), read(english)]
    out, missing = [], []
    for line in open(os.path.join(resources, "emoji.txt"), encoding="utf-8"):
        line = line.rstrip("\n")
        if line[0] in ";=": continue
        emoji = line.lstrip("~").split(" ")[0]
        columns = []
        for words in languages:
            terms = list(dict.fromkeys(filter(None, map(plain, words.get(emoji.replace("\uFE0F", ""), [])))))
            columns.append(";" + "".join(t + ";" for t in terms))
        if ";" in columns: missing.append(emoji)
        if columns != [";", ";"]: out.append("\t".join([emoji] + columns))
    target = os.path.join(resources, "emoji_keywords.txt")
    open(target, "w", encoding="utf-8").write("\n".join(out) + "\n")
    print(len(out), "emoji,", os.path.getsize(target), "bytes; without terms in a language:", len(missing), " ".join(missing))


if __name__ == "__main__":
    if len(sys.argv) != 3: sys.exit(__doc__)
    main(*sys.argv[1:])
