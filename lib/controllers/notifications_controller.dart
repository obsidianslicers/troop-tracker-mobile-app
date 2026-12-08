import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:flutter/foundation.dart';

import '../models/push_notification.dart';
import '../models/troop_to_confirm.dart';
import '../services/notification_api_service.dart';

/// The notification inbox shown on the Notifications tab, with the troops
/// still waiting for "did you make it?" pinned above it. Keeps the app icon
/// badge in step with what needs the trooper's attention.
class NotificationsController extends ChangeNotifier {
  NotificationsController({
    NotificationApiService? api,
    Future<void> Function(int count)? updateBadge,
    DateTime Function()? now,
  })  : _api = api ?? NotificationApiService(),
        _updateBadge = updateBadge ?? AppBadgePlus.updateBadge,
        _now = now ?? DateTime.now;

  final NotificationApiService _api;
  final Future<void> Function(int count) _updateBadge;
  final DateTime Function() _now;

  List<PushNotification> _notifications = [];
  List<TroopToConfirm>? _troopsToConfirm;
  bool _isLoading = false;

  /// The inbox. Attendance reminders are left out when their troops are
  /// listed in [troopsToConfirm], as the tracker's bell does.
  List<PushNotification> get notifications => _troopsToConfirm == null
      ? _notifications
      : _notifications.where((n) => !n.isAttendanceReminder).toList();

  List<TroopToConfirm> get troopsToConfirm => _troopsToConfirm ?? const [];
  bool get isLoading => _isLoading;
  bool get isEmpty => notifications.isEmpty && troopsToConfirm.isEmpty;
  int get unreadCount => notifications.where((n) => n.isUnread).length;

  /// Unread notifications plus troops to confirm: the app icon and tab badge.
  int get badgeCount => unreadCount + troopsToConfirm.length;

  Future<void> refresh() async {
    _isLoading = true;
    notifyListeners();
    final (notifications, troops) = await (_api.fetchAll(), _api.fetchTroopsToConfirm()).wait;
    _notifications = notifications;
    _troopsToConfirm = troops;
    _isLoading = false;
    await _syncBadge();
    notifyListeners();
  }

  Future<void> markRead(PushNotification notification) async {
    if (!notification.isUnread) return;
    await _api.markRead(notification.id);
    final readAt = _now();
    _notifications = _notifications
        .map((n) => n.id == notification.id ? n.copyWith(readAt: readAt) : n)
        .toList();
    await _syncBadge();
    notifyListeners();
  }

  /// Answers "did you make it?". The troop leaves the list unless the answer
  /// couldn't be sent, or the trooper still has to pick a club on the
  /// returned page.
  Future<AttendanceAnswer?> confirmAttendance(TroopToConfirm troop,
      {required bool attended}) async {
    final answer = await _api.confirmAttendance(troop.id, attended: attended);
    if (answer == null || answer.clubChoiceUrl != null) return answer;
    _troopsToConfirm = troopsToConfirm.where((t) => t.id != troop.id).toList();
    await _syncBadge();
    notifyListeners();
    return answer;
  }

  /// Clears the notifications. Troops to confirm stay until they're answered.
  Future<void> clearAll() async {
    await _api.clearAll();
    _notifications = [];
    await _syncBadge();
    notifyListeners();
  }

  Future<void> clearForLogout() async {
    _notifications = [];
    _troopsToConfirm = null;
    await _syncBadge();
    notifyListeners();
  }

  bool _isDisposed = false;

  // A load still in flight when the screen goes away finishes quietly.
  @override
  void notifyListeners() {
    if (!_isDisposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  // A device without badge support must not break the inbox.
  Future<void> _syncBadge() async {
    try {
      await _updateBadge(badgeCount);
    } catch (e) {
      debugPrint('[Badge] update failed: $e');
    }
  }
}
