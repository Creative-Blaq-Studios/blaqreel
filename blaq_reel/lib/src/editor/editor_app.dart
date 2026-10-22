import 'dart:async';
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../fonts.dart';
import '../ground.dart';
import '../reel.dart';
import '../spec.dart';
import '../status_bar.dart';
import 'screen_mount.dart';

/// Starts the editor's window: a desktop app built together with the app
/// whose screens it shows, so those screens run natively in it and hot
/// reload reaches them. For now it is the proof harness the editor grows
/// from: one of the kit's screens at a time, mounted through the host at the
/// phone's logical size.
///
/// An app's `app_reels/editor_main.dart` holds only this:
///
/// ```dart
/// import 'package:blaq_reel/blaq_reel.dart';
///
/// import 'host.dart';
/// import 'kit.dart';
///
/// void main() => blaqReelEditor(host: host, kit: kit);
/// ```
///
/// and runs with `flutter run -d macos -t app_reels/editor_main.dart`.
///
/// Everything a screen reads from disk (the faces BlaqReel bundles, the
/// app's pictures) is read against the app's folder, so the working
/// directory is moved to [root]: the `BLAQ_REEL_ROOT` dart-define, or the
/// folder the app was started from when it holds `app_reels/`.
///
/// [screens] are the kit's ids to show, in order: the `BLAQ_REEL_SCREENS`
/// define (comma-separated) when it is given, else [screens], else the
/// kit's first screen. Each is
/// captured once it has settled into [captureDir] (`BLAQ_REEL_CAPTURE`;
/// `app_reels/out/editor` without it) as `<id>.png` at [pixelRatio], and
/// again after every hot reload as `<id>-reload-<n>.png`. Left and right
/// step through the kit's screens; C captures the one showing.
void blaqReelEditor({
  required ReelHost host,
  required ReelKit kit,
  List<String>? screens,
  String? root,
  String? captureDir,
  double pixelRatio = 4,
}) {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = reelAppFolder(root);
  if (dir != null) Directory.current = dir;
  const listed = String.fromEnvironment('BLAQ_REEL_SCREENS');
  const capture = String.fromEnvironment('BLAQ_REEL_CAPTURE');
  final ids = listed.isNotEmpty
      ? listed.split(',').map((s) => s.trim()).toList()
      : screens ?? [kit.screens.keys.first];
  for (final id in ids) {
    if (!kit.screens.containsKey(id)) {
      throw ArgumentError.value(id, 'screens', 'not in the kit');
    }
  }
  runApp(
    EditorHarness(
      host: host,
      kit: kit,
      screens: ids,
      captureDir:
          captureDir ?? (capture.isEmpty ? 'app_reels/out/editor' : capture),
      pixelRatio: pixelRatio,
    ),
  );
}

/// The app's folder, for a window started outside it: [root], else the
/// `BLAQ_REEL_ROOT` dart-define, else the `BLAQ_REEL_ROOT` environment
/// variable (a built app launched by a script); null when the folder it was
/// started from already holds `app_reels/`. Otherwise the nearest folder
/// above the one it was started from, or above the app itself, that holds
/// `app_reels/reel.yaml`: the editor built in `app_reels/editor/` and run
/// from there, or opened from its build folder.
String? reelAppFolder([String? root]) {
  const defined = String.fromEnvironment('BLAQ_REEL_ROOT');
  final env = Platform.environment['BLAQ_REEL_ROOT'];
  final pick =
      root ??
      (defined.isNotEmpty ? defined : (env?.isNotEmpty ?? false ? env : null));
  if (pick != null) return pick;
  if (Directory('app_reels').existsSync()) return null;
  for (final start in [
    Directory.current.absolute,
    File(Platform.resolvedExecutable).parent,
  ]) {
    for (
      Directory? d = start;
      d != null;
      d = d.parent.path == d.path ? null : d.parent
    ) {
      if (File('${d.path}/app_reels/reel.yaml').existsSync()) return d.path;
    }
  }
  // Started by Finder or `open`, from `/`: the app's folder is not known.
  debugPrint(
    'blaq_reel editor: ${Directory.current.path} has no app_reels/; pass '
    '--dart-define=BLAQ_REEL_ROOT=<the app folder>',
  );
  return null;
}

/// The editor's window as it stands: the screen showing, at its logical
/// size, fitted to the window.
class EditorHarness extends StatefulWidget {
  /// How the app's screens are drawn.
  final ReelHost host;

  /// What the app offers: its screens, its phone, its status bar.
  final ReelKit kit;

  /// The kit's ids captured at start, in order.
  final List<String> screens;

  /// Where captures are written.
  final String captureDir;

  /// Pixels per logical pixel in a capture.
  final double pixelRatio;

  /// The harness.
  const EditorHarness({
    super.key,
    required this.host,
    required this.kit,
    required this.screens,
    required this.captureDir,
    this.pixelRatio = 4,
  });

  @override
  State<EditorHarness> createState() => _EditorHarnessState();
}

class _EditorHarnessState extends State<EditorHarness> {
  // One per mount: a GlobalKey carries its subtree to wherever it is next
  // built, so a key kept across screens would hand the last screen's
  // elements (its ProviderScope, its state) to the next one.
  var _boundary = GlobalKey();
  final _focus = FocusNode();
  bool _prepared = false;
  String? _error;
  late String _id = widget.screens.first;
  var _reloads = 0;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final watch = Stopwatch()..start();
    try {
      await loadBundledFonts();
      await GroundShaders.load();
      await widget.host.prepare?.call();
      setState(() => _prepared = true);
      debugPrint('blaq_reel editor: ready in ${watch.elapsedMilliseconds} ms');
      for (final id in widget.screens) {
        await _show(id);
        await _capture('${widget.captureDir}/$id.png');
      }
      if (widget.screens.length > 1) {
        await _show(widget.screens.first);
        await _capture(
          '${widget.captureDir}/${widget.screens.first}-again.png',
        );
      }
      debugPrint('blaq_reel editor: start captures done');
    } on Object catch (e, st) {
      debugPrint('blaq_reel editor: $e\n$st');
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// Mounts screen [id] afresh and waits for it to settle: its own entrance,
  /// its icons' decodes, its pictures.
  Future<void> _show(String id) async {
    setState(() {
      _id = id;
      _boundary = GlobalKey();
    });
    await _settle();
  }

  Future<void> _settle() async {
    final end = DateTime.now().add(const Duration(milliseconds: 800));
    while (DateTime.now().isBefore(end)) {
      await _frame();
    }
  }

  /// The next frame. macOS stops sending vsync to a window that is fully
  /// covered, so a frame that has not come in a moment is drawn without
  /// one, as the first frame of an app is.
  Future<void> _frame() async {
    final binding = SchedulerBinding.instance;
    binding.scheduleFrame();
    final drawn = await Future.any([
      binding.endOfFrame.then((_) => true),
      Future<bool>.delayed(const Duration(milliseconds: 100), () => false),
    ]);
    if (drawn) return;
    if (binding.schedulerPhase == SchedulerPhase.idle) {
      binding.scheduleWarmUpFrame();
    }
    await binding.endOfFrame;
  }

  Future<void> _capture(String path) async {
    if (_busy) return;
    _busy = true;
    try {
      await _frame();
      final watch = Stopwatch()..start();
      final file = await captureBoundary(
        _boundary,
        path,
        pixelRatio: widget.pixelRatio,
      );
      debugPrint(
        'blaq_reel editor: captured ${file.absolute.path} '
        '(${watch.elapsedMilliseconds} ms)',
      );
    } finally {
      _busy = false;
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    // A hot reload: the new code is in and this frame rebuilds with it.
    final n = ++_reloads;
    final watch = Stopwatch()..start();
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      debugPrint(
        'blaq_reel editor: reload $n drawn ${watch.elapsedMilliseconds} ms '
        'after reassemble',
      );
      await _settle();
      await _capture('${widget.captureDir}/$_id-reload-$n.png');
    });
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !_prepared) return KeyEventResult.ignored;
    final ids = widget.kit.screens.keys.toList();
    final at = ids.indexOf(_id);
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowRight:
        unawaited(_show(ids[(at + 1) % ids.length]));
      case LogicalKeyboardKey.arrowLeft:
        unawaited(_show(ids[(at - 1 + ids.length) % ids.length]));
      case LogicalKeyboardKey.keyC:
        unawaited(
          _capture(
            '${widget.captureDir}/$_id-${DateTime.now().millisecondsSinceEpoch}.png',
          ),
        );
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final screen = widget.kit.screens[_id]!;
    const ink = Color(0xFF888888);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _key,
        child: ColoredBox(
          color: const Color(0xFF0A0A0A),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  _error ?? '$_id · ${screen.label}   ← →  C capture',
                  style: TextStyle(
                    color: _error == null ? ink : const Color(0xFFEF4444),
                    fontSize: 12,
                  ),
                ),
              ),
              Expanded(
                child: !_prepared
                    ? const SizedBox.expand()
                    // Laid out at the phone's logical size, scaled to fit the
                    // window: a capture is the boundary's own size, so it
                    // does not depend on the window.
                    : Padding(
                        padding: const EdgeInsets.all(16),
                        child: FittedBox(
                          child: ScreenMount(
                            key: ValueKey(_id),
                            host: widget.host,
                            screen: screen,
                            device: widget.kit.device,
                            statusBar:
                                widget.kit.statusBar ?? const ReelStatusBar(),
                            boundary: _boundary,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
