// Small HTTP servers for the tests: browser/shell.html with a stand-in for
// the engine, and a browser build served as the client needs it.
'use strict';

const fs = require('fs');
const path = require('path');
const http = require('http');
const { withWebGL } = require('./webkit-gl');

const REPO = path.resolve(__dirname, '..', '..', '..');
const SHELL = path.join(REPO, 'browser', 'shell.html');
const MOCKS = path.join(__dirname, '..', 'mocks');

function listen(server) {
    return new Promise((resolve) => server.listen(0, '127.0.0.1', () => {
        server.base = 'http://127.0.0.1:' + server.address().port;
        resolve(server);
    }));
}

// browser/shell.html as the page, with mocks/<mock> in place of the engine
// (otclient.js): it records what the engine's listeners would receive.
function serveShell(mock) {
    const html = fs.readFileSync(SHELL, 'utf8').replace('{{{ SCRIPT }}}', '<script src="mock.js"></script>');
    const js = fs.readFileSync(path.join(MOCKS, mock));
    return listen(http.createServer((req, res) => {
        if (req.url.startsWith('/mock.js')) {
            res.writeHead(200, { 'Content-Type': 'text/javascript' });
            return res.end(js);
        }
        res.writeHead(200, { 'Content-Type': 'text/html' });
        res.end(html);
    }));
}

// A browser build (otclient.html, .js, .wasm, .data), cross-origin isolated
// (the engine's threads need SharedArrayBuffer). forWebkit: with WebGL for
// Playwright's WebKit (webkit-gl.js)
function serveBundle(dir, forWebkit) {
    const engine = forWebkit ? withWebGL(path.join(dir, 'otclient.js')) : null;
    const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json' };
    return listen(http.createServer((req, res) => {
        let p = decodeURIComponent(req.url.split('?')[0]);
        if (p === '/') p = '/otclient.html';
        const file = path.join(dir, path.normalize(p));
        if (!file.startsWith(dir)) {
            res.writeHead(403);
            return res.end();
        }
        fs.readFile(file, (err, data) => {
            if (err) {
                res.writeHead(404);
                return res.end();
            }
            res.writeHead(200, {
                'Content-Type': types[path.extname(file)] || 'application/octet-stream',
                'Cross-Origin-Opener-Policy': 'same-origin',
                'Cross-Origin-Embedder-Policy': 'require-corp',
            });
            res.end(engine && p === '/otclient.js' ? engine : data);
        });
    }));
}

module.exports = { REPO, serveShell, serveBundle };
