// ot-client#270: the game survives what a phone does to a page in the
// background: its storage (IndexedDB) is closed, between two saves, during
// one, or does not answer at all, and the GL context is lost while the page
// is resized. It keeps running, shows no "Runtime error", and saves again.
'use strict';

const path = require('path');

const TAG = '[wake-up-test] ';

module.exports = {
  about: 'the game survives a phone closing its storage or graphics in the background (#270)',
  async run(t) {
    const bundle = t.withMod(t.bundle, path.join(__dirname, 'wake-up-driver'), 'zz_test_wake_up');
    const server = await t.serveBundle(bundle);

    async function wakeUp(what, act) {
      const context = await t.browser.newContext();
      try {
        await context.addInitScript(() => { window.otclientConfig = { wakeUpTest: '1' }; });
        const page = await context.newPage();
        const logs = [];
        page.on('console', (m) => logs.push(m.text()));
        const count = () => logs.reduce((n, l) => (l.includes(TAG) ? Number(l.split(TAG)[1].match(/\d+/)[0]) : n), 0);
        const until = async (check, ms) => { for (const end = Date.now() + ms; Date.now() < end;) { if (await check()) return true; await page.waitForTimeout(100); } return false; };
        // the highest number in the stored settings
        const stored = () => page.evaluate(() => new Promise((done) => {
          const open = indexedDB.open('/user');
          open.onerror = () => done(-1);
          open.onsuccess = () => {
            const all = open.result.transaction('FILE_DATA').objectStore('FILE_DATA').getAll();
            all.onsuccess = () => {
              open.result.close();
              const text = all.result.map((f) => (f.contents ? new TextDecoder().decode(f.contents) : '')).join();
              done(Math.max(0, ...[...text.matchAll(/number-(\d+)-/g)].map((m) => Number(m[1]))));
            };
          };
        }));
        await page.goto(server.base + '/');
        if (!(await until(() => count() >= 2, 60000)) || !(await until(async () => (await stored()) >= 1, 5000))) {
          t.check(`${what}: the client started and saved`, false, logs.slice(-20));
          return;
        }
        await act(page);
        await page.waitForTimeout(500);
        const before = count();
        t.check(`${what}: the game keeps running`, await until(() => count() >= before + 3, 6000), count() - before);
        t.check(`${what}: settings are saved again`, await until(async () => (await stored()) > before, 12000), await stored());
        const title = await page.innerText('#title-text');
        t.check(`${what}: no "Runtime error"`, !/Runtime error/.test(title), title);
      } finally {
        await context.close();
      }
    }

    try {
      await Promise.all([
        wakeUp('storage closed between saves', (page) => page.evaluate(() => {
          Object.values(IDBFS.dbs).forEach((db) => db.close());
        })),
        wakeUp('storage closed during a save', (page) => page.evaluate(() => new Promise((done) => {
          const transaction = IDBDatabase.prototype.transaction;
          IDBDatabase.prototype.transaction = function (stores, mode) {
            if (mode === 'readwrite') {
              IDBDatabase.prototype.transaction = transaction;
              this.close();
              setTimeout(done, 0);
            }
            return transaction.apply(this, arguments);
          };
        }))),
        wakeUp('storage does not answer', (page) => page.evaluate(() => new Promise((done) => {
          const openKeyCursor = IDBIndex.prototype.openKeyCursor;
          IDBIndex.prototype.openKeyCursor = function () {
            IDBIndex.prototype.openKeyCursor = openKeyCursor;
            setTimeout(done, 0);
            return {}; // (a request nothing ever comes from)
          };
        }))),
      ]);
      // (in WebKit the page draws for the client, lib/webkit-gl.js: there is
      // no context of its own to lose)
      if (t.inWebkit) return;
      // The page is resized on a lost context before the game hears of the
      // loss: held still here (what a lost context answers), as the order of
      // the two is chance otherwise. Then it is really lost and comes back.
      await wakeUp('graphics lost while the page is resized', async (page) => {
        const gl = async (step) => (await Promise.all(page.workers().map((worker) => Promise.race([
          worker.evaluate((step) => {
            const context = typeof GL !== 'undefined' && GL.currentContext && GL.currentContext.GLctx;
            if (!context) return null;
            self.lose = self.lose || context.getExtension('WEBGL_lose_context');
            if (step === 'answers as lost') {
              context.isContextLost = () => true;
              context.getParameter = () => null;
            } else if (step === 'lost') {
              delete context.isContextLost;
              delete context.getParameter;
              self.lose.loseContext();
            } else if (step === 'back') {
              self.lose.restoreContext();
            }
            return context.canvas.width + 'x' + context.canvas.height;
          }, step).catch(() => null),
          page.waitForTimeout(1000), // (the game's other threads do not answer)
        ])))).find((size) => size);
        await gl('answers as lost');
        await page.setViewportSize({ width: 900, height: 500 });
        await page.waitForTimeout(500);
        await gl('lost');
        await page.waitForTimeout(500);
        await gl('back');
        await page.waitForTimeout(1000);
        const size = await gl('size');
        t.check('graphics lost while the page is resized: the picture has the new size', size === '900x500', size);
      });
    } finally {
      server.close();
      require('fs').rmSync(bundle, { recursive: true, force: true });
    }
  },
};
