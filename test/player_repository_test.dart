import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiuka/features/auth/repositories/auth_repository.dart';
import 'package:jiuka/features/players/models/invitation_model.dart';
import 'package:jiuka/features/players/models/player_profile_model.dart';
import 'package:jiuka/features/players/repositories/player_repository.dart';
import 'package:jiuka/features/players/screens/invitations_screen.dart';
import 'package:jiuka/features/players/screens/players_screen.dart';
import 'package:jiuka/features/profile/screens/user_profile_screen.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'support/auth_fixture.dart';

// ignore: subtype_of_sealed_class
class _MockQuery extends Mock implements Query<Map<String, dynamic>> {}

class _MockPlayerRepository extends Mock implements PlayerRepository {}

void main() {
  group('PlayerProfile 與 Invitation 模型', () {
    test('興趣只解析籃球、羽球、匹克球並去重，忽略未知項目', () {
      final profile = PlayerProfile.fromMap({
        'name': '阿明',
        'interests': ['basketball', 'pickleball', 'tennis', 'basketball'],
        'district': '臺北市大安區',
        'bio': '平日晚上有空',
        'searchable': true,
      }, 'u1');

      expect(profile.interests, [
        PlayerInterest.basketball,
        PlayerInterest.pickleball,
      ]);
      expect(profile.city, '臺北市');
      expect(profile.area, '大安區');
      expect(profile.locationLabel, '臺北市大安區');
      expect(profile.searchable, isTrue);
      expect(profile.matchesKeyword('大安'), isTrue);
      expect(profile.matchesKeyword('平日'), isTrue);
      expect(profile.matchesKeyword('高雄'), isFalse);
      expect(profile.toMap().containsKey('email'), isFalse);
    });

    test('驗證公開檔案：非法縣市、地區或超長自介會被拒絕', () {
      expect(
        () => PlayerRepository.validateProfile(
          const PlayerProfile(
            userId: 'u1',
            name: '阿明',
            interests: [PlayerInterest.badminton],
            city: '臺北市',
            district: '臺北市大安區',
            bio: '愛打羽球',
            searchable: true,
          ),
        ),
        returnsNormally,
      );

      expect(
        () => PlayerRepository.validateProfile(
          PlayerProfile(
            userId: 'u1',
            name: '阿明',
            bio: 'a' * (PlayerProfile.maxBioLength + 1),
          ),
        ),
        throwsArgumentError,
      );

      expect(
        () => PlayerRepository.validateProfile(
          const PlayerProfile(userId: 'u1', name: '阿明', city: '不存在的縣市'),
        ),
        throwsArgumentError,
      );

      expect(
        () => PlayerRepository.validateProfile(
          const PlayerProfile(
            userId: 'u1',
            name: '阿明',
            city: '臺北市',
            district: '新北市板橋區',
          ),
        ),
        throwsArgumentError,
      );
    });

    test('解析邀約與回覆結果，缺欄位有安全預設值', () {
      final created = DateTime(2026, 12, 14, 19, 0);
      final start = DateTime(2026, 12, 16, 20, 0);
      final inv = Invitation.fromMap({
        'type': 'event',
        'fromUserId': 'u1',
        'fromUserName': '小美',
        'toUserId': 'u2',
        'toUserName': '阿明',
        'targetId': 'e1',
        'targetTitle': '週三羽球暢打',
        'message': '缺一人快來',
        'status': 'pending',
        'createdAt': Timestamp.fromDate(created),
        'eventStartTime': Timestamp.fromDate(start),
        'eventVenue': '大安運動中心',
      }, 'inv1');

      expect(inv.isEvent, isTrue);
      expect(inv.isPending, isTrue);
      expect(inv.statusLabel, '待回覆');
      expect(inv.eventVenue, '大安運動中心');
      expect(inv.eventStartTime, start);

      final response = InvitationResponseResult.fromMap({
        'accepted': true,
        'type': 'event',
        'targetId': 'e1',
        'participationStatus': 'attending',
      });
      expect(response.accepted, isTrue);
      expect(response.type, InvitationType.event);
      expect(response.participationStatus, 'attending');
    });
  });

  group('PlayerRepository 讀寫與呼叫 Cloud Functions', () {
    late MockStore store;
    late MockCollection profiles;
    late MockDocument profileRef;
    late MockCollection invitations;
    late MockDocument invitationRef;

    setUp(() {
      store = MockStore();
      profiles = MockCollection();
      profileRef = MockDocument();
      invitations = MockCollection();
      invitationRef = MockDocument();
      when(() => store.collection('publicProfiles')).thenReturn(profiles);
      when(() => profiles.doc('u1')).thenReturn(profileRef);
      when(() => store.collection('invitations')).thenReturn(invitations);
      when(() => invitations.doc('inv1')).thenReturn(invitationRef);
    });

    test('saveProfile 寫入 publicProfiles 並加上伺服器 updatedAt，不含 email', () async {
      Map<String, dynamic>? written;
      when(() => profileRef.set(any())).thenAnswer((invocation) async {
        written = Map<String, dynamic>.from(
          invocation.positionalArguments.first as Map,
        );
      });
      final repo = PlayerRepository(firestore: store);
      await repo.saveProfile(
        const PlayerProfile(
          userId: 'u1',
          name: '阿明',
          interests: [PlayerInterest.basketball, PlayerInterest.pickleball],
          city: '新北市',
          district: '新北市板橋區',
          bio: '週末打球',
          searchable: true,
        ),
      );

      expect(written!['userId'], 'u1');
      expect(written!['name'], '阿明');
      expect(written!['interests'], ['basketball', 'pickleball']);
      expect(written!['searchable'], isTrue);
      expect(written!['updatedAt'], isA<FieldValue>());
      expect(written!.containsKey('email'), isFalse);
    });

    test('searchPlayers 一定帶上 searchable == true，並依條件篩選', () {
      final query = _MockQuery();
      when(
        () => profiles.where('searchable', isEqualTo: true),
      ).thenReturn(query);
      when(
        () => query.where('interests', arrayContains: 'pickleball'),
      ).thenReturn(query);
      when(() => query.where('city', isEqualTo: '臺北市')).thenReturn(query);
      when(() => query.orderBy('updatedAt', descending: true)).thenReturn(query);
      when(() => query.limit(20)).thenReturn(query);
      when(() => query.snapshots()).thenAnswer((_) => const Stream.empty());

      final repo = PlayerRepository(firestore: store);
      repo.searchPlayers(
        interest: PlayerInterest.pickleball,
        city: '臺北市',
        limit: 20,
      );

      verify(() => profiles.where('searchable', isEqualTo: true)).called(1);
      verify(
        () => query.where('interests', arrayContains: 'pickleball'),
      ).called(1);
      verify(() => query.where('city', isEqualTo: '臺北市')).called(1);
    });

    test('送出、回覆與取消邀約委派到對應函式與欄位', () async {
      Map<String, Object?>? sentArgs;
      (String, bool)? respondedArgs;
      Map<Object, Object?>? cancelledPatch;
      when(() => invitationRef.update(any())).thenAnswer((invocation) async {
        cancelledPatch =
            invocation.positionalArguments.first as Map<Object, Object?>;
      });

      final repo = PlayerRepository(
        firestore: store,
        submitSendInvitation: ({
          required type,
          required targetId,
          required toUserId,
          required message,
        }) async {
          sentArgs = {
            'type': type,
            'targetId': targetId,
            'toUserId': toUserId,
            'message': message,
          };
          return 'inv-new';
        },
        submitRespondInvitation: (invitationId, {required accept}) async {
          respondedArgs = (invitationId, accept);
          return InvitationResponseResult(
            accepted: accept,
            type: InvitationType.group,
            targetId: 'g1',
          );
        },
      );

      final id = await repo.sendInvitation(
        type: InvitationType.group,
        targetId: 'g1',
        toUserId: 'u2',
        message: '  一起來打球  ',
      );
      expect(id, 'inv-new');
      expect(sentArgs, {
        'type': InvitationType.group,
        'targetId': 'g1',
        'toUserId': 'u2',
        'message': '一起來打球',
      });

      final res = await repo.respondInvitation('inv1', accept: true);
      expect(respondedArgs, ('inv1', true));
      expect(res.accepted, isTrue);

      await repo.cancelInvitation('inv1');
      expect(cancelledPatch!['status'], 'cancelled');
      expect(cancelledPatch!['respondedAt'], isA<FieldValue>());
    });
  });

  group('畫面互動測試', () {
    testWidgets('個人檔案首次勾選興趣時自動開啟「開放讓其他球友搜尋」並可儲存', (tester) async {
      final fixture = AuthFixture();
      addTearDown(fixture.dispose);
      await tester.runAsync(fixture.ready);
      await tester.runAsync(fixture.repository.signInWithGoogle);

      registerFallbackValue(const PlayerProfile(userId: '', name: ''));
      final mockPlayerRepo = _MockPlayerRepository();
      PlayerProfile? saved;
      when(
        () => mockPlayerRepo.getProfile('google-user'),
      ).thenAnswer((_) async => null);
      when(() => mockPlayerRepo.saveProfile(any())).thenAnswer((invocation) async {
        saved = invocation.positionalArguments.first as PlayerProfile;
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthRepository>.value(
              value: fixture.repository,
            ),
            Provider<PlayerRepository>.value(value: mockPlayerRepo),
          ],
          child: const MaterialApp(home: UserProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // 初始為未開啟搜尋
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );

      // 勾選「匹克球」後應自動開啟「開放讓其他球友搜尋」
      await tester.tap(find.text('匹克球'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );

      // 再勾選「籃球」並儲存
      await tester.tap(find.text('籃球'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('儲存變更'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('儲存變更'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.interests, [
        PlayerInterest.basketball,
        PlayerInterest.pickleball,
      ]);
      expect(saved!.searchable, isTrue);
    });

    testWidgets('找球友頁面顯示其他球友卡片（排除自己）並支援關鍵字篩選', (tester) async {
      final fixture = AuthFixture();
      addTearDown(fixture.dispose);
      await tester.runAsync(fixture.ready);
      await tester.runAsync(fixture.repository.signInWithGoogle);

      final mockPlayerRepo = _MockPlayerRepository();
      when(
        () => mockPlayerRepo.watchPendingIncomingCount('google-user'),
      ).thenAnswer((_) => Stream.value(2));
      when(() => mockPlayerRepo.watchProfile('google-user')).thenAnswer(
        (_) => Stream.value(
          const PlayerProfile(
            userId: 'google-user',
            name: 'Google Name',
            interests: [PlayerInterest.basketball],
            searchable: true,
          ),
        ),
      );
      when(
        () => mockPlayerRepo.searchPlayers(
          interest: any(named: 'interest'),
          city: any(named: 'city'),
          district: any(named: 'district'),
          limit: any(named: 'limit'),
        ),
      ).thenAnswer(
        (_) => Stream.value(const [
          PlayerProfile(
            userId: 'google-user',
            name: '我自己',
            interests: [PlayerInterest.basketball],
            searchable: true,
          ),
          PlayerProfile(
            userId: 'p1',
            name: '阿凱',
            interests: [PlayerInterest.badminton, PlayerInterest.pickleball],
            city: '臺北市',
            district: '臺北市大安區',
            bio: '週三晚間有空打羽球',
            searchable: true,
          ),
          PlayerProfile(
            userId: 'p2',
            name: '小美',
            interests: [PlayerInterest.basketball],
            city: '新北市',
            district: '新北市板橋區',
            bio: '喜歡打全場籃球',
            searchable: true,
          ),
        ]),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthRepository>.value(
              value: fixture.repository,
            ),
            Provider<PlayerRepository>.value(value: mockPlayerRepo),
          ],
          child: const MaterialApp(home: PlayersScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // 自己不顯示，其他兩位球友顯示
      expect(find.text('我自己'), findsNothing);
      expect(find.text('阿凱'), findsOneWidget);
      expect(find.text('小美'), findsOneWidget);
      expect(find.text('共 2 位球友'), findsOneWidget);

      // 關鍵字篩選
      await tester.enterText(find.byType(TextField), '羽球');
      await tester.pumpAndSettle();
      expect(find.text('阿凱'), findsOneWidget);
      expect(find.text('小美'), findsNothing);
    });

    testWidgets('收到的邀約頁面可一鍵接受球隊與場次邀約', (tester) async {
      final fixture = AuthFixture();
      addTearDown(fixture.dispose);
      await tester.runAsync(fixture.ready);
      await tester.runAsync(fixture.repository.signInWithGoogle);

      final mockPlayerRepo = _MockPlayerRepository();
      when(
        () => mockPlayerRepo.watchIncomingInvitations('google-user'),
      ).thenAnswer(
        (_) => Stream.value([
          Invitation(
            id: 'inv-group',
            type: InvitationType.group,
            fromUserId: 'captain',
            fromUserName: '隊長大明',
            toUserId: 'google-user',
            toUserName: 'Google Name',
            targetId: 'g1',
            targetTitle: '週三匹克球社',
            message: '歡迎加入我們！',
            status: InvitationStatus.pending,
            createdAt: DateTime(2026, 12, 13, 12, 0),
          ),
          Invitation(
            id: 'inv-event',
            type: InvitationType.event,
            fromUserId: 'host',
            fromUserName: '小美',
            toUserId: 'google-user',
            toUserName: 'Google Name',
            targetId: 'e1',
            targetTitle: '週五晚間羽球',
            status: InvitationStatus.pending,
            createdAt: DateTime(2026, 12, 13, 13, 0),
            eventStartTime: DateTime(2026, 12, 18, 20, 0),
            eventVenue: '大安運動中心',
          ),
        ]),
      );
      when(
        () => mockPlayerRepo.watchOutgoingInvitations('google-user'),
      ).thenAnswer((_) => Stream.value(const []));
      when(
        () => mockPlayerRepo.respondInvitation('inv-group', accept: true),
      ).thenAnswer(
        (_) async => const InvitationResponseResult(
          accepted: true,
          type: InvitationType.group,
          targetId: 'g1',
        ),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthRepository>.value(
              value: fixture.repository,
            ),
            Provider<PlayerRepository>.value(value: mockPlayerRepo),
          ],
          child: const MaterialApp(home: InvitationsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('週三匹克球社'), findsOneWidget);
      expect(find.text('週五晚間羽球'), findsOneWidget);
      expect(find.text('接受並加入'), findsOneWidget);
      expect(find.text('接受並報名'), findsOneWidget);

      await tester.tap(find.text('接受並加入'));
      await tester.pumpAndSettle();
      verify(
        () => mockPlayerRepo.respondInvitation('inv-group', accept: true),
      ).called(1);
      expect(find.text('歡迎加入球隊「週三匹克球社」！'), findsOneWidget);
    });
  });
}
