// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class BagatelleLocalizationsEn extends BagatelleLocalizations {
  BagatelleLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Bagatelle';

  @override
  String get welcomeTagline => 'Share trip expenses, without an account.';

  @override
  String get createGroupButton => '+ Create a group';

  @override
  String get waitingInvitation => 'Invitation waiting.';

  @override
  String get openingInvitation => 'Opening invitation…';

  @override
  String get retainedInvitation =>
      'Invitation waiting. It will open after this action.';

  @override
  String get degradedGroup => 'Read-only — storage unavailable';

  @override
  String get backupExportHint =>
      'Keep the invitation link separately. The file alone cannot restore the group.';

  @override
  String get backupImportHint =>
      'Open the group with its invitation link first. The backup does not restore your signing identity.';

  @override
  String repaymentRateChanged(String newSats, String oldSats) {
    return 'The rate changed: $newSats sats instead of $oldSats. Check the new amount before confirming.';
  }

  @override
  String repaymentApproveNewSats(String amount) {
    return 'Confirm $amount sats';
  }

  @override
  String get joinWithInvitation => 'Join with an invitation';

  @override
  String get discoverLisbonDemo => 'Discover the Lisbon trip';

  @override
  String get allMyGroups => 'All my groups';

  @override
  String get newGroupButton => '+ New group';

  @override
  String get inviteFriends => 'Invite friends';

  @override
  String get exitDemo => '← Exit demo';

  @override
  String get joinWithoutAccount => 'Join without an account';

  @override
  String get invitationInputLabel => 'Invitation link or fragment';

  @override
  String get joinAction => 'Join';

  @override
  String get invitationEmptyError =>
      'Paste a #bagatelle=… invitation link before continuing.';

  @override
  String get invalidInvitation =>
      'Invalid invitation or incompatible with this workspace.';

  @override
  String get whoAreYou => 'Who are you?';

  @override
  String get identityConfirmed => 'Identity confirmed.';

  @override
  String get addExpenseButton => '+ Add an expense';

  @override
  String get seatUnavailable =>
      'This place is no longer available. Choose another place.';

  @override
  String get addMyNameTitle => 'Add my first name';

  @override
  String get addMyNameButton => '+ Add my first name';

  @override
  String get yourFirstName => 'Your first name';

  @override
  String get continueAction => 'Continue';

  @override
  String get joinRequestAuthorized => 'Place authorized';

  @override
  String get joinRequestClaim => 'Claim my place';

  @override
  String get joinRequestReady => 'Request ready to send';

  @override
  String get joinRequestWaiting => 'Awaiting authorization';

  @override
  String joinRequestPrepared(String name) {
    return '$name, your request is ready.';
  }

  @override
  String joinRequestNeedsCreator(String name) {
    return '$name, the person who created the group must authorize your place.';
  }

  @override
  String get joinRequestReceiptUnknown =>
      'Receipt of the request is not confirmed.';

  @override
  String get joinRequestReadOnly =>
      'You can read the group but cannot write yet.';

  @override
  String get joinRequestCopy => 'Copy request';

  @override
  String get joinRequestCopied => 'Request copied.';

  @override
  String get joinRequestSend => 'Send request';

  @override
  String get joinRequestResend => 'Resend';

  @override
  String get namedSlotRequestCopied =>
      'Request copied. Send it to the person who created the group to authorize your place.';

  @override
  String get pasteAction => 'Paste';

  @override
  String get enterValueError => 'Enter a value.';

  @override
  String get joinGroupTitle => 'Join a group';

  @override
  String groupParticipantCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count participants',
      one: '1 participant',
    );
    return '$_temp0';
  }

  @override
  String get groupStartCurrency => 'Starting currency';

  @override
  String get groupParticipantsSection => 'Participants';

  @override
  String get groupAdvancedOptions => 'Advanced options';

  @override
  String get groupAccountingSection => 'Group accounting';

  @override
  String groupKeepFiatAndBitcoin(String currency) {
    return 'Keep $currency and bitcoin separate';
  }

  @override
  String get groupFiatPolicyExplanation =>
      'Debts keep their currency; bitcoin expenses stay separate.';

  @override
  String get groupParticipantPlaceholder => 'E.g. Jules';

  @override
  String get groupAllInBitcoin => 'Everything in bitcoin';

  @override
  String get newGroupTitle => 'New group';

  @override
  String get groupNameRequired => 'Give the group a name.';

  @override
  String get ownFirstNameRequired => 'Enter at least your first name.';

  @override
  String get createGroupError =>
      'Unable to create the group. Check the fields.';

  @override
  String get groupNameLabel => 'Group name';

  @override
  String get groupNameExample => 'E.g. Lyon weekend';

  @override
  String get currencyLabel => 'Currency:';

  @override
  String get participantsLabel => 'Participants';

  @override
  String removeParticipant(String name) {
    return 'Remove $name';
  }

  @override
  String get addParticipantTooltip => 'Add participant';

  @override
  String accountingPolicyLabel(String policy) {
    return 'Accounting: $policy';
  }

  @override
  String get fiatPreservedDefault => 'Fiat preserved (default)';

  @override
  String get satsStandardAtT0 => 'Standard sats at T0';

  @override
  String get fiatPreserved => 'Fiat preserved';

  @override
  String get creatingGroup => 'Creating…';

  @override
  String get createGroupSubmit => 'Create group';

  @override
  String get addParticipantLabel => 'Add a participant';

  @override
  String get addParticipantButton => '+ Add a participant';

  @override
  String get backupFileName => 'group.bagatelle';

  @override
  String get lisbonTripTitle => 'Lisbon trip';

  @override
  String get insecureBrowserNotice =>
      'Insecure HTTP preview: use the HTTPS link (or the APK) for persistence, .bagatelle export and sync.';

  @override
  String get readOnlyNotice => 'Read-only tab (another Bagatelle tab is open)';

  @override
  String get temporarySessionNotice =>
      'Temporary session: data will not be kept after closing.';

  @override
  String get activateTab => 'Activate this tab';

  @override
  String get lostClaimNotice =>
      'Place already claimed — choose or request a place';

  @override
  String get loading => 'Loading…';

  @override
  String get readOnlyAddExpense =>
      'Read-only tab (another Bagatelle tab is open). Activate this tab to add an expense.';

  @override
  String get actionFailed => 'Action failed. Check the data or try again.';

  @override
  String get expenseDeleted => 'Expense deleted.';

  @override
  String get undoAction => 'Undo';

  @override
  String get pasteManually => 'Paste manually';

  @override
  String get useAction => 'Use';

  @override
  String get expensesTab => 'Expenses';

  @override
  String get balancesTab => 'Balances';

  @override
  String get owedToYou => 'You are owed';

  @override
  String get youOwe => 'You owe';

  @override
  String get yourBalance => 'Your balance';

  @override
  String get alsoOwedToYou => 'You are also owed';

  @override
  String get youAlsoOwe => 'You also owe';

  @override
  String pendingSettlementRequests(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests to review',
      one: '1 request to review',
    );
    return '$_temp0';
  }

  @override
  String get noResults => 'No results';

  @override
  String get noExpenses => 'No expenses';

  @override
  String get firstExpenseButton => '+ First expense';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get redactedLabel => '[Label erased]';

  @override
  String get settlement => 'Settlement';

  @override
  String get advance => 'Advance';

  @override
  String get refund => 'Refund';

  @override
  String get expense => 'Expense';

  @override
  String get yourTripShare => 'Your trip share';

  @override
  String get myShare => 'My share';

  @override
  String get youAdvanced => 'You advanced';

  @override
  String get groupTotal => 'Group total';

  @override
  String get firstNameLabel => 'First name';

  @override
  String get addAction => 'Add';

  @override
  String get bolt11InvoiceLabel => 'Lightning invoice';

  @override
  String expensePayerAmount(String payer, String amount) {
    return '$payer · $amount';
  }

  @override
  String expenseDate(String date) {
    return 'Date: $date';
  }

  @override
  String expenseCategory(String category) {
    return 'Category: $category';
  }

  @override
  String expenseEditedBy(String name) {
    return 'Edited by $name';
  }

  @override
  String get splitLabel => 'Split';

  @override
  String get editAction => 'Edit';

  @override
  String get duplicateAction => 'Duplicate';

  @override
  String get copyMempoolLink => 'Copy mempool.space link';

  @override
  String get deleteAction => 'Delete';

  @override
  String get redactLabelAction => 'Erase label';

  @override
  String get redactReferenceAction => 'Erase reference';

  @override
  String get deleteExpenseTitle => 'Delete this expense?';

  @override
  String get deleteExpenseConsequence =>
      'This removes the expense from the group balances.';

  @override
  String get deleteExpenseAction => 'Delete expense';

  @override
  String get detailsRedacted => 'Details erased.';

  @override
  String get linkCopied => 'Link copied.';

  @override
  String get saveAction => 'Save';

  @override
  String get whoPaid => 'Who paid?';

  @override
  String get whoReceived => 'Who received it?';

  @override
  String totalPercentage(String percentage) {
    return 'Total: $percentage %';
  }

  @override
  String get rateFrozen => 'T0 rate locked';

  @override
  String get rateSearching => 'Looking up T0 rate…';

  @override
  String get validateAmountSplit => 'Check the amount and split.';

  @override
  String get participantAddError => 'Unable to add this participant.';

  @override
  String get staleExpenseEdit =>
      'This expense has changed. Close and reopen its details.';

  @override
  String get groupChangedRetry =>
      'The group has changed. Check the shares and try again.';

  @override
  String get expenseSaveError => 'Unable to save the expense.';

  @override
  String get invoiceExpiredReceipt =>
      'Expired invoice: historical receipt only.';

  @override
  String get invoiceAmountless => 'Invoice without amount: enter an amount.';

  @override
  String get invoiceBadChecksum => 'Invalid Lightning invoice checksum.';

  @override
  String get invoiceBadSignature => 'Invalid Lightning invoice signature.';

  @override
  String get invoiceMalformed => 'Invalid Lightning invoice.';

  @override
  String get invoiceTestNetworkRejected => 'Test invoice rejected on mainnet.';

  @override
  String get invoiceDuplicateHash => 'This invoice is already in the expenses.';

  @override
  String get satsStandardBanner => 'Sats standard · T0';

  @override
  String get provisionalRatesNotice =>
      'Provisional T0 rate: some expenses are not yet included.';

  @override
  String get chooseRepaymentRequest => 'Which request?';

  @override
  String get repaymentWithoutRequest => 'No request';

  @override
  String requestChoiceFrom(String name) {
    return '$name asks you';
  }

  @override
  String requestChoiceFor(String name) {
    return 'Request to $name';
  }

  @override
  String settlementRequestFrom(String creditor, String amount) {
    return '$creditor is asking you for $amount.';
  }

  @override
  String get allBalanced => 'Everything is balanced';

  @override
  String get settlementDetailsBitcoin => 'Details / Bitcoin';

  @override
  String get recordingPayment => 'Recording…';

  @override
  String get markAsPaid => 'Mark as paid';

  @override
  String get repaymentRecorded => 'Repayment recorded';

  @override
  String get requestRecordedNoBalanceChange =>
      'Request recorded · balances unchanged.';

  @override
  String settlementReminder(String debtor, String creditor, String amount) {
    return '$debtor → $creditor: $amount to settle outside Bagatelle.';
  }

  @override
  String get reminderCopied => 'Reminder copied.';

  @override
  String get settlementChangedError =>
      'The settlement changed or could not be recorded.';

  @override
  String get confirmReceiptAction => 'Confirm receipt';

  @override
  String get receiptConfirmed => 'Receipt confirmed';

  @override
  String get repaymentHistoryDetail => 'Repayment details';

  @override
  String get repaymentHistoryRecorded => 'Recorded';

  @override
  String get repaymentHistoryContested => 'Disputed';

  @override
  String get repaymentHistoryDisputeWithProof =>
      'This repayment no longer counts. The other party can confirm it using the proof.';

  @override
  String get repaymentHistoryDisputeWithProofForViewer =>
      'This repayment no longer counts. You can confirm it using the proof.';

  @override
  String get repaymentHistoryDisputeWithoutProof =>
      'This repayment no longer counts. Without proof, a new declaration is needed.';

  @override
  String get repaymentWithdrawMine => 'Withdraw my declaration';

  @override
  String get repaymentWithdrawPrompt => 'Withdraw this declaration?';

  @override
  String get repaymentWithdrawConsequence =>
      'It will stay in history but will no longer count.';

  @override
  String get repaymentHistoryPaidBitcoin => 'Paid in bitcoin:';

  @override
  String get repaymentHistoryReleasedFiat => 'Debt cleared:';

  @override
  String repaymentHistoryReleasedSummary(
    String payer,
    String payee,
    String fiat,
    String bitcoin,
  ) {
    return 'Repayment from $payer to $payee. Debt cleared: $fiat. Paid in bitcoin: $bitcoin.';
  }

  @override
  String get settlementWithdrawn => 'Withdrawn';

  @override
  String get recreateWithProof => 'Withdraw, then redo with proof';

  @override
  String get loadingReference => 'Loading reference…';

  @override
  String get localReferenceReadError => 'Unable to read the local reference.';

  @override
  String get contestAction => 'Contest';

  @override
  String get withdrawAction => 'Withdraw';

  @override
  String get settlementRecorded => 'Settlement recorded.';

  @override
  String get invalidAmount => 'Enter a valid amount.';

  @override
  String get confirmOverpayment => 'Confirm the overpayment before recording.';

  @override
  String get waitForValidRate => 'Wait for a valid conversion rate.';

  @override
  String get currentRateUnavailable => 'Current rate unavailable.';

  @override
  String get repaymentConversionOutOfRange =>
      'The converted amount exceeds the sats limit.';

  @override
  String get paymentHashUnverified => 'Payment hash: unverified reference.';

  @override
  String get invalidLightningProof => 'Invalid Lightning proof.';

  @override
  String get onlySettlementParties =>
      'Only the two parties can record this settlement.';

  @override
  String get debtChangedConfirmOverpayment =>
      'The amount due has changed. Confirm the overpayment.';

  @override
  String get settlementSaveError => 'Unable to save the settlement.';

  @override
  String get retryPrivateRepaymentReference => 'Retry saving';

  @override
  String get settlementSavedWithoutPrivateRef =>
      'Settlement recorded without the private reference.';

  @override
  String get lightningInputFormat =>
      'Enter the hash or Lightning invoice, then the preimage.';

  @override
  String get preimageHexError =>
      'The preimage must contain 64 hexadecimal characters.';

  @override
  String get invalidLightningInvoice => 'Invalid Lightning invoice.';

  @override
  String get preimageMismatch => 'The preimage does not match the invoice.';

  @override
  String get invalidOnchainReference => 'Invalid on-chain reference.';

  @override
  String get verificationNoProof => 'Without proof';

  @override
  String get verificationUnverifiedRef => 'Unverified reference';

  @override
  String get verificationPreimage => 'Preimage matches the invoice';

  @override
  String get verificationContested => 'Payment contested';

  @override
  String get preparingInvitation => 'Preparing invitation…';

  @override
  String get inviteReadAccess =>
      'Anyone with the link can read the group’s expenses.';

  @override
  String get invitePreparationError => 'Unable to prepare this invitation.';

  @override
  String get invitePreparationRetry =>
      'Unable to prepare this invitation. Try again.';

  @override
  String get advanced => 'Advanced';

  @override
  String get groupLink => 'Group link';

  @override
  String reservedGroupLink(String name) {
    return 'Reserved link · $name';
  }

  @override
  String get shareGroupLink => 'Share group link';

  @override
  String get shareReservedLink => 'Share reserved link';

  @override
  String get invitationLinkCopied => 'Invitation link copied.';

  @override
  String get shareTextSummary => 'Share a text summary';

  @override
  String get summaryCopied => 'Summary copied to clipboard';

  @override
  String groupSummaryTotal(String amount) {
    return 'Group total: $amount';
  }

  @override
  String summaryPendingT0Expenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses are waiting for a final T0 rate.',
      one: '$count expense is waiting for a final T0 rate.',
    );
    return '$_temp0';
  }

  @override
  String get balancesHeading => 'Balances:';

  @override
  String get repaymentsHeading => 'Repayments:';

  @override
  String get noRepaymentsPlanned => 'No repayments to make.';

  @override
  String summaryMemberBalance(String name, String amount) {
    return '$name: $amount';
  }

  @override
  String summaryRepayment(String debtor, String creditor, String amount) {
    return '$debtor → $creditor: $amount';
  }

  @override
  String get settingsDisplay => 'Display';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsGroupAndData => 'Group and data';

  @override
  String get settingsSharing => 'Sharing';

  @override
  String get settingsStorage => 'Storage';

  @override
  String get settingsTechnical => 'Technical options';

  @override
  String get satsExplanation => 'Sats are small units of bitcoin.';

  @override
  String get dismissSatsExplanation => 'Dismiss the sats explanation';

  @override
  String get settings => 'Settings';

  @override
  String get enableBauhausPaper => 'Enable Bauhaus Paper';

  @override
  String get enableOled => 'Enable OLED';

  @override
  String get bitcoinUnit => 'Bitcoin unit';

  @override
  String bitcoinUnitValue(String unit) {
    return 'Bitcoin unit: $unit';
  }

  @override
  String get participantsAddRename => 'Participants (add / rename)';

  @override
  String get timeTravelShort => 'If kept in BTC';

  @override
  String get timeTravelQuestion => 'What if kept in bitcoin?';

  @override
  String get advancedRelaysKeys => 'Advanced: Relays & Keys';

  @override
  String get synchronize => 'Synchronize';

  @override
  String get groupShareUnsharedDevice => 'Saved on this device, not shared yet';

  @override
  String get groupShareUnshared => 'Saved on this phone, not shared yet';

  @override
  String get groupShareNoPending => 'No pending entries';

  @override
  String get groupShareTemporary => 'Temporary session.';

  @override
  String get groupShareUnknown => 'Sharing status unknown.';

  @override
  String get noRelaysConfigured => 'No relays configured.';

  @override
  String syncStatus(String status) {
    return 'Sync: $status.';
  }

  @override
  String get syncAccepted => 'publish accepted';

  @override
  String get syncDeferred => 'publish deferred';

  @override
  String get syncRejected => 'no relay accepted the publication';

  @override
  String get syncUpToDate => 'up to date';

  @override
  String get exportBackup => 'Export .bagatelle';

  @override
  String get backupExported => '.bagatelle backup exported.';

  @override
  String get backupHandedOff =>
      'Backup handed off — verify the file was saved on your device.';

  @override
  String get importBackup => 'Import .bagatelle';

  @override
  String get backupMerged => 'Backup merged.';

  @override
  String renameParticipant(String name) {
    return 'Rename $name';
  }

  @override
  String get renameParticipantTitle => 'Rename participant';

  @override
  String get participantRenamed => 'Participant renamed.';

  @override
  String get participantAdded => 'Participant added.';

  @override
  String get relaysAndKeys => 'Relays & Keys';

  @override
  String get nostrRelays => 'Nostr relays';

  @override
  String get mySeatPublicKey => 'Public key for my place';

  @override
  String get authorizeSeat => 'Authorize a place';

  @override
  String get publicKeyCopied => 'Public key copied.';

  @override
  String get memberIdPublicKeyLabel => 'Member ID m0… and public key';

  @override
  String get authorizeAction => 'Authorize';

  @override
  String get seatAuthorized => 'Place authorized.';

  @override
  String get relaysSaved => 'Relays saved.';

  @override
  String get relayValidationError =>
      'Enter up to eight valid wss:// relay addresses.';

  @override
  String get relaySaveError => 'Unable to save relays.';

  @override
  String get relayAddressesLabel => 'wss:// addresses separated by commas';

  @override
  String get saveRelays => 'Save relays';

  @override
  String get closeOtherTabError =>
      'Close the other Bagatelle tab, then try again.';

  @override
  String get tabActivationError => 'Unable to activate this tab. Try again.';

  @override
  String get openWorkspaceError => 'Unable to open the Bagatelle workspace.';

  @override
  String get preparingLisbonDemo => 'Preparing the Lisbon demo…';

  @override
  String get openingApp => 'Opening Bagatelle…';

  @override
  String get continueTemporary => 'Continue in a temporary session';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get languageFrench => 'Français';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageRussian => 'Русский';

  @override
  String get languageUkrainian => 'Українська';

  @override
  String get languageArmenian => 'Հայերեն';

  @override
  String get languageEnglish => 'English';

  @override
  String get euros => 'Euros';

  @override
  String get bitcoin => 'Bitcoin';

  @override
  String get showFiatExpenses => 'View expenses in euros';

  @override
  String get showFiatBalances => 'View balances in euros';

  @override
  String showCurrencyExpenses(String currency) {
    return 'View expenses in $currency';
  }

  @override
  String showCurrencyBalances(String currency) {
    return 'View balances in $currency';
  }

  @override
  String get showBitcoinExpenses => 'View expenses in bitcoin';

  @override
  String get showBitcoinBalances => 'View balances in bitcoin';

  @override
  String get openBitcoinBalances => 'View Bitcoin balances';

  @override
  String get bitcoinRepayments => 'Bitcoin settlements';

  @override
  String get bitcoinOnlyRepayments => 'This group settles debts in bitcoin.';

  @override
  String get rateUnavailable => 'Bitcoin rate unavailable';

  @override
  String get balanceWaitingForRate => 'Balance awaiting exchange rate';

  @override
  String get pendingRateExplanation =>
      'Pending expenses will count once their exchange rate is confirmed.';

  @override
  String get provisionalRate => 'Provisional rate';

  @override
  String get atBalance => 'Settled';

  @override
  String get shortGroup => 'Group';

  @override
  String get shortShare => 'Your share';

  @override
  String get youMember => 'You';

  @override
  String get paidByYou => 'Paid by you';

  @override
  String get expenseAddedByYou => 'Added by you';

  @override
  String expenseAddedBy(String member) {
    return 'Added by $member';
  }

  @override
  String get receivedByYou => 'Received by you';

  @override
  String get editedByYou => 'Edited by you';

  @override
  String get searchAndFilter => 'Search and filter';

  @override
  String get expenseDetail => 'Expense details';

  @override
  String get moreOptions => 'More options';

  @override
  String get repayments => 'Repayments';

  @override
  String oweToMember(String name) {
    return 'You owe $name';
  }

  @override
  String memberOwesYou(String name) {
    return '$name owes you';
  }

  @override
  String showSettlementHistory(int count) {
    return 'View history ($count)';
  }

  @override
  String hideSettlementHistory(int count) {
    return 'Hide history ($count)';
  }

  @override
  String get recordingBalancePreview => 'Preview · repayment is being recorded';

  @override
  String expenseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses',
      one: '$count expense',
    );
    return '$_temp0';
  }

  @override
  String otherSettlements(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count settlements between friends',
      one: '$count settlement between friends',
    );
    return '$_temp0';
  }

  @override
  String get entryFinish => 'Finish';

  @override
  String get entryAmount => 'Enter amount';

  @override
  String get entryTitle => 'Expense title';

  @override
  String entryForCount(int count) {
    return 'For $count';
  }

  @override
  String get expenseAdded => 'Expense added';

  @override
  String get entryCategory => 'Category';

  @override
  String get refundedShare => 'Refunded share';

  @override
  String debtBetween(String debtor, String creditor, String amount) {
    return '$debtor owes $amount to $creditor.';
  }

  @override
  String repaymentBetween(String payer, String payee, String amount) {
    return 'Repayment from $payer to $payee: $amount.';
  }

  @override
  String get entryFinishLong => 'Finish entering amount';

  @override
  String entryPerPerson(String amount) {
    return '$amount/person';
  }

  @override
  String get splitEqualShort => 'Equal';

  @override
  String get splitPartsShort => 'Parts';

  @override
  String get splitParticipants => 'Participants';

  @override
  String get splitQuote => 'Share';

  @override
  String get splitAmountEntered => 'Entered amount';

  @override
  String get splitPercentColumn => 'Percentage';

  @override
  String splitAmountFor(String name) {
    return 'Amount for $name';
  }

  @override
  String splitSelectionCount(int selected, int total) {
    return '$selected of $total people';
  }

  @override
  String get splitComplete => 'Fully allocated';

  @override
  String get splitRemainder => 'Remaining';

  @override
  String get splitExcess => 'Over';

  @override
  String get splitDistributeRemainder => 'Split the remainder';

  @override
  String get splitFixedExceedsTotal =>
      'Fixed shares exceed the expense amount.';

  @override
  String get splitExactRequired => 'The amounts must add up to the expense.';

  @override
  String get splitPercentRequired =>
      'Enter a positive percentage for each selected person. The total must be 100%.';

  @override
  String get pendingRepaymentUnposted => 'Not counted yet';

  @override
  String get pendingRepaymentUndo => 'Undo recording';

  @override
  String get pendingRepaymentFinishFirst =>
      'Review or undo the previous repayment first.';

  @override
  String get finishExpenseBeforeGroupSwitch =>
      'Finish or close the expense before switching groups.';

  @override
  String get pendingRepaymentChecking => 'Checking the journal…';

  @override
  String get pendingRepaymentUncertain => 'Write not confirmed.';

  @override
  String get pendingRepaymentCheckAgain => 'Check again';

  @override
  String get pendingRepaymentReview => 'Review repayment';

  @override
  String get pendingRepaymentWriting => 'Recording repayment…';

  @override
  String get repaymentTitle => 'Repayment';

  @override
  String repaymentPaidTo(String amount, String name) {
    return 'I paid $amount to $name';
  }

  @override
  String repaymentReceivedFrom(String amount, String name) {
    return 'I received $amount from $name';
  }

  @override
  String get repaymentAmountPaid => 'Amount paid';

  @override
  String get repaymentAmountReceived => 'Amount received';

  @override
  String repaymentCurrentDebt(String amount) {
    return 'Current debt: $amount';
  }

  @override
  String get repaymentNoMoneySent =>
      'Bagatelle records repayments. It does not send money.';

  @override
  String repaymentRemainingBeforeRecalculation(String amount) {
    return '$amount remains before the group debts are recalculated.';
  }

  @override
  String repaymentExcessBeforeRecalculation(String amount) {
    return 'The amount entered exceeds this repayment by $amount, before the group debts are recalculated.';
  }

  @override
  String repaymentConfirmExcess(String amount) {
    return 'Confirm $amount extra';
  }

  @override
  String repaymentConfirmChangedDebt(String amount) {
    return 'Confirm the updated debt of $amount';
  }

  @override
  String get repaymentConfirmExcessFirst => 'Confirm the excess to continue.';

  @override
  String get previousProofLightning => 'Lightning proof';

  @override
  String get previousProofSharedReference => 'Shared Bitcoin reference';

  @override
  String get previousProofExternal => 'External receipt';

  @override
  String get previousProofPrivateReference => 'Private Bitcoin reference';

  @override
  String get previousProofChoose =>
      'Choose what to do with the previous proof.';

  @override
  String get previousProofEnterReplacement => 'Enter valid replacement proof.';

  @override
  String previousProofType(String type) {
    return 'Previous proof: $type';
  }

  @override
  String previousProofKept(String type) {
    return 'Kept proof: $type';
  }

  @override
  String get previousProofWillReplace =>
      'The new proof replaces the previous proof.';

  @override
  String get previousProofWillRemove => 'No proof will be attached.';

  @override
  String get previousProofPaymentChanged =>
      'The amount or payment method changed. Review the proof.';

  @override
  String get previousProofKeep => 'Keep';

  @override
  String get previousProofReplace => 'Replace';

  @override
  String get previousProofRemove => 'Remove';

  @override
  String get previousProofNew => 'New proof';

  @override
  String get repaymentEvidence => 'Payment evidence';

  @override
  String get repaymentRecordAction => 'Record repayment';

  @override
  String get repaymentNoLinkedRequest => 'No request is linked.';

  @override
  String get repaymentNewDeclaration => 'New declaration';

  @override
  String repaymentRequestDebt(String amount, String name) {
    return 'Request $amount from $name';
  }

  @override
  String get repaymentRequestWaitForBalance =>
      'Wait for the repayment to be recorded or undone before requesting this amount.';

  @override
  String get repaymentRequestBlocked =>
      'A repayment for this debt is pending. Record it or undo it before requesting payment.';

  @override
  String get repaymentRequestAmount => 'Amount requested';

  @override
  String repaymentRequestHeading(String amount, String name) {
    return 'Request for $amount from $name';
  }

  @override
  String repaymentReminderText(String amount, String name, String group) {
    return '$name, you owe me $amount ($group).';
  }

  @override
  String get repaymentCopyReminder => 'Copy reminder';

  @override
  String get repaymentShareReminder => 'Share a reminder';

  @override
  String get repaymentBackToRecord => 'Record a payment received';

  @override
  String get repaymentReminderNotice =>
      'This reminder does not record or send a payment.';

  @override
  String get repaymentViewRequest => 'View request';

  @override
  String get repaymentReminderUnavailable =>
      'You can only share a reminder for a current debt.';

  @override
  String pendingRepaymentPaidTo(String amount, String name) {
    return '$amount paid to $name';
  }

  @override
  String pendingRepaymentReceivedFrom(String amount, String name) {
    return '$amount received from $name';
  }

  @override
  String get pendingRepaymentMaximum => 'max. 8 s';

  @override
  String pendingRepaymentGroup(String group) {
    return 'Group: $group';
  }

  @override
  String get pendingRepaymentWaiting => 'Pending';

  @override
  String get tricountImport => 'Import a Tricount';

  @override
  String get tricountWeb =>
      'Tricount import is available in the mobile app, not in the browser.';

  @override
  String get tricountPersistent => 'Import requires persistent storage.';

  @override
  String get tricountLink => 'Tricount share link';

  @override
  String get tricountInvalid =>
      'This link is not recognised. Paste the Tricount share link.';

  @override
  String get tricountPrivacy => 'Before opening the link';

  @override
  String get tricountPrivacyBody =>
      'Tricount will see the link and your IP address. Bagatelle doesn’t send your Bagatelle identity or the new group’s data, and it doesn’t save the link.';

  @override
  String get tricountCopyOnly =>
      'A one-time copy into a new group. The original stays unchanged and future additions won’t carry over. Photos and attachments are left out.';

  @override
  String get tricountRead => 'Read Tricount';

  @override
  String get tricountFetching => 'Reading Tricount…';

  @override
  String get tricountOffline => 'No internet connection';

  @override
  String get tricountTimeout => 'Tricount is taking too long to respond';

  @override
  String get tricountRefused => 'Link refused or not found';

  @override
  String get tricountAppVersionRefused =>
      'Tricount no longer accepts this version of the import. Update Bagatelle.';

  @override
  String get tricountCurrency => 'Unsupported currency';

  @override
  String get tricountUnreadable => 'Tricount format unreadable';

  @override
  String get tricountChangeLink => 'Change link';

  @override
  String get tricountRetry => 'Try again';

  @override
  String get tricountCancel => 'Cancel';

  @override
  String get tricountClose => 'Close';

  @override
  String get tricountPreview => 'Import preview';

  @override
  String get tricountOnePerson =>
      'Only one person should import the Tricount, then invite the others.';

  @override
  String get tricountRepaymentsIncluded =>
      'Repayments already made are taken into account.';

  @override
  String tricountIncomplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rows won’t be imported.',
      one: '$count row won’t be imported.',
    );
    return '$_temp0 The balances are incomplete.';
  }

  @override
  String get tricountUnconfirmed =>
      'Unsupported reimbursement or income format.';

  @override
  String get tricountInactive => 'Inactive row, not imported.';

  @override
  String get tricountUnreadableRow => 'Unreadable row, not imported.';

  @override
  String get tricountLimits =>
      'This Tricount exceeds Bagatelle’s import limits.';

  @override
  String get tricountEmpty =>
      'There are no expenses to copy. You can create the group with its members.';

  @override
  String get tricountChoose => 'Choose who I am';

  @override
  String get tricountCreate => 'Create new group';

  @override
  String get tricountCreating => 'Creating group…';

  @override
  String get tricountCanCancel => 'You can still cancel preparation.';

  @override
  String get tricountCommitting =>
      'Saving the group. It can no longer be cancelled.';

  @override
  String get tricountUnknown =>
      'Could not confirm whether the group was created. Check your groups before trying again.';

  @override
  String get tricountFailed => 'The group was not created.';

  @override
  String get tricountDone => 'Group imported';

  @override
  String get tricountAuthored => 'Imported expenses appear as added by you.';

  @override
  String get tricountOriginal => 'The old Tricount stays online.';

  @override
  String tricountSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rows were skipped.',
      one: '$count row was skipped.',
    );
    return '$_temp0 The balances are incomplete.';
  }

  @override
  String get tricountLabels =>
      'Some labels or names were adjusted; amounts did not change.';

  @override
  String get tricountOpen => 'Open group';

  @override
  String get tricountUnofficial => 'Unofficial access: it may stop working.';

  @override
  String get tricountPartialBalances => 'Incomplete balances';

  @override
  String get tricountBalances => 'Balances after import';

  @override
  String get tricountCompare =>
      'Compare these amounts with the final balances in Tricount.';

  @override
  String get tricountZero => 'All balances are zero.';

  @override
  String get tricountHomonyms =>
      'People with the same name get distinct names in the new group.';

  @override
  String get tricountNoGroup => 'No group or expense was saved.';

  @override
  String get tricountInvite => 'Invite members';

  @override
  String tricountSourceRow(int index) {
    return 'Row $index';
  }

  @override
  String tricountToCopy(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members members',
      one: '$members member',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows rows to copy',
      one: '$rows row to copy',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String tricountCopied(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members members',
      one: '$members member',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows rows copied',
      one: '$rows row copied',
    );
    return '$_temp0 · $_temp1';
  }
}
