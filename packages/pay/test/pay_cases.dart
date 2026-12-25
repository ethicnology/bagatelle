import 'package:pay/pay.dart';
import 'package:primitives/primitives.dart';

import 'bolt11_vectors.dart';

void same(Object? actual, Object? expected) {
  if (actual != expected) throw StateError('Expected $expected, got $actual');
}

void rejects(void Function() run) {
  try {
    run();
  } on FormatException {
    return;
  } on ArgumentError {
    return;
  }
  throw StateError('Expected invalid evidence to be rejected');
}

void payCases(void Function(String, void Function()) check) {
  const extractor = Bolt11PasteExtractor();
  final issued = DateTime.fromMillisecondsSinceEpoch(
    1496314658000,
    isUtc: true,
  );
  const hash =
      '0001020304050607080900010203040506070809000102030405060708090102';
  const payee =
      '03e7156ae33b0a208d0744199163177e909e80176e55d97a2f221ede0f934dd9ad';

  check(
    'mainnet paste verifies raw-digest signature and extracts metadata',
    () {
      final result = extractor.extract(
        ' LIGHTNING:${coffee.toUpperCase()} ',
        now: issued,
      );
      same(result.status, Bolt11PasteStatus.valid);
      same(result.amountMsat, BigInt.from(250000000));
      same(result.suggestedSats, BigInt.from(250000));
      same(result.timestampUtc, issued);
      same(result.sanitizedMemo, '1 cup coffee');
      same(result.paymentHash, hash);
      same(result.payeePubkeyHex, payee);
    },
  );

  check('amountless receipt retains metadata and default expiry', () {
    final result = extractor.extract(donation, now: issued);
    same(result.status, Bolt11PasteStatus.amountless);
    same(result.suggestedSats, null);
    same(result.amountMsat, null);
    same(result.timestampUtc, issued);
    same(result.paymentHash, hash);
    same(result.payeePubkeyHex, payee);
    same(result.sanitizedMemo, 'Please consider supporting this project');
    same(Bolt11Invoice.decode(donation).expirySeconds, BigInt.from(3600));
  });

  check('elapsed expiry and duplicate hash cannot look like fresh pastes', () {
    final expired = extractor.extract(
      coffee,
      now: issued.add(const Duration(seconds: 60)),
    );
    same(expired.status, Bolt11PasteStatus.expiredPastReceipt);
    same(expired.suggestedSats, BigInt.from(250000));
    same(
      extractor
          .extract(coffee, now: issued, existingPaymentHashes: {hash})
          .status,
      Bolt11PasteStatus.duplicateHash,
    );
  });

  check(
    'testnet network rejection and description hash / fallback parsing',
    () {
      same(
        extractor.extract(testnet, now: issued).status,
        Bolt11PasteStatus.testNetworkRejected,
      );
      same(
        extractor
            .extract(
              testnet,
              now: issued,
              expectedNetwork: BitcoinNetwork.testnet,
            )
            .status,
        Bolt11PasteStatus.valid,
      );
      final invoice = Bolt11Invoice.decode(testnet);
      same(
        invoice.descriptionHash,
        '3925b6f67e2c340036ed12093dd44e0368df1b6ea26c53dbe4811f58fd5db8c1',
      );
      same(invoice.fallbackAddresses.single.version, 17);
      same(invoice.fallbackAddresses.single.payload.length, 20);
    },
  );

  check('pico conversion, sats ceiling, routing hints and fractional-msat rejection', () {
    final result = extractor.extract(pico, now: issued);
    same(result.amountMsat, BigInt.from(967878534));
    same(result.suggestedSats, BigInt.from(967879));
    final invoice = Bolt11Invoice.decode(pico);
    same(invoice.minFinalCltvExpiry, BigInt.from(10));
    same(invoice.routeHints.single.single.feeBaseMsat, 1000);
    same(invoice.routeHints.single.single.cltvExpiryDelta, 40);
    same(
      extractor.extract(subMsat, now: issued).status,
      Bolt11PasteStatus.malformed,
    );
  });

  check('checksum, malformed duplicate hash tag and bad signatures differ', () {
    same(
      extractor
          .extract('${coffee.substring(0, coffee.length - 1)}q', now: issued)
          .status,
      Bolt11PasteStatus.badChecksum,
    );
    same(
      extractor.extract(duplicatePaymentTag, now: issued).status,
      Bolt11PasteStatus.malformed,
    );
    same(
      extractor.extract(noRecovery, now: issued).status,
      Bolt11PasteStatus.badSignature,
    );
    same(
      extractor.extract(highSWithPayee, now: issued).status,
      Bolt11PasteStatus.malformed, // Also repeats the payment-secret tag.
    );
  });

  check(
    'a matching disclosed preimage is distinct from syntactic references',
    () {
      const paymentHash =
          '66687aadf862bd776c8fc18b8e9f8e20089714856ee233b3902a591d0d5f2925';
      final amount = BigInt.parse('9007199254740993');
      final lightning = LightningEvidence(
        paymentHash: paymentHash,
        preimage: '00' * 32,
        amountMsat: amount,
      );
      same(lightning.hasMatchingPreimage, true);
      same(lightning.verificationStatus, VerificationStatus.preimageVerified);
      same(lightning.amountMsat.toString(), '9007199254740993');
      same(
        LightningEvidence(
          paymentHash: hash,
          preimage: '00' * 32,
        ).verificationStatus,
        VerificationStatus.unverifiedRef,
      );
      rejects(
        () => LightningEvidence(
          paymentHash: hash.toUpperCase().replaceRange(0, 1, 'A'),
        ),
      );
      rejects(() => LightningEvidence(paymentHash: hash, preimage: 'ab'));
      final ref = OnChainEvidence(
        network: BitcoinNetwork.signet,
        txid: hash,
        vout: 0,
      );
      same(ref.verificationStatus, VerificationStatus.unverifiedRef);
      same(
        ref.explorerUri(baseUrl: 'https://explorer.example/proxy/').toString(),
        'https://explorer.example/proxy/signet/tx/$hash',
      );
      same(
        OnChainEvidence(
          network: BitcoinNetwork.testnet,
          txid: hash,
        ).explorerUri().path,
        '/testnet/tx/$hash',
      );
      same(
        OnChainEvidence(
          network: BitcoinNetwork.mainnet,
          txid: hash,
        ).explorerUri().path,
        '/tx/$hash',
      );
      rejects(
        () => OnChainEvidence(
          network: BitcoinNetwork.mainnet,
          txid: hash,
          vout: -1,
        ),
      );
    },
  );

  check('external references are sanitized and capped in UTF-8 bytes', () {
    final reference = ExternalRefEvidence(note: ' \u0000à\u001f deux\u007f ');
    same(reference.note, 'à deux');
    same(reference.verificationStatus, VerificationStatus.unverifiedRef);
    same(ExternalRefEvidence(note: 'é' * 80).note.length, 80);
    rejects(() => ExternalRefEvidence(note: 'é' * 81));
    rejects(() => ExternalRefEvidence(note: ' \u0000 '));
  });
}
