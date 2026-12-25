# Payment evidence

`Bolt11PasteExtractor.extract` accepts a bare invoice or `lightning:` URI. Supply the reference clock, active network and previously recorded payment hashes. It returns sanitized receipt metadata, never the invoice text or payment instructions. Expired invoices remain historical references; amountless invoices need a manually entered amount. This is not a payment implementation: legacy receipt invoices without a payment secret are supported and routing features are not negotiated.

`OnChainEvidence` validates syntax only; its transaction is never looked up. `LightningEvidence` distinguishes a matching disclosed preimage from `payeeConfirmed`, which requires an explicit ledger operation. No evidence type retains the raw invoice.
