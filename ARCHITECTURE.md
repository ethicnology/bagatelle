# Architecture

This is the v3.1 implementation contract, not a claim that the integrated application or all six scaffolded runners meet it. See [Security](SECURITY.md) for the trust model, runtime evidence and open platform gates.

## Workspace and composition

The `bagatelle` root is the Flutter composition shell (`useRootAsPackage: true`). The seven prefix-free packages and the single `features/group` package share one root lockfile under the pinned Flutter 3.50.4 toolchain. The feature's `expenses`, `balances`, `settlement`, `invite`, and `settings` folders are not workspace members.

| Workspace member | Internal dependencies | Responsibility |
| --- | --- | --- |
| `bagatelle` | `features/group` and all seven packages | Entry point, explicit wiring, typed navigation. |
| `features/group` | `kit`, `ledger`, `pay`, `pricer`, `secrets`, `sync`, `primitives` | Group journeys and application state. |
| `sync` | `ledger`, `secrets`, `primitives` | Handwritten NIP-01 client, replication and `sync.sqlite`. |
| `ledger` | `pay`, `primitives` | Canonical ops, policy projection and `ledger.sqlite`. |
| `pricer` | `primitives` | Exact quotes, canonical historical lookup and `pricer.sqlite`. |
| `pay` | `primitives` | Pure Dart evidence parsing, offline verification and BOLT11 extraction; no DB. |
| `secrets` | `primitives` | Key material, envelope primitives and storage backends; no DB. |
| `kit` | `primitives` | Presentational Flutter widgets, tokens, accessibility and invite QR. |
| `primitives` | None | Exact value types, canonical identifiers and the narrow curve adapter. |

`AppDependencies.open(...)` in `lib/bootstrap.dart` constructs dependencies at startup and passes them through explicit constructors. No package depends on the root or the feature. Use Cubit only for UI state and a simple typed `Navigator`; there is no event-driven Bloc, service locator or generated routing. UI state and view models are derived, not a second authoritative ledger.

## Auditability over framework magic

Bagatelle deliberately departs from Bull's `freezed`/`get_it` pattern. Handwritten models, explicit constructors and codecs put dependency ownership, field order, trust validation, and privacy exclusions where reviewers can see them. `freezed` and `json_serializable` would introduce generated domain behavior; `get_it` and `injectable` would hide wiring; `dio` is an unnecessary second HTTP abstraction. The only code generation allowed is `gen-l10n` and `drift_dev`/`build_runner` for minimal table classes, with no generated DAOs, `.drift` joins, domain models, codecs, DI or routing. Build tooling may itself resolve annotation packages, but workspace packages may not declare or import `freezed_annotation` or `json_annotation`.

`pointycastle` and `bip340` would introduce alternate cryptography or curve stacks. `cryptography`, `cryptography_flutter` and `sodium_libs` are rejected because there is no legacy XChaCha20 format to maintain. Use `webcrypto` for symmetric work; the sole exception is local field-opening HMAC on insecure Web origins without SubtleCrypto, using the same HMAC-SHA256 and per-opening salt. Group-secret operations, relay envelopes and encrypted storage have no fallback. Only `primitives`' adapter imports `blockchain_utils` (x-only public key derivation, BIP-340 sign and verify, BOLT11 ECDSA public-key recovery). Recovery uses the raw 32-byte invoice digest and parsed recoverable signature, with no Bitcoin signed-message prefix or extra hash. There is no Nostr SDK, WebRTC or BIP21 workflow; transport uses the approved HTTP and WebSocket packages.

## Ledger, policies and settlement

`ledger_op_codec.dart` is handwritten. Canonical UTF-8 unsigned core bytes use fixed ASCII key order, canonical decimal strings and parent IDs sorted by canonical `opId`. The genesis core has a fresh 16-byte CSPRNG nonce and omits the derived group ID and charter text. `groupId` is SHA-256 of the canonical genesis core. Each `opId` is SHA-256 of its canonical core; core bytes omit `opId`, signature and openings. Reject any decode whose re-encoding does not exactly match the input and verify the author signature over the recomputed ID before accepting it. Redaction changes detachable data only, never signed core bytes.

The SQLite repository reuses verified immutable operations only for exact matches on stored ID, core and signature. Wire and backup decoders still verify independently. The only preverified asset is the compiled, synthetic Lisbon prototype fixture: tests verify every operation through the normal decoder, its public demo signing keys are installed only in the transient prototype, and ordinary workspaces reject its invitations.

`GroupProjector.project(cores)` is pure and in-memory: no SQL, network, wall clock, I/O or openings. Preserve cores with missing parents in `ops` and skip them and their blocked descendants until dependencies arrive. Compute member bindings in a separate causal traversal, draining ready non-binding parents and comparing eligible bindings by `opId`, never by a claim's own HLC. A reserved seat's `claimXOnlyPubkeyHex` only authorizes installing a distinct `authorXOnlyPubkeyHex` in that seat and is never an author binding. A creator-signed core exclusively witnesses a rotation if exactly one competing initial claim is in its causal past. The earliest exclusive witness by `(hlcPhysicalUtcMinute, hlcLogical, opId)` wins; without such a witness, compare the claim IDs. A core referencing multiple rival claims does not cancel an earlier exclusive witness. The preference does not rewrite the creator key lineage that establishes the witness. A binding must still be present in an operation's causal history to authorize it. Topologically sort the ordinary projection with `(hlcPhysicalUtcMinute, hlcLogical, opId)` as the ascending ready-op key; that traversal does not arbitrate bindings or concurrent rate-finalization conflicts. Local writers use only the maximal admitted ancestors as parents and only admitted clocks, while rejected cores remain available for causal verification. Preserve exact integer satoshis and fiat minor units (including the persisted decimal count), and do not use `double` for money. Member `defaultWeight` is an integer at least 1 and defaults to 1; it seeds future drafts only.

An `AccountingPolicy` is chosen once in `GroupCreated`:

| Policy | Balance treatment |
| --- | --- |
| `twoPocketFiatPreserved` | Sats and each fiat currency have separate pockets. A fiat debt retains its original minor units; paying it in sats locks the conversion at settlement time (`T_now`). |
| `satsStandardAtT0` | Sats post directly. Fiat locks an integer sat total at expense time (`T0`) by round-half-even of `fiatDecimal × 10^8 / effectiveBtcToFiat`. Hamilton largest remainder assigns exact shares, breaking ties by SHA-256 of `expenseId:revisionId:memberId`. |

Offline fiat entries in `satsStandardAtT0` remain visible but non-settleable while provisional. An explicit manual or cached rate lock is available; automatic `ExpenseRateFinalized` ops must come from canonical UTC pricing buckets, never stale fallback data. For the same revision, discard candidates causally preceded by another eligible finalization, then choose the lowest `opId` among the remaining concurrent candidates. This is independent of arrival time and HLC. Mark expenses backdated by more than 24 hours for audit. Bitcoin savings analytics value non-voided original expenses at `T0` and `T_now` without changing debt, compensation or settlement.

`SettlementRequested` only notifies the debtor and can link to partial repayments. `SettlementRecorded` provisionally posts an explicit payer-to-payee transfer in the original pocket, independent of any simplified debt graph. Partial payments leave a remainder; explicitly accepted overpayments reverse the balance rather than clamping it. A sats payment of a fiat debt persists both the locked quote and paid sats, but the discharged amount remains the declared fiat minor units. `SettlementConfirmed` finalizes once without double-posting; `SettlementContested` suspends an unconfirmed posting and restores the original payable amount. After a contest, confirmation must name the accepted evidence-bearing core and reapplies exactly once. A declarer withdrawal closes the contest without a new balance change.

Only a complete signed Lightning tuple `(groupId, pocketCurrency, decimals, payerId, payeeId, amountDischarged, ln:<paymentHash>)` gives settlement equivalence. Other declarations remain keyed by settlement ID, including on-chain and external references, incomplete evidence, and evidence-less settlements. Apply lifecycle transitions once per canonical settlement. Direct advances transfer between members without changing consumption; merchant refunds reduce spend and affected consumption shares. Neither is a repayment request. Paying is always out of band, and QR codes are only for group invites.

## Pricing and static deployment

`pricer` anchors every BTC cross at Bull Bitcoin's `BTC/USD`, using `/public/price` JSON-RPC `getRate` for spot and `getIndexRateHistory` for history. Parse the integer index price and decimal precision without floating point. The USD/fiat cascade is Frankfurter, `@fawazahmed0/currency-api` via CDN, then ER API, with lexical decimal parsing and exact rational multiplication. Snapshots retain both source legs and their UTC observation times. Canonical backfill uses the Bull observation at or before `T0` and the prior business day's canonical forex cross. Provisional fallback never finalizes `T0` automatically.

Deploy the Web build statically over HTTPS with local engine resources and bundled fonts. Build with `flutter build web --no-pub --no-web-resources-cdn` and check that `web/_headers` is served as actual headers by Cloudflare Pages (or equivalent configured hosting). Keep the same-origin invite scrubber parser-blocking and ahead of the Flutter loader. The application bootstrap must pass the captured invite fragment to the join flow via the one-shot handoff; startup capability flags are hints, not a storage health check.

Web pricing calls Bull directly; the `/public/price` CORS preflight allows `POST` and returns `Access-Control-Allow-Origin: *` (checked 2026-12-27). The same-origin fallback uses `rates.json` for spot and `rates-history.json` for hourly observations. Both use exact textual rates, with an observation timestamp separate from generation time. `tool/update_static_rates.dart` refreshes these files from Bull and the configured forex cascade. Run `make update-rates` before `make web` for a fresh deployment, or configure the host pipeline to overlay both feeds from the hourly `.github/workflows/update-rates.yml` `static-rates` artifact at the site root. The workflow creates artifacts only; it does not push commits or deploy to a host. Checked-in snapshots age out: `StaticRatesFallbackClient` rejects observations after the lookup instant or older than its two-hour default `maxAge`, measured from `observedAtUtc`. Fresh static observations remain provisional and cannot finalize T0.

## Database isolation and replication

Native `ledger.sqlite`, `sync.sqlite`, and `pricer.sqlite` each have one module-owned `DriftIsolate`, a separate key and independent WAL with `busy_timeout = 5000`. `tool/native_database.dart` documents the guarded opener: use the shared `DatabaseKey32`/`configureSqlite3Mc` contract from `primitives`, close on failure, delete only a newly created empty file, and pass only a successfully keyed handle to foreground-only, idempotent migrations. No worker may race startup migrations. See the SQLite3MC release gate in [Security](SECURITY.md#platform-storage).

| Writer | Durability and ownership |
| --- | --- |
| Ledger | `synchronous = FULL`. Owns `ledger_meta` (including `ledger_instance_uuid`), `groups` and `ops` (`local_seq`, signed core bytes, nullable openings). No persisted projection or missing-parent table. |
| Sync | `synchronous = NORMAL` for ordinary progress, `FULL` for durable writer reservations. Owns relay/peer contiguous acknowledgment cursors and op-origin flags. If `observed_ledger_uuid` no longer matches, clear ledger-derived progress, not the outer writer reservations. Reconcile sequence/time with authenticated relay state or rotate the writer key if safe continuation is uncertain. |
| Pricer | `synchronous = NORMAL`. Owns L2 `spot_quotes` and immutable `historical_rates`; L1 coalesces identical in-flight lookups with `Map<Key, Future>`. Rate writes cannot take the ledger writer lock. |

The Web app requires a Web Lock for single-writer coordination before persistent writes. It persists serialized store snapshots from `MemoryLedgerStore`, `SyncStore`, and `SnapshotPriceCache` as AES-256-GCM encrypted IndexedDB blobs, using per-slot `DatabaseKey32` keys wrapped under a non-extractable `CryptoKey` (`WebIndexedDbCryptoStore`). When Web Locks, SubtleCrypto, or IndexedDB are unavailable (for example in private or insecure contexts), the app falls back to a volatile in-memory session and reports `Temporary browser session`.

Sync publishes immutable, encrypted chunks before advertising them in the device's replaceable manifest (`kind 30078`, `d = "manifest"`), and only lists the chunks accepted by that relay. Readers select each publisher's latest valid manifest by authenticated sequence (never by `created_at`), do not roll back or use timestamps for equal-sequence conflicts, and union verified chunks across publishers while deduplicating by inner `opId`. Live ephemeral ops (`kind 20000–29999`) accelerate propagation without openings. Each device writes under its own outer key; it cannot replace another device's addresses. Manifest updates reserve the sequence and clock atomically before publish, retries reuse the reservation, and authenticated restore reconciles maxima or rotates the key. A relay acknowledgment is not a peer acknowledgment. Redaction and refresh preserve the original core and follow the forward-only rules in [Security](SECURITY.md#minimization-redaction-and-relay-retention).

## Kit: Totem Bauhaus × Bitkit v4.2

`packages/kit` renders exact values or supplied display strings and emits intents; feature code owns navigation, state, persistence, rates, parsing, evidence, and accounting. Use Flutter `widgets.dart`/`painting.dart`; use `material_ui` only for actual Material primitives. Do not import the deprecated SDK `package:flutter/material.dart` barrel or suppress deprecation diagnostics. Keep colors and typography in tokens (exact OLED black, warm Paper, locally bundled Golos Text with tabular amounts); participant hues and patterns are stable and cannot be the only source of identity. Proven-evidence color is not a primary-action color.

One screen, one monument: `Dépenses` stays monochrome, and `Soldes` alone owns the hero `KitTotemSculpture`. `AdaptiveScaffold` uses one column below `600dp`, a centered `540dp` column from `600` to `839dp`, and a shared-header two-pane layout from `840dp` (balances left, expenses right). Keep one active sheet and one primary action per state. Provide labeled keyboard focus, targets at least `48 × 48dp`, six-locale localization (en, fr, es, ru, uk, hy), and one complete localized semantic amount (not two readings of the custom Bitcoin glyph). Visual geometry never determines accounting shares. Verify against the approved prototype before declaring product UI complete.

## Verification workflow

Run `make bootstrap` to resolve the workspace, then `make audit` at every phase gate. The target first validates the root lockfile, fails closed on missing or unreadable data and on exact banned keys in the lockfile's `packages` map (direct, transitive and dev), checks the resolved `test` ceiling of `1.32.0` with no SDK overrides, and enforces the workspace DAG, import and codegen rules. It then runs fatal-info/fatal-warning analysis, checks that `dart fix --dry-run` reports `Nothing to fix!`, and runs available Dart and Flutter unit suites. A passing target is necessary, not a substitute for phase-specific tests:

| Gate | Additional verification |
| --- | --- |
| Platform | Correct/wrong-key and fail-closed native migrations per supported target; real-browser fragment, multi-tab locks, OPFS and private-mode fallback; production CORS, feed freshness and relay retention. |
| Accounting | Canonical vectors and randomized projection on Dart VM, `dart2js`, and `dart2wasm`: exact values above `2^53` in intermediates, causality and arrival permutations, wire privacy, BOLT11 recovery, opening independence, rate tie-breaking, and settlement lifecycle and deduplication. |
| Pricing | Coalescing, migration idempotence and writer isolation; stale or unavailable fallback remains provisional; canonical weekend and backdated buckets. |
| Replication | Native/Web envelope and discovery vectors, wrong key/AAD/type, padding, chunk-before-manifest, clock and reservation recovery, UUID mismatch, replay/backup redaction, and cross-device end-to-end relay recovery with actual peer acknowledgment. |
| UX | Approved prototype comparison, responsive widgets, semantics and tap targets across mobile and desktop/Web viewports. |
