#!/usr/bin/env node
// Browser tests (ot-client#207): runs every *.test.js in stand-in/ and
// bundle/ in a headless browser and exits 1 when a check fails.
//
//   node run.js [--bundle <browser build folder>] [--suite stand-in|bundle|all]
//               [--only <name>,<name>] [--browser chromium|webkit]
//
//   stand-in/  browser/shell.html with a stand-in for the engine (mocks/):
//              the page's own key, text and clipboard handling. Seconds.
//   bundle/    the real client, a browser build (otclient.html, .js, .wasm,
//              .data), e.g. the Browser Bundle artifact. Needs --bundle.
//
//   --suite    which folders to run (default: all with --bundle, else stand-in)
//   --only     test names (file names without .test.js)
//   --browser  the engine: chromium (default), or webkit, Safari's, which
//              every browser on an iPhone uses. A test that can't run in
//              WebKit exports webkit: false.
//
// A test file exports { about, run(t) }; t.check(name, ok, detail) records a
// check.
'use strict';

const fs = require('fs');
const path = require('path');
const playwright = require(process.env.PW_MODULE || 'playwright');
const { serveShell, serveBundle } = require('./lib/serve');
const { withMod } = require('./lib/bundle');

function parseArgs(argv) {
    const args = {};
    for (let i = 0; i < argv.length; i++) {
        if (!argv[i].startsWith('--')) continue;
        args[argv[i].slice(2)] = argv[i + 1];
        i++;
    }
    args.suite = args.suite || (args.bundle ? 'all' : 'stand-in');
    if (!['stand-in', 'bundle', 'all'].includes(args.suite)) usage('unknown --suite ' + args.suite);
    args.browser = args.browser || 'chromium';
    if (!['chromium', 'webkit'].includes(args.browser)) usage('unknown --browser ' + args.browser);
    if (args.suite !== 'stand-in' && !args.bundle) usage('--suite ' + args.suite + ' needs --bundle');
    if (args.bundle) {
        args.bundle = path.resolve(args.bundle);
        if (!fs.existsSync(path.join(args.bundle, 'otclient.data'))) usage('no browser build in ' + args.bundle);
    }
    args.only = args.only ? args.only.split(',') : null;
    return args;
}

function usage(error) {
    console.error(error + '\nusage: node run.js [--bundle <browser build folder>] [--suite stand-in|bundle|all] [--only a,b] [--browser chromium|webkit]');
    process.exit(2);
}

function testsIn(suite, only) {
    const dir = path.join(__dirname, suite);
    return fs.readdirSync(dir).filter((f) => f.endsWith('.test.js')).sort()
        .map((f) => ({ suite, name: f.slice(0, -'.test.js'.length), file: path.join(dir, f) }))
        .filter((t) => !only || only.includes(t.name));
}

(async () => {
    const args = parseArgs(process.argv.slice(2));
    const suites = args.suite === 'all' ? ['stand-in', 'bundle'] : [args.suite];
    const tests = suites.flatMap((s) => testsIn(s, args.only));
    if (!tests.length) usage('no tests to run');

    // (software WebGL: the real client draws with WebGL 2)
    const inWebkit = args.browser === 'webkit';
    const browser = inWebkit ? await playwright.webkit.launch() : await playwright.chromium.launch({
        args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
    });
    const results = [];
    for (const test of tests) {
        const started = Date.now();
        const result = { name: `${test.suite}/${test.name}`, failed: 0, passed: 0 };
        const { about, run, webkit } = require(test.file);
        if (inWebkit && webkit === false) {
            console.log(`\n=== ${result.name}: not in WebKit`);
            continue;
        }
        results.push(result);
        console.log(`\n=== ${result.name}: ${about}`);
        const t = {
            browser,
            bundle: args.bundle,
            serveShell,
            serveBundle: (dir) => serveBundle(dir, inWebkit),
            withMod,
            inWebkit,
            check(name, ok, detail) {
                console.log((ok ? 'PASS ' : 'FAIL ') + name + (detail !== undefined ? '  ' + JSON.stringify(detail) : ''));
                if (ok) result.passed++;
                else result.failed++;
            },
        };
        try {
            await run(t);
        } catch (e) {
            console.log('FAIL the test stopped: ' + (e && e.stack || e));
            result.failed++;
        }
        result.seconds = (Date.now() - started) / 1000;
    }
    await browser.close();

    console.log(`\n=== Summary (${args.browser})`);
    for (const r of results) {
        console.log(`${r.failed ? 'FAIL' : 'ok  '} ${r.name}: ${r.passed} passed, ${r.failed} failed (${r.seconds.toFixed(1)} s)`);
    }
    if (process.env.GITHUB_STEP_SUMMARY) {
        const rows = results.map((r) => `| ${r.failed ? 'FAIL' : 'ok'} | ${r.name} | ${r.passed} | ${r.failed} | ${r.seconds.toFixed(1)} s |`);
        fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY,
            ['| | Test | Passed | Failed | Time |', '|---|---|---|---|---|', ...rows, ''].join('\n') + '\n');
    }
    const failed = results.filter((r) => r.failed).length;
    console.log(failed ? `${failed} of ${results.length} tests FAILED` : `all ${results.length} tests passed`);
    process.exit(failed ? 1 : 0);
})();
