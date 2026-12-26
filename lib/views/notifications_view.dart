import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../controllers/notifications_controller.dart';
import '../controllers/webview_controller.dart';
import '../models/push_notification.dart';
import '../models/troop_to_confirm.dart';

class NotificationsView extends StatefulWidget {
  final NotificationsController controller;
  final WebviewController webviewController;
  final VoidCallback onNavigateToTracker;

  const NotificationsView({
    super.key,
    required this.controller,
    required this.webviewController,
    required this.onNavigateToTracker,
  });

  @override
  State<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<NotificationsView> {
  @override
  void initState() {
    super.initState();
    if (widget.webviewController.isLoggedIn != false) unawaited(widget.controller.refresh());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, widget.webviewController]),
      builder: (context, _) {
        if (widget.webviewController.isLoggedIn == false) {
          return _SignInPrompt(onSignIn: widget.onNavigateToTracker);
        }

        final ctrl = widget.controller;

        if (ctrl.isLoading && ctrl.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        if (ctrl.isEmpty) {
          return _EmptyState(onRefresh: ctrl.refresh);
        }

        final notifications = ctrl.notifications;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: RefreshIndicator(
              onRefresh: ctrl.refresh,
              child: ListView(
                children: [
                  if (ctrl.troopsToConfirm.isNotEmpty) ...[
                    const _SectionHeader('Did you make it?'),
                    for (final troop in ctrl.troopsToConfirm)
                      _TroopToConfirmTile(
                        key: ValueKey(troop.id),
                        troop: troop,
                        onOpen: () => _open(troop.url),
                        onAnswer: (attended) => _answer(troop, attended: attended),
                      ),
                    const Divider(height: 1),
                  ],
                  if (notifications.isNotEmpty) _Toolbar(onClear: ctrl.clearAll),
                  for (final (index, notification) in notifications.indexed) ...[
                    if (index > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                    _NotificationTile(
                      notification: notification,
                      onTap: () async {
                        await ctrl.markRead(notification);
                        _open(notification.url);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _open(String url) {
    unawaited(widget.webviewController.load(AppConfig.urlFor(url)));
    widget.onNavigateToTracker();
  }

  Future<void> _answer(TroopToConfirm troop, {required bool attended}) async {
    final answer = await widget.controller.confirmAttendance(troop, attended: attended);
    if (!mounted) return;

    final clubChoiceUrl = answer?.clubChoiceUrl;
    if (clubChoiceUrl != null) {
      _open(clubChoiceUrl);
      return;
    }

    final message = answer?.message ?? _sendFailedMessage;
    if (message.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// On a tablet the list stays a readable column instead of stretching across the screen.
  static const double _maxContentWidth = 640;

  static const String _sendFailedMessage =
      "Your answer wasn't sent. Check your connection and try again.";
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

/// A troop waiting for "did you make it?", with the two answers. The buttons
/// are disabled while an answer is being sent.
class _TroopToConfirmTile extends StatefulWidget {
  final TroopToConfirm troop;
  final VoidCallback onOpen;
  final Future<void> Function(bool attended) onAnswer;

  const _TroopToConfirmTile({
    super.key,
    required this.troop,
    required this.onOpen,
    required this.onAnswer,
  });

  @override
  State<_TroopToConfirmTile> createState() => _TroopToConfirmTileState();
}

class _TroopToConfirmTileState extends State<_TroopToConfirmTile> {
  bool _sending = false;

  /// The tracker's own Made It / Missed It colours: its outline-success and outline-danger
  /// buttons (Bootswatch Darkly), the same in every tracker theme.
  static const Color madeItColor = Color(0xFF00BC8C);
  static const Color missedItColor = Color(0xFFE74C3C);

  /// An outlined button in [color], faded while an answer is being sent.
  static ButtonStyle _answerStyle(Color color) {
    final faded = color.withValues(alpha: 0.38);
    return OutlinedButton.styleFrom(foregroundColor: color, disabledForegroundColor: faded)
        .copyWith(
      side: WidgetStateProperty.resolveWith(
        (states) => BorderSide(color: states.contains(WidgetState.disabled) ? faded : color),
      ),
    );
  }

  Future<void> _send(bool attended) async {
    setState(() => _sending = true);
    try {
      await widget.onAnswer(attended);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          ListTile(
            leading:
                Icon(Icons.event_available_rounded, color: Theme.of(context).colorScheme.primary),
            title:
                Text(widget.troop.eventName, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(widget.troop.shiftTime),
            onTap: widget.onOpen,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: _answerStyle(madeItColor),
                    onPressed: _sending ? null : () => _send(true),
                    child: const Text('Made It'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    style: _answerStyle(missedItColor),
                    onPressed: _sending ? null : () => _send(false),
                    child: const Text('Missed It'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  final Future<void> Function() onClear;
  const _Toolbar({required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton.icon(
            icon: const Icon(Icons.delete_sweep_outlined, size: 18),
            label: const Text('Clear all'),
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Clear notifications'),
                  content: const Text('Delete all notifications?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Clear'),
                    ),
                  ],
                ),
              );
              if (confirm == true) await onClear();
            },
          ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final PushNotification notification;
  final VoidCallback onTap;

  const _NotificationTile({
    required this.notification,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(
        notification.isUnread ? Icons.notifications_rounded : Icons.notifications_none_rounded,
        color: notification.isUnread ? Theme.of(context).colorScheme.primary : Colors.grey,
      ),
      title: Text(
        notification.title,
        style: TextStyle(
          fontWeight: notification.isUnread ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      subtitle: Text(notification.body),
      trailing: Text(
        _timeAgo(notification.createdAt),
        style: const TextStyle(fontSize: 11, color: Colors.grey),
      ),
      onTap: onTap,
    );
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

class _SignInPrompt extends StatelessWidget {
  final VoidCallback onSignIn;
  const _SignInPrompt({required this.onSignIn});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_outline_rounded, size: 72, color: Colors.white24),
          const SizedBox(height: 20),
          const Text(
            'Sign in to view notifications',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: Colors.white70),
          ),
          const SizedBox(height: 8),
          const Text(
            'You are not currently signed in.',
            style: TextStyle(color: Colors.white38),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: onSignIn,
            child: const Text('Go to Sign In'),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final Future<void> Function() onRefresh;
  const _EmptyState({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.notifications_none_rounded, size: 72, color: Colors.white24),
          const SizedBox(height: 20),
          const Text(
            'No notifications yet',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: Colors.white70),
          ),
          const SizedBox(height: 8),
          const Text(
            'Notifications will appear here.',
            style: TextStyle(color: Colors.white38),
          ),
          const SizedBox(height: 24),
          TextButton(onPressed: onRefresh, child: const Text('Refresh')),
        ],
      ),
    );
  }
}
