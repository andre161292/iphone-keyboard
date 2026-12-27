# Umlaut – die deutsche Swipe-Tastatur für iOS

Native iOS keyboard extension (UIKit) with Gboard-style glide typing, language-aware autocorrect,
next-word prediction and a SwiftUI host app for onboarding and settings. Types German (QWERTZ) and
English (QWERTY); more languages plug in the same way.

```
Umlaut/            SwiftUI host app (onboarding, Ausprobieren, Einstellungen, gelernte Wörter)
UmlautKeyboard/    Keyboard extension (UIInputViewController, key grid, gestures, suggestion bar, emoji)
KeyboardCore/      Swift package: layouts, lexicon, swipe decoder, autocorrect, predictor, settings
scripts/           Dictionary build pipeline
project.yml        xcodegen project definition
```

## Build

```sh
brew install xcodegen
xcodegen generate
open Umlaut.xcodeproj            # scheme "Umlaut" → run on device, then enable the keyboard in Settings
```

Simulator from the command line:

```sh
xcodebuild -project Umlaut.xcodeproj -scheme Umlaut \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO build
```

Engine tests (pure Swift, run on macOS):

```sh
cd KeyboardCore && swift test -c release -Xswiftc -enable-testing
```

Keyboard behaviour tests (`InputController` against an in-memory document) and UI tests that drive
the in-app demo keyboard and save screenshots to `/tmp/umlaut-ui`:

```sh
xcodebuild -project Umlaut.xcodeproj -scheme Umlaut -destination 'platform=iOS Simulator,name=iPhone 17' \
  CODE_SIGNING_ALLOWED=NO -only-testing:UmlautKeyboardTests test
xcodebuild -project Umlaut.xcodeproj -scheme Umlaut -destination 'platform=iOS Simulator,name=iPhone 17' \
  CODE_SIGNING_ALLOWED=NO -only-testing:UmlautUITests/DemoKeyboardUITests test
```

To try the real extension on a simulator without going through Settings:

```sh
xcrun simctl spawn booted defaults write -g AppleKeyboards -array \
  "de.codext.umlaut.keyboard" "de_DE@sw=QWERTZ-German;hw=Automatic" "emoji@sw=Emoji"
```

## Signing

### Your own Apple ID

The team and identifiers live in `Config/Signing.xcconfig`. To sign with your own Apple ID (a free
Personal Team works; apps then expire after 7 days), override them in a git-ignored local file and
regenerate the project:

```sh
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig   # set DEVELOPMENT_TEAM, APP_ID_PREFIX
xcodegen generate
scripts/install_device.sh
```

`APP_ID_PREFIX` becomes the app's bundle ID, `APP_ID_PREFIX.keyboard` the extension's and
`group.APP_ID_PREFIX` the shared app group.

### Sideloading

The `Build IPA` GitHub workflow builds an unsigned `Umlaut.ipa` (artifact on every push to `main`,
release asset on `v*` tags) for SideStore, AltStore or iloader, which re-sign it under your Apple ID.
`KeyboardSettings.resolveAppGroup` finds the app group each of them grants.

## Suggestion strip

`[✦] [clipboard]   word | WORD | word   [DE] [hide]` – every action exists once and is one tap
away: the assistant (while it is on), the clipboard history (while it is kept), up to three
suggestions with the primary one bold in the middle, the language badge (while several typing
languages are enabled; a tap switches) and hide-keyboard. Emoji sit on the comma key (hold), a
key of their own to its right (`KeyboardSettings.emojiKey`), or both. Holding the period key opens two rows of
punctuation; the lower one ends in a gear that opens the app's settings. While a glide is in flight the words give way to a live preview of the word
being traced, decoded off the main thread a few times a second. The strip's bottom 6 pt belong to
the top row of keys: a fast thumb that lands a little high types the key instead of picking a word.

## Fast typing

Touch handling (`KeyGridView`) is built so that no tap is ever lost or reordered: a second finger
commits the pending key first (two-thumb rollover, resolved on the layout that key may have
switched to), taps behind a glide in flight are queued and typed after it, a touch the system
cancels a moment after it landed is typed anyway, a thumb that skids over the space bar types a
space unless the cursor actually moved, the gaps between the caps are filled just enough for iOS to
deliver touches there (it drops them on fully transparent points of an extension), the strip below the bottom row and the side insets belong
to the nearest key, and the extension turns off the screen-edge gesture gates' touch delay
(`delaysTouchesBegan`), which otherwise holds back the keys along the edges. A key event never
reads the host document and hands the suggestion search to a background queue; the caps only
redraw when their state really changes.

## iPhone Duo

On the inner display (an iPhone with regular size classes both ways, 669 × 951 pt) the keyboard
picks its own metrics: upright, the keys keep phone proportions and stay below the fold; sideways,
the letter and symbol layers split into two thumb halves with the middle, where the fold runs,
left free, each half with its own space bar. „Einstellungen › iPhone Duo“ turns the split off. A
keyboard extension gets no hinge information, so the split follows the display, not the posture.

## In-app demo keyboard

The app's „Ausprobieren“ screen hosts the *same* keyboard UI (`KeyboardCoordinator` + `DemoKeyboardView`)
as a `UITextView.inputView`, so swipe typing can be tried before the extension is enabled. The keyboard
sources under `UmlautKeyboard/` are compiled into both targets; only `KeyboardViewController.swift`
(extension) and `UmlautKeyboard/InApp/` (app) are target-specific.

## Clipboard history

Off by default, because copied passwords and codes can end up in it. When switched on, the
keyboard remembers what was copied – text and images – and offers it again behind the
clipboard button at the leading edge of the suggestion strip. `ClipboardHistory` (KeyboardCore) keeps the entries as
`clipboard/index.json` plus image files in the app group; `ClipboardMonitor` (keyboard target,
also compiled into the app) feeds it from `UIPasteboard.general`. The pasteboard is only *read*
when its `changeCount` moved since the last capture (the count of the last clip is stored in
the shared settings, so app and extension never read the same clip twice) – reading shows the
system paste banner and, on iOS 16+, asks once whether Umlaut may paste from other apps. Images
are downscaled through ImageIO's thumbnail path (never decoded at full size in the extension)
and stored at ≤ 1280 px plus a 200 px preview. Picking a text entry types it; picking an image
puts it back on the pasteboard, from where the system's Paste command inserts it (a keyboard
cannot insert images). Clips marked as secret (`org.nspasteboard.ConcealedType` and friends) and the
assistant's API keys are skipped; the files are unreadable while the device is locked and stay
out of backups. „Einstellungen › Zwischenablage“ switches the history on and off, sets the
retention (1 hour … forever, pruned on every keyboard appearance) and lists the entries.
Reading the pasteboard needs „Vollen Zugriff“ like everything else the extension shares.

## AI features

Optional, off by default, and always with the user's own API key – there is no Umlaut server.
The app's „Einstellungen › KI“ screen takes a key per provider (Anthropic, OpenAI, Google; stored
in the keychain and shared with the extension through the app group; a key the keychain refuses is
not saved, and the screen says so), a default model and, per
feature, an override. Current model IDs live in `AIProvider.models`.

With the assistant on, a ✦ button (the sparkles glyph in an iridescent gradient, a circling ring
while a request runs) sits at the leading edge of the suggestion strip. It opens the AI panel
(`AIPanelView`) over the keys: **Korrigieren**,
**Umformulieren** (neutral / förmlich / locker / kürzer / länger), **Weiterschreiben**,
**Übersetzen** (six target languages) and **Antworten**. Each works on the selection when there is
one, otherwise on the text before the cursor (`AIText.source`, capped at 2000 characters); a result
card replaces that text or is inserted at the cursor, and the panel offers „Rückgängig“ while the
inserted text still ends the document. Two passive features are opt-in: every finished sentence is
proofread in the background and a differing correction shows up as a ✦ entry in the strip (a tap
swaps the sentence), and after a short pause at a word boundary the strip offers continuations.

`KeyboardCore/AI` holds the provider-independent part – models, prompts, the three wire formats
(`AIRequestBuilder`: Anthropic Messages, OpenAI Responses, Gemini `generateContent`), the
`URLSession` client and the keychain store – and is unit-tested without a network. `AIAssistant`
in the keyboard target picks model and key per feature and runs the requests. The extension needs
„Vollen Zugriff“ for the network; without it the panel says so.

## How the engine works

**Languages** – `KeyboardLanguage` (`.german`, `.english`) is the one switch everything hangs off:
the layout family, the bundled dictionary (`<lang>_words.txt`, `<lang>_bigrams.txt`), the orthography
(`LanguageRules`: abbreviations that don't end a sentence, digraph spellings such as `ue → ü`, cold-start
suggestions) and the personal dictionary file (`user-lexicon.json` for German, `user-lexicon-en.json`
for English). `KeyboardSettings.enabledLanguages` lists the languages the keyboard cycles through and
`currentLanguage` the one being typed; the app's „Sprachen“ section toggles them (the last one cannot be
switched off). With two or more enabled, the space bar shows the language name and a badge (`DE`/`EN`)
next to the hide-keyboard button switches to the next one. The extension keeps only the active
language's engine in memory (a second lexicon would cost another ~14 MB) and reloads on switch; typing
keeps working meanwhile, suggestions return once the engine is there. Adding a language: a case in
`KeyboardLanguage`, a layout family, a `LanguageRules` value, and `scripts/build_dictionary.py <lang>`.

**Layout** – `GermanLayouts` defines the QWERTZ layers (letters with ü/ö/ä keys, ß on long-press s;
with `KeyboardSettings.germanUmlautKeys` off – „Umlaut-Tasten“ in the app – the letters layer is
10/9/7 wide like QWERTY and ü/ö/ä sit first in the hold bubble of u/o/a; with
`KeyboardSettings.keyArrangement` („Tastenanordnung“) `StaggeredArrangement` offsets the home row by half a
key and sets shift and backspace apart (`compactShift` narrows shift so that y sits right below s), and `HoneycombArrangement` / `HoneycombGeometry` turn the keys into
interlocking hexagons, wide keys following the same zigzag, where the nearest cap takes a touch; `numberRow` adds a lower
row 1 … 0 above the letters; `Key.holdSymbol` is the symbol on a hold;
`SymbolConfiguration` holds the user's own places for symbols, edited in the app through `SymbolEditor`),
`EnglishLayouts` the QWERTY layers (10/9/7 letters, umlauts on long-press, `$` on the symbol layer);
`LayoutParts` holds what they share: function keys, both symbol layers and the digit block (arranged like
Gboard's), number pads, bottom row. `KeyboardGeometry` places keys for any size; `KeyMap` exposes letter centres to the engines. The
letter code space (`KeyAlphabet`, a–z + äöü) is shared: on QWERTY the umlaut codes fold onto a/o/u so
one swipe decoder, autocorrect and tap map serve every layout.

**Swipe decoding** (`SwipeDecoder`) – a SHARK²-style matcher with a language-model prior:

1. The finger path – every coalesced touch sample, with its timestamp – is de-jittered, smoothed and
   resampled to 24–64 equidistant points (more for longer gestures).
2. Candidate words come from (first key, last key) buckets around the start and end points (up to
   4×6 keys, the end looked for further out since fingers overshoot or lift early).
3. Each candidate's ideal path through its key centres is compared in a *location* channel
   (banded DTW) and a *shape* channel (normalised outline), whose weight grows with the length of
   the gesture; its keys must be passed in order; and every sharp turn of the finger – and every
   spot where it lingered – must be explained by one of its letters.
4. Scores are log-likelihoods summed with `languageWeight · log P(word | previous)`; learned words
   get at least the prior of a common word. Cheap checks and a quarter-resolution comparison
   prune candidates before the full comparison.

On human-like simulated gestures (`GestureSimulator`, `RealisticSwipeBenchmark`) top-1 is 0.96
(German) / 0.97 (English), top-3 above 0.99, at 0.3–0.5 ms per decode on a Mac. While the finger
still moves, the strip previews the word under it, decoded off the main thread.

**Autocorrect** (`Autocorrect`) – Damerau–Levenshtein with keyboard-aware costs (adjacent keys are
cheap substitutions), free-ish fixes for casing (`haus → Haus`) and digraphs (`schoen → schön`,
`strasse → Straße`), and conservative auto-apply rules so real words are never replaced.

**Prediction** (`Predictor`) – bigram successors (static corpus + personal), prefix completions with
context boost, sentence-start capitalisation.

**Personal dictionary** (`UserLexicon`) – learns words after two uses, learns bigrams, remembers rejected
corrections, stored as JSON in the app group.

**Dynamic hit targets** (`LetterPrior`, `KeyboardGeometry.keyFrame(at:prior:)`) – the invisible touch
areas move with the text, the drawn keys never do. After every keystroke the predictor turns the
dictionary completions of the current prefix and the bigram successors of the previous word into a
next-letter distribution, plus the chance that the word ends here (`P(word == prefix) / P(word starts
with prefix)`). Each tap is then decided by `priorWeight · log P(key) − ½ · (distance / σ)²` over the
neighbouring letter keys, so a likely letter owns the gaps around it and up to a quarter of its
neighbours' caps (after `kno`, w takes the edge of e), while every key keeps the central half of its
cap whatever the prediction. Once the word looks complete the space bar grows into the bottom row;
while it clearly goes on (`kön` → n) the likely letter reaches over the bar's top edge. Other function
keys are never affected, and a tap map offset, when learned, moves the centre a key is judged from.
Toggle: „Dynamische Tastenflächen“.

**Tap map** (`TapMap`) – SwiftKey-style adaptive hit targets. For every letter key the keyboard keeps
the running mean of where this user's finger lands relative to the printed centre (in units of the
key pitch, so one map serves every key size). It learns from committed words: a word left as typed
confirms every tap, a same-length autocorrection (`hakko → hallo`) re-attributes the wrong tap to
the neighbouring key that was meant, and reverting the correction with backspace takes the lesson
back. The hit test (`KeyboardGeometry.keyFrame(at:prior:offsets:)`) then judges every tap from the
learned centres, combined with the next-letter prior; function keys are never affected. One layer per
keyboard width and letter arrangement (portrait/landscape, QWERTZ/QWERTY), stored as JSON in the app
group; the host app shows it under „Deine Tap Map“ with a reset. Toggle: „Tippverhalten lernen“.

## Dictionary

`scripts/fetch_corpora.sh [de|en]` downloads the public sources (into `$CORPUS_DIR`, default `/tmp`),
`scripts/build_dictionary.py <de|en>` builds `<lang>_words.txt` (word, frequency; sorted by lowercase
spelling) and `<lang>_bigrams.txt`:

| Source | Used for |
| --- | --- |
| hermitdave/FrequencyWords (OpenSubtitles 2018, de / en) | conversational word frequencies |
| Leipzig Corpora Collection (de: deu_news_2023, deu_mixed-typical_2011; en: eng_news_2023; 300K sentences each) | casing (mid-sentence counts), bigrams, extra frequencies |
| de: davidak/wortliste, LibreOffice de_DE_frami (Hunspell) | validity filter, casing tie-breaks |
| en: dwyl/english-words, LibreOffice en_US (Hunspell) | validity filter, casing tie-breaks |

Words with two legitimate casings ship twice (`Sie`/`sie`, `Essen`/`essen`, `Dank`/`dank`). The
German list has 150k words, the English one 100k. English keeps contractions (`don't`, `that's`;
the news corpus is their only witness, OpenSubtitles splits them) and drops their apostrophe-less
typo forms (`dont`, `thats`) so autocorrect can fix them.

## Memory budget

Keyboard extensions are killed when they use too much memory; the limit is not documented and depends
on the device (on iOS 27 one was seen at 127 MB). Measured on the iOS 26 simulator (Release):
17.6 MB before the engine, 31.6 MB with the 137k-word lexicon loaded, about 43 MB while typing
and swiping. The lexicon is flat arrays only (no string-keyed dictionaries), the loader works on raw
UTF-8 bytes, and the emoji panel is created on first use. Its list (`emoji.txt`, built by
`scripts/build_emoji.py` from Unicode's data) marks emoji that not every supported iOS has; they appear once the system can draw them. The search terms
(`emoji_keywords.txt`, built by `scripts/build_emoji_keywords.py`) are the names and keywords of Unicode CLDR,
© Unicode, Inc., under the [Unicode License](https://www.unicode.org/license.txt). Only one language's lexicon is resident
at a time; switching languages swaps it. The extension logs these numbers under the
`de.codext.umlaut.keyboard` subsystem (`log stream --predicate 'subsystem == "de.codext.umlaut.keyboard"'`).

Text drawing keeps every emoji it has drawn in memory. So the app draws them once, on its first
launch and after an iOS update, into a file of small pictures in the shared container
(`EmojiPictures`), and the keyboard shows those; until then it draws text.
`scripts/measure_emoji_memory.sh` scrolls through all emoji both ways and prints the memory used.

## Privacy

Everything runs on device. "Voller Zugriff" is only needed for haptics and to share settings and the
personal dictionary between the app and the keyboard; nothing is sent anywhere.
