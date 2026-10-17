import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'project.dart';

/// A part of a screen a script can point at: the widget's name, the text in
/// it, and where it sits, as the studio's map recorded them.
class InventoryPart {
  /// The widget's type name: what a spec calls `type`.
  final String name;

  /// The text the map found in it; null when there is none.
  final String? text;

  /// Where it sits as `[left, top, width, height]`, in fractions of the
  /// screen.
  final List<double> box;

  /// Which of several alike it is, counting from 0, when the map had to say
  /// (two `_Island`s, four keypad keys); null when the name and text are
  /// enough.
  final int? nth;

  /// A part.
  const InventoryPart(this.name, this.text, this.box, {this.nth});

  /// As the prompt shows it, and as a spec names it: `type`, `text`, `nth`,
  /// and the `box`.
  Map<String, Object?> toJson() => {
    'type': name,
    if (text != null) 'text': text,
    'nth': ?nth,
    'box': box,
  };
}

/// A screen the kit stages: its id, its title, and what is on it.
class InventoryScreen {
  /// The kit's id: what a line's `screen` and a `go` name.
  final String id;

  /// The title people know it by.
  final String label;

  /// `screen`, `sheet` or `dialog`.
  final String kind;

  /// The widget it draws, when the map knows.
  final String? widget;

  /// What a person sees there, from the app's inventory; null when unknown.
  final String? about;

  /// A picture of it, relative to the app's folder; null before the
  /// catalogue is drawn.
  final String? picture;

  /// The parts the map found; empty for a screen the catalogue has not
  /// drawn yet.
  final List<InventoryPart> parts;

  /// A screen.
  const InventoryScreen({
    required this.id,
    required this.label,
    this.kind = 'screen',
    this.widget,
    this.about,
    this.picture,
    this.parts = const [],
  });

  /// Whether the studio has drawn it, so its parts are known.
  bool get drawn => picture != null;
}

/// The places in an app a narrated script may use: the kit's screens with
/// their ids and titles, what is on them, and where. The drafter gives it to
/// Claude and checks the answer against it.
///
/// It is read from what the studio already keeps: the catalogue it draws
/// (`app_reels/out/studio/catalogue/map.json`: ids, titles, parts, boxes),
/// the inventory Claude took (`app_reels/inventory.json`: what each place
/// is), and, for a screen staged since the catalogue was drawn,
/// `app_reels/kit.dart`.
class NarrationInventory {
  /// The screens, in the kit's order.
  final List<InventoryScreen> screens;

  /// The logos the kit draws, for the end card (`mark`, `wordmark`).
  final List<String> logos;

  /// An inventory of [screens].
  NarrationInventory(this.screens, {this.logos = const []});

  /// The kit ids a `go` or a line's `screen` may name: the screens' ids and
  /// `end`, the end card.
  late final Set<String> ids = {for (final s in screens) s.id, 'end'};

  /// The screen with [id], or null.
  InventoryScreen? screen(String id) {
    for (final s in screens) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Whether any screen has a picture to look at.
  bool get hasPictures => screens.any((s) => s.picture != null);

  /// What `app_reels/` of [project] knows. Screens are only read, never
  /// drawn: with no catalogue the kit's ids and titles stand alone.
  static NarrationInventory read(Project project) {
    Map<String, Object?>? json(String path) {
      final file = File(path);
      if (!file.existsSync()) return null;
      try {
        final doc = jsonDecode(file.readAsStringSync());
        return doc is Map ? doc.cast<String, Object?>() : null;
      } on FormatException {
        return null;
      }
    }

    final catalogue = '${project.out}/studio/catalogue';
    final kit = File('${project.reels}/kit.dart');
    final root = '${project.root.path}/';
    return NarrationInventory.from(
      catalogue: json('$catalogue/map.json'),
      inventory: json('${project.reels}/inventory.json'),
      kit: kit.existsSync() ? kit.readAsStringSync() : null,
      picture: (image) {
        final file = File('$catalogue/$image');
        if (!file.existsSync()) return null;
        return file.path.startsWith(root)
            ? file.path.substring(root.length)
            : file.path;
      },
    );
  }

  /// Builds an inventory from the studio's [catalogue] (its `map.json`), the
  /// app's [inventory] (its `inventory.json`) and the text of the [kit]
  /// (`kit.dart`). [picture] names a screen's picture file, given the
  /// catalogue's image name.
  ///
  /// The catalogue's screens come first; a screen the kit stages that the
  /// catalogue lacks follows, without parts. Components, which are shown on
  /// their own with no phone, are left out: a narrated line plays on a
  /// screen.
  factory NarrationInventory.from({
    Map<String, Object?>? catalogue,
    Map<String, Object?>? inventory,
    String? kit,
    String? Function(String image)? picture,
  }) {
    final about = <String, String>{
      for (final i in (inventory?['items'] as List? ?? const []))
        if (i is Map && i['name'] is String && i['description'] is String)
          '${i['name']}': '${i['description']}',
    };
    final screens = <InventoryScreen>[];
    for (final s in (catalogue?['screens'] as List? ?? const [])) {
      if (s is! Map || s['id'] is! String) continue;
      final kind = '${s['kind'] ?? 'screen'}';
      if (kind == 'component') continue;
      final w = (s['width'] as num?)?.toDouble() ?? 393;
      final h = (s['height'] as num?)?.toDouble() ?? 852;
      final widget = s['screen'] as String?;
      screens.add(
        InventoryScreen(
          id: '${s['id']}',
          label: '${s['label'] ?? s['id']}',
          kind: kind,
          widget: widget,
          about: widget == null ? null : about[widget],
          picture: s['image'] is String ? picture?.call('${s['image']}') : null,
          parts: [
            for (final p in (s['parts'] as List? ?? const []))
              if (p is Map && p['name'] is String && p['rect'] is List)
                InventoryPart(
                  '${p['name']}',
                  p['text'] as String?,
                  _fractions((p['rect'] as List).cast<num>(), w, h),
                  nth: _nth(p['pick']),
                ),
          ],
        ),
      );
    }
    final known = {for (final s in screens) s.id};
    for (final (id, label) in _kitScreens(kit)) {
      if (known.add(id)) screens.add(InventoryScreen(id: id, label: label));
    }
    final logos = catalogue?['logos'];
    return NarrationInventory(
      screens,
      logos: logos is Map ? [for (final k in logos.keys) '$k'] : const [],
    );
  }

  /// The `.nth(N)` in a catalogue part's `pick`, if it has one.
  static int? _nth(Object? pick) {
    final m = RegExp(r'\.nth\((\d+)\)').firstMatch('$pick');
    return m == null ? null : int.parse(m.group(1)!);
  }

  /// A rectangle in pixels as `[left, top, width, height]` in fractions of
  /// the screen, kept inside it.
  static List<double> _fractions(List<num> r, double w, double h) {
    double f(num v, double of) => (v / of * 1000).round() / 1000;
    final x = r[0].clamp(0, w), y = r[1].clamp(0, h);
    return [
      f(x, w),
      f(y, h),
      f(math.min(r[2], w - x), w),
      f(math.min(r[3], h - y), h),
    ];
  }

  /// The ids and titles of the screens `kit.dart` stages:
  /// `'say-it': ReelScreen(…, label: 'Say it')`. A component is skipped.
  static List<(String, String)> _kitScreens(String? kit) {
    if (kit == null) return const [];
    final starts = RegExp(
      r"'([\w-]+)':\s*(?:const\s+)?ReelScreen(\.component)?\(",
    ).allMatches(kit).toList();
    final label = RegExp(r"""label:\s*(?:'([^']*)'|"([^"]*)")""");
    return [
      for (var i = 0; i < starts.length; i++)
        if (starts[i].group(2) == null)
          () {
            final to = i + 1 < starts.length ? starts[i + 1].start : kit.length;
            final m = label.firstMatch(kit.substring(starts[i].end, to));
            final id = starts[i].group(1)!;
            return (id, m?.group(1) ?? m?.group(2) ?? id);
          }(),
    ];
  }
}
