// A copy of a browser build with a test driver mod added to its data package
// (otclient.data), so a test can drive the real client. The build itself is
// left as it is; the copy goes to a temporary folder.
//
// The data package is the files one after the other; otclient.js lists them
// (name, start, end) and creates their folders. The mod's files are added at
// the end of the package and to that list, as Emscripten's file_packager
// would have put them there.
'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');

function withMod(bundleDir, modDir, modName) {
    const out = fs.mkdtempSync(path.join(os.tmpdir(), 'ot-browser-tests-'));
    for (const name of fs.readdirSync(bundleDir)) {
        if (name !== 'otclient.data' && name !== 'otclient.js') {
            fs.copyFileSync(path.join(bundleDir, name), path.join(out, name));
        }
    }
    const data = [fs.readFileSync(path.join(bundleDir, 'otclient.data'))];
    let js = fs.readFileSync(path.join(bundleDir, 'otclient.js'), 'utf8');

    // (a release build has this minified, a debug build as file_packager
    // writes it: "remote_package_size": 123)
    const listEnd = /\]\s*,\s*"?remote_package_size"?\s*:\s*(\d+)/;
    const end = js.match(listEnd);
    if (!end) throw new Error('otclient.js: no data package list (remote_package_size) found');
    if (js.split(new RegExp(listEnd.source)).length !== 3) throw new Error('otclient.js: more than one data package list');
    let offset = Number(end[1]);
    if (offset !== data[0].length) throw new Error('otclient.js and otclient.data do not belong together');

    const entries = [];
    for (const name of fs.readdirSync(modDir).sort()) {
        const bytes = fs.readFileSync(path.join(modDir, name));
        entries.push(`{"filename":${JSON.stringify(`/mods/${modName}/${name}`)},"start":${offset},"end":${offset + bytes.length}}`);
        data.push(bytes);
        offset += bytes.length;
    }
    js = js.replace(listEnd, `,${entries.join(',')}],"remote_package_size":${offset}`);
    // (a new package id: a cached copy of the build's package is not used)
    js = js.replace(/("?package_uuid"?\s*:\s*)"[^"]*"/, `$1"test-${crypto.randomUUID()}"`);
    const mkdir = /(Module\[["']FS_createPath["']\])\(\s*"\/"\s*,\s*"mods"\s*,\s*true\s*,\s*true\s*\);/;
    const m = js.match(mkdir);
    if (!m) throw new Error('otclient.js: the mods folder is not created where expected');
    js = js.replace(mkdir, `${m[0]}${m[1]}("/mods",${JSON.stringify(modName)},true,true);`);

    fs.writeFileSync(path.join(out, 'otclient.js'), js);
    fs.writeFileSync(path.join(out, 'otclient.data'), Buffer.concat(data));
    return out;
}

module.exports = { withMod };
