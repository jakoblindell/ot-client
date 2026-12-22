// ot-client#229: Typing å, ä, ö in a text field that wraps its lines (a board, a book). The
// wrapping must hand back the same characters: one too many at the end and
// the marker, drawn beside the last one, jumps to the start of the line.
'use strict';

const path = require('path');

const TAG = '[text-marker-test] ';

module.exports = {
  about: 'the marker stays at the end while typing å, ä, ö (#229)',
  async run(t) {
    const bundle = t.withMod(t.bundle, path.join(__dirname, 'text-marker-driver'), 'zz_test_text_marker');
    const server = await t.serveBundle(bundle);
    const context = await t.browser.newContext();
    try {
      await context.addInitScript(() => { window.otclientConfig = { textMarkerTest: '1' }; });
      const page = await context.newPage();
      const logs = [];
      page.on('console', (m) => logs.push(m.text()));
      await page.goto(server.base + '/');
      const answer = () => logs.find((l) => l.includes(TAG));
      for (const end = Date.now() + 180000; !answer() && Date.now() < end;) await page.waitForTimeout(100);
      const line = answer() || '';
      const at = line.indexOf(TAG + '{');
      if (at < 0) {
        t.check('the driver answered', false, line || logs.slice(-20));
        return;
      }
      const { lengths } = JSON.parse(line.slice(at + TAG.length));
      t.check('every character was typed', lengths.length === 18 && lengths.every(([typed], i) => typed === i + 1), lengths.length);
      const wrong = lengths.filter(([typed, drawn]) => typed !== drawn);
      t.check('the text drawn has no extra characters after any of them', wrong.length === 0, wrong);
    } finally {
      await context.close();
      server.close();
      require('fs').rmSync(bundle, { recursive: true, force: true });
    }
  },
};
