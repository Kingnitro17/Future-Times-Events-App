import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/social_models.dart';
import '../../data/repositories/notification_repository.dart';
import '../../data/repositories/auth_repository.dart';
import '../../services/notifications/notification_destination_resolver.dart';
import '../widgets/common/empty_state.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.notificationRepository,
    required this.authRepository,
  });

  final NotificationRepository notificationRepository;
  final AuthRepository authRepository;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _section = 'All activity';
  late final NotificationDestinationResolver _resolver;
  @override
  void initState() {
    super.initState();
    _resolver =
        NotificationDestinationResolver(authRepository: widget.authRepository);
    unawaited(widget.notificationRepository.fetchNotifications());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Notifications'),
          actions: [
            ListenableBuilder(
              listenable: widget.notificationRepository,
              builder: (context, _) =>
                  widget.notificationRepository.unreadCount == 0
                      ? const SizedBox.shrink()
                      : TextButton(
                          onPressed: () => unawaited(
                              widget.notificationRepository.markAllAsRead()),
                          child: const Text('Mark all read'),
                        ),
            ),
          ],
        ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: widget.notificationRepository,
            builder: (context, _) {
              final repo = widget.notificationRepository;
              if (repo.isLoading && repo.notifications.isEmpty) {
                return const Center(
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                );
              }
              if (repo.lastError != null && repo.notifications.isEmpty) {
                return EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Notifications unavailable',
                  message: repo.lastError!,
                  actionLabel: 'Try again',
                  onAction: () => unawaited(repo.fetchNotifications()),
                );
              }
              if (repo.notifications.isEmpty) {
                return const EmptyState(
                  icon: Icons.notifications_none_rounded,
                  title: 'No notifications yet',
                  message:
                      'Updates about your tickets, followed organizers, and friends will appear here.',
                );
              }

              final visible =
                  repo.notifications.where(_matchesSection).toList();

              final cutoff = DateTime.now().subtract(const Duration(days: 1));
              final newItems = visible
                  .where((item) =>
                      item.createdAt != null && item.createdAt!.isAfter(cutoff))
                  .toList();
              final earlierItems = visible
                  .where((item) =>
                      item.createdAt == null ||
                      !item.createdAt!.isAfter(cutoff))
                  .toList();

              return RefreshIndicator(
                onRefresh: repo.fetchNotifications,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final section in const [
                            'Action required',
                            'Unread',
                            'All activity',
                            'Social',
                            'Events',
                            'Tickets',
                            'Services',
                            'Administration',
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(section),
                                selected: _section == section,
                                onSelected: (_) =>
                                    setState(() => _section = section),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (visible.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 32),
                        child: Center(child: Text('Nothing in this section.')),
                      ),
                    if (repo.lastError != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: MaterialBanner(
                          content: Text(repo.lastError!),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  unawaited(repo.fetchNotifications()),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    if (newItems.isNotEmpty) ...[
                      const _GroupHeading('New'),
                      ...newItems.map((item) => _notificationTile(repo, item)),
                    ],
                    if (earlierItems.isNotEmpty) ...[
                      const _GroupHeading('Earlier'),
                      ...earlierItems
                          .map((item) => _notificationTile(repo, item)),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      );

  bool _matchesSection(NotificationModel item) {
    final type = (item.type ?? '').toLowerCase();
    final entity = (item.entityType ?? '').toLowerCase();
    switch (_section) {
      case 'Unread':
        return !item.read;
      case 'Social':
        return type.contains('friend') ||
            type.contains('follow') ||
            entity.contains('friend');
      case 'Events':
        return type.contains('event') || item.eventId != null;
      case 'Tickets':
        return type.contains('ticket');
      case 'Services':
        return type.contains('hire') ||
            type.contains('booking') ||
            entity.contains('booking');
      case 'Administration':
        return type.contains('admin') ||
            type.contains('approval') ||
            type.contains('quotation');
      case 'Action required':
        return !item.read &&
            (type.contains('request') ||
                type.contains('approval') ||
                type.contains('quote') ||
                type.contains('payment') ||
                type.contains('booking'));
      default:
        return true;
    }
  }

  Widget _notificationTile(
    NotificationRepository repository,
    NotificationModel item,
  ) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Dismissible(
          key: ValueKey(item.id),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: AppColors.error,
              borderRadius: BorderRadius.circular(16),
            ),
            child:
                const Icon(Icons.delete_outline_rounded, color: Colors.white),
          ),
          onDismissed: (_) => _deleteNotification(repository, item.id),
          child: Material(
            color: item.read
                ? AppColors.surface
                : AppColors.purple.withValues(alpha: .05),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: item.read
                    ? AppColors.border
                    : AppColors.purple.withValues(alpha: .3),
              ),
            ),
            child: InkWell(
              onTap: () => _openNotification(repository, item),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.purple.withValues(alpha: .12),
                      ),
                      child: Icon(
                        _iconForType(item.type),
                        color: AppColors.purple,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: TextStyle(
                              fontWeight:
                                  item.read ? FontWeight.w700 : FontWeight.w900,
                              fontSize: 14,
                              color: AppColors.text,
                            ),
                          ),
                          if (item.body.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              item.body,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ],
                          if (item.createdAt != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              _relativeTime(item.createdAt!),
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> _openNotification(
    NotificationRepository repository,
    NotificationModel item,
  ) async {
    try {
      if (!item.read) await repository.markAsRead(item.id);
      final destination = await _resolver.resolve(item);
      if (!mounted) return;
      if (destination == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('This item is unavailable or no longer accessible.')));
      } else {
        context.push(destination);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open notification: $error')),
      );
    }
  }

  Future<void> _deleteNotification(
    NotificationRepository repository,
    String notificationId,
  ) async {
    try {
      await repository.deleteNotification(notificationId);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not dismiss notification: $error')),
      );
      unawaited(repository.fetchNotifications());
    }
  }

  String _relativeTime(DateTime date) {
    final difference = DateTime.now().difference(date);
    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inHours < 1) return '${difference.inMinutes}m ago';
    if (difference.inDays < 1) return '${difference.inHours}h ago';
    return DateFormat('MMM d, h:mm a').format(date);
  }

  IconData _iconForType(String? type) {
    switch (type) {
      case 'follower':
        return Icons.person_add_rounded;
      case 'ticket':
        return Icons.confirmation_number_rounded;
      case 'event':
        return Icons.event_rounded;
      case 'group_invite':
        return Icons.group_add_rounded;
      case 'friend_request':
        return Icons.person_add_alt_1_rounded;
      case 'hire_requested':
      case 'booking_status':
        return Icons.handyman_rounded;
      case 'quotation':
        return Icons.request_quote_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 8, 2, 12),
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.text,
                fontWeight: FontWeight.w800,
              ),
        ),
      );
}
