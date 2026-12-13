import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../components/content_width.dart';
import '../../../components/district_picker.dart';
import '../../auth/repositories/auth_repository.dart';
import '../models/player_profile_model.dart';
import '../repositories/player_repository.dart';
import '../widgets/invite_player_sheet.dart';

/// 依運動興趣與地區搜尋球友，並直接發送球隊或場次邀約。
class PlayersScreen extends StatefulWidget {
  const PlayersScreen({super.key});

  @override
  State<PlayersScreen> createState() => _PlayersScreenState();
}

class _PlayersScreenState extends State<PlayersScreen> {
  PlayerInterest? _interest;
  String? _city;
  String? _area;
  String _keyword = '';
  int _refresh = 0;

  static const _pageSize = 30;
  int _limit = _pageSize;

  final _keywordController = TextEditingController();
  (Object, List<PlayerProfile>)? _cache;

  Object get _filterKey => (_interest, _city, _area, _refresh);
  String? get _district =>
      _city != null && _area != null ? '$_city$_area' : null;
  bool get _hasActiveFilters =>
      _interest != null || _city != null || _keyword.trim().isNotEmpty;

  void _setFilter(VoidCallback change) => setState(() {
    change();
    _limit = _pageSize;
  });

  void _clearFilters() {
    _keywordController.clear();
    _setFilter(() {
      _interest = null;
      _city = null;
      _area = null;
      _keyword = '';
    });
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthRepository>().currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final playerRepo = context.read<PlayerRepository>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('找球友'),
        actions: [
          StreamBuilder<int>(
            stream: playerRepo.watchPendingIncomingCount(user.id),
            builder: (context, snapshot) {
              final count = snapshot.data ?? 0;
              return IconButton(
                tooltip: '收到的邀約',
                onPressed: () => context.push('/invitations'),
                icon: Badge(
                  isLabelVisible: count > 0,
                  label: Text(count > 99 ? '99+' : '$count'),
                  child: const Icon(Icons.mail_outline),
                ),
              );
            },
          ),
          IconButton(
            tooltip: '設定我的興趣',
            onPressed: () => context.push('/profile'),
            icon: const Icon(Icons.tune_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: StreamBuilder<List<PlayerProfile>>(
        key: ValueKey((_filterKey, _limit)),
        stream: playerRepo.searchPlayers(
          interest: _interest,
          city: _city,
          district: _district,
          limit: _limit,
        ),
        builder: (context, snapshot) {
          if (snapshot.data case final data?) _cache = (_filterKey, data);
          final cached = _cache;
          final rawPlayers =
              snapshot.data ??
              (cached != null && cached.$1 == _filterKey ? cached.$2 : null);
          final players = rawPlayers
              ?.where(
                (profile) =>
                    profile.userId != user.id &&
                    profile.matchesKeyword(_keyword),
              )
              .toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '依興趣找球友',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '搜尋同樣喜歡籃球、羽球或匹克球的球友，直接邀約加入球隊或場次',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _MyProfileBanner(userId: user.id),
                    const SizedBox(height: 12),
                    _buildFilters(context),
                    const SizedBox(height: 20),
                    if (snapshot.hasError)
                      _EmptyNotice(
                        icon: Icons.cloud_off_outlined,
                        message: '載入球友資料失敗，請檢查連線或稍後重試。',
                        action: OutlinedButton.icon(
                          onPressed: () => setState(() => _refresh++),
                          icon: const Icon(Icons.refresh),
                          label: const Text('重新載入'),
                        ),
                      )
                    else if (players == null)
                      const Padding(
                        padding: EdgeInsets.all(48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (players.isEmpty)
                      _EmptyNotice(
                        icon: Icons.person_search_outlined,
                        message: _hasActiveFilters
                            ? '找不到符合條件的球友'
                            : '目前還沒有其他公開搜尋的球友',
                        action: _hasActiveFilters
                            ? OutlinedButton.icon(
                                onPressed: _clearFilters,
                                icon: const Icon(Icons.filter_alt_off),
                                label: const Text('清除篩選條件'),
                              )
                            : OutlinedButton.icon(
                                onPressed: () => context.push('/profile'),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('設定我的興趣'),
                              ),
                      )
                    else ...[
                      Text(
                        '共 ${players.length} 位球友',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final player in players) ...[
                        _PlayerCard(
                          player: player,
                          onInvite: () =>
                              showInvitePlayerSheet(context, player: player),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (rawPlayers != null && rawPlayers.length >= _limit)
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
    );
  }

  Widget _buildFilters(BuildContext context) {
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
                ChoiceChip(
                  label: const Text('全部'),
                  selected: _interest == null,
                  onSelected: (_) => _setFilter(() => _interest = null),
                ),
                for (final interest in PlayerInterest.values)
                  ChoiceChip(
                    avatar: Icon(interest.icon, size: 18),
                    label: Text(interest.label),
                    selected: _interest == interest,
                    onSelected: (_) => _setFilter(() => _interest = interest),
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
                  child: TextField(
                    controller: _keywordController,
                    decoration: InputDecoration(
                      labelText: '搜尋暱稱或自我介紹',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _keyword.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清除關鍵字',
                              onPressed: () {
                                _keywordController.clear();
                                setState(() => _keyword = '');
                              },
                              icon: const Icon(Icons.close),
                            ),
                    ),
                    onChanged: (value) => setState(() => _keyword = value),
                  ),
                ),
                if (_hasActiveFilters) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _clearFilters,
                    child: const Text('清除'),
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

class _MyProfileBanner extends StatelessWidget {
  final String userId;
  const _MyProfileBanner({required this.userId});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return StreamBuilder<PlayerProfile?>(
      stream: context.read<PlayerRepository>().watchProfile(userId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const SizedBox.shrink();
        }
        final profile = snapshot.data;
        final isReady =
            profile != null &&
            profile.searchable &&
            profile.interests.isNotEmpty;
        if (isReady) return const SizedBox.shrink();

        return Card(
          color: scheme.secondaryContainer.withValues(alpha: 0.55),
          child: ListTile(
            leading: Icon(Icons.person_add_alt_1, color: scheme.secondary),
            title: const Text('讓其他球友也能找到你'),
            subtitle: Text(
              profile == null || profile.interests.isEmpty
                  ? '新增你的運動興趣並開放搜尋，就能收到球隊與場次邀約'
                  : '你目前已關閉公開搜尋，可在個人檔案隨時重新開啟',
            ),
            trailing: FilledButton.tonal(
              onPressed: () => context.push('/profile'),
              child: const Text('前往設定'),
            ),
          ),
        );
      },
    );
  }
}

class _PlayerCard extends StatelessWidget {
  final PlayerProfile player;
  final VoidCallback onInvite;

  const _PlayerCard({required this.player, required this.onInvite});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final initial = player.name.isNotEmpty ? player.name.characters.first : '?';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.onPrimaryContainer,
                  backgroundImage:
                      player.avatarUrl != null && player.avatarUrl!.isNotEmpty
                      ? NetworkImage(player.avatarUrl!)
                      : null,
                  child:
                      player.avatarUrl != null && player.avatarUrl!.isNotEmpty
                      ? null
                      : Text(
                          initial,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player.name.isEmpty ? '球友' : player.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (player.locationLabel.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              Icons.place_outlined,
                              size: 15,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              player.locationLabel,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: onInvite,
                  icon: const Icon(Icons.send_outlined, size: 18),
                  label: const Text('邀約'),
                ),
              ],
            ),
            if (player.interests.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final interest in player.interests)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(interest.icon, size: 14, color: scheme.primary),
                          const SizedBox(width: 4),
                          Text(
                            interest.label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            if (player.bio.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                player.bio,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyNotice extends StatelessWidget {
  final IconData icon;
  final String message;
  final Widget? action;

  const _EmptyNotice({required this.icon, required this.message, this.action});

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
