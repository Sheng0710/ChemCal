import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/formula_doc.dart';
import '../../core/share_codec.dart';

abstract class Sharer {
  /// Opens the system share sheet with a message carrying the formula as a
  /// link. No file is attached: a tapped link opens ChemCal or offers the
  /// download, while a tapped file (chat apps often rename it .bin) can do
  /// neither.
  Future<void> shareFormula(FormulaDoc doc);

  /// Opens the share sheet with the formula as a .chemcal file, for apps
  /// that strip links or for keeping a copy.
  Future<void> shareFile(FormulaDoc doc);

  /// Lets the user pick a file and returns its text, or null if cancelled.
  Future<String?> pickFileText();
}

class SystemSharer implements Sharer {
  @override
  Future<void> shareFormula(FormulaDoc doc) => SharePlus.instance.share(
    ShareParams(
      text: shareMessage(doc, encodeShareLink(doc)),
      subject: 'ChemCal formula: ${doc.name}',
    ),
  );

  @override
  Future<void> shareFile(FormulaDoc doc) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${safeFileName(doc.name)}.chemcal');
    await file.writeAsString(encodeShareFile(doc));
    await SharePlus.instance.share(
      ShareParams(
        subject: 'ChemCal formula: ${doc.name}',
        files: [XFile(file.path, mimeType: chemcalMimeType)],
      ),
    );
  }

  @override
  Future<String?> pickFileText() async {
    final picked = await FilePicker.pickFile(type: FileType.any);
    if (picked == null) return null;
    final length = await picked.length();
    if (length != null && length > maxShareBytes) {
      throw const ShareFormatException(
        'This file is too large to be a ChemCal formula.',
      );
    }
    // The length is not always known (some providers report none), so read
    // as a stream and stop at the limit rather than loading, say, a video.
    return readCappedText(picked.readAsByteStream());
  }
}

/// Reads [bytes] as UTF-8 text, stopping with a [ShareFormatException] as
/// soon as more than [maxShareBytes] have arrived.
Future<String> readCappedText(Stream<List<int>> bytes) async {
  final buffer = BytesBuilder(copy: false);
  await for (final chunk in bytes) {
    buffer.add(chunk);
    if (buffer.length > maxShareBytes) {
      throw const ShareFormatException(
        'This file is too large to be a ChemCal formula.',
      );
    }
  }
  return utf8.decode(buffer.takeBytes(), allowMalformed: true);
}
