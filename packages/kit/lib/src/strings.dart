import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show immutable;

import 'entry.dart' show KitSplitMode;
import 'icons.dart' show KitCategoryKind;

/// Typed, immutable UI string catalog for `packages/kit` across 6 locales:
/// `fr` (default), `es`, `ru`, `uk`, `hy`, `en`.
@immutable
final class KitStrings {
  const KitStrings._({
    required this.languageCode,
    required this.decimalSeparator,
    required this.groupSeparator,
    required this.busyValue,
    required this.close,
    required this.back,
    required this.dismissNotification,
    required this.exitDemo,
    required this.menu,
    required this.balancesTab,
    required this.expensesTab,
    required this.newExpenseButton,
    required this.addExpenseLabel,
    required this.switchToPaperTheme,
    required this.switchToOledTheme,
    required this.durabilityTemporary,
    required this.durabilityTemporaryHint,
    required this.durabilitySavedLocally,
    required this.durabilityRelayed,
    required this.durabilitySyncedWithPeers,
    required this.durabilityBackupExported,
    required this.expenseDateTitle,
    required this.today,
    required this.todayShort,
    required this.yesterday,
    required this.previousMonth,
    required this.nextMonth,
    required this.monthNames,
    required this.weekdayHeaders,
    required this.allCategories,
    required this.categoryGeneral,
    required this.categoryFood,
    required this.categoryGroceries,
    required this.categoryLodging,
    required this.categoryTransport,
    required this.categoryActivity,
    required this.categoryShopping,
    required this.categoryEntertainment,
    required this.groupTotal,
    required this.myShare,
    required this.yourStaySharePrefix,
    required this.whatIfKeptInBitcoin,
    required this.timeTravelDisclaimer,
    required this.atTimeOfExpense,
    required this.valueToday,
    required this.deltaSuffix,
    required this.redactedTitle,
    required this.advanceTag,
    required this.refundTag,
    required this.verificationUnverifiedRef,
    required this.verificationPreimageVerified,
    required this.verificationPayeeConfirmed,
    required this.verificationContested,
    required this.searchExpensePlaceholder,
    required this.search,
    required this.clearSearch,
    required this.allParticipants,
    required this.groupInvitation,
    required this.localLinkWarning,
    required this.copyLink,
    required this.textSummaryTitle,
    required this.shareSummary,
    required this.qrUnavailable,
    required this.nothingToSettle,
    required this.provisionalBalances,
    required this.awaitingConfirmation,
    required this.allSettled,
    required this.previousParticipant,
    required this.nextParticipant,
    required this.whyThisAmount,
    required this.included,
    required this.excluded,
    required this.excludedCap,
    required this.iPaid,
    required this.iReceived,
    required this.iSettled,
    required this.markAsPaid,
    required this.openRequestPrefix,
    required this.request,
    required this.detailsOrBitcoin,
    required this.copyOrShareReminder,
    required this.defaultRecordError,
    required this.enterPositiveAmount,
    required this.confirmOverpaymentBeforeRecording,
    required this.chooseValidEvidenceType,
    required this.switchToBtc,
    required this.switchToSats,
    required this.showInBtc,
    required this.showInSats,
    required this.amountAlreadySettled,
    required this.remainingDuePrefix,
    required this.overpaymentPrefix,
    required this.overpaymentSuffix,
    required this.confirmOverpayment,
    required this.bitcoinAndEvidenceOptions,
    required this.inSatsAtCurrentRate,
    required this.fetchingCurrentRate,
    required this.evidenceToSpecify,
    required this.attachEvidence,
    required this.evidenceOptional,
    required this.preimageVerified,
    required this.preimage,
    required this.paymentHash,
    required this.txid,
    required this.enterInvoiceOrHashThenPreimage,
    required this.shareTxidWithGroup,
    required this.provisionalOfflineRate,
    required this.frozenRateApprox,
    required this.splitEqual,
    required this.splitParts,
    required this.splitExactAmounts,
    required this.splitPercentages,
    required this.defaultPayerYou,
    required this.addButton,
    required this.chooseBeneficiary,
    required this.chooseAtLeastOneParticipant,
    required this.expenseKindExpense,
    required this.expenseKindAdvance,
    required this.expenseKindRefund,
    required this.expenseKindPickerTitle,
    required this.forNobody,
    required this.forEveryone,
    required this.editExpenseTitle,
    required this.newExpenseTitle,
    required this.amountInSatsTapToBtc,
    required this.amountInBtcTapToSats,
    required this.whatWasIt,
    required this.toWhom,
    required this.optionsAndSplitTitle,
    required this.remainingToSplitPrefix,
    required this.totalPercentDefault,
    required this.nobodyShares,
    required this.noneParticipants,
    required this.addParticipant,
    required this.pasteBolt11,
    required this.apply,
    required this.backspaceKey,
    required this.decimalKey,
  });

  const KitStrings.fr()
    : this._(
        languageCode: 'fr',
        decimalSeparator: ',',
        groupSeparator: '\u202F',
        busyValue: 'En cours…',
        close: 'Fermer',
        back: 'Retour',
        dismissNotification: 'Fermer la notification',
        exitDemo: '← Quitter la démo',
        menu: 'Menu',
        balancesTab: 'Soldes',
        expensesTab: 'Dépenses',
        newExpenseButton: '+ Nouvelle dépense',
        addExpenseLabel: 'Ajouter une dépense',
        switchToPaperTheme: 'Activer le thème Paper',
        switchToOledTheme: 'Activer le thème OLED',
        durabilityTemporary: 'Session temporaire',
        durabilityTemporaryHint:
            'Fermer cet onglet peut faire perdre les données.',
        durabilitySavedLocally: 'Enregistré sur cet appareil',
        durabilityRelayed: 'Relayé',
        durabilitySyncedWithPeers: 'Synchronisé avec les pairs',
        durabilityBackupExported: 'Sauvegarde exportée',
        expenseDateTitle: 'Date de la dépense',
        today: 'Aujourd’hui',
        todayShort: "Aujourd'hui",
        yesterday: 'Hier',
        previousMonth: 'Mois précédent',
        nextMonth: 'Mois suivant',
        monthNames: const [
          'Janvier',
          'Février',
          'Mars',
          'Avril',
          'Mai',
          'Juin',
          'Juillet',
          'Août',
          'Septembre',
          'Octobre',
          'Novembre',
          'Décembre',
        ],
        weekdayHeaders: const ['Lu', 'Ma', 'Me', 'Je', 'Ve', 'Sa', 'Di'],
        allCategories: 'Toutes',
        categoryGeneral: 'Général',
        categoryFood: 'Resto / Bar',
        categoryGroceries: 'Courses',
        categoryLodging: 'Logement',
        categoryTransport: 'Transport',
        categoryActivity: 'Activité',
        categoryShopping: 'Achats',
        categoryEntertainment: 'Sorties',
        groupTotal: 'Total du groupe',
        myShare: 'Ma part',
        yourStaySharePrefix: 'Ta part du séjour · ',
        whatIfKeptInBitcoin: 'Et si gardé en bitcoin',
        timeTravelDisclaimer: 'Hypothèse · n’affecte pas les soldes',
        atTimeOfExpense: 'Au moment de la dépense',
        valueToday: 'Valeur aujourd’hui',
        deltaSuffix: ' d’écart',
        redactedTitle: '[Libellé purgé]',
        advanceTag: ' · Avance',
        refundTag: ' · Remboursement',
        verificationUnverifiedRef: 'Réf.',
        verificationPreimageVerified: 'Preimage vérifiée',
        verificationPayeeConfirmed: 'Confirmé',
        verificationContested: 'Contesté',
        searchExpensePlaceholder: 'Rechercher une dépense…',
        search: 'Rechercher',
        clearSearch: 'Effacer la recherche',
        allParticipants: 'Tous',
        groupInvitation: 'Invitation au groupe',
        localLinkWarning:
            'Lien local non sécurisé : ouvrez-le sur le même réseau.',
        copyLink: 'Copier le lien',
        textSummaryTitle: 'Résumé texte (WhatsApp / Signal)',
        shareSummary: 'Partager le résumé',
        qrUnavailable: 'QR indisponible · copie le lien',
        nothingToSettle: 'Rien à régler',
        provisionalBalances: 'Soldes provisoires',
        awaitingConfirmation: 'Réception à confirmer',
        allSettled: 'On est quittes.',
        previousParticipant: 'Participant précédent',
        nextParticipant: 'Participant suivant',
        whyThisAmount: 'Pourquoi ce montant ?',
        included: 'inclus',
        excluded: 'exclu',
        excludedCap: 'Exclu',
        iPaid: "J'ai payé",
        iReceived: "J'ai reçu",
        iSettled: "J'ai réglé",
        markAsPaid: 'Marquer comme payé',
        openRequestPrefix: 'Demande ouverte · ',
        request: 'Demander',
        detailsOrBitcoin: 'Détails / Bitcoin',
        copyOrShareReminder: 'Copier / partager un rappel',
        defaultRecordError: 'Vérifie le montant et la preuve.',
        enterPositiveAmount: 'Saisis un montant supérieur à 0',
        confirmOverpaymentBeforeRecording:
            'Confirme le sur-paiement avant d’enregistrer.',
        chooseValidEvidenceType: 'Choisis un type de preuve valide.',
        switchToBtc: 'Basculer en BTC',
        switchToSats: 'Basculer en sats',
        showInBtc: 'Afficher en BTC',
        showInSats: 'Afficher en sats',
        amountAlreadySettled: 'Montant déjà réglé',
        remainingDuePrefix: 'Reste dû : ',
        overpaymentPrefix: 'Sur-paiement de ',
        overpaymentSuffix: ' (inversera la dette)',
        confirmOverpayment: 'Confirmer ce sur-paiement',
        bitcoinAndEvidenceOptions: 'Options Bitcoin & Preuve (optionnel)',
        inSatsAtCurrentRate: 'En sats · Au cours actuel',
        fetchingCurrentRate: 'Recherche du taux actuel…',
        evidenceToSpecify: 'Preuve à préciser',
        attachEvidence: 'Joindre une preuve',
        evidenceOptional: 'Preuve (optionnelle)',
        preimageVerified: 'Préimage vérifiée',
        preimage: 'Préimage',
        paymentHash: 'Hash de paiement',
        txid: 'Txid',
        enterInvoiceOrHashThenPreimage:
            'Saisissez la facture ou le hash de paiement, puis la préimage.',
        shareTxidWithGroup: 'Partager txid avec le groupe',
        provisionalOfflineRate: 'Taux provisoire hors-ligne',
        frozenRateApprox: 'Cours figé, environ',
        splitEqual: 'Équitablement',
        splitParts: 'En parts',
        splitExactAmounts: 'Montants',
        splitPercentages: '%',
        defaultPayerYou: 'toi',
        addButton: 'Ajouter',
        chooseBeneficiary: 'Choisis un destinataire',
        chooseAtLeastOneParticipant: 'Choisis au moins un participant',
        expenseKindExpense: 'Dépense',
        expenseKindAdvance: 'Avance à un ami',
        expenseKindRefund: 'Remboursement reçu',
        expenseKindPickerTitle: 'Type de dépense',
        forNobody: 'Pour personne',
        forEveryone: 'Pour tous',
        editExpenseTitle: 'Modifier la dépense',
        newExpenseTitle: 'Nouvelle dépense',
        amountInSatsTapToBtc: 'Montant en sats — toucher pour basculer en BTC',
        amountInBtcTapToSats: 'Montant en BTC — toucher pour basculer en sats',
        whatWasIt: 'C’était quoi ?',
        toWhom: 'À qui ? ›',
        optionsAndSplitTitle: 'Options & Répartition',
        remainingToSplitPrefix: 'Reste à répartir : ',
        totalPercentDefault: 'Total : 100 %',
        nobodyShares: 'Personne ne partage',
        noneParticipants: 'Aucun',
        addParticipant: '+ Ajouter un participant',
        pasteBolt11: 'Coller BOLT11',
        apply: 'Appliquer',
        backspaceKey: 'Effacer',
        decimalKey: 'Virgule',
      );

  const KitStrings.es()
    : this._(
        languageCode: 'es',
        decimalSeparator: ',',
        groupSeparator: '.',
        busyValue: 'En curso…',
        close: 'Cerrar',
        back: 'Volver',
        dismissNotification: 'Cerrar notificación',
        exitDemo: '← Salir de la demo',
        menu: 'Menú',
        balancesTab: 'Saldos',
        expensesTab: 'Gastos',
        newExpenseButton: '+ Nuevo gasto',
        addExpenseLabel: 'Añadir gasto',
        switchToPaperTheme: 'Activar el tema Paper',
        switchToOledTheme: 'Activar el tema OLED',
        durabilityTemporary: 'Sesión temporal',
        durabilityTemporaryHint:
            'Cerrar esta pestaña puede hacer perder los datos.',
        durabilitySavedLocally: 'Guardado en este dispositivo',
        durabilityRelayed: 'Retransmitido',
        durabilitySyncedWithPeers: 'Sincronizado con los pares',
        durabilityBackupExported: 'Copia exportada',
        expenseDateTitle: 'Fecha del gasto',
        today: 'Hoy',
        todayShort: 'Hoy',
        yesterday: 'Ayer',
        previousMonth: 'Mes anterior',
        nextMonth: 'Mes siguiente',
        monthNames: const [
          'Enero',
          'Febrero',
          'Marzo',
          'Abril',
          'Mayo',
          'Junio',
          'Julio',
          'Agosto',
          'Septiembre',
          'Octubre',
          'Noviembre',
          'Diciembre',
        ],
        weekdayHeaders: const ['L', 'M', 'X', 'J', 'V', 'S', 'D'],
        allCategories: 'Todas',
        categoryGeneral: 'General',
        categoryFood: 'Resto / Bar',
        categoryGroceries: 'Supermercado',
        categoryLodging: 'Alojamiento',
        categoryTransport: 'Transporte',
        categoryActivity: 'Actividad',
        categoryShopping: 'Compras',
        categoryEntertainment: 'Ocio',
        groupTotal: 'Total del grupo',
        myShare: 'Mi parte',
        yourStaySharePrefix: 'Tu parte del viaje · ',
        whatIfKeptInBitcoin: '¿Y si se guardara en bitcoin?',
        timeTravelDisclaimer: 'Hipótesis · no afecta a los saldos',
        atTimeOfExpense: 'En el momento del gasto',
        valueToday: 'Valor hoy',
        deltaSuffix: ' de diferencia',
        redactedTitle: '[Descripción borrada]',
        advanceTag: ' · Adelanto',
        refundTag: ' · Reembolso',
        verificationUnverifiedRef: 'Ref.',
        verificationPreimageVerified: 'Preimagen verificada',
        verificationPayeeConfirmed: 'Confirmado',
        verificationContested: 'Impugnado',
        searchExpensePlaceholder: 'Buscar un gasto…',
        search: 'Buscar',
        clearSearch: 'Borrar búsqueda',
        allParticipants: 'Todos',
        groupInvitation: 'Invitación al grupo',
        localLinkWarning: 'Enlace local no seguro: ábrelo en la misma red.',
        copyLink: 'Copiar enlace',
        textSummaryTitle: 'Resumen de texto (WhatsApp / Signal)',
        shareSummary: 'Compartir resumen',
        qrUnavailable: 'QR no disponible · copia el enlace',
        nothingToSettle: 'Nada que liquidar',
        provisionalBalances: 'Saldos provisionales',
        awaitingConfirmation: 'Recepción por confirmar',
        allSettled: 'Estamos en paz.',
        previousParticipant: 'Participante anterior',
        nextParticipant: 'Participante siguiente',
        whyThisAmount: '¿Por qué este importe?',
        included: 'incluido',
        excluded: 'excluido',
        excludedCap: 'Excluido',
        iPaid: 'He pagado',
        iReceived: 'He recibido',
        iSettled: 'He liquidado',
        markAsPaid: 'Marcar como pagado',
        openRequestPrefix: 'Solicitud abierta · ',
        request: 'Solicitar',
        detailsOrBitcoin: 'Detalles / Bitcoin',
        copyOrShareReminder: 'Copiar / compartir recordatorio',
        defaultRecordError: 'Revisa el importe y la prueba.',
        enterPositiveAmount: 'Introduce un importe mayor que 0',
        confirmOverpaymentBeforeRecording:
            'Confirma el pago en exceso antes de guardar.',
        chooseValidEvidenceType: 'Elige un tipo de prueba válido.',
        switchToBtc: 'Cambiar a BTC',
        switchToSats: 'Cambiar a sats',
        showInBtc: 'Mostrar en BTC',
        showInSats: 'Mostrar en sats',
        amountAlreadySettled: 'Importe ya liquidado',
        remainingDuePrefix: 'Pendiente: ',
        overpaymentPrefix: 'Pago en exceso de ',
        overpaymentSuffix: ' (invertirá la deuda)',
        confirmOverpayment: 'Confirmar este pago en exceso',
        bitcoinAndEvidenceOptions: 'Opciones de Bitcoin y prueba (opcional)',
        inSatsAtCurrentRate: 'En sats · Al tipo actual',
        fetchingCurrentRate: 'Buscando tipo actual…',
        evidenceToSpecify: 'Prueba por precisar',
        attachEvidence: 'Adjuntar prueba',
        evidenceOptional: 'Prueba (opcional)',
        preimageVerified: 'Preimagen verificada',
        preimage: 'Preimagen',
        paymentHash: 'Hash de pago',
        txid: 'Txid',
        enterInvoiceOrHashThenPreimage:
            'Introduce la factura o el hash de pago, y luego la preimagen.',
        shareTxidWithGroup: 'Compartir txid con el grupo',
        provisionalOfflineRate: 'Tipo provisional sin conexión',
        frozenRateApprox: 'Tipo fijado, aproximadamente',
        splitEqual: 'Equitativamente',
        splitParts: 'Por partes',
        splitExactAmounts: 'Importes',
        splitPercentages: '%',
        defaultPayerYou: 'tú',
        addButton: 'Añadir',
        chooseBeneficiary: 'Elige un destinatario',
        chooseAtLeastOneParticipant: 'Elige al menos un participante',
        expenseKindExpense: 'Gasto',
        expenseKindAdvance: 'Adelanto a un amigo',
        expenseKindRefund: 'Reembolso recibido',
        expenseKindPickerTitle: 'Tipo de gasto',
        forNobody: 'Para nadie',
        forEveryone: 'Para todos',
        editExpenseTitle: 'Editar gasto',
        newExpenseTitle: 'Nuevo gasto',
        amountInSatsTapToBtc: 'Importe en sats — toca para cambiar a BTC',
        amountInBtcTapToSats: 'Importe en BTC — toca para cambiar a sats',
        whatWasIt: '¿Qué fue?',
        toWhom: '¿Para quién? ›',
        optionsAndSplitTitle: 'Opciones y reparto',
        remainingToSplitPrefix: 'Falta repartir: ',
        totalPercentDefault: 'Total: 100 %',
        nobodyShares: 'Nadie participa',
        noneParticipants: 'Ninguno',
        addParticipant: '+ Añadir participante',
        pasteBolt11: 'Pegar BOLT11',
        apply: 'Aplicar',
        backspaceKey: 'Borrar',
        decimalKey: 'Coma',
      );

  const KitStrings.ru()
    : this._(
        languageCode: 'ru',
        decimalSeparator: ',',
        groupSeparator: '\u202F',
        busyValue: 'Выполняется…',
        close: 'Закрыть',
        back: 'Назад',
        dismissNotification: 'Закрыть уведомление',
        exitDemo: '← Выйти из демо',
        menu: 'Меню',
        balancesTab: 'Балансы',
        expensesTab: 'Расходы',
        newExpenseButton: '+ Новый расход',
        addExpenseLabel: 'Добавить расход',
        switchToPaperTheme: 'Включить тему Paper',
        switchToOledTheme: 'Включить тему OLED',
        durabilityTemporary: 'Временная сессия',
        durabilityTemporaryHint:
            'Закрытие этой вкладки может привести к потере данных.',
        durabilitySavedLocally: 'Сохранено на устройстве',
        durabilityRelayed: 'Отправлено через релей',
        durabilitySyncedWithPeers: 'Синхронизировано с участниками',
        durabilityBackupExported: 'Резервная копия экспортирована',
        expenseDateTitle: 'Дата расхода',
        today: 'Сегодня',
        todayShort: 'Сегодня',
        yesterday: 'Вчера',
        previousMonth: 'Предыдущий месяц',
        nextMonth: 'Следующий месяц',
        monthNames: const [
          'Январь',
          'Февраль',
          'Март',
          'Апрель',
          'Май',
          'Июнь',
          'Июль',
          'Август',
          'Сентябрь',
          'Октябрь',
          'Ноябрь',
          'Декабрь',
        ],
        weekdayHeaders: const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'],
        allCategories: 'Все',
        categoryGeneral: 'Общее',
        categoryFood: 'Еда / Бар',
        categoryGroceries: 'Продукты',
        categoryLodging: 'Жильё',
        categoryTransport: 'Транспорт',
        categoryActivity: 'Активности',
        categoryShopping: 'Покупки',
        categoryEntertainment: 'Досуг',
        groupTotal: 'Всего по группе',
        myShare: 'Моя доля',
        yourStaySharePrefix: 'Твоя доля поездки · ',
        whatIfKeptInBitcoin: 'А если бы в биткоине',
        timeTravelDisclaimer: 'Гипотеза · не влияет на балансы',
        atTimeOfExpense: 'На момент расхода',
        valueToday: 'Стоимость сегодня',
        deltaSuffix: ' разница',
        redactedTitle: '[Описание удалено]',
        advanceTag: ' · Перевод',
        refundTag: ' · Возврат',
        verificationUnverifiedRef: 'Ссыл.',
        verificationPreimageVerified: 'Прообраз проверен',
        verificationPayeeConfirmed: 'Подтверждено',
        verificationContested: 'Оспорено',
        searchExpensePlaceholder: 'Поиск расхода…',
        search: 'Поиск',
        clearSearch: 'Очистить поиск',
        allParticipants: 'Все',
        groupInvitation: 'Приглашение в группу',
        localLinkWarning:
            'Незащищённая локальная ссылка: откройте её в той же сети.',
        copyLink: 'Копировать ссылку',
        textSummaryTitle: 'Текстовая сводка (WhatsApp / Signal)',
        shareSummary: 'Поделиться сводкой',
        qrUnavailable: 'QR недоступен · скопируйте ссылку',
        nothingToSettle: 'Нечего рассчитывать',
        provisionalBalances: 'Предварительные балансы',
        awaitingConfirmation: 'Ожидает подтверждения',
        allSettled: 'Все в расчёте.',
        previousParticipant: 'Предыдущий участник',
        nextParticipant: 'Следующий участник',
        whyThisAmount: 'Откуда эта сумма?',
        included: 'включён',
        excluded: 'исключён',
        excludedCap: 'Исключён',
        iPaid: 'Я заплатил',
        iReceived: 'Я получил',
        iSettled: 'Я рассчитался',
        markAsPaid: 'Отметить оплаченным',
        openRequestPrefix: 'Открытый запрос · ',
        request: 'Запросить',
        detailsOrBitcoin: 'Детали / Bitcoin',
        copyOrShareReminder: 'Скопировать / отправить напоминание',
        defaultRecordError: 'Проверь сумму и подтверждение.',
        enterPositiveAmount: 'Введи сумму больше 0',
        confirmOverpaymentBeforeRecording:
            'Подтверди переплату перед сохранением.',
        chooseValidEvidenceType: 'Выбери корректный тип подтверждения.',
        switchToBtc: 'Переключить на BTC',
        switchToSats: 'Переключить на sats',
        showInBtc: 'Показать в BTC',
        showInSats: 'Показать в sats',
        amountAlreadySettled: 'Уже оплаченная сумма',
        remainingDuePrefix: 'Осталось: ',
        overpaymentPrefix: 'Переплата ',
        overpaymentSuffix: ' (долг перейдёт в обратную сторону)',
        confirmOverpayment: 'Подтвердить переплату',
        bitcoinAndEvidenceOptions: 'Опции Bitcoin и подтверждение',
        inSatsAtCurrentRate: 'В sats · По текущему курсу',
        fetchingCurrentRate: 'Получение текущего курса…',
        evidenceToSpecify: 'Уточнить подтверждение',
        attachEvidence: 'Прикрепить подтверждение',
        evidenceOptional: 'Подтверждение (необязательно)',
        preimageVerified: 'Прообраз проверен',
        preimage: 'Прообраз',
        paymentHash: 'Хэш платежа',
        txid: 'Txid',
        enterInvoiceOrHashThenPreimage:
            'Введи инвойс или хэш платежа, затем прообраз.',
        shareTxidWithGroup: 'Поделиться txid с группой',
        provisionalOfflineRate: 'Предварительный офлайн-курс',
        frozenRateApprox: 'Зафиксированный курс, около',
        splitEqual: 'Поровну',
        splitParts: 'Долями',
        splitExactAmounts: 'Суммами',
        splitPercentages: '%',
        defaultPayerYou: 'ты',
        addButton: 'Добавить',
        chooseBeneficiary: 'Выбери получателя',
        chooseAtLeastOneParticipant: 'Выбери хотя бы одного участника',
        expenseKindExpense: 'Расход',
        expenseKindAdvance: 'Перевод другу',
        expenseKindRefund: 'Полученный возврат',
        expenseKindPickerTitle: 'Тип расхода',
        forNobody: 'Ни для кого',
        forEveryone: 'На всех',
        editExpenseTitle: 'Изменить расход',
        newExpenseTitle: 'Новый расход',
        amountInSatsTapToBtc: 'Сумма в sats — нажми для BTC',
        amountInBtcTapToSats: 'Сумма в BTC — нажми для sats',
        whatWasIt: 'За что?',
        toWhom: 'Кому? ›',
        optionsAndSplitTitle: 'Опции и деление',
        remainingToSplitPrefix: 'Осталось распределить: ',
        totalPercentDefault: 'Итого: 100 %',
        nobodyShares: 'Никто не участвует',
        noneParticipants: 'Никого',
        addParticipant: '+ Добавить участника',
        pasteBolt11: 'Вставить BOLT11',
        apply: 'Применить',
        backspaceKey: 'Стереть',
        decimalKey: 'Запятая',
      );

  const KitStrings.uk()
    : this._(
        languageCode: 'uk',
        decimalSeparator: ',',
        groupSeparator: '\u202F',
        busyValue: 'Виконується…',
        close: 'Закрити',
        back: 'Назад',
        dismissNotification: 'Закрити сповіщення',
        exitDemo: '← Вийти з демо',
        menu: 'Меню',
        balancesTab: 'Баланси',
        expensesTab: 'Витрати',
        newExpenseButton: '+ Нова витрата',
        addExpenseLabel: 'Додати витрату',
        switchToPaperTheme: 'Увімкнути тему Paper',
        switchToOledTheme: 'Увімкнути тему OLED',
        durabilityTemporary: 'Тимчасова сесія',
        durabilityTemporaryHint:
            'Закриття цієї вкладки може призвести до втрати даних.',
        durabilitySavedLocally: 'Збережено на пристрої',
        durabilityRelayed: 'Надіслано через релей',
        durabilitySyncedWithPeers: 'Синхронізовано з учасниками',
        durabilityBackupExported: 'Резервну копію експортовано',
        expenseDateTitle: 'Дата витрати',
        today: 'Сьогодні',
        todayShort: 'Сьогодні',
        yesterday: 'Вчора',
        previousMonth: 'Попередній місяць',
        nextMonth: 'Наступний місяць',
        monthNames: const [
          'Січень',
          'Лютий',
          'Березень',
          'Квітень',
          'Травень',
          'Червень',
          'Липень',
          'Серпень',
          'Вересень',
          'Жовтень',
          'Листопад',
          'Грудень',
        ],
        weekdayHeaders: const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Нд'],
        allCategories: 'Усі',
        categoryGeneral: 'Загальне',
        categoryFood: 'Їжа / Бар',
        categoryGroceries: 'Продукти',
        categoryLodging: 'Житло',
        categoryTransport: 'Транспорт',
        categoryActivity: 'Активності',
        categoryShopping: 'Покупки',
        categoryEntertainment: 'Дозвілля',
        groupTotal: 'Усього по групі',
        myShare: 'Моя частка',
        yourStaySharePrefix: 'Твоя частка поїздки · ',
        whatIfKeptInBitcoin: 'А якби в біткоїні',
        timeTravelDisclaimer: 'Гіпотеза · не впливає на баланси',
        atTimeOfExpense: 'На момент витрати',
        valueToday: 'Вартість сьогодні',
        deltaSuffix: ' різниця',
        redactedTitle: '[Опис видалено]',
        advanceTag: ' · Переказ',
        refundTag: ' · Повернення',
        verificationUnverifiedRef: 'Посил.',
        verificationPreimageVerified: 'Прообраз перевірено',
        verificationPayeeConfirmed: 'Підтверджено',
        verificationContested: 'Оскаржено',
        searchExpensePlaceholder: 'Пошук витрати…',
        search: 'Пошук',
        clearSearch: 'Очистити пошук',
        allParticipants: 'Усі',
        groupInvitation: 'Запрошення до групи',
        localLinkWarning:
            'Незахищене локальне посилання: відкрийте його в тій самій мережі.',
        copyLink: 'Копіювати посилання',
        textSummaryTitle: 'Текстове зведення (WhatsApp / Signal)',
        shareSummary: 'Поділитися зведенням',
        qrUnavailable: 'QR недоступний · скопіюйте посилання',
        nothingToSettle: 'Немає чого розраховувати',
        provisionalBalances: 'Попередні баланси',
        awaitingConfirmation: 'Очікує підтвердження',
        allSettled: 'Усі в розрахунку.',
        previousParticipant: 'Попередній учасник',
        nextParticipant: 'Наступний учасник',
        whyThisAmount: 'Звідки ця сума?',
        included: 'включено',
        excluded: 'виключено',
        excludedCap: 'Виключено',
        iPaid: 'Я заплатив',
        iReceived: 'Я отримав',
        iSettled: 'Я розрахувався',
        markAsPaid: 'Позначити сплаченим',
        openRequestPrefix: 'Відкритий запит · ',
        request: 'Запитати',
        detailsOrBitcoin: 'Деталі / Bitcoin',
        copyOrShareReminder: 'Скопіювати / надіслати нагадування',
        defaultRecordError: 'Перевір суму та підтвердження.',
        enterPositiveAmount: 'Введи суму більше 0',
        confirmOverpaymentBeforeRecording:
            'Підтверди переплату перед збереженням.',
        chooseValidEvidenceType: 'Обери коректний тип підтвердження.',
        switchToBtc: 'Перемкнути на BTC',
        switchToSats: 'Перемкнути на sats',
        showInBtc: 'Показати в BTC',
        showInSats: 'Показати в sats',
        amountAlreadySettled: 'Уже сплачена сума',
        remainingDuePrefix: 'Залишилось: ',
        overpaymentPrefix: 'Переплата ',
        overpaymentSuffix: ' (борг змінить напрямок)',
        confirmOverpayment: 'Підтвердити переплату',
        bitcoinAndEvidenceOptions: 'Опції Bitcoin та підтвердження',
        inSatsAtCurrentRate: 'У sats · За поточним курсом',
        fetchingCurrentRate: 'Отримання поточного курсу…',
        evidenceToSpecify: 'Уточнити підтвердження',
        attachEvidence: 'Додати підтвердження',
        evidenceOptional: 'Підтвердження (необов’язково)',
        preimageVerified: 'Прообраз перевірено',
        preimage: 'Прообраз',
        paymentHash: 'Хеш платежу',
        txid: 'Txid',
        enterInvoiceOrHashThenPreimage:
            'Введи інвойс або хеш платежу, а потім прообраз.',
        shareTxidWithGroup: 'Поділитися txid з групою',
        provisionalOfflineRate: 'Попередній офлайн-курс',
        frozenRateApprox: 'Зафіксований курс, приблизно',
        splitEqual: 'Порівну',
        splitParts: 'Частками',
        splitExactAmounts: 'Сумами',
        splitPercentages: '%',
        defaultPayerYou: 'ти',
        addButton: 'Додати',
        chooseBeneficiary: 'Обери отримувача',
        chooseAtLeastOneParticipant: 'Обери хоча б одного учасника',
        expenseKindExpense: 'Витрата',
        expenseKindAdvance: 'Переказ другу',
        expenseKindRefund: 'Отримане повернення',
        expenseKindPickerTitle: 'Тип витрати',
        forNobody: 'Ні для кого',
        forEveryone: 'На всіх',
        editExpenseTitle: 'Змінити витрату',
        newExpenseTitle: 'Нова витрата',
        amountInSatsTapToBtc: 'Сума в sats — натисни для BTC',
        amountInBtcTapToSats: 'Сума в BTC — натисни для sats',
        whatWasIt: 'За що?',
        toWhom: 'Кому? ›',
        optionsAndSplitTitle: 'Опції та розподіл',
        remainingToSplitPrefix: 'Залишилось розподілити: ',
        totalPercentDefault: 'Разом: 100 %',
        nobodyShares: 'Ніхто не бере участі',
        noneParticipants: 'Нікого',
        addParticipant: '+ Додати учасника',
        pasteBolt11: 'Вставити BOLT11',
        apply: 'Застосувати',
        backspaceKey: 'Стерти',
        decimalKey: 'Кома',
      );

  const KitStrings.hy()
    : this._(
        languageCode: 'hy',
        decimalSeparator: ',',
        groupSeparator: '\u202F',
        busyValue: 'Ընթացքի մեջ…',
        close: 'Փակել',
        back: 'Հետ',
        dismissNotification: 'Փակել ծանուցումը',
        exitDemo: '← Դուրս գալ դեմոյից',
        menu: 'Մենյու',
        balancesTab: 'Հաշվեկշիռ',
        expensesTab: 'Ծախսեր',
        newExpenseButton: '+ Նոր ծախս',
        addExpenseLabel: 'Ավելացնել ծախս',
        switchToPaperTheme: 'Միացնել Paper թեման',
        switchToOledTheme: 'Միացնել OLED թեման',
        durabilityTemporary: 'Ժամանակավոր սեսիա',
        durabilityTemporaryHint:
            'Այս ներդիրը փակելը կարող է հանգեցնել տվյալների կորստի։',
        durabilitySavedLocally: 'Պահված է սարքում',
        durabilityRelayed: 'Փոխանցված է',
        durabilitySyncedWithPeers: 'Համաժամեցված է մասնակիցների հետ',
        durabilityBackupExported: 'Պահուստային պատճենը արտահանված է',
        expenseDateTitle: 'Ծախսի ամսաթիվ',
        today: 'Այսօր',
        todayShort: 'Այսօր',
        yesterday: 'Երեկ',
        previousMonth: 'Նախորդ ամիս',
        nextMonth: 'Հաջորդ ամիս',
        monthNames: const [
          'Հունվար',
          'Փետրվար',
          'Մարտ',
          'Ապրիլ',
          'Մայիս',
          'Հունիս',
          'Հուլիս',
          'Օգոստոս',
          'Սեպտեմբեր',
          'Հոկտեմբեր',
          'Նոյեմբեր',
          'Դեկտեմբեր',
        ],
        weekdayHeaders: const ['Երկ', 'Երք', 'Չրք', 'Հնգ', 'Ուր', 'Շբթ', 'Կիր'],
        allCategories: 'Բոլորը',
        categoryGeneral: 'Ընդհանուր',
        categoryFood: 'Սնունդ / Բար',
        categoryGroceries: 'Գնումներ',
        categoryLodging: 'Կացարան',
        categoryTransport: 'Տրանսպորտ',
        categoryActivity: 'Ակտիվություն',
        categoryShopping: 'Խանութներ',
        categoryEntertainment: 'Ժամանց',
        groupTotal: 'Խմբի ընդհանուրը',
        myShare: 'Իմ բաժինը',
        yourStaySharePrefix: 'Քո բաժինը · ',
        whatIfKeptInBitcoin: 'Եթե պահվեր բիթքոյնով',
        timeTravelDisclaimer: 'Վարկած · չի ազդում հաշվեկշռի վրա',
        atTimeOfExpense: 'Ծախսի պահին',
        valueToday: 'Արժեքն այսօր',
        deltaSuffix: ' տարբերություն',
        redactedTitle: '[Նկարագրությունը ջնջված է]',
        advanceTag: ' · Կանխավճար',
        refundTag: ' · Վերադարձ',
        verificationUnverifiedRef: 'Հղում',
        verificationPreimageVerified: 'Preimage-ը հաստատված է',
        verificationPayeeConfirmed: 'Հաստատված',
        verificationContested: 'Վիճարկված',
        searchExpensePlaceholder: 'Փնտրել ծախս…',
        search: 'Փնտրել',
        clearSearch: 'Մաքրել որոնումը',
        allParticipants: 'Բոլորը',
        groupInvitation: 'Խմբի հրավեր',
        localLinkWarning: 'Անապահով տեղական հղում՝ բացեք նույն ցանցում։',
        copyLink: 'Պատճենել հղումը',
        textSummaryTitle: 'Տեքստային ամփոփում (WhatsApp / Signal)',
        shareSummary: 'Կիսվել ամփոփումով',
        qrUnavailable: 'QR-ը հասանելի չէ · պատճենեք հղումը',
        nothingToSettle: 'Վճարելու բան չկա',
        provisionalBalances: 'Նախնական հաշվեկշիռ',
        awaitingConfirmation: 'Սպասում է հաստատման',
        allSettled: 'Հաշիվները փակված են։',
        previousParticipant: 'Նախորդ մասնակից',
        nextParticipant: 'Հաջորդ մասնակից',
        whyThisAmount: 'Ինչո՞ւ այս գումարը',
        included: 'ներառված',
        excluded: 'բացառված',
        excludedCap: 'Բացառված',
        iPaid: 'Ես վճարեցի',
        iReceived: 'Ես ստացա',
        iSettled: 'Ես կարգավորեցի',
        markAsPaid: 'Նշել որպես վճարված',
        openRequestPrefix: 'Բաց հարցում · ',
        request: 'Հարցնել',
        detailsOrBitcoin: 'Մանրամասներ / Bitcoin',
        copyOrShareReminder: 'Պատճենել / կիսվել հիշեցումով',
        defaultRecordError: 'Ստուգեք գումարը և ապացույցը։',
        enterPositiveAmount: 'Մուտքագրեք 0-ից մեծ գումար',
        confirmOverpaymentBeforeRecording:
            'Հաստատեք գերավճարը պահպանելուց առաջ։',
        chooseValidEvidenceType: 'Ընտրեք ապացույցի ճիշտ տեսակ։',
        switchToBtc: 'Անցնել BTC',
        switchToSats: 'Անցնել sats',
        showInBtc: 'Ցույց տալ BTC-ով',
        showInSats: 'Ցույց տալ sats-ով',
        amountAlreadySettled: 'Արդեն վճարված գումար',
        remainingDuePrefix: 'Մնացորդ՝ ',
        overpaymentPrefix: 'Գերավճար՝ ',
        overpaymentSuffix: ' (պարտքը կշրջվի)',
        confirmOverpayment: 'Հաստատել գերավճարը',
        bitcoinAndEvidenceOptions: 'Bitcoin և ապացույցի ընտրանքներ',
        inSatsAtCurrentRate: 'Sats-ով · Ընթացիկ փոխարժեքով',
        fetchingCurrentRate: 'Ընթացիկ փոխարժեքի ստացում…',
        evidenceToSpecify: 'Ճշգրտել ապացույցը',
        attachEvidence: 'Կցել ապացույց',
        evidenceOptional: 'Ապացույց (ըստ ցանկության)',
        preimageVerified: 'Preimage-ը հաստատված է',
        preimage: 'Preimage',
        paymentHash: 'Վճարման hash',
        txid: 'Txid',
        enterInvoiceOrHashThenPreimage:
            'Մուտքագրեք հաշիվը կամ վճարման hash-ը, ապա preimage-ը։',
        shareTxidWithGroup: 'Կիսվել txid-ով խմբի հետ',
        provisionalOfflineRate: 'Նախնական օֆլայն փոխարժեք',
        frozenRateApprox: 'Ֆիքսված փոխարժեք, մոտավոր',
        splitEqual: 'Հավասար',
        splitParts: 'Մասերով',
        splitExactAmounts: 'Գումարներով',
        splitPercentages: '%',
        defaultPayerYou: 'դու',
        addButton: 'Ավելացնել',
        chooseBeneficiary: 'Ընտրեք ստացողին',
        chooseAtLeastOneParticipant: 'Ընտրեք առնվազն մեկ մասնակից',
        expenseKindExpense: 'Ծախս',
        expenseKindAdvance: 'Կանխավճար ընկերոջը',
        expenseKindRefund: 'Ստացված վերադարձ',
        expenseKindPickerTitle: 'Ծախսի տեսակ',
        forNobody: 'Ոչ մեկի համար',
        forEveryone: 'Բոլորի համար',
        editExpenseTitle: 'Խմբագրել ծախսը',
        newExpenseTitle: 'Նոր ծախս',
        amountInSatsTapToBtc: 'Գումարը sats-ով — սեղմեք BTC-ի համար',
        amountInBtcTapToSats: 'Գումարը BTC-ով — սեղմեք sats-ի համար',
        whatWasIt: 'Ինչի՞ համար էր',
        toWhom: 'Ու՞մ ›',
        optionsAndSplitTitle: 'Ընտրանքներ և բաշխում',
        remainingToSplitPrefix: 'Մնացել է բաշխել՝ ',
        totalPercentDefault: 'Ընդամենը՝ 100 %',
        nobodyShares: 'Ոչ ոք չի մասնակցում',
        noneParticipants: 'Ոչ մեկը',
        addParticipant: '+ Ավելացնել մասնակից',
        pasteBolt11: 'Տեղադրել BOLT11',
        apply: 'Կիրառել',
        backspaceKey: 'Ջնջել',
        decimalKey: 'Ստորակետ',
      );

  const KitStrings.en()
    : this._(
        languageCode: 'en',
        decimalSeparator: '.',
        groupSeparator: ',',
        busyValue: 'Working…',
        close: 'Close',
        back: 'Back',
        dismissNotification: 'Dismiss notification',
        exitDemo: '← Exit demo',
        menu: 'Menu',
        balancesTab: 'Balances',
        expensesTab: 'Expenses',
        newExpenseButton: '+ New expense',
        addExpenseLabel: 'Add expense',
        switchToPaperTheme: 'Switch to Paper theme',
        switchToOledTheme: 'Switch to OLED theme',
        durabilityTemporary: 'Temporary session',
        durabilityTemporaryHint: 'Closing this tab may lose your data.',
        durabilitySavedLocally: 'Saved on this device',
        durabilityRelayed: 'Relayed',
        durabilitySyncedWithPeers: 'Synced with peers',
        durabilityBackupExported: 'Backup exported',
        expenseDateTitle: 'Expense date',
        today: 'Today',
        todayShort: 'Today',
        yesterday: 'Yesterday',
        previousMonth: 'Previous month',
        nextMonth: 'Next month',
        monthNames: const [
          'January',
          'February',
          'March',
          'April',
          'May',
          'June',
          'July',
          'August',
          'September',
          'October',
          'November',
          'December',
        ],
        weekdayHeaders: const ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
        allCategories: 'All',
        categoryGeneral: 'General',
        categoryFood: 'Food / Bar',
        categoryGroceries: 'Groceries',
        categoryLodging: 'Lodging',
        categoryTransport: 'Transport',
        categoryActivity: 'Activity',
        categoryShopping: 'Shopping',
        categoryEntertainment: 'Going out',
        groupTotal: 'Group total',
        myShare: 'My share',
        yourStaySharePrefix: 'Your stay share · ',
        whatIfKeptInBitcoin: 'What if kept in bitcoin',
        timeTravelDisclaimer: 'Hypothetical · does not affect balances',
        atTimeOfExpense: 'At time of expense',
        valueToday: 'Value today',
        deltaSuffix: ' difference',
        redactedTitle: '[Redacted title]',
        advanceTag: ' · Advance',
        refundTag: ' · Refund',
        verificationUnverifiedRef: 'Ref.',
        verificationPreimageVerified: 'Preimage verified',
        verificationPayeeConfirmed: 'Confirmed',
        verificationContested: 'Contested',
        searchExpensePlaceholder: 'Search expenses…',
        search: 'Search',
        clearSearch: 'Clear search',
        allParticipants: 'All',
        groupInvitation: 'Group invitation',
        localLinkWarning: 'Unsecured local link: open it on the same network.',
        copyLink: 'Copy link',
        textSummaryTitle: 'Text summary (WhatsApp / Signal)',
        shareSummary: 'Share summary',
        qrUnavailable: 'QR unavailable · copy the link',
        nothingToSettle: 'Nothing to settle',
        provisionalBalances: 'Provisional balances',
        awaitingConfirmation: 'Awaiting confirmation',
        allSettled: 'All settled.',
        previousParticipant: 'Previous participant',
        nextParticipant: 'Next participant',
        whyThisAmount: 'Why this amount?',
        included: 'included',
        excluded: 'excluded',
        excludedCap: 'Excluded',
        iPaid: 'I paid',
        iReceived: 'I received',
        iSettled: 'I settled',
        markAsPaid: 'Mark as paid',
        openRequestPrefix: 'Open request · ',
        request: 'Request',
        detailsOrBitcoin: 'Details / Bitcoin',
        copyOrShareReminder: 'Copy / share reminder',
        defaultRecordError: 'Check the amount and proof.',
        enterPositiveAmount: 'Enter an amount greater than 0',
        confirmOverpaymentBeforeRecording:
            'Confirm the overpayment before recording.',
        chooseValidEvidenceType: 'Choose a valid proof type.',
        switchToBtc: 'Switch to BTC',
        switchToSats: 'Switch to sats',
        showInBtc: 'Show in BTC',
        showInSats: 'Show in sats',
        amountAlreadySettled: 'Amount already settled',
        remainingDuePrefix: 'Remaining due: ',
        overpaymentPrefix: 'Overpayment of ',
        overpaymentSuffix: ' (will reverse the debt)',
        confirmOverpayment: 'Confirm this overpayment',
        bitcoinAndEvidenceOptions: 'Bitcoin & Proof options (optional)',
        inSatsAtCurrentRate: 'In sats · At current rate',
        fetchingCurrentRate: 'Fetching current rate…',
        evidenceToSpecify: 'Proof needs details',
        attachEvidence: 'Attach proof',
        evidenceOptional: 'Proof (optional)',
        preimageVerified: 'Preimage verified',
        preimage: 'Preimage',
        paymentHash: 'Payment hash',
        txid: 'Txid',
        enterInvoiceOrHashThenPreimage:
            'Enter the invoice or payment hash, then the preimage.',
        shareTxidWithGroup: 'Share txid with group',
        provisionalOfflineRate: 'Provisional offline rate',
        frozenRateApprox: 'Frozen rate, about',
        splitEqual: 'Equally',
        splitParts: 'Shares',
        splitExactAmounts: 'Amounts',
        splitPercentages: '%',
        defaultPayerYou: 'you',
        addButton: 'Add',
        chooseBeneficiary: 'Choose a recipient',
        chooseAtLeastOneParticipant: 'Choose at least one participant',
        expenseKindExpense: 'Expense',
        expenseKindAdvance: 'Advance to a friend',
        expenseKindRefund: 'Refund received',
        expenseKindPickerTitle: 'Expense type',
        forNobody: 'For nobody',
        forEveryone: 'For everyone',
        editExpenseTitle: 'Edit expense',
        newExpenseTitle: 'New expense',
        amountInSatsTapToBtc: 'Amount in sats — tap to switch to BTC',
        amountInBtcTapToSats: 'Amount in BTC — tap to switch to sats',
        whatWasIt: 'What was it?',
        toWhom: 'To whom? ›',
        optionsAndSplitTitle: 'Options & Split',
        remainingToSplitPrefix: 'Remaining to split: ',
        totalPercentDefault: 'Total: 100%',
        nobodyShares: 'Nobody shares',
        noneParticipants: 'None',
        addParticipant: '+ Add participant',
        pasteBolt11: 'Paste BOLT11',
        apply: 'Apply',
        backspaceKey: 'Delete',
        decimalKey: 'Decimal point',
      );

  static KitStrings ofLocale(String languageCode) =>
      switch (languageCode.toLowerCase().split(RegExp(r'[-_]')).first) {
        'fr' => const KitStrings.fr(),
        'es' => const KitStrings.es(),
        'ru' => const KitStrings.ru(),
        'uk' => const KitStrings.uk(),
        'hy' => const KitStrings.hy(),
        'en' || _ => const KitStrings.en(),
      };

  static KitStrings forLocale(Locale locale) => ofLocale(locale.languageCode);

  final String languageCode;
  final String decimalSeparator;
  final String groupSeparator;

  final String busyValue;
  final String close;
  final String back;
  final String dismissNotification;

  final String exitDemo;
  final String menu;
  final String balancesTab;
  final String expensesTab;
  final String newExpenseButton;
  final String addExpenseLabel;
  final String switchToPaperTheme;
  final String switchToOledTheme;
  final String durabilityTemporary;
  final String durabilityTemporaryHint;
  final String durabilitySavedLocally;
  final String durabilityRelayed;
  final String durabilitySyncedWithPeers;
  final String durabilityBackupExported;

  final String expenseDateTitle;
  final String today;
  final String todayShort;
  final String yesterday;
  final String previousMonth;
  final String nextMonth;
  final List<String> monthNames;
  final List<String> weekdayHeaders;

  final String allCategories;
  final String categoryGeneral;
  final String categoryFood;
  final String categoryGroceries;
  final String categoryLodging;
  final String categoryTransport;
  final String categoryActivity;
  final String categoryShopping;
  final String categoryEntertainment;

  final String groupTotal;
  final String myShare;
  final String yourStaySharePrefix;
  final String whatIfKeptInBitcoin;
  final String timeTravelDisclaimer;
  final String atTimeOfExpense;
  final String valueToday;
  final String deltaSuffix;
  final String redactedTitle;
  final String advanceTag;
  final String refundTag;
  final String verificationUnverifiedRef;
  final String verificationPreimageVerified;
  final String verificationPayeeConfirmed;
  final String verificationContested;
  final String searchExpensePlaceholder;
  final String search;
  final String clearSearch;
  final String allParticipants;

  final String groupInvitation;
  final String localLinkWarning;
  final String copyLink;
  final String textSummaryTitle;
  final String shareSummary;
  final String qrUnavailable;

  final String nothingToSettle;
  final String provisionalBalances;
  final String awaitingConfirmation;
  final String allSettled;
  final String previousParticipant;
  final String nextParticipant;
  final String whyThisAmount;
  final String included;
  final String excluded;
  final String excludedCap;

  final String iPaid;
  final String iReceived;
  final String iSettled;
  final String markAsPaid;
  final String openRequestPrefix;
  final String request;
  final String detailsOrBitcoin;
  final String copyOrShareReminder;
  final String defaultRecordError;
  final String enterPositiveAmount;
  final String confirmOverpaymentBeforeRecording;
  final String chooseValidEvidenceType;
  final String switchToBtc;
  final String switchToSats;
  final String showInBtc;
  final String showInSats;
  final String amountAlreadySettled;
  final String remainingDuePrefix;
  final String overpaymentPrefix;
  final String overpaymentSuffix;
  final String confirmOverpayment;
  final String bitcoinAndEvidenceOptions;
  final String inSatsAtCurrentRate;
  final String fetchingCurrentRate;
  final String evidenceToSpecify;
  final String attachEvidence;
  final String evidenceOptional;
  final String preimageVerified;
  final String preimage;
  final String paymentHash;
  final String txid;
  final String enterInvoiceOrHashThenPreimage;
  final String shareTxidWithGroup;

  final String provisionalOfflineRate;
  final String frozenRateApprox;
  final String splitEqual;
  final String splitParts;
  final String splitExactAmounts;
  final String splitPercentages;
  final String defaultPayerYou;
  final String addButton;
  final String chooseBeneficiary;
  final String chooseAtLeastOneParticipant;
  final String expenseKindExpense;
  final String expenseKindAdvance;
  final String expenseKindRefund;
  final String expenseKindPickerTitle;
  final String forNobody;
  final String forEveryone;
  final String editExpenseTitle;
  final String newExpenseTitle;
  final String amountInSatsTapToBtc;
  final String amountInBtcTapToSats;
  final String whatWasIt;
  final String toWhom;
  final String optionsAndSplitTitle;
  final String remainingToSplitPrefix;
  final String totalPercentDefault;
  final String nobodyShares;
  final String noneParticipants;
  final String addParticipant;
  final String pasteBolt11;
  final String apply;
  final String backspaceKey;
  final String decimalKey;

  String categoryLabel(KitCategoryKind kind) => switch (kind) {
    KitCategoryKind.general => categoryGeneral,
    KitCategoryKind.food => categoryFood,
    KitCategoryKind.groceries => categoryGroceries,
    KitCategoryKind.lodging => categoryLodging,
    KitCategoryKind.transport => categoryTransport,
    KitCategoryKind.activity => categoryActivity,
    KitCategoryKind.shopping => categoryShopping,
    KitCategoryKind.entertainment => categoryEntertainment,
  };

  String splitModeLabel(KitSplitMode mode) => switch (mode) {
    KitSplitMode.equal => splitEqual,
    KitSplitMode.parts => splitParts,
    KitSplitMode.exactAmounts => splitExactAmounts,
    KitSplitMode.percentages => splitPercentages,
  };

  String groupSwitcherLabel(String groupName) => switch (languageCode) {
    'es' => 'Grupo $groupName. Cambiar de grupo',
    'ru' => 'Группа $groupName. Сменить группу',
    'uk' => 'Група $groupName. Змінити групу',
    'hy' => 'Խումբ $groupName. Փոխել խումբը',
    'en' => 'Group $groupName. Switch group',
    _ => 'Groupe $groupName. Changer de groupe',
  };

  String formatCalendarDayLabel(int day, int month, int year) {
    final name = monthNames[month - 1];
    return switch (languageCode) {
      'en' => '$name $day, $year',
      'es' => '$day de ${name.toLowerCase()} de $year',
      'ru' => '$day ${_russianDateMonths[month - 1]} $year г.',
      'uk' => '$day ${_ukrainianDateMonths[month - 1]} $year р.',
      'hy' => '$year թ. ${_armenianDateMonths[month - 1]} $day',
      _ => '${calendarDayNumber(day)} ${name.toLowerCase()} $year',
    };
  }

  String calendarDayNumber(int day) =>
      languageCode == 'fr' && day == 1 ? '1er' : '$day';

  String get calendarOffscreen => switch (languageCode) {
    'en' => '‹ Scroll sideways to see all days ›',
    'es' => '‹ Desliza para ver todos los días ›',
    'ru' => '‹ Прокрути вбок, чтобы увидеть все дни ›',
    'uk' => '‹ Прокрути вбік, щоб побачити всі дні ›',
    'hy' => '‹ Սահեցրու կողք՝ բոլոր օրերը տեսնելու համար ›',
    _ => '‹ Fais défiler pour voir tous les jours ›',
  };

  static const _russianDateMonths = [
    'января',
    'февраля',
    'марта',
    'апреля',
    'мая',
    'июня',
    'июля',
    'августа',
    'сентября',
    'октября',
    'ноября',
    'декабря',
  ];
  static const _ukrainianDateMonths = [
    'січня',
    'лютого',
    'березня',
    'квітня',
    'травня',
    'червня',
    'липня',
    'серпня',
    'вересня',
    'жовтня',
    'листопада',
    'грудня',
  ];
  static const _armenianDateMonths = [
    'հունվարի',
    'փետրվարի',
    'մարտի',
    'ապրիլի',
    'մայիսի',
    'հունիսի',
    'հուլիսի',
    'օգոստոսի',
    'սեպտեմբերի',
    'հոկտեմբերի',
    'նոյեմբերի',
    'դեկտեմբերի',
  ];

  String groupTotalAndShareLabel(String total, String share) =>
      '$groupTotal $total. $myShare, $share';

  String yourStayShareLabel(String share) => switch (languageCode) {
    'es' => 'Tu parte del viaje, $share',
    'ru' => 'Твоя доля поездки, $share',
    'uk' => 'Твоя частка поїздки, $share',
    'hy' => 'Քո բաժինը, $share',
    'en' => 'Your stay share, $share',
    _ => 'Ta part du séjour, $share',
  };

  String paidBy(String payer) => switch (languageCode) {
    'es' => 'Pagado por $payer',
    'ru' => 'Оплатил $payer',
    'uk' => 'Сплатив $payer',
    'hy' => 'Վճարել է $payer-ը',
    'en' => 'Paid by $payer',
    _ => 'Payé par $payer',
  };

  String receivedBy(String payer) => switch (languageCode) {
    'es' => 'Recibido por $payer',
    'ru' => 'Получил $payer',
    'uk' => 'Отримав $payer',
    'hy' => 'Ստացել է $payer-ը',
    'en' => 'Received by $payer',
    _ => 'Reçu par $payer',
  };

  String fromPayer(String payer) => switch (languageCode) {
    'es' => 'De $payer',
    'ru' => 'От $payer',
    'uk' => 'Від $payer',
    'hy' => '$payer-ից',
    'en' => 'From $payer',
    _ => 'De $payer',
  };

  String frozenRateSemantic(String amount) => switch (languageCode) {
    'es' => 'Tipo fijado: $amount',
    'ru' => 'Фиксированный курс: $amount',
    'uk' => 'Фіксований курс: $amount',
    'hy' => 'Ֆիքսված փոխարժեք՝ $amount',
    'en' => 'Frozen rate: $amount',
    _ => 'Cours figé : $amount',
  };

  String qrSemanticLabel(String group) => switch (languageCode) {
    'es' => 'Código QR de invitación al grupo $group',
    'ru' => 'QR-код приглашения в группу $group',
    'uk' => 'QR-код запрошення до групи $group',
    'hy' => '$group խմբի հրավերի QR կոդ',
    'en' => 'Invitation QR code for group $group',
    _ => 'Code QR d’invitation au groupe $group',
  };

  String participantBalanceExplainLabel(String name, String amount) =>
      '$name, $amount. $whyThisAmount';

  /// Plural-aware "+ N others" label with Slavic `one / few / many` rules.
  String moreOthers(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    final isSlavicOne = mod10 == 1 && mod100 != 11;
    final isSlavicFew =
        mod10 >= 2 && mod10 <= 4 && !(mod100 >= 12 && mod100 <= 14);
    return switch (languageCode) {
      'es' => count == 1 ? '+ 1 otro' : '+ $count otros',
      'ru' =>
        isSlavicOne
            ? '+ $count другой'
            : isSlavicFew
            ? '+ $count других'
            : '+ $count других',
      'uk' =>
        isSlavicOne
            ? '+ $count інший'
            : isSlavicFew
            ? '+ $count інших'
            : '+ $count інших',
      'hy' => '+ $count այլ',
      'en' => count == 1 ? '+ 1 other' : '+ $count others',
      _ => '+ $count autres',
    };
  }

  String participantWeightLabel(String name, int weight) =>
      switch (languageCode) {
        'es' => 'Peso de $name: $weight',
        'ru' => 'Доля $name: $weight',
        'uk' => 'Частка $name: $weight',
        'hy' => '$name-ի մասը՝ $weight',
        'en' => '$name weight: $weight',
        _ => 'Poids de $name : $weight',
      };

  String inCurrency(String code) => switch (languageCode) {
    'es' => 'En $code',
    'ru' => 'В $code',
    'uk' => 'У $code',
    'hy' => '$code-ով',
    'en' => 'In $code',
    _ => 'En $code',
  };

  String expenseKindSemantic(String kind) => switch (languageCode) {
    'es' => 'Tipo de gasto: $kind',
    'ru' => 'Тип расхода: $kind',
    'uk' => 'Тип витрати: $kind',
    'hy' => 'Ծախսի տեսակ՝ $kind',
    'en' => 'Expense type: $kind',
    _ => 'Type de dépense : $kind',
  };

  String forCountOfTotal(int count, int total) => switch (languageCode) {
    'es' => 'Para $count de $total',
    'ru' => 'Для $count из $total',
    'uk' => 'Для $count із $total',
    'hy' => '$total-ից $count-ի համար',
    'en' => 'For $count of $total',
    _ => 'Pour $count sur $total',
  };

  String dateSemantic(String date) => switch (languageCode) {
    'es' => 'Fecha: $date',
    'ru' => 'Дата: $date',
    'uk' => 'Дата: $date',
    'hy' => 'Ամսաթիվ՝ $date',
    'en' => 'Date: $date',
    _ => 'Date : $date',
  };

  String pocketSemantic(String unit) => switch (languageCode) {
    'es' => 'Bolsillo: $unit',
    'ru' => 'Кошелёк: $unit',
    'uk' => 'Гаманець: $unit',
    'hy' => 'Գրպան՝ $unit',
    'en' => 'Pocket: $unit',
    _ => 'Poche : $unit',
  };

  String toBeneficiary(String name) => switch (languageCode) {
    'es' => 'Para $name ›',
    'ru' => 'Для $name ›',
    'uk' => 'Для $name ›',
    'hy' => '$name-ին ›',
    'en' => 'To $name ›',
    _ => 'À $name ›',
  };

  String removeShareFrom(String name) => switch (languageCode) {
    'es' => 'Quitar una parte a $name',
    'ru' => 'Убрать долю у $name',
    'uk' => 'Прибрати частку в $name',
    'hy' => 'Հանել մեկ մաս $name-ից',
    'en' => 'Remove a share from $name',
    _ => 'Retirer une part à $name',
  };

  String addShareTo(String name) => switch (languageCode) {
    'es' => 'Añadir una parte a $name',
    'ru' => 'Добавить долю $name',
    'uk' => 'Додати частку $name',
    'hy' => 'Ավելացնել մեկ մաս $name-ին',
    'en' => 'Add a share to $name',
    _ => 'Ajouter une part à $name',
  };

  String percentSemantic(String value) => switch (languageCode) {
    'es' => '$value por ciento,',
    'ru' => '$value процентов,',
    'uk' => '$value відсотків,',
    'hy' => '$value տոկոս,',
    'en' => '$value percent,',
    _ => '$value pour cent,',
  };

  String percentageOf(String name) => switch (languageCode) {
    'es' => 'Porcentaje de $name',
    'ru' => 'Процент для $name',
    'uk' => 'Відсоток для $name',
    'hy' => '$name-ի տոկոսը',
    'en' => 'Percentage for $name',
    _ => 'Pourcentage de $name',
  };

  @override
  bool operator ==(Object other) =>
      other is KitStrings && other.languageCode == languageCode;

  @override
  int get hashCode => languageCode.hashCode;
}
