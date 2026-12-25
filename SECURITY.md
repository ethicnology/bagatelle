# Security

Native database startup must fail closed before migrations or writes if the selected SQLite cipher is unavailable or the keyed schema cannot be read. Never retry in plaintext. For every file open, run `SELECT sqlite3mc_version()` on a disposable in-memory handle from the same SQLite build before issuing SQL on the file handle. On an existing encrypted file, preparing even a table-free `SELECT` before keying fails with `SQLITE_NOTADB`; `PRAGMA cipher_version` is not the SQLite3 Multiple Ciphers probe. Require the expected vendor prefix, select and verify `chacha20`, apply the validated 32-byte key via `PRAGMA hexkey`, then force schema access with `SELECT count(*) FROM sqlite_master`. Run the integration proof on each native target before claiming support.

Web SQLite is not encrypted at rest. The planned Web secret store uses a non-extractable WebCrypto wrapping key in IndexedDB; this is not protection from a compromised same-origin context, browser-profile access, data eviction, or storage loss. Persistent writes require a Web Lock; memory-only fallback must be identified as temporary. Invite fragments and independently held backup keys must not be logged or included in a backup.

The planned envelope uses AES-256-GCM, HKDF-SHA256, and HMAC-SHA256 with a uniformly random 256-bit group secret, making generic quantum exhaustive key search roughly 128-bit Grover work, not a blanket post-quantum guarantee. BIP-340 signatures remain classical. Native BoringSSL and browser SubtleCrypto avoid implementing symmetric cryptography with Dart BigInt; no universal constant-time claim is made, including for the separate curve adapter.

Redaction removes openings from future replicas and exports, not from old backups or relay archives. Discovery tags, event metadata, timing, and size tiers leak information. Relay expiry and deletion are best effort; independently encrypted backups remain necessary.

## Wave 0 evidence

On Linux, the selected SQLite3 Multiple Ciphers 2.8.0 hook passes the startup gate. The guarded open writes data in WAL mode, checkpoints it, checks the non-plaintext file header, reopens with the correct key, and gets `SQLITE_NOTADB` with a one-bit-flipped key. A simulated missing, empty, or unexpected version response aborts before any SQL on the file handle. Other native targets are not verified.
