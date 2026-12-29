// ot-client#204: AltGr characters reach the engine as text (browser/shell.html).
// Windows sends AltGr as Ctrl+Alt with the AltGraph modifier state.
'use strict';

module.exports = {
  about: 'AltGr characters are typed on Windows (#204)',
  webkit: false, // AltGr on Windows: WebKit's key events have no AltGraph
  async run(t) {
    const check = t.check;
    const server = await t.serveShell('engine-keys.js');
    const context = await t.browser.newContext();
    try {
      const page = await context.newPage();
      await page.goto(server.base + '/');
      await page.waitForFunction(() => window.otPaste);
      await page.click('#canvas');
      const send = (init) => page.evaluate((init) => {
        engine.keys = [];
        document.dispatchEvent(new KeyboardEvent('keydown', Object.assign({ bubbles: true, cancelable: true }, init)));
        return engine.keys.slice();
      }, init);
      for (const [key, code] of [['@', 'Digit2'], ['{', 'Digit7'], ['€', 'KeyE'], ['\\', 'Minus']]) {
        const keys = await send({ key, code, ctrlKey: true, altKey: true, modifierAltGraph: true });
        check('AltGr ' + key + ' types it', keys.some((k) => k.startsWith('keypress:' + key)), keys);
      }
      let keys = await send({ key: 'c', code: 'KeyC', ctrlKey: true });
      check('Ctrl+C still types nothing', !keys.some((k) => k.startsWith('keypress')), keys);
      keys = await send({ key: 'c', code: 'KeyC', ctrlKey: true, altKey: true });
      check('Ctrl+Alt+C (no AltGr) types nothing', !keys.some((k) => k.startsWith('keypress')), keys);
      keys = await send({ key: 'a', code: 'KeyA' });
      check('plain a types', keys.includes('keypress:a'), keys);
    } finally {
      await context.close();
      server.close();
    }
  },
};
