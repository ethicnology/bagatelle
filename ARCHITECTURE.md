# Architecture

The root is the Flutter composition shell. `primitives` is application-independent; `pay`, `pricer`, `secrets`, and `kit` build on it. `ledger` uses `pay` and `primitives`; `sync` uses `ledger`, `secrets`, and `primitives`. The group feature composes these packages and never depends on the app. `make audit` verifies these edges against the root workspace and lockfile.

Dependencies will be wired by explicit constructors at the composition root. Unlike Bull's `freezed`/`get_it` pattern, Bagatelle deliberately uses no domain, serialization, routing, or injection code generation. Only minimal Drift tables and generated localization are allowed. The six platform runners are scaffolds, not a supported-platform claim.

The integrated lock currently contains `json_annotation` through the pinned toolchain dependencies, including `build_runner` and `drift_dev`. The exact-key ban is not relaxed; `make audit` is expected to reject this lock until the baseline and ban are reconciled.

`Secp256k1Adapter` verifies a 32-byte application digest. For recoverable ECDSA, vendor 8.0.1 discards the overflow bit in recovery IDs 2 and 3. The adapter rejects those IDs instead of returning the parity-only key. Full BOLT11 interoperability needs corrected vendor recovery before release.
