/// The looks a narrated reel can wear, as data: each one's id, name, what it
/// looks like, the frames it suits, how the studio previews it, and the
/// moves it makes by default. Pure Dart, so the command line (which must not
/// import Flutter), the studio and the engine list the same looks.
///
/// What a look draws lives beside this, one file per look in this folder,
/// joined to its entry here by `lookRegistry` (`registry.dart`). A look is
/// added in both places; `docs/fragments/looks-arch.md` says how.
library;

/// How taps are shown.
enum HandMove {
  /// A round fingertip that presses and ripples.
  finger,

  /// A desktop pointer that glides and clicks.
  cursor,
}

/// How a focus marks the part it closes in on.
enum FocusMove {
  /// A ring around the part, the rest of the screen dimmed.
  ring,

  /// Corner brackets around the part.
  brackets,

  /// Only the part lit: the rest of the frame dims hard.
  spot,
}

/// How the spoken line's words arrive.
enum RevealMove {
  /// All at once and faint, each word lighting as it is said.
  spoken,

  /// Typed behind a caret, in step with the voice.
  type,

  /// Each word rising from behind a line.
  mask,

  /// Set in ink, the anchors turning to the accent as they are said.
  swap,
}

/// How one screen hands over to the next inside the phone.
enum TransitionMove {
  /// The next screen pushes in from the right (0.42 s).
  push,

  /// The phone shrinks into a shape that opens out as the next screen.
  morph,

  /// The screen grows past the camera as the next comes up behind it.
  zoomThrough,

  /// Straight from one to the next.
  cut,

  /// One take: the screens wait along a path in space and the camera flies
  /// from one to the next (the look's `LookCamera.path` says how they are
  /// laid out and how fast it goes).
  fly,
}

/// Where the spoken line sits and what it sits on.
enum CaptionMove {
  /// Large beside the phone in wide frames, on a plate under it in tall.
  beside,

  /// Always on a plate, under the phone.
  plate,

  /// On a pill in the accent, under the phone, one line at a time.
  pill,

  /// A few words at a time, large, each run on a card of its own.
  cards,
}

/// The moves a look makes unless a spec says otherwise: `borrow` takes one
/// from another look, and a line or an action may set its own.
class LookMoves {
  /// How taps are shown.
  final HandMove hand;

  /// How a focus marks its part.
  final FocusMove focus;

  /// How the spoken line's words arrive.
  final RevealMove reveal;

  /// How screens hand over.
  final TransitionMove transition;

  /// Where the spoken line sits.
  final CaptionMove captions;

  /// A look's moves.
  const LookMoves({
    this.hand = HandMove.finger,
    this.focus = FocusMove.ring,
    this.reveal = RevealMove.spoken,
    this.transition = TransitionMove.push,
    this.captions = CaptionMove.beside,
  });

  /// As the studio reads them.
  Map<String, String> toJson() => {
    'hand': hand.name,
    'focus': focus.name,
    'reveal': reveal.name,
    'transition': transition.name,
    'captions': captions.name,
  };
}

/// What the studio needs to draw a look's thumbnail before anything is
/// rendered: its ground, type and accent colours as CSS hex, whether it is
/// dark, and the move its preview loops.
class LookPreview {
  /// The ground, as a CSS background (a colour or a gradient).
  final String ground;

  /// The type's colour.
  final String ink;

  /// The accent.
  final String accent;

  /// Whether the ground is dark.
  final bool dark;

  /// The signature move the thumbnail loops: `zoom`, `lift`, `sweep`,
  /// `glow`, `type`, `drift`.
  final String move;

  /// A preview.
  const LookPreview({
    required this.ground,
    required this.ink,
    required this.accent,
    this.dark = false,
    this.move = 'zoom',
  });

  /// As the studio reads it.
  Map<String, Object?> toJson() => {
    'ground': ground,
    'ink': ink,
    'accent': accent,
    'dark': dark,
    'move': move,
  };
}

/// One look, as listed: its id (what a spec writes), name, a line on what
/// it looks like, the frames it suits best, its thumbnail and its moves.
class LookInfo {
  /// What a spec writes: `"look": "kinetic"`.
  final String id;

  /// Its name: `Kinetic Launch`.
  final String name;

  /// One line on what it looks like.
  final String about;

  /// The formats it suits best, best first: `wide`, `vertical`, `square`,
  /// `portrait`. It plays in every one.
  final List<String> suits;

  /// Where it came from: `pack` for a look a style pack wears too, `new`
  /// for one made for narrated reels.
  final String origin;

  /// How the studio draws its thumbnail.
  final LookPreview preview;

  /// What it does unless told otherwise.
  final LookMoves moves;

  /// A look's entry.
  const LookInfo({
    required this.id,
    required this.name,
    required this.about,
    required this.preview,
    this.suits = const ['wide', 'vertical'],
    this.origin = 'new',
    this.moves = const LookMoves(),
  });

  /// As `/api/n/looks` and `blaq_reel looks --narrated --json` give it.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'about': about,
    'suits': suits,
    'origin': origin,
    'preview': preview.toJson(),
    'moves': moves.toJson(),
  };
}

/// The look a reel wears when its spec names none.
const defaultLook = 'clean';

/// Every look a narrated reel can wear, in the order the studio lists them.
/// Each has a builder in `lookRegistry`; a test keeps the two in step.
const lookCatalogue = <LookInfo>[
  LookInfo(
    id: 'clean',
    name: 'Clean Studio',
    about:
        'A pale studio ground, the phone in an ink body, the camera closing '
        'in on each part as it is named.',
    suits: ['wide', 'vertical', 'square', 'portrait'],
    preview: LookPreview(
      ground: 'linear-gradient(#FAF6EE,#ECE6F2)',
      ink: '#17181A',
      accent: '#FFD97A',
    ),
  ),
  LookInfo(
    id: 'glass',
    name: 'Glass Layers',
    about:
        'The brand ink with the accent glowing, the line on frosted glass, '
        'the phone tilted in 3D, lifted parts floating sharp over a '
        'softened screen.',
    suits: ['vertical', 'wide', 'square', 'portrait'],
    origin: 'pack',
    preview: LookPreview(
      ground: 'radial-gradient(circle at 70% 30%,#5A4A1E,#17181A 60%)',
      ink: '#F5ECD9',
      accent: '#FFD97A',
      dark: true,
      move: 'lift',
    ),
    moves: LookMoves(
      transition: TransitionMove.zoomThrough,
      captions: CaptionMove.plate,
    ),
  ),
  LookInfo(
    id: 'kinetic',
    name: 'Kinetic Launch',
    about:
        'A light ground of slow colour, bold words with the key one marked '
        'in the accent, the phone turned to them.',
    suits: ['wide', 'square'],
    origin: 'pack',
    preview: LookPreview(
      ground: 'radial-gradient(circle at 20% 20%,#FFE6A6,#F5ECD9 55%)',
      ink: '#17181A',
      accent: '#FFD97A',
      move: 'sweep',
    ),
  ),
  LookInfo(
    id: 'glow',
    name: 'Dark Glow',
    about:
        'Near black, the phone glowing at its edges in the accent, the '
        'camera gliding past at an angle.',
    suits: ['wide', 'vertical'],
    origin: 'pack',
    preview: LookPreview(
      ground: 'linear-gradient(#0F1011,#050506)',
      ink: '#F5ECD9',
      accent: '#FFD97A',
      dark: true,
      move: 'glow',
    ),
    moves: LookMoves(focus: FocusMove.spot),
  ),
  LookInfo(
    id: 'story',
    name: 'Story Ad',
    about:
        'Big, centred words a few at a time on cards, over the brand ink: '
        'an ad that talks.',
    suits: ['vertical', 'portrait'],
    origin: 'pack',
    preview: LookPreview(
      ground: 'linear-gradient(#1E1F22,#0B0B0C)',
      ink: '#F5ECD9',
      accent: '#FFD97A',
      dark: true,
      move: 'type',
    ),
    moves: LookMoves(
      captions: CaptionMove.cards,
      transition: TransitionMove.cut,
    ),
  ),
  LookInfo(
    id: 'macro',
    name: 'Macro Dark',
    about:
        'A close camera skims tilted panels in the dark with deep focus '
        'blur: one line of type, no cuts.',
    suits: ['wide', 'vertical', 'portrait'],
    preview: LookPreview(
      ground: 'radial-gradient(circle at 70% 40%,#1E2234,#050507 70%)',
      ink: '#ECEEF4',
      accent: '#FFD97A',
      dark: true,
      move: 'drift',
    ),
    moves: LookMoves(focus: FocusMove.spot, transition: TransitionMove.fly),
  ),
  LookInfo(
    id: 'neon',
    name: 'Neon Tech',
    about:
        'Dark teal and navy: glowing rings and icons, dense dashboards lit '
        'from within, neon edges on the panels.',
    suits: ['wide', 'vertical', 'portrait', 'square'],
    preview: LookPreview(
      ground: 'radial-gradient(circle at 70% 35%,#0B3A44,#02070C 65%)',
      ink: '#E8FBFA',
      accent: '#19F2DA',
      dark: true,
      move: 'glow',
    ),
    moves: LookMoves(focus: FocusMove.brackets),
  ),
  LookInfo(
    id: 'data',
    name: 'Data Panels',
    about:
        'Dashboards float and stack on alternating dark and light grounds; '
        'parts and figures fly out as callouts on the words.',
    suits: ['wide', 'vertical', 'portrait', 'square'],
    preview: LookPreview(
      ground: 'linear-gradient(135deg,#111629 0%,#111629 50%,#EEF1F7 50%)',
      ink: '#16181D',
      accent: '#FFD97A',
      dark: true,
      move: 'lift',
    ),
    moves: LookMoves(captions: CaptionMove.plate),
  ),
  LookInfo(
    id: 'tunnel',
    name: 'UI Tunnel',
    about:
        'One continuous camera flies down a corridor of screens to the '
        'next scene.',
    suits: ['wide', 'vertical', 'portrait'],
    preview: LookPreview(
      ground: 'radial-gradient(circle at 60% 45%,#3B2E8F,#04030F 65%)',
      ink: '#F3F1FF',
      accent: '#FFD97A',
      dark: true,
      move: 'zoom',
    ),
    moves: LookMoves(focus: FocusMove.brackets, transition: TransitionMove.fly),
  ),
  LookInfo(
    id: 'orbit',
    name: 'Orbit Rings',
    about:
        'Cards fanned beside a dark phone, glowing rings orbiting it, a coin '
        'or two: a money-app hero shot.',
    suits: ['wide', 'vertical', 'portrait', 'square'],
    preview: LookPreview(
      ground: 'radial-gradient(circle at 65% 50%,#4A3B14,#08080B 65%)',
      ink: '#F5ECD9',
      accent: '#FFD97A',
      dark: true,
      move: 'glow',
    ),
  ),
];

/// The entry for [id], or null when there is no such look.
LookInfo? lookInfo(String id) {
  for (final l in lookCatalogue) {
    if (l.id == id) return l;
  }
  return null;
}

/// The ids of every look, as a message lists them.
String knownLooks() => lookCatalogue.map((l) => l.id).join(', ');
