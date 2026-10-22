// Captions that land on the words (step 5): each voice line's words, on
// the film's clock, in short phrases. A phrase shows from just before its
// first word to its last word (or the next phrase), and the word being
// said is lit while it is said.
//
// Pure: what shows at a moment is worked out from the times alone, so the
// render and the editor draw the same caption on the same frame.
import 'voice_takes.dart';

/// At most this many words show at once.
const captionMaxWords = 5;

/// At most this many letters show at once (a phrase breaks before a word
/// that would pass it).
const captionMaxLetters = 30;

/// How long before its first word a phrase appears, in seconds.
const captionLead = 0.08;

/// How long a phrase stays after its last word when nothing follows it.
const captionHold = 0.5;

/// How long a phrase fades in and out, in seconds.
const captionFade = 0.12;

/// A word of a caption: [word], said from [start] to [end] film seconds.
class CaptionWord {
  /// A word.
  const CaptionWord(this.word, this.start, this.end);

  /// The word.
  final String word;

  /// When it is said, on the film's clock.
  final double start, end;
}

/// A phrase of a caption: its [words], showing from [from] to [to] film
/// seconds.
class CaptionPhrase {
  /// A phrase.
  const CaptionPhrase(this.words, this.from, this.to);

  /// Its words.
  final List<CaptionWord> words;

  /// When it shows.
  final double from, to;

  /// The phrase's words joined.
  String get text => words.map((w) => w.word).join(' ');
}

/// What a caption shows at a moment: [phrase], the [lit] word (-1 for
/// none: between words), and how much of it shows ([opacity], 0 to 1).
class CaptionNow {
  /// A caption at a moment.
  const CaptionNow(this.phrase, this.lit, this.opacity);

  /// The phrase.
  final CaptionPhrase phrase;

  /// Which of its words is being said, or -1.
  final int lit;

  /// How much shows.
  final double opacity;
}

/// Every caption of a film, in phrases, in time order.
class CaptionTrack {
  /// A track of [phrases].
  const CaptionTrack(this.phrases);

  /// None.
  static const none = CaptionTrack([]);

  /// The phrases.
  final List<CaptionPhrase> phrases;

  /// Whether there are none.
  bool get isEmpty => phrases.isEmpty;

  /// What shows at [t] film seconds, or null for nothing.
  CaptionNow? at(double t) {
    for (final p in phrases) {
      if (t < p.from || t >= p.to) continue;
      var lit = -1;
      for (var i = 0; i < p.words.length; i++) {
        // A word is lit from its start until the next one starts (or it
        // ends, for the last), so the light never blinks off mid-phrase.
        final w = p.words[i];
        final until = i + 1 < p.words.length ? p.words[i + 1].start : w.end;
        if (t >= w.start && t < until) lit = i;
      }
      final fade = [
        1.0,
        (t - p.from) / captionFade,
        (p.to - t) / captionFade,
      ].reduce((a, b) => a < b ? a : b);
      return CaptionNow(p, lit, fade.clamp(0.0, 1.0));
    }
    return null;
  }
}

/// The captions of voice lines, each starting at [start] film seconds with
/// its [words] timed from its start: split into phrases of at most
/// [captionMaxWords] words and [captionMaxLetters] letters, breaking after
/// a word that ends a sentence or a clause.
CaptionTrack captionTrack(List<({double start, List<TakeWord> words})> lines) {
  final out = <CaptionPhrase>[];
  for (final line in lines) {
    final words = [
      for (final w in line.words)
        CaptionWord(w.word, line.start + w.start, line.start + w.end),
    ];
    final groups = <List<CaptionWord>>[];
    var group = <CaptionWord>[];
    for (final w in words) {
      final letters =
          [...group, w].map((x) => x.word.length).fold(0, (a, b) => a + b) +
          group.length;
      if (group.isNotEmpty &&
          (group.length >= captionMaxWords || letters > captionMaxLetters)) {
        groups.add(group);
        group = [];
      }
      group.add(w);
      if (RegExp(r'[.!?;:,]$').hasMatch(w.word) && group.length >= 2) {
        groups.add(group);
        group = [];
      }
    }
    if (group.isNotEmpty) groups.add(group);
    for (var g = 0; g < groups.length; g++) {
      final ws = groups[g];
      final from = (ws.first.start - captionLead).clamp(0.0, double.infinity);
      final next = g + 1 < groups.length
          ? groups[g + 1].first.start - captionLead
          : ws.last.end + captionHold;
      out.add(CaptionPhrase(ws, from, next < ws.last.end ? ws.last.end : next));
    }
  }
  out.sort((a, b) => a.from.compareTo(b.from));
  // A phrase gives way to the next one, even from another line.
  for (var i = 0; i + 1 < out.length; i++) {
    if (out[i].to > out[i + 1].from) {
      out[i] = CaptionPhrase(out[i].words, out[i].from, out[i + 1].from);
    }
  }
  return CaptionTrack(out);
}
