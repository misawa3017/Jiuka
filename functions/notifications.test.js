const test = require('node:test');
const assert = require('node:assert/strict');
const {
  participantChangeNotice,
  eventChangeNotice,
  removedNotice,
  joinRequestNotice,
  joinReviewedNotice,
  groupInviteNotice,
  eventInviteNotice,
  invitationRespondedNotice,
} = require('./notifications');

const at = (ms) => ({ toMillis: () => ms });
const event = { title: '週三晚間籃球', venue: '大安運動中心', status: 0 };

test('候補轉正取才通知本人', () => {
  assert.equal(
    participantChangeNotice({ status: 'waitlisted' }, { status: 'attending' }, event).type,
    'promoted',
  );
  assert.equal(participantChangeNotice({ status: 'attending' }, { status: 'attending', paid: true }, event), null);
  assert.equal(participantChangeNotice({ status: 'attending' }, { status: 'waitlisted' }, event), null);
});

test('取消場次優先於其他變動', () => {
  const notice = eventChangeNotice(
    { ...event, updatedAt: at(1) },
    { ...event, status: 2, updatedAt: at(2) },
  );
  assert.equal(notice.type, 'cancelled');
  assert.match(notice.body, /週三晚間籃球/);
});

test('主揪編輯（updatedAt 改變）才通知，報名人數變動不通知', () => {
  assert.equal(eventChangeNotice({ ...event }, { ...event, updatedAt: at(5) }).type, 'updated');
  assert.equal(eventChangeNotice({ ...event, updatedAt: at(5) }, { ...event, updatedAt: at(5), attendeeCount: 3 }), null);
});

test('費用確定只通知正取', () => {
  const notice = eventChangeNotice(
    { ...event },
    { ...event, costConfirmedAt: at(9), finalCostPerPerson: 180 },
  );
  assert.equal(notice.type, 'costConfirmed');
  assert.equal(notice.attendingOnly, true);
  assert.match(notice.body, /180 元/);
});

test('沒有活動名稱時用球館名稱', () => {
  assert.match(removedNotice({ venue: '三重運動中心' }).body, /三重運動中心/);
});

test('入隊申請與審核結果的通知內容', () => {
  const group = { name: '三重夜貓籃球隊' };
  assert.match(joinRequestNotice(group, '阿德').body, /阿德 申請加入 三重夜貓籃球隊/);
  assert.equal(joinReviewedNotice(group, true).type, 'joinApproved');
  assert.equal(joinReviewedNotice(group, false).type, 'joinRejected');
});

test('球隊與場次邀約通知與回覆通知內容', () => {
  const gNotice = groupInviteNotice({ name: '大安匹克球社' }, '小明', '週六早上一起打');
  assert.equal(gNotice.type, 'groupInvite');
  assert.match(gNotice.body, /小明 邀請你加入球隊「大安匹克球社」：週六早上一起打/);

  const eNotice = eventInviteNotice(event, '小美');
  assert.equal(eNotice.type, 'eventInvite');
  assert.match(eNotice.body, /小美 邀請你參加「週三晚間籃球」/);

  const acceptedGroup = invitationRespondedNotice(
    { type: 'group', targetTitle: '大安匹克球社', toUserName: '阿凱' },
    '阿凱',
    true,
  );
  assert.equal(acceptedGroup.type, 'inviteAccepted');
  assert.match(acceptedGroup.body, /阿凱 已接受邀請，加入「大安匹克球社」/);

  const acceptedEvent = invitationRespondedNotice(
    { type: 'event', targetTitle: '週三晚間籃球', toUserName: '阿凱' },
    '阿凱',
    true,
  );
  assert.equal(acceptedEvent.type, 'inviteAccepted');
  assert.match(acceptedEvent.body, /阿凱 已接受邀請並報名「週三晚間籃球」/);

  const declined = invitationRespondedNotice(
    { type: 'event', targetTitle: '週三晚間籃球', toUserName: '阿凱' },
    '阿凱',
    false,
  );
  assert.equal(declined.type, 'inviteDeclined');
  assert.match(declined.body, /阿凱 這次無法參加「週三晚間籃球」/);
});
