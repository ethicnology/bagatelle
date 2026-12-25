# Security

Native database startup must fail closed before migrations or writes if the selected SQLite cipher is unavailable or the keyed schema cannot be read. Never retry in plaintext. The required native check is a non-empty `PRAGMA cipher_version`, a non-plaintext file header, successful correct-key reopen, and failed wrong-key schema access. Run the proof on each native target before claiming support.

Web SQLite is not encrypted at rest. The planned Web secret store uses a non-extractable WebCrypto wrapping key in IndexedDB; this is not protection from a compromised same-origin context, browser-profile access, data eviction, or storage loss. Persistent writes require a Web Lock; memory-only fallback must be identified as temporary. Invite fragments and independently held backup keys must not be logged or included in a backup.

The planned envelope uses AES-256-GCM, HKDF-SHA256, and HMAC-SHA256 with a uniformly random 256-bit group secret, making generic quantum exhaustive key search roughly 128-bit Grover work, not a blanket post-quantum guarantee. BIP-340 signatures remain classical. Native BoringSSL and browser SubtleCrypto avoid implementing symmetric cryptography with Dart BigInt; no universal constant-time claim is made, including for the separate curve adapter.

Redaction removes openings from future replicas and exports, not from old backups or relay archives. Discovery tags, event metadata, timing, and size tiers leak information. Relay expiry and deletion are best effort; independently encrypted backups remain necessary.

## Wave 0 evidence

On Linux, the selected SQLite3 Multiple Ciphers 2.8.0 hook reported an empty `PRAGMA cipher_version`. A separate hook diagnostic verified a non-plaintext file header, correct-key reopen, and wrong-key `SQLITE_NOTADB`. This does not satisfy the startup gate: the bootstrap refuses to create or migrate a database until a compatible binary is approved and proved on each native target.
