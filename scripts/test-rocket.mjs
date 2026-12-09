import assert from 'node:assert/strict';
import { readFileSync, statSync } from 'node:fs';
import vm from 'node:vm';
import { eraseRocketAccount, rocketAccountBalance, runRocket } from '../src/rocket.mjs';
import { ROCKET_VIDEO_BYTES, ROCKET_VIDEO_PATH, rocketVideo } from '../src/rocket-video.mjs';

class RoomStorage {
  data = new Map();
  queue = Promise.resolve();
  transaction(callback) {
    const work = this.queue.then(() => callback({
      get: key => structuredClone(this.data.get(key)),
      put: (key, value) => this.data.set(key, structuredClone(value)),
      delete: key => this.data.delete(key),
    }));
    this.queue = work.catch(() => {});
    return work;
  }
}

const storage = new RoomStorage();
let now = 100_000, crash = 200;
const options = { clock: () => now, draw: () => crash };
const alice = { key: 'account-a', name: 'Alice' };
const bob = { key: 'account-b', name: 'Bob' };
const state = identity => runRocket(storage, { action: 'status' }, identity, options);
const { round: opening } = await state(null);
const act = (identity, action, extra = {}) => runRocket(storage, { action, roundId: opening.id, ...extra }, identity, options);

assert.equal((await act(null, 'join', { stake: 100 })).error, 'auth');
assert.equal((await act(alice, 'join', { stake: 125 })).error, 'stake', 'Fractional PC is rejected by the server');
assert.equal((await act(alice, 'join', { stake: 100100 })).error, 'balance');
const entries = await Promise.all([
  act(alice, 'join', { stake: 87500 }), act(alice, 'join', { stake: 87500 }), act(bob, 'join', { stake: 32100 }),
]);
assert.equal(entries[0].balance, 12500, 'Any affordable whole stake is allowed');
assert.equal(entries[1].balance, 12500, 'Retry does not charge twice');
assert.equal(entries[2].balance, 67900);
assert.equal((await act(bob, 'cash')).error, 'not_started');

now = opening.startAt + 2000;
const [a, b, viewer] = await Promise.all([state(alice), state(bob), state(null)]);
assert.deepEqual(a.round, b.round);
assert.deepEqual(b.round, viewer.round);
assert.equal(viewer.balance, null);
assert.equal(viewer.mine, null);
assert.equal(viewer.round.phase, 'flying');
assert.equal(viewer.round.players.length, 2);
assert.ok(!JSON.stringify(viewer).includes('account-a'));
assert.deepEqual(Object.keys(viewer.rules).sort(), ['acceleration', 'capacity', 'rate']);
for (const key of ['crash', 'crashAt', 'endedAt', 'nextAt']) assert.ok(!(key in viewer.round));

const [first, retry] = await Promise.all([act(alice, 'cash'), act(alice, 'cash')]);
assert.equal(first.mine.payout, Math.floor(87500 * first.mine.multiplier / 100));
assert.equal(retry.balance, first.balance);
assert.equal((await state(null)).round.players[0].payout, first.mine.payout);
now = storage.data.get('rocket:round').crashAt;
assert.equal((await act(bob, 'cash')).error, 'ended', 'A click at the crash deadline is too late');
const ended = await state(null);
assert.equal(ended.round.multiplier, 200);
assert.equal(ended.round.players[1].status, 'lost');

now = ended.round.nextAt + 50;
crash = 100;
const next = await state(alice);
assert.equal(next.round.number, 2);
assert.equal(next.round.orbitOffsetMs, ended.round.orbitOffsetMs + ended.round.endedAt - ended.round.startAt,
  'The next round opens on the previous flight’s final panorama position');
assert.equal(next.balance, first.balance, 'Balance persists into the next round');
assert.equal(next.history[0].multiplier, 200);
assert.equal((await act(alice, 'join', { stake: 100 })).error, 'stale');
now = next.round.startAt;
assert.equal((await state(null)).round.phase, 'ended', '×1.00 can end at launch');
now = storage.data.get('rocket:round').nextAt;
crash = 200;
const third = await state(bob);
const bobJoin = () => act(bob, 'join', { roundId: third.round.id, stake: 100 });
assert.equal((await bobJoin()).error, '');
await eraseRocketAccount(storage, bob.key, () => now);
assert.equal(storage.data.has('rocket:wallet:account-b'), false);
assert.equal((await state(null)).round.players.length, 0);
assert.equal((await bobJoin()).error, 'auth', 'A pending request cannot recreate deleted data');
assert.equal((await state(alice)).balance, first.balance);

const sharedRoom = new RoomStorage();
const mainProfile = new RoomStorage();
mainProfile.data.set('profile', { revision: 4, payload: { balance: 42_000.15, inventory: ['keep'] } });
let sharedTime = 1000;
let lostResponse = false;
const wallet = async (_identity, operation) => {
  const reply = await rocketAccountBalance(mainProfile, 'profile', Boolean, { operation }, 1_000_000_000);
  if (lostResponse) { lostResponse = false; throw new Error('Response interrupted'); }
  return reply;
};
const sharedOptions = { wallet, clock: () => sharedTime, draw: () => 240 };
const mainIdentity = () => {
  const entry = mainProfile.data.get('profile');
  return { ...alice, revision: entry.revision, balance: Math.round(entry.payload.balance * 100) };
};
const shared = (body, identity = mainIdentity()) => runRocket(sharedRoom, body, identity, sharedOptions);
const main = await shared({ action: 'status' });
assert.equal(main.balance, 4_200_015);
const wager = { action: 'join', roundId: main.round.id, stake: 4_200_000, revision: 3 };
assert.equal((await shared(wager)).error, 'sync', 'Outdated device cannot overwrite a newer main balance');
assert.equal(mainProfile.data.get('profile').payload.balance, 42_000.15);
wager.revision = 4;
lostResponse = true;
await assert.rejects(shared(wager), /interrupted/);
const spectator = await shared({ action: 'status' }, null);
assert.equal(spectator.round.players.length, 0, 'Only confirmed contributions are public');
const funded = await shared({ action: 'status' });
assert.equal(funded.balance, 15);
assert.equal(funded.round.players[0].stake, 4_200_000);
assert.equal(funded.profile.payload.balance, 0.15);
assert.deepEqual(funded.profile.payload.inventory, ['keep']);
assert.equal((await shared(wager, { ...alice, balance: 4_200_015, revision: 4 })).balance, 15,
  'A concurrent request cannot return the balance from before its confirmed debit');
sharedTime = main.round.startAt + 1800;
const cash = { action: 'cash', roundId: main.round.id };
lostResponse = true;
await assert.rejects(shared(cash), /interrupted/);
const [credited, replayed] = await Promise.all([shared({ action: 'status' }), shared(cash)]);
assert.equal(credited.mine.payout, credited.balance - 15);
assert.equal(replayed.balance, credited.balance);
assert.equal(mainProfile.data.get('profile').revision, 6, 'Retry neither debits nor credits twice');
assert.equal(sharedRoom.data.has('rocket:wallet:account-a'), false);

sharedTime = sharedRoom.data.get('rocket:round').nextAt;
const rollover = await shared({ action: 'status' });
const balanceBeforeLate = rollover.balance;
lostResponse = true;
await assert.rejects(shared({ action: 'join', roundId: rollover.round.id, stake: 1000, revision: rollover.revision }), /interrupted/);
sharedTime = sharedRoom.data.get('rocket:round').nextAt;
const late = await shared({ action: 'status' });
assert.equal(late.balance, balanceBeforeLate, 'An entry unconfirmed before the crash is refunded to the main balance');

const delayedRoom = new RoomStorage();
let delayedTime = 1000;
const delayedOptions = { clock: () => delayedTime, draw: () => 250 };
const delayedRound = (await runRocket(delayedRoom, { action: 'status' }, null, delayedOptions)).round;
const delayed = (action, identity, receivedAt, extra = {}) => runRocket(delayedRoom,
  { action, roundId: delayedRound.id, ...extra }, identity, { ...delayedOptions, receivedAt });
await delayed('join', alice, undefined, { stake: 2500 });
await delayed('join', bob, undefined, { stake: 2500 });
const deadline = delayedRoom.data.get('rocket:round').crashAt;
const arrival = deadline - 100;
delayedTime = arrival;
const multiplierAtArrival = (await delayed('status', alice)).round.multiplier;
delayedTime = deadline + 950;
const acceptedBeforeCrash = await delayed('cash', alice, arrival);
assert.equal(acceptedBeforeCrash.round.phase, 'ended');
assert.equal(acceptedBeforeCrash.mine.multiplier, multiplierAtArrival);
assert.equal(acceptedBeforeCrash.mine.payout, Math.floor(2500 * multiplierAtArrival / 100), 'Internal delay must not consume a timely cash-out');
assert.equal((await delayed('cash', alice, arrival)).balance, acceptedBeforeCrash.balance, 'Replaying a timely request cannot pay twice');
assert.equal((await delayed('cash', bob, deadline)).error, 'ended', 'A request received at the deadline is still late');
assert.equal((await delayed('cash', bob, undefined, { receivedAt: arrival })).error, 'ended', 'Client JSON cannot backdate the request');

const workerSource = readFileSync(new URL('../src/worker.mjs', import.meta.url), 'utf8');
const stamp = vm.runInNewContext(workerSource.slice(workerSource.indexOf('async function stampRocketRequest('), workerSource.indexOf('async function rateLimitResponse('))
  + '\nstampRocketRequest', { ROCKET_INGRESS_HEADER: 'X-Potuzhno-Rocket-Received-At', ROCKET_REQUEST_BYTES: 4096,
  Date: { now: () => 42000 }, Headers, Request, Uint8Array });
const supplied = new Request('https://example.com/api/rocket/main', { method: 'POST', body: '{"action":"cash"}',
  headers: { 'X-Potuzhno-Rocket-Received-At': '1000', 'Content-Type': 'application/json' } });
const stamped = await stamp(supplied);
assert.equal(stamped.headers.get('X-Potuzhno-Rocket-Received-At'), '42000');
assert.deepEqual(await stamped.json(), { action: 'cash' });
assert.equal(await stamp(new Request('https://example.com/api/rocket/main', { method: 'POST', body: 'x'.repeat(4097) })), null);

const controller = readFileSync(new URL('../js/rocket.js', import.meta.url), 'utf8');
const flightCode = controller.slice(controller.indexOf('  function gain('), controller.indexOf('  const errors ='));
let viewNow = 0;
const view = vm.createContext({
  serverTime: () => viewNow,
  displayedFlight: null,
  MAX_SCENE_LEAD_SECONDS: .85,
  localAt: 0,
});
vm.runInContext(flightCode, view);
function receiveFlight(now, serverNow, id = 'one', startAt = 0) {
  const multiplier = Math.floor(100 * Math.exp(a.rules.rate * (serverNow - startAt) / 1000
    + a.rules.acceleration * ((serverNow - startAt) / 1000) ** 2));
  view.localAt = now;
  view.snapshot = { rules: a.rules, round: { id, startAt, multiplier }, serverNow };
}
const readFlight = (ms, mode = 'flying', estimated = ms) => {
  viewNow = estimated;
  return view.flightFrame(mode, ms);
};
const sampleTimes = new Map([[0, 0], [280, 240], [740, 670], [1020, 1000], [1590, 1400]]);
let previousFrame = null;
let multiplierSteps = 0;
let sceneAdvanceDuringLateSample = 0;
for (let ms = 0; ms <= 1900; ms += 10) {
  if (sampleTimes.has(ms)) receiveFlight(ms, sampleTimes.get(ms));
  const estimated = ms === 1020 ? 920 : ms;
  const currentFrame = readFlight(ms, 'flying', estimated);
  assert.ok(currentFrame.value <= view.snapshot.round.multiplier, 'The readout never predicts an unconfirmed multiplier');
  if (previousFrame) {
    const advance = currentFrame.sceneSeconds - previousFrame.sceneSeconds;
    assert.ok(advance > 0 && advance <= .012501, 'The ship advances each frame through polling gaps and clock corrections');
    assert.ok(currentFrame.value >= previousFrame.value, 'The displayed multiplier does not reverse during a flight');
    if (currentFrame.value > previousFrame.value) multiplierSteps++;
    if (ms >= 500 && ms < 740) sceneAdvanceDuringLateSample += advance;
  }
  previousFrame = currentFrame;
}
assert.ok(sceneAdvanceDuringLateSample > .20, 'The ship does not freeze between two delayed snapshots');
assert.ok(multiplierSteps > 15, 'The displayed multiplier grows in smaller steps between snapshots');
const stalled = readFlight(4000);
assert.ok(stalled.sceneSeconds <= 1.4 + .85, 'A connection stall cannot run the scene indefinitely');
view.snapshot.round = { id: 'one', startAt: 0, endedAt: 1640, multiplier: 128 };
const endedFrame = readFlight(4020, 'ended');
assert.equal(endedFrame.value, 128, 'The final multiplier is shown as soon as it arrives');
assert.equal(endedFrame.seconds, 1.64, 'The timer uses the official crash time');
assert.equal(endedFrame.sceneSeconds, stalled.sceneSeconds, 'The ship does not jump backwards on crash');
receiveFlight(10_000, 10_000, 'two', 10_000);
assert.equal(readFlight(10_000, 'open').sceneSeconds, 0, 'The next round returns the ship to the launch point');
assert.equal(readFlight(10_100).value, 100, 'A new round starts at ×1.00 until the server confirms growth');

const poseCode = controller.slice(controller.indexOf('  function rocketPose('), controller.indexOf('  function drawTrail('));
const { rocketPose } = vm.runInNewContext(poseCode + '\n({ rocketPose });');
let checkedPoses = 0;
for (const width of [280, 320, 358, 480, 640, 887, 1216]) {
  for (const height of [325, 390, 485]) {
    const launch = rocketPose(0, width, height);
    const firstFrame = rocketPose(.1, width, height);
    const climb = rocketPose(4, width, height);
    assert(launch.x < width * .25 && launch.y > height * .75, 'The rocket waits in the lower-left corner');
    assert(firstFrame.x - launch.x < width * .01 && launch.y - firstFrame.y < height * .01,
      'The first frame stays near the launch point');
    assert(climb.x > width * .5 && climb.y < height * .60, 'The rocket climbs toward the right');

    let previous = launch;
    for (let tick = 0; tick <= 480; tick++) {
      const pose = rocketPose(tick / 20, width, height);
      const halfWidth = pose.size * (Math.abs(Math.cos(pose.angle)) + .62 * Math.abs(Math.sin(pose.angle))) / 2;
      const halfHeight = pose.size * (Math.abs(Math.sin(pose.angle)) + .62 * Math.abs(Math.cos(pose.angle))) / 2;
      assert(pose.x >= previous.x && pose.y <= previous.y && pose.angle < 0, 'The rocket moves forward and upward');
      assert(pose.x - halfWidth >= 0 && pose.x + halfWidth <= width
        && pose.y - halfHeight >= 0 && pose.y + halfHeight <= height - 20, 'The rocket stays in frame above the footer');
      previous = pose;
      checkedPoses++;
    }
  }
}
console.log(`Rocket launch verified across ${checkedPoses.toLocaleString('en-US')} frames and viewport combinations.`);
console.log('Rocket passed: shared clock/round, observer privacy, whole-PC stakes, atomic entry and payout, deadline, rollover and history.');

globalThis.FixedLengthStream = class extends TransformStream { constructor() { super(); } };
assert.equal(statSync(new URL('..' + ROCKET_VIDEO_PATH, import.meta.url)).size, ROCKET_VIDEO_BYTES);
const assetHeaders = { 'Content-Type': 'video/mp4', 'Content-Length': '10', ETag: '"video"' };
const mockAssets = { fetch(request) {
  assert.equal(request.headers.get('Range'), null);
  assert.equal(request.headers.get('Accept-Encoding'), 'identity');
  const body = request.method === 'HEAD' ? null : new ReadableStream({ start(controller) {
    for (const chunk of ['012', '3456', '789']) controller.enqueue(new TextEncoder().encode(chunk));
    controller.close();
  } });
  return new Response(body, { headers: assetHeaders });
} };
const requestVideo = (headers = {}, method = 'GET') => rocketVideo(new Request('https://example.com' + ROCKET_VIDEO_PATH, { headers, method }), mockAssets);
for (const [range, contentRange, body] of [
  ['bytes=0-1', 'bytes 0-1/10', '01'],
  ['bytes=2-7', 'bytes 2-7/10', '234567'],
  ['bytes=8-', 'bytes 8-9/10', '89'],
  ['bytes=-3', 'bytes 7-9/10', '789'],
]) {
  const response = await requestVideo({ Range: range });
  assert.equal(response.status, 206);
  assert.equal(response.headers.get('Content-Range'), contentRange);
  assert.equal(response.headers.get('Content-Length'), String(body.length));
  assert.equal(await response.text(), body);
}
const head = await requestVideo({}, 'HEAD');
assert.equal(head.headers.get('Accept-Ranges'), 'bytes');
assert.equal(head.headers.get('Content-Length'), '10');
assert.equal(head.body, null);
const unsatisfied = await requestVideo({ Range: 'bytes=10-' });
assert.equal(unsatisfied.status, 416);
assert.equal(unsatisfied.headers.get('Content-Range'), 'bytes */10');
const staleRange = await requestVideo({ Range: 'bytes=2-7', 'If-Range': '"previous-video"' });
assert.equal(staleRange.status, 200);
assert.equal(await staleRange.text(), '0123456789');
const lengthless = await rocketVideo(new Request('https://example.com' + ROCKET_VIDEO_PATH, { headers: { Range: 'bytes=0-1' } }),
  { fetch: () => new Response('01', { headers: { 'Content-Type': 'video/mp4' } }) });
assert.equal(lengthless.headers.get('Content-Range'), `bytes 0-1/${ROCKET_VIDEO_BYTES}`);
assert.equal(await lengthless.text(), '01');
console.log('Rocket video byte ranges passed.');
