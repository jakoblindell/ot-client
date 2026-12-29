// ot-client#146: the page's keyboard and clipboard handling (browser/shell.html)
// in Chromium, with a stand-in for the engine. Run once as Windows/Linux
// (Ctrl) and once as an Apple keyboard (navigator.platform "MacIntel").
'use strict';

async function platform(t, browser, base, apple) {
  const check = t.check;
  const mod = apple ? 'Meta' : 'Control';
  const tag = apple ? '[apple]' : '[ctrl] ';
  const context = await browser.newContext();
  await context.grantPermissions(['clipboard-read', 'clipboard-write'], { origin: base });
  if (apple) await context.addInitScript(() => Object.defineProperty(Navigator.prototype, 'platform', { get: () => 'MacIntel' }));
  const page = await context.newPage();
  await page.goto(base + '/');
  await page.waitForFunction(() => window.otPaste);
  await page.click('#canvas');
  const reset = () => page.evaluate(() => { engine.keys = []; engine.pastes = []; });
  const state = () => page.evaluate(() => JSON.parse(JSON.stringify(engine)));
  const setClip = (text) => page.evaluate((text) => navigator.clipboard.writeText(text), text);
  const getClip = () => page.evaluate(() => navigator.clipboard.readText());
  const cdp = await context.newCDPSession(page);
  // The platform's paste key. Linux Chromium pastes on Ctrl+V only; on a Mac
  // the browser pastes on Cmd+V, sent here as a real Mac browser sends it:
  // the key events carry the "paste" editing command.
  const pasteKey = async () => {
    if (!apple) return page.keyboard.press('Control+v');
    await cdp.send('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: 'Meta', code: 'MetaLeft', modifiers: 4, windowsVirtualKeyCode: 91 });
    await cdp.send('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: 'v', code: 'KeyV', modifiers: 4, windowsVirtualKeyCode: 86, commands: ['paste'] });
    await cdp.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'v', code: 'KeyV', modifiers: 4, windowsVirtualKeyCode: 86 });
    await cdp.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Meta', code: 'MetaLeft', modifiers: 0, windowsVirtualKeyCode: 91 });
  };

  check(tag + ' apple keyboard detected as expected', (await page.evaluate(() => window.otAppleKeyboard)) === apple);

  // typing still types
  await reset(); await page.keyboard.press('a'); let s = await state();
  check(tag + ' plain "a" reaches the engine as text', s.keys.includes('keypress:a'), s.keys);

  // paste with the platform's shortcut: browser pastes, engine gets the text, not the key
  await setClip('Hej åäö €'); await reset();
  await pasteKey(); await page.waitForTimeout(700); s = await state();
  check(tag + ' ' + mod + '+V: engine gets the browser clipboard text once', JSON.stringify(s.pastes) === JSON.stringify(['Hej åäö €']), s.pastes);
  // (its key up does; the engine ignores a key up for a key it never saw go down)
  check(tag + ' ' + mod + '+V: the V key down does not reach the engine', !s.keys.some((k) => /^key(down|press):v/i.test(k)), s.keys);
  check(tag + ' ' + mod + '+V: no "v" typed', !s.keys.includes('keypress:v'), s.keys);

  // Cmd+letter never types (the old bug: Cmd+C replaced the selection with "c")
  await reset(); await page.keyboard.press('Meta+c'); await page.keyboard.press('Control+c'); await page.waitForTimeout(100); s = await state();
  check(tag + ' Cmd+C / Ctrl+C type no letter', !s.keys.some((k) => k.startsWith('keypress')), s.keys);
  check(tag + ' ' + mod + '+C reaches the engine as a key', s.keys.some((k) => k.startsWith('keydown:c+' + (apple ? 'meta' : 'ctrl'))), s.keys);

  // copy: key starts the write, the engine's text arrives later (as from another thread)
  await setClip('old'); await page.keyboard.press(mod + '+c');
  await page.evaluate(() => new Promise((r) => setTimeout(() => { window.otCopy('Kopierad: åäö'); r(); }, 150)));
  await page.waitForTimeout(300);
  check(tag + ' ' + mod + '+C then engine copy: clipboard holds the copied text', (await getClip()) === 'Kopierad: åäö', await getClip());

  // cut works the same way
  await page.keyboard.press(mod + '+x');
  await page.evaluate(() => new Promise((r) => setTimeout(() => { window.otCopy('cut text'); r(); }, 100)));
  await page.waitForTimeout(300);
  check(tag + ' ' + mod + '+X then engine copy: clipboard holds the cut text', (await getClip()) === 'cut text', await getClip());

  // a copy key with nothing to copy: clipboard unchanged, no error on screen
  await setClip('keep me'); await page.keyboard.press(mod + '+c'); await page.waitForTimeout(2500);
  check(tag + ' ' + mod + '+C with nothing copied: clipboard unchanged', (await getClip()) === 'keep me', await getClip());

  // a copy without a key (menu item), and a browser that refuses it: no runtime error
  await page.evaluate(() => window.otCopy('menu copy')); await page.waitForTimeout(200);
  check(tag + ' copy without a key is written', (await getClip()) === 'menu copy', await getClip());
  await page.evaluate(() => { const real = navigator.clipboard.writeText; navigator.clipboard.writeText = () => Promise.reject(new DOMException('denied', 'NotAllowedError')); window.otCopy('refused'); setTimeout(() => { navigator.clipboard.writeText = real; }, 100); });
  await page.waitForTimeout(300); s = await state();
  check(tag + ' a refused write leaves no "Runtime error"', s.errors.length === 0 && !/Runtime error/.test(await page.innerText('#title-text')), s.errors);

  // the on-screen keyboard's hidden input focused: paste still goes to the engine, input unchanged
  await page.evaluate(() => { const i = document.getElementById('touch-text-input'); i.value = ' '; i.focus(); });
  await setClip('från fältet'); await reset();
  await pasteKey(); await page.waitForTimeout(700); s = await state();
  check(tag + ' paste with the hidden input focused goes to the engine', JSON.stringify(s.pastes) === JSON.stringify(['från fältet']), s.pastes);
  check(tag + ' hidden input not changed by the paste', (await page.evaluate(() => document.getElementById('touch-text-input').value)) === ' ');

  // the paste key, and the browser does not paste (as Safari with nothing
  // editable focused): after a moment the engine pastes its own clipboard
  await page.click('#canvas'); await reset();
  await page.evaluate(() => { window.__noPaste = (e) => e.stopImmediatePropagation(); document.addEventListener('paste', window.__noPaste, true); });
  await pasteKey(); await page.waitForTimeout(200); s = await state();
  check(tag + ' no browser paste: nothing yet after 200 ms', s.pastes.length === 0, s.pastes);
  await page.waitForTimeout(500); s = await state();
  check(tag + ' no browser paste: the engine pastes its own clipboard', JSON.stringify(s.pastes) === '[null]', s.pastes);
  await page.evaluate(() => document.removeEventListener('paste', window.__noPaste, true));

  // the other platform's key is not the paste shortcut: it goes to the engine as a key, types nothing
  const other = apple ? 'Control' : 'Meta';
  await page.click('#canvas'); await reset();
  await page.keyboard.press(other + '+v'); await page.waitForTimeout(700); s = await state();
  check(tag + ' ' + other + '+V goes to the engine as a key, no browser paste', s.keys.some((k) => k.startsWith('keydown:v')) && s.pastes.length === 0 && !s.keys.includes('keypress:v'), s);
  await context.close();
}

module.exports = {
  about: 'Ctrl/Cmd shortcuts and the browser clipboard (#146)',
  webkit: false, // drives the keyboard and clipboard through Chromium (CDP)
  async run(t) {
    const server = await t.serveShell('engine-keys.js');
    try {
      await platform(t, t.browser, server.base, false);
      await platform(t, t.browser, server.base, true);
    } finally {
      server.close();
    }
  },
};
