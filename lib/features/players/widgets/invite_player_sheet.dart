import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../auth/repositories/auth_repository.dart';
import '../../events/models/event_model.dart';
import '../../events/repositories/event_repository.dart';
import '../../events/widgets/event_card.dart';
import '../../groups/models/group_model.dart';
import '../../groups/repositories/group_repository.dart';
import '../models/invitation_model.dart';
import '../models/player_profile_model.dart';
import '../repositories/player_repository.dart';

/// 顯示邀約球友的底部表單（可選擇邀請加入球隊或參加活動場次）。
Future<void> showInvitePlayerSheet(
  BuildContext context, {
  required PlayerProfile player,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _InvitePlayerSheet(player: player),
  );
}

class _InvitePlayerSheet extends StatefulWidget {
  final PlayerProfile player;
  const _InvitePlayerSheet({required this.player});

  @override
  State<_InvitePlayerSheet> createState() => _InvitePlayerSheetState();
}

class _InvitePlayerSheetState extends State<_InvitePlayerSheet> {
  InvitationType _type = InvitationType.group;
  String? _selectedGroupId;
  String? _selectedEventId;
  final _messageController = TextEditingController();
  bool _submitting = false;
  String? _error;

  late final Stream<List<Event>> _organizedStream;
  late final Stream<List<Event>> _attendingStream;

  @override
  void initState() {
    super.initState();
    final userId = context.read<AuthRepository>().currentUser?.id ?? '';
    final eventRepo = context.read<EventRepository>();
    _organizedStream = eventRepo.getUserEventsStream(
      userId,
      UserEventList.organized,
    );
    _attendingStream = eventRepo.getUserEventsStream(
      userId,
      UserEventList.attending,
    );
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final targetId = _type == InvitationType.group
        ? _selectedGroupId
        : _selectedEventId;
    if (targetId == null || targetId.isEmpty || _submitting) return;

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await context.read<PlayerRepository>().sendInvitation(
        type: _type,
        targetId: targetId,
        toUserId: widget.player.userId,
        message: _messageController.text.trim(),
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(content: Text('已送出邀約給 ${widget.player.name}！')),
      );
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        setState(() => _error = error.message ?? '送出邀約失敗，請稍後重試。');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = '送出邀約失敗，請檢查網路後重試。');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final auth = context.watch<AuthRepository>();
    final currentUserId = auth.currentUser?.id ?? '';
    final managedGroups = context
        .watch<GroupRepository>()
        .groups
        .where((group) => group.canManage(currentUserId))
        .toList();

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final selectedTargetId = _type == InvitationType.group
        ? _selectedGroupId
        : _selectedEventId;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.82,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '邀約 ${widget.player.name}',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (widget.player.interests.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final interest in widget.player.interests)
                      Chip(
                        avatar: Icon(interest.icon, size: 16),
                        label: Text(interest.label),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              SegmentedButton<InvitationType>(
                segments: const [
                  ButtonSegment(
                    value: InvitationType.group,
                    icon: Icon(Icons.groups_outlined),
                    label: Text('邀請加入球隊'),
                  ),
                  ButtonSegment(
                    value: InvitationType.event,
                    icon: Icon(Icons.event_outlined),
                    label: Text('邀請參加活動'),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (selection) => setState(() {
                  _type = selection.first;
                  _error = null;
                }),
              ),
              const SizedBox(height: 16),
              if (_type == InvitationType.group)
                _buildGroupSelector(context, managedGroups)
              else
                _buildEventSelector(
                  context,
                  currentUserId,
                  auth.isAdmin,
                  managedGroups,
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _messageController,
                maxLength: Invitation.maxMessageLength,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: '給對方的話（選填）',
                  hintText: '例如：這週三晚上缺一人，歡迎一起來打！',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: (_submitting || selectedTargetId == null)
                    ? null
                    : _submit,
                icon: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_outlined),
                label: Text(_submitting ? '送出中…' : '送出邀約'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGroupSelector(BuildContext context, List<Group> managedGroups) {
    final scheme = Theme.of(context).colorScheme;
    if (managedGroups.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Text('你目前沒有擔任隊長或幹部的球隊。'),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  context.push('/create-group');
                },
                icon: const Icon(Icons.add),
                label: const Text('建立球隊'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '選擇要邀請加入的球隊（接受後將直接成為隊員）',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        for (final group in managedGroups) ...[
          _buildGroupTile(context, group),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget _buildGroupTile(BuildContext context, Group group) {
    final alreadyMember = group.isMember(widget.player.userId);
    final selected = _selectedGroupId == group.id;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: selected ? scheme.primaryContainer.withValues(alpha: 0.45) : null,
      child: ListTile(
        enabled: !alreadyMember,
        leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
          color: alreadyMember
              ? scheme.outline
              : selected
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
        title: Text(group.name),
        subtitle: Text('${group.memberIds.length} 位成員'),
        trailing: alreadyMember
            ? Text('已是隊員', style: TextStyle(color: scheme.outline))
            : null,
        onTap: alreadyMember
            ? null
            : () => setState(() => _selectedGroupId = group.id),
      ),
    );
  }

  Widget _buildEventSelector(
    BuildContext context,
    String currentUserId,
    bool isAdmin,
    List<Group> managedGroups,
  ) {
    final managedGroupIds = {for (final g in managedGroups) g.id};
    final scheme = Theme.of(context).colorScheme;
    return StreamBuilder<List<Event>>(
      stream: _organizedStream,
      builder: (context, orgSnapshot) {
        return StreamBuilder<List<Event>>(
          stream: _attendingStream,
          builder: (context, attSnapshot) {
            if ((orgSnapshot.connectionState == ConnectionState.waiting &&
                    !orgSnapshot.hasData) ||
                (attSnapshot.connectionState == ConnectionState.waiting &&
                    !attSnapshot.hasData)) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (orgSnapshot.hasError && attSnapshot.hasError) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Text('載入你的場次失敗，請稍後重試。'),
              );
            }
            final now = DateTime.now();
            final byId = <String, (Event, String)>{};
            for (final event in orgSnapshot.data ?? const <Event>[]) {
              if (event.canAcceptParticipants(now)) {
                byId[event.id] = (event, '主揪');
              }
            }
            for (final event in attSnapshot.data ?? const <Event>[]) {
              if (!event.canAcceptParticipants(now) ||
                  byId.containsKey(event.id)) {
                continue;
              }
              final canInviteInviteOnly =
                  !event.isInviteOnly ||
                  event.organizerId == currentUserId ||
                  isAdmin ||
                  managedGroupIds.contains(event.groupId);
              if (canInviteInviteOnly) {
                byId[event.id] = (event, '已報名');
              }
            }
            final items = byId.values.toList()
              ..sort((a, b) => a.$1.startTime.compareTo(b.$1.startTime));

            if (items.isEmpty) {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Text('你目前沒有尚未開始且開放報名的場次可以邀約。'),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          context.push('/create-event');
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('發布缺人場次'),
                      ),
                    ],
                  ),
                ),
              );
            }

            final timeFormat = DateFormat('MM/dd HH:mm');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '選擇要邀請參加的活動場次（對方可直接查看或一鍵報名）',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                for (final (event, role) in items) ...[
                  Card(
                    color: _selectedEventId == event.id
                        ? scheme.primaryContainer.withValues(alpha: 0.45)
                        : null,
                    child: ListTile(
                      leading: Icon(
                        _selectedEventId == event.id
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: _selectedEventId == event.id
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      title: Text(
                        event.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${timeFormat.format(event.startTime)} ${weekdayLabel(event.startTime)} · '
                        '${event.sport.label} · '
                        '${event.isFull ? '已額滿（候補）' : '尚缺 ${event.spotsLeft} 人'}',
                      ),
                      trailing: Text(
                        role,
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () => setState(() => _selectedEventId = event.id),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            );
          },
        );
      },
    );
  }
}
