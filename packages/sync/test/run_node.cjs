const fs = require('node:fs');
const path = require('node:path');
const { webcrypto } = require('node:crypto');

const [, , probe, sqliteWasm] = process.argv;
if (!probe || !sqliteWasm) {
  throw new Error('Usage: node run_node.cjs <compiled probe.js> <sqlite3.wasm>');
}

globalThis.self = globalThis;
globalThis.window = globalThis;
globalThis.crypto = webcrypto;
globalThis.isSecureContext = true;
globalThis.location = new URL('https://sync-test.invalid/');
const fetch = globalThis.fetch;
globalThis.fetch = (url, options) => fetch(url, options ?? {});
const bytes = fs.readFileSync(sqliteWasm);
globalThis.bagatelleTestWasmUrl = `data:application/wasm;base64,${bytes.toString('base64')}`;
require(path.resolve(probe));
