import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Apps built with the iOS 27 SDK crash on launch unless they adopt the UIScene
// lifecycle, so these guard the native setup that unit tests can't otherwise reach.
void main() {
  final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
  final appDelegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();

  test('Info.plist declares the scene manifest under its real key', () {
    expect(infoPlist, contains('<key>UIApplicationSceneManifest</key>'));
    expect(infoPlist, isNot(contains('<key>_UIApplicationSceneManifest</key>')));
    expect(infoPlist, contains('<string>FlutterSceneDelegate</string>'));
  });

  test('plugins register with the implicit engine, not the app delegate', () {
    expect(appDelegate, contains('FlutterImplicitEngineDelegate'));
    expect(
      appDelegate,
      contains('GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)'),
    );
    expect(appDelegate, isNot(contains('GeneratedPluginRegistrant.register(with: self)')));
  });

  test('the notification delegate is set before launch completes', () {
    expect(
        appDelegate, contains('FLTFirebaseMessagingPlugin.configureNotificationCenterDelegate()'));
  });
}
