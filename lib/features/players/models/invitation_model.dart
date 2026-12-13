import 'package:cloud_firestore/cloud_firestore.dart';

enum InvitationType { group, event }

enum InvitationStatus { pending, accepted, declined, cancelled }

String _stringValue(Object? value) => value is String ? value : '';

DateTime? _optionalDateValue(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

/// 球友之間的球隊／場次邀約（存於 `invitations/{id}`）。
class Invitation {
  static const maxMessageLength = 100;

  final String id;
  final InvitationType type;
  final String fromUserId;
  final String fromUserName;
  final String toUserId;
  final String toUserName;
  final String targetId;
  final String targetTitle;
  final String message;
  final InvitationStatus status;
  final DateTime? createdAt;
  final DateTime? respondedAt;

  /// 場次邀約附加資訊（球隊邀約時為空／null）。
  final DateTime? eventStartTime;
  final String eventVenue;
  final String eventSport;

  const Invitation({
    required this.id,
    required this.type,
    required this.fromUserId,
    required this.fromUserName,
    required this.toUserId,
    required this.toUserName,
    required this.targetId,
    required this.targetTitle,
    this.message = '',
    this.status = InvitationStatus.pending,
    this.createdAt,
    this.respondedAt,
    this.eventStartTime,
    this.eventVenue = '',
    this.eventSport = '',
  });

  bool get isPending => status == InvitationStatus.pending;
  bool get isGroup => type == InvitationType.group;
  bool get isEvent => type == InvitationType.event;

  String get statusLabel => switch (status) {
    InvitationStatus.pending => '待回覆',
    InvitationStatus.accepted => '已接受',
    InvitationStatus.declined => '已婉拒',
    InvitationStatus.cancelled => '已取消',
  };

  factory Invitation.fromMap(Map<String, dynamic> map, String id) {
    final rawType = _stringValue(map['type']);
    final rawStatus = _stringValue(map['status']);
    return Invitation(
      id: id,
      type: rawType == 'event' ? InvitationType.event : InvitationType.group,
      fromUserId: _stringValue(map['fromUserId']),
      fromUserName: _stringValue(map['fromUserName']).trim(),
      toUserId: _stringValue(map['toUserId']),
      toUserName: _stringValue(map['toUserName']).trim(),
      targetId: _stringValue(map['targetId']),
      targetTitle: _stringValue(map['targetTitle']).trim(),
      message: _stringValue(map['message']).trim(),
      status: InvitationStatus.values
              .where((value) => value.name == rawStatus)
              .firstOrNull ??
          InvitationStatus.pending,
      createdAt: _optionalDateValue(map['createdAt']),
      respondedAt: _optionalDateValue(map['respondedAt']),
      eventStartTime: _optionalDateValue(map['eventStartTime']),
      eventVenue: _stringValue(map['eventVenue']).trim(),
      eventSport: _stringValue(map['eventSport']).trim(),
    );
  }
}

/// 回覆邀約的後端結果。
class InvitationResponseResult {
  final bool accepted;
  final InvitationType type;
  final String targetId;
  final String? participationStatus;
  final bool alreadyMember;
  final bool alreadyJoined;

  const InvitationResponseResult({
    required this.accepted,
    required this.type,
    required this.targetId,
    this.participationStatus,
    this.alreadyMember = false,
    this.alreadyJoined = false,
  });

  factory InvitationResponseResult.fromMap(Map<Object?, Object?> map) {
    final rawType = map['type'];
    return InvitationResponseResult(
      accepted: map['accepted'] == true,
      type: rawType == 'event' ? InvitationType.event : InvitationType.group,
      targetId: map['targetId'] is String ? map['targetId'] as String : '',
      participationStatus: map['participationStatus'] is String
          ? map['participationStatus'] as String
          : null,
      alreadyMember: map['alreadyMember'] == true,
      alreadyJoined: map['alreadyJoined'] == true,
    );
  }
}
