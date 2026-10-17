/// The languages a narrated reel can be translated into, and who can voice
/// each. Pure Dart: the command line chooses voices from it, the studio
/// names languages with it.
library;

/// What BlaqReel knows of one language: its name, and a voice for it from
/// each provider that has one.
class ReelLanguage {
  /// Its tag: `fr`, `pt-br`.
  final String tag;

  /// Its name in English: `French`.
  final String name;

  /// Its name in itself: `Français`.
  final String own;

  /// Kokoro's voice for it, or null when Kokoro cannot speak it.
  final String? kokoro;

  /// An Azure neural voice that speaks it natively.
  final String? azure;

  /// A macOS voice for drafts.
  final String? say;

  /// The word on a chapter's step label (`STEP 02`): `Étape`.
  final String step;

  /// A language.
  const ReelLanguage(
    this.tag,
    this.name,
    this.own, {
    this.kokoro,
    this.azure,
    this.say,
    this.step = 'Step',
  });
}

/// The languages BlaqReel has voices for, by tag. Kokoro speaks English
/// (American and British), Spanish, French, Hindi, Italian, Japanese,
/// Brazilian Portuguese and Mandarin Chinese; for the rest a translation is
/// voiced by Azure (or any hosted voice the person names).
const reelLanguages = <String, ReelLanguage>{
  'en': ReelLanguage(
    'en',
    'English',
    'English',
    kokoro: 'af_heart',
    azure: 'en-US-AvaMultilingualNeural',
    say: 'Tessa',
  ),
  'en-gb': ReelLanguage(
    'en-gb',
    'British English',
    'English',
    kokoro: 'bf_emma',
    azure: 'en-GB-SoniaNeural',
    say: 'Daniel',
  ),
  'es': ReelLanguage(
    'es',
    'Spanish',
    'Español',
    kokoro: 'ef_dora',
    azure: 'es-ES-ElviraNeural',
    say: 'Mónica',
    step: 'Paso',
  ),
  'fr': ReelLanguage(
    'fr',
    'French',
    'Français',
    kokoro: 'ff_siwis',
    azure: 'fr-FR-DeniseNeural',
    say: 'Thomas',
    step: 'Étape',
  ),
  'hi': ReelLanguage(
    'hi',
    'Hindi',
    'हिन्दी',
    kokoro: 'hf_alpha',
    azure: 'hi-IN-SwaraNeural',
    say: 'Lekha',
    step: 'चरण',
  ),
  'it': ReelLanguage(
    'it',
    'Italian',
    'Italiano',
    kokoro: 'if_sara',
    azure: 'it-IT-ElsaNeural',
    say: 'Alice',
    step: 'Passo',
  ),
  'ja': ReelLanguage(
    'ja',
    'Japanese',
    '日本語',
    kokoro: 'jf_alpha',
    azure: 'ja-JP-NanamiNeural',
    say: 'Kyoko',
    step: 'ステップ',
  ),
  'pt': ReelLanguage(
    'pt',
    'Portuguese (Brazil)',
    'Português',
    kokoro: 'pf_dora',
    azure: 'pt-BR-FranciscaNeural',
    say: 'Luciana',
    step: 'Passo',
  ),
  'pt-br': ReelLanguage(
    'pt-br',
    'Portuguese (Brazil)',
    'Português (Brasil)',
    kokoro: 'pf_dora',
    azure: 'pt-BR-FranciscaNeural',
    say: 'Luciana',
    step: 'Passo',
  ),
  'pt-pt': ReelLanguage(
    'pt-pt',
    'Portuguese (Portugal)',
    'Português (Portugal)',
    azure: 'pt-PT-RaquelNeural',
    say: 'Joana',
    step: 'Passo',
  ),
  'zh': ReelLanguage(
    'zh',
    'Chinese (Mandarin)',
    '中文',
    kokoro: 'zf_xiaobei',
    azure: 'zh-CN-XiaoxiaoNeural',
    say: 'Tingting',
    step: '步骤',
  ),
  'de': ReelLanguage(
    'de',
    'German',
    'Deutsch',
    azure: 'de-DE-KatjaNeural',
    say: 'Anna',
    step: 'Schritt',
  ),
  'nl': ReelLanguage(
    'nl',
    'Dutch',
    'Nederlands',
    azure: 'nl-NL-ColetteNeural',
    say: 'Xander',
    step: 'Stap',
  ),
  'sv': ReelLanguage(
    'sv',
    'Swedish',
    'Svenska',
    azure: 'sv-SE-SofieNeural',
    say: 'Alva',
    step: 'Steg',
  ),
  'pl': ReelLanguage(
    'pl',
    'Polish',
    'Polski',
    azure: 'pl-PL-ZofiaNeural',
    say: 'Zosia',
    step: 'Krok',
  ),
  'tr': ReelLanguage(
    'tr',
    'Turkish',
    'Türkçe',
    azure: 'tr-TR-EmelNeural',
    say: 'Yelda',
    step: 'Adım',
  ),
  'ko': ReelLanguage(
    'ko',
    'Korean',
    '한국어',
    azure: 'ko-KR-SunHiNeural',
    say: 'Yuna',
    step: '단계',
  ),
  'ru': ReelLanguage(
    'ru',
    'Russian',
    'Русский',
    azure: 'ru-RU-SvetlanaNeural',
    say: 'Milena',
    step: 'Шаг',
  ),
  'ar': ReelLanguage(
    'ar',
    'Arabic',
    'العربية',
    azure: 'ar-SA-ZariyahNeural',
    say: 'Majed',
    step: 'خطوة',
  ),
  'af': ReelLanguage(
    'af',
    'Afrikaans',
    'Afrikaans',
    azure: 'af-ZA-AdriNeural',
    step: 'Stap',
  ),
  'zu': ReelLanguage(
    'zu',
    'Zulu',
    'isiZulu',
    azure: 'zu-ZA-ThandoNeural',
    step: 'Isinyathelo',
  ),
  'sw': ReelLanguage(
    'sw',
    'Swahili',
    'Kiswahili',
    azure: 'sw-KE-ZuriNeural',
    step: 'Hatua',
  ),
};

/// What BlaqReel knows of [tag], or of its language alone (`fr` for
/// `fr-ca`); null for a language it has no voices for.
ReelLanguage? reelLanguage(String tag) =>
    reelLanguages[tag] ?? reelLanguages[tag.split('-').first];

/// [tag]'s name for people: `French`, else the tag.
String languageName(String tag) => reelLanguage(tag)?.name ?? tag;

/// The word a step label opens with in [lang] (`STEP 02` in English,
/// `ÉTAPE 02` in French), in capitals; `STEP` for a language BlaqReel does
/// not know.
String stepWord(String lang) =>
    (reelLanguage(lang)?.step ?? 'Step').toUpperCase();

/// The languages Kokoro speaks, by name.
List<String> get kokoroLanguages => [
  for (final l in reelLanguages.values)
    if (l.kokoro != null && l.tag != 'pt-br') l.name,
];

/// The `voice` map for a translation into [lang] of a reel voiced as [base]
/// says, and a note when the provider had to change.
///
/// The pace, tone and names stay. Kokoro takes its voice for the language,
/// or, where it has none, the reel moves to Azure's native voice for it.
/// Azure and macOS take their voice for the language; OpenAI and ElevenLabs
/// keep theirs (their voices speak many languages). A recording (`file`)
/// cannot be translated: the reel is voiced by Kokoro (or Azure) until a
/// recording in the language is aligned.
({Map<String, Object?> voice, String? note}) translatedVoice(
  String lang,
  Map<String, Object?> base,
) {
  final known = reelLanguage(lang);
  final provider =
      '${base['provider'] ?? (base['audio'] != null ? 'file' : 'kokoro')}';
  final keep = {
    for (final k in ['pace', 'tone', 'names', 'gain'])
      if (base[k] != null) k: base[k],
  };
  Map<String, Object?> local({String? note}) {
    if (known?.kokoro != null) {
      return {'provider': 'kokoro', 'voice': known!.kokoro, ...keep};
    }
    return {
      'provider': 'azure',
      'voice': known?.azure ?? 'en-US-AvaMultilingualNeural',
      ...keep,
    };
  }

  final name = languageName(lang);
  switch (provider) {
    case 'kokoro':
      final v = local();
      return (
        voice: {...v, if (base['speed'] != null) 'speed': base['speed']},
        note: v['provider'] == 'kokoro'
            ? null
            : 'Kokoro cannot speak $name, so it is voiced by Azure '
                  '(${v['voice']}; needs AZURE_SPEECH_KEY and '
                  'AZURE_SPEECH_REGION). Set voice.provider to openai or '
                  'elevenlabs to use those instead.',
      );
    case 'azure':
      return (
        voice: {
          ...base,
          'voice': known?.azure ?? 'en-US-AvaMultilingualNeural',
        },
        note: known?.azure == null
            ? 'BlaqReel knows no Azure voice for $name; the multilingual '
                  'one reads it. Name a native one in voice.voice.'
            : null,
      );
    case 'say':
      return (
        voice: {...base, if (known?.say != null) 'voice': known!.say},
        note: known?.say == null
            ? 'BlaqReel knows no macOS voice for $name.'
            : null,
      );
    case 'file':
      final v = local();
      return (
        voice: v,
        note:
            'The reel is a recording, so the translation is voiced by '
            '${v['provider']} for now. Record the $name script and '
            '`align` it to replace it.',
      );
    default:
      // OpenAI and ElevenLabs voices speak many languages as they are.
      return (voice: {...base}, note: null);
  }
}
