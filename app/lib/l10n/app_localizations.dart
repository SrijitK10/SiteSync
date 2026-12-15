import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_bn.dart';
import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('bn'),
    Locale('en'),
    Locale('hi'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'SiteSync'**
  String get appTitle;

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get loginTitle;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @submitBtn.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get submitBtn;

  /// No description provided for @tasksTitle.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get tasksTitle;

  /// No description provided for @calendarTitle.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendarTitle;

  /// No description provided for @progressTitle.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get progressTitle;

  /// No description provided for @attendanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get attendanceTitle;

  /// No description provided for @materialsTitle.
  ///
  /// In en, this message translates to:
  /// **'Materials'**
  String get materialsTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @activeWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Active Workspace'**
  String get activeWorkspace;

  /// No description provided for @languageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageLabel;

  /// No description provided for @navProjects.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get navProjects;

  /// No description provided for @navMyTasks.
  ///
  /// In en, this message translates to:
  /// **'My Tasks'**
  String get navMyTasks;

  /// No description provided for @navDashboard.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get navDashboard;

  /// No description provided for @navAssistant.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get navAssistant;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @appearanceDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose light or dark mode.'**
  String get appearanceDescription;

  /// No description provided for @systemTheme.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get systemTheme;

  /// No description provided for @lightTheme.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get lightTheme;

  /// No description provided for @darkTheme.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get darkTheme;

  /// No description provided for @languageDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose the app language and automatic translation language.'**
  String get languageDescription;

  /// No description provided for @textSize.
  ///
  /// In en, this message translates to:
  /// **'Text Size'**
  String get textSize;

  /// No description provided for @textSizeDescription.
  ///
  /// In en, this message translates to:
  /// **'Make text larger and easier to read.'**
  String get textSizeDescription;

  /// No description provided for @textScaleStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get textScaleStandard;

  /// No description provided for @textScaleStandardDesc.
  ///
  /// In en, this message translates to:
  /// **'Default text size'**
  String get textScaleStandardDesc;

  /// No description provided for @textScaleLarge.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get textScaleLarge;

  /// No description provided for @textScaleLargeDesc.
  ///
  /// In en, this message translates to:
  /// **'Easier to read outdoors'**
  String get textScaleLargeDesc;

  /// No description provided for @textScaleExtraLarge.
  ///
  /// In en, this message translates to:
  /// **'Extra Large'**
  String get textScaleExtraLarge;

  /// No description provided for @textScaleExtraLargeDesc.
  ///
  /// In en, this message translates to:
  /// **'Largest text size for maximum clarity'**
  String get textScaleExtraLargeDesc;

  /// No description provided for @preview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get preview;

  /// No description provided for @previewHeading.
  ///
  /// In en, this message translates to:
  /// **'Site workspace settings'**
  String get previewHeading;

  /// No description provided for @previewBody.
  ///
  /// In en, this message translates to:
  /// **'Buttons, forms, and task lists use this text size.'**
  String get previewBody;

  /// No description provided for @adminConsoleTitle.
  ///
  /// In en, this message translates to:
  /// **'Admin Console'**
  String get adminConsoleTitle;

  /// No description provided for @adminConsoleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage team access, material prices, vendors, and orders.'**
  String get adminConsoleSubtitle;

  /// No description provided for @notificationPreferences.
  ///
  /// In en, this message translates to:
  /// **'Alerts & Summaries'**
  String get notificationPreferences;

  /// No description provided for @notificationPreferencesDesc.
  ///
  /// In en, this message translates to:
  /// **'Choose which site updates send a notification.'**
  String get notificationPreferencesDesc;

  /// No description provided for @urgentAlertsTitle.
  ///
  /// In en, this message translates to:
  /// **'Urgent Site Alerts'**
  String get urgentAlertsTitle;

  /// No description provided for @urgentAlertsDesc.
  ///
  /// In en, this message translates to:
  /// **'Blocked tasks, low stock, bill mismatches, and pending orders.'**
  String get urgentAlertsDesc;

  /// No description provided for @dailySummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Daily Evening Summary (8:00 PM)'**
  String get dailySummaryTitle;

  /// No description provided for @dailySummaryDesc.
  ///
  /// In en, this message translates to:
  /// **'Once-a-day summary of crew count, finished tasks, photos, and issues.'**
  String get dailySummaryDesc;

  /// No description provided for @adminPinTitle.
  ///
  /// In en, this message translates to:
  /// **'Admin Security PIN'**
  String get adminPinTitle;

  /// No description provided for @adminPinSubtitleSet.
  ///
  /// In en, this message translates to:
  /// **'4-digit PIN is set for deleting projects.'**
  String get adminPinSubtitleSet;

  /// No description provided for @adminPinSubtitleNotSet.
  ///
  /// In en, this message translates to:
  /// **'Set a 4-digit PIN before deleting a project.'**
  String get adminPinSubtitleNotSet;

  /// No description provided for @setAdminPin.
  ///
  /// In en, this message translates to:
  /// **'Set PIN'**
  String get setAdminPin;

  /// No description provided for @changeAdminPin.
  ///
  /// In en, this message translates to:
  /// **'Change PIN'**
  String get changeAdminPin;

  /// No description provided for @enterFourDigitPin.
  ///
  /// In en, this message translates to:
  /// **'New 4-digit PIN'**
  String get enterFourDigitPin;

  /// No description provided for @confirmFourDigitPin.
  ///
  /// In en, this message translates to:
  /// **'Confirm 4-digit PIN'**
  String get confirmFourDigitPin;

  /// No description provided for @pinMustBeFourDigits.
  ///
  /// In en, this message translates to:
  /// **'Enter a 4-digit number.'**
  String get pinMustBeFourDigits;

  /// No description provided for @pinsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'PINs do not match.'**
  String get pinsDoNotMatch;

  /// No description provided for @adminPinSaved.
  ///
  /// In en, this message translates to:
  /// **'Admin PIN saved.'**
  String get adminPinSaved;

  /// No description provided for @savePin.
  ///
  /// In en, this message translates to:
  /// **'Save PIN'**
  String get savePin;

  /// No description provided for @welcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get welcomeBack;

  /// No description provided for @signInToContinue.
  ///
  /// In en, this message translates to:
  /// **'Enter your email and password to continue.'**
  String get signInToContinue;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get createAccount;

  /// No description provided for @createAccountSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your details to get started.'**
  String get createAccountSubtitle;

  /// No description provided for @fullName.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get fullName;

  /// No description provided for @fullNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your name'**
  String get fullNameHint;

  /// No description provided for @enterNameError.
  ///
  /// In en, this message translates to:
  /// **'Please enter your full name'**
  String get enterNameError;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm Password'**
  String get confirmPassword;

  /// No description provided for @reenterPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Re-enter your password'**
  String get reenterPasswordHint;

  /// No description provided for @sendVerificationCode.
  ///
  /// In en, this message translates to:
  /// **'Send Code'**
  String get sendVerificationCode;

  /// No description provided for @otpSentTo.
  ///
  /// In en, this message translates to:
  /// **'Code sent to +91 {phone}'**
  String otpSentTo(String phone);

  /// No description provided for @otpSentNotice.
  ///
  /// In en, this message translates to:
  /// **'Code sent. Check your messages.'**
  String get otpSentNotice;

  /// No description provided for @alreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get alreadyHaveAccount;

  /// No description provided for @logIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get logIn;

  /// No description provided for @resetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get resetPassword;

  /// No description provided for @enterPhonePrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter your mobile number'**
  String get enterPhonePrompt;

  /// No description provided for @verifyIdentityPrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter the verification code'**
  String get verifyIdentityPrompt;

  /// No description provided for @setNewPasswordPrompt.
  ///
  /// In en, this message translates to:
  /// **'Set a new password'**
  String get setNewPasswordPrompt;

  /// No description provided for @sendSmsPrompt.
  ///
  /// In en, this message translates to:
  /// **'We will send a 6-digit code by SMS.'**
  String get sendSmsPrompt;

  /// No description provided for @otpSentPrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code sent to +91 {phone}'**
  String otpSentPrompt(String phone);

  /// No description provided for @choosePasswordPrompt.
  ///
  /// In en, this message translates to:
  /// **'Choose a password with at least 6 characters.'**
  String get choosePasswordPrompt;

  /// No description provided for @verify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get verify;

  /// No description provided for @changeDetails.
  ///
  /// In en, this message translates to:
  /// **'Change Details'**
  String get changeDetails;

  /// No description provided for @passwordResetSuccess.
  ///
  /// In en, this message translates to:
  /// **'Password updated. Please sign in.'**
  String get passwordResetSuccess;

  /// No description provided for @recaptchaNotice.
  ///
  /// In en, this message translates to:
  /// **'Protected by reCAPTCHA. Google Privacy Policy and Terms apply.'**
  String get recaptchaNotice;

  /// No description provided for @addFlat.
  ///
  /// In en, this message translates to:
  /// **'Add Flat'**
  String get addFlat;

  /// No description provided for @flatNumber.
  ///
  /// In en, this message translates to:
  /// **'Flat Number'**
  String get flatNumber;

  /// No description provided for @flatNumberHint.
  ///
  /// In en, this message translates to:
  /// **'E.g. 101'**
  String get flatNumberHint;

  /// No description provided for @noFlatsYet.
  ///
  /// In en, this message translates to:
  /// **'No flats yet.\nTap \"Add Flat\" to get started.'**
  String get noFlatsYet;

  /// No description provided for @noFlatsAdded.
  ///
  /// In en, this message translates to:
  /// **'No flats have been added yet.'**
  String get noFlatsAdded;

  /// No description provided for @downloadReports.
  ///
  /// In en, this message translates to:
  /// **'Download Reports'**
  String get downloadReports;

  /// No description provided for @downloadTaskReports.
  ///
  /// In en, this message translates to:
  /// **'Download Task Reports'**
  String get downloadTaskReports;

  /// No description provided for @exportDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily Report'**
  String get exportDaily;

  /// No description provided for @exportWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly Summary'**
  String get exportWeekly;

  /// No description provided for @exportMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly Report'**
  String get exportMonthly;

  /// No description provided for @exportCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom Date Range'**
  String get exportCustom;

  /// No description provided for @deleteFlat.
  ///
  /// In en, this message translates to:
  /// **'Delete Flat {flatNumber}'**
  String deleteFlat(String flatNumber);

  /// No description provided for @deleteFlatWarning.
  ///
  /// In en, this message translates to:
  /// **'This removes the flat. Tasks inside it will be kept without a flat link. Continue?'**
  String get deleteFlatWarning;

  /// No description provided for @markDone.
  ///
  /// In en, this message translates to:
  /// **'Mark Done'**
  String get markDone;

  /// No description provided for @unmarkDone.
  ///
  /// In en, this message translates to:
  /// **'Mark Not Done'**
  String get unmarkDone;

  /// No description provided for @flat.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get flat;

  /// No description provided for @newTaskForFlat.
  ///
  /// In en, this message translates to:
  /// **'New Task for Flat {flatNumber}'**
  String newTaskForFlat(String flatNumber);

  /// No description provided for @titleLabel.
  ///
  /// In en, this message translates to:
  /// **'Task Title'**
  String get titleLabel;

  /// No description provided for @titleHint.
  ///
  /// In en, this message translates to:
  /// **'E.g. Pour Foundation'**
  String get titleHint;

  /// No description provided for @notesLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notesLabel;

  /// No description provided for @notesHint.
  ///
  /// In en, this message translates to:
  /// **'Add needed materials, warnings, or instructions...'**
  String get notesHint;

  /// No description provided for @noNotesProvided.
  ///
  /// In en, this message translates to:
  /// **'No notes added.'**
  String get noNotesProvided;

  /// No description provided for @saveTask.
  ///
  /// In en, this message translates to:
  /// **'Save Task'**
  String get saveTask;

  /// No description provided for @editNotes.
  ///
  /// In en, this message translates to:
  /// **'Edit Notes'**
  String get editNotes;

  /// No description provided for @saveNotes.
  ///
  /// In en, this message translates to:
  /// **'Save Notes'**
  String get saveNotes;

  /// No description provided for @deleteTask.
  ///
  /// In en, this message translates to:
  /// **'Delete Task'**
  String get deleteTask;

  /// No description provided for @deleteTaskConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this task?'**
  String get deleteTaskConfirm;

  /// No description provided for @noTasksYet.
  ///
  /// In en, this message translates to:
  /// **'No tasks for this flat yet.'**
  String get noTasksYet;

  /// No description provided for @finished.
  ///
  /// In en, this message translates to:
  /// **'Finished: {date}'**
  String finished(String date);

  /// No description provided for @added.
  ///
  /// In en, this message translates to:
  /// **'Added: {date}'**
  String added(String date);

  /// No description provided for @addedBy.
  ///
  /// In en, this message translates to:
  /// **'Added by: {name}'**
  String addedBy(String name);

  /// No description provided for @unknownUser.
  ///
  /// In en, this message translates to:
  /// **'Unknown user'**
  String get unknownUser;

  /// No description provided for @untitled.
  ///
  /// In en, this message translates to:
  /// **'Untitled'**
  String get untitled;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @logOut.
  ///
  /// In en, this message translates to:
  /// **'Log Out'**
  String get logOut;

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change Password'**
  String get changePassword;

  /// No description provided for @manageUsers.
  ///
  /// In en, this message translates to:
  /// **'Manage Team'**
  String get manageUsers;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @deleteProject.
  ///
  /// In en, this message translates to:
  /// **'Delete Project'**
  String get deleteProject;

  /// No description provided for @deleteProjectWarning.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes the project and all its tasks, calendar entries, and attendance records.'**
  String get deleteProjectWarning;

  /// No description provided for @createProject.
  ///
  /// In en, this message translates to:
  /// **'New Project'**
  String get createProject;

  /// No description provided for @projectName.
  ///
  /// In en, this message translates to:
  /// **'Project Name'**
  String get projectName;

  /// No description provided for @projectNameHint.
  ///
  /// In en, this message translates to:
  /// **'E.g. Greenview Residency'**
  String get projectNameHint;

  /// No description provided for @projectLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get projectLocation;

  /// No description provided for @projectLocationHint.
  ///
  /// In en, this message translates to:
  /// **'E.g. Salt Lake Sector V'**
  String get projectLocationHint;

  /// No description provided for @commitToDatabase.
  ///
  /// In en, this message translates to:
  /// **'Save Project'**
  String get commitToDatabase;

  /// No description provided for @noProjectsFound.
  ///
  /// In en, this message translates to:
  /// **'No projects yet.'**
  String get noProjectsFound;

  /// No description provided for @connectionError.
  ///
  /// In en, this message translates to:
  /// **'Connection Error'**
  String get connectionError;

  /// No description provided for @mobileNumber.
  ///
  /// In en, this message translates to:
  /// **'Mobile Number'**
  String get mobileNumber;

  /// No description provided for @mobileNumberHint.
  ///
  /// In en, this message translates to:
  /// **'98765 43210'**
  String get mobileNumberHint;

  /// No description provided for @sendOTP.
  ///
  /// In en, this message translates to:
  /// **'Send Code'**
  String get sendOTP;

  /// No description provided for @enterOTP.
  ///
  /// In en, this message translates to:
  /// **'6-Digit Code'**
  String get enterOTP;

  /// No description provided for @verifySignIn.
  ///
  /// In en, this message translates to:
  /// **'Verify & Sign In'**
  String get verifySignIn;

  /// No description provided for @changeNumber.
  ///
  /// In en, this message translates to:
  /// **'Change Number'**
  String get changeNumber;

  /// No description provided for @resendOTP.
  ///
  /// In en, this message translates to:
  /// **'Resend Code'**
  String get resendOTP;

  /// No description provided for @resendIn.
  ///
  /// In en, this message translates to:
  /// **'Resend in {seconds}s'**
  String resendIn(int seconds);

  /// No description provided for @dontHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get dontHaveAccount;

  /// No description provided for @signUp.
  ///
  /// In en, this message translates to:
  /// **'Sign Up'**
  String get signUp;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signIn;

  /// No description provided for @emailAddress.
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get emailAddress;

  /// No description provided for @emailHint.
  ///
  /// In en, this message translates to:
  /// **'you@example.com'**
  String get emailHint;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @passwordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get passwordHint;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot Password?'**
  String get forgotPassword;

  /// No description provided for @validMobileError.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid 10-digit mobile number'**
  String get validMobileError;

  /// No description provided for @enterOTPError.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code'**
  String get enterOTPError;

  /// No description provided for @validEmailError.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get validEmailError;

  /// No description provided for @enterPasswordError.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get enterPasswordError;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current Password'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get newPassword;

  /// No description provided for @newPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'At least 6 characters'**
  String get newPasswordHint;

  /// No description provided for @confirmNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm New Password'**
  String get confirmNewPassword;

  /// No description provided for @updatePassword.
  ///
  /// In en, this message translates to:
  /// **'Update Password'**
  String get updatePassword;

  /// No description provided for @fillAllFields.
  ///
  /// In en, this message translates to:
  /// **'Please fill in all fields'**
  String get fillAllFields;

  /// No description provided for @passwordMinLength.
  ///
  /// In en, this message translates to:
  /// **'New password must be at least 6 characters'**
  String get passwordMinLength;

  /// No description provided for @passwordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordsDoNotMatch;

  /// No description provided for @passwordChangedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Password updated'**
  String get passwordChangedSuccess;

  /// No description provided for @projectDeletedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Project deleted.'**
  String get projectDeletedSuccess;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create report'**
  String get exportFailed;

  /// No description provided for @importTasks.
  ///
  /// In en, this message translates to:
  /// **'Copy Tasks'**
  String get importTasks;

  /// No description provided for @importTasksDescription.
  ///
  /// In en, this message translates to:
  /// **'Copy tasks from another flat'**
  String get importTasksDescription;

  /// No description provided for @importTasksInfo.
  ///
  /// In en, this message translates to:
  /// **'Only task titles are copied. Notes stay empty.'**
  String get importTasksInfo;

  /// No description provided for @selectSourceFlat.
  ///
  /// In en, this message translates to:
  /// **'Select source flat'**
  String get selectSourceFlat;

  /// No description provided for @selectTasksToImport.
  ///
  /// In en, this message translates to:
  /// **'Select tasks to copy'**
  String get selectTasksToImport;

  /// No description provided for @importSelected.
  ///
  /// In en, this message translates to:
  /// **'Copy Selected'**
  String get importSelected;

  /// No description provided for @noOtherFlats.
  ///
  /// In en, this message translates to:
  /// **'No other flats available.'**
  String get noOtherFlats;

  /// No description provided for @noTasksToImport.
  ///
  /// In en, this message translates to:
  /// **'This flat has no tasks to copy.'**
  String get noTasksToImport;

  /// No description provided for @selectAtLeastOneTaskToImport.
  ///
  /// In en, this message translates to:
  /// **'Select at least one task.'**
  String get selectAtLeastOneTaskToImport;

  /// No description provided for @tasksImportedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Tasks copied.'**
  String get tasksImportedSuccess;

  /// No description provided for @activeTab.
  ///
  /// In en, this message translates to:
  /// **'Active ({count})'**
  String activeTab(int count);

  /// No description provided for @archivedTab.
  ///
  /// In en, this message translates to:
  /// **'Archived ({count})'**
  String archivedTab(int count);

  /// No description provided for @searchProjectsHint.
  ///
  /// In en, this message translates to:
  /// **'Search by project or location'**
  String get searchProjectsHint;

  /// No description provided for @noProjectsMatch.
  ///
  /// In en, this message translates to:
  /// **'No projects match your search.'**
  String get noProjectsMatch;

  /// No description provided for @noArchivedProjects.
  ///
  /// In en, this message translates to:
  /// **'No archived projects.'**
  String get noArchivedProjects;

  /// No description provided for @archiveProject.
  ///
  /// In en, this message translates to:
  /// **'Archive Project'**
  String get archiveProject;

  /// No description provided for @restoreProject.
  ///
  /// In en, this message translates to:
  /// **'Restore to Active'**
  String get restoreProject;

  /// No description provided for @permanentDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete Permanently'**
  String get permanentDelete;

  /// No description provided for @projectArchivedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Project moved to Archived.'**
  String get projectArchivedSuccess;

  /// No description provided for @projectRestoredSuccess.
  ///
  /// In en, this message translates to:
  /// **'Project restored to Active.'**
  String get projectRestoredSuccess;

  /// No description provided for @projectUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update project: {error}'**
  String projectUpdateFailed(String error);

  /// No description provided for @upToDate.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get upToDate;

  /// No description provided for @oneUpdate.
  ///
  /// In en, this message translates to:
  /// **'1 update'**
  String get oneUpdate;

  /// No description provided for @manyUpdates.
  ///
  /// In en, this message translates to:
  /// **'{count} updates'**
  String manyUpdates(int count);

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @signOutReLogin.
  ///
  /// In en, this message translates to:
  /// **'Sign Out & Sign In Again'**
  String get signOutReLogin;

  /// No description provided for @projectLabel.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get projectLabel;

  /// No description provided for @locationNotAdded.
  ///
  /// In en, this message translates to:
  /// **'No location added'**
  String get locationNotAdded;

  /// No description provided for @newProjectSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set up a new construction site.'**
  String get newProjectSubtitle;

  /// No description provided for @templateLabel.
  ///
  /// In en, this message translates to:
  /// **'Setup Template'**
  String get templateLabel;

  /// No description provided for @templateEmpty.
  ///
  /// In en, this message translates to:
  /// **'Empty Project'**
  String get templateEmpty;

  /// No description provided for @templateEmptyDesc.
  ///
  /// In en, this message translates to:
  /// **'Start fresh and add flats and tasks yourself'**
  String get templateEmptyDesc;

  /// No description provided for @templateResidential.
  ///
  /// In en, this message translates to:
  /// **'Residential Building (G+4)'**
  String get templateResidential;

  /// No description provided for @templateResidentialDesc.
  ///
  /// In en, this message translates to:
  /// **'Adds 8 flats, common areas, and standard checklists'**
  String get templateResidentialDesc;

  /// No description provided for @templateCommercial.
  ///
  /// In en, this message translates to:
  /// **'Commercial Fit-Out'**
  String get templateCommercial;

  /// No description provided for @templateCommercialDesc.
  ///
  /// In en, this message translates to:
  /// **'Adds 6 commercial zones and fit-out phases'**
  String get templateCommercialDesc;

  /// No description provided for @templateCopyExisting.
  ///
  /// In en, this message translates to:
  /// **'Copy from Existing Project'**
  String get templateCopyExisting;

  /// No description provided for @templateCopyExistingDesc.
  ///
  /// In en, this message translates to:
  /// **'Reuse flats and tasks from another site'**
  String get templateCopyExistingDesc;

  /// No description provided for @selectProjectToCopy.
  ///
  /// In en, this message translates to:
  /// **'Choose project to copy'**
  String get selectProjectToCopy;

  /// No description provided for @selectProjectToCopyError.
  ///
  /// In en, this message translates to:
  /// **'Select an existing project to copy.'**
  String get selectProjectToCopyError;

  /// No description provided for @enterProjectNameError.
  ///
  /// In en, this message translates to:
  /// **'Enter a project name.'**
  String get enterProjectNameError;

  /// No description provided for @projectColorLabel.
  ///
  /// In en, this message translates to:
  /// **'Site Color'**
  String get projectColorLabel;

  /// No description provided for @siteLocationOptional.
  ///
  /// In en, this message translates to:
  /// **'Site GPS Pin (Optional)'**
  String get siteLocationOptional;

  /// No description provided for @gpsPinNotSet.
  ///
  /// In en, this message translates to:
  /// **'No location pin saved'**
  String get gpsPinNotSet;

  /// No description provided for @gpsCoordsLabel.
  ///
  /// In en, this message translates to:
  /// **'Pin saved ({lat}, {lng})'**
  String gpsCoordsLabel(String lat, String lng);

  /// No description provided for @getGps.
  ///
  /// In en, this message translates to:
  /// **'Use Current Location'**
  String get getGps;

  /// No description provided for @updateGps.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get updateGps;

  /// No description provided for @gpsRadiusLabel.
  ///
  /// In en, this message translates to:
  /// **'Site radius (meters)'**
  String get gpsRadiusLabel;

  /// No description provided for @gpsUnavailableError.
  ///
  /// In en, this message translates to:
  /// **'Location is off or unavailable. Check device GPS settings.'**
  String get gpsUnavailableError;

  /// No description provided for @createProjectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create project: {error}'**
  String createProjectFailed(String error);

  /// No description provided for @createProjectButton.
  ///
  /// In en, this message translates to:
  /// **'Create Project'**
  String get createProjectButton;

  /// No description provided for @deleteProjectTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Project'**
  String get deleteProjectTitle;

  /// No description provided for @deleteProjectPermanentNote.
  ///
  /// In en, this message translates to:
  /// **'All flats, tasks, attendance, and material records for this site will be permanently deleted.'**
  String get deleteProjectPermanentNote;

  /// No description provided for @typeProjectNamePrompt.
  ///
  /// In en, this message translates to:
  /// **'Type \"{name}\" to confirm'**
  String typeProjectNamePrompt(String name);

  /// No description provided for @projectNameMismatchError.
  ///
  /// In en, this message translates to:
  /// **'Entered project name does not match.'**
  String get projectNameMismatchError;

  /// No description provided for @enterAdminPinLabel.
  ///
  /// In en, this message translates to:
  /// **'4-digit Admin PIN'**
  String get enterAdminPinLabel;

  /// No description provided for @setPinInSettingsHint.
  ///
  /// In en, this message translates to:
  /// **'No Admin PIN is set yet. Enter a new 4-digit PIN below (or set it in Settings).'**
  String get setPinInSettingsHint;

  /// No description provided for @deleteProjectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete project: {error}'**
  String deleteProjectFailed(String error);

  /// No description provided for @confirmDeleteBtn.
  ///
  /// In en, this message translates to:
  /// **'Delete Permanently'**
  String get confirmDeleteBtn;

  /// No description provided for @geofenceSwitchPrompt.
  ///
  /// In en, this message translates to:
  /// **'You appear to be at \"{name}\". Switch to it?'**
  String geofenceSwitchPrompt(String name);

  /// No description provided for @switchAction.
  ///
  /// In en, this message translates to:
  /// **'Switch'**
  String get switchAction;

  /// No description provided for @notificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// No description provided for @unreadCountPill.
  ///
  /// In en, this message translates to:
  /// **'{count} unread'**
  String unreadCountPill(int count);

  /// No description provided for @markAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get markAllRead;

  /// No description provided for @noNotificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'No notifications'**
  String get noNotificationsTitle;

  /// No description provided for @noNotificationsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Task assignments, reminders, blockers, and site updates will appear here.'**
  String get noNotificationsSubtitle;

  /// No description provided for @notifTypeUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get notifTypeUpdate;

  /// No description provided for @notifTypeAssigned.
  ///
  /// In en, this message translates to:
  /// **'Assigned'**
  String get notifTypeAssigned;

  /// No description provided for @notifTypeReminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get notifTypeReminder;

  /// No description provided for @notifTypeBlocker.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get notifTypeBlocker;

  /// No description provided for @notifTypeCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get notifTypeCompleted;

  /// No description provided for @notifTypeNewTask.
  ///
  /// In en, this message translates to:
  /// **'New Task'**
  String get notifTypeNewTask;

  /// No description provided for @notifTypeMaterial.
  ///
  /// In en, this message translates to:
  /// **'Materials'**
  String get notifTypeMaterial;

  /// No description provided for @notifTypeProject.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get notifTypeProject;

  /// No description provided for @notifTypePhoto.
  ///
  /// In en, this message translates to:
  /// **'Site Photo'**
  String get notifTypePhoto;

  /// No description provided for @notifTypeReport.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get notifTypeReport;

  /// No description provided for @fromSender.
  ///
  /// In en, this message translates to:
  /// **'From {name}'**
  String fromSender(String name);

  /// No description provided for @justNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get justNow;

  /// No description provided for @minutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m ago'**
  String minutesAgo(int minutes);

  /// No description provided for @hoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{hours}h ago'**
  String hoursAgo(int hours);

  /// No description provided for @moreAssignedTasks.
  ///
  /// In en, this message translates to:
  /// **'+{count} more tasks'**
  String moreAssignedTasks(int count);

  /// No description provided for @statusPending.
  ///
  /// In en, this message translates to:
  /// **'Not Started'**
  String get statusPending;

  /// No description provided for @statusInProgress.
  ///
  /// In en, this message translates to:
  /// **'In Progress'**
  String get statusInProgress;

  /// No description provided for @statusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get statusCompleted;

  /// No description provided for @statusBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get statusBlocked;

  /// No description provided for @priorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get priorityHigh;

  /// No description provided for @priorityMedium.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get priorityMedium;

  /// No description provided for @priorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get priorityLow;

  /// No description provided for @stageBefore.
  ///
  /// In en, this message translates to:
  /// **'Before'**
  String get stageBefore;

  /// No description provided for @stageDuring.
  ///
  /// In en, this message translates to:
  /// **'During'**
  String get stageDuring;

  /// No description provided for @stageAfter.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get stageAfter;

  /// No description provided for @stageBlocker.
  ///
  /// In en, this message translates to:
  /// **'Blocker'**
  String get stageBlocker;

  /// No description provided for @roleSuperAdmin.
  ///
  /// In en, this message translates to:
  /// **'Super Admin'**
  String get roleSuperAdmin;

  /// No description provided for @roleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get roleAdmin;

  /// No description provided for @roleSiteManager.
  ///
  /// In en, this message translates to:
  /// **'Site Supervisor'**
  String get roleSiteManager;

  /// No description provided for @roleViewer.
  ///
  /// In en, this message translates to:
  /// **'Viewer'**
  String get roleViewer;

  /// No description provided for @saveBtn.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveBtn;

  /// No description provided for @closeBtn.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeBtn;

  /// No description provided for @doneBtn.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get doneBtn;

  /// No description provided for @undoBtn.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undoBtn;

  /// No description provided for @clearBtn.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearBtn;

  /// No description provided for @addBtn.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addBtn;

  /// No description provided for @editBtn.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editBtn;

  /// No description provided for @renameBtn.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get renameBtn;

  /// No description provided for @shareBtn.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareBtn;

  /// No description provided for @moreActionsLabel.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreActionsLabel;

  /// No description provided for @confirmBtn.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirmBtn;

  /// No description provided for @skipBtn.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skipBtn;

  /// No description provided for @continueBtn.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueBtn;

  /// No description provided for @understoodBtn.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get understoodBtn;

  /// No description provided for @optionalLabel.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get optionalLabel;

  /// No description provided for @readAloudTooltip.
  ///
  /// In en, this message translates to:
  /// **'Read aloud'**
  String get readAloudTooltip;

  /// No description provided for @stopReadingTooltip.
  ///
  /// In en, this message translates to:
  /// **'Stop reading'**
  String get stopReadingTooltip;

  /// No description provided for @markDefectTitle.
  ///
  /// In en, this message translates to:
  /// **'Mark Defect'**
  String get markDefectTitle;

  /// No description provided for @markDefectInstruction.
  ///
  /// In en, this message translates to:
  /// **'Draw around any crack, leak, or issue on the photo.'**
  String get markDefectInstruction;

  /// No description provided for @applyMarkupBtn.
  ///
  /// In en, this message translates to:
  /// **'Apply Markup'**
  String get applyMarkupBtn;

  /// No description provided for @applyMarkupCountBtn.
  ///
  /// In en, this message translates to:
  /// **'Apply ({count})'**
  String applyMarkupCountBtn(int count);

  /// No description provided for @addPhotoBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Photo'**
  String get addPhotoBtn;

  /// No description provided for @addPhotosBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Photos'**
  String get addPhotosBtn;

  /// No description provided for @takePhotoCamera.
  ///
  /// In en, this message translates to:
  /// **'Take Photo'**
  String get takePhotoCamera;

  /// No description provided for @chooseFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from Gallery'**
  String get chooseFromGallery;

  /// No description provided for @photoSourceLabel.
  ///
  /// In en, this message translates to:
  /// **'Photo Source'**
  String get photoSourceLabel;

  /// No description provided for @workStageLabel.
  ///
  /// In en, this message translates to:
  /// **'Work Stage'**
  String get workStageLabel;

  /// No description provided for @markDefectBtn.
  ///
  /// In en, this message translates to:
  /// **'Mark Defect'**
  String get markDefectBtn;

  /// No description provided for @defectMarkedBadge.
  ///
  /// In en, this message translates to:
  /// **'Defect marked'**
  String get defectMarkedBadge;

  /// No description provided for @recordVoiceNoteBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Voice Note (max 10s)'**
  String get recordVoiceNoteBtn;

  /// No description provided for @recordingSecondsLeft.
  ///
  /// In en, this message translates to:
  /// **'Recording... {seconds}s left'**
  String recordingSecondsLeft(int seconds);

  /// No description provided for @stopRecordingBtn.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopRecordingBtn;

  /// No description provided for @voiceNoteAttached.
  ///
  /// In en, this message translates to:
  /// **'Voice note attached'**
  String get voiceNoteAttached;

  /// No description provided for @rerecordBtn.
  ///
  /// In en, this message translates to:
  /// **'Re-record'**
  String get rerecordBtn;

  /// No description provided for @captionLabel.
  ///
  /// In en, this message translates to:
  /// **'Caption (optional)'**
  String get captionLabel;

  /// No description provided for @captionHint.
  ///
  /// In en, this message translates to:
  /// **'Describe what is shown in the photo...'**
  String get captionHint;

  /// No description provided for @uploadPhotoBtn.
  ///
  /// In en, this message translates to:
  /// **'Upload Photo'**
  String get uploadPhotoBtn;

  /// No description provided for @uploadPhotosCountBtn.
  ///
  /// In en, this message translates to:
  /// **'Upload ({count})'**
  String uploadPhotosCountBtn(int count);

  /// No description provided for @uploadingLabel.
  ///
  /// In en, this message translates to:
  /// **'Uploading...'**
  String get uploadingLabel;

  /// No description provided for @photoUploadedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Photo uploaded.'**
  String get photoUploadedSuccess;

  /// No description provided for @photoQueuedOffline.
  ///
  /// In en, this message translates to:
  /// **'Saved offline. Will upload when connected.'**
  String get photoQueuedOffline;

  /// No description provided for @dailyLimitReachedTitle.
  ///
  /// In en, this message translates to:
  /// **'Daily Photo Limit Reached'**
  String get dailyLimitReachedTitle;

  /// No description provided for @dailyLimitReachedMsg.
  ///
  /// In en, this message translates to:
  /// **'Today\'s limit of {limit} photos for this site has been reached. Ask an admin to increase the limit or try again tomorrow.'**
  String dailyLimitReachedMsg(int limit);

  /// No description provided for @photosLimitCountToday.
  ///
  /// In en, this message translates to:
  /// **'{count}/{limit} today'**
  String photosLimitCountToday(int count, int limit);

  /// No description provided for @photosCountToday.
  ///
  /// In en, this message translates to:
  /// **'{count} today'**
  String photosCountToday(int count);

  /// No description provided for @noPhotosYet.
  ///
  /// In en, this message translates to:
  /// **'No photos added yet.'**
  String get noPhotosYet;

  /// No description provided for @noPhotosForStage.
  ///
  /// In en, this message translates to:
  /// **'No {stage} photos yet.'**
  String noPhotosForStage(String stage);

  /// No description provided for @galleryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No project photos added yet.'**
  String get galleryEmpty;

  /// No description provided for @preparingShare.
  ///
  /// In en, this message translates to:
  /// **'Preparing photos to share...'**
  String get preparingShare;

  /// No description provided for @shareFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not share photos: {error}'**
  String shareFailed(String error);

  /// No description provided for @photoCountLabel.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo} other{{count} photos}}'**
  String photoCountLabel(int count);

  /// No description provided for @byUploader.
  ///
  /// In en, this message translates to:
  /// **'By {name}'**
  String byUploader(String name);

  /// No description provided for @playVoiceNote.
  ///
  /// In en, this message translates to:
  /// **'Play voice note'**
  String get playVoiceNote;

  /// No description provided for @stopVoiceNote.
  ///
  /// In en, this message translates to:
  /// **'Stop voice note'**
  String get stopVoiceNote;

  /// No description provided for @micPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission is needed to record a voice note.'**
  String get micPermissionDenied;

  /// No description provided for @attachmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get attachmentsTitle;

  /// No description provided for @noAttachments.
  ///
  /// In en, this message translates to:
  /// **'No files attached'**
  String get noAttachments;

  /// No description provided for @addFileBtn.
  ///
  /// In en, this message translates to:
  /// **'Add File'**
  String get addFileBtn;

  /// No description provided for @renameFileTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename File'**
  String get renameFileTitle;

  /// No description provided for @fileNameLabel.
  ///
  /// In en, this message translates to:
  /// **'File Name'**
  String get fileNameLabel;

  /// No description provided for @deleteFileTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete File'**
  String get deleteFileTitle;

  /// No description provided for @deleteFileConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String deleteFileConfirm(String name);

  /// No description provided for @couldNotOpenFile.
  ///
  /// In en, this message translates to:
  /// **'Could not open this file on your device.'**
  String get couldNotOpenFile;

  /// No description provided for @uploadFailedFile.
  ///
  /// In en, this message translates to:
  /// **'Could not upload {name}'**
  String uploadFailedFile(String name);

  /// No description provided for @uploadChoicePhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo (Camera or Gallery)'**
  String get uploadChoicePhoto;

  /// No description provided for @uploadChoiceFile.
  ///
  /// In en, this message translates to:
  /// **'Document / PDF / Drawing'**
  String get uploadChoiceFile;

  /// No description provided for @waitingOnTask.
  ///
  /// In en, this message translates to:
  /// **'Waiting on: {title}'**
  String waitingOnTask(String title);

  /// No description provided for @dependencyNoticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Earlier Task Not Done'**
  String get dependencyNoticeTitle;

  /// No description provided for @dependencyNoticeBody.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\" is not finished yet. Start this task anyway?'**
  String dependencyNoticeBody(String title);

  /// No description provided for @startAnywayBtn.
  ///
  /// In en, this message translates to:
  /// **'Start Anyway'**
  String get startAnywayBtn;

  /// No description provided for @assignTeamTitle.
  ///
  /// In en, this message translates to:
  /// **'Assign Team'**
  String get assignTeamTitle;

  /// No description provided for @selectMembersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose one or more team members'**
  String get selectMembersSubtitle;

  /// No description provided for @searchMembersHint.
  ///
  /// In en, this message translates to:
  /// **'Search by name or role'**
  String get searchMembersHint;

  /// No description provided for @teamMembersCount.
  ///
  /// In en, this message translates to:
  /// **'{count} members'**
  String teamMembersCount(int count);

  /// No description provided for @selectAllBtn.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAllBtn;

  /// No description provided for @deselectAllBtn.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get deselectAllBtn;

  /// No description provided for @assignOptionalLabel.
  ///
  /// In en, this message translates to:
  /// **'Assign team (optional)'**
  String get assignOptionalLabel;

  /// No description provided for @tapToSelectMembers.
  ///
  /// In en, this message translates to:
  /// **'Tap to choose people'**
  String get tapToSelectMembers;

  /// No description provided for @addMoreBtn.
  ///
  /// In en, this message translates to:
  /// **'Add more'**
  String get addMoreBtn;

  /// No description provided for @noMembersMatch.
  ///
  /// In en, this message translates to:
  /// **'No matching team members.'**
  String get noMembersMatch;

  /// No description provided for @taskDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Task Details'**
  String get taskDetailsTitle;

  /// No description provided for @newTaskTitle.
  ///
  /// In en, this message translates to:
  /// **'New Task'**
  String get newTaskTitle;

  /// No description provided for @editTaskTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Task'**
  String get editTaskTitle;

  /// No description provided for @taskTitleRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a task title.'**
  String get taskTitleRequired;

  /// No description provided for @workLocationLabel.
  ///
  /// In en, this message translates to:
  /// **'Work Location'**
  String get workLocationLabel;

  /// No description provided for @flatOrAreaLabel.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get flatOrAreaLabel;

  /// No description provided for @commonAreaLabel.
  ///
  /// In en, this message translates to:
  /// **'Common Area'**
  String get commonAreaLabel;

  /// No description provided for @projectWideLabel.
  ///
  /// In en, this message translates to:
  /// **'Whole Project'**
  String get projectWideLabel;

  /// No description provided for @commonAreaNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Area Name'**
  String get commonAreaNameLabel;

  /// No description provided for @commonAreaNameHint.
  ///
  /// In en, this message translates to:
  /// **'E.g. Lobby, Roof, Staircase'**
  String get commonAreaNameHint;

  /// No description provided for @phaseLabel.
  ///
  /// In en, this message translates to:
  /// **'Work Phase'**
  String get phaseLabel;

  /// No description provided for @noPhase.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get noPhase;

  /// No description provided for @dueDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Due Date'**
  String get dueDateLabel;

  /// No description provided for @noDueDate.
  ///
  /// In en, this message translates to:
  /// **'No due date'**
  String get noDueDate;

  /// No description provided for @priorityLabel.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get priorityLabel;

  /// No description provided for @checklistStepsLabel.
  ///
  /// In en, this message translates to:
  /// **'Checklist Steps'**
  String get checklistStepsLabel;

  /// No description provided for @addStepHint.
  ///
  /// In en, this message translates to:
  /// **'Add a step...'**
  String get addStepHint;

  /// No description provided for @addStepBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Step'**
  String get addStepBtn;

  /// No description provided for @suggestStepsBtn.
  ///
  /// In en, this message translates to:
  /// **'Suggest Steps'**
  String get suggestStepsBtn;

  /// No description provided for @stepsProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'{done}/{total} steps'**
  String stepsProgressLabel(int done, int total);

  /// No description provided for @createTaskBtn.
  ///
  /// In en, this message translates to:
  /// **'Create Task'**
  String get createTaskBtn;

  /// No description provided for @updateTaskBtn.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get updateTaskBtn;

  /// No description provided for @deleteTaskConfirmMsg.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete \"{title}\"?'**
  String deleteTaskConfirmMsg(String title);

  /// No description provided for @taskCreatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Task created.'**
  String get taskCreatedSuccess;

  /// No description provided for @taskUpdatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Task updated.'**
  String get taskUpdatedSuccess;

  /// No description provided for @taskDeletedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Task deleted.'**
  String get taskDeletedSuccess;

  /// No description provided for @statusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get statusLabel;

  /// No description provided for @siteNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'Site Notes'**
  String get siteNotesTitle;

  /// No description provided for @addNoteBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Note'**
  String get addNoteBtn;

  /// No description provided for @noteHint.
  ///
  /// In en, this message translates to:
  /// **'Write an observation or instruction...'**
  String get noteHint;

  /// No description provided for @markNeedsFollowUp.
  ///
  /// In en, this message translates to:
  /// **'Needs follow-up'**
  String get markNeedsFollowUp;

  /// No description provided for @needsFollowUpBadge.
  ///
  /// In en, this message translates to:
  /// **'Follow-up'**
  String get needsFollowUpBadge;

  /// No description provided for @resolveNoteBtn.
  ///
  /// In en, this message translates to:
  /// **'Resolve'**
  String get resolveNoteBtn;

  /// No description provided for @resolveNoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Resolve Note'**
  String get resolveNoteTitle;

  /// No description provided for @resolutionHint.
  ///
  /// In en, this message translates to:
  /// **'What was done to resolve this?'**
  String get resolutionHint;

  /// No description provided for @resolvedLabel.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get resolvedLabel;

  /// No description provided for @noSiteNotesYet.
  ///
  /// In en, this message translates to:
  /// **'No site notes yet.'**
  String get noSiteNotesYet;

  /// No description provided for @sendReminderBtn.
  ///
  /// In en, this message translates to:
  /// **'Remind Team'**
  String get sendReminderBtn;

  /// No description provided for @assignedToLabel.
  ///
  /// In en, this message translates to:
  /// **'Assigned to'**
  String get assignedToLabel;

  /// No description provided for @unassignedLabel.
  ///
  /// In en, this message translates to:
  /// **'Unassigned'**
  String get unassignedLabel;

  /// No description provided for @managePhasesMenu.
  ///
  /// In en, this message translates to:
  /// **'Manage Phases'**
  String get managePhasesMenu;

  /// No description provided for @suggestWorkPlanMenu.
  ///
  /// In en, this message translates to:
  /// **'Suggest Work Plan'**
  String get suggestWorkPlanMenu;

  /// No description provided for @sendRemindersMenu.
  ///
  /// In en, this message translates to:
  /// **'Send Reminders'**
  String get sendRemindersMenu;

  /// No description provided for @switchToBoardMenu.
  ///
  /// In en, this message translates to:
  /// **'Board View'**
  String get switchToBoardMenu;

  /// No description provided for @switchToChecklistMenu.
  ///
  /// In en, this message translates to:
  /// **'Checklist View'**
  String get switchToChecklistMenu;

  /// No description provided for @copyToFlatsMenu.
  ///
  /// In en, this message translates to:
  /// **'Copy to Other Flats'**
  String get copyToFlatsMenu;

  /// No description provided for @searchTasksHint.
  ///
  /// In en, this message translates to:
  /// **'Search tasks, flats, or team'**
  String get searchTasksHint;

  /// No description provided for @addTaskBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Task'**
  String get addTaskBtn;

  /// No description provided for @filterAllCount.
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String filterAllCount(int count);

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterPending.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get filterPending;

  /// No description provided for @filterFollowUp.
  ///
  /// In en, this message translates to:
  /// **'Follow-up'**
  String get filterFollowUp;

  /// No description provided for @phasesTitle.
  ///
  /// In en, this message translates to:
  /// **'Work Phases'**
  String get phasesTitle;

  /// No description provided for @addPhaseBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Phase'**
  String get addPhaseBtn;

  /// No description provided for @phaseNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Phase Name'**
  String get phaseNameLabel;

  /// No description provided for @phaseNameHint.
  ///
  /// In en, this message translates to:
  /// **'E.g. Foundation, Brickwork, Plastering'**
  String get phaseNameHint;

  /// No description provided for @phaseColorLabel.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get phaseColorLabel;

  /// No description provided for @loadDefaultPhases.
  ///
  /// In en, this message translates to:
  /// **'Load Standard Phases'**
  String get loadDefaultPhases;

  /// No description provided for @noPhasesYet.
  ///
  /// In en, this message translates to:
  /// **'No work phases yet.'**
  String get noPhasesYet;

  /// No description provided for @deletePhaseConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete phase \"{name}\"?'**
  String deletePhaseConfirm(String name);

  /// No description provided for @flatProgressSummary.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} done'**
  String flatProgressSummary(int done, int total);

  /// No description provided for @commonAreaGroupTitle.
  ///
  /// In en, this message translates to:
  /// **'Common Areas'**
  String get commonAreaGroupTitle;

  /// No description provided for @flatsGroupTitle.
  ///
  /// In en, this message translates to:
  /// **'Flats'**
  String get flatsGroupTitle;

  /// No description provided for @generalTasksTitle.
  ///
  /// In en, this message translates to:
  /// **'Project Tasks'**
  String get generalTasksTitle;

  /// No description provided for @copyTasksToFlatsTitle.
  ///
  /// In en, this message translates to:
  /// **'Copy Tasks to Other Flats'**
  String get copyTasksToFlatsTitle;

  /// No description provided for @copyTasksToFlatsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Select the flats that should receive these tasks:'**
  String get copyTasksToFlatsSubtitle;

  /// No description provided for @copyToCountFlatsBtn.
  ///
  /// In en, this message translates to:
  /// **'Copy to {count} Flats'**
  String copyToCountFlatsBtn(int count);

  /// No description provided for @tasksCopiedCount.
  ///
  /// In en, this message translates to:
  /// **'Tasks copied to {count} flats.'**
  String tasksCopiedCount(int count);

  /// No description provided for @myTasksTitle.
  ///
  /// In en, this message translates to:
  /// **'My Tasks'**
  String get myTasksTitle;

  /// No description provided for @noAssignedTasksTitle.
  ///
  /// In en, this message translates to:
  /// **'No tasks assigned to you'**
  String get noAssignedTasksTitle;

  /// No description provided for @noAssignedTasksSubtitle.
  ///
  /// In en, this message translates to:
  /// **'When someone assigns a task to you, it will appear here.'**
  String get noAssignedTasksSubtitle;

  /// No description provided for @noTasksInFilterTitle.
  ///
  /// In en, this message translates to:
  /// **'No tasks in this tab'**
  String get noTasksInFilterTitle;

  /// No description provided for @openTasksTab.
  ///
  /// In en, this message translates to:
  /// **'Open ({count})'**
  String openTasksTab(int count);

  /// No description provided for @doneTasksTab.
  ///
  /// In en, this message translates to:
  /// **'Done ({count})'**
  String doneTasksTab(int count);

  /// No description provided for @dueTodayBadge.
  ///
  /// In en, this message translates to:
  /// **'Due today'**
  String get dueTodayBadge;

  /// No description provided for @overdueBadge.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get overdueBadge;

  /// No description provided for @dueOnDate.
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String dueOnDate(String date);

  /// No description provided for @scheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get scheduleTitle;

  /// No description provided for @completedTodayLabel.
  ///
  /// In en, this message translates to:
  /// **'Done on this day'**
  String get completedTodayLabel;

  /// No description provided for @tasksForSelectedDay.
  ///
  /// In en, this message translates to:
  /// **'Tasks for {date}'**
  String tasksForSelectedDay(String date);

  /// No description provided for @noTasksScheduledDay.
  ///
  /// In en, this message translates to:
  /// **'No tasks scheduled for this day.'**
  String get noTasksScheduledDay;

  /// No description provided for @overdueTasksHeader.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get overdueTasksHeader;

  /// No description provided for @dueOnSelectedDayHeader.
  ///
  /// In en, this message translates to:
  /// **'Due on {date}'**
  String dueOnSelectedDayHeader(String date);

  /// No description provided for @shareToTaskTitle.
  ///
  /// In en, this message translates to:
  /// **'Save File to Task'**
  String get shareToTaskTitle;

  /// No description provided for @shareToTaskSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose which task should receive these files.'**
  String get shareToTaskSubtitle;

  /// No description provided for @filesReadyToAttach.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file ready to attach} other{{count} files ready to attach}}'**
  String filesReadyToAttach(int count);

  /// No description provided for @selectProjectLabel.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get selectProjectLabel;

  /// No description provided for @selectTaskLabel.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get selectTaskLabel;

  /// No description provided for @attachFilesBtn.
  ///
  /// In en, this message translates to:
  /// **'Attach to Task'**
  String get attachFilesBtn;

  /// No description provided for @filesAttachedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Files attached to task.'**
  String get filesAttachedSuccess;

  /// No description provided for @noProjectsAvailable.
  ///
  /// In en, this message translates to:
  /// **'No active projects available.'**
  String get noProjectsAvailable;

  /// No description provided for @noTasksInProject.
  ///
  /// In en, this message translates to:
  /// **'No tasks found in this project.'**
  String get noTasksInProject;

  /// No description provided for @noMatchingTasks.
  ///
  /// In en, this message translates to:
  /// **'No tasks match your filters.'**
  String get noMatchingTasks;

  /// No description provided for @siteCrewTitle.
  ///
  /// In en, this message translates to:
  /// **'Today\'s Crew'**
  String get siteCrewTitle;

  /// No description provided for @addContractorBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Contractor'**
  String get addContractorBtn;

  /// No description provided for @manageContractorsTitle.
  ///
  /// In en, this message translates to:
  /// **'Contractors'**
  String get manageContractorsTitle;

  /// No description provided for @contractorNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Contractor Name'**
  String get contractorNameLabel;

  /// No description provided for @contractorNameHint.
  ///
  /// In en, this message translates to:
  /// **'E.g. Ramesh Tiwari'**
  String get contractorNameHint;

  /// No description provided for @workNotesOptionalHint.
  ///
  /// In en, this message translates to:
  /// **'Work done today (optional)'**
  String get workNotesOptionalHint;

  /// No description provided for @tradeHelpers.
  ///
  /// In en, this message translates to:
  /// **'Helpers'**
  String get tradeHelpers;

  /// No description provided for @tradeMasons.
  ///
  /// In en, this message translates to:
  /// **'Masons'**
  String get tradeMasons;

  /// No description provided for @tradeEarthwork.
  ///
  /// In en, this message translates to:
  /// **'Earthwork'**
  String get tradeEarthwork;

  /// No description provided for @tradeCentering.
  ///
  /// In en, this message translates to:
  /// **'Centering'**
  String get tradeCentering;

  /// No description provided for @totalCrewCount.
  ///
  /// In en, this message translates to:
  /// **'{count} workers'**
  String totalCrewCount(int count);

  /// No description provided for @saveAttendanceBtn.
  ///
  /// In en, this message translates to:
  /// **'Save Today\'s Attendance'**
  String get saveAttendanceBtn;

  /// No description provided for @attendanceSavedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Attendance saved.'**
  String get attendanceSavedSuccess;

  /// No description provided for @attendanceDraftNotice.
  ///
  /// In en, this message translates to:
  /// **'Draft auto-saved locally'**
  String get attendanceDraftNotice;

  /// No description provided for @crewSummaryBtn.
  ///
  /// In en, this message translates to:
  /// **'Crew Summary'**
  String get crewSummaryBtn;

  /// No description provided for @exportExcelBtn.
  ///
  /// In en, this message translates to:
  /// **'Export Excel'**
  String get exportExcelBtn;

  /// No description provided for @deleteContractorConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{name}\" from the contractor list?'**
  String deleteContractorConfirm(String name);

  /// No description provided for @noContractorsYet.
  ///
  /// In en, this message translates to:
  /// **'No contractors added yet.'**
  String get noContractorsYet;

  /// No description provided for @rollupPeriodToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get rollupPeriodToday;

  /// No description provided for @rollupPeriodWeek.
  ///
  /// In en, this message translates to:
  /// **'This Week'**
  String get rollupPeriodWeek;

  /// No description provided for @rollupPeriodMonth.
  ///
  /// In en, this message translates to:
  /// **'This Month'**
  String get rollupPeriodMonth;

  /// No description provided for @contractorSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Crew Summary Across Sites'**
  String get contractorSummaryTitle;

  /// No description provided for @totalWorkerDays.
  ///
  /// In en, this message translates to:
  /// **'{count} worker-days'**
  String totalWorkerDays(int count);

  /// No description provided for @stockTab.
  ///
  /// In en, this message translates to:
  /// **'Stock'**
  String get stockTab;

  /// No description provided for @ordersTab.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get ordersTab;

  /// No description provided for @vendorsBillsTab.
  ///
  /// In en, this message translates to:
  /// **'Vendors & Bills'**
  String get vendorsBillsTab;

  /// No description provided for @vendorsTab.
  ///
  /// In en, this message translates to:
  /// **'Vendors'**
  String get vendorsTab;

  /// No description provided for @searchMaterialsHint.
  ///
  /// In en, this message translates to:
  /// **'Search materials...'**
  String get searchMaterialsHint;

  /// No description provided for @usedMaterialBtn.
  ///
  /// In en, this message translates to:
  /// **'Used'**
  String get usedMaterialBtn;

  /// No description provided for @orderMaterialBtn.
  ///
  /// In en, this message translates to:
  /// **'Order'**
  String get orderMaterialBtn;

  /// No description provided for @addMaterialBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Material'**
  String get addMaterialBtn;

  /// No description provided for @adjustStockBtn.
  ///
  /// In en, this message translates to:
  /// **'Update Stock'**
  String get adjustStockBtn;

  /// No description provided for @transferStockBtn.
  ///
  /// In en, this message translates to:
  /// **'Transfer to Another Site'**
  String get transferStockBtn;

  /// No description provided for @receiveDeliveryBtn.
  ///
  /// In en, this message translates to:
  /// **'Receive Delivery'**
  String get receiveDeliveryBtn;

  /// No description provided for @requestMaterialBtn.
  ///
  /// In en, this message translates to:
  /// **'Request Material'**
  String get requestMaterialBtn;

  /// No description provided for @quickSelectMaterial.
  ///
  /// In en, this message translates to:
  /// **'Quick Pick Common Item'**
  String get quickSelectMaterial;

  /// No description provided for @otherMaterialOption.
  ///
  /// In en, this message translates to:
  /// **'Other Material'**
  String get otherMaterialOption;

  /// No description provided for @itemNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Material Name'**
  String get itemNameLabel;

  /// No description provided for @itemNameHint.
  ///
  /// In en, this message translates to:
  /// **'E.g. Ultratech Cement'**
  String get itemNameHint;

  /// No description provided for @categoryLabel.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get categoryLabel;

  /// No description provided for @unitLabel.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get unitLabel;

  /// No description provided for @quantityLabel.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get quantityLabel;

  /// No description provided for @currentStockLabel.
  ///
  /// In en, this message translates to:
  /// **'Current Stock'**
  String get currentStockLabel;

  /// No description provided for @lowStockAlertLevel.
  ///
  /// In en, this message translates to:
  /// **'Low Stock Alert Level'**
  String get lowStockAlertLevel;

  /// No description provided for @inStockHint.
  ///
  /// In en, this message translates to:
  /// **'In stock at site: {qty} {unit}'**
  String inStockHint(String qty, String unit);

  /// No description provided for @outOfStockStatus.
  ///
  /// In en, this message translates to:
  /// **'Out of stock'**
  String get outOfStockStatus;

  /// No description provided for @lowStockStatus.
  ///
  /// In en, this message translates to:
  /// **'Low stock'**
  String get lowStockStatus;

  /// No description provided for @healthyStockStatus.
  ///
  /// In en, this message translates to:
  /// **'In stock'**
  String get healthyStockStatus;

  /// No description provided for @destinationSiteLabel.
  ///
  /// In en, this message translates to:
  /// **'Destination Site'**
  String get destinationSiteLabel;

  /// No description provided for @vehicleNoLabel.
  ///
  /// In en, this message translates to:
  /// **'Vehicle Number (optional)'**
  String get vehicleNoLabel;

  /// No description provided for @driverNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Driver Name (optional)'**
  String get driverNameLabel;

  /// No description provided for @dispatchTransferBtn.
  ///
  /// In en, this message translates to:
  /// **'Send Transfer'**
  String get dispatchTransferBtn;

  /// No description provided for @confirmReceivedBtn.
  ///
  /// In en, this message translates to:
  /// **'Confirm Received'**
  String get confirmReceivedBtn;

  /// No description provided for @qtyReceivedLabel.
  ///
  /// In en, this message translates to:
  /// **'Quantity Received'**
  String get qtyReceivedLabel;

  /// No description provided for @qtyDamagedLabel.
  ///
  /// In en, this message translates to:
  /// **'Damaged Quantity'**
  String get qtyDamagedLabel;

  /// No description provided for @invoiceNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Bill / Invoice Number (optional)'**
  String get invoiceNumberLabel;

  /// No description provided for @billPhotoLabel.
  ///
  /// In en, this message translates to:
  /// **'Bill Photo (optional)'**
  String get billPhotoLabel;

  /// No description provided for @deliveryPhotoLabel.
  ///
  /// In en, this message translates to:
  /// **'Delivery Photo (optional)'**
  String get deliveryPhotoLabel;

  /// No description provided for @deliveryRecordedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Delivery saved and stock updated.'**
  String get deliveryRecordedSuccess;

  /// No description provided for @stockUpdatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Stock updated.'**
  String get stockUpdatedSuccess;

  /// No description provided for @transferDispatchedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Transfer sent to destination site.'**
  String get transferDispatchedSuccess;

  /// No description provided for @transferConfirmedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Transfer received into stock.'**
  String get transferConfirmedSuccess;

  /// No description provided for @requestSubmittedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Material request submitted.'**
  String get requestSubmittedSuccess;

  /// No description provided for @approveAndPoBtn.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approveAndPoBtn;

  /// No description provided for @rejectBtn.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get rejectBtn;

  /// No description provided for @markOrderedBtn.
  ///
  /// In en, this message translates to:
  /// **'Mark Ordered'**
  String get markOrderedBtn;

  /// No description provided for @sharePoBtn.
  ///
  /// In en, this message translates to:
  /// **'Share Order'**
  String get sharePoBtn;

  /// No description provided for @disputeBtn.
  ///
  /// In en, this message translates to:
  /// **'Dispute'**
  String get disputeBtn;

  /// No description provided for @markPaidBtn.
  ///
  /// In en, this message translates to:
  /// **'Mark Paid'**
  String get markPaidBtn;

  /// No description provided for @checkBillBtn.
  ///
  /// In en, this message translates to:
  /// **'Check Bill'**
  String get checkBillBtn;

  /// No description provided for @noStockYet.
  ///
  /// In en, this message translates to:
  /// **'No materials tracked on this site yet.'**
  String get noStockYet;

  /// No description provided for @noOrdersYet.
  ///
  /// In en, this message translates to:
  /// **'No material orders or transfers yet.'**
  String get noOrdersYet;

  /// No description provided for @noVendorsYet.
  ///
  /// In en, this message translates to:
  /// **'No vendors added yet.'**
  String get noVendorsYet;

  /// No description provided for @addVendorBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Vendor'**
  String get addVendorBtn;

  /// No description provided for @editVendorTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Vendor'**
  String get editVendorTitle;

  /// No description provided for @vendorNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Vendor Name'**
  String get vendorNameLabel;

  /// No description provided for @contactPersonLabel.
  ///
  /// In en, this message translates to:
  /// **'Contact Person (optional)'**
  String get contactPersonLabel;

  /// No description provided for @addressLabel.
  ///
  /// In en, this message translates to:
  /// **'Address (optional)'**
  String get addressLabel;

  /// No description provided for @gstinLabel.
  ///
  /// In en, this message translates to:
  /// **'GST Number (optional)'**
  String get gstinLabel;

  /// No description provided for @callBtn.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get callBtn;

  /// No description provided for @whatsappBtn.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get whatsappBtn;

  /// No description provided for @paidStatus.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get paidStatus;

  /// No description provided for @disputedStatus.
  ///
  /// In en, this message translates to:
  /// **'Disputed'**
  String get disputedStatus;

  /// No description provided for @pendingStatus.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get pendingStatus;

  /// No description provided for @approvedStatus.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get approvedStatus;

  /// No description provided for @orderedStatus.
  ///
  /// In en, this message translates to:
  /// **'Ordered'**
  String get orderedStatus;

  /// No description provided for @deliveredStatus.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get deliveredStatus;

  /// No description provided for @rejectedStatus.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get rejectedStatus;

  /// No description provided for @suggestWorkPlanTitle.
  ///
  /// In en, this message translates to:
  /// **'Suggest Work Plan'**
  String get suggestWorkPlanTitle;

  /// No description provided for @workScopeLabel.
  ///
  /// In en, this message translates to:
  /// **'Apply to'**
  String get workScopeLabel;

  /// No description provided for @wholeProjectOption.
  ///
  /// In en, this message translates to:
  /// **'Entire Project'**
  String get wholeProjectOption;

  /// No description provided for @specificFlatOption.
  ///
  /// In en, this message translates to:
  /// **'One Flat / Area'**
  String get specificFlatOption;

  /// No description provided for @buildingTypeHint.
  ///
  /// In en, this message translates to:
  /// **'Describe building size and stage (e.g. G+3 residential brickwork)'**
  String get buildingTypeHint;

  /// No description provided for @generatePlanBtn.
  ///
  /// In en, this message translates to:
  /// **'Suggest Plan'**
  String get generatePlanBtn;

  /// No description provided for @applySelectedTasksBtn.
  ///
  /// In en, this message translates to:
  /// **'Add {count} Tasks'**
  String applySelectedTasksBtn(int count);

  /// No description provided for @suggestedTasksCount.
  ///
  /// In en, this message translates to:
  /// **'{count} suggested tasks'**
  String suggestedTasksCount(int count);

  /// No description provided for @assistantTitle.
  ///
  /// In en, this message translates to:
  /// **'Site Assistant'**
  String get assistantTitle;

  /// No description provided for @chatTab.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get chatTab;

  /// No description provided for @teamActivityTab.
  ///
  /// In en, this message translates to:
  /// **'Team Activity'**
  String get teamActivityTab;

  /// No description provided for @typeOrSpeakHint.
  ///
  /// In en, this message translates to:
  /// **'Ask a question or type a site update...'**
  String get typeOrSpeakHint;

  /// No description provided for @holdToSpeakHint.
  ///
  /// In en, this message translates to:
  /// **'Tap or hold mic to speak'**
  String get holdToSpeakHint;

  /// No description provided for @listeningNow.
  ///
  /// In en, this message translates to:
  /// **'Listening...'**
  String get listeningNow;

  /// No description provided for @tapToStopRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording — tap again to send'**
  String get tapToStopRecording;

  /// No description provided for @emptyAssistantTitle.
  ///
  /// In en, this message translates to:
  /// **'Record a site update in your own words'**
  String get emptyAssistantTitle;

  /// No description provided for @emptyAssistantSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Speak or type in English, Hindi, or Bengali to log crew count, material requests, or task updates.'**
  String get emptyAssistantSubtitle;

  /// No description provided for @examplePromptCrew.
  ///
  /// In en, this message translates to:
  /// **'5 masons and 10 helpers worked today'**
  String get examplePromptCrew;

  /// No description provided for @examplePromptMaterial.
  ///
  /// In en, this message translates to:
  /// **'Order 50 bags of cement for Flat 201'**
  String get examplePromptMaterial;

  /// No description provided for @examplePromptTask.
  ///
  /// In en, this message translates to:
  /// **'Plastering completed in Flat 104'**
  String get examplePromptTask;

  /// No description provided for @confirmSaveBtn.
  ///
  /// In en, this message translates to:
  /// **'Confirm & Save'**
  String get confirmSaveBtn;

  /// No description provided for @adjustActionBtn.
  ///
  /// In en, this message translates to:
  /// **'Edit First'**
  String get adjustActionBtn;

  /// No description provided for @savedActionBadge.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get savedActionBadge;

  /// No description provided for @cancelledActionBadge.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get cancelledActionBadge;

  /// No description provided for @pendingApprovalBadge.
  ///
  /// In en, this message translates to:
  /// **'Needs confirmation'**
  String get pendingApprovalBadge;

  /// No description provided for @supervisionEmpty.
  ///
  /// In en, this message translates to:
  /// **'No assistant updates from team members yet.'**
  String get supervisionEmpty;

  /// No description provided for @sendTaskRemindersTitle.
  ///
  /// In en, this message translates to:
  /// **'Send Task Reminders'**
  String get sendTaskRemindersTitle;

  /// No description provided for @customMessageOptional.
  ///
  /// In en, this message translates to:
  /// **'Message (optional)'**
  String get customMessageOptional;

  /// No description provided for @customMessageHint.
  ///
  /// In en, this message translates to:
  /// **'Write a short reminder note...'**
  String get customMessageHint;

  /// No description provided for @sendReminderSelectedBtn.
  ///
  /// In en, this message translates to:
  /// **'Send ({count})'**
  String sendReminderSelectedBtn(int count);

  /// No description provided for @remindAllMatchingBtn.
  ///
  /// In en, this message translates to:
  /// **'Remind All'**
  String get remindAllMatchingBtn;

  /// No description provided for @noPendingReminders.
  ///
  /// In en, this message translates to:
  /// **'No open or overdue tasks need reminders.'**
  String get noPendingReminders;

  /// No description provided for @reminderSentSuccess.
  ///
  /// In en, this message translates to:
  /// **'Reminder sent.'**
  String get reminderSentSuccess;

  /// No description provided for @overviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overviewTitle;

  /// No description provided for @weeklyReportBtn.
  ///
  /// In en, this message translates to:
  /// **'Weekly Report'**
  String get weeklyReportBtn;

  /// No description provided for @approvalsTitle.
  ///
  /// In en, this message translates to:
  /// **'Needs Your Approval'**
  String get approvalsTitle;

  /// No description provided for @noApprovalsTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing waiting for approval'**
  String get noApprovalsTitle;

  /// No description provided for @projectHealthTitle.
  ///
  /// In en, this message translates to:
  /// **'Site Progress'**
  String get projectHealthTitle;

  /// No description provided for @upcomingMilestonesTitle.
  ///
  /// In en, this message translates to:
  /// **'Upcoming Phases'**
  String get upcomingMilestonesTitle;

  /// No description provided for @dailySummaryBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Daily Site Summary'**
  String get dailySummaryBannerTitle;

  /// No description provided for @recentActivityTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent Activity'**
  String get recentActivityTitle;

  /// No description provided for @transferInsteadBtn.
  ///
  /// In en, this message translates to:
  /// **'Transfer Instead'**
  String get transferInsteadBtn;

  /// No description provided for @resolveOnSiteBtn.
  ///
  /// In en, this message translates to:
  /// **'Open Task'**
  String get resolveOnSiteBtn;

  /// No description provided for @rejectReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get rejectReasonLabel;

  /// No description provided for @rejectReasonHint.
  ///
  /// In en, this message translates to:
  /// **'Why is this being rejected or disputed?'**
  String get rejectReasonHint;

  /// No description provided for @teamTab.
  ///
  /// In en, this message translates to:
  /// **'Team & Access'**
  String get teamTab;

  /// No description provided for @catalogTab.
  ///
  /// In en, this message translates to:
  /// **'Materials Catalog'**
  String get catalogTab;

  /// No description provided for @ordersReportsTab.
  ///
  /// In en, this message translates to:
  /// **'Orders & Reports'**
  String get ordersReportsTab;

  /// No description provided for @addMemberBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Member'**
  String get addMemberBtn;

  /// No description provided for @changeRoleBtn.
  ///
  /// In en, this message translates to:
  /// **'Change Role'**
  String get changeRoleBtn;

  /// No description provided for @assignProjectsBtn.
  ///
  /// In en, this message translates to:
  /// **'Project Access'**
  String get assignProjectsBtn;

  /// No description provided for @removeMemberBtn.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeMemberBtn;

  /// No description provided for @removeMemberConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{name}\" from the team?'**
  String removeMemberConfirm(String name);

  /// No description provided for @addMaterialCatalogBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Catalog Item'**
  String get addMaterialCatalogBtn;

  /// No description provided for @editMaterialCatalogTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Catalog Item'**
  String get editMaterialCatalogTitle;

  /// No description provided for @standardRateLabel.
  ///
  /// In en, this message translates to:
  /// **'Standard Rate (INR)'**
  String get standardRateLabel;

  /// No description provided for @activeItemLabel.
  ///
  /// In en, this message translates to:
  /// **'Active in catalog'**
  String get activeItemLabel;

  /// No description provided for @seedStandardCatalogBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Standard Materials'**
  String get seedStandardCatalogBtn;

  /// No description provided for @seedStandardVendorsBtn.
  ///
  /// In en, this message translates to:
  /// **'Add Sample Vendors'**
  String get seedStandardVendorsBtn;

  /// No description provided for @executiveReportBtn.
  ///
  /// In en, this message translates to:
  /// **'Download Portfolio Report'**
  String get executiveReportBtn;

  /// No description provided for @sitesCountLabel.
  ///
  /// In en, this message translates to:
  /// **'{count} active sites'**
  String sitesCountLabel(int count);

  /// No description provided for @workersTodayLabel.
  ///
  /// In en, this message translates to:
  /// **'{count} workers today'**
  String workersTodayLabel(int count);

  /// No description provided for @pendingOrdersLabel.
  ///
  /// In en, this message translates to:
  /// **'{count} waiting approval'**
  String pendingOrdersLabel(int count);

  /// No description provided for @syncRetryingMsg.
  ///
  /// In en, this message translates to:
  /// **'Retrying pending updates...'**
  String get syncRetryingMsg;

  /// No description provided for @syncRetryCount.
  ///
  /// In en, this message translates to:
  /// **'Retry ({count})'**
  String syncRetryCount(int count);

  /// No description provided for @syncQueuedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} waiting'**
  String syncQueuedCount(int count);

  /// No description provided for @syncDoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get syncDoneLabel;

  /// No description provided for @updateStatusBtn.
  ///
  /// In en, this message translates to:
  /// **'Update Status'**
  String get updateStatusBtn;

  /// No description provided for @updateOrderStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Update Order Status'**
  String get updateOrderStatusTitle;

  /// No description provided for @orderStatusLockedBanner.
  ///
  /// In en, this message translates to:
  /// **'Delivered with invoice. Status is locked and cannot be changed.'**
  String get orderStatusLockedBanner;

  /// No description provided for @invoiceUploadedLabel.
  ///
  /// In en, this message translates to:
  /// **'Invoice Uploaded'**
  String get invoiceUploadedLabel;

  /// No description provided for @invoiceMissingLabel.
  ///
  /// In en, this message translates to:
  /// **'Upload Invoice'**
  String get invoiceMissingLabel;

  /// No description provided for @uploadInvoiceToLockHint.
  ///
  /// In en, this message translates to:
  /// **'Upload the supplier bill or invoice to finalize delivery and lock order status.'**
  String get uploadInvoiceToLockHint;

  /// No description provided for @invoiceRequiredToLockNote.
  ///
  /// In en, this message translates to:
  /// **'Opens delivery & invoice upload'**
  String get invoiceRequiredToLockNote;

  /// No description provided for @viewInvoiceBtn.
  ///
  /// In en, this message translates to:
  /// **'View Invoice'**
  String get viewInvoiceBtn;

  /// No description provided for @orderStatusUpdatedMsg.
  ///
  /// In en, this message translates to:
  /// **'Order status updated to {status}'**
  String orderStatusUpdatedMsg(String status);

  /// No description provided for @noMatchingOrders.
  ///
  /// In en, this message translates to:
  /// **'No orders match this status.'**
  String get noMatchingOrders;

  /// No description provided for @orderStatusStepHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the next stage or pick a status below'**
  String get orderStatusStepHint;

  /// No description provided for @sendNotificationBtn.
  ///
  /// In en, this message translates to:
  /// **'Send Notification'**
  String get sendNotificationBtn;

  /// No description provided for @allAssigneesOption.
  ///
  /// In en, this message translates to:
  /// **'All Assignees'**
  String get allAssigneesOption;

  /// No description provided for @noPhoneSavedMsg.
  ///
  /// In en, this message translates to:
  /// **'No phone number saved for this person.'**
  String get noPhoneSavedMsg;

  /// No description provided for @notifyAndMessageTitle.
  ///
  /// In en, this message translates to:
  /// **'Notify or Message Assignee'**
  String get notifyAndMessageTitle;

  /// No description provided for @taskTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get taskTitleLabel;

  /// No description provided for @reminderSentSummary.
  ///
  /// In en, this message translates to:
  /// **'Sent reminder to {users} {users, plural, =1{person} other{people}} covering {tasks} {tasks, plural, =1{task} other{tasks}}.'**
  String reminderSentSummary(int users, int tasks);

  /// No description provided for @reminderInboxOnlyNote.
  ///
  /// In en, this message translates to:
  /// **'{count} without push device — saved to their in-app inbox.'**
  String reminderInboxOnlyNote(int count);

  /// No description provided for @appUpdatesTitle.
  ///
  /// In en, this message translates to:
  /// **'App Updates'**
  String get appUpdatesTitle;

  /// No description provided for @appUpdatesDesc.
  ///
  /// In en, this message translates to:
  /// **'Install new UI and feature updates directly without manual installers.'**
  String get appUpdatesDesc;

  /// No description provided for @currentVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Installed version: v{version}'**
  String currentVersionLabel(String version);

  /// No description provided for @checkForUpdatesBtn.
  ///
  /// In en, this message translates to:
  /// **'Check for Updates'**
  String get checkForUpdatesBtn;

  /// No description provided for @checkingForUpdatesLabel.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates...'**
  String get checkingForUpdatesLabel;

  /// No description provided for @appUpToDateLabel.
  ///
  /// In en, this message translates to:
  /// **'You are on the latest version (v{version}).'**
  String appUpToDateLabel(String version);

  /// No description provided for @updateAvailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Update available: v{version}'**
  String updateAvailableTitle(String version);

  /// No description provided for @updateNowBtn.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get updateNowBtn;

  /// No description provided for @downloadingUpdateLabel.
  ///
  /// In en, this message translates to:
  /// **'Downloading update... {percent}%'**
  String downloadingUpdateLabel(int percent);

  /// No description provided for @verifyingUpdateLabel.
  ///
  /// In en, this message translates to:
  /// **'Verifying installer...'**
  String get verifyingUpdateLabel;

  /// No description provided for @installingUpdateLabel.
  ///
  /// In en, this message translates to:
  /// **'Installing update and restarting...'**
  String get installingUpdateLabel;

  /// No description provided for @updateCheckFailedLabel.
  ///
  /// In en, this message translates to:
  /// **'Update failed: {error}'**
  String updateCheckFailedLabel(String error);

  /// No description provided for @authMethodEmail.
  ///
  /// In en, this message translates to:
  /// **'Email & Password'**
  String get authMethodEmail;

  /// No description provided for @authMethodMobileOtp.
  ///
  /// In en, this message translates to:
  /// **'Mobile & OTP'**
  String get authMethodMobileOtp;

  /// No description provided for @browserOtpWaitingTitle.
  ///
  /// In en, this message translates to:
  /// **'Complete OTP verification in your browser'**
  String get browserOtpWaitingTitle;

  /// No description provided for @browserOtpWaitingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'We opened a verification page for +91 {phone}. Enter the 6-digit SMS code there to continue.'**
  String browserOtpWaitingSubtitle(String phone);

  /// No description provided for @openBrowserAgain.
  ///
  /// In en, this message translates to:
  /// **'Open Browser Again'**
  String get openBrowserAgain;

  /// No description provided for @desktopOtpHint.
  ///
  /// In en, this message translates to:
  /// **'Opens a secure browser tab to verify your mobile number with an SMS code.'**
  String get desktopOtpHint;

  /// No description provided for @selectTasksBtn.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get selectTasksBtn;

  /// No description provided for @selectedTasksCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedTasksCount(int count);

  /// No description provided for @deleteSelectedTasksBtn.
  ///
  /// In en, this message translates to:
  /// **'Delete ({count})'**
  String deleteSelectedTasksBtn(int count);

  /// No description provided for @deleteSelectedTasksTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {count} {count, plural, =1{Task} other{Tasks}}?'**
  String deleteSelectedTasksTitle(int count);

  /// No description provided for @deleteSelectedTasksConfirmMsg.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete {count} selected {count, plural, =1{task} other{tasks}}? This cannot be undone.'**
  String deleteSelectedTasksConfirmMsg(int count);

  /// No description provided for @tasksDeletedSuccess.
  ///
  /// In en, this message translates to:
  /// **'{count} {count, plural, =1{task} other{tasks}} deleted.'**
  String tasksDeletedSuccess(int count);

  /// No description provided for @andMoreTasksCount.
  ///
  /// In en, this message translates to:
  /// **'...and {count} more'**
  String andMoreTasksCount(int count);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['bn', 'en', 'hi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn':
      return AppLocalizationsBn();
    case 'en':
      return AppLocalizationsEn();
    case 'hi':
      return AppLocalizationsHi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
