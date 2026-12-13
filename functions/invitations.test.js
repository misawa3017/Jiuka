const test = require('node:test');
const assert = require('node:assert/strict');
const {
  InvitationError,
  canManageGroup,
  validateInvitationInput,
  validateGroupInvitation,
  validateEventInvitation,
  decideEventJoinStatus,
} = require('./invitations');

test('驗證邀約輸入：類型、對象、不能邀約自己、留言長度上限', () => {
  const valid = validateInvitationInput({
    type: 'group',
    targetId: 'g1',
    toUserId: 'u2',
    message: '  歡迎加入！  ',
    fromUserId: 'u1',
  });
  assert.deepEqual(valid, {
    type: 'group',
    targetId: 'g1',
    toUserId: 'u2',
    message: '歡迎加入！',
  });

  assert.throws(
    () => validateInvitationInput({ type: 'invalid', targetId: 'g1', toUserId: 'u2', fromUserId: 'u1' }),
    (err) => err instanceof InvitationError && err.code === 'invalid-argument',
  );
  assert.throws(
    () => validateInvitationInput({ type: 'group', targetId: 'g1', toUserId: 'u1', fromUserId: 'u1' }),
    (err) => err instanceof InvitationError && err.code === 'invalid-argument',
  );
  assert.throws(
    () => validateInvitationInput({ type: 'event', targetId: 'bad/id', toUserId: 'u2', fromUserId: 'u1' }),
    (err) => err instanceof InvitationError && err.code === 'invalid-argument',
  );
  assert.throws(
    () => validateInvitationInput({
      type: 'event',
      targetId: 'e1',
      toUserId: 'u2',
      message: 'a'.repeat(101),
      fromUserId: 'u1',
    }),
    (err) => err instanceof InvitationError && err.code === 'invalid-argument',
  );
});

test('球隊邀約：只有隊長與幹部可以邀請非成員', () => {
  const group = {
    name: '週三羽球團',
    adminId: 'captain',
    officerIds: ['officer'],
    memberIds: ['captain', 'officer', 'member'],
  };
  assert.equal(canManageGroup(group, 'captain'), true);
  assert.equal(canManageGroup(group, 'officer'), true);
  assert.equal(canManageGroup(group, 'member'), false);

  assert.doesNotThrow(() => validateGroupInvitation(group, { fromUserId: 'captain', toUserId: 'newbie' }));
  assert.doesNotThrow(() => validateGroupInvitation(group, { fromUserId: 'officer', toUserId: 'newbie' }));
  assert.throws(
    () => validateGroupInvitation(group, { fromUserId: 'member', toUserId: 'newbie' }),
    (err) => err instanceof InvitationError && err.code === 'permission-denied',
  );
  assert.throws(
    () => validateGroupInvitation(group, { fromUserId: 'captain', toUserId: 'member' }),
    (err) => err instanceof InvitationError && err.code === 'already-exists',
  );
  assert.throws(
    () => validateGroupInvitation(null, { fromUserId: 'captain', toUserId: 'newbie' }),
    (err) => err instanceof InvitationError && err.code === 'not-found',
  );
});

test('場次邀約：公開場次可邀未報名球友，限熟人場次限主揪／幹部／管理者', () => {
  const now = new Date('2027-01-01T10:00:00Z');
  const future = new Date('2027-01-02T10:00:00Z');
  const past = new Date('2026-12-31T10:00:00Z');
  const openEvent = {
    status: 0,
    startTime: future,
    organizerId: 'host',
    organizerPlaying: true,
  };
  const inviteOnlyEvent = {
    status: 3,
    startTime: future,
    organizerId: 'host',
    groupId: 'g1',
  };
  const group = { adminId: 'captain', officerIds: ['officer'] };

  // 公開場次：任何人都可以邀請尚未報名的球友
  assert.doesNotThrow(() => validateEventInvitation(openEvent, {
    fromUserId: 'playerA',
    toUserId: 'playerB',
    now,
  }));

  // 已報名或是上場中的主揪不能再被邀請
  assert.throws(
    () => validateEventInvitation(openEvent, {
      fromUserId: 'playerA',
      toUserId: 'playerB',
      isAlreadyParticipant: true,
      now,
    }),
    (err) => err instanceof InvitationError && err.code === 'already-exists',
  );
  assert.throws(
    () => validateEventInvitation(openEvent, {
      fromUserId: 'playerA',
      toUserId: 'host',
      now,
    }),
    (err) => err instanceof InvitationError && err.code === 'already-exists',
  );

  // 已開始或已取消場次不能邀約
  assert.throws(
    () => validateEventInvitation({ ...openEvent, startTime: past }, {
      fromUserId: 'host',
      toUserId: 'playerB',
      now,
    }),
    (err) => err instanceof InvitationError && err.code === 'failed-precondition',
  );
  assert.throws(
    () => validateEventInvitation({ ...openEvent, status: 2 }, {
      fromUserId: 'host',
      toUserId: 'playerB',
      now,
    }),
    (err) => err instanceof InvitationError && err.code === 'failed-precondition',
  );

  // 限熟人場次：一般球友被拒，主揪／球隊幹部／管理者允許
  assert.throws(
    () => validateEventInvitation(inviteOnlyEvent, {
      fromUserId: 'stranger',
      toUserId: 'playerB',
      group,
      now,
    }),
    (err) => err instanceof InvitationError && err.code === 'permission-denied',
  );
  assert.doesNotThrow(() => validateEventInvitation(inviteOnlyEvent, {
    fromUserId: 'host',
    toUserId: 'playerB',
    group,
    now,
  }));
  assert.doesNotThrow(() => validateEventInvitation(inviteOnlyEvent, {
    fromUserId: 'officer',
    toUserId: 'playerB',
    group,
    now,
  }));
  assert.doesNotThrow(() => validateEventInvitation(inviteOnlyEvent, {
    fromUserId: 'admin',
    toUserId: 'playerB',
    isAdmin: true,
    now,
  }));
});

test('接受場次邀約時判斷正取或候補', () => {
  assert.equal(
    decideEventJoinStatus({ existingPlayers: 2, attendeeCount: 5, waitlistCount: 0, maxPlayers: 8 }),
    'attending',
  );
  assert.equal(
    decideEventJoinStatus({ existingPlayers: 2, attendeeCount: 6, waitlistCount: 0, maxPlayers: 8 }),
    'waitlisted',
  );
  // 只要有人在候補，即使有空位也要排候補（先到先得）
  assert.equal(
    decideEventJoinStatus({ existingPlayers: 2, attendeeCount: 4, waitlistCount: 1, maxPlayers: 8 }),
    'waitlisted',
  );
});
