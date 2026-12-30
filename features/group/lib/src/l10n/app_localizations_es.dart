// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class BagatelleLocalizationsEs extends BagatelleLocalizations {
  BagatelleLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'Bagatelle';

  @override
  String get welcomeTagline => 'Comparte los gastos de un viaje, sin cuenta.';

  @override
  String get createGroupButton => '+ Crear un grupo';

  @override
  String get waitingInvitation => 'Invitación pendiente.';

  @override
  String get openingInvitation => 'Abriendo la invitación…';

  @override
  String get retainedInvitation =>
      'Invitación pendiente. Se abrirá al terminar esta acción.';

  @override
  String get degradedGroup => 'Solo lectura: almacenamiento no disponible';

  @override
  String get backupExportHint =>
      'Guarda el enlace de invitación por separado. El archivo por sí solo no restaura el grupo.';

  @override
  String get backupImportHint =>
      'Abre primero el grupo con el enlace de invitación. La copia no restaura tu identidad de firma.';

  @override
  String repaymentRateChanged(String newSats, String oldSats) {
    return 'El tipo de cambio cambió: $newSats sats en lugar de $oldSats. Revisa el nuevo importe antes de confirmar.';
  }

  @override
  String repaymentApproveNewSats(String amount) {
    return 'Confirmar $amount sats';
  }

  @override
  String get joinWithInvitation => 'Unirse con una invitación';

  @override
  String get discoverLisbonDemo => 'Descubrir el viaje a Lisboa';

  @override
  String get allMyGroups => 'Todos mis grupos';

  @override
  String get newGroupButton => '+ Nuevo grupo';

  @override
  String get inviteFriends => 'Invitar amigos';

  @override
  String get exitDemo => '← Salir de la demostración';

  @override
  String get joinWithoutAccount => 'Unirse sin cuenta';

  @override
  String get invitationInputLabel => 'Enlace o fragmento de invitación';

  @override
  String get joinAction => 'Unirse';

  @override
  String get invitationEmptyError =>
      'Pega un enlace de invitación #bagatelle=… antes de continuar.';

  @override
  String get invalidInvitation =>
      'Invitación no válida o incompatible con este espacio.';

  @override
  String get whoAreYou => '¿Quién eres?';

  @override
  String get identityConfirmed => 'Identidad confirmada.';

  @override
  String get addExpenseButton => '+ Añadir un gasto';

  @override
  String get seatUnavailable => 'Este lugar ya no está disponible. Elige otro.';

  @override
  String get addMyNameTitle => 'Añadir mi nombre';

  @override
  String get addMyNameButton => '+ Añadir mi nombre';

  @override
  String get yourFirstName => 'Tu nombre';

  @override
  String get continueAction => 'Continuar';

  @override
  String get joinRequestAuthorized => 'Lugar autorizado';

  @override
  String get joinRequestClaim => 'Tomar mi lugar';

  @override
  String get joinRequestReady => 'Solicitud lista para enviar';

  @override
  String get joinRequestWaiting => 'Pendiente de autorización';

  @override
  String joinRequestPrepared(String name) {
    return '$name, tu solicitud está lista.';
  }

  @override
  String joinRequestNeedsCreator(String name) {
    return '$name, la persona que creó el grupo debe autorizar tu lugar.';
  }

  @override
  String get joinRequestReceiptUnknown =>
      'No se ha confirmado que se haya recibido la solicitud.';

  @override
  String get joinRequestReadOnly =>
      'Puedes leer el grupo, pero aún no puedes escribir.';

  @override
  String get joinRequestCopy => 'Copiar la solicitud';

  @override
  String get joinRequestCopied => 'Solicitud copiada.';

  @override
  String get joinRequestSend => 'Enviar la solicitud';

  @override
  String get joinRequestResend => 'Reenviar';

  @override
  String get namedSlotRequestCopied =>
      'Solicitud copiada. Envíasela a la persona que creó el grupo para que autorice tu lugar.';

  @override
  String get pasteAction => 'Pegar';

  @override
  String get enterValueError => 'Introduce un valor.';

  @override
  String get joinGroupTitle => 'Unirse a un grupo';

  @override
  String groupParticipantCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count participantes',
      one: '1 participante',
    );
    return '$_temp0';
  }

  @override
  String get groupStartCurrency => 'Moneda inicial';

  @override
  String get groupParticipantsSection => 'Participantes';

  @override
  String get groupAdvancedOptions => 'Opciones avanzadas';

  @override
  String get groupAccountingSection => 'Contabilidad del grupo';

  @override
  String groupKeepFiatAndBitcoin(String currency) {
    return 'Mantener $currency y bitcoin separados';
  }

  @override
  String get groupFiatPolicyExplanation =>
      'Las deudas conservan su moneda; los gastos en bitcoin quedan separados.';

  @override
  String get groupParticipantPlaceholder => 'Ej.: Jules';

  @override
  String get groupAllInBitcoin => 'Todo en bitcoin';

  @override
  String get newGroupTitle => 'Nuevo grupo';

  @override
  String get groupNameRequired => 'Pon un nombre al grupo.';

  @override
  String get ownFirstNameRequired => 'Introduce al menos tu nombre.';

  @override
  String get createGroupError =>
      'No se puede crear el grupo. Revisa los campos.';

  @override
  String get groupNameLabel => 'Nombre del grupo';

  @override
  String get groupNameExample => 'Por ejemplo: Fin de semana en Lyon';

  @override
  String get currencyLabel => 'Moneda:';

  @override
  String get participantsLabel => 'Participantes';

  @override
  String removeParticipant(String name) {
    return 'Quitar a $name';
  }

  @override
  String get addParticipantTooltip => 'Añadir participante';

  @override
  String accountingPolicyLabel(String policy) {
    return 'Contabilidad: $policy';
  }

  @override
  String get fiatPreservedDefault => 'Moneda fíat conservada (predeterminado)';

  @override
  String get satsStandardAtT0 => 'Estándar en sats a T0';

  @override
  String get fiatPreserved => 'Moneda fíat conservada';

  @override
  String get creatingGroup => 'Creando…';

  @override
  String get createGroupSubmit => 'Crear grupo';

  @override
  String get addParticipantLabel => 'Añadir un participante';

  @override
  String get addParticipantButton => '+ Añadir un participante';

  @override
  String get backupFileName => 'grupo.bagatelle';

  @override
  String get lisbonTripTitle => 'Viaje a Lisboa';

  @override
  String get insecureBrowserNotice =>
      'Vista previa HTTP insegura: usa el enlace HTTPS (o el APK) para la persistencia, la exportación .bagatelle y la sincronización.';

  @override
  String get readOnlyNotice =>
      'Pestaña de solo lectura (hay otra pestaña de Bagatelle abierta)';

  @override
  String get temporarySessionNotice =>
      'Sesión temporal: los datos no se conservarán al cerrar.';

  @override
  String get activateTab => 'Activar esta pestaña';

  @override
  String get lostClaimNotice => 'Lugar ya reclamado: elige o solicita un lugar';

  @override
  String get loading => 'Cargando…';

  @override
  String get readOnlyAddExpense =>
      'Pestaña de solo lectura (hay otra pestaña de Bagatelle abierta). Activa esta pestaña para añadir un gasto.';

  @override
  String get actionFailed =>
      'No se pudo completar la acción. Comprueba los datos o inténtalo de nuevo.';

  @override
  String get expenseDeleted => 'Gasto eliminado.';

  @override
  String get undoAction => 'Deshacer';

  @override
  String get pasteManually => 'Pegar manualmente';

  @override
  String get useAction => 'Usar';

  @override
  String get expensesTab => 'Gastos';

  @override
  String get balancesTab => 'Saldos';

  @override
  String get owedToYou => 'Te deben';

  @override
  String get youOwe => 'Debes';

  @override
  String get yourBalance => 'Tu saldo';

  @override
  String get alsoOwedToYou => 'También te deben';

  @override
  String get youAlsoOwe => 'También debes';

  @override
  String pendingSettlementRequests(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count solicitudes por revisar',
      one: '1 solicitud por revisar',
    );
    return '$_temp0';
  }

  @override
  String get noResults => 'Sin resultados';

  @override
  String get noExpenses => 'No hay gastos';

  @override
  String get firstExpenseButton => '+ Primer gasto';

  @override
  String get today => 'Hoy';

  @override
  String get yesterday => 'Ayer';

  @override
  String get redactedLabel => '[Etiqueta borrada]';

  @override
  String get settlement => 'Reembolso';

  @override
  String get advance => 'Anticipo';

  @override
  String get refund => 'Devolución';

  @override
  String get expense => 'Gasto';

  @override
  String get yourTripShare => 'Tu parte del viaje';

  @override
  String get myShare => 'Mi parte';

  @override
  String get youAdvanced => 'Has adelantado';

  @override
  String get groupTotal => 'Total del grupo';

  @override
  String get firstNameLabel => 'Nombre';

  @override
  String get addAction => 'Añadir';

  @override
  String get bolt11InvoiceLabel => 'Factura Lightning';

  @override
  String expensePayerAmount(String payer, String amount) {
    return '$payer · $amount';
  }

  @override
  String expenseDate(String date) {
    return 'Fecha: $date';
  }

  @override
  String expenseCategory(String category) {
    return 'Categoría: $category';
  }

  @override
  String expenseEditedBy(String name) {
    return 'Modificado por $name';
  }

  @override
  String get splitLabel => 'Reparto';

  @override
  String get editAction => 'Editar';

  @override
  String get duplicateAction => 'Duplicar';

  @override
  String get copyMempoolLink => 'Copiar enlace de mempool.space';

  @override
  String get deleteAction => 'Eliminar';

  @override
  String get redactLabelAction => 'Borrar etiqueta';

  @override
  String get redactReferenceAction => 'Borrar referencia';

  @override
  String get deleteExpenseTitle => '¿Eliminar este gasto?';

  @override
  String get deleteExpenseConsequence =>
      'Esta acción retira el gasto de los saldos del grupo.';

  @override
  String get deleteExpenseAction => 'Eliminar gasto';

  @override
  String get detailsRedacted => 'Detalles borrados.';

  @override
  String get linkCopied => 'Enlace copiado.';

  @override
  String get saveAction => 'Guardar';

  @override
  String get whoPaid => '¿Quién pagó?';

  @override
  String get whoReceived => '¿Quién lo recibió?';

  @override
  String totalPercentage(String percentage) {
    return 'Suma total: $percentage %';
  }

  @override
  String get rateFrozen => 'Tipo de cambio T0 fijado';

  @override
  String get rateSearching => 'Buscando el tipo de cambio T0…';

  @override
  String get validateAmountSplit => 'Comprueba el importe y el reparto.';

  @override
  String get participantAddError => 'No se puede añadir este participante.';

  @override
  String get staleExpenseEdit =>
      'Este gasto ha cambiado. Cierra y vuelve a abrir los detalles.';

  @override
  String get groupChangedRetry =>
      'El grupo ha cambiado. Revisa las partes e inténtalo de nuevo.';

  @override
  String get expenseSaveError => 'No se puede guardar el gasto.';

  @override
  String get invoiceExpiredReceipt =>
      'Factura caducada: solo recibo histórico.';

  @override
  String get invoiceAmountless => 'Factura sin importe: introduce un importe.';

  @override
  String get invoiceBadChecksum =>
      'Suma de verificación de la factura Lightning no válida.';

  @override
  String get invoiceBadSignature => 'Firma de la factura Lightning no válida.';

  @override
  String get invoiceMalformed => 'Factura Lightning no válida.';

  @override
  String get invoiceTestNetworkRejected =>
      'Factura de prueba rechazada en la red principal.';

  @override
  String get invoiceDuplicateHash => 'Esta factura ya está en los gastos.';

  @override
  String get satsStandardBanner => 'Estándar sats · T0';

  @override
  String get provisionalRatesNotice =>
      'Tipo de cambio T0 provisional: algunos gastos aún no están contabilizados.';

  @override
  String get chooseRepaymentRequest => '¿Qué solicitud?';

  @override
  String get repaymentWithoutRequest => 'Sin solicitud';

  @override
  String requestChoiceFrom(String name) {
    return '$name te solicita';
  }

  @override
  String requestChoiceFor(String name) {
    return 'Solicitud para $name';
  }

  @override
  String settlementRequestFrom(String creditor, String amount) {
    return '$creditor te solicita $amount.';
  }

  @override
  String get allBalanced => 'Todo está equilibrado';

  @override
  String get settlementDetailsBitcoin => 'Detalles / Bitcoin';

  @override
  String get recordingPayment => 'Guardando…';

  @override
  String get markAsPaid => 'Marcar como pagado';

  @override
  String get repaymentRecorded => 'Reembolso registrado';

  @override
  String get requestRecordedNoBalanceChange =>
      'Solicitud registrada · los saldos no han cambiado.';

  @override
  String settlementReminder(String debtor, String creditor, String amount) {
    return '$debtor → $creditor: $amount por saldar fuera de Bagatelle.';
  }

  @override
  String get reminderCopied => 'Recordatorio copiado.';

  @override
  String get settlementChangedError =>
      'El reembolso cambió o no se pudo registrar.';

  @override
  String get confirmReceiptAction => 'Confirmar recepción';

  @override
  String get receiptConfirmed => 'Recepción confirmada';

  @override
  String get repaymentHistoryDetail => 'Detalle del reembolso';

  @override
  String get repaymentHistoryRecorded => 'Registrado';

  @override
  String get repaymentHistoryContested => 'En disputa';

  @override
  String get repaymentHistoryDisputeWithProof =>
      'Este reembolso ya no cuenta. La otra parte puede confirmarlo con el justificante.';

  @override
  String get repaymentHistoryDisputeWithProofForViewer =>
      'Este reembolso ya no cuenta. Puedes confirmarlo con el justificante.';

  @override
  String get repaymentHistoryDisputeWithoutProof =>
      'Este reembolso ya no cuenta. Sin justificante, hace falta una nueva declaración.';

  @override
  String get repaymentWithdrawMine => 'Retirar mi declaración';

  @override
  String get repaymentWithdrawPrompt => '¿Retirar esta declaración?';

  @override
  String get repaymentWithdrawConsequence =>
      'Quedará en el historial, pero ya no contará.';

  @override
  String get repaymentHistoryPaidBitcoin => 'Pagado en bitcoin:';

  @override
  String get repaymentHistoryReleasedFiat => 'Deuda saldada:';

  @override
  String repaymentHistoryReleasedSummary(
    String payer,
    String payee,
    String fiat,
    String bitcoin,
  ) {
    return 'Reembolso de $payer a $payee. Deuda saldada: $fiat. Pagado en bitcoin: $bitcoin.';
  }

  @override
  String get settlementWithdrawn => 'Retirado';

  @override
  String get recreateWithProof => 'Retira y recrea con prueba';

  @override
  String get loadingReference => 'Cargando referencia…';

  @override
  String get localReferenceReadError => 'No se puede leer la referencia local.';

  @override
  String get contestAction => 'Impugnar';

  @override
  String get withdrawAction => 'Retirar';

  @override
  String get settlementRecorded => 'Reembolso registrado.';

  @override
  String get invalidAmount => 'Introduce un importe válido.';

  @override
  String get confirmOverpayment => 'Confirma el sobrepago antes de guardar.';

  @override
  String get waitForValidRate => 'Espera un tipo de conversión válido.';

  @override
  String get currentRateUnavailable => 'Tipo de cambio actual no disponible.';

  @override
  String get repaymentConversionOutOfRange =>
      'El importe convertido a sats supera el límite.';

  @override
  String get paymentHashUnverified => 'Hash de pago: referencia no verificada.';

  @override
  String get invalidLightningProof => 'Prueba Lightning no válida.';

  @override
  String get onlySettlementParties =>
      'Solo las dos partes pueden registrar este reembolso.';

  @override
  String get debtChangedConfirmOverpayment =>
      'El importe adeudado ha cambiado. Confirma el sobrepago.';

  @override
  String get settlementSaveError => 'No se puede guardar el reembolso.';

  @override
  String get retryPrivateRepaymentReference => 'Reintentar';

  @override
  String get settlementSavedWithoutPrivateRef =>
      'Reembolso registrado sin la referencia privada.';

  @override
  String get lightningInputFormat =>
      'Introduce el hash o la factura Lightning y después la preimagen.';

  @override
  String get preimageHexError =>
      'La preimagen debe contener 64 caracteres hexadecimales.';

  @override
  String get invalidLightningInvoice => 'Factura Lightning no válida.';

  @override
  String get preimageMismatch => 'La preimagen no coincide con la factura.';

  @override
  String get invalidOnchainReference => 'Referencia on-chain no válida.';

  @override
  String get verificationNoProof => 'Sin prueba';

  @override
  String get verificationUnverifiedRef => 'Referencia no verificada';

  @override
  String get verificationPreimage => 'La preimagen coincide con la factura';

  @override
  String get verificationContested => 'Pago impugnado';

  @override
  String get preparingInvitation => 'Preparando invitación…';

  @override
  String get inviteReadAccess =>
      'Cualquiera que tenga el enlace puede leer los gastos del grupo.';

  @override
  String get invitePreparationError => 'No se puede preparar esta invitación.';

  @override
  String get invitePreparationRetry =>
      'No se puede preparar esta invitación. Inténtalo de nuevo.';

  @override
  String get advanced => 'Avanzado';

  @override
  String get groupLink => 'Enlace del grupo';

  @override
  String reservedGroupLink(String name) {
    return 'Enlace reservado · $name';
  }

  @override
  String get shareGroupLink => 'Compartir enlace del grupo';

  @override
  String get shareReservedLink => 'Compartir enlace reservado';

  @override
  String get invitationLinkCopied => 'Enlace de invitación copiado.';

  @override
  String get shareTextSummary => 'Compartir un resumen de texto';

  @override
  String get summaryCopied => 'Resumen copiado al portapapeles';

  @override
  String groupSummaryTotal(String amount) {
    return 'Total del grupo: $amount';
  }

  @override
  String summaryPendingT0Expenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count gastos están pendientes de un tipo de cambio T0 definitivo.',
      one: '$count gasto está pendiente de un tipo de cambio T0 definitivo.',
    );
    return '$_temp0';
  }

  @override
  String get balancesHeading => 'Saldos:';

  @override
  String get repaymentsHeading => 'Reembolsos:';

  @override
  String get noRepaymentsPlanned => 'No hay reembolsos pendientes.';

  @override
  String summaryMemberBalance(String name, String amount) {
    return '$name: $amount';
  }

  @override
  String summaryRepayment(String debtor, String creditor, String amount) {
    return '$debtor → $creditor: $amount';
  }

  @override
  String get settingsDisplay => 'Pantalla';

  @override
  String get settingsAppearance => 'Apariencia';

  @override
  String get settingsGroupAndData => 'Grupo y datos';

  @override
  String get settingsSharing => 'Compartir';

  @override
  String get settingsStorage => 'Almacenamiento';

  @override
  String get settingsTechnical => 'Opciones técnicas';

  @override
  String get satsExplanation => 'Los sats son unidades pequeñas de bitcoin.';

  @override
  String get dismissSatsExplanation => 'Ocultar la explicación de los sats';

  @override
  String get settings => 'Ajustes';

  @override
  String get enableBauhausPaper => 'Activar Bauhaus Paper';

  @override
  String get enableOled => 'Activar OLED';

  @override
  String get bitcoinUnit => 'Unidad de Bitcoin';

  @override
  String bitcoinUnitValue(String unit) {
    return 'Unidad de Bitcoin: $unit';
  }

  @override
  String get participantsAddRename => 'Participantes (añadir / renombrar)';

  @override
  String get timeTravelShort => 'Si se hubiera guardado en BTC';

  @override
  String get timeTravelQuestion => '¿Y si se hubiera guardado en bitcoin?';

  @override
  String get advancedRelaysKeys => 'Avanzado: Relés y claves';

  @override
  String get synchronize => 'Sincronizar';

  @override
  String get groupShareUnsharedDevice =>
      'Guardado en este dispositivo, aún sin compartir';

  @override
  String get groupShareUnshared =>
      'Guardado en este teléfono, aún sin compartir';

  @override
  String get groupShareNoPending => 'No hay registros pendientes';

  @override
  String get groupShareTemporary => 'Sesión temporal.';

  @override
  String get groupShareUnknown => 'Estado del intercambio desconocido.';

  @override
  String get noRelaysConfigured => 'No hay relés configurados.';

  @override
  String syncStatus(String status) {
    return 'Sincronización: $status.';
  }

  @override
  String get syncAccepted => 'publicación aceptada';

  @override
  String get syncDeferred => 'publicación diferida';

  @override
  String get syncRejected => 'ningún relé aceptó la publicación';

  @override
  String get syncUpToDate => 'actualizado';

  @override
  String get exportBackup => 'Exportar .bagatelle';

  @override
  String get backupExported => 'Copia de seguridad .bagatelle exportada.';

  @override
  String get backupHandedOff =>
      'Copia de seguridad enviada — comprueba que el archivo se haya guardado en tu dispositivo.';

  @override
  String get importBackup => 'Importar .bagatelle';

  @override
  String get backupMerged => 'Copia de seguridad combinada.';

  @override
  String renameParticipant(String name) {
    return 'Renombrar a $name';
  }

  @override
  String get renameParticipantTitle => 'Renombrar participante';

  @override
  String get participantRenamed => 'Participante renombrado.';

  @override
  String get participantAdded => 'Participante añadido.';

  @override
  String get relaysAndKeys => 'Relés y claves';

  @override
  String get nostrRelays => 'Relés Nostr';

  @override
  String get mySeatPublicKey => 'Clave pública de mi lugar';

  @override
  String get authorizeSeat => 'Autorizar un lugar';

  @override
  String get publicKeyCopied => 'Clave pública copiada.';

  @override
  String get memberIdPublicKeyLabel => 'Identificador m0… y clave pública';

  @override
  String get authorizeAction => 'Autorizar';

  @override
  String get seatAuthorized => 'Lugar autorizado.';

  @override
  String get relaysSaved => 'Relés guardados.';

  @override
  String get relayValidationError =>
      'Introduce hasta ocho direcciones de relé wss:// válidas.';

  @override
  String get relaySaveError => 'No se pueden guardar los relés.';

  @override
  String get relayAddressesLabel => 'Direcciones wss:// separadas por comas';

  @override
  String get saveRelays => 'Guardar relés';

  @override
  String get closeOtherTabError =>
      'Cierra la otra pestaña de Bagatelle e inténtalo de nuevo.';

  @override
  String get tabActivationError =>
      'No se puede activar esta pestaña. Inténtalo de nuevo.';

  @override
  String get openWorkspaceError => 'No se puede abrir el espacio de Bagatelle.';

  @override
  String get preparingLisbonDemo => 'Preparando la demostración de Lisboa…';

  @override
  String get openingApp => 'Abriendo Bagatelle…';

  @override
  String get continueTemporary => 'Continuar en una sesión temporal';

  @override
  String get language => 'Idioma';

  @override
  String get languageSystem => 'Sistema';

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
  String get showFiatExpenses => 'Ver los gastos en euros';

  @override
  String get showFiatBalances => 'Ver los saldos en euros';

  @override
  String showCurrencyExpenses(String currency) {
    return 'Ver los gastos en $currency';
  }

  @override
  String showCurrencyBalances(String currency) {
    return 'Ver los saldos en $currency';
  }

  @override
  String get showBitcoinExpenses => 'Ver los gastos en bitcoin';

  @override
  String get showBitcoinBalances => 'Ver los saldos en bitcoin';

  @override
  String get openBitcoinBalances => 'Ver los saldos en bitcoin';

  @override
  String get bitcoinRepayments => 'Reembolsos en bitcoin';

  @override
  String get bitcoinOnlyRepayments =>
      'En este grupo, las deudas se liquidan en bitcoin.';

  @override
  String get rateUnavailable => 'Tipo de cambio de bitcoin no disponible';

  @override
  String get balanceWaitingForRate => 'Saldo pendiente del tipo de cambio';

  @override
  String get pendingRateExplanation =>
      'Los gastos pendientes se contabilizarán cuando se confirme su tipo de cambio.';

  @override
  String get provisionalRate => 'Tipo de cambio provisional';

  @override
  String get atBalance => 'Sin deudas';

  @override
  String get shortGroup => 'Grupo';

  @override
  String get shortShare => 'Tu parte';

  @override
  String get youMember => 'Tú';

  @override
  String get paidByYou => 'Pagado por ti';

  @override
  String get expenseAddedByYou => 'Añadido por ti';

  @override
  String expenseAddedBy(String member) {
    return 'Añadido por $member';
  }

  @override
  String get receivedByYou => 'Recibido por ti';

  @override
  String get editedByYou => 'Editado por ti';

  @override
  String get searchAndFilter => 'Buscar y filtrar';

  @override
  String get expenseDetail => 'Detalle del gasto';

  @override
  String get moreOptions => 'Más opciones';

  @override
  String get repayments => 'Reembolsos';

  @override
  String oweToMember(String name) {
    return 'Le debes a $name';
  }

  @override
  String memberOwesYou(String name) {
    return '$name te debe';
  }

  @override
  String showSettlementHistory(int count) {
    return 'Ver el historial ($count)';
  }

  @override
  String hideSettlementHistory(int count) {
    return 'Ocultar el historial ($count)';
  }

  @override
  String get recordingBalancePreview =>
      'Vista previa · registrando un reembolso';

  @override
  String expenseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gastos',
      one: '$count gasto',
    );
    return '$_temp0';
  }

  @override
  String otherSettlements(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reembolsos entre amigos',
      one: '$count reembolso entre amigos',
    );
    return '$_temp0';
  }

  @override
  String get entryFinish => 'Terminar';

  @override
  String get entryAmount => 'Introducir el importe';

  @override
  String get entryTitle => 'Título del gasto';

  @override
  String entryForCount(int count) {
    return 'Para $count';
  }

  @override
  String get expenseAdded => 'Gasto añadido';

  @override
  String get entryCategory => 'Categoría';

  @override
  String get refundedShare => 'Parte devuelta';

  @override
  String debtBetween(String debtor, String creditor, String amount) {
    return '$debtor le debe $amount a $creditor.';
  }

  @override
  String repaymentBetween(String payer, String payee, String amount) {
    return 'Pago de $payer a $payee: $amount.';
  }

  @override
  String get entryFinishLong => 'Terminar la entrada';

  @override
  String entryPerPerson(String amount) {
    return '$amount/pers.';
  }

  @override
  String get splitEqualShort => 'Igual';

  @override
  String get splitPartsShort => 'Partes';

  @override
  String get splitParticipants => 'Participantes';

  @override
  String get splitQuote => 'Parte';

  @override
  String get splitAmountEntered => 'Importe introducido';

  @override
  String get splitPercentColumn => 'Porcentaje';

  @override
  String splitAmountFor(String name) {
    return 'Importe de $name';
  }

  @override
  String splitSelectionCount(int selected, int total) {
    return '$selected de $total personas';
  }

  @override
  String get splitComplete => 'Todo repartido';

  @override
  String get splitRemainder => 'Falta';

  @override
  String get splitExcess => 'Sobra';

  @override
  String get splitDistributeRemainder => 'Repartir lo que falta';

  @override
  String get splitFixedExceedsTotal =>
      'Las partes fijas superan el importe del gasto.';

  @override
  String get splitExactRequired =>
      'Los importes deben sumar el total del gasto.';

  @override
  String get splitPercentRequired =>
      'Introduce un porcentaje positivo por persona; el total debe ser del 100 %.';

  @override
  String get pendingRepaymentUnposted => 'Aún no contabilizado';

  @override
  String get pendingRepaymentUndo => 'Deshacer el registro';

  @override
  String get pendingRepaymentFinishFirst =>
      'Revisa o deshaz primero el reembolso anterior.';

  @override
  String get finishExpenseBeforeGroupSwitch =>
      'Termina o cierra el gasto antes de cambiar de grupo.';

  @override
  String get pendingRepaymentChecking => 'Comprobando el registro…';

  @override
  String get pendingRepaymentUncertain => 'Escritura sin confirmar.';

  @override
  String get pendingRepaymentCheckAgain => 'Comprobar de nuevo';

  @override
  String get pendingRepaymentReview => 'Revisar el reembolso';

  @override
  String get pendingRepaymentWriting => 'Registrando el reembolso…';

  @override
  String get repaymentTitle => 'Reembolso';

  @override
  String repaymentPaidTo(String amount, String name) {
    return 'He pagado $amount a $name';
  }

  @override
  String repaymentReceivedFrom(String amount, String name) {
    return 'He recibido $amount de $name';
  }

  @override
  String get repaymentAmountPaid => 'Importe pagado';

  @override
  String get repaymentAmountReceived => 'Importe recibido';

  @override
  String repaymentCurrentDebt(String amount) {
    return 'Deuda actual: $amount';
  }

  @override
  String get repaymentNoMoneySent =>
      'Bagatelle registra el reembolso, no envía dinero.';

  @override
  String repaymentRemainingBeforeRecalculation(String amount) {
    return 'Quedan $amount antes de recalcular las deudas del grupo.';
  }

  @override
  String repaymentExcessBeforeRecalculation(String amount) {
    return 'El importe supera este reembolso en $amount, antes de recalcular las deudas del grupo.';
  }

  @override
  String repaymentConfirmExcess(String amount) {
    return 'Confirmar $amount de más';
  }

  @override
  String repaymentConfirmChangedDebt(String amount) {
    return 'Confirmar la deuda actualizada de $amount';
  }

  @override
  String get repaymentConfirmExcessFirst =>
      'Confirma el exceso para continuar.';

  @override
  String get previousProofLightning => 'Prueba Lightning';

  @override
  String get previousProofSharedReference => 'Referencia de Bitcoin compartida';

  @override
  String get previousProofExternal => 'Recibo externo';

  @override
  String get previousProofPrivateReference => 'Referencia de Bitcoin privada';

  @override
  String get previousProofChoose => 'Elige qué hacer con la prueba anterior.';

  @override
  String get previousProofEnterReplacement =>
      'Introduce una prueba nueva válida.';

  @override
  String previousProofType(String type) {
    return 'Prueba anterior: $type';
  }

  @override
  String previousProofKept(String type) {
    return 'Prueba conservada: $type';
  }

  @override
  String get previousProofWillReplace =>
      'La prueba nueva sustituirá a la anterior.';

  @override
  String get previousProofWillRemove => 'No se adjuntará ninguna prueba.';

  @override
  String get previousProofPaymentChanged =>
      'Cambió el importe o el método de pago. Revisa la prueba.';

  @override
  String get previousProofKeep => 'Conservar';

  @override
  String get previousProofReplace => 'Sustituir';

  @override
  String get previousProofRemove => 'Quitar';

  @override
  String get previousProofNew => 'Prueba nueva';

  @override
  String get repaymentEvidence => 'Justificante de pago';

  @override
  String get repaymentRecordAction => 'Registrar el reembolso';

  @override
  String get repaymentNoLinkedRequest => 'Ninguna solicitud vinculada.';

  @override
  String get repaymentNewDeclaration => 'Nueva declaración';

  @override
  String repaymentRequestDebt(String amount, String name) {
    return 'Pedir $amount a $name';
  }

  @override
  String get repaymentRequestWaitForBalance =>
      'Espera a que se registre o se deshaga el reembolso antes de solicitar este importe.';

  @override
  String get repaymentRequestBlocked =>
      'Hay un reembolso pendiente para esta deuda. Regístralo o deshazlo antes de solicitar un pago.';

  @override
  String get repaymentRequestAmount => 'Importe solicitado';

  @override
  String repaymentRequestHeading(String amount, String name) {
    return 'Solicitud de $amount a $name';
  }

  @override
  String repaymentReminderText(String amount, String name, String group) {
    return '$name, me debes $amount ($group).';
  }

  @override
  String get repaymentCopyReminder => 'Copiar el recordatorio';

  @override
  String get repaymentShareReminder => 'Compartir un recordatorio';

  @override
  String get repaymentBackToRecord => 'Registrar un pago recibido';

  @override
  String get repaymentReminderNotice =>
      'Este recordatorio no registra ni envía ningún pago.';

  @override
  String get repaymentViewRequest => 'Ver la solicitud';

  @override
  String get repaymentReminderUnavailable =>
      'Solo puedes compartir recordatorios de deudas vigentes.';

  @override
  String pendingRepaymentPaidTo(String amount, String name) {
    return '$amount pagados a $name';
  }

  @override
  String pendingRepaymentReceivedFrom(String amount, String name) {
    return '$amount recibidos de $name';
  }

  @override
  String get pendingRepaymentMaximum => 'máx. 8 s';

  @override
  String pendingRepaymentGroup(String group) {
    return 'Grupo: $group';
  }

  @override
  String get pendingRepaymentWaiting => 'Pendiente';

  @override
  String get tricountImport => 'Importar un Tricount';

  @override
  String get tricountWeb =>
      'La importación de Tricount está disponible en la app móvil, no en el navegador.';

  @override
  String get tricountPersistent =>
      'La importación requiere almacenamiento permanente.';

  @override
  String get tricountLink => 'Enlace para compartir de Tricount';

  @override
  String get tricountInvalid =>
      'No se reconoce este enlace. Pega el enlace para compartir de Tricount.';

  @override
  String get tricountPrivacy => 'Antes de abrir el enlace';

  @override
  String get tricountPrivacyBody =>
      'Tricount verá el enlace y tu dirección IP. Bagatelle no le envía tu identidad de Bagatelle ni los datos del nuevo grupo y tampoco guarda el enlace.';

  @override
  String get tricountCopyOnly =>
      'Copia única en un grupo nuevo. El original no cambia y no se copian las adiciones futuras, las fotos ni los archivos adjuntos.';

  @override
  String get tricountRead => 'Leer Tricount';

  @override
  String get tricountFetching => 'Leyendo Tricount…';

  @override
  String get tricountOffline => 'Sin conexión a Internet';

  @override
  String get tricountTimeout => 'Tricount tarda demasiado en responder';

  @override
  String get tricountRefused => 'Enlace rechazado o no encontrado';

  @override
  String get tricountAppVersionRefused =>
      'Tricount ya no acepta esta versión de la importación. Actualiza Bagatelle.';

  @override
  String get tricountCurrency => 'Moneda no compatible';

  @override
  String get tricountUnreadable => 'Formato de Tricount ilegible';

  @override
  String get tricountChangeLink => 'Cambiar el enlace';

  @override
  String get tricountRetry => 'Reintentar';

  @override
  String get tricountCancel => 'Cancelar';

  @override
  String get tricountClose => 'Cerrar';

  @override
  String get tricountPreview => 'Vista previa de la importación';

  @override
  String get tricountOnePerson =>
      'Solo una persona debe importar el Tricount y luego invitar a las demás.';

  @override
  String get tricountRepaymentsIncluded =>
      'Se tienen en cuenta los reembolsos ya realizados.';

  @override
  String tricountIncomplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count filas no se importarán.',
      one: '$count fila no se importará.',
    );
    return '$_temp0 Los saldos están incompletos.';
  }

  @override
  String get tricountUnconfirmed =>
      'Formato de reembolso o ingreso no compatible.';

  @override
  String get tricountInactive => 'Fila no activa, no importada.';

  @override
  String get tricountUnreadableRow => 'Fila ilegible, no importada.';

  @override
  String get tricountLimits =>
      'Este Tricount supera los límites de importación de Bagatelle.';

  @override
  String get tricountEmpty =>
      'No hay gastos que copiar. Puedes crear el grupo con sus miembros.';

  @override
  String get tricountChoose => 'Elegir quién soy';

  @override
  String get tricountCreate => 'Crear el grupo nuevo';

  @override
  String get tricountCreating => 'Creando el grupo…';

  @override
  String get tricountCanCancel => 'Todavía puedes cancelar la preparación.';

  @override
  String get tricountCommitting =>
      'Guardando el grupo. Ya no se puede cancelar.';

  @override
  String get tricountUnknown =>
      'No se pudo confirmar si se creó el grupo. Revisa tus grupos antes de volver a intentarlo.';

  @override
  String get tricountFailed => 'No se creó el grupo.';

  @override
  String get tricountDone => 'Grupo importado';

  @override
  String get tricountAuthored =>
      'Los gastos importados aparecen como añadidos por ti.';

  @override
  String get tricountOriginal => 'El Tricount original sigue en línea.';

  @override
  String tricountSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count filas se han omitido.',
      one: '$count fila se ha omitido.',
    );
    return '$_temp0 Los saldos están incompletos.';
  }

  @override
  String get tricountLabels =>
      'Se ajustaron algunas etiquetas o nombres; los importes no cambiaron.';

  @override
  String get tricountOpen => 'Abrir el grupo';

  @override
  String get tricountUnofficial =>
      'Acceso no oficial: puede dejar de funcionar.';

  @override
  String get tricountPartialBalances => 'Saldos incompletos';

  @override
  String get tricountBalances => 'Saldos tras la importación';

  @override
  String get tricountCompare =>
      'Compara estos importes con los saldos finales de Tricount.';

  @override
  String get tricountZero => 'Todos los saldos están a cero.';

  @override
  String get tricountHomonyms =>
      'Las personas con el mismo nombre tendrán nombres distintos en el grupo nuevo.';

  @override
  String get tricountNoGroup => 'No se ha guardado ningún grupo ni gasto.';

  @override
  String get tricountInvite => 'Invitar a los miembros';

  @override
  String tricountSourceRow(int index) {
    return 'Fila $index';
  }

  @override
  String tricountToCopy(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members miembros',
      one: '$members miembro',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows filas por copiar',
      one: '$rows fila por copiar',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String tricountCopied(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members miembros',
      one: '$members miembro',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows filas copiadas',
      one: '$rows fila copiada',
    );
    return '$_temp0 · $_temp1';
  }
}
