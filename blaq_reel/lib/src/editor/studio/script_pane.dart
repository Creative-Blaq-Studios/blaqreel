// The Script pane: the scene's plain-words script, typed like code. Words
// are coloured by what they are (from the same parser that reads the
// file), problems are underlined in red (amber for a warning) with their
// message under the line and a quick fix, and autocomplete offers what can
// come next, all from the one list of words. Typing changes the scene once
// the text reads (after a short pause); a change on the canvas rewrites
// the lines it touches and lights them. Clicking a line selects what it is
// about; selecting on the canvas or the timeline finds its lines. One undo
// history covers both.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../script/assist.dart';
import '../../script/lexer.dart';
import '../../script/parser.dart';
import '../../script/tree.dart';
import 'controller.dart';
import 'ui.dart';

/// The script's type: one size and line height, so every line is the same
/// height and every character the same width.
abstract final class ScriptStyle {
  /// The type size.
  static const double size = 12.5;

  /// The line height, as a factor of the size.
  static const double height = 1.52;

  /// One line, in points.
  static const double line = size * height;

  /// Room before the first line and after the gutter.
  static const double pad = 10;

  /// The gutter's width.
  static const double gutter = 44;

  /// The words' look.
  static const TextStyle base = TextStyle(
    fontFamily: St.mono,
    fontSize: size,
    height: height,
    color: Color(0xFFCFCFD4),
  );

  /// Each role's colour.
  static Color colour(Role r) => switch (r) {
    Role.keyword => const Color(0xFFFF9B4D),
    Role.choice => St.butter,
    Role.number => const Color(0xFF7DD3FC),
    Role.text => St.mint,
    Role.colour => const Color(0xFFF0ABFC),
    Role.name => St.fg,
    Role.error => const Color(0xFFFF8A8A),
  };
}

/// The text of the script, drawn with its colours and underlines.
class ScriptTextController extends TextEditingController {
  /// Holding [text].
  ScriptTextController({super.text});

  /// The script as read, for the colours (kept in step by the pane).
  ScriptDoc? doc;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final d = doc;
    final s = text;
    if (d == null || d.source != s) {
      return TextSpan(style: ScriptStyle.base, text: s);
    }
    // A role and a problem for every character.
    final role = List<int>.filled(s.length, -1);
    final problem = List<int>.filled(s.length, 0);
    for (final l in d.lexed) {
      if (l.comment) {
        for (var i = l.start + l.indent; i < l.end; i++) {
          role[i] = 100;
        }
      }
    }
    for (final line in d.roles) {
      for (final r in line) {
        for (var i = r.span.start; i < r.span.end && i < s.length; i++) {
          role[i] = r.role.index;
        }
      }
    }
    for (final p in d.diagnostics) {
      var a = p.span.start, b = p.span.end;
      if (b <= a) {
        a = math.max(0, a - 1);
        b = a + 1;
      }
      final level = p.severity == Severity.error ? 2 : 1;
      for (var i = a; i < b && i < s.length; i++) {
        problem[i] = math.max(problem[i], level);
      }
    }
    final spans = <InlineSpan>[];
    var from = 0;
    TextStyle styleOf(int r, int p) {
      var st = ScriptStyle.base;
      if (r == 100) {
        st = st.copyWith(color: St.fg3, fontStyle: FontStyle.italic);
      } else if (r >= 0) {
        st = st.copyWith(color: ScriptStyle.colour(Role.values[r]));
      }
      if (p > 0) {
        st = st.copyWith(
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.wavy,
          decorationColor: p == 2 ? St.bad : const Color(0xFFFBBF24),
          decorationThickness: 1.6,
        );
      }
      return st;
    }

    for (var i = 1; i <= s.length; i++) {
      if (i == s.length ||
          role[i] != role[from] ||
          problem[i] != problem[from]) {
        spans.add(
          TextSpan(
            text: s.substring(from, i),
            style: styleOf(role[from], problem[from]),
          ),
        );
        from = i;
      }
    }
    return TextSpan(style: ScriptStyle.base, children: spans);
  }
}

/// The Script pane.
class ScriptPane extends StatefulWidget {
  /// The pane over [ctrl]'s script.
  const ScriptPane({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  State<ScriptPane> createState() => ScriptPaneState();
}

/// The pane's state: also what a scripted run drives.
class ScriptPaneState extends State<ScriptPane>
    with SingleTickerProviderStateMixin
    implements TextSelectionGestureDetectorBuilderDelegate {
  /// The editor.
  EditorController get ctrl => widget.ctrl;

  /// The text.
  late final ScriptTextController text = ScriptTextController(
    text: ctrl.scriptText,
  )..doc = ctrl.script;

  /// The field's focus.
  final focus = FocusNode(debugLabel: 'script');
  final _vscroll = ScrollController();
  final _hscroll = ScrollController();
  @override
  final GlobalKey<EditableTextState> editableTextKey =
      GlobalKey<EditableTextState>();
  late final _gestures = TextSelectionGestureDetectorBuilder(delegate: this);
  late final _lit = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  Timer? _debounce;
  bool _setting = false;
  String _lastText = '';
  int _lastLine = -1;
  ({int? layer, Set<int> picked})? _lastSel;
  bool _fromPane = false;

  /// What autocomplete offers now; empty when closed.
  List<Suggestion> items = const [];
  Span _replace = const Span(0, 0);

  /// Which suggestion is highlighted.
  int itemIndex = 0;

  double _charW = 7.5;

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => true;

  @override
  void initState() {
    super.initState();
    _lastText = text.text;
    text.addListener(_onText);
    ctrl.scriptVersion.addListener(_fromScene);
    ctrl.addListener(_onCtrl);
    final tp = TextPainter(
      text: const TextSpan(text: 'MMMMMMMMMM', style: ScriptStyle.base),
      textDirection: TextDirection.ltr,
    )..layout();
    _charW = tp.width / 10;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    text.removeListener(_onText);
    ctrl.scriptVersion.removeListener(_fromScene);
    ctrl.removeListener(_onCtrl);
    text.dispose();
    focus.dispose();
    _vscroll.dispose();
    _hscroll.dispose();
    _lit.dispose();
    super.dispose();
  }

  // ── Text in and out ──────────────────────────────────────────────────

  /// The scene changed (the canvas, the inspector, undo): take the new
  /// text, keep the caret on the same line and column, light what changed.
  void _fromScene() {
    if (ctrl.scriptText == text.text) return;
    _debounce?.cancel();
    final old = text.text;
    final caret = text.selection.isValid ? text.selection.extentOffset : 0;
    final c = caret.clamp(0, old.length);
    final line = '\n'.allMatches(old.substring(0, c)).length;
    final col = c == 0 ? 0 : c - (old.lastIndexOf('\n', c - 1) + 1);
    final next = ctrl.scriptText;
    final starts = [0, for (final m in '\n'.allMatches(next)) m.end];
    final ln = math.min(line, starts.length - 1);
    final end = ln + 1 < starts.length ? starts[ln + 1] - 1 : next.length;
    final at = math.min(starts[ln] + math.max<int>(col, 0), end);
    _setting = true;
    text
      ..doc = ctrl.script
      ..value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: at),
      );
    _setting = false;
    _lastText = next;
    items = const [];
    if (ctrl.litLines.isNotEmpty) _lit.forward(from: 0);
    setState(() {});
  }

  void _onText() {
    if (_setting) return;
    final now = text.text;
    if (now == _lastText) {
      _onCaret();
      return;
    }
    final before = _lastText;
    _lastText = now;
    // Read at once for the colours; the scene follows after a pause.
    text.doc = parseScript(now);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), flush);
    // Autocomplete after a word and a space, or while a word is typed.
    final caret = text.selection.extentOffset;
    final typed = now.length == before.length + 1 && caret > 0
        ? now[caret - 1]
        : null;
    if (typed != null && RegExp(r'[ A-Za-z]').hasMatch(typed)) {
      _offer(force: typed == ' ');
    } else {
      items = const [];
    }
    setState(() {});
  }

  /// Sends what was typed to the scene now (not after the pause).
  void flush() {
    _debounce?.cancel();
    _debounce = null;
    if (text.text != ctrl.scriptText) ctrl.editScript(text.text);
    if (mounted) setState(() {});
  }

  /// Whether typed words are waiting to reach the scene.
  bool get pending => _debounce != null;

  void _onCaret() {
    final sel = text.selection;
    if (!sel.isValid) return;
    final doc = text.doc;
    if (doc == null || doc.source != text.text) return;
    final line = doc.lineAt(sel.extentOffset);
    if (items.isNotEmpty && !_replace.touches(sel.extentOffset)) {
      items = const [];
    }
    if (line != _lastLine) {
      _lastLine = line;
      if (!pending) {
        _fromPane = true;
        ctrl.selectFromLine(line);
        _fromPane = false;
      }
    }
    setState(() {});
  }

  void _offer({bool force = false}) {
    final caret = text.selection.extentOffset;
    final c = complete(text.text, caret, doc: text.doc);
    final word = caret - c.replace.start;
    if (c.items.isEmpty || (!force && word == 0)) {
      items = const [];
      return;
    }
    // Nothing to add once the word typed is the only suggestion.
    if (c.items.length == 1 &&
        c.items.single.label ==
            text.text.substring(c.replace.start, c.replace.end)) {
      items = const [];
      return;
    }
    items = c.items;
    _replace = c.replace;
    itemIndex = 0;
  }

  /// Puts suggestion [i] in place of the word being typed.
  void accept(int i) {
    final s = items[i];
    final add = s.kind == SuggestionKind.value ? s.label : '${s.label} ';
    final t = text.text;
    final end = text.selection.extentOffset;
    final next = t.replaceRange(_replace.start, end, add);
    items = const [];
    text.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: _replace.start + add.length),
    );
    if (s.kind != SuggestionKind.value) {
      _offer(force: true);
      setState(() {});
    }
    focus.requestFocus();
  }

  /// The problem on the caret's line, if any.
  Diagnostic? get caretProblem {
    final d = text.doc;
    if (d == null || !text.selection.isValid) return null;
    final line = d.lineAt(text.selection.extentOffset);
    final l = d.lexed[line];
    Diagnostic? best;
    for (final p in d.diagnostics) {
      if (p.span.start >= l.start && p.span.start <= l.end) {
        if (best == null ||
            (p.fix != null && best.fix == null) ||
            (p.severity == Severity.error &&
                best.severity == Severity.warning)) {
          best = p;
        }
      }
    }
    return best;
  }

  /// Takes the quick fix of the problem on the caret's line.
  void quickFix() {
    final p = caretProblem;
    final fix = p?.fix;
    if (fix == null) return;
    final next = fix.apply(text.text);
    text.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(
        offset: fix.span.start + fix.text.length,
      ),
    );
    flush();
    focus.requestFocus();
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final meta = keys.isMetaPressed;
    final k = e.logicalKey;
    if (meta && k == LogicalKeyboardKey.keyZ) {
      flush();
      keys.isShiftPressed ? ctrl.redo() : ctrl.undo();
      return KeyEventResult.handled;
    }
    if (meta && k == LogicalKeyboardKey.keyS) {
      flush();
      ctrl.save();
      return KeyEventResult.handled;
    }
    if (meta && k == LogicalKeyboardKey.period) {
      quickFix();
      return KeyEventResult.handled;
    }
    if (keys.isControlPressed && k == LogicalKeyboardKey.space) {
      setState(() => _offer(force: true));
      return KeyEventResult.handled;
    }
    if (items.isNotEmpty) {
      if (k == LogicalKeyboardKey.arrowDown) {
        setState(() => itemIndex = (itemIndex + 1) % items.length);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowUp) {
        setState(
          () => itemIndex = (itemIndex - 1 + items.length) % items.length,
        );
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.tab) {
        accept(itemIndex);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.escape) {
        setState(() => items = const []);
        return KeyEventResult.handled;
      }
    }
    if (k == LogicalKeyboardKey.enter) {
      final p = caretProblem;
      if (p?.fix != null && p!.span.touches(text.selection.extentOffset)) {
        quickFix();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  // ── The selection, from elsewhere ────────────────────────────────────

  void _onCtrl() {
    final sel = ctrl.linesForSelection();
    final last = _lastSel;
    _lastSel = sel;
    if (_fromPane || !mounted) return;
    final changed =
        last == null ||
        last.layer != sel.layer ||
        last.picked.length != sel.picked.length ||
        !last.picked.containsAll(sel.picked);
    if (!changed) return;
    final line = sel.picked.isNotEmpty
        ? sel.picked.reduce(math.min)
        : sel.layer;
    if (line != null) reveal(line);
    setState(() {});
  }

  /// Scrolls line [line] into view.
  void reveal(int line) {
    if (!_vscroll.hasClients) return;
    final y = ScriptStyle.pad + line * ScriptStyle.line;
    final view = _vscroll.position.viewportDimension;
    final at = _vscroll.offset;
    if (y < at + ScriptStyle.line || y > at + view - ScriptStyle.line * 3) {
      _vscroll.animateTo(
        (y - view / 3).clamp(0, _vscroll.position.maxScrollExtent).toDouble(),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  /// Where character [offset] is drawn, in the pane's text area (from its
  /// top left, scrolled), for the popups and for a scripted run.
  Offset where(int offset) {
    final d = text.doc ?? parseScript(text.text);
    final line = d.lineAt(offset);
    final col = offset - d.lexed[line].start;
    return Offset(
      ScriptStyle.gutter +
          ScriptStyle.pad +
          col * _charW -
          (_hscroll.hasClients ? _hscroll.offset : 0),
      ScriptStyle.pad +
          line * ScriptStyle.line -
          (_vscroll.hasClients ? _vscroll.offset : 0),
    );
  }

  /// The text area's box on screen.
  final areaKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final doc = text.doc;
    final problems = doc?.diagnostics ?? const <Diagnostic>[];
    final errors = problems.where((p) => p.severity == Severity.error).length;
    final lines = '\n'.allMatches(text.text).length + 1;
    final widest = text.text
        .split('\n')
        .fold<int>(0, (m, l) => math.max(m, l.length));
    final sel = ctrl.linesForSelection();
    final caretLine = doc == null || !text.selection.isValid
        ? -1
        : doc.lineAt(text.selection.extentOffset);
    final problem = caretProblem;
    return Panel(
      padding: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                const Text('SCRIPT', style: St.head),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ctrl.path.split('/').last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: St.fg3,
                      fontSize: 11,
                      fontFamily: St.mono,
                    ),
                  ),
                ),
                Text(
                  problems.isEmpty
                      ? 'reads · ${ctrl.dirty ? 'edited' : 'saved'}'
                      : errors > 0
                      ? '$errors problem${errors == 1 ? '' : 's'}'
                      : '${problems.length} warning${problems.length == 1 ? '' : 's'}',
                  key: const ValueKey('script-state'),
                  style: TextStyle(
                    color: problems.isEmpty
                        ? St.ok
                        : (errors > 0 ? St.bad : const Color(0xFFFBBF24)),
                    fontSize: 11,
                    fontFamily: St.mono,
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: St.line),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final contentW = math.max(
                  box.maxWidth - ScriptStyle.gutter,
                  widest * _charW + ScriptStyle.pad * 2 + 40,
                );
                final contentH = math.max(
                  box.maxHeight,
                  lines * ScriptStyle.line + ScriptStyle.pad * 2 + 40,
                );
                return Stack(
                  key: areaKey,
                  clipBehavior: Clip.hardEdge,
                  children: [
                    Positioned.fill(
                      child: Focus(
                        canRequestFocus: false,
                        skipTraversal: true,
                        onKeyEvent: _key,
                        child: SingleChildScrollView(
                          controller: _vscroll,
                          child: SizedBox(
                            height: contentH,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: ScriptStyle.gutter,
                                  height: contentH,
                                  child: CustomPaint(
                                    painter: _GutterPainter(
                                      lines: lines,
                                      caret: caretLine,
                                      picked: sel.picked,
                                      problems: {
                                        for (final p in problems)
                                          doc!.lineAt(p.span.start): p.severity,
                                      },
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: SingleChildScrollView(
                                    controller: _hscroll,
                                    scrollDirection: Axis.horizontal,
                                    child: SizedBox(
                                      width: contentW,
                                      height: contentH,
                                      child: Stack(
                                        children: [
                                          Positioned.fill(
                                            child: AnimatedBuilder(
                                              animation: _lit,
                                              builder: (context, _) =>
                                                  CustomPaint(
                                                    painter: _LinesPainter(
                                                      caret: caretLine,
                                                      layer: sel.layer,
                                                      picked: sel.picked,
                                                      lit: ctrl.litLines,
                                                      fade: _lit.value,
                                                      problems: {
                                                        for (final p
                                                            in problems)
                                                          if (p.severity ==
                                                              Severity.error)
                                                            doc!.lineAt(
                                                              p.span.start,
                                                            ),
                                                      },
                                                    ),
                                                  ),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.all(
                                              ScriptStyle.pad,
                                            ),
                                            child: _gestures
                                                .buildGestureDetector(
                                                  behavior: HitTestBehavior
                                                      .translucent,
                                                  child: EditableText(
                                                    key: editableTextKey,
                                                    controller: text,
                                                    focusNode: focus,
                                                    style: ScriptStyle.base,
                                                    strutStyle:
                                                        const StrutStyle(
                                                          fontFamily: St.mono,
                                                          fontSize:
                                                              ScriptStyle.size,
                                                          height: ScriptStyle
                                                              .height,
                                                          forceStrutHeight:
                                                              true,
                                                        ),
                                                    cursorColor: St.accent,
                                                    backgroundCursorColor:
                                                        St.fg3,
                                                    selectionColor: St.accent
                                                        .withValues(alpha: 0.3),
                                                    maxLines: null,
                                                    keyboardType:
                                                        TextInputType.multiline,
                                                    autocorrect: false,
                                                    enableSuggestions: false,
                                                    smartDashesType:
                                                        SmartDashesType
                                                            .disabled,
                                                    smartQuotesType:
                                                        SmartQuotesType
                                                            .disabled,
                                                    rendererIgnoresPointer:
                                                        true,
                                                  ),
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (problem != null && caretLine >= 0 && items.isEmpty)
                      _problemBox(problem, caretLine, box),
                    if (items.isNotEmpty) _popup(box),
                  ],
                );
              },
            ),
          ),
          Container(height: 1, color: St.line),
          _ProblemList(
            problems: problems,
            doc: doc,
            onTap: (p) {
              text.selection = TextSelection.collapsed(offset: p.span.start);
              focus.requestFocus();
              reveal(doc!.lineAt(p.span.start));
            },
          ),
        ],
      ),
    );
  }

  Widget _problemBox(Diagnostic p, int line, BoxConstraints box) {
    final y =
        ScriptStyle.pad +
        (line + 1) * ScriptStyle.line -
        (_vscroll.hasClients ? _vscroll.offset : 0) +
        2;
    final x = ScriptStyle.gutter + ScriptStyle.pad;
    final error = p.severity == Severity.error;
    return Positioned(
      left: x,
      top: y,
      right: 12,
      child: IgnorePointer(
        ignoring: items.isNotEmpty,
        child: Container(
          key: const ValueKey('script-problem'),
          padding: const EdgeInsets.fromLTRB(9, 6, 6, 6),
          decoration: BoxDecoration(
            color: const Color(0xF21A1214),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: (error ? St.bad : const Color(0xFFFBBF24)).withValues(
                alpha: 0.6,
              ),
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 10),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  p.message,
                  style: TextStyle(
                    color: error ? const Color(0xFFFFB4B4) : St.butter,
                    fontSize: 11.5,
                  ),
                ),
              ),
              if (p.fix != null) ...[
                const SizedBox(width: 8),
                Tap(
                  key: const ValueKey('script-fix'),
                  onTap: quickFix,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: St.accent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Quick fix ⏎',
                      style: const TextStyle(
                        color: Color(0xFF111111),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _popup(BoxConstraints box) {
    final at = where(_replace.start);
    const rowH = 26.0;
    final shown = items.take(9).toList();
    final h = shown.length * rowH + 8;
    var top = at.dy + ScriptStyle.line + 2;
    if (top + h > box.maxHeight - 4) top = at.dy - h - 2;
    final left = at.dx.clamp(4.0, math.max(4.0, box.maxWidth - 340)).toDouble();
    return Positioned(
      left: left,
      top: top,
      width: 330,
      child: Container(
        key: const ValueKey('script-complete'),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xF7141416),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: St.line),
          boxShadow: const [
            BoxShadow(color: Color(0x88000000), blurRadius: 14),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < shown.length; i++)
              MouseRegion(
                onEnter: (_) => setState(() => itemIndex = i),
                child: Tap(
                  key: ValueKey('complete-${shown[i].label}'),
                  onTap: () => accept(i),
                  child: Container(
                    height: rowH,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: i == itemIndex
                          ? St.accent.withValues(alpha: 0.18)
                          : null,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 92,
                          child: Text(
                            shown[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: shown[i].kind == SuggestionKind.value
                                  ? St.butter
                                  : const Color(0xFFFF9B4D),
                              fontFamily: St.mono,
                              fontSize: 12,
                              fontWeight: i == itemIndex
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            shown[i].about,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: St.fg2, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GutterPainter extends CustomPainter {
  _GutterPainter({
    required this.lines,
    required this.caret,
    required this.picked,
    required this.problems,
  });
  final int lines, caret;
  final Set<int> picked;
  final Map<int, Severity> problems;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < lines; i++) {
      final y = ScriptStyle.pad + i * ScriptStyle.line;
      final on = picked.contains(i);
      final tp = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: TextStyle(
            fontFamily: St.mono,
            fontSize: 11,
            color: on
                ? St.accent
                : (i == caret ? St.fg2 : const Color(0xFF4E4E56)),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(
          size.width - 8 - tp.width,
          y + (ScriptStyle.line - tp.height) / 2,
        ),
      );
      final p = problems[i];
      if (p != null) {
        canvas.drawCircle(
          Offset(7, y + ScriptStyle.line / 2),
          3,
          Paint()
            ..color = p == Severity.error ? St.bad : const Color(0xFFFBBF24),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GutterPainter old) => true;
}

class _LinesPainter extends CustomPainter {
  _LinesPainter({
    required this.caret,
    required this.layer,
    required this.picked,
    required this.lit,
    required this.fade,
    required this.problems,
  });
  final int caret;
  final int? layer;
  final Set<int> picked, lit, problems;
  final double fade;

  @override
  void paint(Canvas canvas, Size size) {
    Rect row(int i) => Rect.fromLTWH(
      0,
      ScriptStyle.pad + i * ScriptStyle.line,
      size.width,
      ScriptStyle.line,
    );
    if (caret >= 0) {
      canvas.drawRect(row(caret), Paint()..color = const Color(0xFF1D1D21));
    }
    if (layer != null) {
      canvas.drawRect(row(layer!), Paint()..color = const Color(0xFF26262B));
    }
    for (final i in problems) {
      canvas.drawRect(row(i), Paint()..color = const Color(0x16EF4444));
    }
    for (final i in picked) {
      canvas
        ..drawRect(row(i), Paint()..color = St.accent.withValues(alpha: 0.14))
        ..drawRect(
          Rect.fromLTWH(0, row(i).top, 3, ScriptStyle.line),
          Paint()..color = St.accent,
        );
    }
    // Lines the canvas just wrote: butter, fading out.
    final a = (1 - Curves.easeIn.transform(fade)) * 0.34;
    if (a > 0.005) {
      for (final i in lit) {
        canvas.drawRect(
          row(i),
          Paint()..color = St.butter.withValues(alpha: a),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) => true;
}

/// The problems, one line each, at the pane's foot.
class _ProblemList extends StatelessWidget {
  const _ProblemList({
    required this.problems,
    required this.doc,
    required this.onTap,
  });
  final List<Diagnostic> problems;
  final ScriptDoc? doc;
  final ValueChanged<Diagnostic> onTap;

  @override
  Widget build(BuildContext context) {
    if (problems.isEmpty || doc == null) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(12, 7, 12, 8),
        child: Text(
          'Drag on the canvas and the lines change here · type here and the '
          'canvas follows · ⌃Space suggests · ⌘. fixes',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: St.fg3, fontSize: 10.5),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in problems.take(3))
            Tap(
              onTap: () => onTap(p),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                child: Text(
                  '${doc!.where(p.span.start)}  ${p.message}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.severity == Severity.error
                        ? const Color(0xFFFF9A9A)
                        : St.butter,
                    fontSize: 11,
                    fontFamily: St.mono,
                  ),
                ),
              ),
            ),
          if (problems.length > 3)
            Text(
              '  and ${problems.length - 3} more',
              style: const TextStyle(color: St.fg3, fontSize: 11),
            ),
        ],
      ),
    );
  }
}
