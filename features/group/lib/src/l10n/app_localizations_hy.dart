// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Armenian (`hy`).
class BagatelleLocalizationsHy extends BagatelleLocalizations {
  BagatelleLocalizationsHy([String locale = 'hy']) : super(locale);

  @override
  String get appTitle => 'Bagatelle';

  @override
  String get welcomeTagline => 'Կիսվիր ճամփորդության ծախսերով՝ առանց հաշվի։';

  @override
  String get createGroupButton => '+ Ստեղծել խումբ';

  @override
  String get waitingInvitation => 'Հրավերը սպասում է բացվելուն։';

  @override
  String get openingInvitation => 'Հրավերը բացվում է…';

  @override
  String get retainedInvitation => 'Հրավերը կբացվի այս գործողությունից հետո։';

  @override
  String get degradedGroup => 'Միայն ընթերցում․ պահոցը հասանելի չէ';

  @override
  String get backupExportHint =>
      'Հրավերի հղումը պահիր առանձին։ Միայն ֆայլով խումբը չի վերականգնվի։';

  @override
  String get backupImportHint =>
      'Նախ բացիր խումբը հրավերի հղումով։ Պատճենը չի վերականգնում քո ստորագրման ինքնությունը։';

  @override
  String repaymentRateChanged(String newSats, String oldSats) {
    return 'Փոխարժեքը փոխվել է․ $oldSats սատոշիի փոխարեն՝ $newSats։ Հաստատելուց առաջ ստուգիր նոր գումարը։';
  }

  @override
  String repaymentApproveNewSats(String amount) {
    return 'Հաստատել $amount սատոշին';
  }

  @override
  String get joinWithInvitation => 'Միանալ հրավերով';

  @override
  String get discoverLisbonDemo => 'Բացահայտել ճամփորդությունը դեպի Լիսաբոն';

  @override
  String get allMyGroups => 'Իմ բոլոր խմբերը';

  @override
  String get newGroupButton => '+ Նոր խումբ';

  @override
  String get inviteFriends => 'Հրավիրել ընկերների';

  @override
  String get exitDemo => '← Դուրս գալ ցուցադրությունից';

  @override
  String get joinWithoutAccount => 'Միանալ առանց հաշվի';

  @override
  String get invitationInputLabel => 'Հրավերի հղում կամ հատված';

  @override
  String get joinAction => 'Միանալ';

  @override
  String get invitationEmptyError =>
      'Տեղադրիր #bagatelle=… հրավերի հղումը՝ շարունակելուց առաջ։';

  @override
  String get invalidInvitation =>
      'Հրավերն անվավեր է կամ անհամատեղելի այս տարածքի հետ։';

  @override
  String get whoAreYou => 'Ո՞վ ես դու';

  @override
  String get identityConfirmed => 'Ինքնությունը հաստատված է։';

  @override
  String get addExpenseButton => '+ Ավելացնել ծախս';

  @override
  String get seatUnavailable =>
      'Այս տեղը այլևս հասանելի չէ։ Ընտրիր մեկ այլ տեղ։';

  @override
  String get addMyNameTitle => 'Ավելացնել իմ անունը';

  @override
  String get addMyNameButton => '+ Ավելացնել իմ անունը';

  @override
  String get yourFirstName => 'Քո անունը';

  @override
  String get continueAction => 'Շարունակել';

  @override
  String get joinRequestAuthorized => 'Տեղը թույլատրված է';

  @override
  String get joinRequestClaim => 'Զբաղեցնել իմ տեղը';

  @override
  String get joinRequestReady => 'Հարցումը պատրաստ է ուղարկելու';

  @override
  String get joinRequestWaiting => 'Սպասում է թույլտվության';

  @override
  String joinRequestPrepared(String name) {
    return '$name, հարցումդ պատրաստ է։';
  }

  @override
  String joinRequestNeedsCreator(String name) {
    return '$name, խումբը ստեղծած անձը պետք է թույլատրի քո տեղը։';
  }

  @override
  String get joinRequestReceiptUnknown => 'Հարցման ստացումը հաստատված չէ։';

  @override
  String get joinRequestReadOnly =>
      'Կարող ես կարդալ խումբը, բայց դեռ չես կարող գրել։';

  @override
  String get joinRequestCopy => 'Պատճենել հարցումը';

  @override
  String get joinRequestCopied => 'Հարցումը պատճենված է։';

  @override
  String get joinRequestSend => 'Ուղարկել հարցումը';

  @override
  String get joinRequestResend => 'Կրկին ուղարկել';

  @override
  String get namedSlotRequestCopied =>
      'Հարցումը պատճենված է։ Ուղարկիր այն խումբը ստեղծած անձին՝ քո տեղը հաստատելու համար։';

  @override
  String get pasteAction => 'Տեղադրել';

  @override
  String get enterValueError => 'Մուտքագրիր արժեք։';

  @override
  String get joinGroupTitle => 'Միանալ խմբին';

  @override
  String groupParticipantCount(int count) {
    return '$count մասնակից';
  }

  @override
  String get groupStartCurrency => 'Սկզբնական արժույթ';

  @override
  String get groupParticipantsSection => 'Մասնակիցներ';

  @override
  String get groupAdvancedOptions => 'Ընդլայնված ընտրանքներ';

  @override
  String get groupAccountingSection => 'Խմբի հաշվառում';

  @override
  String groupKeepFiatAndBitcoin(String currency) {
    return 'Առանձին հաշվառում՝ $currency և բիթքոյն';
  }

  @override
  String get groupFiatPolicyExplanation =>
      'Պարտքերը պահպանում են իրենց արժույթը, իսկ բիթքոյնով ծախսերը մնում են առանձին։';

  @override
  String get groupParticipantPlaceholder => 'Օրինակ՝ Ժյուլ';

  @override
  String get groupAllInBitcoin => 'Ամեն ինչ բիթքոյնով';

  @override
  String get newGroupTitle => 'Նոր խումբ';

  @override
  String get groupNameRequired => 'Տուր խմբին անուն։';

  @override
  String get ownFirstNameRequired => 'Մուտքագրիր գոնե քո անունը։';

  @override
  String get createGroupError => 'Հնարավոր չէ ստեղծել խումբը։ Ստուգիր դաշտերը։';

  @override
  String get groupNameLabel => 'Խմբի անունը';

  @override
  String get groupNameExample => 'Օր.՝ Շաբաթավերջ Լիոնում';

  @override
  String get currencyLabel => 'Արժույթ՝';

  @override
  String get participantsLabel => 'Մասնակիցներ';

  @override
  String removeParticipant(String name) {
    return 'Հեռացնել մասնակցին՝ $name';
  }

  @override
  String get addParticipantTooltip => 'Ավելացնել մասնակցին';

  @override
  String accountingPolicyLabel(String policy) {
    return 'Հաշվառում՝ $policy';
  }

  @override
  String get fiatPreservedDefault => 'Ֆիատը պահպանվում է (լռելյայն)';

  @override
  String get satsStandardAtT0 => 'Sats ստանդարտ՝ T0-ում';

  @override
  String get fiatPreserved => 'Ֆիատը պահպանվում է';

  @override
  String get creatingGroup => 'Ստեղծվում է…';

  @override
  String get createGroupSubmit => 'Ստեղծել խումբը';

  @override
  String get addParticipantLabel => 'Ավելացնել մասնակից';

  @override
  String get addParticipantButton => '+ Ավելացնել մասնակից';

  @override
  String get backupFileName => 'խումբ.bagatelle';

  @override
  String get lisbonTripTitle => 'Ճամփորդություն դեպի Լիսաբոն';

  @override
  String get insecureBrowserNotice =>
      'Ոչ անվտանգ HTTP նախադիտում. Օգտագործիր HTTPS հղումը (կամ APK-ը)՝ տվյալները պահպանելու, .bagatelle արտահանելու և համաժամացնելու համար։';

  @override
  String get readOnlyNotice =>
      'Միայն կարդալու ներդիր (Bagatelle-ի մեկ այլ ներդիր բաց է)';

  @override
  String get temporarySessionNotice =>
      'Ժամանակավոր սեսիա. Փակելուց հետո տվյալները չեն պահպանվի։';

  @override
  String get activateTab => 'Ակտիվացնել այս ներդիրը';

  @override
  String get lostClaimNotice =>
      'Տեղն արդեն զբաղված է. Ընտրիր կամ խնդրիր մեկ այլ տեղ';

  @override
  String get loading => 'Բեռնվում է…';

  @override
  String get readOnlyAddExpense =>
      'Միայն կարդալու ներդիր (Bagatelle-ի մեկ այլ ներդիր բաց է)։ Ակտիվացրու այս ներդիրը՝ ծախս ավելացնելու համար։';

  @override
  String get actionFailed =>
      'Գործողությունը չհաջողվեց։ Ստուգիր տվյալները կամ կրկին փորձիր։';

  @override
  String get expenseDeleted => 'Ծախսը ջնջված է։';

  @override
  String get undoAction => 'Հետարկել';

  @override
  String get pasteManually => 'Տեղադրել ձեռքով';

  @override
  String get useAction => 'Օգտագործել';

  @override
  String get expensesTab => 'Ծախսեր';

  @override
  String get balancesTab => 'Հաշվեկշիռ';

  @override
  String get owedToYou => 'Քեզ պարտք են';

  @override
  String get youOwe => 'Դու պարտք ունես';

  @override
  String get yourBalance => 'Քո մնացորդը';

  @override
  String get alsoOwedToYou => 'Քեզ նաև պարտք են';

  @override
  String get youAlsoOwe => 'Դու նաև պարտք ունես';

  @override
  String pendingSettlementRequests(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count հարցում՝ դիտելու համար',
      one: '1 հարցում՝ դիտելու համար',
    );
    return '$_temp0';
  }

  @override
  String get noResults => 'Արդյունքներ չկան';

  @override
  String get noExpenses => 'Ծախսեր չկան';

  @override
  String get firstExpenseButton => '+ Առաջին ծախսը';

  @override
  String get today => 'Այսօր';

  @override
  String get yesterday => 'Երեկ';

  @override
  String get redactedLabel => '[Պիտակը ջնջված է]';

  @override
  String get settlement => 'Հաշվեհարար';

  @override
  String get advance => 'Կանխավճար';

  @override
  String get refund => 'Վերադարձ';

  @override
  String get expense => 'Ծախս';

  @override
  String get yourTripShare => 'Քո մասնաբաժինը ճամփորդությունից';

  @override
  String get myShare => 'Իմ մասնաբաժինը';

  @override
  String get youAdvanced => 'Դու կանխավճարել ես';

  @override
  String get groupTotal => 'Խմբի ընդհանուրը';

  @override
  String get firstNameLabel => 'Անուն';

  @override
  String get addAction => 'Ավելացնել';

  @override
  String get bolt11InvoiceLabel => 'Lightning հաշիվ';

  @override
  String expensePayerAmount(String payer, String amount) {
    return '$payer · $amount';
  }

  @override
  String expenseDate(String date) {
    return 'Ամսաթիվ՝ $date';
  }

  @override
  String expenseCategory(String category) {
    return 'Կատեգորիա՝ $category';
  }

  @override
  String expenseEditedBy(String name) {
    return 'Խմբագրողը՝ $name';
  }

  @override
  String get splitLabel => 'Բաշխում';

  @override
  String get editAction => 'Խմբագրել';

  @override
  String get duplicateAction => 'Կրկնօրինակել';

  @override
  String get copyMempoolLink => 'Պատճենել mempool.space հղումը';

  @override
  String get deleteAction => 'Ջնջել';

  @override
  String get redactLabelAction => 'Ջնջել պիտակը';

  @override
  String get redactReferenceAction => 'Ջնջել հղումը';

  @override
  String get deleteExpenseTitle => 'Ջնջե՞լ այս ծախսը';

  @override
  String get deleteExpenseConsequence =>
      'Այս գործողությունը կհեռացնի ծախսը խմբի հաշվեկշիռներից։';

  @override
  String get deleteExpenseAction => 'Ջնջել ծախսը';

  @override
  String get detailsRedacted => 'Մանրամասները ջնջված են։';

  @override
  String get linkCopied => 'Հղումը պատճենված է։';

  @override
  String get saveAction => 'Պահպանել';

  @override
  String get whoPaid => 'Ո՞վ վճարեց';

  @override
  String get whoReceived => 'Ո՞վ ստացավ';

  @override
  String totalPercentage(String percentage) {
    return 'Ընդամենը՝ $percentage %';
  }

  @override
  String get rateFrozen => 'T0 փոխարժեքը ամրագրված է';

  @override
  String get rateSearching => 'T0 փոխարժեքի որոնում…';

  @override
  String get validateAmountSplit => 'Ստուգիր գումարը և բաշխումը։';

  @override
  String get participantAddError => 'Հնարավոր չէ ավելացնել այս մասնակցին։';

  @override
  String get staleExpenseEdit =>
      'Այս ծախսը փոփոխվել է։ Փակիր և նորից բացիր մանրամասները։';

  @override
  String get groupChangedRetry =>
      'Խումբը փոփոխվել է։ Ստուգիր մասնաբաժինները և կրկին փորձիր։';

  @override
  String get expenseSaveError => 'Հնարավոր չէ պահպանել ծախսը։';

  @override
  String get invoiceExpiredReceipt =>
      'Հաշիվը ժամկետանց է. միայն պատմական անդորրագիր։';

  @override
  String get invoiceAmountless => 'Հաշիվը առանց գումարի է. մուտքագրիր գումար։';

  @override
  String get invoiceBadChecksum => 'Lightning հաշվի ստուգիչ գումարն անվավեր է։';

  @override
  String get invoiceBadSignature =>
      'Lightning հաշվի ստորագրությունն անվավեր է։';

  @override
  String get invoiceMalformed => 'Lightning հաշիվն անվավեր է։';

  @override
  String get invoiceTestNetworkRejected =>
      'Փորձնական հաշիվը մերժված է հիմնական ցանցում։';

  @override
  String get invoiceDuplicateHash => 'Այս հաշիվն արդեն ծախսերի մեջ է։';

  @override
  String get satsStandardBanner => 'Sats ստանդարտ · T0';

  @override
  String get provisionalRatesNotice =>
      'T0 ժամանակավոր փոխարժեք. որոշ ծախսեր դեռ հաշվարկված չեն։';

  @override
  String get chooseRepaymentRequest => 'Ո՞ր հարցումը։';

  @override
  String get repaymentWithoutRequest => 'Առանց հարցման';

  @override
  String requestChoiceFrom(String name) {
    return 'Հարցնողը՝ $name';
  }

  @override
  String requestChoiceFor(String name) {
    return 'Հարցման հասցեատերը՝ $name';
  }

  @override
  String settlementRequestFrom(String creditor, String amount) {
    return 'Հարցնող՝ $creditor։ Քեզանից խնդրվող գումարը՝ $amount։';
  }

  @override
  String get allBalanced => 'Ամեն ինչ հավասարակշռված է';

  @override
  String get settlementDetailsBitcoin => 'Մանրամասներ / Bitcoin';

  @override
  String get recordingPayment => 'Պահպանվում է…';

  @override
  String get markAsPaid => 'Նշել որպես վճարված';

  @override
  String get repaymentRecorded => 'Մարումը գրանցված է';

  @override
  String get requestRecordedNoBalanceChange =>
      'Հարցումը գրանցված է · հաշվեկշիռները չեն փոխվել։';

  @override
  String settlementReminder(String debtor, String creditor, String amount) {
    return 'Պարտապան՝ $debtor։ Պարտատեր՝ $creditor։ Bagatelle-ից դուրս վճարման գումարը՝ $amount։';
  }

  @override
  String get reminderCopied => 'Հիշեցումը պատճենված է։';

  @override
  String get settlementChangedError =>
      'Հաշվեհարարը փոխվել է կամ հնարավոր չէ գրանցել։';

  @override
  String get confirmReceiptAction => 'Հաստատել ստացումը';

  @override
  String get receiptConfirmed => 'Ստացումը հաստատված է';

  @override
  String get repaymentHistoryDetail => 'Մարման մանրամասներ';

  @override
  String get repaymentHistoryRecorded => 'Գրանցված';

  @override
  String get repaymentHistoryContested => 'Վիճարկված';

  @override
  String get repaymentHistoryDisputeWithProof =>
      'Մարումն այլևս չի հաշվառվում։ Մյուս կողմը կարող է հաստատել այն ապացույցով։';

  @override
  String get repaymentHistoryDisputeWithProofForViewer =>
      'Մարումն այլևս չի հաշվառվում։ Դու կարող ես հաստատել այն ապացույցով։';

  @override
  String get repaymentHistoryDisputeWithoutProof =>
      'Մարումն այլևս չի հաշվառվում։ Առանց ապացույցի նոր հայտարարություն է պետք։';

  @override
  String get repaymentWithdrawMine => 'Հետ կանչել իմ հայտարարությունը';

  @override
  String get repaymentWithdrawPrompt => 'Հե՞տ կանչել այս հայտարարությունը։';

  @override
  String get repaymentWithdrawConsequence =>
      'Այն կմնա պատմության մեջ, բայց այլևս չի հաշվառվի։';

  @override
  String get repaymentHistoryPaidBitcoin => 'Վճարված բիթքոյնով՝';

  @override
  String get repaymentHistoryReleasedFiat => 'Մարված պարտք՝';

  @override
  String repaymentHistoryReleasedSummary(
    String payer,
    String payee,
    String fiat,
    String bitcoin,
  ) {
    return 'Մարում՝ $payer → $payee։ Մարված պարտք՝ $fiat։ Վճարված բիթքոյնով՝ $bitcoin։';
  }

  @override
  String get settlementWithdrawn => 'Հետ կանչված';

  @override
  String get recreateWithProof => 'Հետ կանչիր, ապա ստեղծիր ապացույցով';

  @override
  String get loadingReference => 'Հղումը բեռնվում է…';

  @override
  String get localReferenceReadError => 'Հնարավոր չէ կարդալ տեղային հղումը։';

  @override
  String get contestAction => 'Վիճարկել';

  @override
  String get withdrawAction => 'Հետ կանչել';

  @override
  String get settlementRecorded => 'Հաշվեհարարը գրանցված է։';

  @override
  String get invalidAmount => 'Մուտքագրիր ճիշտ գումար։';

  @override
  String get confirmOverpayment => 'Հաստատիր գերավճարը պահպանելուց առաջ։';

  @override
  String get waitForValidRate => 'Սպասիր վավեր փոխարժեքի։';

  @override
  String get currentRateUnavailable => 'Ընթացիկ փոխարժեքը հասանելի չէ։';

  @override
  String get repaymentConversionOutOfRange =>
      'Սատոշիով փոխարկված գումարը գերազանցում է սահմանաչափը։';

  @override
  String get paymentHashUnverified => 'Վճարման հեշ. չստուգված հղում։';

  @override
  String get invalidLightningProof => 'Lightning ապացույցը անվավեր է։';

  @override
  String get onlySettlementParties =>
      'Միայն երկու կողմերը կարող են գրանցել այս հաշվեհարարը։';

  @override
  String get debtChangedConfirmOverpayment =>
      'Պարտքի գումարը փոխվել է։ Հաստատիր գերավճարը։';

  @override
  String get settlementSaveError => 'Հնարավոր չէ պահպանել հաշվեհարարը։';

  @override
  String get retryPrivateRepaymentReference => 'Կրկին փորձել';

  @override
  String get settlementSavedWithoutPrivateRef =>
      'Հաշվեհարարը գրանցված է առանց մասնավոր հղման։';

  @override
  String get lightningInputFormat =>
      'Մուտքագրիր հեշը կամ Lightning հաշիվը, ապա՝ նախապատկերը։';

  @override
  String get preimageHexError =>
      'Նախապատկերը պետք է պարունակի 64 տասնվեցական նիշ։';

  @override
  String get invalidLightningInvoice => 'Lightning հաշիվը անվավեր է։';

  @override
  String get preimageMismatch => 'Նախապատկերը չի համապատասխանում հաշվին։';

  @override
  String get invalidOnchainReference => 'On-chain հղումը անվավեր է։';

  @override
  String get verificationNoProof => 'Առանց ապացույցի';

  @override
  String get verificationUnverifiedRef => 'Չստուգված հղում';

  @override
  String get verificationPreimage => 'Նախապատկերը համապատասխանում է հաշվին';

  @override
  String get verificationContested => 'Վճարումը վիճարկված է';

  @override
  String get preparingInvitation => 'Հրավերը պատրաստվում է…';

  @override
  String get inviteReadAccess =>
      'Հղումն ունեցող յուրաքանչյուր ոք կարող է կարդալ խմբի ծախսերը։';

  @override
  String get invitePreparationError => 'Հնարավոր չէ պատրաստել այս հրավերը։';

  @override
  String get invitePreparationRetry =>
      'Հնարավոր չէ պատրաստել հրավերը։ Կրկին փորձիր։';

  @override
  String get advanced => 'Ընդլայնված';

  @override
  String get groupLink => 'Խմբի հղում';

  @override
  String reservedGroupLink(String name) {
    return 'Ամրագրված հղում · $name';
  }

  @override
  String get shareGroupLink => 'Կիսվել խմբի հղումով';

  @override
  String get shareReservedLink => 'Կիսվել ամրագրված հղումով';

  @override
  String get invitationLinkCopied => 'Հրավերի հղումը պատճենված է։';

  @override
  String get shareTextSummary => 'Կիսվել տեքստային ամփոփմամբ';

  @override
  String get summaryCopied => 'Ամփոփումը պատճենված է պատճենատախտակում։';

  @override
  String groupSummaryTotal(String amount) {
    return 'Խմբի ընդհանուրը՝ $amount';
  }

  @override
  String summaryPendingT0Expenses(int count) {
    return '$count ծախս սպասում է T0 վերջնական փոխարժեքին։';
  }

  @override
  String get balancesHeading => 'Հաշվեկշիռներ՝';

  @override
  String get repaymentsHeading => 'Մարումներ՝';

  @override
  String get noRepaymentsPlanned => 'Մարումներ նախատեսված չեն։';

  @override
  String summaryMemberBalance(String name, String amount) {
    return '$name՝ $amount';
  }

  @override
  String summaryRepayment(String debtor, String creditor, String amount) {
    return '$debtor → $creditor՝ $amount';
  }

  @override
  String get settingsDisplay => 'Ցուցադրում';

  @override
  String get settingsAppearance => 'Արտաքին տեսք';

  @override
  String get settingsGroupAndData => 'Խումբ և տվյալներ';

  @override
  String get settingsSharing => 'Համօգտագործում';

  @override
  String get settingsStorage => 'Պահեստ';

  @override
  String get settingsTechnical => 'Տեխնիկական ընտրանքներ';

  @override
  String get satsExplanation => 'Սաթերը բիթքոյնի փոքր միավորներ են։';

  @override
  String get dismissSatsExplanation => 'Թաքցնել սաթերի բացատրությունը';

  @override
  String get settings => 'Կարգավորումներ';

  @override
  String get enableBauhausPaper => 'Միացնել Bauhaus Paper';

  @override
  String get enableOled => 'Միացնել OLED';

  @override
  String get bitcoinUnit => 'Bitcoin միավոր';

  @override
  String bitcoinUnitValue(String unit) {
    return 'Bitcoin միավոր՝ $unit';
  }

  @override
  String get participantsAddRename => 'Մասնակիցներ (ավելացնել / վերանվանել)';

  @override
  String get timeTravelShort => 'Եթե պահված լիներ BTC-ով';

  @override
  String get timeTravelQuestion => 'Ի՞նչ, եթե պահված լիներ bitcoin-ով';

  @override
  String get advancedRelaysKeys => 'Ընդլայնված՝ Ռելեներ և բանալիներ';

  @override
  String get synchronize => 'Համաժամացնել';

  @override
  String get groupShareUnsharedDevice =>
      'Պահվել է այս սարքում, դեռ չի տարածվել';

  @override
  String get groupShareUnshared => 'Պահված է այս հեռախոսում, դեռ չի կիսվել';

  @override
  String get groupShareNoPending => 'Սպասող գրառումներ չկան';

  @override
  String get groupShareTemporary => 'Ժամանակավոր աշխատաշրջան։';

  @override
  String get groupShareUnknown => 'Կիսման կարգավիճակն անհայտ է։';

  @override
  String get noRelaysConfigured => 'Ռելեներ կարգավորված չեն։';

  @override
  String syncStatus(String status) {
    return 'Համաժամացում՝ $status։';
  }

  @override
  String get syncAccepted => 'հրապարակումն ընդունված է';

  @override
  String get syncDeferred => 'հրապարակումը հետաձգված է';

  @override
  String get syncRejected => 'ոչ մի ռելե չընդունեց հրապարակումը';

  @override
  String get syncUpToDate => 'թարմացված է';

  @override
  String get exportBackup => 'Արտահանել .bagatelle';

  @override
  String get backupExported => '.bagatelle պահուստային պատճենը արտահանված է։';

  @override
  String get backupHandedOff =>
      'Պահուստային պատճենը փոխանցվել է․ համոզվիր, որ ֆայլը պահվել է սարքում։';

  @override
  String get importBackup => 'Ներմուծել .bagatelle';

  @override
  String get backupMerged => 'Պահուստային պատճենը միավորված է։';

  @override
  String renameParticipant(String name) {
    return 'Վերանվանել մասնակցին՝ $name';
  }

  @override
  String get renameParticipantTitle => 'Վերանվանել մասնակցին';

  @override
  String get participantRenamed => 'Մասնակիցը վերանվանված է։';

  @override
  String get participantAdded => 'Մասնակիցը ավելացված է։';

  @override
  String get relaysAndKeys => 'Ռելեներ և բանալիներ';

  @override
  String get nostrRelays => 'Nostr ռելեներ';

  @override
  String get mySeatPublicKey => 'Իմ տեղի հանրային բանալին';

  @override
  String get authorizeSeat => 'Թույլատրել տեղ';

  @override
  String get publicKeyCopied => 'Հանրային բանալին պատճենված է։';

  @override
  String get memberIdPublicKeyLabel => 'm0… նույնացուցիչ և հանրային բանալի';

  @override
  String get authorizeAction => 'Թույլատրել';

  @override
  String get seatAuthorized => 'Տեղը թույլատրված է։';

  @override
  String get relaysSaved => 'Ռելեները պահպանված են։';

  @override
  String get relayValidationError =>
      'Մուտքագրիր մինչև ութ վավեր wss:// ռելե հասցե։';

  @override
  String get relaySaveError => 'Հնարավոր չէ պահպանել ռելեները։';

  @override
  String get relayAddressesLabel => 'wss:// հասցեներ՝ ստորակետերով բաժանված';

  @override
  String get saveRelays => 'Պահպանել ռելեները';

  @override
  String get closeOtherTabError =>
      'Փակիր Bagatelle-ի մյուս ներդիրը, ապա կրկին փորձիր։';

  @override
  String get tabActivationError =>
      'Հնարավոր չէ ակտիվացնել այս ներդիրը։ Կրկին փորձիր։';

  @override
  String get openWorkspaceError => 'Հնարավոր չէ բացել Bagatelle տարածքը։';

  @override
  String get preparingLisbonDemo => 'Լիսաբոնի ցուցադրությունը պատրաստվում է…';

  @override
  String get openingApp => 'Bagatelle-ը բացվում է…';

  @override
  String get continueTemporary => 'Շարունակել ժամանակավոր սեսիայով';

  @override
  String get language => 'Լեզու';

  @override
  String get languageSystem => 'Համակարգ';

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
  String get euros => 'Եվրո';

  @override
  String get bitcoin => 'Բիթքոյն';

  @override
  String get showFiatExpenses => 'Դիտել եվրոյով ծախսերը';

  @override
  String get showFiatBalances => 'Դիտել եվրոյով մնացորդները';

  @override
  String showCurrencyExpenses(String currency) {
    return 'Դիտել ծախսերը՝ $currency';
  }

  @override
  String showCurrencyBalances(String currency) {
    return 'Դիտել մնացորդները՝ $currency';
  }

  @override
  String get showBitcoinExpenses => 'Դիտել բիթքոյնով ծախսերը';

  @override
  String get showBitcoinBalances => 'Դիտել բիթքոյնով մնացորդները';

  @override
  String get openBitcoinBalances => 'Դիտել բիթքոյնով մնացորդները';

  @override
  String get bitcoinRepayments => 'Մարումներ բիթքոյնով';

  @override
  String get bitcoinOnlyRepayments =>
      'Այս խմբում պարտքերը մարվում են բիթքոյնով։';

  @override
  String get rateUnavailable => 'Բիթքոյնի փոխարժեքը հասանելի չէ';

  @override
  String get balanceWaitingForRate => 'Մնացորդը սպասում է փոխարժեքին';

  @override
  String get pendingRateExplanation =>
      'Սպասող ծախսերը կհաշվարկվեն դրանց փոխարժեքը հաստատվելուց հետո։';

  @override
  String get provisionalRate => 'Նախնական փոխարժեք';

  @override
  String get atBalance => 'Հաշիվը փակված է';

  @override
  String get shortGroup => 'Խումբ';

  @override
  String get shortShare => 'Քո բաժինը';

  @override
  String get youMember => 'Դու';

  @override
  String get paidByYou => 'Վճարել ես դու';

  @override
  String get expenseAddedByYou => 'Ավելացրել ես դու';

  @override
  String expenseAddedBy(String member) {
    return 'Ավելացրել է $member';
  }

  @override
  String get receivedByYou => 'Ստացել ես դու';

  @override
  String get editedByYou => 'Փոփոխել ես դու';

  @override
  String get searchAndFilter => 'Որոնել և զտել';

  @override
  String get expenseDetail => 'Ծախսի մանրամասներ';

  @override
  String get moreOptions => 'Այլ ընտրանքներ';

  @override
  String get repayments => 'Մարումներ';

  @override
  String oweToMember(String name) {
    return 'Քո պարտքը · պարտատեր՝ $name';
  }

  @override
  String memberOwesYou(String name) {
    return '$name պարտք ունի քեզ';
  }

  @override
  String showSettlementHistory(int count) {
    return 'Դիտել պատմությունը ($count)';
  }

  @override
  String hideSettlementHistory(int count) {
    return 'Թաքցնել պատմությունը ($count)';
  }

  @override
  String get recordingBalancePreview => 'Նախադիտում · մարումը գրանցվում է';

  @override
  String expenseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ծախս',
      one: '$count ծախս',
    );
    return '$_temp0';
  }

  @override
  String otherSettlements(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count մարում ընկերների միջև',
      one: '$count մարում ընկերների միջև',
    );
    return '$_temp0';
  }

  @override
  String get entryFinish => 'Ավարտել';

  @override
  String get entryAmount => 'Մուտքագրել գումարը';

  @override
  String get entryTitle => 'Ծախսի վերնագիր';

  @override
  String entryForCount(int count) {
    return '$count հոգու համար';
  }

  @override
  String get expenseAdded => 'Ծախսն ավելացվել է';

  @override
  String get entryCategory => 'Կատեգորիա';

  @override
  String get refundedShare => 'Վերադարձված բաժին';

  @override
  String debtBetween(String debtor, String creditor, String amount) {
    return 'Պարտապան՝ $debtor։ Պարտատեր՝ $creditor։ Պարտք՝ $amount։';
  }

  @override
  String repaymentBetween(String payer, String payee, String amount) {
    return 'Վճարող՝ $payer։ Ստացող՝ $payee։ Վճարում՝ $amount։';
  }

  @override
  String get entryFinishLong => 'Ավարտել մուտքագրումը';

  @override
  String entryPerPerson(String amount) {
    return '$amount՝ մեկ հոգու համար';
  }

  @override
  String get splitEqualShort => 'Հավասար';

  @override
  String get splitPartsShort => 'Մասեր';

  @override
  String get splitParticipants => 'Մասնակիցներ';

  @override
  String get splitQuote => 'Բաժին';

  @override
  String get splitAmountEntered => 'Մուտքագրված գումար';

  @override
  String get splitPercentColumn => 'Տոկոս';

  @override
  String splitAmountFor(String name) {
    return 'Գումար՝ $name';
  }

  @override
  String splitSelectionCount(int selected, int total) {
    return '$selected՝ $total հոգուց';
  }

  @override
  String get splitComplete => 'Ամբողջը բաշխված է';

  @override
  String get splitRemainder => 'Մնացորդ';

  @override
  String get splitExcess => 'Ավելցուկ';

  @override
  String get splitDistributeRemainder => 'Բաշխել մնացորդը';

  @override
  String get splitFixedExceedsTotal =>
      'Ֆիքսված մասնաբաժինները գերազանցում են ծախսի գումարը։';

  @override
  String get splitExactRequired =>
      'Գումարների հանրագումարը պետք է հավասար լինի ծախսին։';

  @override
  String get splitPercentRequired =>
      'Յուրաքանչյուր մասնակցի համար մուտքագրիր դրական տոկոս։ Ընդհանուր գումարը պետք է լինի 100 %։';

  @override
  String get pendingRepaymentUnposted => 'Դեռ հաշվառված չէ';

  @override
  String get pendingRepaymentUndo => 'Չեղարկել գրանցումը';

  @override
  String get pendingRepaymentFinishFirst =>
      'Նախ ստուգիր կամ չեղարկիր նախորդ մարումը։';

  @override
  String get finishExpenseBeforeGroupSwitch =>
      'Ավարտիր կամ փակիր ծախսը՝ խումբը փոխելուց առաջ։';

  @override
  String get pendingRepaymentChecking => 'Մատյանը ստուգվում է…';

  @override
  String get pendingRepaymentUncertain => 'Գրառումը չի հաստատվել։';

  @override
  String get pendingRepaymentCheckAgain => 'Կրկին ստուգել';

  @override
  String get pendingRepaymentReview => 'Ստուգել մարումը';

  @override
  String get pendingRepaymentWriting => 'Մարումը գրանցվում է…';

  @override
  String get repaymentTitle => 'Պարտքի մարում';

  @override
  String repaymentPaidTo(String amount, String name) {
    return 'Ես վճարեցի $amount · ստացող՝ $name';
  }

  @override
  String repaymentReceivedFrom(String amount, String name) {
    return 'Ես ստացա $amount · վճարող՝ $name';
  }

  @override
  String get repaymentAmountPaid => 'Վճարված գումար';

  @override
  String get repaymentAmountReceived => 'Ստացված գումար';

  @override
  String repaymentCurrentDebt(String amount) {
    return 'Ընթացիկ պարտք՝ $amount';
  }

  @override
  String get repaymentNoMoneySent =>
      'Bagatelle-ը գրանցում է մարումը, բայց գումար չի ուղարկում։';

  @override
  String repaymentRemainingBeforeRecalculation(String amount) {
    return 'Մինչ խմբի պարտքերի վերահաշվարկը մնում է $amount։';
  }

  @override
  String repaymentExcessBeforeRecalculation(String amount) {
    return 'Մարումը գերազանցող գումարը՝ $amount (մինչև խմբի պարտքերի վերահաշվարկը)։';
  }

  @override
  String repaymentConfirmExcess(String amount) {
    return 'Հաստատել $amount ավել վճարումը';
  }

  @override
  String repaymentConfirmChangedDebt(String amount) {
    return 'Հաստատել թարմացված $amount պարտքը';
  }

  @override
  String get repaymentConfirmExcessFirst =>
      'Շարունակելու համար հաստատիր ավել վճարումը։';

  @override
  String get previousProofLightning => 'Lightning ապացույց';

  @override
  String get previousProofSharedReference => 'Համօգտագործված բիթքոյնի հղում';

  @override
  String get previousProofExternal => 'Արտաքին անդորրագիր';

  @override
  String get previousProofPrivateReference => 'Մասնավոր բիթքոյնի հղում';

  @override
  String get previousProofChoose => 'Ընտրիր՝ ինչ անել նախորդ ապացույցի հետ։';

  @override
  String get previousProofEnterReplacement => 'Մուտքագրիր նոր վավեր ապացույց։';

  @override
  String previousProofType(String type) {
    return 'Նախորդ ապացույցը՝ $type';
  }

  @override
  String previousProofKept(String type) {
    return 'Պահված ապացույցը՝ $type';
  }

  @override
  String get previousProofWillReplace => 'Նոր ապացույցը կփոխարինի նախորդին։';

  @override
  String get previousProofWillRemove => 'Ապացույց չի կցվի։';

  @override
  String get previousProofPaymentChanged =>
      'Գումարը կամ վճարման եղանակը փոխվել է։ Ստուգիր ապացույցը։';

  @override
  String get previousProofKeep => 'Պահել';

  @override
  String get previousProofReplace => 'Փոխարինել';

  @override
  String get previousProofRemove => 'Հեռացնել';

  @override
  String get previousProofNew => 'Նոր ապացույց';

  @override
  String get repaymentEvidence => 'Վճարման ապացույց';

  @override
  String get repaymentRecordAction => 'Գրանցել մարումը';

  @override
  String get repaymentNoLinkedRequest => 'Կապակցված հարցում չկա։';

  @override
  String get repaymentNewDeclaration => 'Նոր հայտարարություն';

  @override
  String repaymentRequestDebt(String amount, String name) {
    return 'Պահանջել $amount · պարտապան՝ $name';
  }

  @override
  String get repaymentRequestWaitForBalance =>
      'Այս գումարը խնդրելուց առաջ սպասիր, մինչև մարումը գրանցվի կամ չեղարկվի։';

  @override
  String get repaymentRequestBlocked =>
      'Այս պարտքի մարումը դեռ չի հաշվառվել։ Հարցումից առաջ գրանցիր կամ չեղարկիր այն։';

  @override
  String get repaymentRequestAmount => 'Պահանջվող գումար';

  @override
  String repaymentRequestHeading(String amount, String name) {
    return '$amount գումարի հարցում · պարտապան՝ $name';
  }

  @override
  String repaymentReminderText(String amount, String name, String group) {
    return '$name, ինձ պարտք ես $amount ($group)։';
  }

  @override
  String get repaymentCopyReminder => 'Պատճենել հիշեցումը';

  @override
  String get repaymentShareReminder => 'Կիսվել հիշեցմամբ';

  @override
  String get repaymentBackToRecord => 'Գրանցել ստացված վճարումը';

  @override
  String get repaymentReminderNotice =>
      'Հիշեցումը չի գրանցում կամ ուղարկում վճարում։';

  @override
  String get repaymentViewRequest => 'Դիտել հարցումը';

  @override
  String get repaymentReminderUnavailable =>
      'Հիշեցումը պետք է համապատասխանի ընթացիկ պարտքին։';

  @override
  String pendingRepaymentPaidTo(String amount, String name) {
    return '$amount վճարված · ստացող՝ $name';
  }

  @override
  String pendingRepaymentReceivedFrom(String amount, String name) {
    return '$amount ստացված · վճարող՝ $name';
  }

  @override
  String get pendingRepaymentMaximum => 'առավ. 8 վ';

  @override
  String pendingRepaymentGroup(String group) {
    return 'Խումբ՝ $group';
  }

  @override
  String get pendingRepaymentWaiting => 'Սպասման մեջ';

  @override
  String get tricountImport => 'Ներմուծել Tricount';

  @override
  String get tricountWeb =>
      'Tricount-ի ներմուծումը հասանելի է բջջային հավելվածում, ոչ թե դիտարկիչում։';

  @override
  String get tricountPersistent =>
      'Ներմուծման համար անհրաժեշտ է մշտական պահոց։';

  @override
  String get tricountLink => 'Tricount-ի համօգտագործման հղում';

  @override
  String get tricountInvalid =>
      'Հղումը չի ճանաչվել։ Տեղադրիր Tricount-ի համօգտագործման հղումը։';

  @override
  String get tricountPrivacy => 'Հղումը բացելուց առաջ';

  @override
  String get tricountPrivacyBody =>
      'Tricount-ը կտեսնի հղումը և քո IP հասցեն։ Bagatelle-ը Tricount-ին չի ուղարկում ո՛չ Bagatelle-ում քո ինքնության, ո՛չ էլ նոր խմբի տվյալները և չի պահպանում հղումը։';

  @override
  String get tricountCopyOnly =>
      'Մեկանգամյա պատճեն նոր խմբում։ Բնօրինակը չի փոխվում, նոր գրառումները չեն փոխանցվում։ Լուսանկարներն ու կցորդները չեն պատճենվում։';

  @override
  String get tricountRead => 'Կարդալ Tricount-ը';

  @override
  String get tricountFetching => 'Կարդացվում է Tricount-ը…';

  @override
  String get tricountOffline => 'Ինտերնետ կապ չկա';

  @override
  String get tricountTimeout => 'Tricount-ի պատասխանը ուշանում է';

  @override
  String get tricountRefused => 'Հղումը մերժվել է կամ չի գտնվել';

  @override
  String get tricountAppVersionRefused =>
      'Tricount-ն այլևս չի ընդունում ներմուծման այս տարբերակը։ Թարմացրու Bagatelle-ը։';

  @override
  String get tricountCurrency => 'Արժույթը չի աջակցվում';

  @override
  String get tricountUnreadable => 'Tricount-ի ձևաչափն անընթեռնելի է';

  @override
  String get tricountChangeLink => 'Փոխել հղումը';

  @override
  String get tricountRetry => 'Կրկին փորձել';

  @override
  String get tricountCancel => 'Չեղարկել';

  @override
  String get tricountClose => 'Փակել';

  @override
  String get tricountPreview => 'Ներմուծման նախադիտում';

  @override
  String get tricountOnePerson =>
      'Մեկ հոգի պետք է ներմուծի Tricount-ը, ապա հրավիրի մյուսներին։';

  @override
  String get tricountRepaymentsIncluded =>
      'Արդեն կատարված մարումները հաշվի են առնվում։';

  @override
  String tricountIncomplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count տող չի ներմուծվի։',
      one: '$count տող չի ներմուծվի։',
    );
    return '$_temp0 Մնացորդները թերի են։';
  }

  @override
  String get tricountUnconfirmed => 'Մարման կամ եկամտի ձևաչափը չի աջակցվում։';

  @override
  String get tricountInactive => 'Ոչ ակտիվ տողը չի ներմուծվել։';

  @override
  String get tricountUnreadableRow => 'Անընթեռնելի տողը չի ներմուծվել։';

  @override
  String get tricountLimits =>
      'Այս Tricount-ը գերազանցում է Bagatelle-ի ներմուծման սահմանները։';

  @override
  String get tricountEmpty =>
      'Պատճենելու ծախսեր չկան։ Կարող ես ստեղծել խումբը իր անդամներով։';

  @override
  String get tricountChoose => 'Ընտրել, թե ով եմ ես';

  @override
  String get tricountCreate => 'Ստեղծել նոր խումբ';

  @override
  String get tricountCreating => 'Ստեղծվում է խումբը…';

  @override
  String get tricountCanCancel => 'Դեռ կարող ես չեղարկել նախապատրաստումը։';

  @override
  String get tricountCommitting =>
      'Խումբը պահվում է։ Չեղարկել այլևս հնարավոր չէ։';

  @override
  String get tricountUnknown =>
      'Չհաջողվեց հաստատել խմբի ստեղծումը։ Կրկին փորձելուց առաջ ստուգիր խմբերդ։';

  @override
  String get tricountFailed => 'Խումբը չի ստեղծվել։';

  @override
  String get tricountDone => 'Խումբը ներմուծված է';

  @override
  String get tricountAuthored =>
      'Ներմուծված ծախսերը նշված են որպես քո կողմից ավելացված։';

  @override
  String get tricountOriginal => 'Նախկին Tricount-ը մնում է առցանց։';

  @override
  String tricountSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count տող բաց է թողնվել։',
      one: '$count տող բաց է թողնվել։',
    );
    return '$_temp0 Մնացորդները թերի են։';
  }

  @override
  String get tricountLabels =>
      'Որոշ պիտակներ կամ անուններ փոփոխվել են․ գումարները չեն փոխվել։';

  @override
  String get tricountOpen => 'Բացել խումբը';

  @override
  String get tricountUnofficial =>
      'Մուտքը ոչ պաշտոնական է և կարող է դադարել գործել։';

  @override
  String get tricountPartialBalances => 'Թերի մնացորդներ';

  @override
  String get tricountBalances => 'Մնացորդները ներմուծումից հետո';

  @override
  String get tricountCompare =>
      'Համեմատիր այս գումարները Tricount-ի վերջնական մնացորդների հետ։';

  @override
  String get tricountZero => 'Բոլոր մնացորդները զրո են։';

  @override
  String get tricountHomonyms =>
      'Նույն անունով մարդիկ նոր խմբում տարբեր անուններ կունենան։';

  @override
  String get tricountNoGroup => 'Ոչ մի խումբ կամ ծախս չի պահպանվել։';

  @override
  String get tricountInvite => 'Հրավիրել անդամներին';

  @override
  String tricountSourceRow(int index) {
    return 'Տող $index';
  }

  @override
  String tricountToCopy(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members անդամ',
      one: '$members անդամ',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows տող՝ պատճենելու',
      one: '$rows տող՝ պատճենելու',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String tricountCopied(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members անդամ',
      one: '$members անդամ',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows տող պատճենվել է',
      one: '$rows տող պատճենվել է',
    );
    return '$_temp0 · $_temp1';
  }
}
