// Stands in for the engine (otclient.js) on the page: records what the
// engine's key listeners (window, capture, registered after the page's own,
// like Emscripten's) and its paste/copy bridge receive.
// engine.keys: "type:key" with "+ctrl" / "+meta" for held modifiers.
window.engine = { keys: [], pastes: [], errors: [] };
window.callMain = function () {
  ["keydown", "keypress", "keyup"].forEach(function (type) {
    window.addEventListener(type, function (ev) {
      engine.keys.push(type + ":" + ev.key + (ev.ctrlKey ? "+ctrl" : "") + (ev.metaKey ? "+meta" : ""));
    }, true);
  });
  // what BrowserWindow::poll sets up
  window.otPaste = function (text) { engine.pastes.push(text); };
};
var title = document.getElementById("title-text");
new MutationObserver(function () { if (/Runtime error/.test(title.innerHTML)) engine.errors.push(title.innerHTML); })
  .observe(title, { childList: true, characterData: true, subtree: true });
setTimeout(function () { Module.setStatus("Running..."); }, 0);
