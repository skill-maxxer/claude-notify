// Logic shared with the Mac version. Run with: node --test tests/
const test = require('node:test');
const assert = require('node:assert');
const n = require('../mac/notify.js');
const { addHooks, removeHooks } = require('../mac/hooks.js');

test('bad config values fall back one by one', () => {
  const c = n.mergeConfig(n.defaultConfig(), {
    soundEnabled: 'maybe', finished: { volume: 500, repeat: 2, accentColor: 'red' }, needsInput: null, popup: { position: 'top-left', size: 7 }, extra: 1,
  });
  assert.strictEqual(c.soundEnabled, true);
  assert.strictEqual(c.finished.volume, 50);
  assert.strictEqual(c.finished.repeat, 2);
  assert.strictEqual(c.finished.accentColor, '#3FA66B');
  assert.strictEqual(c.needsInput.volume, 80);
  assert.strictEqual(c.popup.position, 'top-left');
  assert.strictEqual(c.popup.size, 'medium');
  assert.ok(!('extra' in c));
  for (const junk of [null, 3, 'x', []]) assert.deepStrictEqual(n.mergeConfig(n.defaultConfig(), junk), n.defaultConfig());
});

test('only events that wait on the user alert', () => {
  const kind = (e) => (n.readEvent(e) || {}).kind;
  const stop = (type, status) => kind({ hook_event_name: 'Stop', background_tasks: [{ type, status }] });
  assert.strictEqual(kind({ hook_event_name: 'Stop' }), 'finished');
  assert.strictEqual(stop('subagent', 'running'), undefined);
  assert.strictEqual(stop('subagent', 'completed'), 'finished');
  assert.strictEqual(stop('shell', 'running'), 'finished');
  assert.strictEqual(kind({ hook_event_name: 'Notification', notification_type: 'permission_prompt' }), 'needsInput');
  assert.strictEqual(kind({ hook_event_name: 'Notification', notification_type: 'idle_prompt' }), undefined);
  assert.strictEqual(kind({ hook_event_name: 'PreToolUse', tool_name: 'AskUserQuestion' }), 'needsInput');
  assert.strictEqual(kind({ hook_event_name: 'PermissionRequest', tool_name: 'AskUserQuestion' }), undefined);
  assert.strictEqual(kind({}), undefined);
});

test('the place is recognized', () => {
  assert.strictEqual(n.getPlace({ CLAUDE_CODE_ENTRYPOINT: 'claude-desktop' }), 'desktop');
  assert.strictEqual(n.getPlace({ CLAUDE_CODE_ENTRYPOINT: 'claude-vscode' }), 'vscode');
  assert.strictEqual(n.getPlace({ CLAUDE_CODE_ENTRYPOINT: 'cli', TERM_PROGRAM: 'vscode' }), 'vscode');
  assert.strictEqual(n.getPlace({ CLAUDE_CODE_ENTRYPOINT: 'cli' }), 'terminal');
  assert.strictEqual(n.getPlace({}), 'unknown');
});

test('popup text', () => {
  assert.deepStrictEqual(n.makeContent('finished', '/Users/me/demo/', 'a\n b', 'vscode', 'a3f9xyz'), { title: 'demo is finished', text: 'a b', meta: 'VS Code \u00b7 a3f9' });
  assert.strictEqual(n.makeContent('needsInput', undefined, 'x', 'unknown', '').title, 'Claude needs you');
});

test('popups never overlap or leave the screen', () => {
  const area = { x: -100, y: 40, w: 1200, h: 700 };
  for (const position of ['top-left', 'top-right', 'bottom-left', 'bottom-right', 'top-center']) {
    const taken = [];
    for (;;) {
      const size = taken.length % 2 ? [350, 86] : [440, 110];
      const r = n.pickSlot(area, size[0], size[1], position, taken);
      if (!r) break;
      assert.ok(r.x >= area.x && r.y >= area.y && r.x + r.w <= area.x + area.w && r.y + r.h <= area.y + area.h, position);
      for (const t of taken) assert.ok(r.x >= t.x + t.w || t.x >= r.x + r.w || r.y >= t.y + t.h || t.y >= r.y + r.h, position);
      taken.push(r);
    }
    assert.ok(taken.length >= 5, position);
  }
});

test('hooks merge without touching anything else', () => {
  const original = { model: 'x', hooks: { Stop: [{ hooks: [{ type: 'command', command: 'say done' }] }], Other: [] } };
  const copy = JSON.parse(JSON.stringify(original));
  const script = '/Users/me/.claude/claude-notify/notify.js';
  const once = JSON.stringify(addHooks(copy, script));
  assert.strictEqual(copy.hooks.Stop.length, 2);
  assert.strictEqual(copy.hooks.Stop[1].hooks[0].args[2], script);
  assert.strictEqual(JSON.stringify(addHooks(copy, script)), once);
  assert.deepStrictEqual(removeHooks(copy), original);
  assert.deepStrictEqual(removeHooks(addHooks({}, script)), {});
});
