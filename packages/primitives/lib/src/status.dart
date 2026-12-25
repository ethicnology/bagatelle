enum ExpenseKind { expense, advance, refund }

enum VerificationStatus {
  none,
  unverifiedRef,
  preimageVerified,
  payeeConfirmed,
  contested,
}

enum DurabilityState {
  temporaryBrowserSession,
  savedLocally,
  relayed,
  syncedWithPeers,
  backupExported,
}

enum BitcoinNetwork { mainnet, testnet, signet, regtest }
