import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/chrome_profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// A program that can hold a lock file from another process, or null:
/// POSIX locks never conflict inside one process, so a second render has
/// to be another process.
String? get _python {
  if (Platform.isWindows) return null;
  final r = Process.runSync('which', ['python3']);
  return r.exitCode == 0 ? (r.stdout as String).trim() : null;
}

void main() {
  late Directory editor;

  setUp(() {
    editor = Directory.systemTemp.createTempSync('blaq_reel_profile_test');
  });

  tearDown(() {
    if (editor.existsSync()) editor.deleteSync(recursive: true);
  });

  group('ChromeProfile', () {
    test('a render keeps its profile beside the web build', () async {
      // Given an app's editor folder with no profile yet
      // When a render opens one
      final p = ChromeProfile.open(editor.path);

      // Then it is the kept profile, in build/chrome_profile
      expect(p.kept, isTrue);
      expect(p.why, isNull);
      expect(p.path, '${editor.path}/build/chrome_profile');
      File('${p.path}/marker').writeAsStringSync('compiled code');

      // And it is still there for the next render once released
      await p.release(null);
      expect(File('${p.path}/marker').existsSync(), isTrue);
      final again = ChromeProfile.open(editor.path);
      expect(again.path, p.path);
      await again.release(null);
    });

    test('the port is remembered for the next render', () async {
      // Given a kept profile whose page was served on a port
      final p = ChromeProfile.open(editor.path);
      expect(p.port, isNull);
      p.port = 54321;
      await p.release(null);

      // When the next render opens it
      final next = ChromeProfile.open(editor.path);

      // Then it asks for the same port
      expect(next.port, 54321);
      await next.release(null);
    });

    test('asked for fresh, a temporary profile is made and deleted', () async {
      // Given BLAQ_REEL_CHROME_PROFILE=fresh
      // When a render opens a profile
      final p = ChromeProfile.open(editor.path, fresh: true);

      // Then it is a new temporary folder, with no port, gone afterwards
      expect(p.kept, isFalse);
      expect(p.why, contains('fresh'));
      expect(p.path, isNot(startsWith(editor.path)));
      expect(p.port, isNull);
      p.port = 1234; // not kept: ignored
      expect(Directory(p.path).existsSync(), isTrue);
      await p.release(null);
      expect(Directory(p.path).existsSync(), isFalse);
      expect(
        Directory('${editor.path}/build/chrome_profile').existsSync(),
        isFalse,
      );
    });

    test('while another render holds it, a fresh profile is used', () async {
      // Given another process holding the kept profile's lock
      Directory('${editor.path}/build').createSync(recursive: true);
      final lock = '${editor.path}/build/chrome_profile.lock';
      final holder = await Process.start(_python!, [
        '-c',
        'import fcntl,sys\n'
            'f=open(sys.argv[1],"w")\n'
            'fcntl.lockf(f,fcntl.LOCK_EX)\n'
            'print("held",flush=True)\n'
            'sys.stdin.read()',
        lock,
      ]);
      await holder.stdout
          .transform(utf8.decoder)
          .firstWhere((s) => s.contains('held'));

      // When this render opens a profile
      final p = ChromeProfile.open(editor.path);

      // Then it gets a fresh one and says why
      expect(p.kept, isFalse);
      expect(p.why, contains('another render'));
      await p.release(null);

      // And once the other render lets go, the kept one is free again
      await holder.stdin.close();
      await holder.exitCode;
      final after = ChromeProfile.open(editor.path);
      expect(after.kept, isTrue);
      await after.release(null);
    }, skip: _python == null ? 'needs python3 to hold a lock' : false);

    test('a profile still open in a running Chrome is not shared', () async {
      // Given a kept profile whose SingletonLock names a live process
      final dir = Directory('${editor.path}/build/chrome_profile')
        ..createSync(recursive: true);
      Link('${dir.path}/SingletonLock').createSync('somehost-$pid');

      // When a render opens a profile
      final p = ChromeProfile.open(editor.path);

      // Then it uses a fresh one, naming the process
      expect(p.kept, isFalse);
      expect(p.why, contains('$pid'));
      await p.release(null);
    }, skip: Platform.isWindows ? 'Chrome keeps no link on Windows' : false);
  });

  group('chromeHolding', () {
    test('no lock, or one left by a Chrome that has gone, is free', () async {
      // Given a profile folder with no lock
      expect(chromeHolding(editor.path), isNull);

      // Given a lock naming a process that has ended
      final gone = await Process.start('true', []);
      await gone.exitCode;
      Link('${editor.path}/SingletonLock').createSync('somehost-${gone.pid}');

      // Then nothing holds it
      expect(chromeHolding(editor.path), isNull);
    }, skip: Platform.isWindows ? 'Chrome keeps no link on Windows' : false);
  });
}
