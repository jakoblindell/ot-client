// Stands in for the engine (otclient.js) on the page: records what its key
// listeners (window, capture, registered after the page's own, like
// Emscripten's) receive. engine.keys: "type:key", with "*" after events the
// page made itself (not from the browser), and "paste:text".
window.engine = { keys: [], errors: [] };
window.callMain = function () {
  ["keydown", "keypress", "keyup"].forEach(function (type) {
    window.addEventListener(type, function (ev) {
      engine.keys.push(type + ":" + ev.key + (ev.isTrusted ? "" : "*"));
    }, true);
  });
  window.otPaste = function (t) { engine.keys.push("paste:" + t); };
};
setTimeout(function () { Module.setStatus("Running..."); }, 0);
