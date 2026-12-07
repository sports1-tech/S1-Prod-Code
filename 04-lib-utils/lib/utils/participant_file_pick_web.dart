// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

import 'participant_list_parser.dart';

class PickedParticipantFile {
  final String name;
  final List<int> bytes;

  const PickedParticipantFile({required this.name, required this.bytes});
}

/// Opens a device file picker for participant list files (CSV, Excel, Word, etc.).
Future<PickedParticipantFile?> pickParticipantListFile() async {
  final input = html.FileUploadInputElement()
    ..accept = '.csv,.txt,.tsv,.doc,.docx,.xls,.xlsx,.xlsm,.xltx,.xltm,.ods,'
        'text/csv,text/plain,text/tab-separated-values,'
        'application/vnd.ms-excel,'
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet,'
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document,'
        'application/msword,'
        'application/vnd.oasis.opendocument.spreadsheet';
  input.click();

  await input.onChange.first;
  final file = input.files?.first;
  if (file == null) return null;

  if (file.size > participantUploadMaxBytes) {
    throw StateError(
      'File must be under ${participantUploadMaxBytes ~/ (1024 * 1024)} MB',
    );
  }

  final reader = html.FileReader();
  final completer = Completer<PickedParticipantFile?>();
  reader.onLoad.listen((_) {
    final result = reader.result;
    if (result is ByteBuffer) {
      completer.complete(
        PickedParticipantFile(
          name: file.name,
          bytes: result.asUint8List(),
        ),
      );
    } else if (result is Uint8List) {
      completer.complete(
        PickedParticipantFile(name: file.name, bytes: result),
      );
    } else {
      completer.completeError(StateError('Could not read that file'));
    }
  });
  reader.onError.listen((_) {
    completer.completeError(StateError('Could not read that file'));
  });
  reader.readAsArrayBuffer(file);
  return completer.future;
}
