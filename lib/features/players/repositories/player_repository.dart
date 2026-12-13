import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/data/taiwan_districts.dart';
import '../models/invitation_model.dart';
import '../models/player_profile_model.dart';

typedef SendInvitationHandler =
    Future<String> Function({
      required InvitationType type,
      required String targetId,
      required String toUserId,
      required String message,
    });

typedef RespondInvitationHandler =
    Future<InvitationResponseResult> Function(
      String invitationId, {
      required bool accept,
    });

class PlayerRepository {
  final FirebaseFirestore _firestore;
  final FirebaseFunctions? _functions;
  final SendInvitationHandler? _submitSendInvitation;
  final RespondInvitationHandler? _submitRespondInvitation;

  PlayerRepository({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
    SendInvitationHandler? submitSendInvitation,
    RespondInvitationHandler? submitRespondInvitation,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _functions = functions,
       _submitSendInvitation = submitSendInvitation,
       _submitRespondInvitation = submitRespondInvitation;

  FirebaseFunctions get _callables =>
      _functions ?? FirebaseFunctions.instanceFor(region: 'asia-east1');

  CollectionReference<Map<String, dynamic>> get _profiles =>
      _firestore.collection('publicProfiles');

  CollectionReference<Map<String, dynamic>> get _invitations =>
      _firestore.collection('invitations');

  /// 儲存前檢查公開檔案欄位，與 Firestore 規則一致。
  static void validateProfile(PlayerProfile profile) {
    final name = profile.name.trim();
    final city = profile.city.trim();
    final district = profile.district.trim();
    final bio = profile.bio.trim();
    if (profile.userId.isEmpty || name.isEmpty) {
      throw ArgumentError('個人資料缺少必填欄位');
    }
    if (bio.length > PlayerProfile.maxBioLength) {
      throw ArgumentError('自我介紹最多 ${PlayerProfile.maxBioLength} 字');
    }
    if (city.isNotEmpty && !taiwanDistricts.containsKey(city)) {
      throw ArgumentError('無效的縣市');
    }
    if (district.isNotEmpty &&
        (city.isEmpty ||
            cityOfDistrict(district) != city ||
            areaOfDistrict(district) == null)) {
      throw ArgumentError('無效的鄉鎮市區');
    }
  }

  Future<PlayerProfile?> getProfile(String userId) async {
    final doc = await _profiles.doc(userId).get();
    if (!doc.exists || doc.data() == null) return null;
    return PlayerProfile.fromMap(doc.data()!, doc.id);
  }

  Stream<PlayerProfile?> watchProfile(String userId) => _profiles
      .doc(userId)
      .snapshots()
      .map(
        (doc) => doc.exists && doc.data() != null
            ? PlayerProfile.fromMap(doc.data()!, doc.id)
            : null,
      );

  /// 建立或更新自己的公開球友檔案（不含 Email）。
  Future<void> saveProfile(PlayerProfile profile) async {
    validateProfile(profile);
    await _profiles.doc(profile.userId).set({
      ...profile.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// 搜尋已開放搜尋的球友。可依興趣、縣市／鄉鎮市區篩選。
  Stream<List<PlayerProfile>> searchPlayers({
    PlayerInterest? interest,
    String? city,
    String? district,
    int limit = 50,
  }) {
    Query<Map<String, dynamic>> query = _profiles.where(
      'searchable',
      isEqualTo: true,
    );
    if (interest != null) {
      query = query.where('interests', arrayContains: interest.name);
    }
    if (district != null && district.isNotEmpty) {
      query = query.where('district', isEqualTo: district);
    } else if (city != null && city.isNotEmpty) {
      query = query.where('city', isEqualTo: city);
    }
    return query
        .orderBy('updatedAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => PlayerProfile.fromMap(doc.data(), doc.id))
              .toList(),
        );
  }

  /// 收到的邀約（由新到舊）。
  Stream<List<Invitation>> watchIncomingInvitations(String userId) =>
      _invitations
          .where('toUserId', isEqualTo: userId)
          .orderBy('createdAt', descending: true)
          .limit(50)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map((doc) => Invitation.fromMap(doc.data(), doc.id))
                .toList(),
          );

  /// 送出的邀約（由新到舊）。
  Stream<List<Invitation>> watchOutgoingInvitations(String userId) =>
      _invitations
          .where('fromUserId', isEqualTo: userId)
          .orderBy('createdAt', descending: true)
          .limit(50)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map((doc) => Invitation.fromMap(doc.data(), doc.id))
                .toList(),
          );

  /// 待回覆的收到邀約數量（供角標顯示）。
  Stream<int> watchPendingIncomingCount(String userId) => _invitations
      .where('toUserId', isEqualTo: userId)
      .where('status', isEqualTo: InvitationStatus.pending.name)
      .limit(100)
      .snapshots()
      .map((snapshot) => snapshot.size);

  /// 送出球隊或場次邀約（由 Cloud Function 驗證權限並發送通知與推播）。
  Future<String> sendInvitation({
    required InvitationType type,
    required String targetId,
    required String toUserId,
    String message = '',
  }) async {
    final trimmed = message.trim();
    if (trimmed.length > Invitation.maxMessageLength) {
      throw ArgumentError('邀約留言最多 ${Invitation.maxMessageLength} 字');
    }
    if (_submitSendInvitation case final submit?) {
      return submit(
        type: type,
        targetId: targetId,
        toUserId: toUserId,
        message: trimmed,
      );
    }
    final result = await _callables.httpsCallable('sendInvitation').call({
      'type': type.name,
      'targetId': targetId,
      'toUserId': toUserId,
      'message': trimmed,
    });
    final data = result.data;
    return data is Map && data['invitationId'] is String
        ? data['invitationId'] as String
        : '';
  }

  /// 接受或婉拒收到的邀約（接受球隊直接入隊；接受場次直接報名正取或候補）。
  Future<InvitationResponseResult> respondInvitation(
    String invitationId, {
    required bool accept,
  }) async {
    if (_submitRespondInvitation case final submit?) {
      return submit(invitationId, accept: accept);
    }
    final result = await _callables.httpsCallable('respondInvitation').call({
      'invitationId': invitationId,
      'accept': accept,
    });
    final data = result.data;
    if (data is Map) {
      return InvitationResponseResult.fromMap(data);
    }
    return InvitationResponseResult(
      accepted: accept,
      type: InvitationType.group,
      targetId: '',
    );
  }

  /// 邀請人取消尚未回覆的邀約。
  Future<void> cancelInvitation(String invitationId) =>
      _invitations.doc(invitationId).update({
        'status': InvitationStatus.cancelled.name,
        'respondedAt': FieldValue.serverTimestamp(),
      });
}
