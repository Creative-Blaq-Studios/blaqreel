/// Starting flows for device clips: a Maestro flow written from a line of
/// the script, so the recording does what the voice says. Pure Dart.
library;

import '../narration/model.dart';

/// The label the step a clip starts on carries in its flow: the recording
/// is cut from where that step begins (or, with no step labelled, from the
/// first step after the launch).
const clipStartLabel = 'clip starts';

String _q(String s) => '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

String _pct(double f) => '${(f * 100).round()}%';

/// A starting Maestro flow for clip [name], from line [line] (counted from
/// 0) of the narrated [spec].
///
/// It launches the app ([appId], its bundle id or package; a placeholder
/// when unknown), then does what the line's anchors do from the one that
/// plays this clip (every anchor, when none does): a `tap` on a part with
/// visible text is `tapOn` that text, a tap on a place is `tapOn` a point,
/// `type` is `inputText`, `scroll` is `scroll`. The step the clip starts on
/// is labelled [clipStartLabel]. Anchors before it are listed as comments
/// (the reel draws them), and so is everything that can not be inferred:
/// how to reach the line's screen (a deep link), permissions, parts with no
/// text.
String clipFlow(
  Map<String, Object?> spec,
  int line, {
  required String name,
  String? appId,
  String? reel,
}) {
  final script =
      NarrationScript.fromSpec(spec) ??
      (throw const FormatException('Not a narrated spec: it has no lines'));
  if (line < 0 || line >= script.lines.length) {
    throw RangeError.range(line + 1, 1, script.lines.length, 'line');
  }
  final l = script.lines[line];
  bool plays(NarrationAction a) =>
      a.kind == ActionKind.clip &&
      (a.options['flow'] == name ||
          '${a.options['file'] ?? ''}'.split('/').last.startsWith('$name.'));
  final at = l.anchors.indexWhere((a) => a.actions.any(plays));
  final from = at < 0 ? 0 : at;

  final out = StringBuffer()
    ..writeln(
      '# Device clip "$name": the real app for line ${line + 1}'
      '${reel == null ? '' : ' of the reel "$reel"'}, on the screen '
      '"${l.screen}".',
    )
    ..writeln('#   ${l.say}')
    ..writeln('# Record it: dart run blaq_reel clip record $name')
    ..writeln(
      '# The clip is cut from the step labelled "$clipStartLabel" (or the '
      'first step',
    )
    ..writeln('# after the launch) to when the app settles after the last.')
    ..writeln(
      'appId: ${appId ?? 'com.example.app'}'
      '${appId == null ? '  # TODO: the app\'s bundle id (iOS) or package (Android)' : ''}',
    )
    ..writeln('---')
    ..writeln('- launchApp:')
    ..writeln('    clearState: false')
    ..writeln(
      '    # TODO: answer permission prompts up front, or leave them out to '
      'film the prompt:',
    )
    ..writeln('    # permissions: { camera: allow, photos: allow }')
    ..writeln(
      '# TODO: start on the screen "${l.screen}". A deep link is quickest:',
    )
    ..writeln('# - openLink: "yourapp://${l.screen}"')
    ..writeln('# or tap your way there here, before the clip starts.');
  if (at > 0) {
    out.writeln('# Before the clip (the reel draws these):');
    for (final a in l.anchors.take(at)) {
      out.writeln('#   "${a.label}": ${_kinds(a)}');
    }
  }

  var labelled = false;
  void step(String verb, Map<String, String> args, {String? shorthand}) {
    if (!labelled) {
      labelled = true;
      out.writeln('- $verb:');
      for (final MapEntry(:key, :value) in args.entries) {
        out.writeln('    $key: $value');
      }
      out.writeln('    label: ${_q(clipStartLabel)}');
      return;
    }
    if (shorthand != null) {
      out.writeln('- $verb: $shorthand');
      return;
    }
    out.writeln('- $verb:');
    for (final MapEntry(:key, :value) in args.entries) {
      out.writeln('    $key: $value');
    }
  }

  for (final a in l.anchors.skip(from)) {
    out.writeln('# "${a.label}"');
    for (final x in a.actions) {
      switch (x.kind) {
        case ActionKind.tap:
          final text = x.part?['text'];
          if (text is String && text.trim().isNotEmpty) {
            step('tapOn', {'text': _q(text)}, shorthand: _q(text));
          } else if (x.box != null) {
            final p = _pct(x.box![0]), q = _pct(x.box![1]);
            step('tapOn', {'point': _q('$p,$q')});
          } else {
            out.writeln(
              '# TODO: tap the ${x.part?['type'] ?? 'part'}, which shows no '
              'text: by id, tapOn: { id: "…" }, or by place, '
              'tapOn: { point: "50%,90%" }',
            );
          }
        case ActionKind.type:
          final into = x.part?['text'];
          if (into is String && into.isNotEmpty) {
            step('tapOn', {'text': _q(into)}, shorthand: _q(into));
          } else if (x.box != null) {
            out.writeln(
              '# The reel draws this over the screen; in the app, tap the '
              'field first.',
            );
          }
          step('inputText', {
            'text': _q(x.text ?? ''),
          }, shorthand: _q(x.text ?? ''));
        case ActionKind.scroll:
          step('scroll', const {}, shorthand: '');
        case ActionKind.go:
          out.writeln('# The reel moves to the screen "${x.screen}" here.');
        case ActionKind.clip:
          out.writeln(
            plays(x)
                ? '# This clip plays from here.'
                : '# Another clip plays here: '
                      '${x.options['flow'] ?? x.options['file']}.',
          );
        case ActionKind.focus:
        case ActionKind.lift:
        case ActionKind.count:
        case ActionKind.pill:
        case ActionKind.hero:
        case ActionKind.tip:
        case ActionKind.orbit:
        case ActionKind.diagram:
          out.writeln('# The reel draws a ${x.kind.name} here.');
        case ActionKind.hear:
          out.writeln('# The app hears: ${x.text}');
        case ActionKind.camera:
        case ActionKind.lens:
        case ActionKind.move:
          // The reel's own motion, not something the app does.
          break;
      }
    }
  }
  if (!labelled) {
    out.writeln(
      '# TODO: what the app does on screen. Nothing on this line could be '
      'turned into a step.',
    );
  }
  out
    ..writeln('# Let the last step finish moving before the recording stops.')
    ..writeln('- waitForAnimationToEnd');
  return out.toString().replaceAll('- scroll: \n', '- scroll\n');
}

String _kinds(Anchor a) => [
  for (final x in a.actions)
    switch (x.kind) {
      ActionKind.tap =>
        'tap ${x.part?['text'] ?? x.part?['type'] ?? 'a place'}',
      ActionKind.type => 'type "${x.text}"',
      ActionKind.go => 'go to ${x.screen}',
      _ => x.kind.name,
    },
].join(', ');
