import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the phone's share sheet for an image or a video a tracker page hands the app.
///
/// The WebView can't share files itself (no Web Share with files, no downloads), so the tracker
/// posts the file to the `TroopTrackerShare` JavaScript channel as JSON:
/// `{"image": "data:image/png;base64,...", "filename": "wrapped-2026.png", "title": "..."}`, or
/// `{"video": "data:video/mp4;base64,...", ...}` for a video. Instagram, Facebook and the rest
/// then offer "Add to story" from the sheet, and the phone offers to save it.
class ShareService {
  ShareService({
    Future<void> Function(ShareParams params)? share,
    Rect Function()? origin,
  })  : _share = share ?? _systemShare,
        _origin = origin ?? _screenCenter;

  /// The JavaScript channel tracker pages post to: `window.TroopTrackerShare.postMessage(...)`.
  static const String channel = 'TroopTrackerShare';

  /// The same channel under a second name, so a page can tell this app takes videos: app
  /// versions without it only share images.
  static const String videoChannel = 'TroopTrackerShareVideo';

  /// A story image is about 1 MB; anything far bigger isn't one of ours.
  static const int maxBytes = 15 * 1024 * 1024;

  /// A story video is a few MB.
  static const int maxVideoBytes = 50 * 1024 * 1024;

  static const Map<String, Map<String, String>> _types = {
    'image': {'image/png': 'png', 'image/jpeg': 'jpg'},
    'video': {'video/mp4': 'mp4', 'video/webm': 'webm'},
  };

  final Future<void> Function(ShareParams params) _share;
  final Rect Function() _origin;

  /// Shares the image or video in [message]; returns false, sharing nothing, when the message
  /// isn't one.
  Future<bool> shareFile(String message) async {
    final request = _parse(message);
    if (request == null) return false;

    try {
      await _share(
        ShareParams(
          files: [XFile.fromData(request.bytes, mimeType: request.type, name: request.filename)],
          fileNameOverrides: [request.filename],
          title: request.title,
          // iPads show the sheet as a popover and need somewhere to point it.
          sharePositionOrigin: _origin(),
        ),
      );
      return true;
    } catch (e) {
      debugPrint('[Share] failed: $e');
      return false;
    }
  }

  static _ShareRequest? _parse(String message) {
    try {
      final json = jsonDecode(message);
      if (json is! Map<String, dynamic>) return null;
      final kind = json.containsKey('video') ? 'video' : 'image';
      final data = json[kind];
      if (data is! String) return null;

      final match =
          RegExp(r'^data:([a-z]+/[a-z0-9.+-]+);base64,(.+)$', dotAll: true).firstMatch(data);
      final extension = _types[kind]![match?.group(1)];
      if (match == null || extension == null) return null;
      final limit = kind == 'video' ? maxVideoBytes : maxBytes;
      if (match.group(2)!.length > limit * 4 / 3) return null;

      return _ShareRequest(
        bytes: base64Decode(match.group(2)!),
        type: match.group(1)!,
        filename: _filename(json['filename'], extension),
        title: json['title'] is String ? json['title'] as String : null,
      );
    } on FormatException {
      return null;
    }
  }

  /// A plain file name with the right extension, whatever the page sent.
  static String _filename(Object? name, String extension) {
    final base = (name is String ? name : '')
        .replaceAll(RegExp(r'\.[A-Za-z0-9]+$'), '')
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final short = base.length > 60 ? base.substring(0, 60) : base;
    return '${short.isEmpty ? 'troop-tracker' : short}.$extension';
  }

  static Future<void> _systemShare(ShareParams params) => SharePlus.instance.share(params);

  static Rect _screenCenter() {
    final views = PlatformDispatcher.instance.views;
    if (views.isEmpty) return const Rect.fromLTWH(0, 0, 1, 1);
    final view = views.first;
    final size = view.physicalSize / view.devicePixelRatio;
    return Rect.fromCenter(center: size.center(Offset.zero), width: 1, height: 1);
  }
}

class _ShareRequest {
  const _ShareRequest({
    required this.bytes,
    required this.type,
    required this.filename,
    required this.title,
  });

  final Uint8List bytes;
  final String type;
  final String filename;
  final String? title;
}
