// 球友邀約的純邏輯驗證，不碰資料庫，方便單獨單元測試。

const MAX_MESSAGE_LENGTH = 100;
const INVITATION_TYPES = new Set(['group', 'event']);

class InvitationError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

/** 球隊隊長或幹部。 */
function canManageGroup(group, uid) {
  if (!group || !uid) return false;
  return group.adminId === uid || (group.officerIds || []).includes(uid);
}

/** 驗證送出邀約的輸入參數。 */
function validateInvitationInput({ type, targetId, toUserId, message, fromUserId }) {
  if (!INVITATION_TYPES.has(type)) {
    throw new InvitationError('invalid-argument', '邀約類型無效。');
  }
  if (typeof targetId !== 'string' || !targetId || targetId.includes('/')) {
    throw new InvitationError('invalid-argument', '邀約目標編號無效。');
  }
  if (typeof toUserId !== 'string' || !toUserId || toUserId.includes('/')) {
    throw new InvitationError('invalid-argument', '受邀球友編號無效。');
  }
  if (toUserId === fromUserId) {
    throw new InvitationError('invalid-argument', '不能邀請自己。');
  }
  if (message !== undefined && message !== null && typeof message !== 'string') {
    throw new InvitationError('invalid-argument', '邀約留言格式無效。');
  }
  const trimmedMessage = typeof message === 'string' ? message.trim() : '';
  if ([...trimmedMessage].length > MAX_MESSAGE_LENGTH) {
    throw new InvitationError('invalid-argument', `邀約留言最多 ${MAX_MESSAGE_LENGTH} 字。`);
  }
  return { type, targetId, toUserId, message: trimmedMessage };
}

/** 驗證球隊邀約的權限與狀態。 */
function validateGroupInvitation(group, { fromUserId, toUserId }) {
  if (!group) {
    throw new InvitationError('not-found', '找不到球隊。');
  }
  if (!canManageGroup(group, fromUserId)) {
    throw new InvitationError('permission-denied', '只有球隊隊長或幹部可以邀請球友加入。');
  }
  if ((group.memberIds || []).includes(toUserId)) {
    throw new InvitationError('already-exists', '這位球友已經是球隊成員了。');
  }
}

/** 驗證場次邀約的權限與狀態。 */
function validateEventInvitation(
  event,
  { fromUserId, toUserId, isAdmin = false, group = null, isAlreadyParticipant = false, now = new Date() },
) {
  if (!event) {
    throw new InvitationError('not-found', '找不到場次。');
  }
  const startTime = event.startTime && typeof event.startTime.toDate === 'function'
    ? event.startTime.toDate()
    : event.startTime;
  if (![0, 3].includes(event.status) || !(startTime instanceof Date) || startTime <= now) {
    throw new InvitationError('failed-precondition', '這個場次已開始、已取消或不開放報名。');
  }
  if (event.status === 3) {
    const allowed = event.organizerId === fromUserId
      || isAdmin
      || (group && canManageGroup(group, fromUserId));
    if (!allowed) {
      throw new InvitationError('permission-denied', '限熟人場次只有主揪或球隊幹部可以發出邀約。');
    }
  }
  if (isAlreadyParticipant || (event.organizerPlaying && event.organizerId === toUserId)) {
    throw new InvitationError('already-exists', '這位球友已經報名這個場次了。');
  }
}

/** 接受場次邀約時判斷進入正取或候補（單人報名，與規則一致）。 */
function decideEventJoinStatus(event) {
  const existingPlayers = event.existingPlayers ?? 0;
  const attendeeCount = event.attendeeCount ?? 0;
  const waitlistCount = event.waitlistCount ?? 0;
  const maxPlayers = event.maxPlayers ?? 0;
  return waitlistCount === 0 && existingPlayers + attendeeCount + 1 <= maxPlayers
    ? 'attending'
    : 'waitlisted';
}

module.exports = {
  MAX_MESSAGE_LENGTH,
  InvitationError,
  canManageGroup,
  validateInvitationInput,
  validateGroupInvitation,
  validateEventInvitation,
  decideEventJoinStatus,
};
