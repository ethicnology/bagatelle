import 'dart:js_interop';

@JS('isSecureContext')
external bool? get _secureContext;

@JS('crypto')
external _Crypto? get _crypto;

extension type _Crypto(JSObject _) implements JSObject {
  external JSObject? get subtle;
}

bool get needsLocalCommitmentHmac =>
    _secureContext == false && _crypto?.subtle == null;
