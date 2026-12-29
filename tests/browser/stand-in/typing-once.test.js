// The on-screen keyboard bridge (#98) in browser/shell.html: a hardware
// keyboard (an iPad with a keyboard, a touchscreen laptop) and the software
// keyboard each type a character once, on a touch device with the hidden
// text input focused and on desktop. Stand-in engine. Written for #110
// (a hardware key typing twice); every check here passes, and #110 does not
// reproduce in Chromium.
'use strict';

const text = (keys) => keys.filter((k) => k.startsWith('keypress:')).map((k) => k.slice(9).replace('*', '')).join('');

module.exports = {
  about: 'hardware and software keyboard type each character once (#98, #110)',
  webkit: false, // drives the keyboard through Chromium (CDP)
  async run(t) {
    const check = t.check;
    const server = await t.serveShell('engine-text.js');
    try {
      for (const touch of [true, false]) {
        const tag = touch ? '[touch]' : '[desktop]';
        const context = await t.browser.newContext(touch ? { hasTouch: true, isMobile: true, viewport: { width: 852, height: 393 } } : { viewport: { width: 1200, height: 700 } });
        const page = await context.newPage();
        await page.goto(server.base + '/');
        await page.waitForFunction(() => window.otPaste);
        const cdp = await context.newCDPSession(page);
        const reset = () => page.evaluate(() => { engine.keys = []; });
        const keys = () => page.evaluate(() => engine.keys.slice());
        const hw = async (key, code, vk, typed) => {
          await cdp.send('Input.dispatchKeyEvent', { type: typed === undefined ? 'keyDown' : (typed ? 'keyDown' : 'rawKeyDown'), key, code, windowsVirtualKeyCode: vk, text: typed === undefined ? key : typed || undefined, unmodifiedText: typed === undefined ? key : typed || undefined });
          await cdp.send('Input.dispatchKeyEvent', { type: 'keyUp', key, code, windowsVirtualKeyCode: vk });
        };
        if (touch) {
          await page.evaluate(() => { window.otTextInputs = { fields: [[0, 0, 1, 0.5, 0, 0]], focus: 1 }; });
          await page.touchscreen.tap(200, 100);
          await page.waitForTimeout(100);
          check(tag + ' tap focuses the hidden input', await page.evaluate(() => document.activeElement && document.activeElement.id) === 'touch-text-input', null);
        } else {
          await page.click('#canvas');
        }
        // hardware keyboard: "abc"
        await reset();
        await hw('a', 'KeyA', 65); await hw('b', 'KeyB', 66); await hw('c', 'KeyC', 67);
        await page.waitForTimeout(50);
        let k = await keys();
        check(tag + ' hardware "abc" types "abc" once', text(k) === 'abc', k);
        // On desktop (no text field's input focused) letters also go down and
        // up as keys, for hotkeys and held keys. On touch with the input
        // focused they go in as text only, by design (shell.html stops their
        // key events there), so no hotkey fires while typing in a field.
        if (!touch) check(tag + ' hardware letters still go down/up as keys (hotkeys, held keys)', k.includes('keydown:a') && k.includes('keyup:a'), k);
        // shifted, space, digit
        await reset();
        await hw('A', 'KeyA', 65); await hw(' ', 'Space', 32); await hw('1', 'Digit1', 49);
        k = await keys();
        check(tag + ' "A 1" once', text(k) === 'A 1', k);
        // Backspace once
        await reset(); await hw('Backspace', 'Backspace', 8, null);
        k = await keys();
        check(tag + ' Backspace once', k.filter(x => x.startsWith('keydown:Backspace')).length === 1, k);
        // Enter once
        await reset(); await hw('Enter', 'Enter', 13, '\r');
        k = await keys();
        check(tag + ' Enter down once', k.filter(x => x.startsWith('keydown:Enter')).length === 1, k);
        // arrows reach the engine
        await reset(); await hw('ArrowLeft', 'ArrowLeft', 37, null);
        k = await keys();
        check(tag + ' ArrowLeft reaches the engine', k.filter(x => x.startsWith('keydown:ArrowLeft')).length === 1, k);
        // Playwright's own typing
        await reset(); await page.keyboard.type('xyz'); k = await keys();
        check(tag + ' keyboard.type("xyz") once', text(k) === 'xyz', k);
        if (touch) {
          // software keyboard (iOS): text arrives as input only, keys "Unidentified" or none
          await reset();
          await cdp.send('Input.insertText', { text: 'hej' });
          k = await keys();
          check(tag + ' software keyboard insertText "hej" once', text(k) === 'hej', k);
          // iOS: keydown with key "a" then input (iOS Safari sends keydown/keyup with real key for software keys)
          await reset();
          await page.evaluate(() => {
            const i = document.getElementById('touch-text-input');
            const kd = new KeyboardEvent('keydown', { key: 'q', code: '', keyCode: 81, bubbles: true, cancelable: true });
            i.dispatchEvent(kd);
            if (!kd.defaultPrevented) {
              i.dispatchEvent(new KeyboardEvent('keypress', { key: 'q', charCode: 113, keyCode: 113, bubbles: true, cancelable: true }));
              i.value += 'q';
              i.dispatchEvent(new InputEvent('input', { inputType: 'insertText', data: 'q', bubbles: true }));
            }
            i.dispatchEvent(new KeyboardEvent('keyup', { key: 'q', code: '', keyCode: 81, bubbles: true, cancelable: true }));
          });
          k = await keys();
          check(tag + ' iOS-style software key "q" (keydown + input) once', text(k) === 'q', k);
          // autocorrect rewrite: replace word
          await reset();
          await page.evaluate(() => {
            const i = document.getElementById('touch-text-input');
            i.value = ' teh'; i.dispatchEvent(new InputEvent('input', { inputType: 'insertText', data: 'teh', bubbles: true }));
          });
          await reset();
          await page.evaluate(() => {
            const i = document.getElementById('touch-text-input');
            i.value = ' the '; i.dispatchEvent(new InputEvent('input', { inputType: 'insertReplacementText', data: 'the ', bubbles: true }));
          });
          k = await keys();
          check(tag + ' autocorrect "teh" -> "the ": 2 backspaces + "he "', k.filter(x => x.startsWith('keydown:Backspace')).length === 2 && text(k) === 'he ', k);
        }
        await context.close();
      }
    } finally {
      server.close();
    }
  },
};
