import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_hy.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_uk.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of BagatelleLocalizations
/// returned by `BagatelleLocalizations.of(context)`.
///
/// Applications need to include `BagatelleLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: BagatelleLocalizations.localizationsDelegates,
///   supportedLocales: BagatelleLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the BagatelleLocalizations.supportedLocales
/// property.
abstract class BagatelleLocalizations {
  BagatelleLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static BagatelleLocalizations? of(BuildContext context) {
    return Localizations.of<BagatelleLocalizations>(
      context,
      BagatelleLocalizations,
    );
  }

  static const LocalizationsDelegate<BagatelleLocalizations> delegate =
      _BagatelleLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('fr'),
    Locale('hy'),
    Locale('ru'),
    Locale('uk'),
  ];

  /// User-facing message: appTitle.
  ///
  /// In en, this message translates to:
  /// **'Bagatelle'**
  String get appTitle;

  /// User-facing message: welcomeTagline.
  ///
  /// In en, this message translates to:
  /// **'Share trip expenses, without an account.'**
  String get welcomeTagline;

  /// User-facing message: createGroupButton.
  ///
  /// In en, this message translates to:
  /// **'+ Create a group'**
  String get createGroupButton;

  /// No description provided for @waitingInvitation.
  ///
  /// In en, this message translates to:
  /// **'Invitation waiting.'**
  String get waitingInvitation;

  /// No description provided for @openingInvitation.
  ///
  /// In en, this message translates to:
  /// **'Opening invitation…'**
  String get openingInvitation;

  /// No description provided for @retainedInvitation.
  ///
  /// In en, this message translates to:
  /// **'Invitation waiting. It will open after this action.'**
  String get retainedInvitation;

  /// No description provided for @degradedGroup.
  ///
  /// In en, this message translates to:
  /// **'Read-only — storage unavailable'**
  String get degradedGroup;

  /// No description provided for @backupExportHint.
  ///
  /// In en, this message translates to:
  /// **'Keep the invitation link separately. The file alone cannot restore the group.'**
  String get backupExportHint;

  /// No description provided for @backupImportHint.
  ///
  /// In en, this message translates to:
  /// **'Open the group with its invitation link first. The backup does not restore your signing identity.'**
  String get backupImportHint;

  /// No description provided for @repaymentRateChanged.
  ///
  /// In en, this message translates to:
  /// **'The rate changed: {newSats} sats instead of {oldSats}. Check the new amount before confirming.'**
  String repaymentRateChanged(String newSats, String oldSats);

  /// No description provided for @repaymentApproveNewSats.
  ///
  /// In en, this message translates to:
  /// **'Confirm {amount} sats'**
  String repaymentApproveNewSats(String amount);

  /// User-facing message: joinWithInvitation.
  ///
  /// In en, this message translates to:
  /// **'Join with an invitation'**
  String get joinWithInvitation;

  /// User-facing message: discoverLisbonDemo.
  ///
  /// In en, this message translates to:
  /// **'Discover the Lisbon trip'**
  String get discoverLisbonDemo;

  /// User-facing message: allMyGroups.
  ///
  /// In en, this message translates to:
  /// **'All my groups'**
  String get allMyGroups;

  /// User-facing message: newGroupButton.
  ///
  /// In en, this message translates to:
  /// **'+ New group'**
  String get newGroupButton;

  /// User-facing message: inviteFriends.
  ///
  /// In en, this message translates to:
  /// **'Invite friends'**
  String get inviteFriends;

  /// User-facing message: exitDemo.
  ///
  /// In en, this message translates to:
  /// **'← Exit demo'**
  String get exitDemo;

  /// User-facing message: joinWithoutAccount.
  ///
  /// In en, this message translates to:
  /// **'Join without an account'**
  String get joinWithoutAccount;

  /// User-facing message: invitationInputLabel.
  ///
  /// In en, this message translates to:
  /// **'Invitation link or fragment'**
  String get invitationInputLabel;

  /// User-facing message: joinAction.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get joinAction;

  /// User-facing message: invitationEmptyError.
  ///
  /// In en, this message translates to:
  /// **'Paste a #bagatelle=… invitation link before continuing.'**
  String get invitationEmptyError;

  /// User-facing message: invalidInvitation.
  ///
  /// In en, this message translates to:
  /// **'Invalid invitation or incompatible with this workspace.'**
  String get invalidInvitation;

  /// User-facing message: whoAreYou.
  ///
  /// In en, this message translates to:
  /// **'Who are you?'**
  String get whoAreYou;

  /// User-facing message: identityConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Identity confirmed.'**
  String get identityConfirmed;

  /// User-facing message: addExpenseButton.
  ///
  /// In en, this message translates to:
  /// **'+ Add an expense'**
  String get addExpenseButton;

  /// User-facing message: seatUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This place is no longer available. Choose another place.'**
  String get seatUnavailable;

  /// User-facing message: addMyNameTitle.
  ///
  /// In en, this message translates to:
  /// **'Add my first name'**
  String get addMyNameTitle;

  /// User-facing message: addMyNameButton.
  ///
  /// In en, this message translates to:
  /// **'+ Add my first name'**
  String get addMyNameButton;

  /// User-facing message: yourFirstName.
  ///
  /// In en, this message translates to:
  /// **'Your first name'**
  String get yourFirstName;

  /// User-facing message: continueAction.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueAction;

  /// No description provided for @joinRequestAuthorized.
  ///
  /// In en, this message translates to:
  /// **'Place authorized'**
  String get joinRequestAuthorized;

  /// No description provided for @joinRequestClaim.
  ///
  /// In en, this message translates to:
  /// **'Claim my place'**
  String get joinRequestClaim;

  /// No description provided for @joinRequestReady.
  ///
  /// In en, this message translates to:
  /// **'Request ready to send'**
  String get joinRequestReady;

  /// No description provided for @joinRequestWaiting.
  ///
  /// In en, this message translates to:
  /// **'Awaiting authorization'**
  String get joinRequestWaiting;

  /// No description provided for @joinRequestPrepared.
  ///
  /// In en, this message translates to:
  /// **'{name}, your request is ready.'**
  String joinRequestPrepared(String name);

  /// No description provided for @joinRequestNeedsCreator.
  ///
  /// In en, this message translates to:
  /// **'{name}, the person who created the group must authorize your place.'**
  String joinRequestNeedsCreator(String name);

  /// No description provided for @joinRequestReceiptUnknown.
  ///
  /// In en, this message translates to:
  /// **'Receipt of the request is not confirmed.'**
  String get joinRequestReceiptUnknown;

  /// No description provided for @joinRequestReadOnly.
  ///
  /// In en, this message translates to:
  /// **'You can read the group but cannot write yet.'**
  String get joinRequestReadOnly;

  /// No description provided for @joinRequestCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy request'**
  String get joinRequestCopy;

  /// No description provided for @joinRequestCopied.
  ///
  /// In en, this message translates to:
  /// **'Request copied.'**
  String get joinRequestCopied;

  /// No description provided for @joinRequestSend.
  ///
  /// In en, this message translates to:
  /// **'Send request'**
  String get joinRequestSend;

  /// No description provided for @joinRequestResend.
  ///
  /// In en, this message translates to:
  /// **'Resend'**
  String get joinRequestResend;

  /// User-facing message: namedSlotRequestCopied.
  ///
  /// In en, this message translates to:
  /// **'Request copied. Send it to the person who created the group to authorize your place.'**
  String get namedSlotRequestCopied;

  /// User-facing message: pasteAction.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get pasteAction;

  /// User-facing message: enterValueError.
  ///
  /// In en, this message translates to:
  /// **'Enter a value.'**
  String get enterValueError;

  /// No description provided for @joinGroupTitle.
  ///
  /// In en, this message translates to:
  /// **'Join a group'**
  String get joinGroupTitle;

  /// No description provided for @groupParticipantCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {1 participant} other {{count} participants}}'**
  String groupParticipantCount(int count);

  /// No description provided for @groupStartCurrency.
  ///
  /// In en, this message translates to:
  /// **'Starting currency'**
  String get groupStartCurrency;

  /// No description provided for @groupParticipantsSection.
  ///
  /// In en, this message translates to:
  /// **'Participants'**
  String get groupParticipantsSection;

  /// No description provided for @groupAdvancedOptions.
  ///
  /// In en, this message translates to:
  /// **'Advanced options'**
  String get groupAdvancedOptions;

  /// No description provided for @groupAccountingSection.
  ///
  /// In en, this message translates to:
  /// **'Group accounting'**
  String get groupAccountingSection;

  /// No description provided for @groupKeepFiatAndBitcoin.
  ///
  /// In en, this message translates to:
  /// **'Keep {currency} and bitcoin separate'**
  String groupKeepFiatAndBitcoin(String currency);

  /// No description provided for @groupFiatPolicyExplanation.
  ///
  /// In en, this message translates to:
  /// **'Debts keep their currency; bitcoin expenses stay separate.'**
  String get groupFiatPolicyExplanation;

  /// No description provided for @groupParticipantPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'E.g. Jules'**
  String get groupParticipantPlaceholder;

  /// No description provided for @groupAllInBitcoin.
  ///
  /// In en, this message translates to:
  /// **'Everything in bitcoin'**
  String get groupAllInBitcoin;

  /// User-facing message: newGroupTitle.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get newGroupTitle;

  /// User-facing message: groupNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Give the group a name.'**
  String get groupNameRequired;

  /// User-facing message: ownFirstNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter at least your first name.'**
  String get ownFirstNameRequired;

  /// User-facing message: createGroupError.
  ///
  /// In en, this message translates to:
  /// **'Unable to create the group. Check the fields.'**
  String get createGroupError;

  /// User-facing message: groupNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get groupNameLabel;

  /// User-facing message: groupNameExample.
  ///
  /// In en, this message translates to:
  /// **'E.g. Lyon weekend'**
  String get groupNameExample;

  /// User-facing message: currencyLabel.
  ///
  /// In en, this message translates to:
  /// **'Currency:'**
  String get currencyLabel;

  /// User-facing message: participantsLabel.
  ///
  /// In en, this message translates to:
  /// **'Participants'**
  String get participantsLabel;

  /// User-facing message: removeParticipant.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String removeParticipant(String name);

  /// User-facing message: addParticipantTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add participant'**
  String get addParticipantTooltip;

  /// User-facing message: accountingPolicyLabel.
  ///
  /// In en, this message translates to:
  /// **'Accounting: {policy}'**
  String accountingPolicyLabel(String policy);

  /// User-facing message: fiatPreservedDefault.
  ///
  /// In en, this message translates to:
  /// **'Fiat preserved (default)'**
  String get fiatPreservedDefault;

  /// User-facing message: satsStandardAtT0.
  ///
  /// In en, this message translates to:
  /// **'Standard sats at T0'**
  String get satsStandardAtT0;

  /// User-facing message: fiatPreserved.
  ///
  /// In en, this message translates to:
  /// **'Fiat preserved'**
  String get fiatPreserved;

  /// User-facing message: creatingGroup.
  ///
  /// In en, this message translates to:
  /// **'Creating…'**
  String get creatingGroup;

  /// User-facing message: createGroupSubmit.
  ///
  /// In en, this message translates to:
  /// **'Create group'**
  String get createGroupSubmit;

  /// User-facing message: addParticipantLabel.
  ///
  /// In en, this message translates to:
  /// **'Add a participant'**
  String get addParticipantLabel;

  /// User-facing message: addParticipantButton.
  ///
  /// In en, this message translates to:
  /// **'+ Add a participant'**
  String get addParticipantButton;

  /// User-facing message: backupFileName.
  ///
  /// In en, this message translates to:
  /// **'group.bagatelle'**
  String get backupFileName;

  /// User-facing message: lisbonTripTitle.
  ///
  /// In en, this message translates to:
  /// **'Lisbon trip'**
  String get lisbonTripTitle;

  /// User-facing message: insecureBrowserNotice.
  ///
  /// In en, this message translates to:
  /// **'Insecure HTTP preview: use the HTTPS link (or the APK) for persistence, .bagatelle export and sync.'**
  String get insecureBrowserNotice;

  /// User-facing message: readOnlyNotice.
  ///
  /// In en, this message translates to:
  /// **'Read-only tab (another Bagatelle tab is open)'**
  String get readOnlyNotice;

  /// User-facing message: temporarySessionNotice.
  ///
  /// In en, this message translates to:
  /// **'Temporary session: data will not be kept after closing.'**
  String get temporarySessionNotice;

  /// User-facing message: activateTab.
  ///
  /// In en, this message translates to:
  /// **'Activate this tab'**
  String get activateTab;

  /// User-facing message: lostClaimNotice.
  ///
  /// In en, this message translates to:
  /// **'Place already claimed — choose or request a place'**
  String get lostClaimNotice;

  /// User-facing message: loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// User-facing message: readOnlyAddExpense.
  ///
  /// In en, this message translates to:
  /// **'Read-only tab (another Bagatelle tab is open). Activate this tab to add an expense.'**
  String get readOnlyAddExpense;

  /// User-facing message: actionFailed.
  ///
  /// In en, this message translates to:
  /// **'Action failed. Check the data or try again.'**
  String get actionFailed;

  /// User-facing message: expenseDeleted.
  ///
  /// In en, this message translates to:
  /// **'Expense deleted.'**
  String get expenseDeleted;

  /// User-facing message: undoAction.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undoAction;

  /// User-facing message: pasteManually.
  ///
  /// In en, this message translates to:
  /// **'Paste manually'**
  String get pasteManually;

  /// User-facing message: useAction.
  ///
  /// In en, this message translates to:
  /// **'Use'**
  String get useAction;

  /// User-facing message: expensesTab.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get expensesTab;

  /// User-facing message: balancesTab.
  ///
  /// In en, this message translates to:
  /// **'Balances'**
  String get balancesTab;

  /// User-facing message: owedToYou.
  ///
  /// In en, this message translates to:
  /// **'You are owed'**
  String get owedToYou;

  /// User-facing message: youOwe.
  ///
  /// In en, this message translates to:
  /// **'You owe'**
  String get youOwe;

  /// User-facing message: yourBalance.
  ///
  /// In en, this message translates to:
  /// **'Your balance'**
  String get yourBalance;

  /// User-facing message: alsoOwedToYou.
  ///
  /// In en, this message translates to:
  /// **'You are also owed'**
  String get alsoOwedToYou;

  /// User-facing message: youAlsoOwe.
  ///
  /// In en, this message translates to:
  /// **'You also owe'**
  String get youAlsoOwe;

  /// User-facing message: pendingSettlementRequests.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 request to review} other{{count} requests to review}}'**
  String pendingSettlementRequests(int count);

  /// User-facing message: noResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get noResults;

  /// User-facing message: noExpenses.
  ///
  /// In en, this message translates to:
  /// **'No expenses'**
  String get noExpenses;

  /// User-facing message: firstExpenseButton.
  ///
  /// In en, this message translates to:
  /// **'+ First expense'**
  String get firstExpenseButton;

  /// User-facing message: today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// User-facing message: yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// User-facing message: redactedLabel.
  ///
  /// In en, this message translates to:
  /// **'[Label erased]'**
  String get redactedLabel;

  /// User-facing message: settlement.
  ///
  /// In en, this message translates to:
  /// **'Settlement'**
  String get settlement;

  /// User-facing message: advance.
  ///
  /// In en, this message translates to:
  /// **'Advance'**
  String get advance;

  /// User-facing message: refund.
  ///
  /// In en, this message translates to:
  /// **'Refund'**
  String get refund;

  /// User-facing message: expense.
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get expense;

  /// User-facing message: yourTripShare.
  ///
  /// In en, this message translates to:
  /// **'Your trip share'**
  String get yourTripShare;

  /// User-facing message: myShare.
  ///
  /// In en, this message translates to:
  /// **'My share'**
  String get myShare;

  /// User-facing message: youAdvanced.
  ///
  /// In en, this message translates to:
  /// **'You advanced'**
  String get youAdvanced;

  /// User-facing message: groupTotal.
  ///
  /// In en, this message translates to:
  /// **'Group total'**
  String get groupTotal;

  /// User-facing message: firstNameLabel.
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get firstNameLabel;

  /// User-facing message: addAction.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addAction;

  /// User-facing message: bolt11InvoiceLabel.
  ///
  /// In en, this message translates to:
  /// **'Lightning invoice'**
  String get bolt11InvoiceLabel;

  /// User-facing message: expensePayerAmount.
  ///
  /// In en, this message translates to:
  /// **'{payer} · {amount}'**
  String expensePayerAmount(String payer, String amount);

  /// User-facing message: expenseDate.
  ///
  /// In en, this message translates to:
  /// **'Date: {date}'**
  String expenseDate(String date);

  /// User-facing message: expenseCategory.
  ///
  /// In en, this message translates to:
  /// **'Category: {category}'**
  String expenseCategory(String category);

  /// User-facing message: expenseEditedBy.
  ///
  /// In en, this message translates to:
  /// **'Edited by {name}'**
  String expenseEditedBy(String name);

  /// User-facing message: splitLabel.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get splitLabel;

  /// User-facing message: editAction.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editAction;

  /// User-facing message: duplicateAction.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicateAction;

  /// User-facing message: copyMempoolLink.
  ///
  /// In en, this message translates to:
  /// **'Copy mempool.space link'**
  String get copyMempoolLink;

  /// User-facing message: deleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteAction;

  /// User-facing message: redactLabelAction.
  ///
  /// In en, this message translates to:
  /// **'Erase label'**
  String get redactLabelAction;

  /// User-facing message: redactReferenceAction.
  ///
  /// In en, this message translates to:
  /// **'Erase reference'**
  String get redactReferenceAction;

  /// User-facing message: deleteExpenseTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this expense?'**
  String get deleteExpenseTitle;

  /// User-facing message: deleteExpenseConsequence.
  ///
  /// In en, this message translates to:
  /// **'This removes the expense from the group balances.'**
  String get deleteExpenseConsequence;

  /// User-facing message: deleteExpenseAction.
  ///
  /// In en, this message translates to:
  /// **'Delete expense'**
  String get deleteExpenseAction;

  /// User-facing message: detailsRedacted.
  ///
  /// In en, this message translates to:
  /// **'Details erased.'**
  String get detailsRedacted;

  /// User-facing message: linkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied.'**
  String get linkCopied;

  /// User-facing message: saveAction.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveAction;

  /// User-facing message: whoPaid.
  ///
  /// In en, this message translates to:
  /// **'Who paid?'**
  String get whoPaid;

  /// User-facing message: whoReceived.
  ///
  /// In en, this message translates to:
  /// **'Who received it?'**
  String get whoReceived;

  /// User-facing message: totalPercentage.
  ///
  /// In en, this message translates to:
  /// **'Total: {percentage} %'**
  String totalPercentage(String percentage);

  /// User-facing message: rateFrozen.
  ///
  /// In en, this message translates to:
  /// **'T0 rate locked'**
  String get rateFrozen;

  /// User-facing message: rateSearching.
  ///
  /// In en, this message translates to:
  /// **'Looking up T0 rate…'**
  String get rateSearching;

  /// User-facing message: validateAmountSplit.
  ///
  /// In en, this message translates to:
  /// **'Check the amount and split.'**
  String get validateAmountSplit;

  /// User-facing message: participantAddError.
  ///
  /// In en, this message translates to:
  /// **'Unable to add this participant.'**
  String get participantAddError;

  /// User-facing message: staleExpenseEdit.
  ///
  /// In en, this message translates to:
  /// **'This expense has changed. Close and reopen its details.'**
  String get staleExpenseEdit;

  /// User-facing message: groupChangedRetry.
  ///
  /// In en, this message translates to:
  /// **'The group has changed. Check the shares and try again.'**
  String get groupChangedRetry;

  /// User-facing message: expenseSaveError.
  ///
  /// In en, this message translates to:
  /// **'Unable to save the expense.'**
  String get expenseSaveError;

  /// User-facing message: invoiceExpiredReceipt.
  ///
  /// In en, this message translates to:
  /// **'Expired invoice: historical receipt only.'**
  String get invoiceExpiredReceipt;

  /// User-facing message: invoiceAmountless.
  ///
  /// In en, this message translates to:
  /// **'Invoice without amount: enter an amount.'**
  String get invoiceAmountless;

  /// User-facing message: invoiceBadChecksum.
  ///
  /// In en, this message translates to:
  /// **'Invalid Lightning invoice checksum.'**
  String get invoiceBadChecksum;

  /// User-facing message: invoiceBadSignature.
  ///
  /// In en, this message translates to:
  /// **'Invalid Lightning invoice signature.'**
  String get invoiceBadSignature;

  /// User-facing message: invoiceMalformed.
  ///
  /// In en, this message translates to:
  /// **'Invalid Lightning invoice.'**
  String get invoiceMalformed;

  /// User-facing message: invoiceTestNetworkRejected.
  ///
  /// In en, this message translates to:
  /// **'Test invoice rejected on mainnet.'**
  String get invoiceTestNetworkRejected;

  /// User-facing message: invoiceDuplicateHash.
  ///
  /// In en, this message translates to:
  /// **'This invoice is already in the expenses.'**
  String get invoiceDuplicateHash;

  /// User-facing message: satsStandardBanner.
  ///
  /// In en, this message translates to:
  /// **'Sats standard · T0'**
  String get satsStandardBanner;

  /// User-facing message: provisionalRatesNotice.
  ///
  /// In en, this message translates to:
  /// **'Provisional T0 rate: some expenses are not yet included.'**
  String get provisionalRatesNotice;

  /// No description provided for @chooseRepaymentRequest.
  ///
  /// In en, this message translates to:
  /// **'Which request?'**
  String get chooseRepaymentRequest;

  /// No description provided for @repaymentWithoutRequest.
  ///
  /// In en, this message translates to:
  /// **'No request'**
  String get repaymentWithoutRequest;

  /// No description provided for @requestChoiceFrom.
  ///
  /// In en, this message translates to:
  /// **'{name} asks you'**
  String requestChoiceFrom(String name);

  /// No description provided for @requestChoiceFor.
  ///
  /// In en, this message translates to:
  /// **'Request to {name}'**
  String requestChoiceFor(String name);

  /// User-facing message: settlementRequestFrom.
  ///
  /// In en, this message translates to:
  /// **'{creditor} is asking you for {amount}.'**
  String settlementRequestFrom(String creditor, String amount);

  /// User-facing message: allBalanced.
  ///
  /// In en, this message translates to:
  /// **'Everything is balanced'**
  String get allBalanced;

  /// User-facing message: settlementDetailsBitcoin.
  ///
  /// In en, this message translates to:
  /// **'Details / Bitcoin'**
  String get settlementDetailsBitcoin;

  /// User-facing message: recordingPayment.
  ///
  /// In en, this message translates to:
  /// **'Recording…'**
  String get recordingPayment;

  /// User-facing message: markAsPaid.
  ///
  /// In en, this message translates to:
  /// **'Mark as paid'**
  String get markAsPaid;

  /// User-facing message: repaymentRecorded.
  ///
  /// In en, this message translates to:
  /// **'Repayment recorded'**
  String get repaymentRecorded;

  /// User-facing message: requestRecordedNoBalanceChange.
  ///
  /// In en, this message translates to:
  /// **'Request recorded · balances unchanged.'**
  String get requestRecordedNoBalanceChange;

  /// User-facing message: settlementReminder.
  ///
  /// In en, this message translates to:
  /// **'{debtor} → {creditor}: {amount} to settle outside Bagatelle.'**
  String settlementReminder(String debtor, String creditor, String amount);

  /// User-facing message: reminderCopied.
  ///
  /// In en, this message translates to:
  /// **'Reminder copied.'**
  String get reminderCopied;

  /// User-facing message: settlementChangedError.
  ///
  /// In en, this message translates to:
  /// **'The settlement changed or could not be recorded.'**
  String get settlementChangedError;

  /// User-facing message: confirmReceiptAction.
  ///
  /// In en, this message translates to:
  /// **'Confirm receipt'**
  String get confirmReceiptAction;

  /// User-facing message: receiptConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Receipt confirmed'**
  String get receiptConfirmed;

  /// No description provided for @repaymentHistoryDetail.
  ///
  /// In en, this message translates to:
  /// **'Repayment details'**
  String get repaymentHistoryDetail;

  /// No description provided for @repaymentHistoryRecorded.
  ///
  /// In en, this message translates to:
  /// **'Recorded'**
  String get repaymentHistoryRecorded;

  /// No description provided for @repaymentHistoryContested.
  ///
  /// In en, this message translates to:
  /// **'Disputed'**
  String get repaymentHistoryContested;

  /// No description provided for @repaymentHistoryDisputeWithProof.
  ///
  /// In en, this message translates to:
  /// **'This repayment no longer counts. The other party can confirm it using the proof.'**
  String get repaymentHistoryDisputeWithProof;

  /// No description provided for @repaymentHistoryDisputeWithProofForViewer.
  ///
  /// In en, this message translates to:
  /// **'This repayment no longer counts. You can confirm it using the proof.'**
  String get repaymentHistoryDisputeWithProofForViewer;

  /// No description provided for @repaymentHistoryDisputeWithoutProof.
  ///
  /// In en, this message translates to:
  /// **'This repayment no longer counts. Without proof, a new declaration is needed.'**
  String get repaymentHistoryDisputeWithoutProof;

  /// No description provided for @repaymentWithdrawMine.
  ///
  /// In en, this message translates to:
  /// **'Withdraw my declaration'**
  String get repaymentWithdrawMine;

  /// No description provided for @repaymentWithdrawPrompt.
  ///
  /// In en, this message translates to:
  /// **'Withdraw this declaration?'**
  String get repaymentWithdrawPrompt;

  /// No description provided for @repaymentWithdrawConsequence.
  ///
  /// In en, this message translates to:
  /// **'It will stay in history but will no longer count.'**
  String get repaymentWithdrawConsequence;

  /// No description provided for @repaymentHistoryPaidBitcoin.
  ///
  /// In en, this message translates to:
  /// **'Paid in bitcoin:'**
  String get repaymentHistoryPaidBitcoin;

  /// No description provided for @repaymentHistoryReleasedFiat.
  ///
  /// In en, this message translates to:
  /// **'Debt cleared:'**
  String get repaymentHistoryReleasedFiat;

  /// No description provided for @repaymentHistoryReleasedSummary.
  ///
  /// In en, this message translates to:
  /// **'Repayment from {payer} to {payee}. Debt cleared: {fiat}. Paid in bitcoin: {bitcoin}.'**
  String repaymentHistoryReleasedSummary(
    String payer,
    String payee,
    String fiat,
    String bitcoin,
  );

  /// User-facing message: settlementWithdrawn.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn'**
  String get settlementWithdrawn;

  /// User-facing message: recreateWithProof.
  ///
  /// In en, this message translates to:
  /// **'Withdraw, then redo with proof'**
  String get recreateWithProof;

  /// User-facing message: loadingReference.
  ///
  /// In en, this message translates to:
  /// **'Loading reference…'**
  String get loadingReference;

  /// User-facing message: localReferenceReadError.
  ///
  /// In en, this message translates to:
  /// **'Unable to read the local reference.'**
  String get localReferenceReadError;

  /// User-facing message: contestAction.
  ///
  /// In en, this message translates to:
  /// **'Contest'**
  String get contestAction;

  /// User-facing message: withdrawAction.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get withdrawAction;

  /// User-facing message: settlementRecorded.
  ///
  /// In en, this message translates to:
  /// **'Settlement recorded.'**
  String get settlementRecorded;

  /// User-facing message: invalidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount.'**
  String get invalidAmount;

  /// User-facing message: confirmOverpayment.
  ///
  /// In en, this message translates to:
  /// **'Confirm the overpayment before recording.'**
  String get confirmOverpayment;

  /// User-facing message: waitForValidRate.
  ///
  /// In en, this message translates to:
  /// **'Wait for a valid conversion rate.'**
  String get waitForValidRate;

  /// User-facing message: currentRateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Current rate unavailable.'**
  String get currentRateUnavailable;

  /// The fiat repayment is valid, but its conversion does not fit the supported sats amount.
  ///
  /// In en, this message translates to:
  /// **'The converted amount exceeds the sats limit.'**
  String get repaymentConversionOutOfRange;

  /// User-facing message: paymentHashUnverified.
  ///
  /// In en, this message translates to:
  /// **'Payment hash: unverified reference.'**
  String get paymentHashUnverified;

  /// User-facing message: invalidLightningProof.
  ///
  /// In en, this message translates to:
  /// **'Invalid Lightning proof.'**
  String get invalidLightningProof;

  /// User-facing message: onlySettlementParties.
  ///
  /// In en, this message translates to:
  /// **'Only the two parties can record this settlement.'**
  String get onlySettlementParties;

  /// User-facing message: debtChangedConfirmOverpayment.
  ///
  /// In en, this message translates to:
  /// **'The amount due has changed. Confirm the overpayment.'**
  String get debtChangedConfirmOverpayment;

  /// User-facing message: settlementSaveError.
  ///
  /// In en, this message translates to:
  /// **'Unable to save the settlement.'**
  String get settlementSaveError;

  /// No description provided for @retryPrivateRepaymentReference.
  ///
  /// In en, this message translates to:
  /// **'Retry saving'**
  String get retryPrivateRepaymentReference;

  /// User-facing message: settlementSavedWithoutPrivateRef.
  ///
  /// In en, this message translates to:
  /// **'Settlement recorded without the private reference.'**
  String get settlementSavedWithoutPrivateRef;

  /// User-facing message: lightningInputFormat.
  ///
  /// In en, this message translates to:
  /// **'Enter the hash or Lightning invoice, then the preimage.'**
  String get lightningInputFormat;

  /// User-facing message: preimageHexError.
  ///
  /// In en, this message translates to:
  /// **'The preimage must contain 64 hexadecimal characters.'**
  String get preimageHexError;

  /// User-facing message: invalidLightningInvoice.
  ///
  /// In en, this message translates to:
  /// **'Invalid Lightning invoice.'**
  String get invalidLightningInvoice;

  /// User-facing message: preimageMismatch.
  ///
  /// In en, this message translates to:
  /// **'The preimage does not match the invoice.'**
  String get preimageMismatch;

  /// User-facing message: invalidOnchainReference.
  ///
  /// In en, this message translates to:
  /// **'Invalid on-chain reference.'**
  String get invalidOnchainReference;

  /// User-facing message: verificationNoProof.
  ///
  /// In en, this message translates to:
  /// **'Without proof'**
  String get verificationNoProof;

  /// User-facing message: verificationUnverifiedRef.
  ///
  /// In en, this message translates to:
  /// **'Unverified reference'**
  String get verificationUnverifiedRef;

  /// User-facing message: verificationPreimage.
  ///
  /// In en, this message translates to:
  /// **'Preimage matches the invoice'**
  String get verificationPreimage;

  /// User-facing message: verificationContested.
  ///
  /// In en, this message translates to:
  /// **'Payment contested'**
  String get verificationContested;

  /// User-facing message: preparingInvitation.
  ///
  /// In en, this message translates to:
  /// **'Preparing invitation…'**
  String get preparingInvitation;

  /// No description provided for @inviteReadAccess.
  ///
  /// In en, this message translates to:
  /// **'Anyone with the link can read the group’s expenses.'**
  String get inviteReadAccess;

  /// User-facing message: invitePreparationError.
  ///
  /// In en, this message translates to:
  /// **'Unable to prepare this invitation.'**
  String get invitePreparationError;

  /// User-facing message: invitePreparationRetry.
  ///
  /// In en, this message translates to:
  /// **'Unable to prepare this invitation. Try again.'**
  String get invitePreparationRetry;

  /// User-facing message: advanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get advanced;

  /// User-facing message: groupLink.
  ///
  /// In en, this message translates to:
  /// **'Group link'**
  String get groupLink;

  /// User-facing message: reservedGroupLink.
  ///
  /// In en, this message translates to:
  /// **'Reserved link · {name}'**
  String reservedGroupLink(String name);

  /// User-facing message: shareGroupLink.
  ///
  /// In en, this message translates to:
  /// **'Share group link'**
  String get shareGroupLink;

  /// User-facing message: shareReservedLink.
  ///
  /// In en, this message translates to:
  /// **'Share reserved link'**
  String get shareReservedLink;

  /// User-facing message: invitationLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Invitation link copied.'**
  String get invitationLinkCopied;

  /// User-facing message: shareTextSummary.
  ///
  /// In en, this message translates to:
  /// **'Share a text summary'**
  String get shareTextSummary;

  /// User-facing message: summaryCopied.
  ///
  /// In en, this message translates to:
  /// **'Summary copied to clipboard'**
  String get summaryCopied;

  /// User-facing message: groupSummaryTotal.
  ///
  /// In en, this message translates to:
  /// **'Group total: {amount}'**
  String groupSummaryTotal(String amount);

  /// Number of provisional expenses not included in the shared group totals.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} expense is waiting for a final T0 rate.} other{{count} expenses are waiting for a final T0 rate.}}'**
  String summaryPendingT0Expenses(int count);

  /// User-facing message: balancesHeading.
  ///
  /// In en, this message translates to:
  /// **'Balances:'**
  String get balancesHeading;

  /// User-facing message: repaymentsHeading.
  ///
  /// In en, this message translates to:
  /// **'Repayments:'**
  String get repaymentsHeading;

  /// User-facing message: noRepaymentsPlanned.
  ///
  /// In en, this message translates to:
  /// **'No repayments to make.'**
  String get noRepaymentsPlanned;

  /// User-facing message: summaryMemberBalance.
  ///
  /// In en, this message translates to:
  /// **'{name}: {amount}'**
  String summaryMemberBalance(String name, String amount);

  /// User-facing message: summaryRepayment.
  ///
  /// In en, this message translates to:
  /// **'{debtor} → {creditor}: {amount}'**
  String summaryRepayment(String debtor, String creditor, String amount);

  /// No description provided for @settingsDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get settingsDisplay;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsGroupAndData.
  ///
  /// In en, this message translates to:
  /// **'Group and data'**
  String get settingsGroupAndData;

  /// No description provided for @settingsSharing.
  ///
  /// In en, this message translates to:
  /// **'Sharing'**
  String get settingsSharing;

  /// No description provided for @settingsStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get settingsStorage;

  /// No description provided for @settingsTechnical.
  ///
  /// In en, this message translates to:
  /// **'Technical options'**
  String get settingsTechnical;

  /// No description provided for @satsExplanation.
  ///
  /// In en, this message translates to:
  /// **'Sats are small units of bitcoin.'**
  String get satsExplanation;

  /// No description provided for @dismissSatsExplanation.
  ///
  /// In en, this message translates to:
  /// **'Dismiss the sats explanation'**
  String get dismissSatsExplanation;

  /// User-facing message: settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// User-facing message: enableBauhausPaper.
  ///
  /// In en, this message translates to:
  /// **'Enable Bauhaus Paper'**
  String get enableBauhausPaper;

  /// User-facing message: enableOled.
  ///
  /// In en, this message translates to:
  /// **'Enable OLED'**
  String get enableOled;

  /// User-facing message: bitcoinUnit.
  ///
  /// In en, this message translates to:
  /// **'Bitcoin unit'**
  String get bitcoinUnit;

  /// User-facing message: bitcoinUnitValue.
  ///
  /// In en, this message translates to:
  /// **'Bitcoin unit: {unit}'**
  String bitcoinUnitValue(String unit);

  /// User-facing message: participantsAddRename.
  ///
  /// In en, this message translates to:
  /// **'Participants (add / rename)'**
  String get participantsAddRename;

  /// User-facing message: timeTravelShort.
  ///
  /// In en, this message translates to:
  /// **'If kept in BTC'**
  String get timeTravelShort;

  /// User-facing message: timeTravelQuestion.
  ///
  /// In en, this message translates to:
  /// **'What if kept in bitcoin?'**
  String get timeTravelQuestion;

  /// User-facing message: advancedRelaysKeys.
  ///
  /// In en, this message translates to:
  /// **'Advanced: Relays & Keys'**
  String get advancedRelaysKeys;

  /// User-facing message: synchronize.
  ///
  /// In en, this message translates to:
  /// **'Synchronize'**
  String get synchronize;

  /// No description provided for @groupShareUnsharedDevice.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device, not shared yet'**
  String get groupShareUnsharedDevice;

  /// No description provided for @groupShareUnshared.
  ///
  /// In en, this message translates to:
  /// **'Saved on this phone, not shared yet'**
  String get groupShareUnshared;

  /// No description provided for @groupShareNoPending.
  ///
  /// In en, this message translates to:
  /// **'No pending entries'**
  String get groupShareNoPending;

  /// No description provided for @groupShareTemporary.
  ///
  /// In en, this message translates to:
  /// **'Temporary session.'**
  String get groupShareTemporary;

  /// No description provided for @groupShareUnknown.
  ///
  /// In en, this message translates to:
  /// **'Sharing status unknown.'**
  String get groupShareUnknown;

  /// User-facing message: noRelaysConfigured.
  ///
  /// In en, this message translates to:
  /// **'No relays configured.'**
  String get noRelaysConfigured;

  /// User-facing message: syncStatus.
  ///
  /// In en, this message translates to:
  /// **'Sync: {status}.'**
  String syncStatus(String status);

  /// User-facing message: syncAccepted.
  ///
  /// In en, this message translates to:
  /// **'publish accepted'**
  String get syncAccepted;

  /// User-facing message: syncDeferred.
  ///
  /// In en, this message translates to:
  /// **'publish deferred'**
  String get syncDeferred;

  /// User-facing message: syncRejected.
  ///
  /// In en, this message translates to:
  /// **'no relay accepted the publication'**
  String get syncRejected;

  /// User-facing message: syncUpToDate.
  ///
  /// In en, this message translates to:
  /// **'up to date'**
  String get syncUpToDate;

  /// User-facing message: exportBackup.
  ///
  /// In en, this message translates to:
  /// **'Export .bagatelle'**
  String get exportBackup;

  /// User-facing message: backupExported.
  ///
  /// In en, this message translates to:
  /// **'.bagatelle backup exported.'**
  String get backupExported;

  /// Shown when the operating system or browser accepts the backup handoff without confirming that the file was saved.
  ///
  /// In en, this message translates to:
  /// **'Backup handed off — verify the file was saved on your device.'**
  String get backupHandedOff;

  /// User-facing message: importBackup.
  ///
  /// In en, this message translates to:
  /// **'Import .bagatelle'**
  String get importBackup;

  /// User-facing message: backupMerged.
  ///
  /// In en, this message translates to:
  /// **'Backup merged.'**
  String get backupMerged;

  /// User-facing message: renameParticipant.
  ///
  /// In en, this message translates to:
  /// **'Rename {name}'**
  String renameParticipant(String name);

  /// User-facing message: renameParticipantTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename participant'**
  String get renameParticipantTitle;

  /// User-facing message: participantRenamed.
  ///
  /// In en, this message translates to:
  /// **'Participant renamed.'**
  String get participantRenamed;

  /// User-facing message: participantAdded.
  ///
  /// In en, this message translates to:
  /// **'Participant added.'**
  String get participantAdded;

  /// User-facing message: relaysAndKeys.
  ///
  /// In en, this message translates to:
  /// **'Relays & Keys'**
  String get relaysAndKeys;

  /// User-facing message: nostrRelays.
  ///
  /// In en, this message translates to:
  /// **'Nostr relays'**
  String get nostrRelays;

  /// User-facing message: mySeatPublicKey.
  ///
  /// In en, this message translates to:
  /// **'Public key for my place'**
  String get mySeatPublicKey;

  /// User-facing message: authorizeSeat.
  ///
  /// In en, this message translates to:
  /// **'Authorize a place'**
  String get authorizeSeat;

  /// User-facing message: publicKeyCopied.
  ///
  /// In en, this message translates to:
  /// **'Public key copied.'**
  String get publicKeyCopied;

  /// User-facing message: memberIdPublicKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Member ID m0… and public key'**
  String get memberIdPublicKeyLabel;

  /// User-facing message: authorizeAction.
  ///
  /// In en, this message translates to:
  /// **'Authorize'**
  String get authorizeAction;

  /// User-facing message: seatAuthorized.
  ///
  /// In en, this message translates to:
  /// **'Place authorized.'**
  String get seatAuthorized;

  /// User-facing message: relaysSaved.
  ///
  /// In en, this message translates to:
  /// **'Relays saved.'**
  String get relaysSaved;

  /// User-facing message: relayValidationError.
  ///
  /// In en, this message translates to:
  /// **'Enter up to eight valid wss:// relay addresses.'**
  String get relayValidationError;

  /// User-facing message: relaySaveError.
  ///
  /// In en, this message translates to:
  /// **'Unable to save relays.'**
  String get relaySaveError;

  /// User-facing message: relayAddressesLabel.
  ///
  /// In en, this message translates to:
  /// **'wss:// addresses separated by commas'**
  String get relayAddressesLabel;

  /// User-facing message: saveRelays.
  ///
  /// In en, this message translates to:
  /// **'Save relays'**
  String get saveRelays;

  /// User-facing message: closeOtherTabError.
  ///
  /// In en, this message translates to:
  /// **'Close the other Bagatelle tab, then try again.'**
  String get closeOtherTabError;

  /// User-facing message: tabActivationError.
  ///
  /// In en, this message translates to:
  /// **'Unable to activate this tab. Try again.'**
  String get tabActivationError;

  /// User-facing message: openWorkspaceError.
  ///
  /// In en, this message translates to:
  /// **'Unable to open the Bagatelle workspace.'**
  String get openWorkspaceError;

  /// User-facing message: preparingLisbonDemo.
  ///
  /// In en, this message translates to:
  /// **'Preparing the Lisbon demo…'**
  String get preparingLisbonDemo;

  /// User-facing message: openingApp.
  ///
  /// In en, this message translates to:
  /// **'Opening Bagatelle…'**
  String get openingApp;

  /// User-facing message: continueTemporary.
  ///
  /// In en, this message translates to:
  /// **'Continue in a temporary session'**
  String get continueTemporary;

  /// User-facing message: language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// User-facing message: languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// User-facing message: languageFrench.
  ///
  /// In en, this message translates to:
  /// **'Français'**
  String get languageFrench;

  /// User-facing message: languageSpanish.
  ///
  /// In en, this message translates to:
  /// **'Español'**
  String get languageSpanish;

  /// User-facing message: languageRussian.
  ///
  /// In en, this message translates to:
  /// **'Русский'**
  String get languageRussian;

  /// User-facing message: languageUkrainian.
  ///
  /// In en, this message translates to:
  /// **'Українська'**
  String get languageUkrainian;

  /// User-facing message: languageArmenian.
  ///
  /// In en, this message translates to:
  /// **'Հայերեն'**
  String get languageArmenian;

  /// User-facing message: languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// User-facing message: euros.
  ///
  /// In en, this message translates to:
  /// **'Euros'**
  String get euros;

  /// User-facing message: bitcoin.
  ///
  /// In en, this message translates to:
  /// **'Bitcoin'**
  String get bitcoin;

  /// User-facing message: showFiatExpenses.
  ///
  /// In en, this message translates to:
  /// **'View expenses in euros'**
  String get showFiatExpenses;

  /// User-facing message: showFiatBalances.
  ///
  /// In en, this message translates to:
  /// **'View balances in euros'**
  String get showFiatBalances;

  /// User-facing message: showCurrencyExpenses.
  ///
  /// In en, this message translates to:
  /// **'View expenses in {currency}'**
  String showCurrencyExpenses(String currency);

  /// User-facing message: showCurrencyBalances.
  ///
  /// In en, this message translates to:
  /// **'View balances in {currency}'**
  String showCurrencyBalances(String currency);

  /// User-facing message: showBitcoinExpenses.
  ///
  /// In en, this message translates to:
  /// **'View expenses in bitcoin'**
  String get showBitcoinExpenses;

  /// User-facing message: showBitcoinBalances.
  ///
  /// In en, this message translates to:
  /// **'View balances in bitcoin'**
  String get showBitcoinBalances;

  /// User-facing message: openBitcoinBalances.
  ///
  /// In en, this message translates to:
  /// **'View Bitcoin balances'**
  String get openBitcoinBalances;

  /// User-facing message: bitcoinRepayments.
  ///
  /// In en, this message translates to:
  /// **'Bitcoin settlements'**
  String get bitcoinRepayments;

  /// User-facing message: bitcoinOnlyRepayments.
  ///
  /// In en, this message translates to:
  /// **'This group settles debts in bitcoin.'**
  String get bitcoinOnlyRepayments;

  /// User-facing message: rateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Bitcoin rate unavailable'**
  String get rateUnavailable;

  /// User-facing message: balanceWaitingForRate.
  ///
  /// In en, this message translates to:
  /// **'Balance awaiting exchange rate'**
  String get balanceWaitingForRate;

  /// User-facing message: pendingRateExplanation.
  ///
  /// In en, this message translates to:
  /// **'Pending expenses will count once their exchange rate is confirmed.'**
  String get pendingRateExplanation;

  /// User-facing message: provisionalRate.
  ///
  /// In en, this message translates to:
  /// **'Provisional rate'**
  String get provisionalRate;

  /// User-facing message: atBalance.
  ///
  /// In en, this message translates to:
  /// **'Settled'**
  String get atBalance;

  /// User-facing message: shortGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get shortGroup;

  /// User-facing message: shortShare.
  ///
  /// In en, this message translates to:
  /// **'Your share'**
  String get shortShare;

  /// User-facing message: youMember.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get youMember;

  /// User-facing message: paidByYou.
  ///
  /// In en, this message translates to:
  /// **'Paid by you'**
  String get paidByYou;

  /// No description provided for @expenseAddedByYou.
  ///
  /// In en, this message translates to:
  /// **'Added by you'**
  String get expenseAddedByYou;

  /// Credits the original creator of an expense when someone else paid.
  ///
  /// In en, this message translates to:
  /// **'Added by {member}'**
  String expenseAddedBy(String member);

  /// User-facing message: receivedByYou.
  ///
  /// In en, this message translates to:
  /// **'Received by you'**
  String get receivedByYou;

  /// Labels an expense revision made by the active member.
  ///
  /// In en, this message translates to:
  /// **'Edited by you'**
  String get editedByYou;

  /// User-facing message: searchAndFilter.
  ///
  /// In en, this message translates to:
  /// **'Search and filter'**
  String get searchAndFilter;

  /// User-facing message: expenseDetail.
  ///
  /// In en, this message translates to:
  /// **'Expense details'**
  String get expenseDetail;

  /// User-facing message: moreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreOptions;

  /// User-facing message: repayments.
  ///
  /// In en, this message translates to:
  /// **'Repayments'**
  String get repayments;

  /// User-facing message: oweToMember.
  ///
  /// In en, this message translates to:
  /// **'You owe {name}'**
  String oweToMember(String name);

  /// User-facing message: memberOwesYou.
  ///
  /// In en, this message translates to:
  /// **'{name} owes you'**
  String memberOwesYou(String name);

  /// User-facing message: showSettlementHistory.
  ///
  /// In en, this message translates to:
  /// **'View history ({count})'**
  String showSettlementHistory(int count);

  /// User-facing message: hideSettlementHistory.
  ///
  /// In en, this message translates to:
  /// **'Hide history ({count})'**
  String hideSettlementHistory(int count);

  /// User-facing message: recordingBalancePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview · repayment is being recorded'**
  String get recordingBalancePreview;

  /// User-facing message: expenseCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} expense} other{{count} expenses}}'**
  String expenseCount(int count);

  /// User-facing message: otherSettlements.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} settlement between friends} other{{count} settlements between friends}}'**
  String otherSettlements(int count);

  /// No description provided for @entryFinish.
  ///
  /// In en, this message translates to:
  /// **'Finish'**
  String get entryFinish;

  /// No description provided for @entryAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter amount'**
  String get entryAmount;

  /// No description provided for @entryTitle.
  ///
  /// In en, this message translates to:
  /// **'Expense title'**
  String get entryTitle;

  /// No description provided for @entryForCount.
  ///
  /// In en, this message translates to:
  /// **'For {count}'**
  String entryForCount(int count);

  /// No description provided for @expenseAdded.
  ///
  /// In en, this message translates to:
  /// **'Expense added'**
  String get expenseAdded;

  /// No description provided for @entryCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get entryCategory;

  /// No description provided for @refundedShare.
  ///
  /// In en, this message translates to:
  /// **'Refunded share'**
  String get refundedShare;

  /// No description provided for @debtBetween.
  ///
  /// In en, this message translates to:
  /// **'{debtor} owes {amount} to {creditor}.'**
  String debtBetween(String debtor, String creditor, String amount);

  /// No description provided for @repaymentBetween.
  ///
  /// In en, this message translates to:
  /// **'Repayment from {payer} to {payee}: {amount}.'**
  String repaymentBetween(String payer, String payee, String amount);

  /// No description provided for @entryFinishLong.
  ///
  /// In en, this message translates to:
  /// **'Finish entering amount'**
  String get entryFinishLong;

  /// No description provided for @entryPerPerson.
  ///
  /// In en, this message translates to:
  /// **'{amount}/person'**
  String entryPerPerson(String amount);

  /// No description provided for @splitEqualShort.
  ///
  /// In en, this message translates to:
  /// **'Equal'**
  String get splitEqualShort;

  /// No description provided for @splitPartsShort.
  ///
  /// In en, this message translates to:
  /// **'Parts'**
  String get splitPartsShort;

  /// No description provided for @splitParticipants.
  ///
  /// In en, this message translates to:
  /// **'Participants'**
  String get splitParticipants;

  /// No description provided for @splitQuote.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get splitQuote;

  /// No description provided for @splitAmountEntered.
  ///
  /// In en, this message translates to:
  /// **'Entered amount'**
  String get splitAmountEntered;

  /// No description provided for @splitPercentColumn.
  ///
  /// In en, this message translates to:
  /// **'Percentage'**
  String get splitPercentColumn;

  /// No description provided for @splitAmountFor.
  ///
  /// In en, this message translates to:
  /// **'Amount for {name}'**
  String splitAmountFor(String name);

  /// No description provided for @splitSelectionCount.
  ///
  /// In en, this message translates to:
  /// **'{selected} of {total} people'**
  String splitSelectionCount(int selected, int total);

  /// No description provided for @splitComplete.
  ///
  /// In en, this message translates to:
  /// **'Fully allocated'**
  String get splitComplete;

  /// No description provided for @splitRemainder.
  ///
  /// In en, this message translates to:
  /// **'Remaining'**
  String get splitRemainder;

  /// No description provided for @splitExcess.
  ///
  /// In en, this message translates to:
  /// **'Over'**
  String get splitExcess;

  /// No description provided for @splitDistributeRemainder.
  ///
  /// In en, this message translates to:
  /// **'Split the remainder'**
  String get splitDistributeRemainder;

  /// No description provided for @splitFixedExceedsTotal.
  ///
  /// In en, this message translates to:
  /// **'Fixed shares exceed the expense amount.'**
  String get splitFixedExceedsTotal;

  /// No description provided for @splitExactRequired.
  ///
  /// In en, this message translates to:
  /// **'The amounts must add up to the expense.'**
  String get splitExactRequired;

  /// No description provided for @splitPercentRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a positive percentage for each selected person. The total must be 100%.'**
  String get splitPercentRequired;

  /// No description provided for @pendingRepaymentUnposted.
  ///
  /// In en, this message translates to:
  /// **'Not counted yet'**
  String get pendingRepaymentUnposted;

  /// No description provided for @pendingRepaymentUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo recording'**
  String get pendingRepaymentUndo;

  /// No description provided for @pendingRepaymentFinishFirst.
  ///
  /// In en, this message translates to:
  /// **'Review or undo the previous repayment first.'**
  String get pendingRepaymentFinishFirst;

  /// No description provided for @finishExpenseBeforeGroupSwitch.
  ///
  /// In en, this message translates to:
  /// **'Finish or close the expense before switching groups.'**
  String get finishExpenseBeforeGroupSwitch;

  /// No description provided for @pendingRepaymentChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the journal…'**
  String get pendingRepaymentChecking;

  /// No description provided for @pendingRepaymentUncertain.
  ///
  /// In en, this message translates to:
  /// **'Write not confirmed.'**
  String get pendingRepaymentUncertain;

  /// No description provided for @pendingRepaymentCheckAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get pendingRepaymentCheckAgain;

  /// No description provided for @pendingRepaymentReview.
  ///
  /// In en, this message translates to:
  /// **'Review repayment'**
  String get pendingRepaymentReview;

  /// No description provided for @pendingRepaymentWriting.
  ///
  /// In en, this message translates to:
  /// **'Recording repayment…'**
  String get pendingRepaymentWriting;

  /// No description provided for @repaymentTitle.
  ///
  /// In en, this message translates to:
  /// **'Repayment'**
  String get repaymentTitle;

  /// No description provided for @repaymentPaidTo.
  ///
  /// In en, this message translates to:
  /// **'I paid {amount} to {name}'**
  String repaymentPaidTo(String amount, String name);

  /// No description provided for @repaymentReceivedFrom.
  ///
  /// In en, this message translates to:
  /// **'I received {amount} from {name}'**
  String repaymentReceivedFrom(String amount, String name);

  /// No description provided for @repaymentAmountPaid.
  ///
  /// In en, this message translates to:
  /// **'Amount paid'**
  String get repaymentAmountPaid;

  /// No description provided for @repaymentAmountReceived.
  ///
  /// In en, this message translates to:
  /// **'Amount received'**
  String get repaymentAmountReceived;

  /// No description provided for @repaymentCurrentDebt.
  ///
  /// In en, this message translates to:
  /// **'Current debt: {amount}'**
  String repaymentCurrentDebt(String amount);

  /// No description provided for @repaymentNoMoneySent.
  ///
  /// In en, this message translates to:
  /// **'Bagatelle records repayments. It does not send money.'**
  String get repaymentNoMoneySent;

  /// No description provided for @repaymentRemainingBeforeRecalculation.
  ///
  /// In en, this message translates to:
  /// **'{amount} remains before the group debts are recalculated.'**
  String repaymentRemainingBeforeRecalculation(String amount);

  /// No description provided for @repaymentExcessBeforeRecalculation.
  ///
  /// In en, this message translates to:
  /// **'The amount entered exceeds this repayment by {amount}, before the group debts are recalculated.'**
  String repaymentExcessBeforeRecalculation(String amount);

  /// No description provided for @repaymentConfirmExcess.
  ///
  /// In en, this message translates to:
  /// **'Confirm {amount} extra'**
  String repaymentConfirmExcess(String amount);

  /// No description provided for @repaymentConfirmChangedDebt.
  ///
  /// In en, this message translates to:
  /// **'Confirm the updated debt of {amount}'**
  String repaymentConfirmChangedDebt(String amount);

  /// No description provided for @repaymentConfirmExcessFirst.
  ///
  /// In en, this message translates to:
  /// **'Confirm the excess to continue.'**
  String get repaymentConfirmExcessFirst;

  /// No description provided for @previousProofLightning.
  ///
  /// In en, this message translates to:
  /// **'Lightning proof'**
  String get previousProofLightning;

  /// No description provided for @previousProofSharedReference.
  ///
  /// In en, this message translates to:
  /// **'Shared Bitcoin reference'**
  String get previousProofSharedReference;

  /// No description provided for @previousProofExternal.
  ///
  /// In en, this message translates to:
  /// **'External receipt'**
  String get previousProofExternal;

  /// No description provided for @previousProofPrivateReference.
  ///
  /// In en, this message translates to:
  /// **'Private Bitcoin reference'**
  String get previousProofPrivateReference;

  /// No description provided for @previousProofChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose what to do with the previous proof.'**
  String get previousProofChoose;

  /// No description provided for @previousProofEnterReplacement.
  ///
  /// In en, this message translates to:
  /// **'Enter valid replacement proof.'**
  String get previousProofEnterReplacement;

  /// No description provided for @previousProofType.
  ///
  /// In en, this message translates to:
  /// **'Previous proof: {type}'**
  String previousProofType(String type);

  /// No description provided for @previousProofKept.
  ///
  /// In en, this message translates to:
  /// **'Kept proof: {type}'**
  String previousProofKept(String type);

  /// No description provided for @previousProofWillReplace.
  ///
  /// In en, this message translates to:
  /// **'The new proof replaces the previous proof.'**
  String get previousProofWillReplace;

  /// No description provided for @previousProofWillRemove.
  ///
  /// In en, this message translates to:
  /// **'No proof will be attached.'**
  String get previousProofWillRemove;

  /// No description provided for @previousProofPaymentChanged.
  ///
  /// In en, this message translates to:
  /// **'The amount or payment method changed. Review the proof.'**
  String get previousProofPaymentChanged;

  /// No description provided for @previousProofKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get previousProofKeep;

  /// No description provided for @previousProofReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get previousProofReplace;

  /// No description provided for @previousProofRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get previousProofRemove;

  /// No description provided for @previousProofNew.
  ///
  /// In en, this message translates to:
  /// **'New proof'**
  String get previousProofNew;

  /// No description provided for @repaymentEvidence.
  ///
  /// In en, this message translates to:
  /// **'Payment evidence'**
  String get repaymentEvidence;

  /// No description provided for @repaymentRecordAction.
  ///
  /// In en, this message translates to:
  /// **'Record repayment'**
  String get repaymentRecordAction;

  /// No description provided for @repaymentNoLinkedRequest.
  ///
  /// In en, this message translates to:
  /// **'No request is linked.'**
  String get repaymentNoLinkedRequest;

  /// No description provided for @repaymentNewDeclaration.
  ///
  /// In en, this message translates to:
  /// **'New declaration'**
  String get repaymentNewDeclaration;

  /// No description provided for @repaymentRequestDebt.
  ///
  /// In en, this message translates to:
  /// **'Request {amount} from {name}'**
  String repaymentRequestDebt(String amount, String name);

  /// No description provided for @repaymentRequestWaitForBalance.
  ///
  /// In en, this message translates to:
  /// **'Wait for the repayment to be recorded or undone before requesting this amount.'**
  String get repaymentRequestWaitForBalance;

  /// No description provided for @repaymentRequestBlocked.
  ///
  /// In en, this message translates to:
  /// **'A repayment for this debt is pending. Record it or undo it before requesting payment.'**
  String get repaymentRequestBlocked;

  /// No description provided for @repaymentRequestAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount requested'**
  String get repaymentRequestAmount;

  /// No description provided for @repaymentRequestHeading.
  ///
  /// In en, this message translates to:
  /// **'Request for {amount} from {name}'**
  String repaymentRequestHeading(String amount, String name);

  /// No description provided for @repaymentReminderText.
  ///
  /// In en, this message translates to:
  /// **'{name}, you owe me {amount} ({group}).'**
  String repaymentReminderText(String amount, String name, String group);

  /// No description provided for @repaymentCopyReminder.
  ///
  /// In en, this message translates to:
  /// **'Copy reminder'**
  String get repaymentCopyReminder;

  /// No description provided for @repaymentShareReminder.
  ///
  /// In en, this message translates to:
  /// **'Share a reminder'**
  String get repaymentShareReminder;

  /// No description provided for @repaymentBackToRecord.
  ///
  /// In en, this message translates to:
  /// **'Record a payment received'**
  String get repaymentBackToRecord;

  /// No description provided for @repaymentReminderNotice.
  ///
  /// In en, this message translates to:
  /// **'This reminder does not record or send a payment.'**
  String get repaymentReminderNotice;

  /// No description provided for @repaymentViewRequest.
  ///
  /// In en, this message translates to:
  /// **'View request'**
  String get repaymentViewRequest;

  /// No description provided for @repaymentReminderUnavailable.
  ///
  /// In en, this message translates to:
  /// **'You can only share a reminder for a current debt.'**
  String get repaymentReminderUnavailable;

  /// No description provided for @pendingRepaymentPaidTo.
  ///
  /// In en, this message translates to:
  /// **'{amount} paid to {name}'**
  String pendingRepaymentPaidTo(String amount, String name);

  /// No description provided for @pendingRepaymentReceivedFrom.
  ///
  /// In en, this message translates to:
  /// **'{amount} received from {name}'**
  String pendingRepaymentReceivedFrom(String amount, String name);

  /// No description provided for @pendingRepaymentMaximum.
  ///
  /// In en, this message translates to:
  /// **'max. 8 s'**
  String get pendingRepaymentMaximum;

  /// No description provided for @pendingRepaymentGroup.
  ///
  /// In en, this message translates to:
  /// **'Group: {group}'**
  String pendingRepaymentGroup(String group);

  /// No description provided for @pendingRepaymentWaiting.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get pendingRepaymentWaiting;

  /// No description provided for @tricountImport.
  ///
  /// In en, this message translates to:
  /// **'Import a Tricount'**
  String get tricountImport;

  /// No description provided for @tricountWeb.
  ///
  /// In en, this message translates to:
  /// **'Tricount import is available in the mobile app, not in the browser.'**
  String get tricountWeb;

  /// No description provided for @tricountPersistent.
  ///
  /// In en, this message translates to:
  /// **'Import requires persistent storage.'**
  String get tricountPersistent;

  /// No description provided for @tricountLink.
  ///
  /// In en, this message translates to:
  /// **'Tricount share link'**
  String get tricountLink;

  /// No description provided for @tricountInvalid.
  ///
  /// In en, this message translates to:
  /// **'This link is not recognised. Paste the Tricount share link.'**
  String get tricountInvalid;

  /// No description provided for @tricountPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Before opening the link'**
  String get tricountPrivacy;

  /// No description provided for @tricountPrivacyBody.
  ///
  /// In en, this message translates to:
  /// **'Tricount will see the link and your IP address. Bagatelle doesn’t send your Bagatelle identity or the new group’s data, and it doesn’t save the link.'**
  String get tricountPrivacyBody;

  /// No description provided for @tricountCopyOnly.
  ///
  /// In en, this message translates to:
  /// **'A one-time copy into a new group. The original stays unchanged and future additions won’t carry over. Photos and attachments are left out.'**
  String get tricountCopyOnly;

  /// No description provided for @tricountRead.
  ///
  /// In en, this message translates to:
  /// **'Read Tricount'**
  String get tricountRead;

  /// No description provided for @tricountFetching.
  ///
  /// In en, this message translates to:
  /// **'Reading Tricount…'**
  String get tricountFetching;

  /// No description provided for @tricountOffline.
  ///
  /// In en, this message translates to:
  /// **'No internet connection'**
  String get tricountOffline;

  /// No description provided for @tricountTimeout.
  ///
  /// In en, this message translates to:
  /// **'Tricount is taking too long to respond'**
  String get tricountTimeout;

  /// No description provided for @tricountRefused.
  ///
  /// In en, this message translates to:
  /// **'Link refused or not found'**
  String get tricountRefused;

  /// No description provided for @tricountAppVersionRefused.
  ///
  /// In en, this message translates to:
  /// **'Tricount no longer accepts this version of the import. Update Bagatelle.'**
  String get tricountAppVersionRefused;

  /// No description provided for @tricountCurrency.
  ///
  /// In en, this message translates to:
  /// **'Unsupported currency'**
  String get tricountCurrency;

  /// No description provided for @tricountUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Tricount format unreadable'**
  String get tricountUnreadable;

  /// No description provided for @tricountChangeLink.
  ///
  /// In en, this message translates to:
  /// **'Change link'**
  String get tricountChangeLink;

  /// No description provided for @tricountRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tricountRetry;

  /// No description provided for @tricountCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get tricountCancel;

  /// No description provided for @tricountClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get tricountClose;

  /// No description provided for @tricountPreview.
  ///
  /// In en, this message translates to:
  /// **'Import preview'**
  String get tricountPreview;

  /// No description provided for @tricountOnePerson.
  ///
  /// In en, this message translates to:
  /// **'Only one person should import the Tricount, then invite the others.'**
  String get tricountOnePerson;

  /// No description provided for @tricountRepaymentsIncluded.
  ///
  /// In en, this message translates to:
  /// **'Repayments already made are taken into account.'**
  String get tricountRepaymentsIncluded;

  /// No description provided for @tricountIncomplete.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} row won’t be imported.} other {{count} rows won’t be imported.}} The balances are incomplete.'**
  String tricountIncomplete(int count);

  /// No description provided for @tricountUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Unsupported reimbursement or income format.'**
  String get tricountUnconfirmed;

  /// No description provided for @tricountInactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive row, not imported.'**
  String get tricountInactive;

  /// No description provided for @tricountUnreadableRow.
  ///
  /// In en, this message translates to:
  /// **'Unreadable row, not imported.'**
  String get tricountUnreadableRow;

  /// No description provided for @tricountLimits.
  ///
  /// In en, this message translates to:
  /// **'This Tricount exceeds Bagatelle’s import limits.'**
  String get tricountLimits;

  /// No description provided for @tricountEmpty.
  ///
  /// In en, this message translates to:
  /// **'There are no expenses to copy. You can create the group with its members.'**
  String get tricountEmpty;

  /// No description provided for @tricountChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose who I am'**
  String get tricountChoose;

  /// No description provided for @tricountCreate.
  ///
  /// In en, this message translates to:
  /// **'Create new group'**
  String get tricountCreate;

  /// No description provided for @tricountCreating.
  ///
  /// In en, this message translates to:
  /// **'Creating group…'**
  String get tricountCreating;

  /// No description provided for @tricountCanCancel.
  ///
  /// In en, this message translates to:
  /// **'You can still cancel preparation.'**
  String get tricountCanCancel;

  /// No description provided for @tricountCommitting.
  ///
  /// In en, this message translates to:
  /// **'Saving the group. It can no longer be cancelled.'**
  String get tricountCommitting;

  /// No description provided for @tricountUnknown.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm whether the group was created. Check your groups before trying again.'**
  String get tricountUnknown;

  /// No description provided for @tricountFailed.
  ///
  /// In en, this message translates to:
  /// **'The group was not created.'**
  String get tricountFailed;

  /// No description provided for @tricountDone.
  ///
  /// In en, this message translates to:
  /// **'Group imported'**
  String get tricountDone;

  /// No description provided for @tricountAuthored.
  ///
  /// In en, this message translates to:
  /// **'Imported expenses appear as added by you.'**
  String get tricountAuthored;

  /// No description provided for @tricountOriginal.
  ///
  /// In en, this message translates to:
  /// **'The old Tricount stays online.'**
  String get tricountOriginal;

  /// No description provided for @tricountSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} row was skipped.} other {{count} rows were skipped.}} The balances are incomplete.'**
  String tricountSkipped(int count);

  /// No description provided for @tricountLabels.
  ///
  /// In en, this message translates to:
  /// **'Some labels or names were adjusted; amounts did not change.'**
  String get tricountLabels;

  /// No description provided for @tricountOpen.
  ///
  /// In en, this message translates to:
  /// **'Open group'**
  String get tricountOpen;

  /// No description provided for @tricountUnofficial.
  ///
  /// In en, this message translates to:
  /// **'Unofficial access: it may stop working.'**
  String get tricountUnofficial;

  /// No description provided for @tricountPartialBalances.
  ///
  /// In en, this message translates to:
  /// **'Incomplete balances'**
  String get tricountPartialBalances;

  /// No description provided for @tricountBalances.
  ///
  /// In en, this message translates to:
  /// **'Balances after import'**
  String get tricountBalances;

  /// No description provided for @tricountCompare.
  ///
  /// In en, this message translates to:
  /// **'Compare these amounts with the final balances in Tricount.'**
  String get tricountCompare;

  /// No description provided for @tricountZero.
  ///
  /// In en, this message translates to:
  /// **'All balances are zero.'**
  String get tricountZero;

  /// No description provided for @tricountHomonyms.
  ///
  /// In en, this message translates to:
  /// **'People with the same name get distinct names in the new group.'**
  String get tricountHomonyms;

  /// No description provided for @tricountNoGroup.
  ///
  /// In en, this message translates to:
  /// **'No group or expense was saved.'**
  String get tricountNoGroup;

  /// No description provided for @tricountInvite.
  ///
  /// In en, this message translates to:
  /// **'Invite members'**
  String get tricountInvite;

  /// No description provided for @tricountSourceRow.
  ///
  /// In en, this message translates to:
  /// **'Row {index}'**
  String tricountSourceRow(int index);

  /// No description provided for @tricountToCopy.
  ///
  /// In en, this message translates to:
  /// **'{members, plural, one {{members} member} other {{members} members}} · {rows, plural, one {{rows} row to copy} other {{rows} rows to copy}}'**
  String tricountToCopy(int members, int rows);

  /// No description provided for @tricountCopied.
  ///
  /// In en, this message translates to:
  /// **'{members, plural, one {{members} member} other {{members} members}} · {rows, plural, one {{rows} row copied} other {{rows} rows copied}}'**
  String tricountCopied(int members, int rows);
}

class _BagatelleLocalizationsDelegate
    extends LocalizationsDelegate<BagatelleLocalizations> {
  const _BagatelleLocalizationsDelegate();

  @override
  Future<BagatelleLocalizations> load(Locale locale) {
    return SynchronousFuture<BagatelleLocalizations>(
      lookupBagatelleLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'en',
    'es',
    'fr',
    'hy',
    'ru',
    'uk',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_BagatelleLocalizationsDelegate old) => false;
}

BagatelleLocalizations lookupBagatelleLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return BagatelleLocalizationsEn();
    case 'es':
      return BagatelleLocalizationsEs();
    case 'fr':
      return BagatelleLocalizationsFr();
    case 'hy':
      return BagatelleLocalizationsHy();
    case 'ru':
      return BagatelleLocalizationsRu();
    case 'uk':
      return BagatelleLocalizationsUk();
  }

  throw FlutterError(
    'BagatelleLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
