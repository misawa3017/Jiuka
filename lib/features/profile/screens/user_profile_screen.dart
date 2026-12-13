import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../components/content_width.dart';
import '../../../components/district_picker.dart';
import '../../auth/models/user_model.dart';
import '../../auth/repositories/auth_repository.dart';
import '../../players/models/player_profile_model.dart';
import '../../players/repositories/player_repository.dart';

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _bioController;

  final Set<PlayerInterest> _interests = {};
  String? _city;
  String? _area;
  bool _searchable = false;
  bool _hasExistingProfile = false;
  bool _touchedSearchable = false;
  bool _isLoadingProfile = true;
  bool _isSaving = false;
  String? _loadWarning;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthRepository>().currentUser;
    _nameController = TextEditingController(text: user?.name ?? '');
    _emailController = TextEditingController(text: user?.email ?? '');
    _bioController = TextEditingController();
    _loadPlayerProfile(user?.id);
  }

  Future<void> _loadPlayerProfile(String? userId) async {
    if (userId == null) {
      if (mounted) setState(() => _isLoadingProfile = false);
      return;
    }
    try {
      final profile = await context.read<PlayerRepository>().getProfile(userId);
      if (!mounted) return;
      setState(() {
        if (profile != null) {
          _hasExistingProfile = true;
          _interests
            ..clear()
            ..addAll(profile.interests);
          _city = profile.city.isEmpty ? null : profile.city;
          _area = profile.area;
          _bioController.text = profile.bio;
          _searchable = profile.searchable;
        }
        _isLoadingProfile = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingProfile = false;
        _loadWarning = '暫時無法載入興趣設定，可稍後重試或直接重新儲存。';
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _toggleInterest(PlayerInterest interest, bool selected) {
    setState(() {
      if (selected) {
        _interests.add(interest);
        // 首次設定興趣時預設開啟「開放讓其他球友搜尋」。
        if (!_hasExistingProfile && !_touchedSearchable) {
          _searchable = true;
        }
      } else {
        _interests.remove(interest);
      }
    });
  }

  Future<void> _saveProfile() async {
    if (_isSaving || _isLoadingProfile || !_formKey.currentState!.validate()) {
      return;
    }

    final authRepo = context.read<AuthRepository>();
    final playerRepo = context.read<PlayerRepository>();
    final currentUser = authRepo.currentUser;
    if (currentUser == null) {
      setState(() => _error = '登入狀態已失效，請重新登入。');
      return;
    }

    final trimmedName = _nameController.text.trim();
    final trimmedBio = _bioController.text.trim();
    final city = _city ?? '';
    final district = _city != null && _area != null ? '$_city$_area' : '';
    final orderedInterests = [
      for (final interest in PlayerInterest.values)
        if (_interests.contains(interest)) interest,
    ];

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      // 暱稱變更要先同步到 users/{uid}，publicProfiles 規則會比對最新暱稱。
      if (trimmedName != currentUser.name) {
        await authRepo.updateUser(
          User(
            id: currentUser.id,
            name: trimmedName,
            email: currentUser.email,
            joinedGroups: currentUser.joinedGroups,
            avatarUrl: currentUser.avatarUrl,
          ),
        );
      }

      await playerRepo.saveProfile(
        PlayerProfile(
          userId: currentUser.id,
          name: trimmedName,
          avatarUrl: currentUser.avatarUrl,
          interests: orderedInterests,
          city: city,
          district: district,
          bio: trimmedBio,
          searchable: _searchable,
        ),
      );

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('個人檔案與興趣設定已更新。')));
        if (context.canPop()) {
          context.pop();
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = '儲存失敗，請檢查網路後重試。');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthRepository>().currentUser;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final avatarUrl = user?.avatarUrl;

    return Scaffold(
      appBar: AppBar(title: const Text('個人檔案與興趣')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        child: ContentWidth(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
                        ? NetworkImage(avatarUrl)
                        : null,
                    child: avatarUrl != null && avatarUrl.isNotEmpty
                        ? null
                        : const Icon(Icons.person, size: 40),
                  ),
                ),
                const SizedBox(height: 20),
                SectionCard(
                  title: '基本資料',
                  icon: Icons.person_outline,
                  children: [
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: '姓名 / 暱稱',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return '請輸入暱稱。';
                        }
                        return null;
                      },
                    ),
                    TextFormField(
                      controller: _emailController,
                      decoration: const InputDecoration(
                        labelText: 'Email（僅自己可見，不會公開）',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      readOnly: true,
                      enabled: false,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: '我的運動興趣',
                  icon: Icons.sports_outlined,
                  children: [
                    if (_isLoadingProfile)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else ...[
                      if (_loadWarning != null)
                        Text(
                          _loadWarning!,
                          style: TextStyle(color: scheme.error),
                        ),
                      Text(
                        '選擇你有興趣的運動，讓其他球友可以搜尋並邀約你參加球隊或場次。',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final interest in PlayerInterest.values)
                            FilterChip(
                              avatar: Icon(interest.icon, size: 18),
                              label: Text(interest.label),
                              selected: _interests.contains(interest),
                              onSelected: (selected) =>
                                  _toggleInterest(interest, selected),
                            ),
                        ],
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('開放讓其他球友搜尋'),
                        subtitle: const Text(
                          '開啟後，已登入球友可透過「找球友」看到你的暱稱、興趣、活動地區與簡介，並邀約你參加球隊或場次。',
                        ),
                        value: _searchable,
                        onChanged: (value) => setState(() {
                          _touchedSearchable = true;
                          _searchable = value;
                        }),
                      ),
                      if (_searchable && _interests.isEmpty)
                        Text(
                          '提示：建議至少勾選一項興趣，其他球友依運動篩選時才會找到你。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.tertiary,
                          ),
                        ),
                      const Divider(),
                      Text(
                        '常活動地區（選填）',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      DistrictPicker(
                        city: _city,
                        area: _area,
                        allowAny: true,
                        onChanged: (city, area) => setState(() {
                          _city = city;
                          _area = area;
                        }),
                      ),
                      TextFormField(
                        controller: _bioController,
                        maxLength: PlayerProfile.maxBioLength,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: '自我介紹 / 球風與可打時段（選填）',
                          hintText: '例如：程度中等，平日晚上或週末有空，歡迎揪打！',
                          alignLabelWithHint: true,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 24),
                if (_error != null) ...[
                  Text(_error!, style: TextStyle(color: scheme.error)),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  onPressed: (_isSaving || _isLoadingProfile)
                      ? null
                      : _saveProfile,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : const Text('儲存變更'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
