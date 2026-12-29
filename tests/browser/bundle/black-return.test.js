// ot-client#292: a phone may take a page's graphics away while it is in the
// background, and the game does not always get them back. A page that comes
// back and shows no picture starts anew (client_reconnect then goes back
// into the game); one that draws is left alone.
'use strict';

module.exports = {
  about: 'a page that stays black after coming back starts anew (#292)',
  async run(t) {
    const server = await t.serveBundle(t.bundle);

    // what a phone breaks, in the thread that draws
    const BREAK = {
      'graphics lost': () => GL.currentContext.GLctx.getExtension('WEBGL_lose_context').loseContext(),
      'no new picture': () => { self.requestAnimationFrame = () => 0; },
      'black picture': () => {
        const gl = GL.currentContext.GLctx;
        const black = () => { gl.clearColor(0, 0, 0, 1); WebGL2RenderingContext.prototype.clear.call(gl, gl.COLOR_BUFFER_BIT); };
        gl.drawArrays = gl.drawElements = gl.clear = black;
      },
    };

    async function comeBack(what, { offline } = {}) {
      const context = await t.browser.newContext();
      try {
        // the page in the background and back, as the browser would say it
        await context.addInitScript(() => {
          let hidden = false;
          Object.defineProperty(document, 'visibilityState', { get: () => (hidden ? 'hidden' : 'visible') });
          window.background = (on) => { hidden = on; document.dispatchEvent(new Event('visibilitychange')); };
        });
        const page = await context.newPage();
        let loads = 0;
        page.on('load', () => loads++);
        const drawn = () => page.waitForFunction(() => document.getElementById('title-text').textContent === '', null, { timeout: 60000 });
        await page.goto(server.base + '/');
        await drawn();
        await page.waitForTimeout(3500); // (the page has seen the picture)
        await page.evaluate(() => window.background(true));
        if (BREAK[what]) {
          const threads = await Promise.all(page.workers().map((worker) => Promise.race([
            worker.evaluate(`typeof GL !== 'undefined' && GL.currentContext ? ((${BREAK[what]})(), true) : false`).catch(() => false),
            page.waitForTimeout(1000), // (the game's other threads do not answer)
          ])));
          if (!threads.includes(true)) return t.check(`${what}: broken for the test`, false, threads);
        }
        await page.waitForTimeout(1000);
        if (offline) await context.setOffline(true);
        // the first text after the new start says why
        const texts = [];
        page.on('domcontentloaded', () => page.innerText('#title-text').then((x) => texts.push(x), () => {}));
        await page.evaluate(() => window.background(false));
        if (offline) {
          await page.waitForTimeout(8000);
          t.check(`${what}, no connection: waits`, loads === 1, loads);
          await context.setOffline(false);
        }
        if (!BREAK[what]) {
          await page.waitForTimeout(7000);
          return t.check(`${what}: the page is left alone`, loads === 1, loads);
        }
        const name = offline ? what + ', connection back' : what;
        for (let i = 0; i < 100 && loads < 2; i++) await page.waitForTimeout(100);
        t.check(`${name}: starts anew`, loads === 2, loads);
        if (loads !== 2) return;
        await drawn();
        t.check(`${name}: says why while it loads`, texts.some((x) => x.includes(what)), texts);
        await page.waitForTimeout(5000);
        t.check(`${name}: and draws again, once`, loads === 2, loads);
      } finally {
        await context.close();
      }
    }

    // The start waits for the browser's storage: not for good
    async function storageSilent() {
      const context = await t.browser.newContext();
      try {
        await context.addInitScript(() => {
          IDBFactory.prototype.open = () => new EventTarget(); // (nothing ever comes from it)
        });
        const page = await context.newPage();
        await page.goto(server.base + '/');
        const drew = await page.waitForFunction(() => document.getElementById('title-text').textContent === '', null, { timeout: 60000 })
          .then(() => true, () => false);
        t.check('the browser\'s storage never answers: the game starts all the same', drew);
      } finally {
        await context.close();
      }
    }

    try {
      // (in WebKit the page draws for the client, lib/webkit-gl.js: its
      // drawing thread has no graphics of its own to break)
      const broken = t.inWebkit ? ['no new picture'] : Object.keys(BREAK);
      await Promise.all([comeBack('nothing broken'), storageSilent(), comeBack(broken[0])]);
      await Promise.all([...broken.slice(1).map((what) => comeBack(what)), comeBack('no new picture', { offline: true })]);
    } finally {
      server.close();
    }
  },
};
