import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tt_mobile_app/services/share_service.dart';

void main() {
  final png = base64Encode([137, 80, 78, 71, 1, 2, 3]);
  late List<ShareParams> shared;
  late ShareService subject;

  String message(Map<String, Object?> json) => jsonEncode(json);

  setUp(() {
    shared = [];
    subject = ShareService(
      share: (params) async => shared.add(params),
      origin: () => const Rect.fromLTWH(10, 20, 1, 1),
    );
  });

  test('opens the share sheet with the image, its name and title', () async {
    final ok = await subject.shareFile(
      message({
        'image': 'data:image/png;base64,$png',
        'filename': 'wrapped-2026.png',
        'title': '2026 Wrapped'
      }),
    );

    expect(ok, isTrue);
    expect(shared, hasLength(1));
    final params = shared.single;
    expect(params.title, '2026 Wrapped');
    expect(params.fileNameOverrides, ['wrapped-2026.png']);
    expect(params.files!.single.mimeType, 'image/png');
    expect(await params.files!.single.readAsBytes(), [137, 80, 78, 71, 1, 2, 3]);
    expect(params.sharePositionOrigin, const Rect.fromLTWH(10, 20, 1, 1));
  });

  test('gives the file a plain name with the right extension', () async {
    await subject.shareFile(
        message({'image': 'data:image/jpeg;base64,$png', 'filename': '../../etc/x y.exe'}));
    await subject.shareFile(message({'image': 'data:image/png;base64,$png'}));

    expect(shared[0].fileNameOverrides, ['etc-x-y.jpg']);
    expect(shared[1].fileNameOverrides, ['troop-tracker.png']);
    expect(shared[1].title, isNull);
  });

  test('ignores anything that is not an image', () async {
    final messages = [
      'not json',
      '[]',
      message({'filename': 'x.png'}),
      message({'image': 'https://example.test/x.png'}),
      message({'image': 'data:text/html;base64,$png'}),
      message({'image': 'data:image/svg+xml;base64,$png'}),
      message({'image': 'data:image/png;base64,***'}),
    ];

    for (final m in messages) {
      expect(await subject.shareFile(m), isFalse, reason: m);
    }
    expect(shared, isEmpty);
  });

  test('opens the share sheet with a video', () async {
    final ok = await subject.shareFile(
      message({'video': 'data:video/mp4;base64,$png', 'filename': 'wrapped-2026.mp4'}),
    );

    expect(ok, isTrue);
    expect(shared.single.fileNameOverrides, ['wrapped-2026.mp4']);
    expect(shared.single.files!.single.mimeType, 'video/mp4');
  });

  test('takes only video types as a video, and images only as an image', () async {
    final messages = [
      message({'video': 'data:image/png;base64,$png'}),
      message({'image': 'data:video/mp4;base64,$png'}),
      message({'video': 'data:video/x-msvideo;base64,$png'}),
    ];

    for (final m in messages) {
      expect(await subject.shareFile(m), isFalse, reason: m);
    }
    expect(shared, isEmpty);
  });

  test('says so when the share sheet fails', () async {
    final failing = ShareService(share: (_) async => throw Exception('no sheet'));

    expect(await failing.shareFile(message({'image': 'data:image/png;base64,$png'})), isFalse);
  });
}
