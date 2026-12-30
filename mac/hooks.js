// Adds or removes the Claude Alerts hooks in Claude Code's settings.json. Used by install.sh:
//   osascript -l JavaScript hooks.js add|remove <settings.json> <notify.js>

function isOurs(hook) {
  return !!hook && [hook.command].concat(hook.args || []).join(' ').includes('/claude-notify/notify.js');
}

// Removes our hooks and anything that becomes empty as a result. Everything else stays.
function removeHooks(settings) {
  if (!settings.hooks) return settings;
  let touched = false;
  for (const event of Object.keys(settings.hooks)) {
    const entries = settings.hooks[event];
    if (!Array.isArray(entries) || !entries.some((e) => e && (e.hooks || []).some(isOurs))) continue;
    touched = true;
    const kept = entries
      .map((e) => Object.assign({}, e, { hooks: (e.hooks || []).filter((h) => !isOurs(h)) }))
      .filter((e) => e.hooks.length);
    if (kept.length) settings.hooks[event] = kept;
    else delete settings.hooks[event];
  }
  if (touched && !Object.keys(settings.hooks).length) delete settings.hooks;
  return settings;
}

function addHooks(settings, script) {
  removeHooks(settings);
  if (!settings.hooks) settings.hooks = {};
  const matchers = {
    Notification: 'permission_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input',
    PreToolUse: 'AskUserQuestion|ExitPlanMode',
    Stop: null,
  };
  for (const event of Object.keys(matchers)) {
    const entry = matchers[event] ? { matcher: matchers[event] } : {};
    entry.hooks = [{ type: 'command', command: '/usr/bin/osascript', args: ['-l', 'JavaScript', script], async: true, timeout: 60 }];
    settings.hooks[event] = (settings.hooks[event] || []).concat(entry);
  }
  return settings;
}

if (typeof module !== 'undefined') module.exports = { addHooks, removeHooks };

function run([action, path, script]) {
  ObjC.import('Foundation');
  const fm = $.NSFileManager.defaultManager;
  const present = fm.fileExistsAtPath(path);
  if (!present && action === 'remove') return 'No Claude settings to change.';
  let text = '{}';
  if (present) {
    const s = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null);
    if (s.isNil()) throw new Error(`${path} could not be read, so nothing was changed.`);
    text = s.js.trim() || '{}';
  }
  let settings;
  try { settings = JSON.parse(text); } catch (e) { throw new Error(`${path} is not valid JSON, so nothing was changed. Fix it and run this again.`); }
  if (!settings || typeof settings !== 'object' || Array.isArray(settings)) throw new Error(`${path} does not contain a JSON object, so nothing was changed.`);

  const before = JSON.stringify(settings);
  if (action === 'add') addHooks(settings, script);
  else removeHooks(settings);
  if (present && JSON.stringify(settings) === before) return 'Claude settings were already up to date.';

  let note = '';
  if (present) {
    const backup = `${path}.backup-${new Date().toISOString().replace(/[-:]/g, '').replace('T', '-').slice(0, 15)}`;
    if (!fm.fileExistsAtPath(backup) && !fm.copyItemAtPathToPathError(path, backup, null)) throw new Error('The backup could not be made, so nothing was changed.');
    note = `Backed up your Claude settings to ${backup}\n`;
  }
  if (!$(`${JSON.stringify(settings, null, 2)}\n`).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null)) throw new Error(`${path} could not be written.`);
  return `${note}${action === 'add' ? 'Added the alert hooks to' : 'Removed the alert hooks from'} your Claude settings.`;
}
