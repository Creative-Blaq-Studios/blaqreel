// The Inspector: the selected layer's values at the playhead, each row
// with its keyframe diamond (filled when a key sits at the playhead).
// Changing a value sets the key there, or makes one. Below: the ease of
// the key, presets to drop and the ones dropped (open to edit), what a
// part leaves behind, the rest of the screen, and the layer's app actions.
import 'package:flutter/widgets.dart';

import '../../doc/action.dart';
import '../../doc/color.dart';
import '../../doc/ease.dart';
import '../../doc/layers.dart';
import '../../doc/leave.dart';
import '../../doc/preset.dart';
import '../../doc/prop.dart';
import '../../doc/touch.dart';
import '../../doc/track.dart';
import 'controller.dart';
import 'film_panels.dart';
import 'ui.dart';

/// The Inspector.
class Inspector extends StatelessWidget {
  /// The Inspector for [ctrl]'s selected layer.
  const Inspector({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    if (EditorController.isSetting(ctrl.selected)) {
      return SettingsInspector(ctrl: ctrl);
    }
    final l = ctrl.layer;
    final live = l is PartLayer || l is PhoneLayer;
    final title = ctrl.filmSelected;
    return Panel(
      padding: 12,
      child: SingleChildScrollView(
        // Room for the scrollbar beside the diamonds.
        padding: const EdgeInsets.only(right: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: St.fg,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (live) const LiveBadge(),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              _about(l),
              style: const TextStyle(
                color: St.fg3,
                fontSize: 10.5,
                fontFamily: St.mono,
              ),
            ),
            if (l is PartLayer) _PartSettings(ctrl: ctrl, part: l),
            if (l is TextLayer) ...[
              const Head('Words'),
              WordsField(
                key: ValueKey('words-${l.id}'),
                value: l.text,
                onDone: ctrl.setText,
              ),
              if (title) TitleSpan(ctrl: ctrl, title: l),
              const Head('Face'),
              Text(
                switch (l.font) {
                  TextLayer.headline =>
                    'Headline: the app\'s own, from its kit',
                  TextLayer.body => 'Body: the app\'s own, from its kit',
                  final f => f,
                },
                key: ValueKey('font-${l.id}'),
                style: const TextStyle(color: St.fg2, fontSize: 11.5),
              ),
            ],
            if (l is PartLayer && ctrl.film.scenes.length > 1)
              MorphSection(ctrl: ctrl, part: l),
            Head('Values at ${secs(ctrl.t)}'),
            for (final g in ctrl.groups) _GroupRow(ctrl: ctrl, group: g),
            const Head('Ease into this key'),
            _EaseChips(ctrl: ctrl),
            if (l.takesPresets) _PresetsSection(ctrl: ctrl),
            if (l is PartLayer) _LeaveSection(ctrl: ctrl, part: l),
            if (l is PhoneLayer) _FocusSection(ctrl: ctrl),
            if (l is PhoneLayer) _FrameSection(ctrl: ctrl, phone: l),
            if (l is PhoneLayer) _TouchesSection(ctrl: ctrl, phone: l),
            if (l is! CameraLayer) _ActionsSection(ctrl: ctrl),
          ],
        ),
      ),
    );
  }

  String _about(DocLayer l) => switch (l) {
    final PartLayer p =>
      'part · ${p.type}${p.index > 0 ? ' #${p.index}' : ''}'
          '${ctrl.scene.phones.length > 1 ? ' · on ${p.phone}' : ''}',
    final PhoneLayer p => 'phone · ${p.screen}',
    TextLayer() when ctrl.filmSelected =>
      'a title on the film level, on the film\'s clock',
    TextLayer() => 'words over the frame',
    CameraLayer() => 'the one camera',
    _ => '',
  };
}

class _PartSettings extends StatelessWidget {
  const _PartSettings({required this.ctrl, required this.part});
  final EditorController ctrl;
  final PartLayer part;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      children: [
        const SizedBox(width: 74, child: Text('Lifts at', style: St.body)),
        NumberField(
          key: const ValueKey('lift'),
          value: part.lift,
          unit: ' s',
          step: 1 / 30,
          digits: 2,
          width: 76,
          min: 0,
          max: ctrl.scene.duration,
          onChanged: ctrl.setLift,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            part.partKind == null ? '' : 'a ${part.partKind!.label}',
            style: const TextStyle(color: St.fg3, fontSize: 11),
          ),
        ),
      ],
    ),
  );
}

/// One inspector row: a group's values at the playhead and its diamond.
class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.ctrl, required this.group});
  final EditorController ctrl;
  final String group;

  @override
  Widget build(BuildContext context) {
    final props = ctrl.propsOf(group);
    final here = ctrl.keyedHere(group);
    final look = here
        ? DiamondLook.here
        : (ctrl.animated(group) ? DiamondLook.animated : DiamondLook.none);
    final width = props.length == 1 ? 196.0 : 62.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        // The label and the diamond stay with the first line of values
        // (the tint's palette opens below it).
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 74,
            height: 24,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(group, style: St.body),
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 5,
              children: [
                for (final p in props)
                  p.isColor
                      ? _TintField(ctrl: ctrl, prop: p, highlight: here)
                      : NumberField(
                          key: ValueKey('v-${ctrl.selected}-${p.key}'),
                          value: p.shown(ctrl.value(p)),
                          unit: p.unit,
                          width: width,
                          step: _step(p),
                          digits: _digits(p),
                          min: p == Prop.opacity
                              ? 0
                              : (p == Prop.blur || p == Prop.radius
                                    ? 0
                                    : -double.infinity),
                          max: p == Prop.opacity ? 100 : double.infinity,
                          highlight: here,
                          onChanged: (v) => ctrl.setValue(p, p.fromShown(v)),
                        ),
              ],
            ),
          ),
          Tap(
            key: ValueKey('diamond-${ctrl.selected}-$group'),
            onTap: () => ctrl.toggleKey(group),
            child: Padding(
              padding: const EdgeInsets.only(left: 6, top: 4),
              child: Diamond(look: look),
            ),
          ),
        ],
      ),
    );
  }

  static double _step(Prop p) => switch (p) {
    Prop.distance || Prop.targetX || Prop.targetY => 0.05,
    Prop.blur => 0.1,
    _ => 1,
  };

  static int _digits(Prop p) => switch (p) {
    Prop.distance || Prop.targetX || Prop.targetY => 2,
    Prop.blur => 1,
    _ => 0,
  };
}

/// The tint: one swatch showing the colour washed over the layer at its
/// strength (a checkerboard shows through it), its hex, and the strength.
/// Clicking the swatch opens a palette to pick the colour from.
class _TintField extends StatefulWidget {
  const _TintField({
    required this.ctrl,
    required this.prop,
    required this.highlight,
  });
  final EditorController ctrl;
  final Prop prop;
  final bool highlight;

  @override
  State<_TintField> createState() => _TintFieldState();
}

class _TintFieldState extends State<_TintField> {
  bool _open = false;

  static const _palette = [
    Color(0xFFFF6B00),
    Color(0xFFFFD97A),
    Color(0xFF6A7BFF),
    Color(0xFFA7F3D0),
    Color(0xFFEF4444),
    Color(0xFFFFFFFF),
    Color(0xFF8A8A94),
    Color(0xFF111114),
  ];

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final c = unpackColor(ctrl.value(widget.prop));
    final none = c.a == 0;
    final hex = colorHex(c.withValues(alpha: 1)).substring(1);
    void set(Color to, double strength) => ctrl.setValue(
      widget.prop,
      packColor(to.withValues(alpha: strength.clamp(0, 1).toDouble())),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tap(
              key: ValueKey('tint-swatch-${ctrl.selected}'),
              onTap: () => setState(() => _open = !_open),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _open ? St.accent : St.line,
                    width: 1.5,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4.5),
                  child: CustomPaint(painter: _TintSwatch(c)),
                ),
              ),
            ),
            const SizedBox(width: 7),
            SizedBox(
              width: 64,
              child: Text(
                none ? 'none' : '#$hex',
                style: St.num.copyWith(
                  color: none ? St.fg3 : (widget.highlight ? St.accent : St.fg),
                ),
              ),
            ),
            NumberField(
              key: ValueKey('v-${ctrl.selected}-tint-strength'),
              value: c.a * 100,
              unit: '%',
              width: 58,
              min: 0,
              max: 100,
              digits: 0,
              highlight: widget.highlight,
              onChanged: (v) => set(c, v / 100),
            ),
            const SizedBox(width: 5),
            const Text(
              'strength',
              style: TextStyle(color: St.fg3, fontSize: 10.5),
            ),
          ],
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final p in _palette)
                  Tap(
                    key: ValueKey('tint-${colorHex(p).substring(1)}'),
                    onTap: () => set(p, none ? 0.35 : c.a),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: p,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color:
                              !none &&
                                  p.toARGB32() & 0xFFFFFF ==
                                      c.toARGB32() & 0xFFFFFF
                              ? St.fg
                              : St.line,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                Chip(
                  'None',
                  key: const ValueKey('tint-none'),
                  on: none,
                  onTap: () => set(c, 0),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A tint's swatch: its colour at its strength over a checkerboard, and a
/// slash when it is none.
class _TintSwatch extends CustomPainter {
  _TintSwatch(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 6.0;
    for (var y = 0.0; y < size.height; y += cell) {
      for (var x = 0.0; x < size.width; x += cell) {
        final dark = ((x / cell).floor() + (y / cell).floor()).isEven;
        canvas.drawRect(
          Rect.fromLTWH(x, y, cell, cell),
          Paint()
            ..color = dark ? const Color(0xFF2A2A30) : const Color(0xFF3A3A42),
        );
      }
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    if (color.a == 0) {
      canvas.drawLine(
        Offset(size.width, 0),
        Offset(0, size.height),
        Paint()
          ..color = St.bad
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(_TintSwatch old) => old.color != color;
}

class _EaseChips extends StatelessWidget {
  const _EaseChips({required this.ctrl});
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final target = ctrl.easeTarget;
    final ease = ctrl.ease;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final e in DocEase.values)
              Chip(
                e.label,
                key: ValueKey('ease-${e.key}'),
                on: ease == e,
                enabled: target != null,
                onTap: () => ctrl.setEase(e),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (ease != null)
          DecoratedBox(
            decoration: BoxDecoration(
              color: St.lane,
              borderRadius: BorderRadius.circular(8),
            ),
            child: EaseCurve(ease),
          )
        else
          const Text(
            'Move the playhead onto a key (or pick a diamond) to set its ease.',
            style: TextStyle(color: St.fg3, fontSize: 11),
          ),
      ],
    );
  }
}

class _PresetsSection extends StatelessWidget {
  const _PresetsSection({required this.ctrl});
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final l = ctrl.layer;
    final sel = ctrl.selectedPreset;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Head('Presets · drop at the playhead'),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final p in Presets.all)
              Chip(
                p.name,
                key: ValueKey('preset-${p.name}'),
                color: St.butter,
                onTap: () => ctrl.applyPreset(p),
              ),
          ],
        ),
        for (var i = 0; i < l.presets.length; i++) ...[
          const SizedBox(height: 6),
          Tap(
            onTap: () => ctrl.pickPreset(l.id, i),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: sel == i ? St.butter.withValues(alpha: 0.12) : St.raise,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: sel == i ? St.butter : St.line),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l.presets[i].name}  ·  ${secs(l.presets[i].at)} for ${secs(l.presets[i].length)}'
                      '${l.presets[i].isStock ? '' : '  · edited'}',
                      style: St.body,
                    ),
                  ),
                  Tap(
                    onTap: () => ctrl.removePreset(l.id, i),
                    child: const Text(
                      '✕',
                      style: TextStyle(color: St.fg3, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (sel == i) _PresetKeys(ctrl: ctrl, use: l.presets[i]),
        ],
      ],
    );
  }
}

/// A dropped preset opened up: its keys on its own 0-to-100% clock.
class _PresetKeys extends StatelessWidget {
  const _PresetKeys({required this.ctrl, required this.use});
  final EditorController ctrl;
  final PresetUse use;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 6, 0, 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in use.keys.entries)
          for (final k in e.value)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 66,
                    child: Text(
                      e.key.group == 'Position' || e.key.group == 'Rotation'
                          ? '${e.key.group} ${e.key.axis}'
                          : e.key.group,
                      style: const TextStyle(color: St.fg2, fontSize: 11),
                    ),
                  ),
                  NumberField(
                    value: k.t * 100,
                    unit: '%',
                    width: 54,
                    digits: 0,
                    min: 0,
                    max: 100,
                    onChanged: (v) => ctrl.setPresetKey(k, t: v / 100),
                  ),
                  const SizedBox(width: 4),
                  _presetValue(e.key, k),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      k.ease.label,
                      style: const TextStyle(
                        color: St.fg3,
                        fontSize: 10.5,
                        fontFamily: St.mono,
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ],
    ),
  );

  Widget _presetValue(Prop p, DocKey k) => p.isColor
      ? const SizedBox(width: 64)
      : NumberField(
          value: p.shown(k.value),
          unit: p.unit,
          width: 64,
          digits: 0,
          onChanged: (v) => ctrl.setPresetKey(k, value: p.fromShown(v)),
        );
}

class _LeaveSection extends StatelessWidget {
  const _LeaveSection({required this.ctrl, required this.part});
  final EditorController ctrl;
  final PartLayer part;

  @override
  Widget build(BuildContext context) {
    final kind = part.partKind;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Head('Leaves behind'),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final l in LeaveBehind.values)
              Chip(
                l.label,
                key: ValueKey('leave-${l.key}'),
                on: part.leaves == l,
                onTap: () => ctrl.setLeave(l),
              ),
            const Chip('Closes up · later', enabled: false),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          part.leave == null
              ? 'The default for a ${kind?.label ?? 'part'}'
                    '${part.moves ? ' that moves off its slot' : ''}.'
              : 'Chosen for this lift.${kind == null ? '' : ' A ${kind.label} would leave ${(part.moves ? kind.leavesMoving : kind.leaves).label}.'}'
                    '${part.leave == LeaveBehind.original && part.moves ? ' It moves off its slot, so the screen shows it twice.' : ''}',
          style: const TextStyle(color: St.fg3, fontSize: 11),
        ),
        if (part.leave != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Tap(
              onTap: () => ctrl.setLeave(null),
              child: const Text(
                'Back to the default',
                style: TextStyle(color: St.accent, fontSize: 11),
              ),
            ),
          ),
      ],
    );
  }
}

class _FocusSection extends StatelessWidget {
  const _FocusSection({required this.ctrl});
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Head('Rest of the screen while parts lift'),
      Wrap(
        spacing: 5,
        children: [
          for (final f in ScreenFocus.values)
            Chip(
              f.label,
              key: ValueKey('focus-${f.key}'),
              on:
                  (ctrl.layer is PhoneLayer
                          ? ctrl.layer as PhoneLayer
                          : ctrl.scene.phone)
                      .focus ==
                  f,
              onTap: () => ctrl.setFocus(f),
            ),
        ],
      ),
    ],
  );
}

class _FrameSection extends StatelessWidget {
  const _FrameSection({required this.ctrl, required this.phone});
  final EditorController ctrl;
  final PhoneLayer phone;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Head('Frame'),
      Wrap(
        spacing: 5,
        children: [
          Chip(
            'Phone',
            key: const ValueKey('frame-phone'),
            on: phone.framed,
            onTap: () => ctrl.setFramed(true),
          ),
          Chip(
            'None',
            key: const ValueKey('frame-none'),
            on: !phone.framed,
            onTap: () => ctrl.setFramed(false),
          ),
        ],
      ),
      const SizedBox(height: 5),
      Text(
        'None shows the screen alone, on a soft shadow: a cleaner shot, or a '
        'web or tablet look.',
        style: const TextStyle(color: St.fg3, fontSize: 11),
      ),
    ],
  );
}

class _TouchesSection extends StatelessWidget {
  const _TouchesSection({required this.ctrl, required this.phone});
  final EditorController ctrl;
  final PhoneLayer phone;

  static const _white = Color(0xFFFFFFFF);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Head('Touches'),
      Wrap(
        spacing: 5,
        runSpacing: 5,
        children: [
          for (final s in TouchStyle.values)
            Chip(
              s.label,
              key: ValueKey('touches-${s.key}'),
              on: phone.touches == s,
              onTap: () => ctrl.setTouches(s),
            ),
        ],
      ),
      if (phone.touches != TouchStyle.none) ...[
        const SizedBox(height: 5),
        Wrap(
          spacing: 5,
          children: [
            Chip(
              'Ink',
              key: const ValueKey('touch-colour-ink'),
              on: phone.touchColour == null,
              onTap: () => ctrl.setTouchColour(null),
            ),
            Chip(
              'White',
              key: const ValueKey('touch-colour-white'),
              on: phone.touchColour == _white,
              onTap: () => ctrl.setTouchColour(_white),
            ),
          ],
        ),
      ],
      const SizedBox(height: 5),
      Text(
        'Drawn where a tap or a touch presses, or a seam presses through '
        'ReelSeams. Any colour: touches … colour #RRGGBB in the script.',
        style: const TextStyle(color: St.fg3, fontSize: 11),
      ),
    ],
  );
}

class _ActionsSection extends StatelessWidget {
  const _ActionsSection({required this.ctrl});
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final l = ctrl.layer;
    final sel = ctrl.selectedAction;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Head('App actions on this row'),
        for (var i = 0; i < l.actions.length; i++) ...[
          Tap(
            onTap: () => ctrl.pickAction(l.id, i),
            child: Container(
              margin: const EdgeInsets.only(bottom: 5),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: sel == i ? St.mint.withValues(alpha: 0.12) : St.raise,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: sel == i ? St.mint : St.line),
              ),
              child: Text(
                _label(l.actions[i]),
                style: St.body,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (sel == i) _ActionSettings(ctrl: ctrl, layer: l, index: i),
        ],
        Wrap(
          spacing: 5,
          children: [
            for (final k in ActionKind.values)
              Chip(
                '+ ${k.label}',
                key: ValueKey('add-${k.key}'),
                onTap: () => ctrl.addAction(k),
              ),
          ],
        ),
      ],
    );
  }

  static String _label(ActionClip a) => switch (a.kind) {
    ActionKind.type => 'Type “${a.text}” · ${secs(a.at)} for ${secs(a.length)}',
    ActionKind.tap =>
      'Tap ${a.target.isEmpty ? 'it' : '“${a.target}”'} · ${secs(a.at)}',
    ActionKind.touch =>
      'Touch ${a.target.isEmpty ? 'it' : '“${a.target}”'} · ${secs(a.at)}',
    ActionKind.pill ||
    ActionKind.tip ||
    ActionKind.mark ||
    ActionKind.select ||
    ActionKind.redact =>
      '${a.kind.label} “${a.text}” · ${secs(a.at)} for ${secs(a.length)}',
    ActionKind.count || ActionKind.badge =>
      '${a.kind.label} ${a.target.isEmpty ? 'it' : '“${a.target}”'} to '
          '${a.to ?? 0} · ${secs(a.at)} for ${secs(a.length)}',
    ActionKind.drag ||
    ActionKind.point ||
    ActionKind.scan ||
    ActionKind.check ||
    ActionKind.clip => 'Clip “${a.text}” · ${secs(a.at)} for ${secs(a.length)}',
    ActionKind.pulse ||
    ActionKind.orbit ||
    ActionKind.burst ||
    ActionKind.wave ||
    ActionKind.timer ||
    ActionKind.hover ||
    ActionKind.glow =>
      '${a.kind.label} ${a.target.isEmpty ? 'it' : '“${a.target}”'} · '
          '${secs(a.at)} for ${secs(a.length)}',
    ActionKind.scroll =>
      'Scroll ${a.by.round()} pt · ${secs(a.at)} for ${secs(a.length)}',
  };
}

class _ActionSettings extends StatelessWidget {
  const _ActionSettings({
    required this.ctrl,
    required this.layer,
    required this.index,
  });
  final EditorController ctrl;
  final DocLayer layer;
  final int index;

  @override
  Widget build(BuildContext context) {
    final a = layer.actions[index];
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 0, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SizedBox(width: 56, child: Text('Starts', style: St.body)),
              NumberField(
                key: ValueKey('action-at-${layer.id}-$index'),
                value: a.at,
                unit: ' s',
                step: 1 / 30,
                digits: 2,
                width: 70,
                min: 0,
                onChanged: (v) => ctrl.moveAction(layer.id, index, v),
                onDone: ctrl.actionsSettled,
              ),
              const SizedBox(width: 8),
              const Text('for', style: St.body),
              const SizedBox(width: 8),
              NumberField(
                key: ValueKey('action-length-${layer.id}-$index'),
                value: a.length,
                unit: ' s',
                step: 1 / 30,
                digits: 2,
                width: 70,
                min: 0.05,
                onChanged: (v) => ctrl.trimAction(layer.id, index, length: v),
                onDone: ctrl.actionsSettled,
              ),
            ],
          ),
          if (a.kind == ActionKind.type) ...[
            const SizedBox(height: 6),
            Text(
              'Into the app\'s “${a.cue}” seam',
              style: const TextStyle(color: St.fg3, fontSize: 11),
            ),
            const SizedBox(height: 4),
            WordsField(
              key: ValueKey('action-text-${layer.id}-$index'),
              value: a.text,
              onDone: (s) => ctrl.setActionText(layer.id, index, s),
            ),
          ],
          if (a.kind != ActionKind.type)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                a.target.isEmpty
                    ? 'On the layer\'s own widget'
                    : 'On “${a.target}”',
                style: const TextStyle(color: St.fg3, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
