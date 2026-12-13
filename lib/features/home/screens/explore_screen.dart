import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../components/content_width.dart';
import '../../../components/district_picker.dart';
import '../../auth/repositories/auth_repository.dart';
import '../../events/models/event_model.dart';
import '../../events/repositories/event_repository.dart';
import '../../events/widgets/event_card.dart';
import '../../notifications/notifications_screen.dart';
import '../../notifications/push_service.dart';
import '../../players/repositories/player_repository.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  SportType? _sport;
  String? _city;
  String? _area;
  DateTime? _day;
  int _refresh = 0;

  // 分頁：先載入 [_pageSize] 場，按「載入更多」再加一頁。
  static const _pageSize = 30;
  int _limit = _pageSize;

  // 載入更多時沿用上一批結果，避免清單閃成載入中；篩選條件改變時不沿用。
  (Object, List<Event>)? _cache;
  Object get _filterKey => (_sport, _city, _area, _day, _refresh);

  /// 改變篩選條件時回到第一頁。
  void _setFilter(VoidCallback change) => setState(() {
    change();
    _limit = _pageSize;
  });

  String? get _district =>
      _city != null && _area != null ? '$_city$_area' : null;

  bool get _hasActiveFilters => _sport != null || _city != null || _day != null;

  void _clearFilters() {
    _setFilter(() {
      _sport = null;
      _city = null;
      _area = null;
      _day = null;
    });
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) _setFilter(() => _day = picked);
  }

  Future<void> _logout(AuthRepository auth) async {
    // 先取消這台裝置的推播，避免登出後還收到前一個帳號的通知。
    final userId = auth.currentUser?.id;
    if (userId != null) await context.read<PushService>().disable(userId);
    await auth.logout();
    if (mounted && auth.errorMessage != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(auth.errorMessage!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthRepository>();
    final repository = context.read<EventRepository>();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.sports_basketball, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            const Flexible(
              child: Text('揪咖 Jiuka', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          if (auth.isAuthenticated) ...[
            NotificationBell(userId: auth.currentUser!.id),
            IconButton(
              tooltip: '找球友',
              onPressed: () => context.push('/players'),
              icon: const Icon(Icons.person_search_outlined),
            ),
            IconButton(
              tooltip: '球隊',
              onPressed: () => context.push('/groups'),
              icon: const Icon(Icons.groups_outlined),
            ),
            IconButton(
              tooltip: '我的場次',
              onPressed: () => context.push('/my-events'),
              icon: const Icon(Icons.event_note_outlined),
            ),
            StreamBuilder<int>(
              stream: context
                  .read<PlayerRepository>()
                  .watchPendingIncomingCount(auth.currentUser!.id),
              builder: (context, snapshot) {
                final pendingInvites = snapshot.data ?? 0;
                return PopupMenuButton<String>(
                  tooltip: '帳號',
                  icon: Badge(
                    isLabelVisible: pendingInvites > 0,
                    label: Text(pendingInvites > 99 ? '99+' : '$pendingInvites'),
                    child: const Icon(Icons.account_circle_outlined),
                  ),
                  onSelected: (value) => switch (value) {
                    'logout' => _logout(auth),
                    _ => context.push(value),
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      enabled: false,
                      child: Text(auth.currentUser?.name ?? ''),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: '/profile',
                      child: Text('個人檔案與興趣'),
                    ),
                    PopupMenuItem(
                      value: '/invitations',
                      child: Text(
                        pendingInvites > 0
                            ? '收到的邀約（$pendingInvites）'
                            : '收到的邀約',
                      ),
                    ),
                    const PopupMenuItem(value: '/players', child: Text('找球友')),
                    const PopupMenuItem(value: '/groups', child: Text('球隊')),
                    if (auth.isAdmin)
                      const PopupMenuItem(value: '/admin', child: Text('管理後台')),
                    const PopupMenuItem(value: 'logout', child: Text('登出')),
                  ],
                );
              },
            ),
            const SizedBox(width: 8),
          ] else
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton(
                onPressed: () => context.push('/login?from=/'),
                child: const Text('Google 登入'),
              ),
            ),
        ],
      ),
      body: StreamBuilder<List<Event>>(
        key: ValueKey((_filterKey, _limit)),
        stream: repository.searchUpcomingEvents(
          sport: _sport,
          city: _city,
          district: _district,
          day: _day,
          limit: _limit,
        ),
        builder: (context, snapshot) {
          if (snapshot.data case final data?) _cache = (_filterKey, data);
          final cached = _cache;
          final events =
              snapshot.data ??
              (cached != null && cached.$1 == _filterKey ? cached.$2 : null);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '找打球場次',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '籃球、羽球缺人就上揪咖，一起分攤場租',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _filters(context),
                    const SizedBox(height: 20),
                    if (snapshot.hasError)
                      _StatusMessage(
                        icon: Icons.cloud_off_outlined,
                        message: '載入場次失敗，請檢查連線或稍後重試。',
                        action: OutlinedButton.icon(
                          onPressed: () => setState(() => _refresh++),
                          icon: const Icon(Icons.refresh),
                          label: const Text('重新載入'),
                        ),
                      )
                    else if (events == null)
                      const Padding(
                        padding: EdgeInsets.all(48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (events.isEmpty)
                      _StatusMessage(
                        icon: Icons.event_busy_outlined,
                        message: _hasActiveFilters
                            ? '找不到符合條件的場次'
                            : '目前沒有開放報名的場次',
                        action: _hasActiveFilters
                            ? OutlinedButton.icon(
                                onPressed: _clearFilters,
                                icon: const Icon(Icons.filter_alt_off),
                                label: const Text('清除篩選條件'),
                              )
                            : null,
                      )
                    else ...[
                      Text(
                        events.length >= _limit
                            ? '已顯示 ${events.length} 場'
                            : '共 ${events.length} 場',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final event in events) ...[
                        EventCard(
                          event: event,
                          onTap: () => context.push('/event/${event.id}'),
                        ),
                        const SizedBox(height: 12),
                      ],
                      // 剛好載滿一頁，代表可能還有更多。
                      if (events.length >= _limit)
                        Center(
                          child: OutlinedButton.icon(
                            onPressed: snapshot.data == null
                                ? null
                                : () => setState(() => _limit += _pageSize),
                            icon: const Icon(Icons.expand_more),
                            label: Text(
                              snapshot.data == null ? '載入中…' : '載入更多',
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => auth.isAuthenticated
            ? context.push('/create-event')
            : context.push('/login?from=/create-event'),
        icon: const Icon(Icons.add),
        label: const Text('發布缺人場次'),
      ),
    );
  }

  Widget _filters(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (sport, label) in [
                  (null, '全部'),
                  (SportType.basketball, '籃球'),
                  (SportType.badminton, '羽毛球'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    avatar: sport == null ? null : Icon(sport.icon, size: 18),
                    selected: _sport == sport,
                    onSelected: (_) => _setFilter(() => _sport = sport),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            DistrictPicker(
              city: _city,
              area: _area,
              allowAny: true,
              onChanged: (city, area) => _setFilter(() {
                _city = city;
                _area = area;
              }),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDay,
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(
                      _day == null
                          ? '任何日期'
                          : '${DateFormat('yyyy/MM/dd').format(_day!)} ${weekdayLabel(_day!)}',
                    ),
                  ),
                ),
                if (_day != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: '清除日期',
                    onPressed: () => _setFilter(() => _day = null),
                    icon: const Icon(Icons.close),
                  ),
                ],
                if (_hasActiveFilters) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _clearFilters,
                    child: const Text('清除篩選'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusMessage extends StatelessWidget {
  final IconData icon;
  final String message;
  final Widget? action;

  const _StatusMessage({
    required this.icon,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(icon, size: 48, color: scheme.outline),
          const SizedBox(height: 12),
          Text(message, style: TextStyle(color: scheme.onSurfaceVariant)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}
