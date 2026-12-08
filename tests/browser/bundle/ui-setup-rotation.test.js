// ot-client#111: the touch layout's "Build your UI" offer when the phone
// turns. The real client on an iPhone profile, with a fake online character
// over the touch layout preview (ui-setup-driver, added to a copy of the
// bundle). Each step does what the client does (layout() offers again after
// a resize) and checks the sheet on the screen and what is marked as done.
'use strict';

const path = require('path');

const IPHONE = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';
const PORTRAIT = { width: 393, height: 660 };
const LANDSCAPE = { width: 852, height: 375 };
const FIRST = "Let's build your UI";
const PORTRAIT_TOO = 'Set up portrait too?';
const LANDSCAPE_TOO = 'Set up landscape too?';

// Each step: [what is done, the sheet then (its title, or null for none),
// the orientations marked done then (p = portrait, l = landscape)]
const SCENARIOS = {
  'landscape arranged, offer in portrait, turned': [
    ['marklandscape'],
    ['offer', PORTRAIT_TOO, 'l'],
    ['landscape', null, 'l'],
    ['offer', null, 'l'],
    ['portrait', PORTRAIT_TOO, 'l'],
  ],
  'first time, offer in portrait, turned, Use the default': [
    ['offer', FIRST, ''],
    ['landscape', FIRST, ''],
    ['skip', null, 'l'],
    ['offer', null, 'l'],
    ['portrait', PORTRAIT_TOO, 'l'],
    ['skip', null, 'pl'],
    ['landscape', null, 'pl'],
  ],
  'no turn, Use the default': [
    ['marklandscape'],
    ['offer', PORTRAIT_TOO, 'l'],
    ['skip', null, 'pl'],
    ['offer', null, 'pl'],
    ['landscape', null, 'pl'],
  ],
  'portrait arranged, offer in landscape, turned and back, Start': [
    ['markportrait'],
    ['landscape'],
    ['offer', LANDSCAPE_TOO, 'p'],
    ['portrait', null, 'p'],
    ['landscape', LANDSCAPE_TOO, 'p'],
    ['start', null, 'p'],
  ],
};

async function scenario(t, base, name, steps) {
  const context = await t.browser.newContext({ hasTouch: true, isMobile: true, viewport: PORTRAIT, deviceScaleFactor: 1, userAgent: IPHONE });
  await context.addInitScript(() => { window.otclientConfig = { uiSetupTest: '1' }; });
  const page = await context.newPage();
  const states = [];
  const logs = [];
  page.on('console', (m) => {
    const text = m.text();
    logs.push(text);
    const i = text.indexOf('[ui-setup-test] {');
    if (i >= 0) states.push(JSON.parse(text.slice(i + '[ui-setup-test] '.length)));
  });
  try {
    await page.goto(base + '/');
    const until = async (pred, ms) => {
      const end = Date.now() + ms;
      while (Date.now() < end) {
        if (pred()) return true;
        await page.waitForTimeout(100);
      }
      return false;
    };
    if (!await until(() => states.some((s) => s.tag === 'ready'), 180000)) {
      t.check(`[${name}] the client started`, false, logs.filter((l) => !/Downloading/.test(l)).slice(-20));
      return;
    }
    let seq = 0;
    const command = async (c) => {
      const n = states.length;
      await page.evaluate(([s, c]) => { window.otclientConfig.uiSetupTestCmd = s + ':' + c; }, [++seq, c]);
      if (!await until(() => states.length > n, 10000)) throw new Error(`no answer to "${c}"`);
      return states[states.length - 1];
    };
    for (const [action, sheet, done] of steps) {
      let s;
      if (action === 'portrait' || action === 'landscape') {
        await page.setViewportSize(action === 'portrait' ? PORTRAIT : LANDSCAPE);
        await page.waitForTimeout(1200);
        // (what layout() does after a resize)
        s = await command('offer');
        if (sheet === undefined) continue;
        t.check(`[${name}] turned to ${action}: the screen is ${action}`, s.orient === action, s.screen);
      } else {
        s = await command(action);
        if (sheet === undefined) continue;
      }
      const label = `[${name}] ${action === 'portrait' || action === 'landscape' ? 'turned to ' + action : action}`;
      t.check(`${label}: ${sheet ? `sheet "${sheet}"` : 'no sheet'}`, s.sheet === sheet, s.sheet);
      const marked = (s.done.portrait ? 'p' : '') + (s.done.landscape ? 'l' : '');
      t.check(`${label}: done = ${JSON.stringify(done)}`, marked === done, s.done);
      if (action === 'start') t.check(`${label}: the setup runs`, s.running === true, s.running);
    }
    const errors = logs.filter((l) => /\[ui-setup-test\] error|LUA ERROR|Lua exception/i.test(l));
    t.check(`[${name}] no Lua errors`, errors.length === 0, errors.slice(0, 5));
  } finally {
    await context.close();
  }
}

module.exports = {
  about: 'Build your UI offer after the phone turns (#111)',
  async run(t) {
    const bundle = t.withMod(t.bundle, path.join(__dirname, 'ui-setup-driver'), 'zz_test_ui_setup');
    const server = await t.serveBundle(bundle);
    try {
      for (const [name, steps] of Object.entries(SCENARIOS)) await scenario(t, server.base, name, steps);
    } finally {
      server.close();
      require('fs').rmSync(bundle, { recursive: true, force: true });
    }
  },
};
