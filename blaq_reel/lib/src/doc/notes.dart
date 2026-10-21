// Notes pinned to a film (step 7's slot): a remark by someone, anchored to
// a layer, a region of the frame at a moment, or a moment on the
// timeline, with its thread of replies, whether it is open or resolved,
// and the change it produced (so it can be undone). A film's notes are on
// the film's clock and name its titles; a scene's are on its own clock and
// name its layers. Read, written, kept in the JSON and shown in the
// editor, where Claude answers them (lib/src/notes/).
//
//   note "The card lands too hard." by dan
//     on part-0 at 4.2s
//     status resolved
//     change c-0142
//     reply "Eased it with a spring." by claude change c-0143
//   note "Something odd here." by dan
//     box 120 300 200 140 at 6s
//   note "Hold this beat longer." by dan
//     at 9.2s
//
// (Not the `//` lines of a script: those are remarks nothing reads.)
// Pure Dart.

/// What a note is pinned to.
enum AnchorKind {
  /// A layer (a title, a scene's text, phone, part or camera), maybe at a
  /// moment.
  layer,

  /// A box of the frame at a moment.
  region,

  /// A moment on the timeline.
  moment,
}

/// Where a note is pinned.
class NoteAnchor {
  /// Layer [layer], at [at] seconds when given.
  NoteAnchor.layer(String this.layer, {this.at})
    : kind = AnchorKind.layer,
      box = null;

  /// The box [box] (left, top, width, height in the frame's pixels, from
  /// its top left) at [at] seconds.
  NoteAnchor.region(List<double> this.box, {required double this.at})
    : kind = AnchorKind.region,
      layer = null;

  /// The moment [at] seconds.
  NoteAnchor.moment(double this.at)
    : kind = AnchorKind.moment,
      layer = null,
      box = null;

  /// What it is pinned to.
  final AnchorKind kind;

  /// For a layer: its id.
  final String? layer;

  /// For a region: left, top, width, height, in the frame's pixels.
  final List<double>? box;

  /// When, in seconds on its clock; for a layer, null for all along.
  final double? at;

  /// The anchor as a file holds it.
  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'layer': ?layer,
    if (box != null) 'box': [for (final v in box!) _num(v)],
    if (at != null) 'at': _num(at!),
  };

  /// Reads [toJson]'s form.
  factory NoteAnchor.fromJson(Map<String, Object?> j) {
    final at = (j['at'] as num?)?.toDouble();
    return switch (j['kind']) {
      'layer' => NoteAnchor.layer(j['layer']! as String, at: at),
      'region' => NoteAnchor.region([
        for (final v in j['box']! as List) (v! as num).toDouble(),
      ], at: at ?? 0),
      'moment' => NoteAnchor.moment(at ?? 0),
      final k => throw FormatException('Unknown note anchor “$k”'),
    };
  }
}

/// Whether a note still wants something done.
enum NoteStatus {
  /// Still to do.
  open('open', 'Still to do'),

  /// Done with.
  resolved('resolved', 'Done with');

  const NoteStatus(this.word, this.about);

  /// How the script writes it.
  final String word;

  /// What it means.
  final String about;

  /// The status written [w] (open when left out).
  static NoteStatus parse(String? w) =>
      values.firstWhere((s) => s.word == w, orElse: () => open);
}

/// A reply in a note's thread: [text] by [author], and the [change] it
/// produced, if any.
class NoteReply {
  /// A reply.
  NoteReply(this.text, {this.author = '', this.change});

  /// What it says.
  String text;

  /// Who wrote it (empty when not known).
  String author;

  /// The id of the change it made, for undo; null for none.
  String? change;

  /// The reply as a file holds it.
  Map<String, Object?> toJson() => {
    'text': text,
    if (author.isNotEmpty) 'author': author,
    'change': ?change,
  };

  /// Reads [toJson]'s form.
  factory NoteReply.fromJson(Map<String, Object?> j) => NoteReply(
    j['text']! as String,
    author: j['author'] as String? ?? '',
    change: j['change'] as String?,
  );
}

/// A note pinned to the film or a scene: [text] by [author], pinned by
/// [anchor] (to the whole film or scene when null), [status], the [change]
/// it produced, and its [replies].
class NotePin {
  /// A note called [id].
  NotePin({
    required this.id,
    required this.text,
    this.author = '',
    this.anchor,
    this.status = NoteStatus.open,
    this.change,
    List<NoteReply>? replies,
  }) : replies = replies ?? [];

  /// Names it within its film or scene: `note-<n>` (its place among them,
  /// from 0) unless written otherwise.
  final String id;

  /// What it says.
  String text;

  /// Who wrote it (empty when not known).
  String author;

  /// Where it is pinned; null for the film or scene as a whole.
  NoteAnchor? anchor;

  /// Open or resolved.
  NoteStatus status;

  /// The id of the change it made, for undo; null for none.
  String? change;

  /// Its thread, oldest first.
  final List<NoteReply> replies;

  /// The note as a file holds it.
  Map<String, Object?> toJson() => {
    'id': id,
    'text': text,
    if (author.isNotEmpty) 'author': author,
    if (anchor != null) 'anchor': anchor!.toJson(),
    if (status != NoteStatus.open) 'status': status.word,
    'change': ?change,
    if (replies.isNotEmpty) 'replies': [for (final r in replies) r.toJson()],
  };

  /// Reads [toJson]'s form; [i] is its place, for its id when it has none.
  factory NotePin.fromJson(Map<String, Object?> j, int i) => NotePin(
    id: j['id'] as String? ?? 'note-$i',
    text: j['text']! as String,
    author: j['author'] as String? ?? '',
    anchor: j['anchor'] == null
        ? null
        : NoteAnchor.fromJson((j['anchor']! as Map).cast<String, Object?>()),
    status: NoteStatus.parse(j['status'] as String?),
    change: j['change'] as String?,
    replies: [
      for (final r in j['replies'] as List? ?? const [])
        NoteReply.fromJson((r! as Map).cast<String, Object?>()),
    ],
  );
}

/// Reads a film's or a scene's `notes` from its JSON [j].
List<NotePin> readNotesJson(Map<String, Object?> j) {
  final raw = j['notes'] as List? ?? const [];
  return [
    for (var i = 0; i < raw.length; i++)
      NotePin.fromJson((raw[i]! as Map).cast<String, Object?>(), i),
  ];
}

num _num(double v) {
  final r = (v * 1e6).round() / 1e6;
  return r == r.roundToDouble() ? r.round() : r;
}
