import 'dart:async';

import 'package:chemcal/core/share_codec.dart';
import 'package:chemcal/features/share/sharer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads a small stream completely', () async {
    final text = await readCappedText(
      Stream.fromIterable(['hello '.codeUnits, 'world'.codeUnits]),
    );
    expect(text, 'hello world');
  });

  test('stops reading once the limit is passed', () async {
    var chunksRead = 0;
    Stream<List<int>> endless() async* {
      while (true) {
        chunksRead++;
        yield List.filled(64 * 1024, 65);
      }
    }

    await expectLater(
      readCappedText(endless()),
      throwsA(
        isA<ShareFormatException>().having(
          (e) => e.message,
          'message',
          contains('too large'),
        ),
      ),
    );
    // 256 KB limit / 64 KB chunks: it must stop after a handful, not run forever.
    expect(chunksRead, lessThan(10));
  });

  test('invalid UTF-8 does not throw', () async {
    final text = await readCappedText(Stream.value([0xff, 0xfe, 0x41]));
    expect(text, endsWith('A'));
  });
}
