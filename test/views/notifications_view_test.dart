import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tt_mobile_app/controllers/notifications_controller.dart';
import 'package:tt_mobile_app/controllers/webview_controller.dart';
import 'package:tt_mobile_app/models/push_notification.dart';
import 'package:tt_mobile_app/models/troop_to_confirm.dart';
import 'package:tt_mobile_app/views/notifications_view.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../support/fake_notification_api.dart';
import '../support/fake_webview_platform.dart';
import '../support/pump_app.dart';
import '../support/test_env.dart';

void main() {
  late FakeWebViewPlatform platform;
  late WebviewController webview;
  late FakeNotificationApi api;
  late NotificationsController controller;
  late int trackerVisits;

  setUp(() {
    loadTestEnv();
    WebViewPlatform.instance = platform = FakeWebViewPlatform();
    webview = WebviewController()..initialize();
    api = FakeNotificationApi();
    controller = NotificationsController(api: api, updateBadge: (_) async {});
    trackerVisits = 0;
  });

  tearDown(() {
    webview.dispose();
    controller.dispose();
  });

  Future<void> pumpView(WidgetTester tester) async {
    await pumpInApp(
      tester,
      NotificationsView(
        controller: controller,
        webviewController: webview,
        onNavigateToTracker: () => trackerVisits++,
      ),
    );
    await tester.pump();
  }

  Future<void> signIn(bool signedIn) async {
    platform.controller.authStateResult = '$signedIn';
    await platform.controller.finishPage(testTrackerUrl);
  }

  testWidgets('asks a signed-out trooper to sign in, without loading', (tester) async {
    await signIn(false);
    await pumpView(tester);

    expect(find.text('Sign in to view notifications'), findsOneWidget);
    expect(api.fetches, 0);

    await tester.tap(find.text('Go to Sign In'));
    expect(trackerVisits, 1);
  });

  testWidgets('loads the inbox when opened', (tester) async {
    api.inbox = [notification('1', title: 'Troop posted')];

    await pumpView(tester);

    expect(api.fetches, 1);
    expect(find.text('Troop posted'), findsOneWidget);
  });

  testWidgets('shows a spinner while the first load runs', (tester) async {
    final gate = api.fetchGate = Completer<void>();
    await pumpView(tester);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    gate.complete();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('shows an empty inbox with a refresh button', (tester) async {
    await pumpView(tester);

    expect(find.text('No notifications yet'), findsOneWidget);

    api.inbox = [notification('1', title: 'New troop')];
    await tester.tap(find.text('Refresh'));
    await tester.pump();

    expect(find.text('New troop'), findsOneWidget);
  });

  testWidgets('shows unread notifications in bold with their age', (tester) async {
    final now = DateTime.now();
    api.inbox = [
      notification('1', title: 'Just now', createdAt: now),
      notification('2', title: 'Minutes', createdAt: now.subtract(const Duration(minutes: 5))),
      notification('3', title: 'Hours', createdAt: now.subtract(const Duration(hours: 3))),
      notification(
        '4',
        title: 'Days',
        createdAt: now.subtract(const Duration(days: 2)),
        readAt: now,
      ),
    ];

    await pumpView(tester);

    expect(find.text('just now'), findsOneWidget);
    expect(find.text('5m ago'), findsOneWidget);
    expect(find.text('3h ago'), findsOneWidget);
    expect(find.text('2d ago'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Just now')).style!.fontWeight, FontWeight.bold);
    expect(tester.widget<Text>(find.text('Days')).style!.fontWeight, FontWeight.normal);
    expect(find.byIcon(Icons.notifications_rounded), findsNWidgets(3));
    expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
  });

  testWidgets('tapping a notification marks it read and opens its page', (tester) async {
    api.inbox = [notification('7', title: 'Troop update', url: 'events/7')];
    await pumpView(tester);

    await tester.tap(find.text('Troop update'));
    await tester.pump();

    expect(api.markedRead, ['7']);
    expect(platform.controller.loadedUrls.last, 'https://tracker.example.org/events/7');
    expect(trackerVisits, 1);
  });

  testWidgets('Clear all asks first, and Cancel keeps the inbox', (tester) async {
    api.inbox = [notification('1', title: 'Keep me')];
    await pumpView(tester);

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.text('Delete all notifications?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(api.cleared, 0);
    expect(find.text('Keep me'), findsOneWidget);
  });

  testWidgets('Clear all empties the inbox once confirmed', (tester) async {
    api.inbox = [notification('1', title: 'Delete me')];
    await pumpView(tester);

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    expect(api.cleared, 1);
    expect(find.text('No notifications yet'), findsOneWidget);
  });

  group('did you make it?', () {
    setUp(() {
      api.troopsToConfirm = [
        troop(10, eventName: 'Holiday Parade'),
        troop(11, eventName: 'Comic Con'),
      ];
      api.inbox = [
        notification('r', title: 'Did you make it?', reminder: true),
        notification('1', title: 'Troop posted'),
      ];
    });

    testWidgets('pins the troops with their answers above the inbox', (tester) async {
      await pumpView(tester);

      expect(find.text('Holiday Parade'), findsOneWidget);
      expect(find.text('Comic Con'), findsOneWidget);
      expect(find.text('Made It'), findsNWidgets(2));
      expect(find.text('Missed It'), findsNWidgets(2));
      expect(find.text('Troop posted'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Comic Con')).dy,
        lessThan(tester.getTopLeft(find.text('Troop posted')).dy),
      );
      // the reminder's troop is listed with its answers instead
      expect(find.text('Did you make it?'), findsOneWidget);
      expect(find.text('Body r'), findsNothing);
    });

    testWidgets("Made It and Missed It use the tracker's green and red", (tester) async {
      await pumpView(tester);

      Color? colorOf(String label) => tester
          .widget<OutlinedButton>(
            find.ancestor(of: find.text(label).first, matching: find.byType(OutlinedButton)),
          )
          .style
          ?.foregroundColor
          ?.resolve({});

      expect(colorOf('Made It'), const Color(0xFF00BC8C));
      expect(colorOf('Missed It'), const Color(0xFFE74C3C));
    });

    testWidgets('Made It sends the answer, drops the troop and shows the message', (tester) async {
      api.answer = const AttendanceAnswer(message: 'The Empire salutes you.');
      await pumpView(tester);

      await tester.tap(find.text('Made It').first);
      await tester.pump();

      expect(api.answers, [(10, true)]);
      expect(find.text('Holiday Parade'), findsNothing);
      expect(find.text('Comic Con'), findsOneWidget);
      expect(find.text('The Empire salutes you.'), findsOneWidget);
      expect(trackerVisits, 0);
    });

    testWidgets('Missed It sends the other answer', (tester) async {
      await pumpView(tester);

      await tester.tap(find.text('Missed It').last);
      await tester.pump();

      expect(api.answers, [(11, false)]);
      expect(find.text('Comic Con'), findsNothing);
    });

    testWidgets('the buttons wait while an answer is being sent', (tester) async {
      final gate = api.answerGate = Completer<void>();
      await pumpView(tester);

      await tester.tap(find.text('Made It').first);
      await tester.pump();
      await tester.tap(find.text('Missed It').first);
      await tester.pump();

      expect(api.answers, [(10, true)]);

      gate.complete();
      await tester.pump();
    });

    testWidgets('an answer that was not sent keeps the troop and says so', (tester) async {
      api.answer = null;
      await pumpView(tester);

      await tester.tap(find.text('Made It').first);
      await tester.pump();

      expect(find.text('Holiday Parade'), findsOneWidget);
      expect(find.textContaining("Your answer wasn't sent"), findsOneWidget);

      // and the buttons work again
      api.answer = const AttendanceAnswer(message: 'Logged');
      await tester.tap(find.text('Made It').first);
      await tester.pump();
      expect(api.answers, hasLength(2));
    });

    testWidgets('a club to choose opens the club choice page', (tester) async {
      api.answer = const AttendanceAnswer(message: '', clubChoiceUrl: '/events/complete/10/x');
      await pumpView(tester);

      await tester.tap(find.text('Made It').first);
      await tester.pump();

      expect(
          platform.controller.loadedUrls.last, 'https://tracker.example.org/events/complete/10/x');
      expect(trackerVisits, 1);
      expect(find.text('Holiday Parade'), findsOneWidget);
    });

    testWidgets('tapping a troop opens its event', (tester) async {
      await pumpView(tester);

      await tester.tap(find.text('Holiday Parade'));
      await tester.pump();

      expect(platform.controller.loadedUrls.last, 'https://tracker.example.org/events/details/10');
      expect(trackerVisits, 1);
      expect(api.answers, isEmpty);
    });

    testWidgets('troops alone are not an empty inbox, and Clear all is hidden', (tester) async {
      api.inbox = [];
      await pumpView(tester);

      expect(find.text('Holiday Parade'), findsOneWidget);
      expect(find.text('No notifications yet'), findsNothing);
      expect(find.text('Clear all'), findsNothing);
    });
  });

  testWidgets('pull to refresh reloads the inbox', (tester) async {
    api.inbox = [notification('1')];
    await pumpView(tester);

    await tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();

    expect(api.fetches, 2);
  });

  group('screen width', () {
    Future<void> pumpAt(WidgetTester tester, Size logicalSize) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = logicalSize;
      addTearDown(tester.view.reset);
      api.inbox = [notification('1', title: 'Troop posted')];
      api.troopsToConfirm = [troop(10, eventName: 'Holiday Parade')];
      await pumpView(tester);
    }

    testWidgets('keeps the inbox in a centered column on a tablet', (tester) async {
      await pumpAt(tester, const Size(1032, 1376));

      final made = tester.getRect(find.widgetWithText(OutlinedButton, 'Made It'));
      final missed = tester.getRect(find.widgetWithText(OutlinedButton, 'Missed It'));
      final tile = tester.getRect(find.widgetWithText(ListTile, 'Troop posted'));
      final column = made.expandToInclude(missed).expandToInclude(tile);

      expect(column.width, lessThanOrEqualTo(640));
      expect(column.center.dx, closeTo(1032 / 2, 1));
    });

    testWidgets('uses the whole width on a phone', (tester) async {
      await pumpAt(tester, const Size(390, 844));

      final tile = tester.getRect(find.widgetWithText(ListTile, 'Troop posted'));

      expect(tile.width, 390);
    });
  });
}

PushNotification notification(
  String id, {
  String? title,
  String? url,
  DateTime? createdAt,
  DateTime? readAt,
  bool reminder = false,
}) =>
    PushNotification(
      id: id,
      title: title ?? 'Title $id',
      body: 'Body $id',
      url: url ?? '/events/$id',
      readAt: readAt,
      createdAt: createdAt ?? DateTime.now(),
      isAttendanceReminder: reminder,
    );

TroopToConfirm troop(int id, {String? eventName}) => TroopToConfirm(
      id: id,
      eventName: eventName ?? 'Event $id',
      shiftTime: '9:00 AM – 1:00 PM',
      url: '/events/details/$id',
    );
