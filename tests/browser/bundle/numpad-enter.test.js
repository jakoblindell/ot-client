// ot-client#236: the numeric keypad's Enter is an Enter (it sends chat, as
// the main one does).
'use strict';

const path = require('path');

const TAG = '[numpad-enter-test] ';

module.exports = {
  about: "the numeric keypad's Enter works as Enter (#236)",
  async run(t) {
    const bundle = t.withMod(t.bundle, path.join(__dirname, 'numpad-enter-driver'), 'zz_test_numpad_enter');
    const server = await t.serveBundle(bundle);
    const context = await t.browser.newContext();
    try {
      await context.addInitScript(() => { window.otclientConfig = { numpadEnterTest: '1' }; });
      const page = await context.newPage();
      const logs = [];
      page.on('console', (m) => logs.push(m.text()));
      await page.goto(server.base + '/');
      const count = (what) => logs.filter((l) => l.includes(TAG + what)).length;
      for (const end = Date.now() + 60000; !count('ready') && Date.now() < end;) await page.waitForTimeout(100);
      if (!count('ready')) {
        t.check('the client started', false, logs.slice(-20));
        return;
      }
      // (the page gets no keys before the first click)
      await page.mouse.click(640, 20);
      await page.waitForTimeout(500);
      for (const key of ['Enter', 'NumpadEnter']) {
        const before = count('enter');
        await page.keyboard.press(key, { delay: 50 });
        for (const end = Date.now() + 3000; count('enter') === before && Date.now() < end;) await page.waitForTimeout(50);
        t.check(`${key} is one Enter`, count('enter') === before + 1, count('enter') - before);
      }
    } finally {
      await context.close();
      server.close();
      require('fs').rmSync(bundle, { recursive: true, force: true });
    }
  },
};
