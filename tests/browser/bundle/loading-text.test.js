// ot-client#285: the page is never plain black while it starts. It says what
// it is doing from its first moment until the game draws its first picture,
// and then the text is gone.
'use strict';

module.exports = {
  about: 'the page says it is loading until the game draws (#285)',
  async run(t) {
    const server = await t.serveBundle(t.bundle);
    const context = await t.browser.newContext();
    try {
      // every text the page showed, and whether the game had started by then
      await context.addInitScript(() => {
        window.texts = [];
        const look = () => {
          const title = document.getElementById('title-text');
          const text = title ? title.textContent : null;
          if (text !== null && text !== window.texts[window.texts.length - 1]) window.texts.push(text);
        };
        new MutationObserver(look).observe(document, { childList: true, subtree: true, characterData: true });
      });
      const page = await context.newPage();
      await page.goto(server.base + '/');
      const gone = await page.waitForFunction(() => document.getElementById('title-text').textContent === '', null, { timeout: 60000 })
        .then(() => true, () => false);
      const texts = await page.evaluate(() => window.texts);
      t.check('the text is gone once the game draws', gone, texts);
      t.check('it is there from the first moment', texts[0] === 'Loading...', texts);
      t.check('it is never empty before that', texts.indexOf('') === texts.length - 1, texts);
      await page.waitForTimeout(1000);
      const later = await page.innerText('#title-text');
      t.check('and it stays away', later === '', later);
    } finally {
      await context.close();
      server.close();
    }
  },
};
