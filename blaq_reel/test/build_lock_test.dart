import 'dart:io';

import 'package:blaq_reel/cli/build_lock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('blaq_reel_build'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('given a build holding the lock, when a second asks for it, then it '
      'waits, says so, and takes it once the first lets go', () async {
    // Given a first build holding the lock
    final path = '${tmp.path}/out/build/.building-profile';
    final first = await BuildLock.take(path);
    expect(BuildLock.holderOf(path), pid);

    // When a second asks for it
    final said = <String>[];
    var taken = false;
    final second =
        BuildLock.take(
          path,
          waiting: said.add,
          poll: const Duration(milliseconds: 20),
        ).then((l) {
          taken = true;
          return l;
        });
    await Future<void>.delayed(const Duration(milliseconds: 150));

    // Then it waits, and says so
    expect(taken, isFalse);
    expect(said.single, startsWith('waiting for the build already running'));

    // And takes it when the first lets go
    first.release();
    final lock = await second.timeout(const Duration(seconds: 5));
    expect(taken, isTrue);
    lock.release();
    expect(Directory(path).existsSync(), isFalse);
  });

  test('given a lock left by a build that was stopped, then the next build '
      'takes it over at once', () async {
    // Given a lock whose process is gone
    final path = '${tmp.path}/.building-profile';
    Directory(path).createSync(recursive: true);
    final gone = await Process.start('true', []);
    await gone.exitCode;
    File('$path/pid').writeAsStringSync('${gone.pid}\n');

    // When a build asks for it
    final lock = await BuildLock.take(
      path,
      poll: const Duration(milliseconds: 20),
    ).timeout(const Duration(seconds: 5));

    // Then it holds it
    expect(BuildLock.holderOf(path), pid);
    lock.release();
  });

  test('given a build running in another process, when the build is '
      'wanted, then it waits until that build lets go, without taking the '
      'lock', () async {
    // Given another process holding the lock
    final path = '${tmp.path}/.building-profile';
    final builder = await Process.start('sleep', ['30']);
    Directory(path).createSync(recursive: true);
    File('$path/pid').writeAsStringSync('${builder.pid}\n');

    // When something that uses the build waits on it
    var through = false;
    final waiting = BuildLock.waitWhileHeld(
      path,
      poll: const Duration(milliseconds: 20),
    ).then((_) => through = true);
    await Future<void>.delayed(const Duration(milliseconds: 150));

    // Then it waits, and goes on once the build is done
    expect(through, isFalse);
    Directory(path).deleteSync(recursive: true);
    builder.kill();
    await waiting.timeout(const Duration(seconds: 5));
    expect(through, isTrue);
  });
}
