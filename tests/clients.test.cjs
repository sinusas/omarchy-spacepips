const assert = require('node:assert/strict');
const { readdirSync, readFileSync } = require('node:fs');
const { join } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

// Exercise the actual model helpers without requiring a running QML engine.
const source = readFileSync(join(__dirname, '..', 'ui', 'Workspaces.qml'), 'utf8');
function helper(name) {
  const start = source.indexOf(`  function ${name}(`);
  assert.notEqual(start, -1);
  const body = source.indexOf('{', start);
  let depth = 1;
  let end = body + 1;
  while (depth && end < source.length) {
    if (source[end] === '{') depth++;
    if (source[end] === '}') depth--;
    end++;
  }
  return source.slice(start, end);
}
function model() {
  const root = { liveClients: [], clientsLoaded: true, showIcons: true, maxIcons: 0, iconFor: c => c.class,
                 groupIcons: false, herdrStatus: true, herdr: { hosts: [] } };
  root.windowClass = c => c.class;
  const context = vm.createContext({ root, IconRules: { fallback: '?' } });
  for (const name of ['addressKey', 'workspaceKey', 'clientsFor', 'hasWindows', 'iconParts', 'groupParts', 'hiddenName', 'hiddenEntry', 'hiddenWanting']) {
    vm.runInContext(helper(name), context);
    root[name] = context[name];
  }
  // What a workspace's icons read as: "chat ×2 terminal".
  root.iconsFor = workspace => Array.from(root.iconParts(workspace), p => p.text + (p.count > 1 ? ' ×' + p.count : '')).join(' ');
  return root;
}
// A property written as a JavaScript value, from the source.
function property(name) {
  const at = source.indexOf(`readonly property var ${name}: `);
  assert.notEqual(at, -1);
  const from = at + `readonly property var ${name}: `.length;
  return vm.runInNewContext('(' + source.slice(from, source.indexOf('\n  ]', from) + 4) + ')');
}
const site = host => cls => cls.startsWith('chrome-' + host + '_');
const client = (address, workspaceId, cls = 'app', extra = {}) => ({
  address, workspace: { id: workspaceId }, class: cls,
  mapped: true, hidden: false, ...extra
});

test('closed windows disappear even if workspace.toplevels is stale', () => {
  const root = model();
  const workspace = { id: 1, toplevels: { values: [{}, {}] } };
  root.liveClients = [client('a', 1, 'chat'), client('b', 1, 'terminal')];
  assert.equal(root.iconsFor(workspace), 'chat terminal');
  root.liveClients = [client('a', 1, 'chat')];
  assert.equal(root.iconsFor(workspace), 'chat');
  root.liveClients = [];
  assert.equal(root.iconsFor(workspace), '');
  assert.equal(root.hasWindows(workspace), false);
});

test('moves update source, destination and scratchpad occupancy', () => {
  const root = model();
  root.liveClients = [client('a', 1)];
  assert.equal(root.hasWindows({ id: 1 }), true);
  root.liveClients = [client('a', 2)];
  assert.equal(root.hasWindows({ id: 1 }), false);
  assert.equal(root.hasWindows({ id: 2 }), true);
  root.liveClients = [client('a', -99)];
  assert.equal(root.hasWindows({ id: 2 }), false);
  assert.equal(root.hasWindows({ id: -99 }), true);
});

test('filters invalid and unmapped clients', () => {
  const root = model();
  root.liveClients = [null, {}, client('a', 1),
    client('b', 1, 'app', { mapped: false }),
    client('d', 2)];
  assert.equal(root.clientsFor({ id: 1 }).length, 1);
  assert.equal(root.hasWindows(null), false);
});

test('icon limits and disabled icons retain their behavior', () => {
  const root = model();
  root.liveClients = [client('a', 1, 'chat'), client('b', 1, 'terminal')];
  root.maxIcons = 1;
  assert.equal(root.iconsFor({ id: 1 }), 'chat +1');
  root.liveClients = [client('a', 1, 'new-title-icon')];
  assert.equal(root.iconsFor({ id: 1 }), 'new-title-icon');
  root.showIcons = false;
  assert.equal(root.iconsFor({ id: 1 }), '');
  assert.equal(root.hasWindows({ id: 1 }), true);
});

test('workspace.toplevels stands in until the first snapshot', () => {
  const root = model();
  root.clientsLoaded = false;
  const workspace = { id: 1, toplevels: { values: [{ class: 'chat' }] } };
  assert.equal(root.iconsFor(workspace), 'chat');
  assert.equal(root.hasWindows({ id: 2 }), false);
  root.clientsLoaded = true;
  assert.equal(root.iconsFor(workspace), '');
});

test('hidden group tabs keep their icons and occupancy', () => {
  const root = model();
  root.liveClients = [client('a', 1, 'chat'),
    client('b', 1, 'terminal', { hidden: true, grouped: ['a', 'b'] })];
  assert.equal(root.iconsFor({ id: 1 }), 'chat terminal');
  root.liveClients = [client('b', 1, 'terminal', { hidden: true })];
  assert.equal(root.hasWindows({ id: 1 }), true);
});

test('events during a running query schedule one follow-up', () => {
  let starts = 0;
  const root = { clientsPending: false };
  const clientsProc = { running: true };
  const clientsDebounce = { start() { starts++; } };
  const context = vm.createContext({ root, clientsProc, clientsDebounce });
  vm.runInContext(helper('refreshClients'), context);
  for (let i = 0; i < 100; i++) context.refreshClients();
  assert.equal(root.clientsPending, true);
  assert.equal(starts, 0);
  clientsProc.running = false;
  const proc = source.slice(source.indexOf('id: clientsProc'));
  const handler = proc.match(/onRunningChanged: \{([\s\S]*?)\n    \}/)[1];
  context.running = false;
  vm.runInContext(handler, context);
  assert.equal(root.clientsPending, false);
  assert.equal(starts, 1);
  context.refreshClients();
  assert.equal(clientsProc.running, true);
});

// Each icon part carries its windows, so the status marks can sit on it.
test('icon parts carry the windows behind each icon', () => {
  const root = model();
  root.liveClients = [client('0x1', 1, 'ghostty', { pid: 42 }), client('0x2', 1, 'zen', { pid: 7 })];
  const parts = root.iconParts({ id: 1 });
  assert.deepEqual(JSON.parse(JSON.stringify(parts.map(p => [p.text, p.clients.map(c => c.address)]))), [['ghostty', ['0x1']], ['zen', ['0x2']]]);
  root.groupIcons = true;
  root.liveClients.push(client('0x3', 1, 'ghostty', { pid: 9 }));
  assert.deepEqual(JSON.parse(JSON.stringify(root.iconParts({ id: 1 })[0].clients.map(c => c.address))), ['0x1', '0x3']);
});

// The two corners. Top-right = doing (live > progress > work > sound),
// bottom-right = wants (wait > ready); the rest only in the hover lines.
function marksModel(extra = {}) {
  const root = Object.assign({
    liveClients: [], herdrStatus: true, appStatus: true, monitorFocused: true,
    herdr: { hosts: [], workspaces: {}, agents: [] }, agentsSeen: {},
    apps: { live: [], sound: [], jobs: [], counts: {} }, urgentWindows: {}, unread: {}, doneUnseen: {}, failedUnseen: {}, jobsRunning: {},
    doingRank: { live: 0, progress: 1, work: 2, sound: 3, busy: 4 }, wantsRank: { wait: 0, ready: 1, unsaved: 2 },
    busyStatus: true, unsavedStatus: true, mediaWindows: {}, countsSeen: {}, currentCounts: {},
    busyIgnored: /^(zen|chrome-.*|com\.mitchellh\.ghostty|org\.omarchy\..*)$/,
    countSources: { github: site('github.com'), classwork: site('classroom.google.com') }, iconFor: c => c.class,
    customCounts: [{ name: 'classwork', launch: 'Classwork', launchClass: 'chrome-classroom.google.com__h-Default', text: 'turned in' }],
    browsers: property('browsers'),
  }, extra);
  const context = vm.createContext({ root });
  root.agentsWereSeen = next => { root.agentsSeen = next; };
  for (const name of ['addressKey', 'workspaceKey', 'chainTarget', 'windowMatches', 'downloadWindow', 'jobsFor', 'herdrWorkspaceOf', 'webApp', 'isBrowser', 'agentsIn', 'herdrAgentsIn', 'claudeIn', 'agentState', 'customCount', 'marksFor', 'notificationWindow', 'countFor', 'countLine', 'closedApps', 'streamsOf', 'unsaved', 'noticeJobs']) {
    vm.runInContext(helper(name), context);
    root[name] = context[name];
  }
  const byPid = {};
  for (const c of root.liveClients) byPid[c.pid] = (byPid[c.pid] || 0) + 1;
  root.windowsByPid = byPid;
  root.herdrNamedWorkspaces = {};
  const live = {}, sound = {};
  for (const ch of root.apps.live) { const p = root.chainTarget(ch.pids); if (p) live[p] = ch.what; }
  for (const ch of root.apps.sound) { const p = root.chainTarget(ch); if (p && byPid[p] === 1) sound[p] = true; }
  root.streamPids = { live, sound };
  root.notificationSkip = ['herdr', 'claude', 'omarchy-action', 'notify-send'];
  const hostWin = root.liveClients.find(c => (root.herdr.hosts || []).includes(c.pid));
  root.herdrWindowPid = hostWin ? hostWin.pid : 0;
  root.unsavedPattern = /^\*|\*$|\*\s+[-–—|:]|\s[-–—]\s.*\*\s|●|\(\*\)|\[modified\]|\(modified\)/i;
  return root;
}

test('a call shows live, not sound; urgent wins the bottom corner', () => {
  const zen = client('0xa', 1, 'zen', { pid: 10 });
  const root = marksModel({ liveClients: [zen],
    apps: { live: [{ pids: [11, 10, 1], what: ['camera', 'mic'] }], sound: [[12, 10, 1]], jobs: [] },
    urgentWindows: { a: true }, unread: { a: 2 } });
  const m = root.marksFor([zen]);
  assert.equal(m.doing, 'live');
  assert.equal(m.wants, 'wait');
  assert.ok(m.lines.some(l => l.startsWith('2 unread')));
  assert.ok(m.lines.includes('Playing sound'));
  assert.ok(m.lines.includes('Live: camera, mic'));
});

test('progress goes to the nearest window up the chain and shows the slowest job', () => {
  const term = client('0xt', 1, 'com.mitchellh.ghostty', { pid: 20 });
  const blender = client('0xb', 1, 'blender', { pid: 30 });
  const root = marksModel({ liveClients: [term, blender], apps: { live: [], sound: [], jobs: [
    { pids: [30, 20, 1], kind: 'progress', fraction: 0.6, state: 'running', label: 'Frame 6/10' },
    { pids: [30, 20, 1], kind: 'progress', fraction: 0.2, state: 'running', label: 'Bake' }] } });
  assert.equal(root.marksFor([term]).doing, '');
  const m = root.marksFor([blender]);
  assert.equal(m.doing, 'progress');
  assert.equal(m.progress, 0.2);
});

test('sound from a process behind several windows marks none of them', () => {
  const a = client('0x1', 1, 'chrome-app.hey.com__-Default', { pid: 5 });
  const b = client('0x2', 1, 'chrome-classroom.google.com__-Default', { pid: 5 });
  const root = marksModel({ liveClients: [a, b], apps: { live: [], sound: [[6, 5]], jobs: [] } });
  assert.equal(root.marksFor([a]).doing, '');
});

test('herdr: blocked wins the bottom, working takes the top, done stays in the list', () => {
  const h = client('0xh', 2, 'org.omarchy.herdr', { pid: 40, title: 'laptop: Work' });
  const root = marksModel({ liveClients: [h], herdr: { hosts: [40], workspaces: {}, agents: [
    { pane: 'p1', ws: 'w1', status: 'blocked', agent: 'claude' },
    { pane: 'p2', ws: 'w1', status: 'working', agent: 'codex' },
    { pane: 'p3', ws: 'w1', status: 'done', agent: 'pi', completion: 3 }] } });
  const m = root.marksFor([h]);
  assert.equal(m.doing, 'work');
  assert.equal(m.wants, 'wait');
  assert.ok(m.lines.some(l => l.startsWith('Finished · pi')));
  assert.equal(m.target.pane, 'p1');
});

test('notifications find their window: web app by site, terminal by pid, herdr skipped', () => {
  const hey = client('0x1', 1, 'chrome-app.hey.com__-Default', { pid: 5 });
  const term = client('0x2', 1, 'com.mitchellh.ghostty', { pid: 9 });
  const root = marksModel({ liveClients: [hey, term] });
  assert.equal(root.notificationWindow({ app: 'Chromium', source: 'https://app.hey.com' }), '1');
  assert.equal(root.notificationWindow({ app: '', appIcon: 'x', senderPid: 9 }), '2');
  assert.equal(root.notificationWindow({ app: 'herdr', senderPid: 9 }), '');
  assert.equal(root.notificationWindow({ app: 'Ghostty', source: 'Ghostty', senderPid: 77 }), '2');
  assert.equal(root.notificationWindow({ app: 'Chromium', source: 'mail.google.com' }), '');
});

test('a pane process lands on the herdr window; downloads and busy spells are working arcs', () => {
  const h = client('0xh', 1, 'org.omarchy.herdr', { pid: 40 });
  const zen = client('0xz', 2, 'zen', { pid: 50 });
  const root = marksModel({ liveClients: [h, zen], herdr: { hosts: [40], servers: [99], agents: [] },
    apps: { live: [], sound: [], jobs: [
      { pids: [77, 99, 1], kind: 'progress', fraction: 0.3, state: 'running', label: 'Uploading' },
      { pids: [51, 50, 1], kind: 'download', fraction: null, state: 'running', label: 'Downloading x · 3 MB' },
      { pids: [50, 1], kind: 'busy', fraction: null, state: 'running', label: 'Busy' }] } });
  assert.equal(root.marksFor([h]).doing, 'progress');
  const z = root.marksFor([zen]);
  assert.equal(z.doing, 'work');
  assert.ok(z.lines.some(l => l.startsWith('Downloading x')));
  assert.ok(!z.lines.some(l => l.startsWith('Busy')));   // zen is in busyIgnore
});

test('media paused beats an open stream; playing marks a web app by its page', () => {
  const yt = client('0xy', 1, 'chrome-www.youtube.com__-Default', { pid: 5 });
  const root = marksModel({ liveClients: [yt], apps: { live: [], sound: [[6, 5]], jobs: [] }, mediaWindows: { y: 'playing' } });
  assert.equal(root.marksFor([yt]).doing, 'sound');
  const paused = marksModel({ liveClients: [client('0xb', 1, 'blender', { pid: 8 })], apps: { live: [], sound: [[8]], jobs: [] }, mediaWindows: { b: 'paused' } });
  assert.equal(paused.marksFor(paused.liveClients).doing, '');
});

test('counts mark green until seen; unsaved is the quietest mark', () => {
  const gh = client('0xg', 1, 'chrome-github.com__-Default', { pid: 5 });
  const root = marksModel({ liveClients: [gh], currentCounts: { github: 2 } });
  assert.equal(root.marksFor([gh]).wants, 'ready');
  root.countsSeen = { github: 2 };
  assert.equal(root.marksFor([gh]).wants, '');
  const b = client('0xb', 1, 'blender', { pid: 8, title: '* scene.blend - Blender 5.2' });
  const r2 = marksModel({ liveClients: [b] });
  assert.equal(r2.marksFor([b]).wants, 'unsaved');
  const t = client('0xt', 1, 'com.mitchellh.ghostty', { pid: 9, title: 'vim *notes*' });
  assert.equal(r2.unsaved(t), false);
});

test('a file can name its window: presenting is live on Remmina, a poll fills on its web page', () => {
  const rem = client('0xr', 3, 'org.remmina.Remmina', { pid: 60, title: 'Presenting Seat 4' });
  const con = client('0xc', 3, 'chrome-poll.local__-Default', { pid: 5, title: 'Poll' });
  const other = client('0xo', 3, 'chrome-github.com__-Default', { pid: 5 });
  const root = marksModel({ liveClients: [rem, con, other], apps: { live: [], sound: [], jobs: [
    { pids: [], kind: 'progress', windowClass: '^org\\.remmina\\.Remmina$', windowTitle: '^Presenting', live: true, fraction: null, state: 'running', label: 'Presenting Seat 4' },
    { pids: [], kind: 'progress', windowClass: '^chrome-poll\\.local__', fraction: 0.5, state: 'running', label: 'Question: 12/24 answered', wants: 'wait' }] } });
  assert.equal(root.marksFor([rem]).doing, 'live');
  const c = root.marksFor([con]);
  assert.equal(c.doing, 'progress');
  assert.equal(c.wants, 'wait');
  assert.equal(root.marksFor([other]).doing, '');
});

// Windows of one app share an icon only while they want the same thing.
test('grouped icons split on green and amber, and count within each', () => {
  const root = model();
  root.groupIcons = true;
  root.liveClients = ['0x1', '0x2', '0x3', '0x4', '0x5'].map(a => client(a, 1, 'zen')).concat(client('0x6', 1, 'blender'));
  const shape = () => JSON.parse(JSON.stringify(root.iconParts({ id: 1 }).map(p => [p.text, p.count, p.clients.map(c => c.address)])));
  assert.deepEqual(shape(), [['zen', 5, ['0x1', '0x2', '0x3', '0x4', '0x5']], ['blender', 1, ['0x6']]]);
  root.wantsByWindow = { 1: 'wait', 2: 'ready', 4: 'ready' };
  assert.deepEqual(shape(), [['zen', 2, ['0x3', '0x5']], ['zen', 2, ['0x2', '0x4']], ['zen', 1, ['0x1']], ['blender', 1, ['0x6']]]);
  root.maxIcons = 1;   // the cap counts apps, and hides none of a shown app's windows
  assert.deepEqual(shape().map(p => p.slice(0, 2)), [['zen', 2], ['zen', 2], ['zen', 1], ['+1', 1]]);
});

test('a job that ends: done is green, failed is amber, gone is nothing', () => {
  const end = (last, focused = '') => {
    const w = client('0xt', 1, 'com.mitchellh.ghostty', { pid: 20 });
    const job = { id: 'run-1', pids: [30, 20, 1], kind: 'progress', fraction: null, state: 'running', label: 'Build' };
    const root = marksModel({ liveClients: [w], focusedAddress: focused, apps: { ok: true, live: [], sound: [], jobs: [job] } });
    root.noticeJobs();
    root.apps = { ok: true, live: [], sound: [], jobs: last ? [Object.assign({}, job, last)] : [] };
    root.noticeJobs();
    return root.marksFor([w]);
  };
  // The writer may be gone by then (its pid leads to no window): the id is what counts.
  assert.equal(end({ state: 'done', pids: [30] }).wants, 'ready');
  const failed = end({ state: 'failed', label: 'Build (exit 2)' });
  assert.equal(failed.wants, 'wait');
  assert.ok(failed.lines.includes('Failed · Build (exit 2)'));
  assert.equal(end(null).wants, '');
  assert.equal(end({ state: 'failed' }, 't').wants, '');   // it failed in front of you
});

test('an old result does not colour a later job on the same window', () => {
  const w = client('0xt', 1, 'com.mitchellh.ghostty', { pid: 20 });
  const old = { id: 'a', pids: [20], kind: 'progress', state: 'failed', label: 'Old' };
  const job = { id: 'b', pids: [20], kind: 'progress', fraction: null, state: 'running', label: 'New' };
  const root = marksModel({ liveClients: [w], apps: { ok: true, live: [], sound: [], jobs: [old, job] } });
  root.noticeJobs();
  root.apps = { ok: true, live: [], sound: [], jobs: [old, Object.assign({}, job, { state: 'done' })] };
  root.noticeJobs();
  assert.equal(root.marksFor([w]).wants, 'ready');
});

test('a busy CPU is its own quiet mark, below sound', () => {
  const b = client('0xb', 1, 'blender', { pid: 8 });
  const jobs = [{ id: 'busy:8', pids: [8], kind: 'busy', fraction: null, state: 'running', label: 'Busy · 2.0 cores' }];
  assert.equal(marksModel({ liveClients: [b], apps: { live: [], sound: [], jobs } }).marksFor([b]).doing, 'busy');
  assert.equal(marksModel({ liveClients: [b], apps: { live: [], sound: [[8]], jobs } }).marksFor([b]).doing, 'sound');
});

test('a hidden window shows only while it wants you and you are not on it', () => {
  const root = model();
  root.hiddenWorkspaces = ['agent'];
  const at = (address, name) => client(address, name === 'agent' ? -1337 : 1, 'chromium', { workspace: { id: name === 'agent' ? -1337 : 1, name } });
  root.liveClients = [at('0x1', 'agent'), at('0x2', 'agent'), at('0x3', '1'), at('0x4', 'special:messages')];
  const shown = () => Array.from(root.hiddenWanting(), c => c.address);
  assert.deepEqual(shown(), []);
  root.wantsByWindow = { 1: 'wait', 3: 'wait', 4: 'ready' };
  assert.deepEqual(shown(), ['0x1']);
  root.focusedAddress = '1';
  assert.deepEqual(shown(), []);
});

test('a custom count shows on its own only while its app is closed, and until it is looked at', () => {
  const root = marksModel({ currentCounts: { classwork: 3 } });
  assert.deepEqual(Array.from(root.closedApps()[0].marks.lines), ['3 turned in']);
  assert.equal(root.closedApps()[0].marks.wants, 'ready');
  root.countsSeen = { classwork: 3 };
  assert.equal(root.closedApps().length, 0);
  const win = client('0x9', 2, 'chrome-classroom.google.com__h-Default', { pid: 5 });
  const open = marksModel({ currentCounts: { classwork: 3 }, liveClients: [win] });
  assert.equal(open.closedApps().length, 0);
  assert.equal(open.marksFor([win]).wants, 'ready');
});

test('the scratchpad menu moves only real window addresses, to and from the right place', () => {
  const ran = [];
  const root = { bar: { run: c => ran.push(c) }, scratchpadName: 'special:scratchpad', activeKey: 3 };
  const context = vm.createContext({ root, Util: { shellQuote: x => `'${x}'` } });
  for (const name of ['windowDispatch', 'workspaceTarget', 'luaText', 'moveWindow']) { vm.runInContext(helper(name), context); root[name] = context[name]; }
  context.moveWindow('0xab', true);
  assert.match(ran[0], /address:0xab", workspace = "special:scratchpad", follow = false/);
  context.moveWindow('0xab', false);
  assert.match(ran[1], /workspace = "3".*&& hyprctl dispatch .*focus/);
  context.moveWindow('0xab"; exec', true);
  assert.equal(ran.length, 2);
  root.activeKey = 'name:a "b" ]]';
  context.moveWindow('0xab', false);
  assert.ok(ran[2].includes('workspace = "name:a \\"b\\" ]]"'));   // a name cannot end the text it is in
});

test('the right-click menu offers only what applies', () => {
  const zen = (a, ws, extra = {}) => client(a, ws, 'zen', { pid: 7, title: 'Page ' + a, ...extra });
  const make = (clients, extra = {}) => {
    const root = marksModel(Object.assign({ liveClients: clients, activeKey: 1, showScratchpad: true,
      newWindowAction: cls => cls === 'zen' ? {} : null, privateWindowAction: cls => cls === 'zen' ? {} : null, appName: cls => cls, playersOf: () => [], isGeneric: c => c.class.startsWith('odd'), displayWorkspaceId: id => id }, extra));
    const context = vm.createContext({ root });
    for (const name of ['clearable', 'hereName', 'menuModel']) { vm.runInContext(helper(name), context); root[name] = context[name]; }
    return root;
  };
  const texts = rows => Array.from(rows, r => (r.inner ? '  ' : '') + (r.kind === 'line' ? '-' : r.text));
  const one = [zen('0x1', 1)];
  assert.deepEqual(texts(make(one).menuModel(one, false, '')),
    ['Page 0x1', 'Go to window', 'Put in the scratchpad', '-', 'New window', 'Private window', '-', 'Close', '-', 'Spacepips settings…']);
  const two = [zen('0x1', 1), zen('0x2', 2)];
  const root = make(two, { unread: { 2: 1 }, apps: { live: [], jobs: [], counts: {}, sound: [[9, 7]], streams: [{ node: 61, pids: [9, 7], muted: false }] } });
  assert.deepEqual(texts(root.menuModel(two, false, '0x2')),
    ['zen', 'Page 0x1', 'Page 0x2', '  Bring here (workspace 1)', '  Put in the scratchpad', '  Close', '-', 'New window', 'Private window', 'Clear pips', 'Mute', '-', 'Spacepips settings…']);
  assert.deepEqual(Array.from(root.streamsOf(two, false)), [61]);
  const mixed = [zen('0x1', 1), client('0x3', 1, 'blender', { pid: 8, title: 'Scene' })];
  assert.deepEqual(texts(make(mixed).menuModel(mixed, true, '')), ['Scratchpad · bring to workspace 1', 'Page 0x1', 'Scene', '-', 'Spacepips settings…']);
  const b = [mixed[1]];
  assert.deepEqual(texts(make(b, { apps: { live: [], jobs: [], counts: {}, sound: [], streams: [{ node: 62, pids: [8], muted: true }] } }).menuModel(b, true, '')),
    ['Scene', 'Bring here (workspace 1)', 'Show in the scratchpad', '-', 'Unmute', '-', 'Close', '-', 'Spacepips settings…']);
  // Here is the workspace in front, by its name if it has one.
  assert.equal(texts(make(b, { activeKey: 'name:mail' }).menuModel(b, true, ''))[1], 'Bring here (mail)');
  assert.equal(texts(make(b, { activeKey: -1 }).menuModel(b, true, ''))[1], 'Bring here');
  // Only an app without an icon of its own is offered one, and only when the icon is that one app's.
  const odd = [client('0x4', 1, 'odd', { title: 'T' })];
  assert.deepEqual(texts(make(odd).menuModel(odd, false, '')).slice(-2), ['Draw an icon for odd…', 'Spacepips settings…']);
  const long = [client('0x5', 1, 'odd' + 'x'.repeat(90), { title: 'T' })];
  assert.ok(texts(make(long).menuModel(long, false, '')).at(-2).length < 50);
  const both = odd.concat(long);
  assert.equal(texts(make(both).menuModel(both, true, '')).some(t => t.startsWith('Draw')), false);
});

test('the icon whose menu is open, also after its windows part ways', () => {
  const root = { menuClients: [client('0x1', 1), client('0x2', 1)] };
  const windowMenu = { open: true };
  const context = vm.createContext({ root, windowMenu });
  vm.runInContext(helper('menuIsFor'), context);
  assert.equal(context.menuIsFor([client('0x2', 1)]), true);
  assert.equal(context.menuIsFor([client('0x3', 1)]), false);
  assert.equal(context.menuIsFor(undefined), false);
  windowMenu.open = false;
  assert.equal(context.menuIsFor([client('0x2', 1)]), false);
});

function iconRules() {
  const context = vm.createContext({ console });
  vm.runInContext(readFileSync(join(__dirname, '..', 'ui', 'IconRules.js'), 'utf8').replace('.pragma library', ''), context);
  return context;
}

test('apps: found by class or the last part of it, never by title', () => {
  const rules = iconRules();
  const { resolve, fallback, appIcon } = rules;
  for (const cls of ['org.gnome.resources', 'net.nokyan.resources', 'omaview', 'omacalc', 'folio', 'localsend', 'org.kde.kdenlive', 'kdenlive', 'mullvad vpn', 'opera'])
    assert.ok(appIcon(cls) && resolve(cls, '') === appIcon(cls), cls);
  assert.equal(resolve('odd', 'resources'), fallback);
  assert.equal(resolve('odd', ''), fallback);
  assert.equal(resolve('', 'constructor'), fallback);
  assert.equal(resolve('org.odd.constructor', ''), fallback);
  // An app that is hosted on GitHub is not GitHub; the site is.
  assert.equal(resolve('io.github.someone.odd', ''), fallback);
  assert.notEqual(resolve('chrome-github.com__-default', ''), fallback);
  assert.equal(resolve('page.codeberg.someone.odd', ''), fallback);
  assert.equal(resolve('code', ''), resolve('com.visualstudio.code', ''));
  // A terminal or browser still goes by its title first.
  assert.notEqual(resolve('org.gnome.ptyxis', 'nvim'), appIcon('org.gnome.ptyxis'));
  // "Citizen" in a page's title is not Zen, and a Windows VM is not just any remote desktop.
  assert.equal(resolve('chromium', 'citizen kane - chromium'), resolve('chromium', ''));
  assert.equal(resolve('app.zen_browser.zen', ''), resolve('zen', ''));
  assert.notEqual(resolve('zen', ''), resolve('firefox', ''));
  assert.notEqual(resolve('xfreerdp', 'windows vm - omarchy'), resolve('xfreerdp', 'freerdp: desk'));
  assert.equal(resolve('xfreerdp', 'freerdp: desk'), appIcon('rustdesk'));
  // Your own rules come before all of it.
  rules.setCustom([{ match: '^omaview$', icon: 'X' }], '/icons/');
  assert.equal(resolve('omaview', ''), 'X');
  assert.equal(resolve('folio', ''), appIcon('folio'));
});

test('the table of apps: one character per icon, each app once, as it is looked up', () => {
  const seen = new Set();
  for (const { icon, apps } of iconRules().apps) {
    assert.equal([...icon].length, 1, apps);
    for (const app of apps.split(', ')) {
      assert.match(app, /^[a-z0-9@._/ -]+$/);
      assert.ok(!seen.has(app), app + ' twice');
      seen.add(app);
    }
  }
});

test('Clear pip clears what a look would, and leaves a blocked agent', () => {
  const herdr = client('0x5', 1, 'org.omarchy.herdr', { pid: 5, title: 'herdr' });
  const agents = [{ pane: 'a', status: 'done', completion: 3 }, { pane: 'b', status: 'blocked', completion: 1 }];
  const looked = [];
  const root = { agentsSeen: { z: 1 }, addressKey: a => a.slice(2), lookedAt: k => looked.push(k), agentsIn: () => agents,
    agentsWereSeen: next => { root.agentsSeen = next; } };
  const context = vm.createContext({ root });
  vm.runInContext(helper('clearMarks'), context);
  context.clearMarks(herdr);
  assert.deepEqual(looked, ['5']);
  assert.deepEqual({ ...root.agentsSeen }, { z: 1, a: 3 });
});

test('web apps and notifications work for every browser', () => {
  const root = marksModel();
  for (const cls of ['chrome-app.hey.com__-Default', 'brave-app.hey.com__-Default', 'msedge-app.hey.com__-Profile_1', 'vivaldi-app.hey.com__-Default'])
    assert.equal(root.webApp(cls), 'app.hey.com', cls);
  for (const cls of ['google-chrome', 'brave-browser', 'chromium', 'zen', 'chrome-abcdefghijklmnop-Default', '']) assert.equal(root.webApp(cls), '', cls);
  const yes = [['firefox', 'firefox'], ['mozilla firefox', 'org.mozilla.firefox'], ['zen', 'zen'], ['zen browser', 'app.zen_browser.zen'], ['brave', 'brave-browser'],
    ['microsoft edge', 'microsoft-edge'], ['google chrome', 'google-chrome'], ['chromium', 'chromium'], ['vivaldi', 'vivaldi-stable'], ['librewolf', 'librewolf']];
  for (const [name, cls] of yes) assert.ok(root.isBrowser(name, cls), name);
  assert.ok(!root.isBrowser('chromium', 'google-chrome'));
  assert.ok(!root.isBrowser('zenity', 'zen'));
  assert.ok(!root.isBrowser('brave', 'brave-app.hey.com__-Default'));
  const brave = marksModel({ liveClients: [client('0x1', 1, 'brave-github.com__-Default', { pid: 5 }), client('0x2', 1, 'brave-browser', { pid: 5 })] });
  assert.equal(brave.notificationWindow({ app: 'Brave', source: 'https://github.com' }), '1');
  assert.equal(brave.notificationWindow({ app: 'Brave', source: 'https://example.com' }), '2');
});

test('Claude Code marks the terminal it runs in, once', () => {
  const agent = (id, extra) => ({ pane: 'claude:' + id, agent: 'claude', status: 'blocked', title: 'Fix the build', completion: 0, ...extra });
  const kitty = client('0x1', 1, 'kitty', { pid: 10, title: 'zsh' });
  const apps = agents => ({ live: [], sound: [], jobs: [], counts: {}, agents });
  let root = marksModel({ liveClients: [kitty], apps: apps([agent('a', { pids: [12, 11, 10] })]) });
  const m = root.marksFor([kitty]);
  assert.equal(m.wants, 'wait');
  assert.deepEqual({ ...m.target }, { kind: 'window', address: '0x1' });
  // Two windows of one process: the one titled after the session.
  const g1 = client('0x2', 1, 'com.mitchellh.ghostty', { pid: 20, title: '✳ Fix the build' });
  const g2 = client('0x3', 1, 'com.mitchellh.ghostty', { pid: 20, title: 'zsh' });
  root = marksModel({ liveClients: [g1, g2], apps: apps([agent('b', { pids: [22, 20], status: 'working' })]) });
  assert.equal(root.marksFor([g1]).doing, 'work');
  assert.equal(root.marksFor([g2]).doing, '');
  // Inside herdr, herdr's own list has it.
  const h = client('0x4', 1, 'org.omarchy.herdr', { pid: 40 });
  root = marksModel({ liveClients: [h], herdr: { ok: true, hosts: [40], servers: [99], workspaces: {}, agents: [] }, apps: apps([agent('c', { pids: [100, 99] })]) });
  assert.equal(root.marksFor([h]).wants, '');
});

test('a finished session is seen when its window shows it', () => {
  const win = client('0x1', 1, 'foot', { pid: 10, title: '✳ Something else' });
  const root = marksModel({ liveClients: [win], focusedAddress: '1', apps: { live: [], sound: [], jobs: [], counts: {},
    agents: [{ pane: 'claude:a', pids: [11, 10], agent: 'claude', status: 'done', title: 'Fix the build', completion: 1 }] } });
  const context = vm.createContext({ root });
  vm.runInContext(helper('markAgentsSeen'), context);
  assert.equal(root.marksFor([win]).wants, 'ready');
  context.markAgentsSeen();
  assert.equal(root.marksFor([win]).wants, 'ready');   // another tab is in front
  win.title = '✳ Fix the build';
  context.markAgentsSeen();
  assert.equal(root.marksFor([win]).wants, '');
});

test('hidden workspaces: by name, or with a command', () => {
  const root = model();
  root.hiddenWorkspaces = ['notes', { name: 'agent', show: 'bring-up' }];
  assert.equal(root.hiddenEntry({ workspace: { name: 'agent' } }).show, 'bring-up');
  assert.equal(root.hiddenEntry({ workspace: { name: 'notes' } }), 'notes');
  assert.equal(root.hiddenEntry({ workspace: { name: '1' } }), null);
});

test('the settings card and the widget agree with the manifest', () => {
  const read = f => readFileSync(join(__dirname, '..', f), 'utf8');
  const schema = JSON.parse(read('manifest.json')).barWidget.schema;
  const card = read('ui/SettingsCard.qml');
  for (const option of schema) {
    const used = source.match(new RegExp(`root\\.setting\\("${option.key}", ([^)]*)\\)`));
    assert.ok(used, option.key + ' is not read by the widget');
    assert.equal(used[1], JSON.stringify(option.defaultValue), option.key);
    if (option.type !== 'string') assert.ok(card.includes(`key: "${option.key}"`), option.key + ' is not on the card');
  }
  for (const [, key] of card.matchAll(/(?:key|when): "(\w+)"/g)) assert.ok(schema.some(o => o.key === key), key);
});

test('a changed setting leaves the others alone', () => {
  let saved;
  const root = { settings: { id: 'x', customCounts: [1], showEmpty: false }, moduleName: 'x',
    bar: { shell: { updateEntryInline: (name, entry) => { saved = [name, entry]; } } } };
  const context = vm.createContext({ root });
  vm.runInContext(helper('saveSettings'), context);
  context.saveSettings({ showEmpty: true });
  assert.deepEqual(JSON.parse(JSON.stringify(saved)), ['x', { id: 'x', customCounts: [1], showEmpty: true }]);
});

test('the icon list has each open app once: without an icon first, then by name', () => {
  const root = { liveClients: [client('0x1', 1, 'zen'), client('0x2', 2, 'zen'), client('0x3', 1, 'blender'), client('0x4', 1, ''), client('0x5', 1, 'odd')],
    appName: cls => cls === 'zen' ? 'Zen' : cls, drawnIcon: cls => cls === 'zen' ? 'svg:/z' : '', isGeneric: c => c.class === 'odd' };
  const context = vm.createContext({ root });
  vm.runInContext(helper('openApps'), context);
  assert.deepEqual(JSON.parse(JSON.stringify(context.openApps())), [{ cls: 'odd', name: 'odd', drawn: false, generic: true },
    { cls: 'blender', name: 'blender', drawn: false, generic: false }, { cls: 'zen', name: 'Zen', drawn: true, generic: false }]);
});

test('workspaces that have only a name', () => {
  const root = model();
  const named = name => ({ type: 'normal', name });   // Hyprland gives them no number
  root.liveClients = [client('0x1', 0, 'chat', { workspace: named('mail') }), client('0x2', 0, 'zen', { workspace: named('web') }), client('0x3', 1)];
  assert.equal(root.workspaceKey(named('mail')), 'name:mail');
  assert.equal(root.workspaceKey({ id: -1337, name: 'mail' }), 'name:mail');
  assert.equal(root.workspaceKey({ id: 4, name: 'four' }), 4);
  assert.equal(root.iconsFor(named('mail')), 'chat');
  assert.equal(root.workspaceKey({ id: -1, name: '1' }), 1);   // Quickshell, just started
  assert.equal(root.iconsFor({ id: -1, name: '1' }), 'app');
  assert.equal(root.hasWindows(named('other')), false);
});

test('apps without an icon share the stand-in, not a group', () => {
  const root = model();
  root.groupIcons = true;
  root.iconFor = c => c.class.startsWith('term') ? 'T' : '?';
  root.liveClients = [client('0x1', 1, 'odd'), client('0x2', 1, 'other'), client('0x3', 1, 'odd'), client('0x4', 1, 'term-a'), client('0x5', 1, 'term-b')];
  assert.deepEqual(Array.from(root.iconParts({ id: 1 }), p => p.text + p.count), ['?2', '?1', 'T2']);
});

test('theme colors: any quotes, numbered names, comments', () => {
  const context = vm.createContext({});
  vm.runInContext(helper('readColors'), context);
  const read = text => ({ ...context.readColors(text) });
  assert.deepEqual(read(`green = "#00ff00" # leaf\nred='#ff0000'\nblue = #0000ff\nbad = "#12345"\nodd = "#111111'`),
    { green: '#00ff00', red: '#ff0000', blue: '#0000ff' });
  assert.equal(read('color3 = "#ffaa00"').yellow, '#ffaa00');
  assert.equal(read('color3 = "#ffaa00"\nyellow = "#ffff00"').yellow, '#ffff00');
  assert.deepEqual(read(''), {});
});

test('notifications: old ones are not news, each counts once, also between the two files', () => {
  const kitty = client('0x1', 1, 'kitty', { pid: 10 });
  const root = marksModel({ liveClients: [kitty], notificationKeys: null, focusedAddress: '',
    apps: { ok: true, live: [], sound: [], jobs: [], notifications: null } });
  const context = vm.createContext({ root });
  vm.runInContext(helper('countNotifications'), context);
  const note = key => ({ key, app: 'thing', appIcon: '', source: 'thing', senderPid: 10 });
  const show = rows => { root.apps = { ok: true, live: [], sound: [], jobs: [], notifications: rows }; context.countNotifications(); return root.unread['1'] || 0; };
  context.countNotifications();
  assert.equal(root.notificationKeys, null);   // nothing read yet: no baseline
  assert.equal(show([note('old')]), 0);
  assert.equal(show([note('new'), note('old')]), 1);
  assert.equal(show([note('old')]), 1);        // on its way to the history
  assert.equal(show([note('old'), note('new')]), 1);
  root.focusedAddress = '1';
  assert.equal(show([note('seen')]), 1);
});

test('a job too short to be seen running still leaves its pip, once', () => {
  const w = client('0xt', 1, 'com.mitchellh.ghostty', { pid: 20 });
  const job = (id, at) => ({ id, at, pids: [20], kind: 'progress', fraction: 1, state: 'done', label: id, doneLabel: id });
  const root = marksModel({ liveClients: [w], jobsEnded: null, apps: { ok: true, live: [], sound: [], jobs: [job('before', 1)] } });
  const look = (...jobs) => { root.apps = { ok: true, live: [], sound: [], jobs }; root.noticeJobs(); return root.marksFor([w]).wants; };
  assert.equal(look(job('before', 1)), '');            // from before the bar started
  assert.equal(look(job('before', 1), job('quick', 2)), 'ready');
  root.doneUnseen = {};
  assert.equal(look(job('before', 1), job('quick', 2)), '');
  assert.equal(look(job('quick', 3)), 'ready');        // the same job, run again
});

test('jobs that ended in another folder are not news', () => {
  const w = client('0xt', 1, 'com.mitchellh.ghostty', { pid: 20 });
  const job = (id, at) => ({ id, at, pids: [20], kind: 'progress', fraction: 1, state: 'done', label: id, doneLabel: id });
  const root = marksModel({ liveClients: [w], jobsEnded: null, apps: { ok: true, live: [], sound: [], jobs: [] } });
  const look = (folder, ...jobs) => { root.apps = { ok: true, live: [], sound: [], folder, jobs }; root.noticeJobs(); return root.marksFor([w]).wants; };
  look('/a');
  assert.equal(look('/b', job('long ago', 1)), '');
  assert.equal(look('/b', job('long ago', 1), job('now', 2)), 'ready');
});

test('the service: what is switched off is gone at once, and it stops after its last widget', () => {
  const service = readFileSync(join(__dirname, '..', 'ui', 'Service.qml'), 'utf8');
  const calls = [];
  const root = { noApps: { ok: false, agents: [], jobs: [] }, options: null, widgets: {}, config: '' };
  const context = vm.createContext({ root, unused: { stop: () => calls.push('stop'), restart: () => calls.push('restart') } });
  for (const name of ['stillWanted', 'attach', 'detach']) {
    const at = service.indexOf(`function ${name}(`);
    vm.runInContext(service.slice(at, service.indexOf('\n  }\n', at) + 4), context);
  }
  const data = { ok: true, agents: ['a'], jobs: ['j'] };
  const kept = options => { root.options = options; return JSON.parse(JSON.stringify(context.stillWanted(data))); };
  assert.deepEqual(kept({ apps: true, claude: true }), data);
  assert.deepEqual(kept({ apps: true }), { ok: true, agents: [], jobs: ['j'] });
  assert.deepEqual(kept({ claude: true }), { ok: true, agents: ['a'], jobs: [] });
  assert.deepEqual(kept({}), root.noApps);
  assert.deepEqual(kept(null), root.noApps);
  context.attach('w1', 'A'); context.attach('w2', 'B');
  assert.equal(root.config, 'B');
  context.detach('w1');
  assert.deepEqual(calls, ['stop', 'stop']);
  context.detach('w2');
  assert.equal(calls.pop(), 'restart');
});

test('a download marks one window of a browser and its web apps, not all', () => {
  const chrome = client('0xb', 1, 'google-chrome', { pid: 10 }), second = client('0xc', 2, 'google-chrome', { pid: 10 });
  const hey = client('0xa', 1, 'chrome-app.hey.com__-Default', { pid: 10 }), notes = client('0xd', 3, 'kitty', { pid: 30 });
  const job = state => ({ ok: true, live: [], sound: [], jobs: [{ id: 'd', pids: [10], kind: 'download', fraction: null, state, label: 'a.zip', doneLabel: 'a.zip' }] });
  const finish = focused => {
    const root = marksModel({ liveClients: [hey, chrome, second, notes], focusedAddress: focused, apps: job('running') });
    root.noticeJobs(); root.apps = job('done'); root.noticeJobs();
    return Object.keys(root.doneUnseen);
  };
  assert.deepEqual(finish('d'), ['b']);     // in another app
  assert.deepEqual(finish('a'), ['b']);     // in the web app: it is not the web app's
  assert.deepEqual(finish('b'), []);        // in front of you
  assert.deepEqual(finish('c'), []);
  const only = marksModel({ liveClients: [hey], focusedAddress: '', apps: job('running') });
  assert.equal(only.jobsFor(hey).length, 1);
});

test('a notification goes to the web app it names, before the browser that shares its process', () => {
  const chrome = client('0xb', 1, 'google-chrome', { pid: 10 }), hey = client('0xa', 1, 'chrome-app.hey.com__-Default', { pid: 10 });
  const root = marksModel({ liveClients: [chrome, hey] });
  assert.equal(root.notificationWindow({ app: 'Google Chrome', source: 'app.hey.com', senderPid: 10 }), 'a');
  assert.equal(root.notificationWindow({ app: 'Google Chrome', source: 'example.com', senderPid: 10 }), 'b');
});

test('sound: a muted player is silent, and a click goes to the window that plays', () => {
  const a = client('0xa', 1, 'mpv', { pid: 10 }), b = client('0xb', 1, 'mpv', { pid: 11 });
  const stream = muted => ({ live: [], sound: [], jobs: [], streams: [{ node: 5, pids: [11], muted }] });
  const loud = marksModel({ liveClients: [a, b], mediaWindows: { b: 'playing' }, apps: stream(false) }).marksFor([a, b]);
  assert.equal(loud.doing, 'sound');
  assert.equal(loud.target.address, '0xb');
  const quiet = marksModel({ liveClients: [a, b], mediaWindows: { b: 'playing' }, apps: stream(true) }).marksFor([a, b]);
  assert.equal(quiet.doing, '');
  assert.deepEqual([...quiet.lines], ['Muted']);
});

test('a herdr agent: its window comes to the front too', () => {
  const ran = [], started = [];
  const root = { focusWorkspace: id => ran.push('workspace ' + id), bar: { run: line => ran.push(line) } };
  const context = vm.createContext({ root, windowMenu: {}, Util: { shellQuote: t => t }, Quickshell: { execDetached: o => started.push([...o.command].join(' ')) } });
  vm.runInContext(helper('activateMarks'), context);
  context.activateMarks(2, { target: { kind: 'agent', pane: 'w1:p2', address: '0xab' } });
  assert.match(ran.join(), /address:0xab/);
  assert.deepEqual(started, ['herdr agent focus w1:p2']);
  ran.length = 0;
  context.activateMarks(2, { target: null });
  assert.deepEqual(ran, ['workspace 2']);
});

test('a busyIgnore that is no regular expression falls back to the standard one', () => {
  const at = source.indexOf('readonly property var busyIgnored: ') + 'readonly property var busyIgnored: '.length;
  const body = source.slice(at, source.indexOf('\n  }\n', at) + 4);
  const value = given => vm.runInNewContext('(() => ' + body + ')()', { console: { warn() {} },
    root: { browserClasses: '^zen$', terminalClasses: '^foot$', setting: (_, standard) => given || standard } });
  assert.ok(value('').test('zen'));
  assert.ok(value('(').test('foot'));
  assert.ok(value('^mine$').test('mine') && !value('^mine$').test('zen'));
});

// The body of a LimitedRead's onComplete, by the id it has.
function complete(id) {
  const at = source.slice(source.indexOf(`id: ${id}`));
  return at.match(/onComplete: function\(text\) \{([\s\S]*?)\n    \}\n/)[1];
}

test('a snapshot that is cut off or no list leaves the last one', () => {
  const root = { liveClients: ['last'], clientsLoaded: true, workspaceRules: ['last'], rulesLoaded: true, revision: 0 };
  const run = (id, text) => vm.runInNewContext(`(function() {${complete(id)}\n})()`, { root, text });
  for (const text of ['[{"address": "0x1", "cla', '{}', 'null', 'no Hyprland']) {
    run('clientsProc', text);
    run('rulesProc', text);
    assert.deepEqual(root.liveClients, ['last']);
    assert.deepEqual(root.workspaceRules, ['last']);
  }
  run('clientsProc', '[{"address": "0x1"}]');
  assert.equal(root.liveClients[0].address, '0x1');
  run('rulesProc', '[{"workspaceString": "3", "monitor": "DP-1"}]');
  assert.equal(root.workspaceRules[0].id, 3);
});

test('monitor blocks: a half-written file leaves the last ones', () => {
  const root = { blockByMonitor: {}, highestBlock: -1 };
  const context = vm.createContext({ root });
  vm.runInContext(helper('readBlocks'), context);
  context.readBlocks('0\teDP-1\tPanel\n1\tDP-2\tDell\n');
  assert.deepEqual({ ...root.blockByMonitor }, { 'eDP-1': 0, 'DP-2': 1 });
  for (const text of ['', '0\teDP-1\tPa', '0\teDP-1\tPanel\n1\tDP']) {
    context.readBlocks(text);
    assert.deepEqual({ ...root.blockByMonitor }, { 'eDP-1': 0, 'DP-2': 1 });
    assert.equal(root.highestBlock, 1);
  }
  context.readBlocks('\n');   // what a missing file counts as
  assert.equal(root.highestBlock, -1);
});

test('the shell reads files and commands only through the limits', () => {
  const ui = join(__dirname, '..', 'ui');
  for (const file of readdirSync(ui).filter(f => f.endsWith('.qml'))) {
    const text = readFileSync(join(ui, file), 'utf8');
    if (file !== 'LimitedRead.qml') assert.doesNotMatch(text, /StdioCollector/, file);
    if (file !== 'LimitedFile.qml') assert.doesNotMatch(text, /FileView \{/, file);
  }
  const watcher = readFileSync(join(ui, 'LimitedFile.qml'), 'utf8');
  assert.match(watcher, /preload: false/);
  assert.doesNotMatch(watcher, /\.text\(\)|\.data\(\)|onLoaded/);
});
