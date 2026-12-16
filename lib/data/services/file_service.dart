import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/utils/app_failure.dart';

class PickedWorkbook {
  const PickedWorkbook({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;
}

/// Picking an `.xlsx` to import and handing an exported one to the share sheet.
class FileService {
  const FileService._();

  static const _pptxMimeType =
      'application/vnd.openxmlformats-officedocument.presentationml.presentation';
  static const _xlsxMimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  /// Returns null when the user dismisses the picker.
  static Future<PickedWorkbook?> pickWorkbook() async {
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: AppStrings.pickFile,
        type: FileType.custom,
        allowedExtensions: const <String>['xlsx'],
      );
      if (file == null) return null;

      // Read through the picker rather than the path: on iOS and Android the
      // file often lives behind a content URI the app cannot open directly.
      final bytes = await file.readAsBytes();
      return PickedWorkbook(name: file.name, bytes: bytes);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Opens the share sheet so the exported file can be mailed, saved, or opened
  /// in Excel.
  ///
  /// The bytes are handed over directly rather than written here first:
  /// share_plus stages its own temporary copy on Android and iOS, which keeps
  /// this free of platform-specific file handling.
  static Future<void> saveAndShare({
    required String fileName,
    required List<int> bytes,
    String? shareText,
    String mimeType = _xlsxMimeType,
  }) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[
            XFile.fromData(
              Uint8List.fromList(bytes),
              name: fileName,
              mimeType: mimeType,
            ),
          ],
          // cross_file ignores the name of an in-memory file off the web.
          fileNameOverrides: <String>[fileName],
          // No caption or subject: iPhone WhatsApp failed to send a file that
          // came with text ("Couldn't send message"); the file name already
          // says what it is.
        ),
      );
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Hands a PowerPoint to the share sheet.
  static Future<void> saveAndSharePptx({
    required String name,
    required List<int> bytes,
  }) =>
      saveAndShare(
        fileName: '${_safe(name)}.pptx',
        bytes: bytes,
        mimeType: _pptxMimeType,
      );

  /// Hands a PDF to the share sheet (the browser downloads it).
  static Future<void> saveAndSharePdf({
    required String fileName,
    required Uint8List bytes,
  }) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[
            XFile.fromData(bytes, name: fileName, mimeType: 'application/pdf'),
          ],
          fileNameOverrides: <String>[fileName],
        ),
      );
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Hands a contacts file (`.vcf`) to the share sheet; the phone then offers
  /// to add every card in it to its contacts.
  static Future<void> saveAndShareVCard({
    required String fileName,
    required String text,
  }) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[
            XFile.fromData(
              Uint8List.fromList(utf8.encode(text)),
              name: fileName,
              mimeType: 'text/vcard',
            ),
          ],
          fileNameOverrides: <String>[fileName],
        ),
      );
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// `اسم الملف.xlsx`, safe for every platform. No export date in the name
  /// (owner's choice): the name says what the file holds, and a Saturday or
  /// month in it is the data's own date.
  static String xlsxName(String base) => '${_safe(base)}.xlsx';

  static String _safe(String base) =>
      base.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();
}
