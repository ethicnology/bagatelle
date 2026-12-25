# Architecture

The root is the Flutter composition shell. `primitives` is application-independent; `pay`, `pricer`, `secrets`, and `kit` build on it. `ledger` uses `pay` and `primitives`; `sync` uses `ledger`, `secrets`, and `primitives`. The group feature composes these packages and never depends on the app. `make audit` verifies these edges against the root workspace and lockfile.

Dependencies will be wired by explicit constructors at the composition root. Unlike Bull's `freezed`/`get_it` pattern, Bagatelle deliberately uses no domain, serialization, routing, or injection code generation. Only minimal Drift tables and generated localization are allowed. The six platform runners are scaffolds, not a supported-platform claim.

The lockfile bans code generators such as `json_serializable` and `freezed` by exact package key. Build tooling can bring in transitive annotation libraries, but workspace manifests and Dart sources cannot depend on or import `json_annotation` or `freezed_annotation`.

Native database openers in `ledger`, `pricer`, and `sync` must use the shared `DatabaseKey32` and `configureSqlite3Mc` contract in `primitives`, which has no SQLite dependency. `tool/native_database.dart` is the reference adapter: open the app-owned file, run the probe on a disposable in-memory handle from the same build and the remaining SQL on the file handle, close on failure, and delete only a newly created empty file. Hand only the successfully keyed handle to migrations.

`Secp256k1Adapter` verifies a 32-byte application digest. For recoverable ECDSA, vendor 8.0.1 discards the overflow bit in recovery IDs 2 and 3. The adapter rejects those IDs instead of returning the parity-only key. Full BOLT11 interoperability needs corrected vendor recovery before release.
