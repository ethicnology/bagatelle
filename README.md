# Bagatelle

Accountless, local-first group expense sharing in fiat and sats, synchronized over Nostr relays with end-to-end encryption.

## Features

- **Fiat & sats accounting**: Supports both `twoPocketFiatPreserved` (independent fiat and sats pockets) and `satsStandardAtT0` (fiat expenses converted at historical T0 rates). Exact integer arithmetic everywhere—no floating-point money.
- **Zero-infrastructure sharing**: Invite peers with a `#bagatelle=` URL fragment carrying the group capability secret and genesis charter. On Web, a parser-blocking same-origin scrubber strips the fragment before Flutter boots.
- **End-to-end encrypted Nostr sync**: Signed ledger operations and detachable field openings are packed into `bagatelle-envelope-v1` (HKDF-SHA256 + AES-256-GCM) blobs and replicated over `wss://` with NIP-40 retention refresh. New persistent groups start with five configurable relays; existing groups keep their saved lists.
- **Encrypted local persistence**: Native builds use SQLite3 Multiple Ciphers (`chacha20`) fail-closed; Web builds persist encrypted snapshots in IndexedDB under Web Locks single-writer coordination. If required capabilities or storage are unusable, Bagatelle reports a temporary in-memory session. Private browsing can also report local storage and still discard it when the session closes.
- **Portable `.bagatelle` backups**: Export authenticated encrypted snapshots to recover or migrate group history independently of relay retention. A backup file alone cannot restore the group.
- **Native Tricount import**: Copy a shared group without modifying its source. Private and public builds identify as the official Tricount Android app when importing; this may breach the provider’s terms. The pinned app version and build number will age and must be bumped when the provider stops accepting them. The import supports the observed repayment and shared-income formats and copies exact group-currency amounts; unrecognized rows are skipped with a warning.
- **Bauhaus × Bitkit UI**: Dual OLED (`#000000`) and Paper (`#F4F1E8`) themes with locally bundled Golos Text typography, tabular figures, and deterministic participant totems.

## Recovering a group

1. On the original installation, export the `.bagatelle` file and keep a generic invitation link for the same group separately. The link gives access to the group; share it only with trusted participants.
2. On the new installation, open that invitation link first, then import the `.bagatelle` file from the group's settings.
3. Verify the restored history and balances before discarding the original installation. The backup does not restore your signing identity or let you act as your old seat. To write again, claim an available seat or ask the creator to authorize a new one.

## Workspace Layout

```text
lib/                 Application shell, bootstrap, and routing
features/group/      Group workspace, expenses, balances, settlements, invites, settings
packages/
  primitives/        Exact money, BIP-340 signatures, BOLT11 recovery, identities
  ledger/            Signed op journal, pure causal GroupProjector, split calculator, backups
  pricer/            Bull Bitcoin & same-origin historical/spot BTC rate providers
  secrets/           Native secure storage & Web IndexedDB CryptoKey secret store
  sync/              Envelope AEAD, Nostr relay transport, GroupSyncEngine
  kit/               Presentational widgets, theme tokens, totems, calendar picker
```

## Development & Verification

Use the pinned Flutter toolchain (`.fvmrc`). The single root `pubspec.lock` is checked in.

```bash
# Resolve workspace dependencies
make bootstrap

# Run full workspace audit (dependencies, sources, analysis, fixes, tests)
make audit

# Build targets
make apk      # Local Android verification; may use the debug signing key.
make apk-prod # Production Android release; configure a production keystore first.
make web      # Includes the same-origin crypto worker.
flutter build linux --release --no-pub
```

Configure `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`) or the `BAGATELLE_KEYSTORE_FILE`, `BAGATELLE_KEYSTORE_PASSWORD`, `BAGATELLE_KEY_ALIAS`, and `BAGATELLE_KEY_PASSWORD` environment variables for production. `make apk-release` (also `make apk-prod`) and `make appbundle` both require production signing, even if the local debug signing override is set. These Android targets build for `arm64-v8a` only; devices limited to 32-bit Android are not supported, regardless of Android version. Set `FLUTTER_ROOT`, `JAVA_HOME` or `ANDROID_HOME` to point to a different local toolchain.

Native builds default to `bagatelle://invite#bagatelle=v2.…`. New builds share compact v2 invites and can still open v1 invites; receiving apps must be updated before opening a new v2 link. To publish HTTPS invites, build with `--dart-define=BAGATELLE_WEB_ORIGIN=https://split.example.com`, substituting an HTTPS origin you own and operate. Without an override, Web shares its own HTTPS (or private HTTP preview) location. Never use a third-party origin: scripts on that origin can read the capability.

For Android App Links, also set `ORG_GRADLE_PROJECT_bagatelleInviteHost=split.example.com` (or the Gradle property `bagatelleInviteHost`). On the same host, serve `/.well-known/assetlinks.json` authorizing `org.ethicnology.bagatelle` and the deployed APK signing certificate's SHA-256 fingerprint. No HTTPS intent filter is registered if the host is unset. A custom-scheme invite can also be pasted into the Web join form.

### Build an unsigned Android release, then sign on your laptop

Use a fresh checkout and rootless Podman. The Android build tools in the image require `linux/amd64`; on macOS start a rootless Podman machine, and on an ARM host make sure the Linux environment can run amd64 containers under emulation. Building the image accepts the Android SDK licenses and downloads the toolchain and dependencies. Do not put signing files in the checkout, pass signing variables, or mount the keystore or your home directory. On a machine with the toolchain already installed, `make apk-unsigned` builds the same release variant without Podman.

```sh
git clone https://github.com/ethicnology/bagatelle.git "$HOME/bagatelle"
cd "$HOME/bagatelle" &&
  podman build --platform linux/amd64 -t localhost/bagatelle-unsigned . &&
  mkdir -p build/unsigned-apk &&
  podman run --rm --platform linux/amd64 --network none localhost/bagatelle-unsigned \
    > build/unsigned-apk/app-arm64-v8a-release-unsigned.apk
```

Sign **outside** Podman, using Java and Android SDK Build Tools `36.0.0` for your laptop OS. If you do not have Build Tools, install them with Android Studio's SDK Manager or run `sdkmanager --install 'build-tools;36.0.0'` from the standalone Android SDK Command-line Tools. For device installation, also install `platform-tools`. Set `ANDROID_HOME` to your local SDK directory (`$HOME/Android/Sdk` on Linux or `$HOME/Library/Android/sdk` on macOS by default) and replace the keystore path and alias below. Use the same app signing key as the installed release if updating. Enter passwords only at `apksigner`'s interactive prompts.

```sh
cd "$HOME/bagatelle" &&
  tools="${ANDROID_HOME:?Set ANDROID_HOME}/build-tools/36.0.0" &&
  apk_dir=build/unsigned-apk &&
  "$tools/zipalign" -P 16 -f 4 "$apk_dir/app-arm64-v8a-release-unsigned.apk" "$apk_dir/app-aligned.apk" &&
  "$tools/apksigner" sign --ks "$HOME/path/to/release.jks" --ks-key-alias YOUR_ALIAS \
    --out "$apk_dir/bagatelle-arm64-v8a.apk" "$apk_dir/app-aligned.apk" &&
  "$tools/zipalign" -c -P 16 4 "$apk_dir/bagatelle-arm64-v8a.apk" &&
  "$tools/apksigner" verify --verbose --print-certs "$apk_dir/bagatelle-arm64-v8a.apk"
```

Check that the printed certificate SHA-256 fingerprint matches your release certificate before distributing or installing: `"$ANDROID_HOME/platform-tools/adb" install -r "$HOME/bagatelle/build/unsigned-apk/bagatelle-arm64-v8a.apk"`.

## Documentation

- [ARCHITECTURE.md](ARCHITECTURE.md) — package DAG, causal ledger projection, sync protocol, and Web/native storage architecture.
- [SECURITY.md](SECURITY.md) — threat model, cryptographic boundaries, invite scrubbing, and redaction guarantees.

## License

Bagatelle is licensed under `GPL-3.0-only`. See [LICENSE](LICENSE).

Third-party components retain their own licenses:

- [`packages/tricount`](packages/tricount), ported from Moula — [MIT](packages/tricount/LICENSE).
- Bitcoin icons — [MIT](packages/kit/assets/bitcoin-icons-LICENSE-MIT.txt).
- Golos Text — [SIL Open Font License 1.1](packages/kit/assets/fonts/OFL.txt).
- Noto Sans Armenian — [SIL Open Font License 1.1](packages/kit/assets/fonts/OFL-NotoSansArmenian.txt).
