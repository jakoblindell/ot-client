// WebGL for the client in Playwright's WebKit (Safari's engine, on Linux).
//
// The client draws from a worker, on an OffscreenCanvas. A real iPhone does
// that, but WebKit's Linux build gives a worker no WebGL at all, so the
// client would stop at its first drawing call. This passes the worker's
// WebGL calls to the page, which draws them on the real canvas. It goes in
// front of otclient.js as the tests serve it: the client itself is the
// build's, unchanged, and players never get this.
//
// Not the same as on a real phone: the drawing itself (speed, a lost
// context). Everything else is Safari's: the page, its sizes, touches,
// storage, threads and WebAssembly.
'use strict';

const fs = require('fs');

// (runs in the page and in every worker, before otclient.js)
function bridge() {
    if (typeof window !== 'undefined') return page();
    return worker();

    function page() {
        // drawn out of sight, and shown when the frame is complete: a frame
        // comes in parts, and the picture must not show half of one
        const drawing = document.createElement('canvas');
        let canvas = null, shown = null, gl = null;
        const objects = new Map(), ids = new Map();
        HTMLCanvasElement.prototype.transferControlToOffscreen = function () {
            canvas = this;
            return new OffscreenCanvas(this.width, this.height);
        };
        const decode = (a) => (a && a.object ? objects.get(a.object) : a);
        const encode = (v) => {
            if (v && ids.has(v)) return { object: ids.get(v) };
            if (ArrayBuffer.isView(v)) return { view: v.constructor.name, values: Array.from(v) };
            if (v instanceof WebGLActiveInfo) return { value: { name: v.name, size: v.size, type: v.type } };
            return { value: v === undefined ? null : v };
        };
        const keep = (id, object) => {
            if (object) {
                objects.set(id, object);
                ids.set(object, id);
            }
            return !!object;
        };
        const call = ({ name, args, id, pixels }) => {
            if (name === 'context') {
                canvas.width = drawing.width = args[1];
                canvas.height = drawing.height = args[2];
                shown = canvas.getContext('2d', { alpha: false });
                // (kept until the frame is complete)
                gl = drawing.getContext('webgl2', Object.assign({}, args[0], { preserveDrawingBuffer: true }));
                return !!gl;
            }
            if (name === 'size') {
                drawing[args[0]] = args[1];
                return null;
            }
            if (name === 'getExtension') return !!gl.getExtension(args[0]);
            if (pixels) {
                const out = new Uint8Array(pixels.length);
                gl.readPixels(...args, out);
                pixels.set(out);
                return null;
            }
            const result = gl[name](...args.map(decode));
            return id ? keep(id, result) : result;
        };
        const show = () => {
            if (canvas.width !== drawing.width) canvas.width = drawing.width;
            if (canvas.height !== drawing.height) canvas.height = drawing.height;
            shown.drawImage(drawing, 0, 0);
            window.webglFrames = (window.webglFrames || 0) + 1;
        };
        const run = ({ calls, reply, drawn, frameDone }) => {
            let result;
            for (const c of calls) result = call(c);
            if (frameDone && shown) show();
            Atomics.add(drawn, 0, 1);
            Atomics.notify(drawn, 0);
            if (!reply) return;
            const bytes = new TextEncoder().encode(JSON.stringify(encode(result)));
            new Uint8Array(reply, 8).set(bytes);
            const state = new Int32Array(reply, 0, 2);
            state[1] = bytes.length;
            Atomics.store(state, 0, 1);
            Atomics.notify(state, 0);
        };
        const RealWorker = window.Worker;
        window.Worker = class extends RealWorker {
            constructor(url, options) {
                super(url, options);
                const channel = new MessageChannel();
                channel.port1.onmessage = (e) => run(e.data);
                this.postMessage({ webglBridge: channel.port2 }, [channel.port2]);
            }
        };
    }

    function worker() {
        let port = null, glCanvas = null, calls = [], nextId = 1, waiting = false, unpackAlignment = 4;
        const objects = new Map();
        const reply = new SharedArrayBuffer(1 << 20);
        const drawn = new Int32Array(new SharedArrayBuffer(4));
        let sent = 0;
        self.addEventListener('message', (e) => {
            if (!e.data || !e.data.webglBridge) return;
            e.stopImmediatePropagation();
            port = e.data.webglBridge;
        });
        const flush = (extra) => {
            port.postMessage(Object.assign({ calls, drawn }, extra));
            calls = [];
            sent++;
            // the client waits when the page is behind with drawing, as it
            // would for the graphics card: else the picture shows old frames
            for (let n = Atomics.load(drawn, 0); sent - n > 2; n = Atomics.load(drawn, 0)) Atomics.wait(drawn, 0, n);
        };
        // (the client draws a frame in one go: it is complete when its code returns)
        const add = (name, args, more) => {
            calls.push(Object.assign({ name, args }, more));
            if (waiting) return;
            waiting = true;
            Promise.resolve().then(() => {
                waiting = false;
                flush({ frameDone: true });
            });
        };
        const send = (name, args, more) => {
            add(name, args, more);
            if (calls.length >= 2000) flush();
        };
        // a call whose answer the client needs: everything up to it, now
        const ask = (name, args, more) => {
            const state = new Int32Array(reply, 0, 2);
            Atomics.store(state, 0, 0);
            add(name, args, more);
            flush({ reply });
            Atomics.wait(state, 0, 0);
            const r = JSON.parse(new TextDecoder().decode(new Uint8Array(reply, 8, state[1]).slice()));
            if (r.object) return objects.get(r.object);
            if (r.view) return new self[r.view](r.values);
            return r.value;
        };
        class Handle {
            constructor() {
                this.bridgeId = nextId++;
                objects.set(this.bridgeId, this);
            }
        }

        const CHANNELS = { 0x1908: 4, 0x8D99: 4, 0x1907: 3, 0x8D98: 3, 0x190A: 2, 0x8227: 2, 0x8228: 2 };
        const BYTES = { 0x1401: 1, 0x1400: 1, 0x1406: 4, 0x1405: 4, 0x1404: 4, 0x140B: 2, 0x1403: 2, 0x1402: 2 };
        const pixelBytes = (width, height, format, type, alignment) => {
            const packed = { 0x8363: 2, 0x8033: 2, 0x8034: 2, 0x8368: 4, 0x84FA: 4 }[type];
            const row = width * (packed || (CHANNELS[format] || 1) * (BYTES[type] || 1));
            return height ? Math.ceil(row / alignment) * alignment * (height - 1) + row : 0;
        };
        // The client passes its whole memory and an offset. It writes there
        // again right after the call: copy what the call uses now.
        const cut = (view, start = 0, length = 0) => view.slice(start, length ? start + length : undefined);
        const copy = (name, args) => {
            const at = args.findIndex((a) => ArrayBuffer.isView(a));
            if (at < 0) return args;
            const view = args[at], before = args.slice(0, at);
            if (/^tex(Sub)?Image2D$/.test(name)) {
                const [w, h] = name === 'texImage2D' ? [args[3], args[4]] : [args[4], args[5]];
                const n = pixelBytes(w, h, args[6], args[7], unpackAlignment) / view.BYTES_PER_ELEMENT;
                return [...before, cut(view, args[at + 1], n)];
            }
            if (/^(tex|compressedTex)/.test(name)) throw new Error('webkit-gl.js: ' + name + ' is not supported yet');
            if (name === 'bufferData') return [...before, cut(view, args[at + 2], args[at + 3]), args[at + 1]];
            return [...before, cut(view, args[at + 1], args[at + 2])];
        };
        const encode = (a) => (a instanceof Handle ? { object: a.bridgeId } : a);

        const method = (name) => {
            if (/^create/.test(name)) {
                return (...args) => {
                    const handle = new Handle();
                    send(name, args, { id: handle.bridgeId });
                    return handle;
                };
            }
            if (name === 'getError') return () => 0;
            if (name === 'isContextLost') return () => false;
            if (name === 'getExtension') return (extension) => (ask(name, [extension]) ? {} : null);
            if (name === 'getUniformLocation') {
                return (program, uniform) => {
                    const handle = new Handle();
                    return ask(name, [encode(program), uniform], { id: handle.bridgeId }) ? handle : null;
                };
            }
            if (name === 'readPixels') {
                return (x, y, w, h, format, type, view, offset = 0) => {
                    const pixels = new Uint8Array(new SharedArrayBuffer(pixelBytes(w, h, format, type, 4)));
                    ask(name, [x, y, w, h, format, type], { pixels });
                    new Uint8Array(view.buffer, view.byteOffset + offset * view.BYTES_PER_ELEMENT, pixels.length).set(pixels);
                };
            }
            if (/^(get|is|check|clientWaitSync)/.test(name)) return (...args) => ask(name, args.map(encode));
            return (...args) => {
                if (name === 'pixelStorei' && args[0] === 0x0CF5) unpackAlignment = args[1];
                send(name, copy(name, args).map(encode));
            };
        };

        for (const side of ['width', 'height']) {
            const own = Object.getOwnPropertyDescriptor(OffscreenCanvas.prototype, side);
            Object.defineProperty(OffscreenCanvas.prototype, side, {
                configurable: true,
                get: own.get,
                set(value) {
                    own.set.call(this, value);
                    if (this === glCanvas) send('size', [side, value]);
                },
            });
        }
        const getContext = OffscreenCanvas.prototype.getContext;
        OffscreenCanvas.prototype.getContext = function (kind, attributes) {
            if (kind !== 'webgl2') return getContext.call(this, kind, attributes);
            glCanvas = this;
            if (!ask('context', [Object.assign({}, attributes), this.width, this.height])) return null;
            const context = Object.create(WebGL2RenderingContext.prototype);
            const own = (name, descriptor) => Object.defineProperty(context, name, Object.assign({ configurable: true }, descriptor));
            for (const [name, d] of Object.entries(Object.getOwnPropertyDescriptors(WebGL2RenderingContext.prototype))) {
                if (typeof d.value === 'function' && name !== 'constructor') own(name, { value: method(name), writable: true });
            }
            own('canvas', { value: this });
            own('drawingBufferWidth', { get: () => this.width });
            own('drawingBufferHeight', { get: () => this.height });
            return context;
        };
    }
}

// otclient.js of a browser build, as the tests serve it to WebKit
function withWebGL(file) {
    return `(${bridge})();\n` + fs.readFileSync(file, 'utf8');
}

module.exports = { withWebGL };
