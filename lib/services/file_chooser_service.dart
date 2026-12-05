import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'permission_service.dart';

/// Picks the files for a web page's `<input type="file">` on Android.
///
/// The Android WebView opens nothing for a file input unless the app supplies the files, so
/// without this, uploading photos to an event did nothing. Photos come from the system photo
/// picker and other files from the system file picker; neither needs a storage or media
/// permission. A page that asks for a live capture (`capture`) gets the camera.
/// iOS needs none of this: WKWebView shows its own picker.
class FileChooserService {
  FileChooserService({
    Future<List<XFile>> Function({required bool multiple})? pickImages,
    Future<XFile?> Function()? takePhoto,
    Future<List<XFile>> Function(List<file_selector.XTypeGroup> groups, {required bool multiple})?
        pickFiles,
    Future<bool> Function()? requestCamera,
  })  : _pickImages = pickImages ?? _systemPickImages,
        _takePhoto = takePhoto ?? _systemTakePhoto,
        _pickFiles = pickFiles ?? _systemPickFiles,
        _requestCamera = requestCamera ?? PermissionService.requestCamera;

  final Future<List<XFile>> Function({required bool multiple}) _pickImages;
  final Future<XFile?> Function() _takePhoto;
  final Future<List<XFile>> Function(
    List<file_selector.XTypeGroup> groups, {
    required bool multiple,
  }) _pickFiles;
  final Future<bool> Function() _requestCamera;

  static const Set<String> _imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'heic',
    'heif',
    'bmp',
    'avif',
  };

  /// Answers the WebView's file chooser with `file://` URIs of the chosen files; an empty list
  /// when the member cancels or picking fails, so the page sees "no file chosen".
  Future<List<String>> select(FileSelectorParams params) async {
    final multiple = params.mode == FileSelectorMode.openMultiple;
    try {
      final List<XFile> files;
      if (_acceptsOnlyImages(params.acceptTypes)) {
        if (params.isCaptureEnabled && await _requestCamera()) {
          final photo = await _takePhoto();
          files = photo == null ? [] : [photo];
        } else {
          files = await _pickImages(multiple: multiple);
        }
      } else {
        files = await _pickFiles(_typeGroups(params.acceptTypes), multiple: multiple);
      }
      return [for (final file in files) Uri.file(file.path).toString()];
    } catch (_) {
      return [];
    }
  }

  /// The WebView passes the input's `accept` list as given: MIME types (`image/*`), extensions
  /// (`.jpg`), or nothing at all.
  static List<String> _acceptTypes(List<String> acceptTypes) => [
        for (final entry in acceptTypes)
          for (final type in entry.split(','))
            if (type.trim().isNotEmpty) type.trim().toLowerCase(),
      ];

  static bool _acceptsOnlyImages(List<String> acceptTypes) {
    final types = _acceptTypes(acceptTypes);
    return types.isNotEmpty &&
        types.every(
          (type) =>
              type.startsWith('image/') ||
              (type.startsWith('.') && _imageExtensions.contains(type.substring(1))),
        );
  }

  static List<file_selector.XTypeGroup> _typeGroups(List<String> acceptTypes) {
    final types = _acceptTypes(acceptTypes);
    final mimeTypes = [
      for (final type in types)
        if (type.contains('/')) type,
    ];
    final extensions = [
      for (final type in types)
        if (type.startsWith('.')) type.substring(1),
    ];
    if (mimeTypes.isEmpty && extensions.isEmpty) return const [];
    return [
      file_selector.XTypeGroup(
        mimeTypes: mimeTypes.isEmpty ? null : mimeTypes,
        extensions: extensions.isEmpty ? null : extensions,
      ),
    ];
  }

  static Future<List<XFile>> _systemPickImages({required bool multiple}) async {
    // The photo picker, not the older gallery intent (image_picker's default on Android).
    final platform = ImagePickerPlatform.instance;
    if (platform is ImagePickerAndroid) platform.useAndroidPhotoPicker = true;
    final picker = ImagePicker();
    if (multiple) return picker.pickMultiImage();
    final image = await picker.pickImage(source: ImageSource.gallery);
    return image == null ? [] : [image];
  }

  static Future<XFile?> _systemTakePhoto() => ImagePicker().pickImage(source: ImageSource.camera);

  static Future<List<XFile>> _systemPickFiles(
    List<file_selector.XTypeGroup> groups, {
    required bool multiple,
  }) async {
    if (multiple) return file_selector.openFiles(acceptedTypeGroups: groups);
    final file = await file_selector.openFile(acceptedTypeGroups: groups);
    return file == null ? [] : [file];
  }
}
