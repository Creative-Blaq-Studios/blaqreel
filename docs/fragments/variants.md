# Variants: every language, and hooks (for the integration step)

What users can now do, to merge into `reference.md` (the spec, the command
line, Output), `README.md`, `SKILL.md` (finishing a reel), `INSTALL.md`
(the multilingual model) and the changelog. Nothing here edits those files.

## Changelog entry

- **Every language.** `dart run blaq_reel translate <reel> --to fr,de,pt`
  translates a narrated reel with the person's own Claude Code: each line
  for speech, its anchors moved onto the words the action lands on in that
  language, the text the screens show written as the app shows it there,
  and the chapters, intro, end card and hooks. `voice`, `align`, `script`,
  `stills` and `render` take `--lang fr` (or `fr,pt`, or `all`); a render in
  French draws the app's screens in French and writes
  `<reel>[-<format>].fr.mp4` with French captions, chapters and poster.
  Listening to another language uses whisper.cpp's multilingual model,
  which `voice setup` now fetches (checked against its published SHA-1).
- **Hooks.** A spec's `hooks` holds alternative openings. `render <reel>
  --hooks` makes one video per hook (`-hook1`, `-hook2`, …), voicing only
  the hook's own lines and moving the rest of the reel by what the hook's
  length changes; `draft --hooks 3` drafts three to test. The studio's
  switcher lists a reel's languages and hooks, previews any of them, and
  translates.

## Languages

### How a language is kept: a file beside the reel

`translate` writes `app_reels/specs/<reel>.<lang>.json`, beside
`<reel>.json`. It holds only what the language changes, and is laid over
the reel's spec whenever the language is read (`mergeVariant`): maps merge
key by key, anything else (a list, a value) replaces the reel's.

```json
{
  "variantOf": "tour",
  "language": "fr",
  "source": "d419340ad3a7db77",
  "voice": {"provider": "kokoro", "voice": "ff_siwis", "pace": 150, "names": ["Tally"]},
  "lines": [
    {"screen": "home", "say": "Où est passé l'argent de ce mois-ci ?", "chapter": "Votre mois", "hold": 0.3},
    {"screen": "home", "say": "et ajouter une dépense ne prend qu'un tap sur [Ajouter].",
     "do": {"Ajouter": {"tap": {"type": "AddButton"}, "go": "add"}}},
    {"screen": "add", "say": "Tapez le [montant], dites ce que c'était,",
     "do": {"montant": {"type": {"text": "12,45", "into": {"type": "AmountField"}}}}}
  ],
  "end": {"line": "Comptez sur elle."},
  "hooks": [{"say": "Encore perdu le fil de vos dépenses ?"}]
}
```

| Key | |
| --- | --- |
| `language` | the tag (`fr`, `pt`, `pt-br`, `zh-hant`): lowercase, a language and an optional region or script. A reel's own spec may set it too (`"language": "fr"` for a reel written in French); without it a reel is English |
| `lines` | the whole script in the language. Each line keeps the reel's `screen`, `hold`, `look` and `borrow`; `say`, `chapter` and the keys of `do` are translated; typed text and pill labels are as the app shows them in the language |
| `voice` | merged into the reel's: the voice for the language (below); pace, tone and names stay |
| `open.lines`, `end.line`, `thumbnail.title` | translated, when the reel has them; the rest of `open`, `end` and `thumbnail` stays the reel's |
| `hooks` | the reel's hooks, translated. **A language never takes the reel's hooks**: a language file without `hooks` has none |
| `variantOf`, `source`, `problems` | what the file is: the reel, a hash of what was translated (`translationSource`: every line's words, anchors, typed text and chapter, the hooks, intro, end line and poster title), and what the checks still found. Not laid over the reel |

**Why a file beside the reel, not a `languages` block in it.** The reel's
spec stays the one place for its look, music, format and intro, so a
change there reaches every language; the studio saves the English reel
without touching the translations, and the other way round; a language is
removed by deleting one file; a language's diff in git is the language
alone; and the voice, take and timing already live per reel name
(`app_reels/voice/<reel>.fr/`). The cost: a change to the English lines
(a new line, a moved action) does not reach a translation by itself.
`source` makes that visible: `translate` says "the reel changed since it
was translated", the studio marks the language "reel changed", and
`translate --force` translates it again.

### Names: a reel and its variants

A variant is named by its reel and tags joined by dots (a reel's own name
has none): `tour.fr`, `tour.hook2`, `tour.fr.hook2`. That is the name the
voice folder, the studio and `--lang`/`--hooks` use underneath; it can also
be given directly (`voice tour.fr`, `stills tour.pt.hook1`).

| | |
| --- | --- |
| spec | `app_reels/specs/tour.fr.json` (a language); hooks live in the reel's (or the language's) `hooks` |
| voice | `app_reels/voice/tour.fr/take.wav`, `timing.json`, `voice-script.txt`, `tts.txt`; a hook's `app_reels/voice/tour.hook2/`, `tour.fr.hook2/` |
| line cache | shared: `app_reels/voice/tour/lines/`, keyed by text, provider, voice and speed as before |

### The command line

| Command | |
| --- | --- |
| `translate <reel> --to fr,de,pt [--force]` | Writes `<reel>.<lang>.json` for each. A language already there is left alone (the output says whether it is up to date) unless `--force`. The reel's own language is skipped. Prints Claude's steps, then each file with its voice, a note when the voice had to change provider, and the problems still left. Exits 0 with problems: the file is written, problems listed in it as `problems`. |
| `voice <reel> --lang fr` | Voices `tour.fr` (`--lang fr,pt`, or `all` for the reel and every language). Kokoro is phonemised in the voice's language; the take is listened to in the language. |
| `align <reel> --lang fr [--audio file]` | Times a recording of the French script, with the multilingual model. |
| `script <reel> --lang fr` | The French voice script and TTS text. |
| `stills <reel> --lang fr --at 4,9` | Stills of the French reel: `out/stills/tour-wide.fr-4.0s.png`. |
| `render <reel> --lang fr` | `--lang fr,pt` or `all` (the reel and every language it has). A language that has not been translated stops the command with the `translate` to run. |

### Files a language renders to

The language is always the last tag before the extension, so a language's
files sort beside the reel's and every rule about finals still holds:

```
app_reels/out/tour-wide.fr.mp4
app_reels/out/tour-wide.fr.srt            captions, in French
app_reels/out/tour-wide.fr.vtt
app_reels/out/tour-wide.fr.chapters.txt   French chapter names
app_reels/out/tour-wide.fr.jpg            the poster, French title
app_reels/out/tour-wide-4k.fr.mp4         a 4K render
app_reels/out/tour-wide-loop.fr.gif       its loop (any size of final)
app_reels/out/tour.fr.mp4                 in the app's own format
```

`isRenderOf(name, 'tour.fr')` matches these and not the English;
`isRenderOf(name, 'tour')` matches only the English, and with
`variants: true` every language and hook too. `compareOutputs` keeps each
final with what sits beside it, language by language. `clean` keeps a
language's captions, chapters, poster and loop while its final (at either
size) is there, and removes them with it. The studio's render dialog lists
the outputs of the variant open in the editor.

### The app in that language

A render of a language pumps the app with the device's language set to it
(`tester.platformDispatcher.localeTestValue` and `localesTestValue`), so
an app whose `MaterialApp` follows the device needs nothing beyond giving
the host the app's own `localizationsDelegates` and `supportedLocales`, as
`main.dart` does. An app fixed to one language reads the documented hook:

```dart
final host = ReelHost(
  wrap: (screen) => MaterialApp(
    locale: reelLocale, // the language being rendered; null for the reel's own
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: screen,
  ),
);
```

`init`'s `host.dart` now says so in a comment. Once the reel is mounted,
BlaqReel looks at the `Localizations` the app built: if none is in the
language, the screens stay in the app's own and the render says so, once
per language: `the app has no French (fr) localizations, so its screens
stay in en. Add fr to its supportedLocales and delegates, or set
locale: reelLocale in app_reels/host.dart.` `translate` says the same
before it starts when the app has no strings for the language.

### What the translation does, and checks

Claude (run as the drafter is: `claude -p`, `--strict-mcp-config`,
`--effort medium`, no tools) is given each line with what each bracketed
phrase does ("taps AddButton "Add", then goes to the screen "add""), the
text the screen shows, the hooks, intro, end line and poster title, the
app's copy file (for its terms), and **the app's own words in both
languages, from its ARB files** (`l10n.yaml`'s `arb-dir` and
`template-arb-file`, else `lib/l10n/`). It answers words only: per line
`say`, `anchors` (each original phrase to its translation), `shown` (each
typed text or label to its translation) and `chapter`.

BlaqReel builds the rest, so the structure cannot drift: each line keeps
its screen, hold, look and borrow; each `do` keeps its actions under the
translated anchor; typed text and pill labels become the `shown` text; a
part named by its text (`{"type": "AppBtn", "text": "Save"}`) is renamed
to the app's own word in the language from the ARB files (`Enregistrer`,
in capitals when the part shows it in capitals), so taps land on the
translated screen. An anchor Claude mapped but forgot to bracket in `say`
is bracketed where it stands when it is there exactly once
(`bracketAnchors`).

`checkTranslation` then holds it to the model:

- the same number of lines (and hooks, and hook lines), in order;
- brackets pair and do not nest; every `do` key is a bracketed phrase of
  its line (`NarratedLine.fromJson`'s anchors);
- no digits in `say` (numbers are words for the voice); typed text that
  had figures still has them;
- a line that starts a chapter still names one;
- the words come to 0.7 to 1.45 times the original's, and no line is more
  than 1.6 times its original and three words.

Problems go back to Claude once with its answer; the better answer is kept
(the second on a tie) and written with what is still wrong, as the
drafter does.

### Voices per language

`translate` picks the voice (`translatedVoice`), keeping pace, tone and
names:

| The reel's provider | The translation |
| --- | --- |
| `kokoro` | Kokoro's voice for the language when it has one; else **Azure's native voice** for it, with a note (needs `AZURE_SPEECH_KEY` and `AZURE_SPEECH_REGION`) |
| `azure` | Azure's native voice for the language (`fr-FR-DeniseNeural`, `de-DE-KatjaNeural`, …) |
| `openai`, `elevenlabs` | the same voice: both speak many languages as they are |
| `say` | the macOS voice for the language (drafts only, as before) |
| `file` | a recording cannot be translated: Kokoro (or Azure) voices it until a recording in the language is `align`ed |

**Kokoro speaks:** English (American `af_heart`, British `bf_emma`),
Spanish (`ef_dora`), French (`ff_siwis`), Hindi (`hf_alpha`), Italian
(`if_sara`), Japanese (`jf_alpha`), Brazilian Portuguese (`pf_dora`, also
for `pt`) and Mandarin Chinese (`zf_xiaobei`). The language it is
phonemised in follows the voice's first letter (`a` en-us, `b` en-gb, `e`
es, `f` fr-fr, `h` hi, `i` it, `j` ja, `p` pt-br, `z` cmn).
**Kokoro cannot voice** German, Dutch, Swedish, Polish, Turkish, Korean,
Russian, Arabic, European Portuguese (`pt-pt`), Afrikaans, Zulu, Swahili or
any other language: those go to Azure (or a provider the person names).

### Listening in other languages

- `voice setup` also downloads whisper.cpp's multilingual base model,
  `ggml-base.bin` (about 148 MB), from the same place as the English one
  (`huggingface.co/ggerganov/whisper.cpp`), and checks both downloads
  against the SHA-1 whisper.cpp publishes (`465707469f…` and
  `137c40403d…`); a broken download is deleted and reported. `doctor` lists
  the model as optional.
- English keeps `ggml-base.en.bin`. Every other language listens with
  `ggml-base.bin` and `-l <language>` (`pt` for `pt-br`), still with DTW
  token times (`-dtw base`).
- Matching ignores accents (`normWord` folds é to e, ß to ss) and keeps
  any script's letters, so a French or Portuguese word matches as heard.
- **Numbers heard as digits** are written out in French, Portuguese,
  Spanish, German and Italian (`numberWordsIn`), with thousands grouped by
  a point or a space. In any other language a number stays as heard and
  the script's words for it are spread between their matched neighbours
  (interpolation), as a misheard word is.
- French sets a space before `?`, `!`, `:` and `;`, so the mark is a word
  of its own in the script; it is never heard and is timed between its
  neighbours. Harmless; the captions keep the space.

## Hooks

### The spec key

```json
"hooks": [
  {"say": "Lost track of your spending again?"},
  {"say": "Your [money], all in one place.", "do": {"money": {"focus": {"type": "TotalCard"}}}},
  {"lines": [{"say": "Receipts pile up.", "screen": "add"}, {"say": "Not any more."}], "replaces": 1}
]
```

Each hook is a line (`say`, `screen`, `look`, `borrow`, `do`, `hold`,
`chapter`) that replaces the first line, or `{"lines": [...], "replaces":
N}` that replaces the first N lines with its own (N defaults to 1, and must
leave the reel at least one line). A hook line without a `screen` starts on
the first replaced line's; the hook's first line takes the replaced first
line's `chapter` when it has none, so the chapters stay. `withHook(spec,
n)` builds the reel opened with hook n.

### The command line

| Command | |
| --- | --- |
| `render <reel> --hooks` | One video per hook: `tour.hook1`, `tour.hook2`, … rendered as `tour-wide-hook1.mp4`, `tour-wide-hook2.mp4`. With `--lang fr`, the French reel's hooks (`tour-wide-hook1.fr.mp4`); with `--lang all`, every language's. Voices the hooks first (below). Not the reel's own opening: render that as usual. |
| `voice <reel> --hooks` | Voices the reel, then its hooks (with `--lang`, each language's). |
| `stills <reel> --hooks --at 1` | Stills of each hook. |
| `draft <reel> "…" --hooks 3` | Drafts three hooks beside the script (1 to 5): written to the spec's `hooks`. A revision (`--from`) without `--hooks` keeps the reel's. |

### Voicing a hook

`voiceHooks` voices only each hook's own lines; the rest come from the line
cache, as the reel was voiced. The take is rebuilt (`app_reels/voice/
tour.hook2/take.wav`), and only the hook's stretch of it is listened to.
The rest of the reel **keeps the word times it was heard at**, each line
moved from where it lay in the reel's take to where it lies in the hook's
(`hookTiming`): later by exactly what a longer hook adds, earlier for a
shorter one. The log says each hook's change: `tour.hook2/take.wav: 18.9 s
(+0.6 s on the reel), 7 of 7 hook words matched`.

A reel with no take for its words yet times its hooks from the pace, as it
does itself (nothing is voiced, and the log says so). A reel voiced from a
recording cannot voice its hooks: record each and `align` it.

### Drafting hooks

`draft --hooks N` (and the studio request's `hooks`) adds to the prompt:
N openings different in kind (a question the viewer asks, the result
first, the problem plainly said), each one line of at most 14 words on the
first line's screen, with a focus or lift but no tap. Each comes back as a
line, cleaned as lines are (`press` dropped), and is checked as the reel
opened with it (`checkHooks`: screens, brackets, anchors, targets, words
for numbers, the hook's length), with problems named `Hook 2: …`, sent
back once with the rest.

## The studio

- **The switcher** (the globe beside the reel's name, `#varBtn`): the
  reel's own language, each translation (its name in itself, whether it
  is voiced, "reel changed" when the reel's words moved on, how many
  problems are left, and "screens stay en" when the app has no strings in
  it), **Translate…**, and the openings: "As written" and each hook.
  Choosing one opens it as a reel of its own (`?reel=tour.fr`), with its
  script, plan, take, voice panel and render, exactly as the reel.
- **Editing a language** saves only what it changes from the reel into
  `tour.fr.json` (`overlayOf`), keeping its `source` and `problems`.
  **A hook is previewed, not edited**: edits are not saved (the toast says
  to change the reel's `hooks`).
- **Translate…**: tick languages (each marked Kokoro or Azure, and "has
  it"), or type other tags; "Translate again" forces. It runs as a job
  (Claude's steps in the Claude Code panel), then opens the first
  language made.
- Endpoints: `GET /api/n/variants?reel=` (`{reel, own, ownName,
  languages: [{lang, name, own, id, current, problems, voice, take,
  appHasIt}], hooks: [{n, id, say, replaces}], kokoro, suggest}`);
  `POST /api/n/translate {reel, to: [..] or "fr,pt", force}` starts a job
  (`kind: "translate"`, result `{translations: [{lang, file, skipped,
  name, problems, retried, voiceNote}]}`; 422 for a bad tag, 409 while one
  runs). `/api/spec`, `/api/n/plan`, voice, align, preview, final and
  outputs take a variant's name. `/api/specs` leaves language files out.
  `Studio` takes a `translator` (default `translateReel`) for tests.

## Engine and library (Dart API)

Pure, in `package:blaq_reel/narration.dart`:

- `variants.dart`: `ReelVariant` (`parse`, `id`, `stem`, `withHook`,
  `withoutHook`), `mergeVariant`, `overlayOf`, `specLanguage`,
  `baseLanguage`, `localeParts`, `translationSource`, `ReelHook`,
  `hooksOf`, `withHook`, `hookTiming`, `languageTag`, `variantMetaKeys`.
- `variant_files.dart`: `languageFile`, `languagesOf`, `readLanguageFile`,
  `readVariantSpec`, `translationIsCurrent`.
- `languages.dart`: `ReelLanguage`, `reelLanguages`, `reelLanguage`,
  `languageName`, `kokoroLanguages`, `translatedVoice`.
- `normWord` folds accents; `loopPath` keeps a language last.

Engine (`package:blaq_reel/blaq_reel.dart`): `reelLocale`, `localeOf`,
`localizedHost(host, lang)`, `reelLanguageOf(specs, id)`;
`ReelSpec.variant(dir, id)`; `ReelSpec.all` leaves language files out;
`blaqReelMain` builds a variant named in `BLAQ_REEL_NAME` or a worker
job, draws it with its language's host, and names its files by
`ReelVariant.stem`.

Command line (`lib/cli/`): `translate.dart` (`Translator`, `prompt`,
`assemble`, `checkTranslation`, `bracketAnchors`, `translateReel`,
`parseLanguages`, `Translation`, `TranslateOutcome`), `app_strings.dart`
(`AppStrings`, `remapText`), `variants_cli.dart` (`variantNames`,
`TranslateCommand`), `variants_studio.dart` (`variantsOf`, `saveVariant`),
`hook_draft.dart` (`hooksPrompt`, `hooksFromAnswer`, `checkHooks`,
`maxDraftHooks`), `voice/hooks.dart` (`voiceHooks`, `HookTake`),
`voice/numbers_more.dart` (`numberWordsIn`), `voice/sha1.dart`;
`BlaqHome.whisperMultilingualModel` and `whisperModelFor`,
`Whisper.locate(..., language:)`, `whisperArgs(language:)`,
`spellOutNumbers(language:)`, `downloadFile(sha1:)`, `kokoroLang` by voice,
`VoiceFiles.language`, `NarrationBrief.hooks`, `isRenderOf(variants:)`.

## Decisions made

- A language is a file beside the reel holding only what it changes (above).
- Variant names use dots, which a reel's own name never has, and the
  language goes last in file names, so every rule about finals (4K, loops,
  captions, clean) holds with one more tag.
- Claude translates words only; BlaqReel rebuilds the structure, so a `do`
  cannot lose an action or point at a screen that is not there.
- Parts named by text are renamed from the app's ARB files rather than by
  Claude, which cannot see the translated screens.
- The device's language is set rather than asking every host to change:
  an app that follows the device draws in the language with no edits.
- Hooks share the reel's line cache and keep its heard times; only the
  hook's own stretch is listened to.
- `--lang all` includes the reel's own language; `--hooks` renders only the
  hooks.
- A hook in the studio is a preview: its lines live in the reel's `hooks`.

## Limits

- A translation is a copy of the lines: a change to the reel's lines or
  actions after it reaches it only through `translate --force` (or by hand);
  `source` and the studio's "reel changed" say when.
- `overlayOf` cannot remove a key the reel has (an edit that deletes the
  end card's line in French brings the English one back).
- Japanese and Mandarin: Kokoro's voices are phonemised by espeak-ng here
  (Kokoro's own docs prefer its misaki front end for them), and a script
  with no spaces is one "word" a line, so alignment times those lines as a
  whole and spreads the anchors. Check them by ear.
- The multilingual base model hears less well than the English one: on the
  trial, 39 of 47 French words and 45 of 47 Portuguese matched (every
  anchor but one heard). A brand name is the usual miss ("Tally" heard as
  "notalie"); add it to `voice.names`, which also prompts the
  multilingual model.
- Typed text and money are written by Claude as the app would show them;
  BlaqReel checks figures stay figures but not the format. Look at a still.
- Number words: French, Portuguese, Spanish, German and Italian only.
- Not tried live: a language voiced by Azure (no key here), Japanese or
  Chinese end to end, `draft --hooks` against the real Claude (its prompt
  and checks are tested with a stand-in), and the studio's Translate
  dialog against the real Claude (the job is tested with a stand-in).

## Tests

`test/variants_test.dart` (names, stems, merging and overlays, the
translation source, hooks in place, hook timing shifting the rest of the
reel, voices per language, accent folding, loop names),
`test/variants_files_test.dart` (file names across `isRenderOf`,
`compareOutputs` and `clean`; `variantNames` for `--lang` and `--hooks`;
the commands' flags; the studio's switcher, a language's spec, plan and
save, the translate job), `test/translate_test.dart` (ARB reading and
pairing, the prompt, the language file built from an answer, every check,
the retry, writing and skipping files; Claude stood in for),
`test/voice_lang_test.dart` (whisper's `-l` and model, Kokoro's language,
number words, SHA-1 and a checked download from a local server, a
language's voice files), `test/reel_locale_test.dart` (a tiny localized
app drawn in French through `localizedHost`, `reelLocale` for a fixed app,
the once-only note for a missing language, a French spec through the
renderer), `test/hooks_test.dart` (drafting and checking hooks; voicing a
reel's hooks and a French reel for real, skipped without `voice setup`).
No network or Claude call is made.

## Tried for real

A throwaway app (three screens, `flutter_localizations` with English,
French and Portuguese ARB files, money through `intl`) with a seven-line
English reel of 47 words and three hooks:

- `translate tour --to fr,pt`: Portuguese clean in one Claude run. French
  took two: the first answer mapped its anchors but did not bracket them in
  the lines (six problems, all `anchor`); the second was clean. That is why
  `bracketAnchors` exists and the prompt now asks for the brackets plainly.
  Typed `12.45` came back `12,45` in both; `Save` became `Enregistrer` and
  `Salvar`, the app's own words.
- `voice tour --lang fr,pt --hooks`: Kokoro `ff_siwis` and `pf_dora`; 39 of
  47 French and 45 of 47 Portuguese words matched with the multilingual
  model. Every anchor word was heard but the Portuguese end line's `ele`
  (heard as "eles"), which was spread between its neighbours. Each
  language's three hooks voiced one line each, the other six from the
  cache.
- `render tour --lang all --format wide`: `tour-wide.mp4` (20.9 s),
  `tour-wide.fr.mp4` (25.0 s), `tour-wide.pt.mp4` (25.2 s), each with its
  `.srt`, `.vtt` and `.jpg`. The screens are in the language ("Dépensé ce
  mois-ci", "1 284,50 €", "€ 1.284,50"), the step label too ("ÉTAPE 02"),
  and the taps land on "Ajouter", "Enregistrer", "Adicionar", "Salvar" as
  those words are said.
- `render tour --hooks --format wide`: `tour-wide-hook1.mp4` (20.8 s),
  `-hook2` (21.5 s), `-hook3` (20.9 s): the rest of the reel moved by
  -0.1, +0.6 and -0.1 s, as the log said.
- The trial found two things, fixed: the step label was English in every
  language, and a frame drawn in the language before the host had loaded
  its fonts overflowed the app's Portuguese rows (the language is now set
  for the host's own pumps).
- The studio, on the same app, lists both languages (voiced, current) and
  the three hooks, and opens `tour.fr` with its French script, plan and
  take.
