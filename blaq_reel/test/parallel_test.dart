import 'package:blaq_reel/cli/parallel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Given a format list, then it is split, trimmed and kept in order', () {
    expect(splitFormats(''), isEmpty);
    expect(splitFormats('wide'), ['wide']);
    expect(splitFormats('vertical, wide'), ['vertical', 'wide']);
    expect(splitFormats('wide,wide,vertical'), ['wide', 'vertical']);
    expect(splitFormats('all'), ['vertical', 'wide', 'square', 'portrait']);
    expect(() => splitFormats('wide,tall'), throwsFormatException);
  });

  test('Given a core count, then the default jobs are one to three', () {
    expect(defaultJobs(2), 1);
    expect(defaultJobs(4), 2);
    expect(defaultJobs(10), 2);
    expect(defaultJobs(12), 3);
    expect(defaultJobs(64), 3);
  });

  test('Given formats and jobs, then they are shared out round the table '
      'and never into more processes than formats', () {
    expect(partitionFormats(['vertical', 'wide'], 2), [
      ['vertical'],
      ['wide'],
    ]);
    expect(partitionFormats(['vertical', 'wide', 'square', 'portrait'], 2), [
      ['vertical', 'square'],
      ['wide', 'portrait'],
    ]);
    expect(partitionFormats(['wide'], 3), [
      ['wide'],
    ]);
    expect(partitionFormats(['wide', 'vertical'], 0), [
      ['wide', 'vertical'],
    ]);
  });
}
