# Browser tests

Tests of the web client in headless Chromium and WebKit (Playwright), written
while fixing its bugs (ot-client#207). The Lua tests next door,
[`tests/lua`](../lua), are not switched: they always run in CI's Lua job
(`reusable-tests-lua.yml`).

- **`stand-in/`**: `browser/shell.html` with a stand-in for the engine
  (`mocks/`), which records the keys, text and pastes the engine would
  get. The page's own keyboard, text field and clipboard handling. Seconds.
- **`bundle/`**: the real client, from a browser build (the Browser Bundle
  artifact). A test can add a driver mod to a copy of the build
  (`lib/bundle.js`), switched on from the page through
  `window.otclientConfig`; it is never shipped. About 40 s.

| Test | What it checks |
|---|---|
| `stand-in/altgr` | AltGr characters (@ { € \\) are typed on Windows (#204) |
| `stand-in/clipboard-shortcuts` | Ctrl/Cmd+C/V/X with the browser clipboard, Apple and other keyboards (#146) |
| `stand-in/typing-once` | hardware and on-screen keyboard type each character once, touch and desktop (#98). Written for #110: every check passes, and #110 does not reproduce in Chromium |
| `bundle/numpad-enter` | the numeric keypad's Enter works as Enter (#236) |
| `bundle/ui-setup-rotation` | the "Build your UI" offer after the phone turns (#111) |
| `bundle/text-marker` | the marker stays at the end while typing å, ä, ö (#229) |
| `bundle/splash-border` | blood goes on top of a tile's grass border, not under it (#215) |
| `bundle/wake-up` | the game survives a phone closing its storage or graphics in the background, and saves again (#270) |
| `bundle/loading-text` | the page says it is loading until the game draws (#285) |
| `bundle/black-return` | a page that stays black after coming back starts anew (#292) |

## WebKit (Safari)

Every browser on an iPhone uses Safari's engine, Chrome too, so the
`bundle/` tests also run in Playwright's WebKit (`--browser webkit`,
ot-client#102). WebKit on Linux can't draw WebGL from a worker, as the client
does: `lib/webkit-gl.js` passes the drawing calls to the page. Only the copy
the tests serve has it, never a build.

- The page, storage, touches, sizes and threads are Safari's. The graphics
  card is not, so a lost graphics context is tested in Chromium only
  (`t.inWebkit`).
- A test that needs Chromium's remote control exports `webkit: false`.
- It is still not an iPhone: Safari's toolbars, its own keyboard and
  low memory need the real device.

## Turning it on in CI

The jobs **Browser tests** and **Browser tests (real client)** in
`.github/workflows/web-build.yml` run only when the switch is on. While it
is off they are skipped, which blocks nothing.

- **Always:** Settings → Secrets and variables → Actions → Variables →
  New repository variable `BROWSER_TESTS` = `on`. Any other value, or no
  variable, is off.
- **Once:** Actions → Web Build → Run workflow (on any branch); "Browser
  tests" is ticked by default.

## Running them

```sh
cd tests/browser
npm install && npx playwright install chromium webkit
node run.js                                  # stand-in tests
node run.js --bundle <browser build folder>  # and the real client's
node run.js --only altgr                     # one test
node run.js --bundle <folder> --suite bundle --browser webkit   # in Safari's engine
../lua/run.sh                                # the Lua tests (luajit)
```

A browser build is a folder with `otclient.html`, `.js`, `.wasm` and
`.data`: the Browser Bundle artifact of a Web Build run, the
`otclient-web.zip` of a pre-release, or your own build.

## Adding a test

A file `stand-in/<name>.test.js` or `bundle/<name>.test.js`:

```js
module.exports = {
  about: 'what it checks (#issue)',
  async run(t) {
    const server = await t.serveShell('engine-keys.js'); // or t.serveBundle(t.bundle)
    const page = await (await t.browser.newContext()).newPage();
    await page.goto(server.base + '/');
    t.check('what should be true', ok, detail);
    server.close();
  },
};
```
