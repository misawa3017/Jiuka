import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../components/content_width.dart';
import '../../auth/repositories/auth_repository.dart';
import '../../events/widgets/event_card.dart';
import '../models/invitation_model.dart';
import '../repositories/player_repository.dart';

/// 球友邀約中心：管理收到的邀約（接受／婉拒）與送出的邀約（可取消）。
class InvitationsScreen extends StatelessWidget {
  const InvitationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthRepository>().currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('邀約'),
          bottom: const TabBar(
            tabs: [
              Tab(text: '收到的邀約'),
              Tab(text: '我送出的邀約'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _InvitationList(userId: user.id, incoming: true),
            _InvitationList(userId: user.id, incoming: false),
          ],
        ),
      ),
    );
  }
}

class _InvitationList extends StatefulWidget {
  final String userId;
  final bool incoming;

  const _InvitationList({required this.userId, required this.incoming});

  @override
  State<_InvitationList> createState() => _InvitationListState();
}

class _InvitationListState extends State<_InvitationList> {
  final Set<String> _busyIds = {};

  Future<void> _respond(Invitation invitation, {required bool accept}) async {
    if (_busyIds.contains(invitation.id)) return;
    setState(() => _busyIds.add(invitation.id));
    try {
      final result = await context.read<PlayerRepository>().respondInvitation(
        invitation.id,
        accept: accept,
      );
      if (!mounted) return;
      final message = !accept
          ? '已婉拒這筆邀約。'
          : result.type == InvitationType.group
          ? (result.alreadyMember
                ? '你已經是「${invitation.targetTitle}」的隊員了。'
                : '歡迎加入球隊「${invitation.targetTitle}」！')
          : result.alreadyJoined
          ? '你已經報名這個場次了。'
          : result.participationStatus == 'waitlisted'
          ? '目前正取已滿，已為你排入候補！'
          : '報名成功！已加入正取名單。';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message ?? '處理邀約失敗，請重試。')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('處理邀約失敗，請檢查網路後重試。')));
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(invitation.id));
    }
  }

  Future<void> _cancel(Invitation invitation) async {
    if (_busyIds.contains(invitation.id)) return;
    setState(() => _busyIds.add(invitation.id));
    try {
      await context.read<PlayerRepository>().cancelInvitation(invitation.id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已取消這筆邀約。')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('取消邀約失敗，請稍後重試。')));
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(invitation.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<PlayerRepository>();
    final stream = widget.incoming
        ? repo.watchIncomingInvitations(widget.userId)
        : repo.watchOutgoingInvitations(widget.userId);
    final theme = Theme.of(context);

    return StreamBuilder<List<Invitation>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('載入邀約失敗，請稍後重試。'));
        }
        final items = snapshot.data;
        if (items == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    widget.incoming
                        ? Icons.mark_email_read_outlined
                        : Icons.outbox_outlined,
                    size: 48,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.incoming ? '目前沒有收到的邀約' : '你還沒有送出任何邀約',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => context.push(
                      widget.incoming ? '/profile' : '/players',
                    ),
                    icon: Icon(
                      widget.incoming
                          ? Icons.tune_outlined
                          : Icons.person_search_outlined,
                    ),
                    label: Text(widget.incoming ? '設定我的興趣' : '去找球友'),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            ContentWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in items) ...[
                    _InvitationCard(
                      invitation: item,
                      incoming: widget.incoming,
                      busy: _busyIds.contains(item.id),
                      onOpenTarget: () => context.push(
                        item.isGroup
                            ? '/group/${item.targetId}'
                            : '/event/${item.targetId}',
                      ),
                      onAccept: () => _respond(item, accept: true),
                      onDecline: () => _respond(item, accept: false),
                      onCancel: () => _cancel(item),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _InvitationCard extends StatelessWidget {
  final Invitation invitation;
  final bool incoming;
  final bool busy;
  final VoidCallback onOpenTarget;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onCancel;

  const _InvitationCard({
    required this.invitation,
    required this.incoming,
    required this.busy,
    required this.onOpenTarget,
    required this.onAccept,
    required this.onDecline,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusColor = switch (invitation.status) {
      InvitationStatus.pending => scheme.primary,
      InvitationStatus.accepted => Colors.green.shade700,
      InvitationStatus.declined => scheme.error,
      InvitationStatus.cancelled => scheme.outline,
    };
    final typeLabel = invitation.isGroup ? '球隊邀約' : '場次邀約';
    final typeIcon = invitation.isGroup
        ? Icons.groups_outlined
        : Icons.event_outlined;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _Badge(icon: typeIcon, label: typeLabel, color: scheme.primary),
                _Badge(label: invitation.statusLabel, color: statusColor),
                if (invitation.createdAt != null)
                  Text(
                    DateFormat('MM/dd HH:mm').format(invitation.createdAt!),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              invitation.targetTitle.isEmpty
                  ? (invitation.isGroup ? '未命名球隊' : '場次')
                  : invitation.targetTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              incoming
                  ? '${invitation.fromUserName} 邀請你${invitation.isGroup ? '加入球隊' : '參加活動'}'
                  : '已邀請 ${invitation.toUserName}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (invitation.isEvent && invitation.eventStartTime != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.schedule,
                    size: 15,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${DateFormat('MM/dd HH:mm').format(invitation.eventStartTime!)} '
                      '${weekdayLabel(invitation.eventStartTime!)}'
                      '${invitation.eventVenue.isEmpty ? '' : ' · ${invitation.eventVenue}'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (invitation.message.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '「${invitation.message}」',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (incoming && invitation.isPending)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: busy ? null : onAccept,
                    icon: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check, size: 18),
                    label: Text(invitation.isGroup ? '接受並加入' : '接受並報名'),
                  ),
                  OutlinedButton(
                    onPressed: busy ? null : onOpenTarget,
                    child: Text(invitation.isGroup ? '查看球隊' : '查看場次'),
                  ),
                  TextButton(
                    onPressed: busy ? null : onDecline,
                    child: const Text('婉拒'),
                  ),
                ],
              )
            else if (!incoming && invitation.isPending)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: busy ? null : onOpenTarget,
                    child: Text(invitation.isGroup ? '查看球隊' : '查看場次'),
                  ),
                  TextButton(
                    onPressed: busy ? null : onCancel,
                    child: Text(
                      busy ? '取消中…' : '取消邀約',
                      style: TextStyle(color: scheme.error),
                    ),
                  ),
                ],
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onOpenTarget,
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: Text(invitation.isGroup ? '前往球隊頁' : '前往場次頁'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const _Badge({required this.label, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
