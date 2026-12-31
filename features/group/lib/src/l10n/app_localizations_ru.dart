// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class BagatelleLocalizationsRu extends BagatelleLocalizations {
  BagatelleLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Bagatelle';

  @override
  String get welcomeTagline => 'Дели расходы на поездку без регистрации.';

  @override
  String get createGroupButton => '+ Создать группу';

  @override
  String get waitingInvitation => 'Приглашение ожидает открытия.';

  @override
  String get openingInvitation => 'Открываем приглашение…';

  @override
  String get retainedInvitation =>
      'Приглашение откроется после этого действия.';

  @override
  String get degradedGroup => 'Только чтение — хранилище недоступно';

  @override
  String get backupExportHint =>
      'Сохрани ссылку-приглашение отдельно. Одного файла недостаточно для восстановления группы.';

  @override
  String get backupImportHint =>
      'Сначала открой группу по ссылке-приглашению. Копия не восстанавливает твою подпись.';

  @override
  String repaymentRateChanged(String newSats, String oldSats) {
    return 'Курс изменился: $newSats сатоши вместо $oldSats. Проверь новую сумму перед подтверждением.';
  }

  @override
  String repaymentApproveNewSats(String amount) {
    return 'Подтвердить $amount сатоши';
  }

  @override
  String get joinWithInvitation => 'Присоединиться по приглашению';

  @override
  String get discoverLisbonDemo => 'Посмотреть поездку в Лиссабон';

  @override
  String get allMyGroups => 'Все мои группы';

  @override
  String get newGroupButton => '+ Новая группа';

  @override
  String get inviteFriends => 'Пригласить друзей';

  @override
  String get exitDemo => '← Выйти из демо';

  @override
  String get joinWithoutAccount => 'Присоединиться без регистрации';

  @override
  String get invitationInputLabel => 'Ссылка или фрагмент приглашения';

  @override
  String get joinAction => 'Присоединиться';

  @override
  String get invitationEmptyError =>
      'Вставьте ссылку-приглашение #bagatelle=…, чтобы продолжить.';

  @override
  String get invalidInvitation =>
      'Приглашение недействительно или несовместимо с этим пространством.';

  @override
  String get whoAreYou => 'Кто ты?';

  @override
  String get identityConfirmed => 'Личность подтверждена.';

  @override
  String get addExpenseButton => '+ Добавить расход';

  @override
  String get seatUnavailable => 'Это место уже занято. Выбери другое.';

  @override
  String get addMyNameTitle => 'Добавить моё имя';

  @override
  String get addMyNameButton => '+ Добавить моё имя';

  @override
  String get yourFirstName => 'Твоё имя';

  @override
  String get continueAction => 'Продолжить';

  @override
  String get joinRequestAuthorized => 'Место подтверждено';

  @override
  String get joinRequestClaim => 'Занять место';

  @override
  String get joinRequestReady => 'Запрос готов к отправке';

  @override
  String get joinRequestWaiting => 'Ожидается разрешение';

  @override
  String joinRequestPrepared(String name) {
    return '$name, запрос готов.';
  }

  @override
  String joinRequestNeedsCreator(String name) {
    return '$name, тебе нужно разрешение от того, кто создал группу.';
  }

  @override
  String get joinRequestReceiptUnknown => 'Получение запроса не подтверждено.';

  @override
  String get joinRequestReadOnly =>
      'Ты можешь читать группу, но пока не можешь писать.';

  @override
  String get joinRequestCopy => 'Копировать запрос';

  @override
  String get joinRequestCopied => 'Запрос скопирован.';

  @override
  String get joinRequestSend => 'Отправить запрос';

  @override
  String get joinRequestResend => 'Отправить снова';

  @override
  String get namedSlotRequestCopied =>
      'Запрос скопирован. Отправь его тому, кто создал группу, чтобы получить разрешение занять место.';

  @override
  String get pasteAction => 'Вставить';

  @override
  String get enterValueError => 'Введи значение.';

  @override
  String get joinGroupTitle => 'Вступить в группу';

  @override
  String groupParticipantCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count участника',
      many: '$count участников',
      few: '$count участника',
      one: '$count участник',
    );
    return '$_temp0';
  }

  @override
  String get groupStartCurrency => 'Начальная валюта';

  @override
  String get groupParticipantsSection => 'Участники';

  @override
  String get groupAdvancedOptions => 'Расширенные настройки';

  @override
  String get groupAccountingSection => 'Учёт группы';

  @override
  String groupKeepFiatAndBitcoin(String currency) {
    return 'Раздельный учёт $currency и биткоина';
  }

  @override
  String get groupFiatPolicyExplanation =>
      'Долги сохраняют свою валюту, а расходы в биткоинах учитываются отдельно.';

  @override
  String get groupParticipantPlaceholder => 'Например, Жюль';

  @override
  String get groupAllInBitcoin => 'Всё в биткоинах';

  @override
  String get newGroupTitle => 'Новая группа';

  @override
  String get groupNameRequired => 'Дай группе название.';

  @override
  String get ownFirstNameRequired => 'Укажи хотя бы своё имя.';

  @override
  String get createGroupError => 'Не удалось создать группу. Проверь поля.';

  @override
  String get groupNameLabel => 'Название группы';

  @override
  String get groupNameExample => 'Например: Выходные в Лионе';

  @override
  String get currencyLabel => 'Валюта:';

  @override
  String get participantsLabel => 'Участники';

  @override
  String removeParticipant(String name) {
    return 'Удалить участника: $name';
  }

  @override
  String get addParticipantTooltip => 'Добавить участника';

  @override
  String accountingPolicyLabel(String policy) {
    return 'Учёт: $policy';
  }

  @override
  String get fiatPreservedDefault => 'Фиат сохраняется (по умолчанию)';

  @override
  String get satsStandardAtT0 => 'Стандарт в sats на T0';

  @override
  String get fiatPreserved => 'Фиат сохраняется';

  @override
  String get creatingGroup => 'Создание…';

  @override
  String get createGroupSubmit => 'Создать группу';

  @override
  String get addParticipantLabel => 'Добавить участника';

  @override
  String get addParticipantButton => '+ Добавить участника';

  @override
  String get backupFileName => 'группа.bagatelle';

  @override
  String get lisbonTripTitle => 'Поездка в Лиссабон';

  @override
  String get insecureBrowserNotice =>
      'Небезопасный HTTP-просмотр: используй HTTPS-ссылку (или APK) для хранения данных, экспорта .bagatelle и синхронизации.';

  @override
  String get readOnlyNotice =>
      'Вкладка только для чтения (открыта другая вкладка Bagatelle)';

  @override
  String get temporarySessionNotice =>
      'Временная сессия: после закрытия данные не сохранятся.';

  @override
  String get activateTab => 'Активировать эту вкладку';

  @override
  String get lostClaimNotice => 'Место уже занято — выбери или запроси место';

  @override
  String get loading => 'Загрузка…';

  @override
  String get readOnlyAddExpense =>
      'Вкладка только для чтения (открыта другая вкладка Bagatelle). Активируй эту вкладку, чтобы добавить расход.';

  @override
  String get actionFailed =>
      'Не удалось выполнить действие. Проверь данные или повтори попытку.';

  @override
  String get expenseDeleted => 'Расход удалён.';

  @override
  String get undoAction => 'Отменить';

  @override
  String get pasteManually => 'Вставить вручную';

  @override
  String get useAction => 'Использовать';

  @override
  String get expensesTab => 'Расходы';

  @override
  String get balancesTab => 'Балансы';

  @override
  String get owedToYou => 'Тебе должны';

  @override
  String get youOwe => 'Твой долг';

  @override
  String get yourBalance => 'Твой баланс';

  @override
  String get alsoOwedToYou => 'Тебе также должны';

  @override
  String get youAlsoOwe => 'Твой дополнительный долг';

  @override
  String pendingSettlementRequests(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count запроса на проверку',
      many: '$count запросов на проверку',
      few: '$count запроса на проверку',
      one: '$count запрос на проверку',
    );
    return '$_temp0';
  }

  @override
  String get noResults => 'Нет результатов';

  @override
  String get noExpenses => 'Нет расходов';

  @override
  String get firstExpenseButton => '+ Первый расход';

  @override
  String get today => 'Сегодня';

  @override
  String get yesterday => 'Вчера';

  @override
  String get redactedLabel => '[Название удалено]';

  @override
  String get settlement => 'Расчёт';

  @override
  String get advance => 'Аванс';

  @override
  String get refund => 'Возврат';

  @override
  String get expense => 'Расход';

  @override
  String get yourTripShare => 'Твоя доля в поездке';

  @override
  String get myShare => 'Моя доля';

  @override
  String get youAdvanced => 'Твой аванс';

  @override
  String get groupTotal => 'Всего по группе';

  @override
  String get firstNameLabel => 'Имя';

  @override
  String get addAction => 'Добавить';

  @override
  String get bolt11InvoiceLabel => 'Счёт Lightning';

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
    return 'Категория: $category';
  }

  @override
  String expenseEditedBy(String name) {
    return 'Изменил(а): $name';
  }

  @override
  String get splitLabel => 'Распределение';

  @override
  String get editAction => 'Изменить';

  @override
  String get duplicateAction => 'Дублировать';

  @override
  String get copyMempoolLink => 'Скопировать ссылку mempool.space';

  @override
  String get deleteAction => 'Удалить';

  @override
  String get redactLabelAction => 'Удалить название';

  @override
  String get redactReferenceAction => 'Удалить ссылку';

  @override
  String get deleteExpenseTitle => 'Удалить этот расход?';

  @override
  String get deleteExpenseConsequence =>
      'Расход будет исключён из балансов группы.';

  @override
  String get deleteExpenseAction => 'Удалить расход';

  @override
  String get detailsRedacted => 'Данные удалены.';

  @override
  String get linkCopied => 'Ссылка скопирована.';

  @override
  String get saveAction => 'Сохранить';

  @override
  String get whoPaid => 'Кто заплатил?';

  @override
  String get whoReceived => 'Кто получил?';

  @override
  String totalPercentage(String percentage) {
    return 'Всего: $percentage %';
  }

  @override
  String get rateFrozen => 'Курс на T0 зафиксирован';

  @override
  String get rateSearching => 'Поиск курса на T0…';

  @override
  String get validateAmountSplit => 'Проверь сумму и распределение.';

  @override
  String get participantAddError => 'Не удалось добавить этого участника.';

  @override
  String get staleExpenseEdit =>
      'Этот расход был изменён. Закрой и снова открой его детали.';

  @override
  String get groupChangedRetry =>
      'Группа изменилась. Проверь доли и повтори попытку.';

  @override
  String get expenseSaveError => 'Не удалось сохранить расход.';

  @override
  String get invoiceExpiredReceipt =>
      'Счёт просрочен: только историческая квитанция.';

  @override
  String get invoiceAmountless => 'В счёте не указана сумма: введи сумму.';

  @override
  String get invoiceBadChecksum =>
      'Недействительная контрольная сумма счёта Lightning.';

  @override
  String get invoiceBadSignature => 'Недействительная подпись счёта Lightning.';

  @override
  String get invoiceMalformed => 'Недействительный счёт Lightning.';

  @override
  String get invoiceTestNetworkRejected =>
      'Тестовый счёт отклонён в основной сети.';

  @override
  String get invoiceDuplicateHash => 'Этот счёт уже есть в расходах.';

  @override
  String get satsStandardBanner => 'Стандарт sats · T0';

  @override
  String get provisionalRatesNotice =>
      'Предварительный курс на T0: некоторые расходы ещё не учтены.';

  @override
  String get chooseRepaymentRequest => 'Какой запрос?';

  @override
  String get repaymentWithoutRequest => 'Без запроса';

  @override
  String requestChoiceFrom(String name) {
    return 'Запрос от участника: $name';
  }

  @override
  String requestChoiceFor(String name) {
    return 'Запрос участнику: $name';
  }

  @override
  String settlementRequestFrom(String creditor, String amount) {
    return '$creditor просит у тебя $amount.';
  }

  @override
  String get allBalanced => 'Всё сбалансировано';

  @override
  String get settlementDetailsBitcoin => 'Детали / Bitcoin';

  @override
  String get recordingPayment => 'Сохранение…';

  @override
  String get markAsPaid => 'Отметить как оплаченное';

  @override
  String get repaymentRecorded => 'Запись о погашении сохранена';

  @override
  String get requestRecordedNoBalanceChange =>
      'Запрос записан · балансы не изменились.';

  @override
  String settlementReminder(String debtor, String creditor, String amount) {
    return 'Должник: $debtor. Кредитор: $creditor. К оплате вне Bagatelle: $amount.';
  }

  @override
  String get reminderCopied => 'Напоминание скопировано.';

  @override
  String get settlementChangedError =>
      'Расчёт изменился или не может быть записан.';

  @override
  String get confirmReceiptAction => 'Подтвердить получение';

  @override
  String get receiptConfirmed => 'Получение платежа подтверждено';

  @override
  String get repaymentHistoryDetail => 'Сведения о погашении';

  @override
  String get repaymentHistoryRecorded => 'Записано';

  @override
  String get repaymentHistoryContested => 'Оспорено';

  @override
  String get repaymentHistoryDisputeWithProof =>
      'Платёж больше не учитывается. Другая сторона может подтвердить его по доказательству.';

  @override
  String get repaymentHistoryDisputeWithProofForViewer =>
      'Платёж больше не учитывается. Ты можешь подтвердить его по доказательству.';

  @override
  String get repaymentHistoryDisputeWithoutProof =>
      'Платёж больше не учитывается. Без доказательства нужна новая запись.';

  @override
  String get repaymentWithdrawMine => 'Отозвать мою запись';

  @override
  String get repaymentWithdrawPrompt => 'Отозвать эту запись?';

  @override
  String get repaymentWithdrawConsequence =>
      'Она останется в истории, но больше не будет учитываться.';

  @override
  String get repaymentHistoryPaidBitcoin => 'Уплачено в биткоинах:';

  @override
  String get repaymentHistoryReleasedFiat => 'Погашено долга:';

  @override
  String repaymentHistoryReleasedSummary(
    String payer,
    String payee,
    String fiat,
    String bitcoin,
  ) {
    return 'Погашение долга. Плательщик: $payer. Получатель: $payee. Погашено: $fiat. Уплачено в биткоинах: $bitcoin.';
  }

  @override
  String get settlementWithdrawn => 'Расчёт отозван';

  @override
  String get recreateWithProof => 'Отзови и создай с доказательством';

  @override
  String get loadingReference => 'Загрузка ссылки…';

  @override
  String get localReferenceReadError =>
      'Не удалось прочитать локальную ссылку.';

  @override
  String get contestAction => 'Оспорить';

  @override
  String get withdrawAction => 'Отозвать';

  @override
  String get settlementRecorded => 'Запись о расчёте сохранена.';

  @override
  String get invalidAmount => 'Введи корректную сумму.';

  @override
  String get confirmOverpayment => 'Подтверди переплату перед сохранением.';

  @override
  String get waitForValidRate => 'Дождись актуального курса.';

  @override
  String get currentRateUnavailable => 'Текущий курс недоступен.';

  @override
  String get repaymentConversionOutOfRange =>
      'Сумма после пересчёта в сатоши превышает предел.';

  @override
  String get paymentHashUnverified => 'Хеш платежа: ссылка не проверена.';

  @override
  String get invalidLightningProof =>
      'Недействительное доказательство Lightning.';

  @override
  String get onlySettlementParties =>
      'Только две стороны могут записать этот расчёт.';

  @override
  String get debtChangedConfirmOverpayment =>
      'Сумма долга изменилась. Подтверди переплату.';

  @override
  String get settlementSaveError => 'Не удалось сохранить расчёт.';

  @override
  String get retryPrivateRepaymentReference => 'Повторить';

  @override
  String get settlementSavedWithoutPrivateRef =>
      'Расчёт записан без приватной ссылки.';

  @override
  String get lightningInputFormat =>
      'Введи хеш или счёт Lightning, затем прообраз.';

  @override
  String get preimageHexError =>
      'Прообраз должен содержать 64 шестнадцатеричных символа.';

  @override
  String get invalidLightningInvoice => 'Недействительный счёт Lightning.';

  @override
  String get preimageMismatch => 'Прообраз не соответствует счёту.';

  @override
  String get invalidOnchainReference => 'Недействительная on-chain ссылка.';

  @override
  String get verificationNoProof => 'Без доказательства';

  @override
  String get verificationUnverifiedRef => 'Непроверенная ссылка';

  @override
  String get verificationPreimage => 'Прообраз соответствует счёту';

  @override
  String get verificationContested => 'Платёж оспорен';

  @override
  String get preparingInvitation => 'Подготовка приглашения…';

  @override
  String get inviteReadAccess =>
      'Любой, у кого есть ссылка, может читать расходы группы.';

  @override
  String get invitePreparationError =>
      'Не удалось подготовить это приглашение.';

  @override
  String get invitePreparationRetry =>
      'Не удалось подготовить приглашение. Повтори попытку.';

  @override
  String get advanced => 'Дополнительно';

  @override
  String get groupLink => 'Ссылка на группу';

  @override
  String reservedGroupLink(String name) {
    return 'Зарезервированная ссылка · $name';
  }

  @override
  String get shareGroupLink => 'Поделиться ссылкой на группу';

  @override
  String get shareReservedLink => 'Поделиться зарезервированной ссылкой';

  @override
  String get invitationLinkCopied => 'Ссылка-приглашение скопирована.';

  @override
  String get shareTextSummary => 'Поделиться текстовой сводкой';

  @override
  String get summaryCopied => 'Сводка скопирована в буфер обмена';

  @override
  String groupSummaryTotal(String amount) {
    return 'Всего по группе: $amount';
  }

  @override
  String summaryPendingT0Expenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count расхода ожидают окончательного курса T0.',
      many: '$count расходов ожидают окончательного курса T0.',
      few: '$count расхода ожидают окончательного курса T0.',
      one: '$count расход ожидает окончательного курса T0.',
    );
    return '$_temp0';
  }

  @override
  String get balancesHeading => 'Балансы:';

  @override
  String get repaymentsHeading => 'Погашение долгов:';

  @override
  String get noRepaymentsPlanned => 'Нет долгов к погашению.';

  @override
  String summaryMemberBalance(String name, String amount) {
    return '$name: $amount';
  }

  @override
  String summaryRepayment(String debtor, String creditor, String amount) {
    return '$debtor → $creditor: $amount';
  }

  @override
  String get settingsDisplay => 'Отображение';

  @override
  String get settingsAppearance => 'Оформление';

  @override
  String get settingsGroupAndData => 'Группа и данные';

  @override
  String get settingsSharing => 'Общий доступ';

  @override
  String get settingsStorage => 'Хранилище';

  @override
  String get settingsTechnical => 'Технические параметры';

  @override
  String get satsExplanation => 'Саты — это мелкие единицы биткоина.';

  @override
  String get dismissSatsExplanation => 'Скрыть пояснение о сатах';

  @override
  String get settings => 'Настройки';

  @override
  String get enableBauhausPaper => 'Включить Bauhaus Paper';

  @override
  String get enableOled => 'Включить OLED';

  @override
  String get bitcoinUnit => 'Единица Bitcoin';

  @override
  String bitcoinUnitValue(String unit) {
    return 'Единица Bitcoin: $unit';
  }

  @override
  String get participantsAddRename => 'Участники (добавить / переименовать)';

  @override
  String get timeTravelShort => 'Если бы хранили в BTC';

  @override
  String get timeTravelQuestion => 'Что, если бы хранили в bitcoin?';

  @override
  String get advancedRelaysKeys => 'Дополнительно: Ретрансляторы и ключи';

  @override
  String get synchronize => 'Синхронизировать';

  @override
  String get groupShareUnsharedDevice =>
      'Сохранено на этом устройстве, ещё не опубликовано';

  @override
  String get groupShareUnshared =>
      'Сохранено на этом телефоне, ещё не опубликовано';

  @override
  String get groupShareNoPending => 'Нет записей в ожидании';

  @override
  String get groupShareTemporary => 'Временный сеанс.';

  @override
  String get groupShareUnknown => 'Статус публикации неизвестен.';

  @override
  String get noRelaysConfigured => 'Ретрансляторы не настроены.';

  @override
  String syncStatus(String status) {
    return 'Синхронизация: $status.';
  }

  @override
  String get syncAccepted => 'публикация принята';

  @override
  String get syncDeferred => 'публикация отложена';

  @override
  String get syncRejected => 'ни один ретранслятор не принял публикацию';

  @override
  String get syncUpToDate => 'актуально';

  @override
  String get exportBackup => 'Экспортировать .bagatelle';

  @override
  String get backupExported => 'Резервная копия .bagatelle экспортирована.';

  @override
  String get backupHandedOff =>
      'Резервная копия передана — убедись, что файл сохранён на устройстве.';

  @override
  String get importBackup => 'Импортировать .bagatelle';

  @override
  String get backupMerged => 'Резервная копия объединена.';

  @override
  String renameParticipant(String name) {
    return 'Переименовать участника: $name';
  }

  @override
  String get renameParticipantTitle => 'Переименовать участника';

  @override
  String get participantRenamed => 'Участник переименован.';

  @override
  String get participantAdded => 'Участник добавлен.';

  @override
  String get relaysAndKeys => 'Ретрансляторы и ключи';

  @override
  String get nostrRelays => 'Ретрансляторы Nostr';

  @override
  String get mySeatPublicKey => 'Публичный ключ моего места';

  @override
  String get authorizeSeat => 'Разрешить место';

  @override
  String get publicKeyCopied => 'Публичный ключ скопирован.';

  @override
  String get memberIdPublicKeyLabel => 'Идентификатор m0… и публичный ключ';

  @override
  String get authorizeAction => 'Разрешить';

  @override
  String get seatAuthorized => 'Место разрешено.';

  @override
  String get relaysSaved => 'Ретрансляторы сохранены.';

  @override
  String get relayValidationError =>
      'Введи до восьми действительных wss://-адресов ретрансляторов.';

  @override
  String get relaySaveError => 'Не удалось сохранить ретрансляторы.';

  @override
  String get relayAddressesLabel => 'Адреса wss:// через запятую';

  @override
  String get saveRelays => 'Сохранить ретрансляторы';

  @override
  String get closeOtherTabError =>
      'Закрой другую вкладку Bagatelle и повтори попытку.';

  @override
  String get tabActivationError =>
      'Не удалось активировать эту вкладку. Повтори попытку.';

  @override
  String get openWorkspaceError => 'Не удалось открыть пространство Bagatelle.';

  @override
  String get preparingLisbonDemo => 'Подготовка демо Лиссабона…';

  @override
  String get openingApp => 'Открытие Bagatelle…';

  @override
  String get continueTemporary => 'Продолжить во временной сессии';

  @override
  String get language => 'Язык';

  @override
  String get languageSystem => 'Системный';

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
  String get euros => 'Евро';

  @override
  String get bitcoin => 'Биткоин';

  @override
  String get showFiatExpenses => 'Посмотреть расходы в евро';

  @override
  String get showFiatBalances => 'Посмотреть балансы в евро';

  @override
  String showCurrencyExpenses(String currency) {
    return 'Посмотреть расходы в $currency';
  }

  @override
  String showCurrencyBalances(String currency) {
    return 'Посмотреть балансы в $currency';
  }

  @override
  String get showBitcoinExpenses => 'Посмотреть расходы в биткоинах';

  @override
  String get showBitcoinBalances => 'Посмотреть балансы в биткоинах';

  @override
  String get openBitcoinBalances => 'Посмотреть балансы в биткоинах';

  @override
  String get bitcoinRepayments => 'Погашение долгов в биткоинах';

  @override
  String get bitcoinOnlyRepayments =>
      'В этой группе долги погашаются в биткоинах.';

  @override
  String get rateUnavailable => 'Курс биткоина недоступен';

  @override
  String get balanceWaitingForRate => 'Баланс появится после получения курса';

  @override
  String get pendingRateExplanation =>
      'Ожидающие расходы будут учтены после подтверждения их курса.';

  @override
  String get provisionalRate => 'Предварительный курс';

  @override
  String get atBalance => 'Без долгов';

  @override
  String get shortGroup => 'Группа';

  @override
  String get shortShare => 'Твоя доля';

  @override
  String get youMember => 'Ты';

  @override
  String get paidByYou => 'Оплачено тобой';

  @override
  String get expenseAddedByYou => 'Добавлено тобой';

  @override
  String expenseAddedBy(String member) {
    return 'Добавлено: $member';
  }

  @override
  String get receivedByYou => 'Получено тобой';

  @override
  String get editedByYou => 'Изменено тобой';

  @override
  String get searchAndFilter => 'Поиск и фильтры';

  @override
  String get expenseDetail => 'Подробности расхода';

  @override
  String get moreOptions => 'Дополнительные действия';

  @override
  String get repayments => 'Погашение долгов';

  @override
  String oweToMember(String name) {
    return 'Твой долг · кредитор: $name';
  }

  @override
  String memberOwesYou(String name) {
    return 'Тебе должны · должник: $name';
  }

  @override
  String showSettlementHistory(int count) {
    return 'Показать историю ($count)';
  }

  @override
  String hideSettlementHistory(int count) {
    return 'Скрыть историю ($count)';
  }

  @override
  String get recordingBalancePreview =>
      'Предпросмотр · запись о погашении ещё сохраняется';

  @override
  String expenseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count расхода',
      many: '$count расходов',
      few: '$count расхода',
      one: '$count расход',
    );
    return '$_temp0';
  }

  @override
  String otherSettlements(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count погашения долга между друзьями',
      many: '$count погашений долга между друзьями',
      few: '$count погашения долга между друзьями',
      one: '$count погашение долга между друзьями',
    );
    return '$_temp0';
  }

  @override
  String get entryFinish => 'Готово';

  @override
  String get entryAmount => 'Ввести сумму';

  @override
  String get entryTitle => 'Название расхода';

  @override
  String entryForCount(int count) {
    return 'Для $count';
  }

  @override
  String get expenseAdded => 'Расход добавлен';

  @override
  String get entryCategory => 'Категория';

  @override
  String get refundedShare => 'Доля возврата';

  @override
  String debtBetween(String debtor, String creditor, String amount) {
    return 'Должник: $debtor. Кредитор: $creditor. Долг: $amount.';
  }

  @override
  String repaymentBetween(String payer, String payee, String amount) {
    return 'Плательщик: $payer. Получатель: $payee. Выплата: $amount.';
  }

  @override
  String get entryFinishLong => 'Завершить ввод';

  @override
  String entryPerPerson(String amount) {
    return '$amount/чел.';
  }

  @override
  String get splitEqualShort => 'Поровну';

  @override
  String get splitPartsShort => 'Доли';

  @override
  String get splitParticipants => 'Участники';

  @override
  String get splitQuote => 'Доля';

  @override
  String get splitAmountEntered => 'Введённая сумма';

  @override
  String get splitPercentColumn => 'Процент';

  @override
  String splitAmountFor(String name) {
    return 'Сумма · $name';
  }

  @override
  String splitSelectionCount(int selected, int total) {
    return 'Участники: $selected из $total';
  }

  @override
  String get splitComplete => 'Всё распределено';

  @override
  String get splitRemainder => 'Остаток';

  @override
  String get splitExcess => 'Превышение';

  @override
  String get splitDistributeRemainder => 'Распределить остаток';

  @override
  String get splitFixedExceedsTotal =>
      'Фиксированные доли превышают сумму расхода.';

  @override
  String get splitExactRequired => 'Суммы должны точно покрывать расход.';

  @override
  String get splitPercentRequired =>
      'Укажи положительный процент для каждого участника. В сумме должно быть 100 %.';

  @override
  String get pendingRepaymentUnposted => 'Пока не учтено';

  @override
  String get pendingRepaymentUndo => 'Отменить запись';

  @override
  String get pendingRepaymentFinishFirst =>
      'Сначала проверь или отмени предыдущий платёж.';

  @override
  String get finishExpenseBeforeGroupSwitch =>
      'Заверши или закрой расход перед сменой группы.';

  @override
  String get pendingRepaymentChecking => 'Проверяем журнал…';

  @override
  String get pendingRepaymentUncertain => 'Запись не подтверждена.';

  @override
  String get pendingRepaymentCheckAgain => 'Перепроверить';

  @override
  String get pendingRepaymentReview => 'Проверить платёж';

  @override
  String get pendingRepaymentWriting => 'Записываем платёж…';

  @override
  String get repaymentTitle => 'Погашение долга';

  @override
  String repaymentPaidTo(String amount, String name) {
    return 'Оплачено мной: $amount · получатель: $name';
  }

  @override
  String repaymentReceivedFrom(String amount, String name) {
    return 'Получено мной: $amount · плательщик: $name';
  }

  @override
  String get repaymentAmountPaid => 'Уплаченная сумма';

  @override
  String get repaymentAmountReceived => 'Полученная сумма';

  @override
  String repaymentCurrentDebt(String amount) {
    return 'Текущий долг: $amount';
  }

  @override
  String get repaymentNoMoneySent =>
      'Bagatelle записывает платёж, но не переводит деньги.';

  @override
  String repaymentRemainingBeforeRecalculation(String amount) {
    return 'Остаток до пересчёта долгов группы: $amount.';
  }

  @override
  String repaymentExcessBeforeRecalculation(String amount) {
    return 'Сумма превышает этот платёж на $amount до пересчёта долгов группы.';
  }

  @override
  String repaymentConfirmExcess(String amount) {
    return 'Подтвердить переплату $amount';
  }

  @override
  String repaymentConfirmChangedDebt(String amount) {
    return 'Подтвердить обновлённый долг $amount';
  }

  @override
  String get repaymentConfirmExcessFirst =>
      'Подтверди переплату, чтобы продолжить.';

  @override
  String get previousProofLightning => 'Доказательство Lightning';

  @override
  String get previousProofSharedReference => 'Общая ссылка Bitcoin';

  @override
  String get previousProofExternal => 'Внешняя квитанция';

  @override
  String get previousProofPrivateReference => 'Личная ссылка Bitcoin';

  @override
  String get previousProofChoose =>
      'Реши, что делать с предыдущим доказательством.';

  @override
  String get previousProofEnterReplacement =>
      'Введи новое действительное доказательство.';

  @override
  String previousProofType(String type) {
    return 'Предыдущее доказательство: $type';
  }

  @override
  String previousProofKept(String type) {
    return 'Доказательство сохранено: $type';
  }

  @override
  String get previousProofWillReplace =>
      'Новое доказательство заменит предыдущее.';

  @override
  String get previousProofWillRemove => 'Доказательство не будет приложено.';

  @override
  String get previousProofPaymentChanged =>
      'Сумма или способ оплаты изменились. Проверь доказательство.';

  @override
  String get previousProofKeep => 'Оставить';

  @override
  String get previousProofReplace => 'Заменить';

  @override
  String get previousProofRemove => 'Убрать';

  @override
  String get previousProofNew => 'Новое доказательство';

  @override
  String get repaymentEvidence => 'Доказательство платежа';

  @override
  String get repaymentRecordAction => 'Записать платёж';

  @override
  String get repaymentNoLinkedRequest => 'Нет связанного запроса.';

  @override
  String get repaymentNewDeclaration => 'Новое заявление';

  @override
  String repaymentRequestDebt(String amount, String name) {
    return 'Запросить $amount · должник: $name';
  }

  @override
  String get repaymentRequestWaitForBalance =>
      'Прежде чем запросить эту сумму, дождись записи или отмены платежа.';

  @override
  String get repaymentRequestBlocked =>
      'Платёж по этому долгу ещё не учтён. Запиши или отмени его перед запросом.';

  @override
  String get repaymentRequestAmount => 'Сумма запроса';

  @override
  String repaymentRequestHeading(String amount, String name) {
    return 'Запрос на $amount · должник: $name';
  }

  @override
  String repaymentReminderText(String amount, String name, String group) {
    return '$name, твой долг передо мной — $amount ($group).';
  }

  @override
  String get repaymentCopyReminder => 'Скопировать напоминание';

  @override
  String get repaymentShareReminder => 'Поделиться напоминанием';

  @override
  String get repaymentBackToRecord => 'Записать полученный платёж';

  @override
  String get repaymentReminderNotice =>
      'Напоминание не записывает и не отправляет платёж.';

  @override
  String get repaymentViewRequest => 'Открыть запрос';

  @override
  String get repaymentReminderUnavailable =>
      'Напоминание должно соответствовать текущему долгу.';

  @override
  String pendingRepaymentPaidTo(String amount, String name) {
    return '$amount уплачено · получатель: $name';
  }

  @override
  String pendingRepaymentReceivedFrom(String amount, String name) {
    return '$amount получено · плательщик: $name';
  }

  @override
  String get pendingRepaymentMaximum => 'макс. 8 с';

  @override
  String pendingRepaymentGroup(String group) {
    return 'Группа: $group';
  }

  @override
  String get pendingRepaymentWaiting => 'В ожидании';

  @override
  String get tricountImport => 'Импортировать Tricount';

  @override
  String get tricountWeb =>
      'Импорт из Tricount доступен в мобильном приложении, но не в браузере.';

  @override
  String get tricountPersistent => 'Для импорта нужно постоянное хранилище.';

  @override
  String get tricountLink => 'Ссылка для доступа к Tricount';

  @override
  String get tricountInvalid =>
      'Ссылка не распознана. Вставь ссылку для доступа к Tricount.';

  @override
  String get tricountPrivacy => 'Перед открытием ссылки';

  @override
  String get tricountPrivacyBody =>
      'Tricount увидит ссылку и твой IP-адрес. Bagatelle не передаёт Tricount ни твои данные профиля в Bagatelle, ни данные новой группы и не сохраняет ссылку.';

  @override
  String get tricountCopyOnly =>
      'Разовая копия в новой группе. Оригинал не изменится, новые записи не переносятся. Фото и вложения не копируются.';

  @override
  String get tricountRead => 'Прочитать Tricount';

  @override
  String get tricountFetching => 'Читаем Tricount…';

  @override
  String get tricountOffline => 'Нет подключения к интернету';

  @override
  String get tricountTimeout => 'Tricount слишком долго отвечает';

  @override
  String get tricountRefused => 'Ссылка отклонена или не найдена';

  @override
  String get tricountAppVersionRefused =>
      'Tricount больше не поддерживает эту версию импорта. Обнови Bagatelle.';

  @override
  String get tricountCurrency => 'Валюта не поддерживается';

  @override
  String get tricountUnreadable => 'Не удалось прочитать формат Tricount';

  @override
  String get tricountChangeLink => 'Изменить ссылку';

  @override
  String get tricountRetry => 'Попробовать снова';

  @override
  String get tricountCancel => 'Отмена';

  @override
  String get tricountClose => 'Закрыть';

  @override
  String get tricountPreview => 'Предпросмотр импорта';

  @override
  String get tricountOnePerson =>
      'Пусть один участник импортирует Tricount, а затем пригласит остальных.';

  @override
  String get tricountRepaymentsIncluded =>
      'Уже сделанные переводы в счёт долга учитываются.';

  @override
  String tricountIncomplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count строки не будут импортированы.',
      many: '$count строк не будут импортированы.',
      few: '$count строки не будут импортированы.',
      one: '$count строка не будет импортирована.',
    );
    return '$_temp0 Балансы неполные.';
  }

  @override
  String get tricountUnconfirmed =>
      'Формат перевода в счёт долга или дохода не поддерживается.';

  @override
  String get tricountInactive => 'Неактивная строка не импортирована.';

  @override
  String get tricountUnreadableRow => 'Нечитаемая строка не импортирована.';

  @override
  String get tricountLimits =>
      'Этот Tricount превышает ограничения импорта Bagatelle.';

  @override
  String get tricountEmpty =>
      'Нет расходов для копирования. Можно создать группу с её участниками.';

  @override
  String get tricountChoose => 'Выбрать, кто я';

  @override
  String get tricountCreate => 'Создать новую группу';

  @override
  String get tricountCreating => 'Создаём группу…';

  @override
  String get tricountCanCancel => 'Подготовку ещё можно отменить.';

  @override
  String get tricountCommitting => 'Сохраняем группу. Отменить уже нельзя.';

  @override
  String get tricountUnknown =>
      'Не удалось подтвердить создание группы. Проверь список групп, прежде чем повторить попытку.';

  @override
  String get tricountFailed => 'Группа не создана.';

  @override
  String get tricountDone => 'Группа импортирована';

  @override
  String get tricountAuthored =>
      'Импортированные расходы отображаются как добавленные тобой.';

  @override
  String get tricountOriginal => 'Исходный Tricount остаётся доступным.';

  @override
  String tricountSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count строки пропущено.',
      many: '$count строк пропущено.',
      few: '$count строки пропущены.',
      one: '$count строка пропущена.',
    );
    return '$_temp0 Балансы неполные.';
  }

  @override
  String get tricountLabels =>
      'Некоторые названия или имена изменены; суммы не изменились.';

  @override
  String get tricountOpen => 'Открыть группу';

  @override
  String get tricountUnofficial =>
      'Доступ неофициальный и может перестать работать.';

  @override
  String get tricountPartialBalances => 'Неполные балансы';

  @override
  String get tricountBalances => 'Балансы после импорта';

  @override
  String get tricountCompare =>
      'Сравни эти суммы с итоговыми балансами в Tricount.';

  @override
  String get tricountZero => 'Все балансы равны нулю.';

  @override
  String get tricountHomonyms =>
      'У участников с одинаковыми именами в новой группе будут разные имена.';

  @override
  String get tricountNoGroup => 'Ни группа, ни расходы не были сохранены.';

  @override
  String get tricountInvite => 'Пригласить участников';

  @override
  String tricountSourceRow(int index) {
    return 'Строка $index';
  }

  @override
  String tricountToCopy(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members участника',
      many: '$members участников',
      few: '$members участника',
      one: '$members участник',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows строки для копирования',
      many: '$rows строк для копирования',
      few: '$rows строки для копирования',
      one: '$rows строка для копирования',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String tricountCopied(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members участника',
      many: '$members участников',
      few: '$members участника',
      one: '$members участник',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows строки скопировано',
      many: '$rows строк скопировано',
      few: '$rows строки скопированы',
      one: '$rows строка скопирована',
    );
    return '$_temp0 · $_temp1';
  }
}
