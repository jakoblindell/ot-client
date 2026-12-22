// ot-client#215: blood on a tile with a grass border. The real client puts a
// splash on such a tile without a stack position, as the server's packet does
// (splash-border-driver, added to a copy of the bundle); the splash must go
// after the border, where the server has it, or the border is not drawn.
'use strict';

const path = require('path');

const GROUND = 100, BORDER = 101, SPLASH = 102, PLAIN_SPLASH = 103;
const TAG = '[splash-border-test] ';

module.exports = {
  about: 'blood goes after the ground border of its tile (#215)',
  async run(t) {
    const bundle = t.withMod(t.bundle, path.join(__dirname, 'splash-border-driver'), 'zz_test_splash_border');
    const server = await t.serveBundle(bundle);
    const context = await t.browser.newContext();
    try {
      await context.addInitScript(() => { window.otclientConfig = { splashBorderTest: '1' }; });
      const page = await context.newPage();
      const logs = [];
      page.on('console', (m) => logs.push(m.text()));
      await page.goto(server.base + '/');
      const answer = () => logs.find((l) => l.includes(TAG));
      for (const end = Date.now() + 180000; !answer() && Date.now() < end;) await page.waitForTimeout(100);
      const line = answer() || '';
      const at = line.indexOf(TAG + '{');
      if (at < 0) {
        t.check('the driver answered', false, logs.slice(-20));
        return;
      }
      const got = JSON.parse(line.slice(at + TAG.length));
      const same = (name, list, want) => t.check(name, JSON.stringify(list) === JSON.stringify(want), list);
      same('ground, border, then blood', got.bordered, [GROUND, BORDER, SPLASH]);
      same("removing the blood by the server's stack position leaves the border", got.removed, [GROUND, BORDER]);
      same('a splash that is not on-bottom stays right after the ground', got.plain, [GROUND, PLAIN_SPLASH, BORDER]);
    } finally {
      await context.close();
      server.close();
      require('fs').rmSync(bundle, { recursive: true, force: true });
    }
  },
};
