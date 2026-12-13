import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/data/taiwan_districts.dart';

/// 球友可勾選的運動興趣（目前支援籃球、羽球、匹克球）。
enum PlayerInterest { basketball, badminton, pickleball }

extension PlayerInterestDisplay on PlayerInterest {
  String get label => switch (this) {
    PlayerInterest.basketball => '籃球',
    PlayerInterest.badminton => '羽球',
    PlayerInterest.pickleball => '匹克球',
  };

  IconData get icon => switch (this) {
    PlayerInterest.basketball => Icons.sports_basketball,
    PlayerInterest.badminton => Icons.sports_tennis,
    PlayerInterest.pickleball => Icons.sports_baseball,
  };
}

String _stringValue(Object? value) => value is String ? value : '';

DateTime? _optionalDateValue(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

List<PlayerInterest> _interestsValue(Object? value) {
  if (value is! List) return const [];
  final parsed = <PlayerInterest>[];
  for (final item in value) {
    if (item is! String) continue;
    final match = PlayerInterest.values
        .where((interest) => interest.name == item)
        .firstOrNull;
    if (match != null && !parsed.contains(match)) {
      parsed.add(match);
    }
  }
  return parsed;
}

/// 球友公開檔案（存於 `publicProfiles/{uid}`，不含 Email 等私密資料）。
class PlayerProfile {
  static const maxBioLength = 120;

  final String userId;
  final String name;
  final String? avatarUrl;
  final List<PlayerInterest> interests;

  /// 常活動縣市（選填，空字串代表未填）。
  final String city;

  /// 常活動地區全名，例如「臺北市大安區」（選填，空字串代表未填或僅選縣市）。
  final String district;

  /// 自我介紹或程度備註（選填，最多 [maxBioLength] 字）。
  final String bio;

  /// 是否開放讓其他已登入球友搜尋並邀約。
  final bool searchable;

  final DateTime? updatedAt;

  const PlayerProfile({
    required this.userId,
    required this.name,
    this.avatarUrl,
    this.interests = const [],
    this.city = '',
    this.district = '',
    this.bio = '',
    this.searchable = false,
    this.updatedAt,
  });

  /// 顯示用的活動地區：優先顯示完整鄉鎮市區，其次顯示縣市。
  String get locationLabel => district.isNotEmpty ? district : city;

  /// 地區中的鄉鎮市區部分（給 [DistrictPicker] 使用）。
  String? get area => district.isEmpty ? null : areaOfDistrict(district);

  bool matchesKeyword(String keyword) {
    final query = keyword.trim().toLowerCase();
    if (query.isEmpty) return true;
    return name.toLowerCase().contains(query) ||
        bio.toLowerCase().contains(query) ||
        locationLabel.toLowerCase().contains(query);
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'name': name.trim(),
      'avatarUrl': avatarUrl,
      'interests': interests.map((interest) => interest.name).toList(),
      'city': city.trim(),
      'district': district.trim(),
      'bio': bio.trim(),
      'searchable': searchable,
    };
  }

  factory PlayerProfile.fromMap(Map<String, dynamic> map, String userId) {
    final rawDistrict = _stringValue(map['district']).trim();
    final rawCity = _stringValue(map['city']).trim();
    final resolvedCity = rawCity.isNotEmpty
        ? rawCity
        : (cityOfDistrict(rawDistrict) ?? '');
    final avatar = map['avatarUrl'];
    return PlayerProfile(
      userId: userId,
      name: _stringValue(map['name']).trim(),
      avatarUrl: avatar is String && avatar.isNotEmpty ? avatar : null,
      interests: _interestsValue(map['interests']),
      city: resolvedCity,
      district: rawDistrict,
      bio: _stringValue(map['bio']).trim(),
      searchable: map['searchable'] == true,
      updatedAt: _optionalDateValue(map['updatedAt']),
    );
  }

  PlayerProfile copyWith({
    String? userId,
    String? name,
    String? avatarUrl,
    bool clearAvatarUrl = false,
    List<PlayerInterest>? interests,
    String? city,
    String? district,
    String? bio,
    bool? searchable,
    DateTime? updatedAt,
  }) {
    return PlayerProfile(
      userId: userId ?? this.userId,
      name: name ?? this.name,
      avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
      interests: interests ?? this.interests,
      city: city ?? this.city,
      district: district ?? this.district,
      bio: bio ?? this.bio,
      searchable: searchable ?? this.searchable,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
