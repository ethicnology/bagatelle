// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class BagatelleLocalizationsFr extends BagatelleLocalizations {
  BagatelleLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'Bagatelle';

  @override
  String get welcomeTagline => 'Partage les dépenses d’un séjour, sans compte.';

  @override
  String get createGroupButton => '+ Créer un groupe';

  @override
  String get waitingInvitation => 'Invitation en attente.';

  @override
  String get openingInvitation => 'Ouverture de l’invitation…';

  @override
  String get retainedInvitation =>
      'Invitation en attente. Elle s’ouvrira après cette action.';

  @override
  String get degradedGroup => 'Lecture seule — stockage indisponible';

  @override
  String get backupExportHint =>
      'Garde le lien d’invitation à part. Le fichier seul ne restaure pas le groupe.';

  @override
  String get backupImportHint =>
      'Ouvre le groupe avec le lien. L’identité de signature n’est pas restaurée.';

  @override
  String repaymentRateChanged(String newSats, String oldSats) {
    return 'Le taux a changé : $newSats sats au lieu de $oldSats. Vérifie le nouveau montant avant de confirmer.';
  }

  @override
  String repaymentApproveNewSats(String amount) {
    return 'Confirmer $amount sats';
  }

  @override
  String get joinWithInvitation => 'Rejoindre avec une invitation';

  @override
  String get discoverLisbonDemo => 'Découvrir le séjour Lisbonne';

  @override
  String get allMyGroups => 'Mes groupes';

  @override
  String get newGroupButton => '+ Nouveau groupe';

  @override
  String get inviteFriends => 'Inviter des amis';

  @override
  String get exitDemo => '← Quitter la démo';

  @override
  String get joinWithoutAccount => 'Rejoindre sans compte';

  @override
  String get invitationInputLabel => 'Lien ou fragment d’invitation';

  @override
  String get joinAction => 'Rejoindre';

  @override
  String get invitationEmptyError =>
      'Colle un lien d\'invitation #bagatelle=… avant de continuer.';

  @override
  String get invalidInvitation =>
      'Invitation invalide ou incompatible avec cet espace.';

  @override
  String get whoAreYou => 'Qui es-tu ?';

  @override
  String get identityConfirmed => 'Identité confirmée.';

  @override
  String get addExpenseButton => '+ Ajouter une dépense';

  @override
  String get seatUnavailable =>
      'Cette place n’est plus disponible. Choisis une autre place.';

  @override
  String get addMyNameTitle => 'Ajouter mon prénom';

  @override
  String get addMyNameButton => '+ Ajouter mon prénom';

  @override
  String get yourFirstName => 'Ton prénom';

  @override
  String get continueAction => 'Continuer';

  @override
  String get joinRequestAuthorized => 'Place autorisée';

  @override
  String get joinRequestClaim => 'Prendre ma place';

  @override
  String get joinRequestReady => 'Demande à envoyer';

  @override
  String get joinRequestWaiting => 'En attente d’autorisation';

  @override
  String joinRequestPrepared(String name) {
    return '$name, ta demande est prête.';
  }

  @override
  String joinRequestNeedsCreator(String name) {
    return 'La personne qui a créé le groupe doit autoriser ta place, $name.';
  }

  @override
  String get joinRequestReceiptUnknown =>
      'La réception de la demande n’est pas confirmée.';

  @override
  String get joinRequestReadOnly =>
      'Tu peux lire le groupe, mais pas encore y écrire.';

  @override
  String get joinRequestCopy => 'Copier la demande';

  @override
  String get joinRequestCopied => 'Demande copiée.';

  @override
  String get joinRequestSend => 'Envoyer la demande';

  @override
  String get joinRequestResend => 'Renvoyer';

  @override
  String get namedSlotRequestCopied =>
      'Demande copiée. Envoie-la à la personne qui a créé le groupe pour faire autoriser ta place.';

  @override
  String get pasteAction => 'Coller';

  @override
  String get enterValueError => 'Saisis une valeur.';

  @override
  String get joinGroupTitle => 'Rejoindre un groupe';

  @override
  String groupParticipantCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count participants',
      one: '$count participant',
    );
    return '$_temp0';
  }

  @override
  String get groupStartCurrency => 'Devise de départ';

  @override
  String get groupParticipantsSection => 'Participants';

  @override
  String get groupAdvancedOptions => 'Options avancées';

  @override
  String get groupAccountingSection => 'Comptabilité du groupe';

  @override
  String groupKeepFiatAndBitcoin(String currency) {
    return 'Garder $currency et bitcoin séparés';
  }

  @override
  String get groupFiatPolicyExplanation =>
      'Les dettes gardent leur devise ; les dépenses en bitcoin restent séparées.';

  @override
  String get groupParticipantPlaceholder => 'Ex. : Jules';

  @override
  String get groupAllInBitcoin => 'Tout en bitcoin';

  @override
  String get newGroupTitle => 'Nouveau groupe';

  @override
  String get groupNameRequired => 'Donne un nom à ton groupe.';

  @override
  String get ownFirstNameRequired => 'Indique au moins ton prénom.';

  @override
  String get createGroupError =>
      'Impossible de créer le groupe. Vérifie les champs.';

  @override
  String get groupNameLabel => 'Nom du groupe';

  @override
  String get groupNameExample => 'Par ex : Week-end Lyon';

  @override
  String get currencyLabel => 'Devise :';

  @override
  String get participantsLabel => 'Membres';

  @override
  String removeParticipant(String name) {
    return 'Retirer $name';
  }

  @override
  String get addParticipantTooltip => 'Ajouter le participant';

  @override
  String accountingPolicyLabel(String policy) {
    return 'Comptabilité : $policy';
  }

  @override
  String get fiatPreservedDefault => 'Fiat préservé (défaut)';

  @override
  String get satsStandardAtT0 => 'Standard sats à T0';

  @override
  String get fiatPreserved => 'Fiat préservé';

  @override
  String get creatingGroup => 'Création…';

  @override
  String get createGroupSubmit => 'Créer le groupe';

  @override
  String get addParticipantLabel => 'Ajouter un participant';

  @override
  String get addParticipantButton => '+ Ajouter un participant';

  @override
  String get backupFileName => 'groupe.bagatelle';

  @override
  String get lisbonTripTitle => 'Séjour Lisbonne';

  @override
  String get insecureBrowserNotice =>
      'Aperçu HTTP non sécurisé : utilise le lien HTTPS (ou l’APK) pour la persistance, l’export .bagatelle et la synchro.';

  @override
  String get readOnlyNotice =>
      'Onglet en lecture seule (un autre onglet Bagatelle est ouvert)';

  @override
  String get temporarySessionNotice =>
      'Session temporaire : les données ne seront pas conservées après la fermeture.';

  @override
  String get activateTab => 'Activer cet onglet';

  @override
  String get lostClaimNotice =>
      'Place déjà réclamée — choisir ou demander une place';

  @override
  String get loading => 'Chargement…';

  @override
  String get readOnlyAddExpense =>
      'Onglet en lecture seule (un autre onglet Bagatelle est ouvert). Active cet onglet pour ajouter une dépense.';

  @override
  String get actionFailed =>
      'Action impossible. Vérifie les données ou réessaie.';

  @override
  String get expenseDeleted => 'Dépense supprimée.';

  @override
  String get undoAction => 'Annuler';

  @override
  String get pasteManually => 'Coller manuellement';

  @override
  String get useAction => 'Utiliser';

  @override
  String get expensesTab => 'Dépenses';

  @override
  String get balancesTab => 'Soldes';

  @override
  String get owedToYou => 'On te doit';

  @override
  String get youOwe => 'Tu dois';

  @override
  String get yourBalance => 'Ton solde';

  @override
  String get alsoOwedToYou => 'On te doit aussi';

  @override
  String get youAlsoOwe => 'Tu dois aussi';

  @override
  String pendingSettlementRequests(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count demandes à consulter',
      one: '1 demande à consulter',
    );
    return '$_temp0';
  }

  @override
  String get noResults => 'Aucun résultat';

  @override
  String get noExpenses => 'Aucune dépense';

  @override
  String get firstExpenseButton => '+ Première dépense';

  @override
  String get today => 'Aujourd’hui';

  @override
  String get yesterday => 'Hier';

  @override
  String get redactedLabel => '[Libellé purgé]';

  @override
  String get settlement => 'Règlement';

  @override
  String get advance => 'Avance';

  @override
  String get refund => 'Remboursement';

  @override
  String get expense => 'Dépense';

  @override
  String get yourTripShare => 'Ta part du séjour';

  @override
  String get myShare => 'Ma part';

  @override
  String get youAdvanced => 'Ce que tu as avancé';

  @override
  String get groupTotal => 'Total du groupe';

  @override
  String get firstNameLabel => 'Prénom';

  @override
  String get addAction => 'Ajouter';

  @override
  String get bolt11InvoiceLabel => 'Facture Lightning';

  @override
  String expensePayerAmount(String payer, String amount) {
    return '$payer · $amount';
  }

  @override
  String expenseDate(String date) {
    return 'Date : $date';
  }

  @override
  String expenseCategory(String category) {
    return 'Catégorie : $category';
  }

  @override
  String expenseEditedBy(String name) {
    return 'Modifié par $name';
  }

  @override
  String get splitLabel => 'Répartition';

  @override
  String get editAction => 'Modifier';

  @override
  String get duplicateAction => 'Dupliquer';

  @override
  String get copyMempoolLink => 'Copier le lien mempool.space';

  @override
  String get deleteAction => 'Supprimer';

  @override
  String get redactLabelAction => 'Purger le libellé';

  @override
  String get redactReferenceAction => 'Purger la réf.';

  @override
  String get deleteExpenseTitle => 'Supprimer cette dépense ?';

  @override
  String get deleteExpenseConsequence =>
      'Cette action retire la dépense des soldes du groupe.';

  @override
  String get deleteExpenseAction => 'Supprimer la dépense';

  @override
  String get detailsRedacted => 'Détail purgé.';

  @override
  String get linkCopied => 'Lien copié.';

  @override
  String get saveAction => 'Enregistrer';

  @override
  String get whoPaid => 'Qui a payé ?';

  @override
  String get whoReceived => 'Qui a reçu ?';

  @override
  String totalPercentage(String percentage) {
    return 'Total : $percentage %';
  }

  @override
  String get rateFrozen => 'Cours T0 figé';

  @override
  String get rateSearching => 'Recherche du cours T0…';

  @override
  String get validateAmountSplit => 'Vérifie le montant et la répartition.';

  @override
  String get participantAddError => 'Impossible d’ajouter ce participant.';

  @override
  String get staleExpenseEdit =>
      'Cette dépense a été modifiée. Ferme et rouvre le détail.';

  @override
  String get groupChangedRetry =>
      'Le groupe a changé. Vérifie les parts puis réessaie.';

  @override
  String get expenseSaveError => 'Impossible d’enregistrer la dépense.';

  @override
  String get invoiceExpiredReceipt =>
      'Facture expirée : reçu historique uniquement.';

  @override
  String get invoiceAmountless => 'Facture sans montant : saisis un montant.';

  @override
  String get invoiceBadChecksum =>
      'Somme de contrôle de la facture Lightning invalide.';

  @override
  String get invoiceBadSignature =>
      'Signature de la facture Lightning invalide.';

  @override
  String get invoiceMalformed => 'Facture Lightning invalide.';

  @override
  String get invoiceTestNetworkRejected =>
      'Facture de test refusée sur le réseau principal.';

  @override
  String get invoiceDuplicateHash =>
      'Cette facture figure déjà dans les dépenses.';

  @override
  String get satsStandardBanner => 'Étalon sats · T0';

  @override
  String get provisionalRatesNotice =>
      'Cours T0 provisoire : des dépenses ne sont pas encore comptabilisées.';

  @override
  String get chooseRepaymentRequest => 'Quelle demande ?';

  @override
  String get repaymentWithoutRequest => 'Sans demande';

  @override
  String requestChoiceFrom(String name) {
    return '$name te demande';
  }

  @override
  String requestChoiceFor(String name) {
    return 'Demande à $name';
  }

  @override
  String settlementRequestFrom(String creditor, String amount) {
    return '$creditor te demande $amount.';
  }

  @override
  String get allBalanced => 'Tout est à l’équilibre';

  @override
  String get settlementDetailsBitcoin => 'Détails / Bitcoin';

  @override
  String get recordingPayment => 'Enregistrement…';

  @override
  String get markAsPaid => 'Marquer comme payé';

  @override
  String get repaymentRecorded => 'Remboursement enregistré';

  @override
  String get requestRecordedNoBalanceChange =>
      'Demande enregistrée · les soldes n’ont pas changé.';

  @override
  String settlementReminder(String debtor, String creditor, String amount) {
    return '$debtor → $creditor : $amount à régler hors Bagatelle.';
  }

  @override
  String get reminderCopied => 'Rappel copié.';

  @override
  String get settlementChangedError =>
      'Le règlement a changé ou n’a pas pu être enregistré.';

  @override
  String get confirmReceiptAction => 'Confirmer réception';

  @override
  String get receiptConfirmed => 'Réception confirmée';

  @override
  String get repaymentHistoryDetail => 'Détail du remboursement';

  @override
  String get repaymentHistoryRecorded => 'Noté';

  @override
  String get repaymentHistoryContested => 'Contesté';

  @override
  String get repaymentHistoryDisputeWithProof =>
      'Le remboursement n’est plus compté. L’autre partie peut confirmer avec le justificatif.';

  @override
  String get repaymentHistoryDisputeWithProofForViewer =>
      'Le remboursement n’est plus compté. Tu peux confirmer avec le justificatif.';

  @override
  String get repaymentHistoryDisputeWithoutProof =>
      'Le remboursement n’est plus compté. Sans preuve, il faut une nouvelle déclaration.';

  @override
  String get repaymentWithdrawMine => 'Retirer ma déclaration';

  @override
  String get repaymentWithdrawPrompt => 'Retirer cette déclaration ?';

  @override
  String get repaymentWithdrawConsequence =>
      'Elle restera dans l’historique, mais ne sera plus comptée.';

  @override
  String get repaymentHistoryPaidBitcoin => 'Payé en bitcoin :';

  @override
  String get repaymentHistoryReleasedFiat => 'Dette libérée :';

  @override
  String repaymentHistoryReleasedSummary(
    String payer,
    String payee,
    String fiat,
    String bitcoin,
  ) {
    return 'Remboursement de $payer à $payee. Dette libérée : $fiat. Payé en bitcoin : $bitcoin.';
  }

  @override
  String get settlementWithdrawn => 'Retiré';

  @override
  String get recreateWithProof => 'Retire puis recrée avec preuve';

  @override
  String get loadingReference => 'Chargement de la référence…';

  @override
  String get localReferenceReadError =>
      'Impossible de lire la référence locale.';

  @override
  String get contestAction => 'Contester';

  @override
  String get withdrawAction => 'Retirer';

  @override
  String get settlementRecorded => 'Règlement enregistré.';

  @override
  String get invalidAmount => 'Saisis un montant valide.';

  @override
  String get confirmOverpayment =>
      'Confirme le sur-paiement avant d’enregistrer.';

  @override
  String get waitForValidRate => 'Attends un taux de conversion valide.';

  @override
  String get currentRateUnavailable => 'Taux actuel indisponible.';

  @override
  String get repaymentConversionOutOfRange =>
      'Le montant converti en sats dépasse la limite.';

  @override
  String get paymentHashUnverified =>
      'Hash de paiement : référence non vérifiée.';

  @override
  String get invalidLightningProof => 'Preuve Lightning invalide.';

  @override
  String get onlySettlementParties =>
      'Seules les deux parties peuvent noter ce règlement.';

  @override
  String get debtChangedConfirmOverpayment =>
      'Le montant dû a changé. Confirme le sur-paiement.';

  @override
  String get settlementSaveError => 'Impossible d’enregistrer le règlement.';

  @override
  String get retryPrivateRepaymentReference => 'Réessayer';

  @override
  String get settlementSavedWithoutPrivateRef =>
      'Règlement enregistré sans la référence privée.';

  @override
  String get lightningInputFormat =>
      'Saisis le hash ou la facture Lightning, puis la préimage.';

  @override
  String get preimageHexError =>
      'La preimage doit contenir 64 caractères hexadécimaux.';

  @override
  String get invalidLightningInvoice => 'Facture Lightning invalide.';

  @override
  String get preimageMismatch => 'La preimage ne correspond pas à la facture.';

  @override
  String get invalidOnchainReference => 'Référence on-chain invalide.';

  @override
  String get verificationNoProof => 'Sans preuve';

  @override
  String get verificationUnverifiedRef => 'Référence non vérifiée';

  @override
  String get verificationPreimage => 'Préimage conforme à la facture';

  @override
  String get verificationContested => 'Paiement contesté';

  @override
  String get preparingInvitation => 'Préparation de l’invitation…';

  @override
  String get inviteReadAccess =>
      'Toute personne qui a le lien peut lire les dépenses du groupe.';

  @override
  String get invitePreparationError =>
      'Impossible de préparer cette invitation.';

  @override
  String get invitePreparationRetry =>
      'Impossible de préparer cette invitation. Réessaie.';

  @override
  String get advanced => 'Avancé';

  @override
  String get groupLink => 'Lien du groupe';

  @override
  String reservedGroupLink(String name) {
    return 'Lien réservé · $name';
  }

  @override
  String get shareGroupLink => 'Partager le lien du groupe';

  @override
  String get shareReservedLink => 'Partager le lien réservé';

  @override
  String get invitationLinkCopied => 'Lien d’invitation copié.';

  @override
  String get shareTextSummary => 'Partager un récapitulatif texte';

  @override
  String get summaryCopied => 'Résumé copié dans le presse-papiers';

  @override
  String groupSummaryTotal(String amount) {
    return 'Total du groupe : $amount';
  }

  @override
  String summaryPendingT0Expenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dépenses attendent un cours T0 définitif.',
      one: '$count dépense attend un cours T0 définitif.',
    );
    return '$_temp0';
  }

  @override
  String get balancesHeading => 'Soldes :';

  @override
  String get repaymentsHeading => 'Remboursements :';

  @override
  String get noRepaymentsPlanned => 'Aucun remboursement à prévoir.';

  @override
  String summaryMemberBalance(String name, String amount) {
    return '$name : $amount';
  }

  @override
  String summaryRepayment(String debtor, String creditor, String amount) {
    return '$debtor → $creditor : $amount';
  }

  @override
  String get settingsDisplay => 'Affichage';

  @override
  String get settingsAppearance => 'Apparence';

  @override
  String get settingsGroupAndData => 'Groupe et données';

  @override
  String get settingsSharing => 'Partage';

  @override
  String get settingsStorage => 'Stockage';

  @override
  String get settingsTechnical => 'Options techniques';

  @override
  String get satsExplanation => 'Les sats sont de petites unités de bitcoin.';

  @override
  String get dismissSatsExplanation => 'Masquer l’explication des sats';

  @override
  String get settings => 'Réglages';

  @override
  String get enableBauhausPaper => 'Activer Bauhaus Paper';

  @override
  String get enableOled => 'Activer OLED';

  @override
  String get bitcoinUnit => 'Unité Bitcoin';

  @override
  String bitcoinUnitValue(String unit) {
    return 'Unité Bitcoin : $unit';
  }

  @override
  String get participantsAddRename => 'Participants (ajouter / renommer)';

  @override
  String get timeTravelShort => 'Et si gardé en BTC';

  @override
  String get timeTravelQuestion => 'Et si gardé en bitcoin ?';

  @override
  String get advancedRelaysKeys => 'Avancé : Relais & Clés';

  @override
  String get synchronize => 'Synchroniser';

  @override
  String get groupShareUnsharedDevice =>
      'Enregistré sur cet appareil, pas encore partagé';

  @override
  String get groupShareUnshared =>
      'Enregistré sur ce téléphone, pas encore partagé';

  @override
  String get groupShareNoPending => 'Aucune écriture en attente';

  @override
  String get groupShareTemporary => 'Session temporaire.';

  @override
  String get groupShareUnknown => 'État du partage inconnu.';

  @override
  String get noRelaysConfigured => 'Aucun relais configuré.';

  @override
  String syncStatus(String status) {
    return 'Synchronisation : $status.';
  }

  @override
  String get syncAccepted => 'publication acceptée';

  @override
  String get syncDeferred => 'publication différée';

  @override
  String get syncRejected => 'aucun relais n’a accepté la publication';

  @override
  String get syncUpToDate => 'à jour';

  @override
  String get exportBackup => 'Exporter .bagatelle';

  @override
  String get backupExported => 'Sauvegarde .bagatelle exportée.';

  @override
  String get backupHandedOff =>
      'Sauvegarde transmise — vérifie que le fichier est bien enregistré.';

  @override
  String get importBackup => 'Importer .bagatelle';

  @override
  String get backupMerged => 'Sauvegarde fusionnée.';

  @override
  String renameParticipant(String name) {
    return 'Renommer $name';
  }

  @override
  String get renameParticipantTitle => 'Renommer le participant';

  @override
  String get participantRenamed => 'Participant renommé.';

  @override
  String get participantAdded => 'Participant ajouté.';

  @override
  String get relaysAndKeys => 'Relais & Clés';

  @override
  String get nostrRelays => 'Relais Nostr';

  @override
  String get mySeatPublicKey => 'Clé publique de ma place';

  @override
  String get authorizeSeat => 'Autoriser une place';

  @override
  String get publicKeyCopied => 'Clé publique copiée.';

  @override
  String get memberIdPublicKeyLabel => 'Identifiant m0… et clé publique';

  @override
  String get authorizeAction => 'Autoriser';

  @override
  String get seatAuthorized => 'Place autorisée.';

  @override
  String get relaysSaved => 'Relais enregistrés.';

  @override
  String get relayValidationError =>
      'Saisis jusqu’à huit adresses de relais valides en wss://.';

  @override
  String get relaySaveError => 'Impossible d’enregistrer les relais.';

  @override
  String get relayAddressesLabel => 'Adresses wss:// séparées par des virgules';

  @override
  String get saveRelays => 'Enregistrer les relais';

  @override
  String get closeOtherTabError =>
      'Ferme l’autre onglet Bagatelle, puis réessaie.';

  @override
  String get tabActivationError => 'Impossible d’activer cet onglet. Réessaie.';

  @override
  String get openWorkspaceError => 'Impossible d’ouvrir l’espace Bagatelle.';

  @override
  String get preparingLisbonDemo => 'Préparation de la démo Lisbonne…';

  @override
  String get openingApp => 'Ouverture de Bagatelle…';

  @override
  String get continueTemporary => 'Continuer en session temporaire';

  @override
  String get language => 'Langue';

  @override
  String get languageSystem => 'Système';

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
  String get showFiatExpenses => 'Voir les dépenses en euros';

  @override
  String get showFiatBalances => 'Voir les soldes en euros';

  @override
  String showCurrencyExpenses(String currency) {
    return 'Voir les dépenses en $currency';
  }

  @override
  String showCurrencyBalances(String currency) {
    return 'Voir les soldes en $currency';
  }

  @override
  String get showBitcoinExpenses => 'Voir les dépenses en bitcoin';

  @override
  String get showBitcoinBalances => 'Voir les soldes en bitcoin';

  @override
  String get openBitcoinBalances => 'Voir les soldes Bitcoin';

  @override
  String get bitcoinRepayments => 'Règlements en bitcoin';

  @override
  String get bitcoinOnlyRepayments =>
      'Dans ce groupe, les remboursements se font en bitcoin.';

  @override
  String get rateUnavailable => 'Cours Bitcoin indisponible';

  @override
  String get balanceWaitingForRate => 'Solde en attente du cours';

  @override
  String get pendingRateExplanation =>
      'Les dépenses en attente seront comptées quand le cours de la dépense sera confirmé.';

  @override
  String get provisionalRate => 'Cours provisoire';

  @override
  String get atBalance => 'Quitte';

  @override
  String get shortGroup => 'Groupe';

  @override
  String get shortShare => 'Ta part';

  @override
  String get youMember => 'Toi';

  @override
  String get paidByYou => 'Payé par toi';

  @override
  String get expenseAddedByYou => 'Ajouté par toi';

  @override
  String expenseAddedBy(String member) {
    return 'Ajouté par $member';
  }

  @override
  String get receivedByYou => 'Reçu par toi';

  @override
  String get editedByYou => 'Modifié par toi';

  @override
  String get searchAndFilter => 'Rechercher et filtrer';

  @override
  String get expenseDetail => 'Détail de la dépense';

  @override
  String get moreOptions => 'Plus d’options';

  @override
  String get repayments => 'Remboursements';

  @override
  String oweToMember(String name) {
    return 'Tu dois à $name';
  }

  @override
  String memberOwesYou(String name) {
    return '$name te doit';
  }

  @override
  String showSettlementHistory(int count) {
    return 'Voir l’historique ($count)';
  }

  @override
  String hideSettlementHistory(int count) {
    return 'Masquer l’historique ($count)';
  }

  @override
  String get recordingBalancePreview =>
      'Aperçu · remboursement en cours d’enregistrement';

  @override
  String expenseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dépenses',
      one: '$count dépense',
    );
    return '$_temp0';
  }

  @override
  String otherSettlements(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count règlements entre amis',
      one: '$count règlement entre amis',
    );
    return '$_temp0';
  }

  @override
  String get entryFinish => 'Terminer';

  @override
  String get entryAmount => 'Saisir le montant';

  @override
  String get entryTitle => 'Titre de la dépense';

  @override
  String entryForCount(int count) {
    return 'Pour $count';
  }

  @override
  String get expenseAdded => 'Dépense ajoutée';

  @override
  String get entryCategory => 'Catégorie';

  @override
  String get refundedShare => 'Part remboursée';

  @override
  String debtBetween(String debtor, String creditor, String amount) {
    return '$debtor doit $amount à $creditor.';
  }

  @override
  String repaymentBetween(String payer, String payee, String amount) {
    return 'Remboursement de $payer à $payee : $amount.';
  }

  @override
  String get entryFinishLong => 'Terminer la saisie';

  @override
  String entryPerPerson(String amount) {
    return '$amount/pers.';
  }

  @override
  String get splitEqualShort => 'Égal';

  @override
  String get splitPartsShort => 'Parts';

  @override
  String get splitParticipants => 'Participants';

  @override
  String get splitQuote => 'Quote-part';

  @override
  String get splitAmountEntered => 'Montant saisi';

  @override
  String get splitPercentColumn => 'Pourcentage';

  @override
  String splitAmountFor(String name) {
    return 'Montant · $name';
  }

  @override
  String splitSelectionCount(int selected, int total) {
    return '$selected sur $total personnes';
  }

  @override
  String get splitComplete => 'Tout est réparti';

  @override
  String get splitRemainder => 'Reste';

  @override
  String get splitExcess => 'En trop';

  @override
  String get splitDistributeRemainder => 'Répartir le reste';

  @override
  String get splitFixedExceedsTotal =>
      'Les parts fixes dépassent le montant de la dépense.';

  @override
  String get splitExactRequired =>
      'Les montants doivent couvrir exactement la dépense.';

  @override
  String get splitPercentRequired =>
      'Entre une valeur positive par personne ; le total doit faire 100 %.';

  @override
  String get pendingRepaymentUnposted => 'Pas encore compté';

  @override
  String get pendingRepaymentUndo => 'Annuler l’enregistrement';

  @override
  String get pendingRepaymentFinishFirst =>
      'Vérifie ou annule d’abord le remboursement précédent.';

  @override
  String get finishExpenseBeforeGroupSwitch =>
      'Termine ou ferme la dépense avant de changer de groupe.';

  @override
  String get pendingRepaymentChecking => 'Vérification du journal…';

  @override
  String get pendingRepaymentUncertain => 'Écriture non confirmée.';

  @override
  String get pendingRepaymentCheckAgain => 'Revérifier';

  @override
  String get pendingRepaymentReview => 'Vérifier le remboursement';

  @override
  String get pendingRepaymentWriting => 'Enregistrement du remboursement…';

  @override
  String get repaymentTitle => 'Remboursement';

  @override
  String repaymentPaidTo(String amount, String name) {
    return 'J’ai versé $amount à $name';
  }

  @override
  String repaymentReceivedFrom(String amount, String name) {
    return 'J’ai reçu $amount de $name';
  }

  @override
  String get repaymentAmountPaid => 'Montant versé';

  @override
  String get repaymentAmountReceived => 'Montant reçu';

  @override
  String repaymentCurrentDebt(String amount) {
    return 'Dette actuelle : $amount';
  }

  @override
  String get repaymentNoMoneySent =>
      'Bagatelle enregistre le remboursement, l’app n’envoie pas d’argent.';

  @override
  String repaymentRemainingBeforeRecalculation(String amount) {
    return 'Il reste $amount avant recalcul des dettes du groupe.';
  }

  @override
  String repaymentExcessBeforeRecalculation(String amount) {
    return 'Le montant saisi dépasse ce remboursement de $amount, avant recalcul des dettes du groupe.';
  }

  @override
  String repaymentConfirmExcess(String amount) {
    return 'Confirmer $amount de trop';
  }

  @override
  String repaymentConfirmChangedDebt(String amount) {
    return 'Confirmer la dette actualisée de $amount';
  }

  @override
  String get repaymentConfirmExcessFirst =>
      'Confirme l’excédent pour continuer.';

  @override
  String get previousProofLightning => 'Preuve Lightning';

  @override
  String get previousProofSharedReference => 'Référence Bitcoin partagée';

  @override
  String get previousProofExternal => 'Reçu externe';

  @override
  String get previousProofPrivateReference => 'Référence Bitcoin privée';

  @override
  String get previousProofChoose =>
      'Choisis quoi faire du justificatif précédent.';

  @override
  String get previousProofEnterReplacement =>
      'Saisis un nouveau justificatif valide.';

  @override
  String previousProofType(String type) {
    return 'Justificatif précédent : $type';
  }

  @override
  String previousProofKept(String type) {
    return 'Justificatif conservé : $type';
  }

  @override
  String get previousProofWillReplace =>
      'Le nouveau justificatif remplacera le précédent.';

  @override
  String get previousProofWillRemove => 'Aucun justificatif ne sera joint.';

  @override
  String get previousProofPaymentChanged =>
      'Le montant ou le mode de paiement a changé. Vérifie le justificatif.';

  @override
  String get previousProofKeep => 'Garder';

  @override
  String get previousProofReplace => 'Remplacer';

  @override
  String get previousProofRemove => 'Retirer';

  @override
  String get previousProofNew => 'Nouveau justificatif';

  @override
  String get repaymentEvidence => 'Justificatif de paiement';

  @override
  String get repaymentRecordAction => 'Enregistrer le remboursement';

  @override
  String get repaymentNoLinkedRequest => 'Aucune demande liée.';

  @override
  String get repaymentNewDeclaration => 'Nouvelle déclaration';

  @override
  String repaymentRequestDebt(String amount, String name) {
    return 'Demander $amount à $name';
  }

  @override
  String get repaymentRequestWaitForBalance =>
      'Attends que le remboursement soit enregistré ou annulé avant de demander ce montant.';

  @override
  String get repaymentRequestBlocked =>
      'Un remboursement est en attente pour cette dette. Enregistre-le ou annule-le avant de faire une demande.';

  @override
  String get repaymentRequestAmount => 'Montant demandé';

  @override
  String repaymentRequestHeading(String amount, String name) {
    return 'Demande de $amount à $name';
  }

  @override
  String repaymentReminderText(String amount, String name, String group) {
    return '$name, tu me dois $amount ($group).';
  }

  @override
  String get repaymentCopyReminder => 'Copier le rappel';

  @override
  String get repaymentShareReminder => 'Partager un rappel';

  @override
  String get repaymentBackToRecord => 'Enregistrer un paiement reçu';

  @override
  String get repaymentReminderNotice =>
      'Ce rappel n’enregistre ni n’envoie de paiement.';

  @override
  String get repaymentViewRequest => 'Voir la demande';

  @override
  String get repaymentReminderUnavailable =>
      'Le rappel doit correspondre à une dette actuelle.';

  @override
  String pendingRepaymentPaidTo(String amount, String name) {
    return '$amount versés à $name';
  }

  @override
  String pendingRepaymentReceivedFrom(String amount, String name) {
    return '$amount reçus de $name';
  }

  @override
  String get pendingRepaymentMaximum => 'max. 8 s';

  @override
  String pendingRepaymentGroup(String group) {
    return 'Groupe : $group';
  }

  @override
  String get pendingRepaymentWaiting => 'En attente';

  @override
  String get tricountImport => 'Importer un Tricount';

  @override
  String get tricountWeb =>
      'L’import Tricount est disponible dans l’application mobile, pas dans le navigateur.';

  @override
  String get tricountPersistent =>
      'L’import nécessite un espace de stockage permanent.';

  @override
  String get tricountLink => 'Lien de partage Tricount';

  @override
  String get tricountInvalid =>
      'Ce lien n’est pas reconnu. Colle le lien de partage Tricount.';

  @override
  String get tricountPrivacy => 'Avant de lire le lien';

  @override
  String get tricountPrivacyBody =>
      'Tricount verra le lien et ton adresse IP. Bagatelle ne lui envoie ni ton identité Bagatelle ni les données du nouveau groupe, et n’enregistre pas le lien.';

  @override
  String get tricountCopyOnly =>
      'Copie unique dans un nouveau groupe. L’original ne change pas et les ajouts futurs ne suivent pas. Photos et pièces jointes exclues.';

  @override
  String get tricountRead => 'Lire le Tricount';

  @override
  String get tricountFetching => 'Lecture du Tricount…';

  @override
  String get tricountOffline => 'Pas de connexion Internet';

  @override
  String get tricountTimeout => 'Tricount met trop de temps à répondre';

  @override
  String get tricountRefused => 'Lien refusé ou introuvable';

  @override
  String get tricountAppVersionRefused =>
      'Tricount n\'accepte plus cette version de l\'import. Mets Bagatelle à jour.';

  @override
  String get tricountCurrency => 'Devise non prise en charge';

  @override
  String get tricountUnreadable => 'Format Tricount illisible';

  @override
  String get tricountChangeLink => 'Changer le lien';

  @override
  String get tricountRetry => 'Réessayer';

  @override
  String get tricountCancel => 'Annuler';

  @override
  String get tricountClose => 'Fermer';

  @override
  String get tricountPreview => 'Aperçu de l’import';

  @override
  String get tricountOnePerson =>
      'Une seule personne importe le Tricount, puis invite les autres.';

  @override
  String get tricountRepaymentsIncluded =>
      'Les remboursements déjà faits sont pris en compte.';

  @override
  String tricountIncomplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lignes ne seront pas importées.',
      one: '$count ligne ne sera pas importée.',
    );
    return '$_temp0 Les soldes sont incomplets.';
  }

  @override
  String get tricountUnconfirmed =>
      'Format de remboursement ou de revenu non pris en charge.';

  @override
  String get tricountInactive => 'Ligne non active, non importée.';

  @override
  String get tricountUnreadableRow => 'Ligne illisible, non importée.';

  @override
  String get tricountLimits =>
      'Ce Tricount dépasse les limites d’import de Bagatelle.';

  @override
  String get tricountEmpty =>
      'Aucune dépense à copier. Tu peux créer le groupe avec ses membres.';

  @override
  String get tricountChoose => 'Choisir qui je suis';

  @override
  String get tricountCreate => 'Créer le nouveau groupe';

  @override
  String get tricountCreating => 'Création du groupe…';

  @override
  String get tricountCanCancel => 'Tu peux encore annuler la préparation.';

  @override
  String get tricountCommitting =>
      'Enregistrement en cours. L’annulation n’est plus possible.';

  @override
  String get tricountUnknown =>
      'Impossible de confirmer si le groupe a été créé. Vérifie tes groupes avant de réessayer.';

  @override
  String get tricountFailed => 'Le groupe n’a pas été créé.';

  @override
  String get tricountDone => 'Groupe importé';

  @override
  String get tricountAuthored =>
      'Les dépenses importées apparaissent comme ajoutées par toi.';

  @override
  String get tricountOriginal => 'L’ancien Tricount reste en ligne.';

  @override
  String tricountSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lignes ont été ignorées.',
      one: '$count ligne a été ignorée.',
    );
    return '$_temp0 Les soldes sont incomplets.';
  }

  @override
  String get tricountLabels =>
      'Des libellés ou des noms ont été ajustés ; les montants n’ont pas changé.';

  @override
  String get tricountOpen => 'Ouvrir le groupe';

  @override
  String get tricountUnofficial =>
      'Accès non officiel : il peut cesser de fonctionner.';

  @override
  String get tricountPartialBalances => 'Soldes incomplets';

  @override
  String get tricountBalances => 'Soldes après import';

  @override
  String get tricountCompare =>
      'Compare ces montants avec les soldes finaux de Tricount.';

  @override
  String get tricountZero => 'Tout le monde est quitte.';

  @override
  String get tricountHomonyms =>
      'Les personnes qui portent le même nom auront des noms distincts dans le nouveau groupe.';

  @override
  String get tricountNoGroup => 'Aucun groupe ni dépense n’a été enregistré.';

  @override
  String get tricountInvite => 'Inviter les membres';

  @override
  String tricountSourceRow(int index) {
    return 'Ligne $index';
  }

  @override
  String tricountToCopy(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members membres',
      one: '$members membre',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows lignes à copier',
      one: '$rows ligne à copier',
      zero: '0 lignes à copier',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String tricountCopied(int members, int rows) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members membres',
      one: '$members membre',
    );
    String _temp1 = intl.Intl.pluralLogic(
      rows,
      locale: localeName,
      other: '$rows lignes copiées',
      one: '$rows ligne copiée',
      zero: '0 lignes copiées',
    );
    return '$_temp0 · $_temp1';
  }
}
