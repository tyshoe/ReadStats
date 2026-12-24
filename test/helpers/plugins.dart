import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers the file picker with the file at [path], as if chosen.
void pickFile(String path) => FilePicker.platform = _Picks(path);

class _Picks extends FilePicker {
  _Picks(this._path);
  final String _path;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult([PlatformFile(name: 'chosen', size: 0, path: _path)]);

  @override
  Future<bool?> clearTemporaryFiles() async => true;
}

/// Answers the share sheet as shared.
void acceptShares() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/share'),
    (call) async => 'shared',
  );
}
