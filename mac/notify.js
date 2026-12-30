// Claude Alerts for macOS: a sound and a popup when a Claude Code session is waiting.
// Called by Claude Code hooks (JSON on stdin), or by hand with one of the options in USAGE.
// Runs with the osascript that ships with macOS:  osascript -l JavaScript notify.js --test
//
// In this dialect, Objective-C methods without arguments are called without parentheses.

const USAGE = 'Use: notify.js --settings | --test | --status | --sound on|off | --popup on|off | --finished on|off';
const MAX_LIFE_MS = 55000; // Claude Code does not enforce timeouts on async hooks, so we do
const SYSTEM_SOUNDS = '/System/Library/Sounds';
const SOUND_TYPES = /\.(wav|mp3|aiff?|m4a|caf)$/i;

// ---------------------------------------------------------------- pure logic (also tested with Node)

function defaultConfig() {
  return {
    soundEnabled: true,
    popupEnabled: true,
    alertFrom: { terminal: true, vscode: true, desktop: true },
    needsInput: { enabled: true, sound: `${SYSTEM_SOUNDS}/Ping.aiff`, volume: 80, repeat: 1, accentColor: '#E8833A', popupSeconds: 10 },
    finished: { enabled: true, sound: `${SYSTEM_SOUNDS}/Glass.aiff`, volume: 50, repeat: 1, accentColor: '#3FA66B', popupSeconds: 5 },
    popup: { style: 'custom', animation: 'slide', animationMs: 250, position: 'bottom-right', size: 'medium', theme: 'auto', opacity: 95 },
  };
}

const RANGES = { volume: [0, 100], repeat: [1, 3], popupSeconds: [2, 30], animationMs: [0, 2000], opacity: [30, 100] };
const CHOICES = {
  style: ['custom', 'windows', 'system'], // "windows" is accepted so a config copied from a PC still works
  animation: ['slide', 'fade', 'pop', 'none'],
  position: ['top-left', 'top-right', 'bottom-left', 'bottom-right', 'top-center'],
  size: ['small', 'medium', 'large'],
  theme: ['auto', 'light', 'dark'],
};

function isValid(name, value, fallback) {
  if (typeof value !== typeof fallback) return false;
  if (name === 'accentColor') return /^#[0-9a-f]{6}$/i.test(value);
  if (name === 'sound') return value.trim() !== '';
  if (RANGES[name]) return value >= RANGES[name][0] && value <= RANGES[name][1];
  if (CHOICES[name]) return CHOICES[name].includes(value);
  return true;
}

// Copies valid values from source over the defaults. Anything bad keeps its default.
function mergeConfig(target, source) {
  if (!source || typeof source !== 'object') return target;
  for (const key of Object.keys(target)) {
    if (typeof target[key] === 'object') mergeConfig(target[key], source[key]);
    else if (isValid(key, source[key], target[key])) target[key] = RANGES[key] ? Math.round(source[key]) : source[key];
  }
  return target;
}

function getPlace(env) {
  const entry = env.CLAUDE_CODE_ENTRYPOINT || '';
  if (entry.startsWith('claude-desktop')) return 'desktop';
  if (entry.startsWith('claude-vscode') || env.TERM_PROGRAM === 'vscode') return 'vscode';
  return entry === 'cli' ? 'terminal' : 'unknown';
}

// Decides whether a hook event should alert. Returns null, or { kind, text, stamps, checksStamp }.
function readEvent(input) {
  let text = typeof input.message === 'string' ? input.message : '';
  const alert = (kind, fallback, extra) => Object.assign({ kind, text: text || fallback, stamps: false, checksStamp: false }, extra);
  switch (input.hook_event_name) {
    case 'Stop': {
      const tasks = Array.isArray(input.background_tasks) ? input.background_tasks : [];
      // Claude is not really waiting while a subagent is still working.
      if (tasks.some((t) => t && t.type === 'subagent' && /^(running|in_progress|pending|queued)$/.test(t.status))) return null;
      return alert('finished', 'Waiting for your next message');
    }
    case 'Notification':
      if (!['permission_prompt', 'elicitation_dialog', 'elicitation_url_dialog', 'agent_needs_input'].includes(input.notification_type)) return null;
      return alert('needsInput', 'Claude needs your input', { checksStamp: input.notification_type === 'permission_prompt' });
    case 'PreToolUse':
      return alert('needsInput', input.tool_name === 'ExitPlanMode' ? 'Claude has a plan for you to approve' : 'Claude has a question', { stamps: true });
    case 'PermissionRequest':
      if (['AskUserQuestion', 'ExitPlanMode'].includes(input.tool_name)) return null; // PreToolUse already alerted
      return alert('needsInput', 'Claude needs your permission', { stamps: true });
    default:
      return null;
  }
}

function makeContent(kind, cwd, text, place, sessionId) {
  const folder = String(cwd || '').split('/').filter(Boolean).pop() || 'Claude';
  const label = { terminal: 'Terminal', vscode: 'VS Code', desktop: 'Desktop app', unknown: 'Claude Code' }[place];
  const id = String(sessionId || '').slice(0, 4);
  return {
    title: folder + (kind === 'finished' ? ' is finished' : ' needs you'),
    text: String(text).replace(/\s+/g, ' ').slice(0, 200),
    meta: id ? `${label} \u00b7 ${id}` : label,
  };
}

// Finds a free rectangle. Screen coordinates start at the bottom left on a Mac.
function pickSlot(area, w, h, position, taken) {
  const gap = 10;
  const columns = position === 'top-center' ? 1 : Math.max(1, Math.floor(area.w / (w + gap)));
  for (let c = 0; c < columns; c++) {
    for (let d = gap; d <= area.h - h; d += 4) {
      const side = gap + c * (w + gap);
      const x = position.endsWith('-left') ? area.x + side
        : position.endsWith('-right') ? area.x + area.w - w - side
          : area.x + Math.round((area.w - w) / 2);
      const y = position.startsWith('top-') ? area.y + area.h - h - d : area.y + d;
      const clash = taken.some((t) => x < t.x + t.w + gap && t.x < x + w + gap && y < t.y + t.h + gap && t.y < y + h + gap);
      if (!clash) return { x, y, w, h };
    }
  }
  return null;
}

if (typeof module !== 'undefined') {
  module.exports = { defaultConfig, mergeConfig, getPlace, readEvent, makeContent, pickSlot };
}

// ---------------------------------------------------------------- files

let ROOT = '';
let fm = null;
let slotCount = 0;

const inRoot = (name) => `${ROOT}/${name}`;
const exists = (path) => fm.fileExistsAtPath(path);
const remove = (path) => fm.removeItemAtPathError(path, null);
const makeDir = (path) => fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(path, true, $(), null);

function readText(path) {
  const s = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null);
  return s.isNil() ? null : s.js;
}

function writeText(path, text) {
  if (!$(text).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null)) throw new Error('could not write a file');
}

function listDir(path) {
  const items = fm.contentsOfDirectoryAtPathError(path, null);
  return items.isNil() ? [] : ObjC.deepUnwrap(items);
}

// Never pass hook input here: no prompts, commands or message text in the log.
function log(where, error) {
  try {
    const text = String((error && error.message) || error).replace(/\s+/g, ' ').slice(0, 500);
    let old = (exists(inRoot('notify.log')) && readText(inRoot('notify.log'))) || '';
    if (old.length > 90000) old = old.split('\n').slice(-100).join('\n');
    writeText(inRoot('notify.log'), `${old}${new Date().toISOString()} [${where}] ${text}\n`);
  } catch (e) { /* logging must never break an alert */ }
}

// Takes a lock without waiting. macOS drops it if the process dies, so it can never get stuck.
function tryLock(path) {
  if (!exists(path)) fm.createFileAtPathContentsAttributes(path, $(), $());
  const handle = $.NSFileHandle.fileHandleForUpdatingAtPath(path);
  if (handle.isNil()) return null;
  if ($.flock(handle.fileDescriptor, 2 | 4) === 0) return handle; // LOCK_EX | LOCK_NB
  handle.closeFile;
  return null;
}

function readConfig() {
  const config = defaultConfig();
  try {
    const text = exists(inRoot('config.json')) ? readText(inRoot('config.json')) : null;
    if (text) mergeConfig(config, JSON.parse(text));
  } catch (e) { log('config', 'config.json could not be read; using defaults'); }
  return config;
}

function saveConfig(config) {
  const path = inRoot('config.json');
  const old = exists(path) ? readText(path) : null;
  if (old) {
    // Keep a copy of a file we could not parse rather than overwriting it.
    try { JSON.parse(old); } catch (e) { writeText(`${path}.bad`, old); }
  }
  writeText(path, `${JSON.stringify(config, null, 2)}\n`);
}

function resolveSound(name, kind) {
  for (const candidate of [name, defaultConfig()[kind].sound]) {
    const path = candidate.startsWith('/') ? candidate : inRoot(`sounds/${candidate}`);
    if (SOUND_TYPES.test(path) && exists(path)) return path;
  }
  return null;
}

// ---------------------------------------------------------------- sound

function startSound(kind, config) {
  const path = resolveSound(config[kind].sound, kind);
  if (!path) throw new Error('no usable sound file');
  const sound = $.NSSound.alloc.initWithContentsOfFileByReference(path, true);
  if (sound.isNil()) throw new Error('macOS could not open the sound file');
  sound.setVolume(config[kind].volume / 100);
  let left = config[kind].repeat;
  let lock = null;
  let since = Date.now();
  const finish = () => {
    sound.stop;
    if (lock) lock.closeFile;
    return true;
  };
  // Each step returns true once it is finished.
  return () => {
    if (!lock) {
      lock = tryLock(inRoot('state/sound.lock')); // sounds from several sessions play one after another
      if (!lock) return Date.now() - since > 5000;
      if (!sound.play) { log('sound', 'macOS could not play the sound'); return finish(); }
      since = Date.now();
    } else if (!sound.isPlaying || Date.now() - since > 10000) {
      left--;
      if (left <= 0) return finish();
      sound.stop;
      sound.play;
      since = Date.now();
    }
    return false;
  };
}

// ---------------------------------------------------------------- popup

// Each popup holds a lock on a file with its screen rectangle. A file nobody has locked is left over from a crash.
function requestSlot(area, w, h, position) {
  const deadline = Date.now() + 1000;
  let guard = null;
  while (!(guard = tryLock(inRoot('state/slots.lock'))) && Date.now() < deadline) delay(0.02);
  try {
    const taken = [];
    for (const name of listDir(inRoot('state')).filter((n) => n.startsWith('slot-'))) {
      const path = inRoot(`state/${name}`);
      const orphan = tryLock(path);
      if (orphan) { orphan.closeFile; remove(path); continue; }
      const n = (readText(path) || '').split(',').map(Number);
      if (n.length === 4 && n.every(Number.isFinite)) taken.push({ x: n[0], y: n[1], w: n[2], h: n[3] });
    }
    const rect = pickSlot(area, w, h, position, taken);
    if (!rect) throw new Error('no free space on screen for another popup');
    const path = inRoot(`state/slot-${$.NSProcessInfo.processInfo.processIdentifier}-${++slotCount}.txt`);
    writeText(path, [rect.x, rect.y, rect.w, rect.h].join(','));
    const handle = tryLock(path);
    return { rect, release: () => { remove(path); if (handle) handle.closeFile; } };
  } finally {
    if (guard) guard.closeFile;
  }
}

function color(hex) {
  const part = (i) => parseInt(hex.substr(i, 2), 16) / 255;
  return $.NSColor.colorWithSRGBRedGreenBlueAlpha(part(1), part(3), part(5), 1);
}

function makeBox(x, y, w, h, radius, fill, edge) {
  const box = $.NSBox.alloc.initWithFrame($.NSMakeRect(x, y, w, h));
  box.setBoxType(4); // custom
  box.setTitlePosition(0);
  box.setCornerRadius(radius);
  box.setBorderWidth(edge ? 1 : 0);
  box.setFillColor(color(fill));
  box.setBorderColor(color(edge || fill));
  return box;
}

function makeLine(text, x, y, w, size, weight, hex) {
  const label = $.NSTextField.labelWithString(text);
  label.setFont($.NSFont.systemFontOfSizeWeight(size, weight));
  label.setTextColor(color(hex));
  label.setLineBreakMode(4); // cut long text with an ellipsis
  label.setUsesSingleLineMode(true);
  label.setFrame($.NSMakeRect(x, y, w, Math.ceil(size * 1.45)));
  return label;
}

function showPopup(kind, config, content) {
  const p = config.popup;
  const d = {
    small: { w: 290, h: 70, title: 12.5, text: 11.5, meta: 10 },
    medium: { w: 350, h: 86, title: 14.5, text: 13, meta: 11 },
    large: { w: 440, h: 110, title: 18, text: 16, meta: 13 },
  }[p.size];
  let dark = p.theme === 'dark';
  if (p.theme === 'auto') {
    const style = $.NSUserDefaults.standardUserDefaults.stringForKey('AppleInterfaceStyle');
    dark = !style.isNil() && style.js === 'Dark';
  }
  const c = dark
    ? { bg: '#26272B', edge: '#45474D', title: '#FFFFFF', text: '#D6D7DA', meta: '#A3A5AB' }
    : { bg: '#FFFFFF', edge: '#D5D7DB', title: '#1B1C1E', text: '#44464B', meta: '#6A6D74' };

  let screen = $.NSScreen.mainScreen; // the one with the active window
  if (screen.isNil()) screen = $.NSScreen.screens.objectAtIndex(0);
  const v = screen.visibleFrame; // leaves out the menu bar and the Dock
  const slot = requestSlot({ x: v.origin.x, y: v.origin.y, w: v.size.width, h: v.size.height }, d.w, d.h, p.position);

  try {
    const r = slot.rect;
    // A borderless, non-activating panel never takes the keyboard from the app being used.
    const panel = $.NSPanel.alloc.initWithContentRectStyleMaskBackingDefer($.NSMakeRect(r.x, r.y, r.w, r.h), 1 << 7, 2, false);
    panel.setReleasedWhenClosed(false);
    panel.setHidesOnDeactivate(false);
    panel.setBecomesKeyOnlyIfNeeded(true);
    panel.setOpaque(false);
    panel.setBackgroundColor($.NSColor.clearColor);
    panel.setHasShadow(true);
    panel.setLevel(25); // above normal windows
    panel.setCollectionBehavior(1 | 16 | 64 | 256); // every space, not in Cmd-` order, over full-screen apps

    const view = panel.contentView;
    const line = (size) => Math.ceil(size * 1.45);
    const total = line(d.title) + line(d.text) + line(d.meta) + 4;
    let y = Math.round((d.h + total) / 2);
    view.addSubview(makeBox(0, 0, d.w, d.h, 10, c.bg, c.edge));
    view.addSubview(makeBox(9, 12, 5, d.h - 24, 2.5, config[kind].accentColor, null));
    y -= line(d.title); view.addSubview(makeLine(content.title, 22, y, d.w - 36, d.title, 0.3, c.title));
    y -= line(d.text) + 1; view.addSubview(makeLine(content.text, 22, y, d.w - 36, d.text, 0, c.text));
    y -= line(d.meta) + 3; view.addSubview(makeLine(content.meta, 22, y, d.w - 36, d.meta, 0, c.meta));

    const still = p.animation === 'none' || p.animationMs === 0 || $.NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    const opacity = p.opacity / 100;
    const side = p.position.endsWith('-right') ? 1 : p.position.endsWith('-left') ? -1 : 0;
    const place = (t) => { // t runs from 0 (hidden) to 1 (in place)
      const ease = 1 - (1 - t) ** 3;
      let dx = 0;
      let dy = 0;
      if (p.animation === 'slide') { dx = side * 60 * (1 - ease); dy = side ? 0 : 40 * (1 - ease); }
      if (p.animation === 'pop') dy = -18 * (1 - t) * Math.cos(t * Math.PI * 1.5); // a small bounce
      panel.setAlphaValue(opacity * ease);
      panel.setFrameOrigin($.NSMakePoint(r.x + dx, r.y + dy));
    };

    place(still ? 1 : 0);
    panel.orderFrontRegardless;
    const born = Date.now();
    let last = born;
    let left = 1000 * config[kind].popupSeconds;
    let hiding = 0;
    const step = () => {
      const now = Date.now();
      const m = $.NSEvent.mouseLocation;
      const over = m.x >= r.x && m.x <= r.x + r.w && m.y >= r.y && m.y <= r.y + r.h;
      if (!hiding) {
        if (!still) place(Math.min(1, (now - born) / p.animationMs));
        if (!over) left -= now - last;
        if (left <= 0 || now - born > MAX_LIFE_MS - 3000) hiding = now;
      }
      last = now;
      if (!hiding) return false;
      const t = still ? 1 : (now - hiding) / p.animationMs;
      if (t < 1) { place(1 - t); return false; }
      panel.orderOut($());
      slot.release();
      return true;
    };
    step.click = (number) => { if (number === panel.windowNumber && !hiding) hiding = Date.now(); };
    return step;
  } catch (e) {
    slot.release();
    throw e;
  }
}

function showSystemNotification(content) {
  const app = Application.currentApplication();
  app.includeStandardAdditions = true;
  app.displayNotification(content.text, { withTitle: content.title, subtitle: content.meta }); // silent unless given a sound
}

// ---------------------------------------------------------------- alerts

let active = [];

function startUi() {
  ObjC.import('AppKit');
  const app = $.NSApplication.sharedApplication;
  app.setActivationPolicy(1); // no Dock icon
  app.finishLaunching;
}

function startAlert(kind, config, content, withSound, withPopup) {
  if (withPopup) {
    let useSystem = config.popup.style !== 'custom';
    if (!useSystem) {
      try { active.push(showPopup(kind, config, content)); } catch (e) { log('popup', e); useSystem = true; }
    }
    if (useSystem) { try { showSystemNotification(content); } catch (e) { log('system-popup', e); } }
  }
  if (withSound) { try { active.push(startSound(kind, config)); } catch (e) { log('sound', e); } }
}

// Keeps popups and sounds going until all are done, or for at most maxMs.
function waitForAlerts(maxMs) {
  const deadline = Date.now() + maxMs;
  while (active.length && Date.now() < deadline) {
    const event = $.NSApp.nextEventMatchingMaskUntilDateInModeDequeue(0xffffffff, $.NSDate.dateWithTimeIntervalSinceNow(0.015), $.NSDefaultRunLoopMode, true);
    if (!event.isNil()) {
      if (event.type === 1) active.forEach((s) => s.click && s.click(event.windowNumber)); // left click
      $.NSApp.sendEvent(event);
    }
    active = active.filter((step) => {
      try { return !step(); } catch (e) { log('alert', e); return false; }
    });
  }
}

function runHook(env) {
  const data = $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile;
  let input;
  // Parse errors can quote the input, so log only that it happened.
  try { input = JSON.parse($.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding).js); } catch (e) { log('hook', 'stdin was not valid JSON'); return; }
  const event = input && readEvent(input);
  if (!event) return;

  const config = readConfig();
  const place = getPlace(env);
  if (!config[event.kind].enabled) return;
  if (place !== 'unknown' && !config.alertFrom[place]) return;

  // One question must not alert twice: PreToolUse now, then permission_prompt 6 seconds later.
  const id = String(input.session_id || '').replace(/[^A-Za-z0-9_-]/g, '');
  if (id) {
    try {
      const age = (path) => Date.now() - Number(readText(path));
      const stamp = inRoot(`state/last-${id}.txt`);
      if (event.stamps) {
        listDir(inRoot('state')).filter((n) => n.startsWith('last-') && !(age(inRoot(`state/${n}`)) < 86400000)).forEach((n) => remove(inRoot(`state/${n}`)));
        writeText(stamp, String(Date.now()));
      } else if (event.checksStamp && exists(stamp) && age(stamp) < 15000) return;
    } catch (e) { log('dedupe', e); }
  }

  if (!config.soundEnabled && !config.popupEnabled) return;
  startUi();
  startAlert(event.kind, config, makeContent(event.kind, input.cwd, event.text, place, input.session_id), config.soundEnabled, config.popupEnabled);
  waitForAlerts(MAX_LIFE_MS);
}

// ---------------------------------------------------------------- commands

function runTest(env) {
  const config = readConfig();
  const place = getPlace(env);
  startUi();
  // Plays both kinds even if one is switched off, so the test always shows what they look like.
  startAlert('needsInput', config, makeContent('needsInput', '/my-project', 'Claude has a question', place, 'a3f9'), true, true);
  waitForAlerts(2500);
  startAlert('finished', config, makeContent('finished', '/other-project', 'Waiting for your next message', place, 'b7c2'), true, true);
  waitForAlerts(MAX_LIFE_MS);
}

const onOff = (b) => (b ? 'on' : 'off');
const soundName = (path) => path.split('/').pop().replace(/\.[^.]+$/, '');

function statusText() {
  const c = readConfig();
  return [
    `Sound        ${onOff(c.soundEnabled)}`,
    `Popup        ${onOff(c.popupEnabled)}  (${c.popup.style}, ${c.popup.animation}, ${c.popup.position}, ${c.popup.size}, ${c.popup.theme})`,
    `Needs input  ${onOff(c.needsInput.enabled)}  ${c.needsInput.sound}  volume ${c.needsInput.volume}`,
    `Finished     ${onOff(c.finished.enabled)}  ${c.finished.sound}  volume ${c.finished.volume}`,
    `Alerts from  terminal ${onOff(c.alertFrom.terminal)}, VS Code ${onOff(c.alertFrom.vscode)}, desktop ${onOff(c.alertFrom.desktop)}`,
  ].join('\n');
}

function setSwitch(name, value) {
  if (!['on', 'off'].includes(value)) return USAGE;
  const config = readConfig();
  const on = value === 'on';
  if (name === 'sound') config.soundEnabled = on;
  if (name === 'popup') config.popupEnabled = on;
  if (name === 'finished') config.finished.enabled = on;
  saveConfig(config);
  return `${name} is ${value}`;
}

// The settings menu: a list of settings built from standard macOS dialogs. Nothing is saved until "Save and close".
function runSettings() {
  startUi();
  const app = Application.currentApplication();
  app.includeStandardAdditions = true;
  const title = 'Claude Alerts';
  let config = readConfig();

  const pick = (prompt, labels, current) => {
    app.activate();
    const r = app.chooseFromList(labels, { withTitle: title, withPrompt: prompt, defaultItems: current ? [current] : [], okButtonName: 'Choose', cancelButtonName: 'Back' });
    return r === false ? null : r[0];
  };
  const askNumber = (prompt, current, [min, max]) => {
    app.activate();
    const n = Number(app.displayDialog(`${prompt} (${min} to ${max})`, { withTitle: title, defaultAnswer: String(current) }).textReturned);
    if (Number.isFinite(n) && n >= min && n <= max) return Math.round(n);
    app.displayAlert(`Enter a number from ${min} to ${max}.`);
    return current;
  };
  const askSound = (current) => {
    const mine = listDir(inRoot('sounds')).filter((n) => SOUND_TYPES.test(n));
    const system = listDir(SYSTEM_SOUNDS).filter((n) => SOUND_TYPES.test(n)).sort();
    const options = [['Choose a file...', null]].concat(mine.map((n) => [`${n} (yours)`, n]), system.map((n) => [soundName(n), `${SYSTEM_SOUNDS}/${n}`]));
    const label = pick('Sound', options.map((o) => o[0]), (options.find((o) => o[1] === current) || [])[0]);
    if (label === null) return current;
    const value = options.find((o) => o[0] === label)[1];
    return value || String(app.chooseFile({ withPrompt: 'Choose a sound', ofType: ['public.audio'] }));
  };
  const askColor = (current) => {
    const rgb = [1, 3, 5].map((i) => parseInt(current.substr(i, 2), 16) / 255);
    app.activate();
    const chosen = app.chooseColor({ defaultColor: rgb });
    return `#${chosen.map((n) => Math.round(n * 255).toString(16).padStart(2, '0')).join('')}`.toUpperCase();
  };

  for (;;) {
    const items = [];
    const add = (label, action) => items.push([label, action]);
    const flag = (label, object, key) => add(`${label}: ${onOff(object[key])}`, () => { object[key] = !object[key]; });
    const choice = (label, key, options) => add(`${label}: ${config.popup[key]}`, () => { config.popup[key] = pick(label, options || CHOICES[key], config.popup[key]) || config.popup[key]; });

    add('Save and close', () => { saveConfig(config); return true; });
    flag('Play a sound', config, 'soundEnabled');
    flag('Show a popup', config, 'popupEnabled');
    flag('Alert from terminal', config.alertFrom, 'terminal');
    flag('Alert from VS Code', config.alertFrom, 'vscode');
    flag('Alert from desktop app', config.alertFrom, 'desktop');
    for (const [kind, name] of [['needsInput', 'Needs me'], ['finished', 'Finished']]) {
      const k = config[kind];
      flag(`${name} - alert`, k, 'enabled');
      add(`${name} - sound: ${soundName(k.sound)}`, () => { k.sound = askSound(k.sound); });
      add(`${name} - volume: ${k.volume}`, () => { k.volume = askNumber('Volume', k.volume, RANGES.volume); });
      add(`${name} - plays: ${k.repeat}`, () => { k.repeat = askNumber('How many times to play it', k.repeat, RANGES.repeat); });
      add(`${name} - color: ${k.accentColor}`, () => { k.accentColor = askColor(k.accentColor); });
      add(`${name} - seconds on screen: ${k.popupSeconds}`, () => { k.popupSeconds = askNumber('Seconds on screen', k.popupSeconds, RANGES.popupSeconds); });
      add(`${name} - preview`, () => {
        startAlert(kind, config, makeContent(kind, '/my-project', kind === 'finished' ? 'Waiting for your next message' : 'Claude has a question', 'vscode', 'a3f9'), config.soundEnabled, config.popupEnabled);
        waitForAlerts(MAX_LIFE_MS);
      });
    }
    choice('Popup style', 'style', ['custom', 'system']);
    choice('Popup animation', 'animation');
    choice('Popup position', 'position');
    choice('Popup size', 'size');
    choice('Popup theme', 'theme');
    add('Reset to defaults', () => { config = defaultConfig(); });

    app.activate();
    const answer = app.chooseFromList(items.map((i) => i[0]), { withTitle: title, withPrompt: 'Choose a setting to change it.', okButtonName: 'Change', cancelButtonName: 'Close without saving' });
    if (answer === false) return;
    try {
      if (items.find((i) => i[0] === answer[0])[1]()) return;
    } catch (e) {
      if (e.errorNumber !== -128) { log('settings', e); app.displayAlert('That did not work. Details are in notify.log.'); } // -128: Cancel was pressed
    }
  }
}

// ---------------------------------------------------------------- entry point

function print(text) {
  $.NSFileHandle.fileHandleWithStandardOutput.writeData($(`${text}\n`).dataUsingEncoding($.NSUTF8StringEncoding));
}

function run(argv) {
  ObjC.import('Foundation');
  ObjC.import('stdlib');
  ObjC.bindFunction('flock', ['int', ['int', 'int']]);
  ObjC.bindFunction('isatty', ['int', ['int']]);
  fm = $.NSFileManager.defaultManager;
  const info = $.NSProcessInfo.processInfo;
  const env = ObjC.deepUnwrap(info.environment);
  const script = ObjC.deepUnwrap(info.arguments).find((a) => /(^|\/)notify\.js$/.test(a));
  const full = script.startsWith('/') ? script : `${fm.currentDirectoryPath.js}/${script}`;
  ROOT = full.replace(/\/[^/]*$/, '');

  try {
    makeDir(inRoot('state'));
    makeDir(inRoot('sounds'));
    const [option, value] = argv;
    if (option === '--settings') runSettings();
    else if (option === '--test') runTest(env);
    else if (option === '--status') print(statusText());
    else if (['--sound', '--popup', '--finished'].includes(option)) print(setSwitch(option.slice(2), value));
    else if (option || $.isatty(0)) print(USAGE);
    else runHook(env);
  } catch (e) {
    log('main', e);
    if (argv.length) print(`Something went wrong; see ${inRoot('notify.log')}`);
  }
  $.exit(0); // ends here so osascript prints nothing of its own
}
