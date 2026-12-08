import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tt_mobile_app/controllers/notifications_controller.dart';
import 'package:tt_mobile_app/models/push_notification.dart';
import 'package:tt_mobile_app/models/troop_to_confirm.dart';

import '../support/fake_notification_api.dart';

void main() {
  late FakeNotificationApi api;
  late List<int> badges;
  late NotificationsController subject;
  late int notifications;
  final now = DateTime.utc(2026, 11, 19, 12);

  setUp(() {
    api = FakeNotificationApi([
      notification('1'),
      notification('2'),
      notification('3', readAt: DateTime.utc(2026, 11, 1)),
    ]);
    badges = [];
    subject = NotificationsController(
      api: api,
      updateBadge: (count) async => badges.add(count),
      now: () => now,
    );
    notifications = 0;
    subject.addListener(() => notifications++);
  });

  test('a refresh that finishes after the screen is gone does nothing', () async {
    api.fetchGate = Completer<void>();
    final future = subject.refresh();
    subject.dispose();

    api.fetchGate!.complete();
    await future;

    expect(subject.notifications, hasLength(3));
  });

  test('starts empty and not loading', () {
    expect(subject.notifications, isEmpty);
    expect(subject.isLoading, isFalse);
    expect(subject.unreadCount, 0);
  });

  test('refresh loads the inbox and sets the badge to the unread count', () async {
    final future = subject.refresh();
    expect(subject.isLoading, isTrue);
    await future;

    expect(subject.isLoading, isFalse);
    expect(subject.notifications.map((n) => n.id), ['1', '2', '3']);
    expect(subject.unreadCount, 2);
    expect(badges, [2]);
    expect(notifications, 2);
  });

  test('markRead marks it read on the tracker and here', () async {
    await subject.refresh();

    await subject.markRead(subject.notifications.first);

    expect(api.markedRead, ['1']);
    expect(subject.notifications.first.readAt, now);
    expect(subject.notifications[1].isUnread, isTrue);
    expect(subject.unreadCount, 1);
    expect(badges.last, 1);
  });

  test('markRead skips a notification that is already read', () async {
    await subject.refresh();
    final before = notifications;

    await subject.markRead(subject.notifications.last);

    expect(api.markedRead, isEmpty);
    expect(notifications, before);
  });

  test('clearAll empties the inbox on the tracker and here', () async {
    await subject.refresh();

    await subject.clearAll();

    expect(api.cleared, 1);
    expect(subject.notifications, isEmpty);
    expect(badges.last, 0);
  });

  test('clearForLogout empties the inbox here only', () async {
    await subject.refresh();

    await subject.clearForLogout();

    expect(api.cleared, 0);
    expect(subject.notifications, isEmpty);
    expect(badges.last, 0);
  });

  group('troops to confirm', () {
    setUp(() {
      api.inbox = [
        notification('1'),
        notification('r', reminder: true),
        notification('3', readAt: DateTime.utc(2026, 11, 1)),
      ];
      api.troopsToConfirm = [troop(10), troop(11)];
    });

    test('refresh loads them, hides the reminders and counts them in the badge', () async {
      await subject.refresh();

      expect(subject.troopsToConfirm.map((t) => t.id), [10, 11]);
      expect(subject.notifications.map((n) => n.id), ['1', '3']);
      expect(subject.unreadCount, 1);
      expect(subject.badgeCount, 3);
      expect(badges, [3]);
      expect(subject.isEmpty, isFalse);
    });

    test('a tracker that does not list them keeps the reminders', () async {
      api.troopsToConfirm = null;

      await subject.refresh();

      expect(subject.troopsToConfirm, isEmpty);
      expect(subject.notifications.map((n) => n.id), ['1', 'r', '3']);
      expect(badges, [2]);
    });

    test('only troops to confirm is not an empty inbox', () async {
      api.inbox = [];

      await subject.refresh();

      expect(subject.isEmpty, isFalse);
    });

    test('an answer removes the troop and lowers the badge', () async {
      await subject.refresh();

      final answer = await subject.confirmAttendance(subject.troopsToConfirm.first, attended: true);

      expect(answer!.message, 'Recorded');
      expect(api.answers, [(10, true)]);
      expect(subject.troopsToConfirm.map((t) => t.id), [11]);
      expect(badges.last, 2);
    });

    test('an answer that was not sent keeps the troop', () async {
      await subject.refresh();
      api.answer = null;

      final answer =
          await subject.confirmAttendance(subject.troopsToConfirm.first, attended: false);

      expect(answer, isNull);
      expect(subject.troopsToConfirm, hasLength(2));
    });

    test('a club to choose keeps the troop until it is chosen', () async {
      await subject.refresh();
      api.answer = const AttendanceAnswer(message: '', clubChoiceUrl: '/events/complete/10/x');

      final answer = await subject.confirmAttendance(subject.troopsToConfirm.first, attended: true);

      expect(answer!.clubChoiceUrl, '/events/complete/10/x');
      expect(subject.troopsToConfirm, hasLength(2));
    });

    test('clearAll keeps them, clearForLogout drops them', () async {
      await subject.refresh();

      await subject.clearAll();
      expect(subject.troopsToConfirm, hasLength(2));
      expect(badges.last, 2);

      await subject.clearForLogout();
      expect(subject.troopsToConfirm, isEmpty);
      expect(badges.last, 0);
    });
  });

  test('a device without badge support still refreshes', () async {
    subject = NotificationsController(
      api: api,
      updateBadge: (_) async => throw UnsupportedError('no badges'),
    );

    await subject.refresh();

    expect(subject.notifications, hasLength(3));
  });

  test('builds its real dependencies by default', () {
    expect(NotificationsController(), isA<NotificationsController>());
  });
}

PushNotification notification(String id, {DateTime? readAt, bool reminder = false}) =>
    PushNotification(
      id: id,
      title: 'Title $id',
      body: 'Body $id',
      url: '/events/$id',
      readAt: readAt,
      createdAt: DateTime.utc(2026, 11, 1),
      isAttendanceReminder: reminder,
    );

TroopToConfirm troop(int id) => TroopToConfirm(
      id: id,
      eventName: 'Event $id',
      shiftTime: '9:00 AM – 1:00 PM',
      url: '/events/details/$id',
    );
