// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Ukrainian (`uk`).
class BagatelleLocalizationsUk extends BagatelleLocalizations {
  BagatelleLocalizationsUk([String locale = 'uk']) : super(locale);

  @override
  String get appTitle => 'Bagatelle';

  @override
  String get welcomeTagline =>
      'Ділися витратами на подорож без облікового запису.';

  @override
  String get createGroupButton => '+ Створити групу';

  @override
  String get waitingInvitation => 'Запрошення очікує відкриття.';

  @override
  String get openingInvitation => 'Відкриваємо запрошення…';

  @override
  String get retainedInvitation => 'Запрошення відкриється після цієї дії.';

  @override
  String get degradedGroup => 'Лише читання — сховище недоступне';

  @override
  String get backupExportHint =>
      'Збережи посилання-запрошення окремо. Самого файлу недостатньо для відновлення групи.';

  @override
  String get backupImportHint =>
      'Спочатку відкрий групу за посиланням-запрошенням. Копія не відновлює твій підпис.';

  @override
  String repaymentRateChanged(String newSats, String oldSats) {
    return 'Курс змінився: $newSats сатоші замість $oldSats. Перевір нову суму перед підтвердженням.';
  }

  @override
  String repaymentApproveNewSats(String amount) {
    return 'Підтвердити $amount сатоші';
  }

  @override
  String get joinWithInvitation => 'Приєднатися за запрошенням';

  @override
  String get discoverLisbonDemo => 'Переглянути подорож до Лісабона';

  @override
  String get allMyGroups => 'Усі мої групи';

  @override
  String get newGroupButton => '+ Нова група';

  @override
  String get inviteFriends => 'Запросити друзів';

  @override
  String get exitDemo => '← Вийти з демо';

  @override
  String get joinWithoutAccount => 'Приєднатися без облікового запису';

  @override
  String get invitationInputLabel => 'Посилання або фрагмент запрошення';

  @override
  String get joinAction => 'Приєднатися';

  @override
  String get invitationEmptyError =>
      'Вставте посилання-запрошення #bagatelle=…, щоб продовжити.';

  @override
  String get invalidInvitation =>
      'Запрошення недійсне або несумісне з цим простором.';

  @override
  String get whoAreYou => 'Хто ти?';

  @override
  String get identityConfirmed => 'Особу підтверджено.';

  @override
  String get addExpenseButton => '+ Додати витрату';

  @override
  String get seatUnavailable => 'Це місце вже недоступне. Вибери інше.';

  @override
  String get addMyNameTitle => 'Додати моє ім’я';

  @override
  String get addMyNameButton => '+ Додати моє ім’я';

  @override
  String get yourFirstName => 'Твоє ім’я';

  @override
  String get continueAction => 'Продовжити';

  @override
  String get joinRequestAuthorized => 'Місце підтверджено';

  @override
  String get joinRequestClaim => 'Зайняти місце';

  @override
  String get joinRequestReady => 'Запит готовий до надсилання';

  @override
  String get joinRequestWaiting => 'Очікування дозволу';

  @override
  String joinRequestPrepared(String name) {
    return '$name, твій запит готовий.';
  }

  @override
  String joinRequestNeedsCreator(String name) {
    return '$name, тобі потрібен дозвіл від того, хто створив групу.';
  }

  @override
  String get joinRequestReceiptUnknown => 'Отримання запиту не підтверджено.';

  @override
  String get joinRequestReadOnly =>
      'Ти можеш читати групу, але ще не можеш писати.';

  @override
  String get joinRequestCopy => 'Копіювати запит';

  @override
  String get joinRequestCopied => 'Запит скопійовано.';

  @override
  String get joinRequestSend => 'Надіслати запит';

  @override
  String get joinRequestResend => 'Надіслати знову';

  @override
  String get namedSlotRequestCopied =>
      'Запит скопійовано. Надішли його тому, хто створив групу, щоб отримати дозвіл зайняти місце.';

  @override
  String get pasteAction => 'Вставити';

  @override
  String get enterValueError => 'Введи значення.';

  @override
  String get joinGroupTitle => 'Приєднатися до групи';

  @override
  String groupParticipantCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count учасника',
      many: '$count учасників',
      few: '$count учасники',
      one: '$count учасник',
    );
    return '$_temp0';
  }

  @override
  String get groupStartCurrency => 'Початкова валюта';

  @override
  String get groupParticipantsSection => 'Учасники';

  @override
  String get groupAdvancedOptions => 'Додаткові параметри';

  @override
  String get groupAccountingSection => 'Облік групи';

  @override
  String groupKeepFiatAndBitcoin(String currency) {
    return 'Окремий облік $currency і біткоїна';
  }

  @override
  String get groupFiatPolicyExplanation =>
      'Борги зберігають свою валюту, а витрати в біткоїнах обліковуються окремо.';

  @override
  String get groupParticipantPlaceholder => 'Наприклад, Жуль';

  @override
  String get groupAllInBitcoin => 'Усе в біткоїнах';

  @override
  String get newGroupTitle => 'Нова група';

  @override
  String get groupNameRequired => 'Дай групі назву.';

  @override
  String get ownFirstNameRequired => 'Вкажи принаймні своє ім’я.';

  @override
  String get createGroupError => 'Не вдалося створити групу. Перевір поля.';

  @override
  String get groupNameLabel => 'Назва групи';

  @override
  String get groupNameExample => 'Наприклад: Вихідні в Ліоні';

  @override
  String get currencyLabel => 'Валюта:';

  @override
  String get participantsLabel => 'Учасники';

  @override
  String removeParticipant(String name) {
    return 'Вилучити учасника: $name';
  }

  @override
  String get addParticipantTooltip => 'Додати учасника';

  @override
  String accountingPolicyLabel(String policy) {
    return 'Облік: $policy';
  }

  @override
  String get fiatPreservedDefault => 'Фіат збережено (типово)';

  @override
  String get satsStandardAtT0 => 'Стандарт у sats на T0';

  @override
  String get fiatPreserved => 'Фіат збережено';

  @override
  String get creatingGroup => 'Створення…';

  @override
  String get createGroupSubmit => 'Створити групу';

  @override
  String get addParticipantLabel => 'Додати учасника';

  @override
  String get addParticipantButton => '+ Додати учасника';

  @override
  String get backupFileName => 'група.bagatelle';

  @override
  String get lisbonTripTitle => 'Подорож до Лісабона';

  @override
  String get insecureBrowserNotice =>
      'Небезпечний HTTP-перегляд: використовуй HTTPS-посилання (або APK) для збереження даних, експорту .bagatelle та синхронізації.';

  @override
  String get readOnlyNotice =>
      'Вкладка лише для читання (відкрито іншу вкладку Bagatelle)';

  @override
  String get temporarySessionNotice =>
      'Тимчасовий сеанс: після закриття дані не збережуться.';

  @override
  String get activateTab => 'Активувати цю вкладку';

  @override
  String get lostClaimNotice => 'Місце вже зайняте — вибери або попроси місце';

  @override
  String get loading => 'Завантаження…';

  @override
  String get readOnlyAddExpense =>
      'Вкладка лише для читання (відкрито іншу вкладку Bagatelle). Активуй цю вкладку, щоб додати витрату.';

  @override
  String get actionFailed =>
      'Не вдалося виконати дію. Перевір дані або повтори спробу.';

  @override
  String get expenseDeleted => 'Витрату видалено.';

  @override
  String get undoAction => 'Скасувати';

  @override
  String get pasteManually => 'Вставити вручну';

  @override
  String get useAction => 'Використати';

  @override
  String get expensesTab => 'Витрати';

  @override
  String get balancesTab => 'Баланси';

  @override
  String get owedToYou => 'Тобі винні';

  @override
  String get youOwe => 'Твій борг';

  @override
  String get yourBalance => 'Твій баланс';

  @override
  String get alsoOwedToYou => 'Тобі також винні';

  @override
  String get youAlsoOwe => 'Твій додатковий борг';

  @override
  String pendingSettlementRequests(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count запити на перевірку',
      many: '$count запитів на перевірку',
      few: '$count запити на перевірку',
      one: '$count запит на перевірку',
    );
    return '$_temp0';
  }

  @override
  String get noResults => 'Немає результатів';

  @override
  String get noExpenses => 'Немає витрат';

  @override
  String get firstExpenseButton => '+ Перша витрата';

  @override
  String get today => 'Сьогодні';

  @override
  String get yesterday => 'Учора';

  @override
  String get redactedLabel => '[Назву видалено]';

  @override
  String get settlement => 'Розрахунок';

  @override
  String get advance => 'Аванс';

  @override
  String get refund => 'Повернення';

  @override
  String get expense => 'Витрата';

  @override
  String get yourTripShare => 'Твоя частка подорожі';

  @override
  String get myShare => 'Моя частка';

  @override
  String get youAdvanced => 'Твій аванс';

  @override
  String get groupTotal => 'Усього по групі';

  @override
  String get firstNameLabel => 'Ім’я';

  @override
  String get addAction => 'Додати';

  @override
  String get bolt11InvoiceLabel => 'Рахунок Lightning';

  @override
  String expensePayerAmount(String payer, String amount) {
    return '$payer · $amount';
  }

  @override
  String expenseDate(String date) {
    return 'Дата: $date';
  }

  @override
  String expenseCategory(String category) {
    return 'Категорія: $category';
  }

  @override
  String expenseEditedBy(String name) {
    return 'Змінив(ла): $name';
  }

  @override
  String get splitLabel => 'Розподіл';

  @override
  String get editAction => 'Редагувати';

  @override
  String get duplicateAction => 'Дублювати';

  @override
  String get copyMempoolLink => 'Скопіювати посилання mempool.space';

  @override
  String get deleteAction => 'Видалити';

  @override
  String get redactLabelAction => 'Видалити назву';

  @override
  String get redactReferenceAction => 'Видалити посилання';

  @override
  String get deleteExpenseTitle => 'Видалити цю витрату?';

  @override
  String get deleteExpenseConsequence =>
      'Ця дія вилучить витрату з балансів групи.';

  @override
  String get deleteExpenseAction => 'Видалити витрату';

  @override
  String get detailsRedacted => 'Дані видалено.';

  @override
  String get linkCopied => 'Посилання скопійовано.';

  @override
  String get saveAction => 'Зберегти';

  @override
  String get whoPaid => 'Хто заплатив?';

  @override
  String get whoReceived => 'Хто отримав?';

  @override
  String totalPercentage(String percentage) {
    return 'Усього: $percentage %';
  }

  @override
  String get rateFrozen => 'Курс на T0 зафіксовано';

  @override
  String get rateSearching => 'Пошук курсу на T0…';

  @override
  String get validateAmountSplit => 'Перевір суму та розподіл.';

  @override
  String get participantAddError => 'Не вдалося додати цього учасника.';

  @override
  String get staleExpenseEdit =>
      'Цю витрату було змінено. Закрий та знову відкрий її деталі.';

  @override
  String get groupChangedRetry =>
      'Група змінилася. Перевір частки та повтори спробу.';

  @override
  String get expenseSaveError => 'Не вдалося зберегти витрату.';

  @override
  String get invoiceExpiredReceipt =>
      'Рахунок прострочено: лише історична квитанція.';

  @override
  String get invoiceAmountless => 'У рахунку не вказано суму: введи суму.';

  @override
  String get invoiceBadChecksum =>
      'Недійсна контрольна сума рахунку Lightning.';

  @override
  String get invoiceBadSignature => 'Недійсний підпис рахунку Lightning.';

  @override
  String get invoiceMalformed => 'Недійсний рахунок Lightning.';

  @override
  String get invoiceTestNetworkRejected =>
      'Тестовий рахунок відхилено в основній мережі.';

  @override
  String get invoiceDuplicateHash => 'Цей рахунок уже є у витратах.';

  @override
  String get satsStandardBanner => 'Стандарт sats · T0';

  @override
  String get provisionalRatesNotice =>
      'Попередній курс на T0: деякі витрати ще не враховано.';

  @override
  String get chooseRepaymentRequest => 'Який запит?';

  @override
  String get repaymentWithoutRequest => 'Без запиту';

  @override
  String requestChoiceFrom(String name) {
    return 'Запит від учасника: $name';
  }

  @override
  String requestChoiceFor(String name) {
    return 'Запит учаснику: $name';
  }

  @override
  String settlementRequestFrom(String creditor, String amount) {
    return '$creditor просить у тебе $amount.';
  }

  @override
  String get allBalanced => 'Усе збалансовано';

  @override
  String get settlementDetailsBitcoin => 'Деталі / Bitcoin';

  @override
  String get recordingPayment => 'Збереження…';

  @override
  String get markAsPaid => 'Позначити як сплачене';

  @override
  String get repaymentRecorded => 'Запис про погашення збережено';

  @override
  String get requestRecordedNoBalanceChange =>
      'Запит записано · баланси не змінилися.';

  @override
  String settlementReminder(String debtor, String creditor, String amount) {
    return 'Боржник: $debtor. Кредитор: $creditor. До сплати поза Bagatelle: $amount.';
  }

  @override
  String get reminderCopied => 'Нагадування скопійовано.';

  @override
  String get settlementChangedError =>
      'Розрахунок змінився або не може бути записаний.';

  @override
  String get confirmReceiptAction => 'Підтвердити отримання';

  @override
  String get receiptConfirmed => 'Отримання платежу підтверджено';

  @override
  String get repaymentHistoryDetail => 'Подробиці погашення';

  @override
  String get repaymentHistoryRecorded => 'Записано';

  @override
  String get repaymentHistoryContested => 'Оскаржено';

  @override
  String get repaymentHistoryDisputeWithProof =>
      'Платіж більше не враховується. Інша сторона може підтвердити його за доказом.';

  @override
  String get repaymentHistoryDisputeWithProofForViewer =>
      'Платіж більше не враховується. Ти можеш підтвердити його за доказом.';

  @override
  String get repaymentHistoryDisputeWithoutProof =>
      'Платіж більше не враховується. Без доказу потрібен новий запис.';

  @override
  String get repaymentWithdrawMine => 'Відкликати мій запис';

  @override
  String get repaymentWithdrawPrompt => 'Відкликати цей запис?';

  @override
  String get repaymentWithdrawConsequence =>
      'Він залишиться в історії, але більше не враховуватиметься.';

  @override
  String get repaymentHistoryPaidBitcoin => 'Сплачено в біткоїнах:';

  @override
  String get repaymentHistoryReleasedFiat => 'Погашено боргу:';

  @override
  String repaymentHistoryReleasedSummary(
    String payer,
    String payee,
    String fiat,
    String bitcoin,
  ) {
    return 'Погашення боргу. Платник: $payer. Отримувач: $payee. Погашено: $fiat. Сплачено в біткоїнах: $bitcoin.';
  }

  @override
  String get settlementWithdrawn => 'Розрахунок відкликано';

  @override
  String get recreateWithProof => 'Відклич і створи з доказом';

  @override
  String get loadingReference => 'Завантаження посилання…';

  @override
  String get localReferenceReadError =>
      'Не вдалося прочитати локальне посилання.';

  @override
  String get contestAction => 'Оскаржити';

  @override
  String get withdrawAction => 'Відкликати';

  @override
  String get settlementRecorded => 'Запис про розрахунок збережено.';

  @override
  String get invalidAmount => 'Введи коректну суму.';

  @override
  String get confirmOverpayment => 'Підтвердь переплату перед збереженням.';

  @override
  String get waitForValidRate => 'Дочекайся актуального курсу.';

  @override
  String get currentRateUnavailable => 'Поточний курс недоступний.';

  @override
  String get repaymentConversionOutOfRange =>
      'Сума після перерахунку в сатоші перевищує ліміт.';

  @override
  String get paymentHashUnverified => 'Хеш платежу: посилання не перевірено.';

  @override
  String get invalidLightningProof => 'Недійсний доказ Lightning.';

  @override
  String get onlySettlementParties =>
      'Лише дві сторони можуть записати цей розрахунок.';

  @override
  String get debtChangedConfirmOverpayment =>
      'Сума боргу змінилася. Підтвердь переплату.';

  @override
  String get settlementSaveError => 'Не вдалося зберегти розрахунок.';

  @override
  String get retryPrivateRepaymentReference => 'Повторити';

  @override
  String get settlementSavedWithoutPrivateRef =>
      'Розрахунок записано без приватного посилання.';

  @override
  String get lightningInputFormat =>
      'Введи хеш або рахунок Lightning, потім прообраз.';

  @override
  String get preimageHexError =>
      'Прообраз має містити 64 шістнадцяткові символи.';

  @override
  String get invalidLightningInvoice => 'Недійсний рахунок Lightning.';

  @override
  String get preimageMismatch => 'Прообраз не відповідає рахунку.';

  @override
  String get invalidOnchainReference => 'Недійсне on-chain посилання.';

  @override
  String get verificationNoProof => 'Без доказу';

  @override
  String get verificationUnverifiedRef => 'Неперевірене посилання';

  @override
  String get verificationPreimage => 'Прообраз відповідає рахунку';

  @override
  String get verificationContested => 'Платіж оскаржено';

  @override
  String get preparingInvitation => 'Підготовка запрошення…';

  @override
  String get inviteReadAccess =>
      'Кожен, хто має посилання, може читати витрати групи.';

  @override
  String get invitePreparationError => 'Не вдалося підготувати це запрошення.';

  @override
  String get invitePreparationRetry =>
      'Не вдалося підготувати запрошення. Повтори спробу.';

  @override
  String get advanced => 'Додатково';

  @override
  String get groupLink => 'Посилання на групу';

  @override
  String reservedGroupLink(String name) {
    return 'Зарезервоване посилання · $name';
  }

  @override
  String get shareGroupLink => 'Поділитися посиланням на групу';

  @override
  String get shareReservedLink => 'Поділитися зарезервованим посиланням';

  @override
  String get invitationLinkCopied => 'Посилання-запрошення скопійовано.';

  @override
  String get shareTextSummary => 'Поділитися текстовим підсумком';

  @override
  String get summaryCopied => 'Підсумок скопійовано в буфер обміну';

  @override
  String groupSummaryTotal(String amount) {
    return 'Усього по групі: $amount';
  }

  @override
  String summaryPendingT0Expenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count витрати очікують остаточного курсу T0.',
      many: '$count витрат очікують остаточного курсу T0.',
      few: '$count витрати очікують остаточного курсу T0.',
      one: '$count витрата очікує остаточного курсу T0.',
    );
    return '$_temp0';
  }

  @override
  String get balancesHeading => 'Баланси:';

  @override
  String get repaymentsHeading => 'Погашення боргів:';

  @override
  String get noRepaymentsPlanned => 'Немає боргів до погашення.';

  @override
  String summaryMemberBalance(String name, String amount) {
    return '$name: $amount';
  }

  @override
  String summaryRepayment(String debtor, String creditor, String amount) {
    return '$debtor → $creditor: $amount';
  }

  @override
  String get settingsDisplay => 'Відображення';

  @override
  String get settingsAppearance => 'Вигляд';

  @override
  String get settingsGroupAndData => 'Група й дані';

  @override
  String get settingsSharing => 'Спільний доступ';

  @override
  String get settingsStorage => 'Сховище';

  @override
  String get settingsTechnical => 'Технічні параметри';

  @override
  String get satsExplanation => 'Сати — це малі одиниці біткоїна.';

  @override
  String get dismissSatsExplanation => 'Приховати пояснення про сати';

  @override
  String get settings => 'Налаштування';

  @override
  String get enableBauhausPaper => 'Увімкнути Bauhaus Paper';

  @override
  String get enableOled => 'Увімкнути OLED';

  @override
  String get bitcoinUnit => 'Одиниця Bitcoin';

  @override
  String bitcoinUnitValue(String unit) {
    return 'Одиниця Bitcoin: $unit';
  }

  @override
  String get participantsAddRename => 'Учасники (додати / перейменувати)';

  @override
  String get timeTravelShort => 'Якби зберігали в BTC';

  @override
  String get timeTravelQuestion => 'Що, якби зберігали в bitcoin?';

  @override
  String get advancedRelaysKeys => 'Додатково: Ретранслятори та ключі';

  @override
  String get synchronize => 'Синхронізувати';

  @override
  String get groupShareUnsharedDevice =>
      'Збережено на цьому пристрої, ще не поширено';

  @override
  String get groupShareUnshared =>
      'Збережено на цьому телефоні, ще не опубліковано';

  @override
  String get groupShareNoPending => 'Немає записів в очікуванні';

  @override
  String get groupShareTemporary => 'Тимчасова сесія.';

  @override
  String get groupShareUnknown => 'Стан публікації невідомий.';

  @override
  String get noRelaysConfigured => 'Ретранслятори не налаштовано.';

  @override
  String syncStatus(String status) {
    return 'Синхронізація: $status.';
  }

  @override
  String get syncAccepted => 'публікацію прийнято';

  @override
  String get syncDeferred => 'публікацію відкладено';

  @override
  String get syncRejected => 'жоден ретранслятор не прийняв публікацію';

  @override
  String get syncUpToDate => 'актуально';

  @override
  String get exportBackup => 'Експортувати .bagatelle';

  @override
  String get backupExported => 'Резервну копію .bagatelle експортовано.';

  @override
  String get backupHandedOff =>
      'Резервну копію передано — перевір, чи файл збережено на пристрої.';

  @override
  String get importBackup => 'Імпортувати .bagatelle';

  @override
  String get backupMerged => 'Резервну копію об’єднано.';

  @override
  String renameParticipant(String name) {
    return 'Перейменувати учасника: $name';
  }

  @override
  String get renameParticipantTitle => 'Перейменувати учасника';

  @override
  String get participantRenamed => 'Учасника перейменовано.';

  @override
  String get participantAdded => 'Учасника додано.';

  @override
  String get relaysAndKeys => 'Ретранслятори та ключі';

  @override
  String get nostrRelays => 'Ретранслятори Nostr';

  @override
  String get mySeatPublicKey => 'Публічний ключ мого місця';

  @override
  String get authorizeSeat => 'Дозволити місце';

  @override
  String get publicKeyCopied => 'Публічний ключ скопійовано.';

  @override
  String get memberIdPublicKeyLabel => 'Ідентифікатор m0… і публічний ключ';

  @override
  String get authorizeAction => 'Дозволити';

  @override
  String get seatAuthorized => 'Місце дозволено.';

  @override
  String get relaysSaved => 'Ретранслятори збережено.';

  @override
  String get relayValidationError =>
      'Введи до восьми дійсних wss://-адрес ретрансляторів.';

  @override
  String get relaySaveError => 'Не вдалося зберегти ретранслятори.';

  @override
  String get relayAddressesLabel => 'Адреси wss:// через кому';

  @override
  String get saveRelays => 'Зберегти ретранслятори';

  @override
  String get closeOtherTabError =>
      'Закрий іншу вкладку Bagatelle та повтори спробу.';

  @override
  String get tabActivationError =>
      'Не вдалося активувати цю вкладку. Повтори спробу.';

  @override
  String get openWorkspaceError => 'Не вдалося відкрити простір Bagatelle.';

  @override
  String get preparingLisbonDemo => 'Підготовка демо Лісабона…';

  @override
  String get openingApp => 'Відкриття Bagatelle…';

  @override
  String get continueTemporary => 'Продовжити в тимчасовому сеансі';

  @override
  String get language => 'Мова';

  @override
  String get languageSystem => 'Системна';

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
  String get euros => 'Євро';

  @override
  String get bitcoin => 'Біткоїн';

  @override
  String get showFiatExpenses => 'Переглянути витрати в євро';

  @override
  String get showFiatBalances => 'Переглянути баланси в євро';

  @override
  String showCurrencyExpenses(String currency) {
    return 'Переглянути витрати у $currency';
  }

  @override
  String showCurrencyBalances(String currency) {
    return 'Переглянути баланси у $currency';
  }

  @override
  String get showBitcoinExpenses => 'Переглянути витрати в біткоїнах';

  @override
  String get showBitcoinBalances => 'Переглянути баланси в біткоїнах';

  @override
  String get openBitcoinBalances => 'Переглянути баланси в біткоїнах';

  @override
  String get bitcoinRepayments => 'Погашення боргів у біткоїнах';

  @override
  String get bitcoinOnlyRepayments =>
      'У цій групі борги погашаються в біткоїнах.';

  @override
  String get rateUnavailable => 'Курс біткоїна недоступний';

  @override
  String get balanceWaitingForRate => 'Баланс очікує на курс';

  @override
  String get pendingRateExplanation =>
      'Витрати в очікуванні буде враховано після підтвердження їхнього курсу.';

  @override
  String get provisionalRate => 'Попередній курс';

  @override
  String get atBalance => 'Боргів немає';

  @override
  String get shortGroup => 'Група';

  @override
  String get shortShare => 'Твоя частка';

  @override
  String get youMember => 'Ти';

  @override
  String get paidByYou => 'Сплачено тобою';

  @override
  String get expenseAddedByYou => 'Додано тобою';

  @override
  String expenseAddedBy(String member) {
    return 'Додано: $member';
  }

  @override
  String get receivedByYou => 'Отримано тобою';

  @override
  String get editedByYou => 'Змінено тобою';

  @override
  String get searchAndFilter => 'Пошук і фільтри';

  @override
  String get expenseDetail => 'Деталі витрати';

  @override
  String get moreOptions => 'Більше дій';

  @override
  String get repayments => 'Погашення боргів';

  @override
  String oweToMember(String name) {
    return 'Твій борг · кредитор: $name';
  }

  @override
  String memberOwesYou(String name) {
    return '$name має борг перед тобою';
  }

  @override
  String showSettlementHistory(int count) {
    return 'Переглянути історію ($count)';
  }

  @override
  String hideSettlementHistory(int count) {
    return 'Сховати історію ($count)';
  }

  @override
  String get recordingBalancePreview =>
      'Попередній перегляд · зберігається запис про погашення';

  @override
  String expenseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count витрати',
      many: '$count витрат',
      few: '$count витрати',
      one: '$count витрата',
    );
    return '$_temp0';
  }

  @override
  String otherSettlements(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count погашення боргу між друзями',
      many: '$count погашень боргу між друзями',
      few: '$count погашення боргу між друзями',
      one: '$count погашення боргу між друзями',
    );
    return '$_temp0';
  }

  @override
  String get entryFinish => 'Готово';

  @override
  String get entryAmount => 'Ввести суму';

  @override
  String get entryTitle => 'Назва витрати';

  @override
  String entryForCount(int count) {
    return 'Для $count';
  }

  @override
  String get expenseAdded => 'Витрату додано';

  @override
  String get entryCategory => 'Категорія';

  @override
  String get refundedShare => 'Частка повернення';

  @override
  String debtBetween(String debtor, String creditor, String amount) {
    return 'Боржник: $debtor. Кредитор: $creditor. Борг: $amount.';
  }

  @override
  String repaymentBetween(String payer, String payee, String amount) {
    return 'Платник: $payer. Отримувач: $payee. Виплата: $amount.';
  }

  @override
  String get entryFinishLong => 'Завершити введення';

  @override
  String entryPerPerson(String amount) {
    return '$amount/особу';
  }

  @override
  String get splitEqualShort => 'Порівну';

  @override
  String get splitPartsShort => 'Частки';

  @override
  String get splitParticipants => 'Учасники';

  @override
  String get splitQuote => 'Частка';

  @override
  String get splitAmountEntered => 'Введена сума';

  @override
  String get splitPercentColumn => 'Відсоток';

  @override
  String splitAmountFor(String name) {
    return 'Сума · $name';
  }

  @override
  String splitSelectionCount(int selected, int total) {
    return 'Учасники: $selected з $total';
  }

  @override
  String get splitComplete => 'Усе розподілено';

  @override
  String get splitRemainder => 'Залишок';

  @override
  String get splitExcess => 'Перевищення';

  @override
  String get splitDistributeRemainder => 'Розподілити залишок';

  @override
  String get splitFixedExceedsTotal =>
      'Фіксовані частки перевищують суму витрати.';

  @override
  String get splitExactRequired => 'Суми мають точно покривати витрату.';

  @override
  String get splitPercentRequired =>
      'Укажи додатний відсоток для кожного учасника. Разом має бути 100 %.';

  @override
  String get pendingRepaymentUnposted => 'Ще не враховано';

  @override
  String get pendingRepaymentUndo => 'Скасувати запис';

  @override
  String get pendingRepaymentFinishFirst =>
      'Спершу перевір або скасуй попередній платіж.';

  @override
  String get finishExpenseBeforeGroupSwitch =>
      'Заверши або закрий витрату перед зміною групи.';

  @override
  String get pendingRepaymentChecking => 'Перевіряємо журнал…';

  @override
  String get pendingRepaymentUncertain => 'Запис не підтверджено.';

  @override
  String get pendingRepaymentCheckAgain => 'Перевірити знову';

  @override
  String get pendingRepaymentReview => 'Перевірити платіж';

  @override
  String get pendingRepaymentWriting => 'Записуємо платіж…';

  @override
  String get repaymentTitle => 'Погашення боргу';

  @override
  String repaymentPaidTo(String amount, String name) {
    return 'Сплачено мною: $amount · отримувач: $name';
  }

  @override
  String repaymentReceivedFrom(String amount, String name) {
    return 'Отримано мною: $amount · платник: $name';
  }

  @override
  String get repaymentAmountPaid => 'Сплачена сума';

  @override
  String get repaymentAmountReceived => 'Отримана сума';

  @override
  String repaymentCurrentDebt(String amount) {
    return 'Поточний борг: $amount';
  }

  @override
  String get repaymentNoMoneySent =>
      'Bagatelle записує платіж, але не переказує гроші.';

  @override
  String repaymentRemainingBeforeRecalculation(String amount) {
    return 'Залишок до перерахунку боргів групи: $amount.';
  }

  @override
  String repaymentExcessBeforeRecalculation(String amount) {
    return 'Сума перевищує цей платіж на $amount до перерахунку боргів групи.';
  }

  @override
  String repaymentConfirmExcess(String amount) {
    return 'Підтвердити переплату $amount';
  }

  @override
  String repaymentConfirmChangedDebt(String amount) {
    return 'Підтвердити оновлений борг $amount';
  }

  @override
  String get repaymentConfirmExcessFirst =>
      'Підтвердь переплату, щоб продовжити.';

  @override
  String get previousProofLightning => 'Доказ Lightning';

  @override
  String get previousProofSharedReference => 'Спільне посилання Bitcoin';

  @override
  String get previousProofExternal => 'Зовнішня квитанція';

  @override
  String get previousProofPrivateReference => 'Приватне посилання Bitcoin';

  @override
  String get previousProofChoose => 'Вибери, що робити з попереднім доказом.';

  @override
  String get previousProofEnterReplacement => 'Введи новий дійсний доказ.';

  @override
  String previousProofType(String type) {
    return 'Попередній доказ: $type';
  }

  @override
  String previousProofKept(String type) {
    return 'Доказ збережено: $type';
  }

  @override
  String get previousProofWillReplace => 'Новий доказ замінить попередній.';

  @override
  String get previousProofWillRemove => 'Доказ не буде додано.';

  @override
  String get previousProofPaymentChanged =>
      'Сума або спосіб оплати змінилися. Перевір доказ.';

  @override
  String get previousProofKeep => 'Залишити';

  @override
  String get previousProofReplace => 'Замінити';

  @override
  String get previousProofRemove => 'Прибрати';

  @override
  String get previousProofNew => 'Новий доказ';

  @override
  String get repaymentEvidence => 'Доказ платежу';

  @override
  String get repaymentRecordAction => 'Записати платіж';

  @override
  String get repaymentNoLinkedRequest => 'Немає пов’язаного запиту.';

  @override
  String get repaymentNewDeclaration => 'Нова заява';

  @override
  String repaymentRequestDebt(String amount, String name) {
    return 'Запитати $amount · боржник: $name';
  }

  @override
  String get repaymentRequestWaitForBalance =>
      'Перш ніж запитувати цю суму, дочекайся запису або скасування платежу.';

  @override
  String get repaymentRequestBlocked =>
      'Платіж за цим боргом ще не враховано. Запиши або скасуй його перед запитом.';

  @override
  String get repaymentRequestAmount => 'Сума запиту';

  @override
  String repaymentRequestHeading(String amount, String name) {
    return 'Запит на $amount · боржник: $name';
  }

  @override
  String repaymentReminderText(String amount, String name, String group) {
    return '$name, твій борг переді мною — $amount ($group).';
  }

  @override
  String get repaymentCopyReminder => 'Скопіювати нагадування';

  @override
  String get repaymentShareReminder => 'Поділитися нагадуванням';

  @override
  String get repaymentBackToRecord => 'Записати отриманий платіж';

  @override
  String get repaymentReminderNotice =>
      'Нагадування не записує й не надсилає платіж.';

  @override
  String get repaymentViewRequest => 'Відкрити запит';

  @override
  String get repaymentReminderUnavailable =>
      'Нагадування має відповідати поточному боргу.';

  @override
  String pendingRepaymentPaidTo(String amount, String name) {
    return '$amount сплачено · отримувач: $name';
  }

  @override
  String pendingRepaymentReceivedFrom(String amount, String name) {
    return '$amount отримано · платник: $name';
  }

  @override
  String get pendingRepaymentMaximum => 'макс. 8 с';

  @override
  String pendingRepaymentGroup(String group) {
    return 'Група: $group';
  }

  @override
  String get pendingRepaymentWaiting => 'В очікуванні';

  @override
  String get tricountImport => 'Імпортувати Tricount';

  @override
  String get tricountWeb =>
      'Імпорт із Tricount доступний у мобільному застосунку, а не в браузері.';

  @override
  String get tricountPersistent => 'Для імпорту потрібне постійне сховище.';

  @override
  String get tricountLink => 'Посилання для доступу до Tricount';

  @override
  String get tricountInvalid =>
      'Посилання не розпізнано. Встав посилання для доступу до Tricount.';

  @override
  String get tricountPrivacy => 'Перед відкриттям посилання';

  @override
  String get tricountPrivacyBody =>
      'Tricount побачить посилання й твою IP-адресу. Bagatelle не передає Tricount ні дані твого профілю в Bagatelle, ні дані нової групи й не зберігає посилання.';

  @override
  String get tricountCopyOnly =>
      'Одноразова копія в новій групі. Оригінал не зміниться, нові записи не переносяться. Фото й вкладення не копіюються.';

  @override
  String get tricountRead => 'Прочитати Tricount';

  @override
  String get tricountFetching => 'Читаємо Tricount…';

  @override
  String get tricountOffline => 'Немає інтернет-з’єднання';

  @override
  String get tricountTimeout => 'Tricount надто довго відповідає';

  @override
  String get tricountRefused => 'Посилання відхилено або не знайдено';

  @override
  String get tricountAppVersionRefused =>
      'Tricount більше не підтримує цю версію імпорту. Онови Bagatelle.';

  @override
  String get tricountCurrency => 'Валюта не підтримується';

  @override
  String get tricountUnreadable => 'Не вдалося прочитати формат Tricount';

  @override
  String get tricountChangeLink => 'Змінити посилання';

  @override
  String get tricountRetry => 'Спробувати знову';

  @override
  String get tricountCancel => 'Скасувати';

  @override
  String get tricountClose => 'Закрити';

  @override
  String get tricountPreview => 'Попередній перегляд імпорту';

  @override
  String get tricountOnePerson =>
      'Нехай один учасник імпортує Tricount і запросить інших.';

  @override
  String get tricountRepaymentsIncluded =>
      'Уже здійснені перекази в рахунок боргу враховано.';

  @override
  String tricountIncomplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count рядка не буде імпортовано.',
      many: '$count рядків не буде імпортовано.',
      few: '$count рядки не будуть імпортовані.',
      one: '$count рядок не буде імпортовано.',
    );
    return '$_temp0 Баланси неповні.';
  }

  @override
  String get tricountUnconfirmed =>
      'Формат переказу в рахунок боргу або доходу не підтримується.';

  @override
  String get tricountInactive => 'Неактивний рядок не імпортовано.';

  @override
  String get tricountUnreadableRow => 'Нечитабельний рядок не імпортовано.';

  @override
  String get tricountLimits =>
      'Цей Tricount перевищує обмеження імпорту Bagatelle.';

  @override
  String get tricountEmpty =>
      'Немає витрат для копіювання. Можна створити групу з її учасниками.';

  @override
  String get tricountChoose => 'Вибрати, хто я';

  @override
  String get tricountCreate => 'Створити нову групу';

  @override
  String get tricountCreating => 'Створюємо групу…';

  @override
  String get tricountCanCancel => 'Підготовку ще можна скасувати.';

  @override
  String get tricountCommitting => 'Зберігаємо групу. Скасувати вже не можна.';

  @override
  String get tricountUnknown =>
      'Не вдалося підтвердити створення групи. Перевір список груп, перш ніж спробувати знову.';

  @override
  String get tricountFailed => 'Групу не створено.';

  @override
  String get tricountDone => 'Групу імпортовано';

  @override
  String get tricountAuthored =>
      'Імпортовані витрати показано як додані тобою.';

  @override
  String get tricountOriginal => 'Початковий Tricount залишається доступним.';

  @override
  String tricountSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count рядка пропущено.',
      many: '$count рядків пропущено.',
      few: '$count рядки пропущено.',
      one: '$count рядок пропущено.',
    );
    return '$_temp0 Баланси неповні.';
  }

  @override
  String get tricountLabels =>
      'Деякі назви або імена скориговано; суми не змінилися.';

  @override
  String get tricountOpen => 'Відкрити групу';

  @override
  String get tricountUnofficial =>
      'Доступ неофіційний і може перестати працювати.';

  @override
  String get tricountPartialBalances => 'Неповні баланси';

  @override
  String get tricountBalances => 'Баланси після імпорту';

  @override
  String get tricountCompare =>
      'Порівняй ці суми з підсумковими балансами в Tricount.';

  @override
  String get tricountZero => 'Усі баланси дорівнюють нулю.';

  @override
  String get tricountHomonyms =>
      'Учасники з однаковими іменами матимуть різні імена в новій групі.';

  @override
  String get tricountNoGroup => 'Ні групу, ні витрати не збережено.';

  @override
  String get tricountInvite => 'Запросити учасників';

  @override
  String tricountSourceRow(int index) {
    return 'Рядок $index';
  }

  @override
  String tricountToCopy(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members учасника',
      many: '$members учасників',
      few: '$members учасники',
      one: '$members учасник',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows рядка для копіювання',
      many: '$rows рядків для копіювання',
      few: '$rows рядки для копіювання',
      one: '$rows рядок для копіювання',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String tricountCopied(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members учасника',
      many: '$members учасників',
      few: '$members учасники',
      one: '$members учасник',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows рядка скопійовано',
      many: '$rows рядків скопійовано',
      few: '$rows рядки скопійовано',
      one: '$rows рядок скопійовано',
    );
    return '$_temp0 · $_temp1';
  }
}
