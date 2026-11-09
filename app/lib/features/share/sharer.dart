import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/formula_doc.dart';
import '../../core/share_codec.dart';

abstract class Sharer {
  /// Opens the system share sheet with a .chemcal file and a message
  /// carrying the same formula as a link.
  Future<void> shareFormula(FormulaDoc doc);

  /// Lets the user pick a file and returns its text, or null if cancelled.
  Future<String?> pickFileText();
}

class SystemSharer implements Sharer {
  @override
  Future<void> shareFormula(FormulaDoc doc) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${safeFileName(doc.name)}.chemcal');
    await file.writeAsString(encodeShareFile(doc));
    await SharePlus.instance.share(
      ShareParams(
        text: shareMessage(doc, encodeShareLink(doc)),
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
    return utf8.decode(await picked.readAsBytes(), allowMalformed: true);
  }
}
