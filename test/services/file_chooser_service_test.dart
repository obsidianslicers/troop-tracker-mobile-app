import 'package:file_selector/file_selector.dart' show XTypeGroup;
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tt_mobile_app/services/file_chooser_service.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

void main() {
  late List<String> calls;
  late List<XFile> images;
  late XFile? photo;
  late List<XFile> files;
  late bool cameraGranted;
  late List<XTypeGroup>? fileGroups;
  late bool? multipleAsked;
  Object? pickError;
  late FileChooserService subject;

  setUp(() {
    calls = [];
    images = [XFile('/cache/a/troop.jpg')];
    photo = XFile('/cache/b/camera.jpg');
    files = [XFile('/cache/c/plugin.zip')];
    cameraGranted = true;
    fileGroups = null;
    multipleAsked = null;
    pickError = null;
    subject = FileChooserService(
      pickImages: ({required bool multiple}) async {
        calls.add('images');
        multipleAsked = multiple;
        if (pickError != null) throw pickError!;
        return images;
      },
      takePhoto: () async {
        calls.add('camera');
        return photo;
      },
      pickFiles: (groups, {required bool multiple}) async {
        calls.add('files');
        fileGroups = groups;
        multipleAsked = multiple;
        return files;
      },
      requestCamera: () async {
        calls.add('camera permission');
        return cameraGranted;
      },
    );
  });

  FileSelectorParams params(
    List<String> acceptTypes, {
    FileSelectorMode mode = FileSelectorMode.open,
    bool capture = false,
  }) =>
      FileSelectorParams(isCaptureEnabled: capture, acceptTypes: acceptTypes, mode: mode);

  test('an image input opens the photo picker and returns file URIs', () async {
    expect(await subject.select(params(['image/*'])), ['file:///cache/a/troop.jpg']);
    expect(calls, ['images']);
    expect(multipleAsked, isFalse);
  });

  test('an input listing image extensions, like the event photo upload, opens the photo picker',
      () async {
    images = [XFile('/cache/a/one.jpg'), XFile('/cache/a/two.heic')];

    final uris = await subject.select(
      params(['.jpg,.jpeg,.png,.webp,.heic,.heif'], mode: FileSelectorMode.openMultiple),
    );

    expect(uris, ['file:///cache/a/one.jpg', 'file:///cache/a/two.heic']);
    expect(calls, ['images']);
    expect(multipleAsked, isTrue);
  });

  test('an input that accepts anything opens the file picker with no filter', () async {
    expect(await subject.select(params([])), ['file:///cache/c/plugin.zip']);
    expect(calls, ['files']);
    expect(fileGroups, isEmpty);
  });

  test('a non-image input opens the file picker filtered to its types', () async {
    await subject.select(params(['.zip', 'application/zip'], mode: FileSelectorMode.openMultiple));

    expect(calls, ['files']);
    expect(multipleAsked, isTrue);
    expect(fileGroups!.single.extensions, ['zip']);
    expect(fileGroups!.single.mimeTypes, ['application/zip']);
  });

  test('an input that mixes images and other files opens the file picker', () async {
    await subject.select(params(['image/*', 'application/pdf']));

    expect(calls, ['files']);
  });

  test('an image input that asks for a capture opens the camera', () async {
    expect(await subject.select(params(['image/*'], capture: true)), [
      'file:///cache/b/camera.jpg',
    ]);
    expect(calls, ['camera permission', 'camera']);
  });

  test('without the camera permission a capture falls back to the photo picker', () async {
    cameraGranted = false;

    await subject.select(params(['image/*'], capture: true));

    expect(calls, ['camera permission', 'images']);
  });

  test('cancelling returns no files', () async {
    images = [];
    expect(await subject.select(params(['image/*'])), isEmpty);

    photo = null;
    expect(await subject.select(params(['image/*'], capture: true)), isEmpty);
  });

  test('a picker error returns no files instead of breaking the page', () async {
    pickError = Exception('picker went away');

    expect(await subject.select(params(['image/*'])), isEmpty);
  });
}
