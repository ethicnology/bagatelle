const path = require('node:path');
const { webcrypto } = require('node:crypto');

const [, , probe] = process.argv;
if (!probe) {
  throw new Error('Usage: node run_node.cjs <compiled ledger_node.js>');
}

globalThis.self = globalThis;
globalThis.window = globalThis;
globalThis.crypto = webcrypto;
globalThis.isSecureContext = true;
require(path.resolve(probe));
