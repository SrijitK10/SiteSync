// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get appTitle => 'SiteSync';

  @override
  String get loginTitle => 'लॉग इन';

  @override
  String get emailLabel => 'ईमेल';

  @override
  String get passwordLabel => 'पासवर्ड';

  @override
  String get submitBtn => 'जमा करें';

  @override
  String get tasksTitle => 'कार्य';

  @override
  String get calendarTitle => 'कैलेंडर';

  @override
  String get progressTitle => 'प्रगति';

  @override
  String get attendanceTitle => 'उपस्थिति';

  @override
  String get materialsTitle => 'सामग्री';

  @override
  String get settingsTitle => 'सेटिंग्स';

  @override
  String get activeWorkspace => 'सक्रिय साइट';

  @override
  String get languageLabel => 'भाषा';

  @override
  String get navProjects => 'प्रोजेक्ट्स';

  @override
  String get navMyTasks => 'मेरे कार्य';

  @override
  String get navDashboard => 'सारांश';

  @override
  String get navAssistant => 'सहायक';

  @override
  String get appearance => 'रूप-रंग';

  @override
  String get appearanceDescription => 'लाइट या डार्क मोड चुनें।';

  @override
  String get systemTheme => 'सिस्टम';

  @override
  String get lightTheme => 'लाइट';

  @override
  String get darkTheme => 'डार्क';

  @override
  String get languageDescription => 'ऐप की भाषा और अनुवाद भाषा चुनें।';

  @override
  String get textSize => 'टेक्स्ट का आकार';

  @override
  String get textSizeDescription => 'टेक्स्ट को बड़ा और पढ़ने में आसान बनाएँ।';

  @override
  String get textScaleStandard => 'सामान्य';

  @override
  String get textScaleStandardDesc => 'डिफ़ॉल्ट टेक्स्ट आकार';

  @override
  String get textScaleLarge => 'बड़ा';

  @override
  String get textScaleLargeDesc => 'बाहर धूप में पढ़ने के लिए बेहतर';

  @override
  String get textScaleExtraLarge => 'अधिक बड़ा';

  @override
  String get textScaleExtraLargeDesc => 'अधिकतम स्पष्टता के लिए सबसे बड़ा आकार';

  @override
  String get preview => 'पूर्वावलोकन';

  @override
  String get previewHeading => 'साइट सेटिंग्स';

  @override
  String get previewBody =>
      'बटन, फ़ॉर्म और कार्य सूचियाँ इसी आकार में दिखेंगी।';

  @override
  String get adminConsoleTitle => 'एडमिन कंसोल';

  @override
  String get adminConsoleSubtitle =>
      'टीम, सामग्री दरें, विक्रेता और ऑर्डर प्रबंधित करें।';

  @override
  String get notificationPreferences => 'अलर्ट और सारांश';

  @override
  String get notificationPreferencesDesc =>
      'चुनें कि कौन-से अपडेट सूचना भेजें।';

  @override
  String get urgentAlertsTitle => 'तुरंत ज़रूरी अलर्ट';

  @override
  String get urgentAlertsDesc =>
      'रुके हुए कार्य, कम स्टॉक, बिल अंतर और लंबित ऑर्डर।';

  @override
  String get dailySummaryTitle => 'दैनिक शाम का सारांश (रात 8:00 बजे)';

  @override
  String get dailySummaryDesc =>
      'कामगार संख्या, पूरे हुए कार्य, फ़ोटो और समस्याओं का दैनिक सारांश।';

  @override
  String get adminPinTitle => 'एडमिन सुरक्षा पिन';

  @override
  String get adminPinSubtitleSet =>
      'प्रोजेक्ट हटाने के लिए 4-अंकीय पिन सेट है।';

  @override
  String get adminPinSubtitleNotSet =>
      'प्रोजेक्ट हटाने से पहले 4-अंकीय पिन सेट करें।';

  @override
  String get setAdminPin => 'पिन सेट करें';

  @override
  String get changeAdminPin => 'पिन बदलें';

  @override
  String get enterFourDigitPin => 'नया 4-अंकीय पिन';

  @override
  String get confirmFourDigitPin => '4-अंकीय पिन की पुष्टि करें';

  @override
  String get pinMustBeFourDigits => '4 अंकों की संख्या दर्ज करें।';

  @override
  String get pinsDoNotMatch => 'पिन मेल नहीं खाते।';

  @override
  String get adminPinSaved => 'एडमिन पिन सहेजा गया।';

  @override
  String get savePin => 'पिन सहेजें';

  @override
  String get welcomeBack => 'साइन इन करें';

  @override
  String get signInToContinue => 'आगे बढ़ने के लिए ईमेल और पासवर्ड दर्ज करें।';

  @override
  String get createAccount => 'खाता बनाएँ';

  @override
  String get createAccountSubtitle => 'शुरू करने के लिए अपना विवरण भरें।';

  @override
  String get fullName => 'पूरा नाम';

  @override
  String get fullNameHint => 'अपना नाम लिखें';

  @override
  String get enterNameError => 'कृपया अपना पूरा नाम लिखें';

  @override
  String get confirmPassword => 'पासवर्ड पुष्टि करें';

  @override
  String get reenterPasswordHint => 'पासवर्ड दोबारा लिखें';

  @override
  String get sendVerificationCode => 'कोड भेजें';

  @override
  String otpSentTo(String phone) {
    return '+91 $phone पर कोड भेजा गया';
  }

  @override
  String get otpSentNotice => 'कोड भेजा गया। कृपया अपने संदेश देखें।';

  @override
  String get alreadyHaveAccount => 'क्या पहले से खाता है?';

  @override
  String get logIn => 'साइन इन';

  @override
  String get resetPassword => 'पासवर्ड रीसेट करें';

  @override
  String get enterPhonePrompt => 'अपना मोबाइल नंबर लिखें';

  @override
  String get verifyIdentityPrompt => 'सत्यापन कोड दर्ज करें';

  @override
  String get setNewPasswordPrompt => 'नया पासवर्ड सेट करें';

  @override
  String get sendSmsPrompt => 'हम SMS द्वारा 6-अंकीय कोड भेजेंगे।';

  @override
  String otpSentPrompt(String phone) {
    return '+91 $phone पर भेजा गया 6-अंकीय कोड दर्ज करें';
  }

  @override
  String get choosePasswordPrompt => 'कम से कम 6 अक्षरों का पासवर्ड चुनें।';

  @override
  String get verify => 'सत्यापित करें';

  @override
  String get changeDetails => 'विवरण बदलें';

  @override
  String get passwordResetSuccess => 'पासवर्ड बदल गया। कृपया साइन इन करें।';

  @override
  String get recaptchaNotice =>
      'reCAPTCHA द्वारा सुरक्षित। Google गोपनीयता नीति और शर्तें लागू होती हैं।';

  @override
  String get addFlat => 'फ़्लैट जोड़ें';

  @override
  String get flatNumber => 'फ़्लैट नंबर';

  @override
  String get flatNumberHint => 'जैसे 101';

  @override
  String get noFlatsYet =>
      'अभी कोई फ़्लैट नहीं।\nशुरू करने के लिए \"फ़्लैट जोड़ें\" दबाएँ।';

  @override
  String get noFlatsAdded => 'अभी कोई फ़्लैट नहीं जोड़ा गया है।';

  @override
  String get downloadReports => 'रिपोर्ट डाउनलोड करें';

  @override
  String get downloadTaskReports => 'कार्य रिपोर्ट डाउनलोड करें';

  @override
  String get exportDaily => 'दैनिक रिपोर्ट';

  @override
  String get exportWeekly => 'साप्ताहिक सारांश';

  @override
  String get exportMonthly => 'मासिक रिपोर्ट';

  @override
  String get exportCustom => 'कस्टम तिथि सीमा';

  @override
  String deleteFlat(String flatNumber) {
    return 'फ़्लैट $flatNumber हटाएँ';
  }

  @override
  String get deleteFlatWarning =>
      'यह फ़्लैट हटा दिया जाएगा। इसके कार्य बिना फ़्लैट लिंक के सुरक्षित रहेंगे। जारी रखें?';

  @override
  String get markDone => 'पूर्ण चिह्नित करें';

  @override
  String get unmarkDone => 'अपूर्ण चिह्नित करें';

  @override
  String get flat => 'फ़्लैट';

  @override
  String newTaskForFlat(String flatNumber) {
    return 'फ़्लैट $flatNumber के लिए नया कार्य';
  }

  @override
  String get titleLabel => 'कार्य शीर्षक';

  @override
  String get titleHint => 'जैसे नींव ढलाई';

  @override
  String get notesLabel => 'नोट्स';

  @override
  String get notesHint => 'आवश्यक सामग्री, सावधानियाँ या निर्देश लिखें...';

  @override
  String get noNotesProvided => 'कोई नोट नहीं लिखा गया।';

  @override
  String get saveTask => 'कार्य सहेजें';

  @override
  String get editNotes => 'नोट्स बदलें';

  @override
  String get saveNotes => 'नोट्स सहेजें';

  @override
  String get deleteTask => 'कार्य हटाएँ';

  @override
  String get deleteTaskConfirm => 'क्या आप यह कार्य हटाना चाहते हैं?';

  @override
  String get noTasksYet => 'इस फ़्लैट के लिए अभी कोई कार्य नहीं है।';

  @override
  String finished(String date) {
    return 'पूर्ण: $date';
  }

  @override
  String added(String date) {
    return 'जोड़ा गया: $date';
  }

  @override
  String addedBy(String name) {
    return 'जोड़ा: $name';
  }

  @override
  String get unknownUser => 'अज्ञात उपयोगकर्ता';

  @override
  String get untitled => 'बिना शीर्षक';

  @override
  String get cancel => 'रद्द करें';

  @override
  String get delete => 'हटाएँ';

  @override
  String get settings => 'सेटिंग्स';

  @override
  String get logOut => 'लॉग आउट';

  @override
  String get changePassword => 'पासवर्ड बदलें';

  @override
  String get manageUsers => 'टीम प्रबंधित करें';

  @override
  String get refresh => 'रिफ़्रेश';

  @override
  String get deleteProject => 'प्रोजेक्ट हटाएँ';

  @override
  String get deleteProjectWarning =>
      'यह प्रोजेक्ट और इसके सभी कार्य, कैलेंडर व उपस्थिति रिकॉर्ड स्थायी रूप से हटा देगा।';

  @override
  String get createProject => 'नया प्रोजेक्ट';

  @override
  String get projectName => 'प्रोजेक्ट नाम';

  @override
  String get projectNameHint => 'जैसे ग्रीनव्यू रेजीडेंसी';

  @override
  String get projectLocation => 'स्थान';

  @override
  String get projectLocationHint => 'जैसे सॉल्ट लेक सेक्टर V';

  @override
  String get commitToDatabase => 'प्रोजेक्ट सहेजें';

  @override
  String get noProjectsFound => 'अभी कोई प्रोजेक्ट नहीं है।';

  @override
  String get connectionError => 'कनेक्शन त्रुटि';

  @override
  String get mobileNumber => 'मोबाइल नंबर';

  @override
  String get mobileNumberHint => '98765 43210';

  @override
  String get sendOTP => 'कोड भेजें';

  @override
  String get enterOTP => '6-अंकीय कोड';

  @override
  String get verifySignIn => 'सत्यापित करें और साइन इन करें';

  @override
  String get changeNumber => 'नंबर बदलें';

  @override
  String get resendOTP => 'कोड फिर से भेजें';

  @override
  String resendIn(int seconds) {
    return '${seconds}s में फिर भेजें';
  }

  @override
  String get dontHaveAccount => 'खाता नहीं है?';

  @override
  String get signUp => 'साइन अप';

  @override
  String get signIn => 'साइन इन';

  @override
  String get emailAddress => 'ईमेल पता';

  @override
  String get emailHint => 'you@example.com';

  @override
  String get password => 'पासवर्ड';

  @override
  String get passwordHint => 'अपना पासवर्ड लिखें';

  @override
  String get forgotPassword => 'पासवर्ड भूल गए?';

  @override
  String get validMobileError => 'सही 10-अंकीय मोबाइल नंबर दर्ज करें';

  @override
  String get enterOTPError => '6-अंकीय कोड दर्ज करें';

  @override
  String get validEmailError => 'सही ईमेल पता दर्ज करें';

  @override
  String get enterPasswordError => 'अपना पासवर्ड दर्ज करें';

  @override
  String get currentPassword => 'वर्तमान पासवर्ड';

  @override
  String get newPassword => 'नया पासवर्ड';

  @override
  String get newPasswordHint => 'कम से कम 6 अक्षर';

  @override
  String get confirmNewPassword => 'नया पासवर्ड पुष्टि करें';

  @override
  String get updatePassword => 'पासवर्ड अपडेट करें';

  @override
  String get fillAllFields => 'कृपया सभी फ़ील्ड भरें';

  @override
  String get passwordMinLength =>
      'नया पासवर्ड कम से कम 6 अक्षरों का होना चाहिए';

  @override
  String get passwordsDoNotMatch => 'पासवर्ड मेल नहीं खाते';

  @override
  String get passwordChangedSuccess => 'पासवर्ड बदल गया';

  @override
  String get projectDeletedSuccess => 'प्रोजेक्ट हटा दिया गया।';

  @override
  String get exportFailed => 'रिपोर्ट नहीं बन सकी';

  @override
  String get importTasks => 'कार्य कॉपी करें';

  @override
  String get importTasksDescription => 'दूसरे फ़्लैट से कार्य कॉपी करें';

  @override
  String get importTasksInfo =>
      'केवल कार्य के नाम कॉपी होंगे। नोट्स खाली रहेंगे।';

  @override
  String get selectSourceFlat => 'स्रोत फ़्लैट चुनें';

  @override
  String get selectTasksToImport => 'कॉपी करने के लिए कार्य चुनें';

  @override
  String get importSelected => 'चयनित कॉपी करें';

  @override
  String get noOtherFlats => 'कोई अन्य फ़्लैट उपलब्ध नहीं है।';

  @override
  String get noTasksToImport => 'इस फ़्लैट में कोई कार्य नहीं है।';

  @override
  String get selectAtLeastOneTaskToImport => 'कम से कम एक कार्य चुनें।';

  @override
  String get tasksImportedSuccess => 'कार्य कॉपी हो गए।';

  @override
  String activeTab(int count) {
    return 'सक्रिय ($count)';
  }

  @override
  String archivedTab(int count) {
    return 'संग्रहीत ($count)';
  }

  @override
  String get searchProjectsHint => 'प्रोजेक्ट या स्थान से खोजें';

  @override
  String get noProjectsMatch => 'कोई प्रोजेक्ट आपकी खोज से मेल नहीं खाता।';

  @override
  String get noArchivedProjects => 'कोई संग्रहीत प्रोजेक्ट नहीं है।';

  @override
  String get archiveProject => 'प्रोजेक्ट संग्रह में भेजें';

  @override
  String get restoreProject => 'सक्रिय सूची में वापस लाएँ';

  @override
  String get permanentDelete => 'स्थायी रूप से हटाएँ';

  @override
  String get projectArchivedSuccess => 'प्रोजेक्ट संग्रह में भेजा गया।';

  @override
  String get projectRestoredSuccess => 'प्रोजेक्ट सक्रिय सूची में वापस आ गया।';

  @override
  String projectUpdateFailed(String error) {
    return 'प्रोजेक्ट अपडेट नहीं हो सका: $error';
  }

  @override
  String get upToDate => 'सब देखा गया';

  @override
  String get oneUpdate => '1 नया अपडेट';

  @override
  String manyUpdates(int count) {
    return '$count नए अपडेट';
  }

  @override
  String get retry => 'पुनः प्रयास करें';

  @override
  String get signOutReLogin => 'लॉग आउट करें और फिर साइन इन करें';

  @override
  String get projectLabel => 'प्रोजेक्ट';

  @override
  String get locationNotAdded => 'स्थान नहीं जोड़ा गया';

  @override
  String get newProjectSubtitle => 'नई निर्माण साइट सेटअप करें।';

  @override
  String get templateLabel => 'सेटअप टेम्प्लेट';

  @override
  String get templateEmpty => 'खाली प्रोजेक्ट';

  @override
  String get templateEmptyDesc =>
      'शून्य से शुरू करें और फ़्लैट व कार्य खुद जोड़ें';

  @override
  String get templateResidential => 'आवासीय भवन (G+4)';

  @override
  String get templateResidentialDesc =>
      '8 फ़्लैट, सामान्य क्षेत्र और मानक चेकलिस्ट जोड़ता है';

  @override
  String get templateCommercial => 'कमर्शियल फ़िट-आउट';

  @override
  String get templateCommercialDesc =>
      '6 कमर्शियल ज़ोन और फ़िट-आउट चरण जोड़ता है';

  @override
  String get templateCopyExisting => 'मौजूदा प्रोजेक्ट से कॉपी करें';

  @override
  String get templateCopyExistingDesc =>
      'दूसरी साइट के फ़्लैट और कार्य दोबारा उपयोग करें';

  @override
  String get selectProjectToCopy => 'कॉपी करने के लिए प्रोजेक्ट चुनें';

  @override
  String get selectProjectToCopyError => 'कॉपी करने के लिए एक प्रोजेक्ट चुनें।';

  @override
  String get enterProjectNameError => 'प्रोजेक्ट का नाम लिखें।';

  @override
  String get projectColorLabel => 'साइट का रंग';

  @override
  String get siteLocationOptional => 'साइट GPS पिन (वैकल्पिक)';

  @override
  String get gpsPinNotSet => 'कोई लोकेशन पिन सहेजा नहीं गया';

  @override
  String gpsCoordsLabel(String lat, String lng) {
    return 'पिन सहेजा गया ($lat, $lng)';
  }

  @override
  String get getGps => 'वर्तमान लोकेशन लें';

  @override
  String get updateGps => 'बदलें';

  @override
  String get gpsRadiusLabel => 'साइट दायरा (मीटर)';

  @override
  String get gpsUnavailableError =>
      'लोकेशन बंद या अनुपलब्ध है। डिवाइस की GPS सेटिंग जाँचें।';

  @override
  String createProjectFailed(String error) {
    return 'प्रोजेक्ट नहीं बन सका: $error';
  }

  @override
  String get createProjectButton => 'प्रोजेक्ट बनाएँ';

  @override
  String get deleteProjectTitle => 'प्रोजेक्ट हटाएँ';

  @override
  String get deleteProjectPermanentNote =>
      'इस साइट के सभी फ़्लैट, कार्य, उपस्थिति और सामग्री रिकॉर्ड स्थायी रूप से हट जाएंगे।';

  @override
  String typeProjectNamePrompt(String name) {
    return 'पुष्टि के लिए \"$name\" लिखें';
  }

  @override
  String get projectNameMismatchError =>
      'लिखा गया प्रोजेक्ट नाम मेल नहीं खाता।';

  @override
  String get enterAdminPinLabel => '4-अंकीय एडमिन पिन';

  @override
  String get setPinInSettingsHint =>
      'अभी कोई एडमिन पिन सेट नहीं है। नीचे नया 4-अंकीय पिन दर्ज करें (या सेटिंग्स में सेट करें)।';

  @override
  String deleteProjectFailed(String error) {
    return 'प्रोजेक्ट हटाया नहीं जा सका: $error';
  }

  @override
  String get confirmDeleteBtn => 'स्थायी रूप से हटाएँ';

  @override
  String geofenceSwitchPrompt(String name) {
    return 'लगता है आप \"$name\" साइट पर हैं। क्या इसे खोलें?';
  }

  @override
  String get switchAction => 'बदलें';

  @override
  String get notificationsTitle => 'सूचनाएँ';

  @override
  String unreadCountPill(int count) {
    return '$count अपठित';
  }

  @override
  String get markAllRead => 'सभी पठित करें';

  @override
  String get noNotificationsTitle => 'कोई सूचना नहीं';

  @override
  String get noNotificationsSubtitle =>
      'नए कार्य, रिमाइंडर, रुकावटें और साइट अपडेट यहाँ दिखेंगे।';

  @override
  String get notifTypeUpdate => 'अपडेट';

  @override
  String get notifTypeAssigned => 'नया कार्य';

  @override
  String get notifTypeReminder => 'रिमाइंडर';

  @override
  String get notifTypeBlocker => 'रुकावट';

  @override
  String get notifTypeCompleted => 'पूर्ण';

  @override
  String get notifTypeNewTask => 'नया कार्य';

  @override
  String get notifTypeMaterial => 'सामग्री';

  @override
  String get notifTypeProject => 'प्रोजेक्ट';

  @override
  String get notifTypePhoto => 'साइट फ़ोटो';

  @override
  String get notifTypeReport => 'रिपोर्ट';

  @override
  String fromSender(String name) {
    return '$name की ओर से';
  }

  @override
  String get justNow => 'अभी';

  @override
  String minutesAgo(int minutes) {
    return '$minutes मि पहले';
  }

  @override
  String hoursAgo(int hours) {
    return '$hours घं पहले';
  }

  @override
  String moreAssignedTasks(int count) {
    return '+$count और कार्य';
  }

  @override
  String get statusPending => 'शुरू नहीं';

  @override
  String get statusInProgress => 'चालू है';

  @override
  String get statusCompleted => 'पूर्ण';

  @override
  String get statusBlocked => 'रुका हुआ';

  @override
  String get priorityHigh => 'उच्च';

  @override
  String get priorityMedium => 'सामान्य';

  @override
  String get priorityLow => 'कम';

  @override
  String get stageBefore => 'पहले';

  @override
  String get stageDuring => 'काम के दौरान';

  @override
  String get stageAfter => 'बाद में';

  @override
  String get stageBlocker => 'रुकावट';

  @override
  String get roleSuperAdmin => 'सुपर एडमिन';

  @override
  String get roleAdmin => 'एडमिन';

  @override
  String get roleSiteManager => 'साइट सुपरवाइजर';

  @override
  String get roleViewer => 'दर्शक';

  @override
  String get saveBtn => 'सहेजें';

  @override
  String get closeBtn => 'बंद करें';

  @override
  String get doneBtn => 'हो गया';

  @override
  String get undoBtn => 'पीछे करें';

  @override
  String get clearBtn => 'साफ़ करें';

  @override
  String get addBtn => 'जोड़ें';

  @override
  String get editBtn => 'बदलें';

  @override
  String get renameBtn => 'नाम बदलें';

  @override
  String get shareBtn => 'शेयर करें';

  @override
  String get moreActionsLabel => 'अन्य विकल्प';

  @override
  String get confirmBtn => 'पुष्टि करें';

  @override
  String get skipBtn => 'छोड़ें';

  @override
  String get continueBtn => 'आगे बढ़ें';

  @override
  String get understoodBtn => 'ठीक है';

  @override
  String get optionalLabel => 'वैकल्पिक';

  @override
  String get readAloudTooltip => 'सुनें';

  @override
  String get stopReadingTooltip => 'पढ़ना रोकें';

  @override
  String get markDefectTitle => 'खराबी चिह्नित करें';

  @override
  String get markDefectInstruction =>
      'फ़ोटो में दरार, रिसाव या खराबी पर गोला बनाएँ।';

  @override
  String get applyMarkupBtn => 'निशान सहेजें';

  @override
  String applyMarkupCountBtn(int count) {
    return 'सहेजें ($count)';
  }

  @override
  String get addPhotoBtn => 'फ़ोटो जोड़ें';

  @override
  String get addPhotosBtn => 'फ़ोटो जोड़ें';

  @override
  String get takePhotoCamera => 'कैमरे से फ़ोटो लें';

  @override
  String get chooseFromGallery => 'गैलरी से चुनें';

  @override
  String get photoSourceLabel => 'फ़ोटो चुनें';

  @override
  String get workStageLabel => 'काम का चरण';

  @override
  String get markDefectBtn => 'खराबी चिह्नित करें';

  @override
  String get defectMarkedBadge => 'खराबी चिह्नित';

  @override
  String get recordVoiceNoteBtn => 'वॉइस नोट जोड़ें (अधिकतम 10 सेकंड)';

  @override
  String recordingSecondsLeft(int seconds) {
    return 'रिकॉर्डिंग... $seconds सेकंड शेष';
  }

  @override
  String get stopRecordingBtn => 'रोकें';

  @override
  String get voiceNoteAttached => 'वॉइस नोट जोड़ा गया';

  @override
  String get rerecordBtn => 'फिर से रिकॉर्ड करें';

  @override
  String get captionLabel => 'विवरण (वैकल्पिक)';

  @override
  String get captionHint => 'फ़ोटो में क्या काम दिख रहा है लिखें...';

  @override
  String get uploadPhotoBtn => 'फ़ोटो अपलोड करें';

  @override
  String uploadPhotosCountBtn(int count) {
    return 'अपलोड करें ($count)';
  }

  @override
  String get uploadingLabel => 'अपलोड हो रहा है...';

  @override
  String get photoUploadedSuccess => 'फ़ोटो अपलोड हो गया।';

  @override
  String get photoQueuedOffline =>
      'ऑफ़लाइन सहेजा गया। इंटरनेट जुड़ने पर अपलोड होगा।';

  @override
  String get dailyLimitReachedTitle => 'आज की फ़ोटो सीमा पूरी हुई';

  @override
  String dailyLimitReachedMsg(int limit) {
    return 'इस साइट के लिए आज की $limit फ़ोटो की सीमा पूरी हो गई है। सीमा बढ़ाने के लिए एडमिन से संपर्क करें या कल प्रयास करें।';
  }

  @override
  String photosLimitCountToday(int count, int limit) {
    return 'आज $count/$limit';
  }

  @override
  String photosCountToday(int count) {
    return 'आज $count';
  }

  @override
  String get noPhotosYet => 'अभी कोई फ़ोटो नहीं जोड़ी गई है।';

  @override
  String noPhotosForStage(String stage) {
    return '$stage चरण की कोई फ़ोटो नहीं है।';
  }

  @override
  String get galleryEmpty => 'अभी साइट की कोई फ़ोटो नहीं है।';

  @override
  String get preparingShare => 'शेयर करने के लिए फ़ोटो तैयार की जा रही हैं...';

  @override
  String shareFailed(String error) {
    return 'फ़ोटो शेयर नहीं हो सकीं: $error';
  }

  @override
  String photoCountLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count फ़ोटो',
      one: '1 फ़ोटो',
    );
    return '$_temp0';
  }

  @override
  String byUploader(String name) {
    return '$name द्वारा';
  }

  @override
  String get playVoiceNote => 'वॉइस नोट सुनें';

  @override
  String get stopVoiceNote => 'वॉइस नोट रोकें';

  @override
  String get micPermissionDenied =>
      'वॉइस नोट रिकॉर्ड करने के लिए माइक्रोफ़ोन अनुमति चाहिए।';

  @override
  String get attachmentsTitle => 'फ़ाइलें';

  @override
  String get noAttachments => 'कोई फ़ाइल संलग्न नहीं है';

  @override
  String get addFileBtn => 'फ़ाइल जोड़ें';

  @override
  String get renameFileTitle => 'फ़ाइल का नाम बदलें';

  @override
  String get fileNameLabel => 'फ़ाइल का नाम';

  @override
  String get deleteFileTitle => 'फ़ाइल हटाएँ';

  @override
  String deleteFileConfirm(String name) {
    return '\"$name\" को हटाएँ?';
  }

  @override
  String get couldNotOpenFile => 'यह फ़ाइल आपके डिवाइस पर नहीं खुल सकी।';

  @override
  String uploadFailedFile(String name) {
    return '$name अपलोड नहीं हो सकी';
  }

  @override
  String get uploadChoicePhoto => 'फ़ोटो (कैमरा या गैलरी)';

  @override
  String get uploadChoiceFile => 'दस्तावेज़ / PDF / ड्राइंग';

  @override
  String waitingOnTask(String title) {
    return 'रुका कारण: $title';
  }

  @override
  String get dependencyNoticeTitle => 'पिछला कार्य अभी बाकी है';

  @override
  String dependencyNoticeBody(String title) {
    return '\"$title\" अभी पूरा नहीं हुआ है। क्या आप फिर भी यह काम शुरू करना चाहते हैं?';
  }

  @override
  String get startAnywayBtn => 'फिर भी शुरू करें';

  @override
  String get assignTeamTitle => 'टीम चुनें';

  @override
  String get selectMembersSubtitle => 'एक या अधिक सदस्य चुनें';

  @override
  String get searchMembersHint => 'नाम या भूमिका से खोजें';

  @override
  String teamMembersCount(int count) {
    return '$count सदस्य';
  }

  @override
  String get selectAllBtn => 'सभी चुनें';

  @override
  String get deselectAllBtn => 'चयन साफ़ करें';

  @override
  String get assignOptionalLabel => 'टीम चुनें (वैकल्पिक)';

  @override
  String get tapToSelectMembers => 'लोग चुनने के लिए टैप करें';

  @override
  String get addMoreBtn => 'और जोड़ें';

  @override
  String get noMembersMatch => 'कोई सदस्य नहीं मिला।';

  @override
  String get taskDetailsTitle => 'कार्य विवरण';

  @override
  String get newTaskTitle => 'नया कार्य';

  @override
  String get editTaskTitle => 'कार्य बदलें';

  @override
  String get taskTitleRequired => 'कार्य का नाम दर्ज करें।';

  @override
  String get workLocationLabel => 'कार्य स्थान';

  @override
  String get flatOrAreaLabel => 'फ़्लैट';

  @override
  String get commonAreaLabel => 'साझा क्षेत्र';

  @override
  String get projectWideLabel => 'पूरा प्रोजेक्ट';

  @override
  String get commonAreaNameLabel => 'स्थान का नाम';

  @override
  String get commonAreaNameHint => 'जैसे लॉबी, छत, सीढ़ी';

  @override
  String get phaseLabel => 'कार्य चरण';

  @override
  String get noPhase => 'कोई नहीं';

  @override
  String get dueDateLabel => 'अंतिम तिथि';

  @override
  String get noDueDate => 'कोई अंतिम तिथि नहीं';

  @override
  String get priorityLabel => 'प्राथमिकता';

  @override
  String get checklistStepsLabel => 'चेकलिस्ट चरण';

  @override
  String get addStepHint => 'नया चरण जोड़ें...';

  @override
  String get addStepBtn => 'चरण जोड़ें';

  @override
  String get suggestStepsBtn => 'चरण सुझाएँ';

  @override
  String stepsProgressLabel(int done, int total) {
    return '$done/$total चरण';
  }

  @override
  String get createTaskBtn => 'कार्य बनाएँ';

  @override
  String get updateTaskBtn => 'बदलाव सहेजें';

  @override
  String deleteTaskConfirmMsg(String title) {
    return '\"$title\" को स्थायी रूप से हटाएँ?';
  }

  @override
  String get taskCreatedSuccess => 'कार्य बन गया।';

  @override
  String get taskUpdatedSuccess => 'कार्य सहेजा गया।';

  @override
  String get taskDeletedSuccess => 'कार्य हटाया गया।';

  @override
  String get statusLabel => 'स्थिति';

  @override
  String get siteNotesTitle => 'साइट नोट्स';

  @override
  String get addNoteBtn => 'नोट जोड़ें';

  @override
  String get noteHint => 'निरीक्षण या निर्देश लिखें...';

  @override
  String get markNeedsFollowUp => 'फ़ॉलो-अप आवश्यक';

  @override
  String get needsFollowUpBadge => 'फ़ॉलो-अप';

  @override
  String get resolveNoteBtn => 'सुलझाएँ';

  @override
  String get resolveNoteTitle => 'नोट सुलझाया गया चिह्नित करें';

  @override
  String get resolutionHint => 'समस्या कैसे ठीक की गई?';

  @override
  String get resolvedLabel => 'सुलझाया गया';

  @override
  String get noSiteNotesYet => 'अभी कोई साइट नोट नहीं है।';

  @override
  String get sendReminderBtn => 'टीम को याद दिलाएँ';

  @override
  String get assignedToLabel => 'जिम्मेदार';

  @override
  String get unassignedLabel => 'किसी को नहीं सौंपा गया';

  @override
  String get managePhasesMenu => 'चरण प्रबंधित करें';

  @override
  String get suggestWorkPlanMenu => 'कार्य योजना सुझाएँ';

  @override
  String get sendRemindersMenu => 'रिमाइंडर भेजें';

  @override
  String get switchToBoardMenu => 'बोर्ड दृश्य';

  @override
  String get switchToChecklistMenu => 'चेकलिस्ट दृश्य';

  @override
  String get copyToFlatsMenu => 'अन्य फ़्लैट में कॉपी करें';

  @override
  String get searchTasksHint => 'कार्य, फ़्लैट या टीम खोजें';

  @override
  String get addTaskBtn => 'कार्य जोड़ें';

  @override
  String filterAllCount(int count) {
    return 'सभी ($count)';
  }

  @override
  String get filterAll => 'सभी';

  @override
  String get filterPending => 'बाकी';

  @override
  String get filterFollowUp => 'फ़ॉलो-अप';

  @override
  String get phasesTitle => 'कार्य चरण';

  @override
  String get addPhaseBtn => 'चरण जोड़ें';

  @override
  String get phaseNameLabel => 'चरण का नाम';

  @override
  String get phaseNameHint => 'जैसे नींव, ईंट चिनाई, प्लास्टर';

  @override
  String get phaseColorLabel => 'रंग';

  @override
  String get loadDefaultPhases => 'मानक चरण जोड़ें';

  @override
  String get noPhasesYet => 'अभी कोई कार्य चरण नहीं है।';

  @override
  String deletePhaseConfirm(String name) {
    return '\"$name\" चरण हटाएँ?';
  }

  @override
  String flatProgressSummary(int done, int total) {
    return '$total में से $done पूर्ण';
  }

  @override
  String get commonAreaGroupTitle => 'साझा क्षेत्र';

  @override
  String get flatsGroupTitle => 'फ़्लैट';

  @override
  String get generalTasksTitle => 'प्रोजेक्ट कार्य';

  @override
  String get copyTasksToFlatsTitle => 'अन्य फ़्लैट में कार्य कॉपी करें';

  @override
  String get copyTasksToFlatsSubtitle =>
      'चुनें किन फ़्लैट में ये कार्य कॉपी करने हैं:';

  @override
  String copyToCountFlatsBtn(int count) {
    return '$count फ़्लैट में कॉपी करें';
  }

  @override
  String tasksCopiedCount(int count) {
    return '$count फ़्लैट में कार्य कॉपी हो गए।';
  }

  @override
  String get myTasksTitle => 'मेरे कार्य';

  @override
  String get noAssignedTasksTitle => 'आपको कोई कार्य नहीं सौंपा गया है';

  @override
  String get noAssignedTasksSubtitle =>
      'जब कोई आपको कार्य सौंपेगा, वह यहाँ दिखेगा।';

  @override
  String get noTasksInFilterTitle => 'इस टैब में कोई कार्य नहीं है';

  @override
  String openTasksTab(int count) {
    return 'बाकी ($count)';
  }

  @override
  String doneTasksTab(int count) {
    return 'पूर्ण ($count)';
  }

  @override
  String get dueTodayBadge => 'आज अंतिम तिथि';

  @override
  String get overdueBadge => 'समय से पीछे';

  @override
  String dueOnDate(String date) {
    return 'अंतिम तिथि $date';
  }

  @override
  String get scheduleTitle => 'कार्यक्रम';

  @override
  String get completedTodayLabel => 'इस दिन पूर्ण';

  @override
  String tasksForSelectedDay(String date) {
    return '$date के कार्य';
  }

  @override
  String get noTasksScheduledDay =>
      'इस दिन के लिए कोई कार्य निर्धारित नहीं है।';

  @override
  String get overdueTasksHeader => 'समय से पीछे';

  @override
  String dueOnSelectedDayHeader(String date) {
    return '$date की अंतिम तिथि';
  }

  @override
  String get shareToTaskTitle => 'फ़ाइल को कार्य में सहेजें';

  @override
  String get shareToTaskSubtitle =>
      'चुनें कि यह फ़ाइल किस कार्य में जोड़नी है।';

  @override
  String filesReadyToAttach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count फ़ाइलें जोड़ने के लिए तैयार',
      one: '1 फ़ाइल जोड़ने के लिए तैयार',
    );
    return '$_temp0';
  }

  @override
  String get selectProjectLabel => 'प्रोजेक्ट';

  @override
  String get selectTaskLabel => 'कार्य';

  @override
  String get attachFilesBtn => 'कार्य में जोड़ें';

  @override
  String get filesAttachedSuccess => 'फ़ाइलें कार्य में जुड़ गईं।';

  @override
  String get noProjectsAvailable => 'कोई सक्रिय प्रोजेक्ट उपलब्ध नहीं है।';

  @override
  String get noTasksInProject => 'इस प्रोजेक्ट में कोई कार्य नहीं मिला।';

  @override
  String get noMatchingTasks => 'फ़िल्टर से कोई कार्य नहीं मिला।';

  @override
  String get siteCrewTitle => 'आज के कामगार';

  @override
  String get addContractorBtn => 'ठेकेदार जोड़ें';

  @override
  String get manageContractorsTitle => 'ठेकेदार';

  @override
  String get contractorNameLabel => 'ठेकेदार का नाम';

  @override
  String get contractorNameHint => 'जैसे रमेश तिवारी';

  @override
  String get workNotesOptionalHint => 'आज किया गया काम (वैकल्पिक)';

  @override
  String get tradeHelpers => 'हेल्पर';

  @override
  String get tradeMasons => 'राजमिस्त्री';

  @override
  String get tradeEarthwork => 'मिट्टी काम';

  @override
  String get tradeCentering => 'सेंटरिंग';

  @override
  String totalCrewCount(int count) {
    return '$count कामगार';
  }

  @override
  String get saveAttendanceBtn => 'आज की उपस्थिति सहेजें';

  @override
  String get attendanceSavedSuccess => 'उपस्थिति सहेजी गई।';

  @override
  String get attendanceDraftNotice => 'ड्राफ़्ट फ़ोन में सहेजा गया';

  @override
  String get crewSummaryBtn => 'कामगार सारांश';

  @override
  String get exportExcelBtn => 'एक्सेल डाउनलोड';

  @override
  String deleteContractorConfirm(String name) {
    return 'क्या \"$name\" को ठेकेदार सूची से हटाएँ?';
  }

  @override
  String get noContractorsYet => 'अभी कोई ठेकेदार नहीं जोड़ा गया है।';

  @override
  String get rollupPeriodToday => 'आज';

  @override
  String get rollupPeriodWeek => 'इस सप्ताह';

  @override
  String get rollupPeriodMonth => 'इस महीने';

  @override
  String get contractorSummaryTitle => 'सभी साइटों का कामगार सारांश';

  @override
  String totalWorkerDays(int count) {
    return '$count कामगार-दिन';
  }

  @override
  String get stockTab => 'स्टॉक';

  @override
  String get ordersTab => 'ऑर्डर';

  @override
  String get vendorsBillsTab => 'विक्रेता और बिल';

  @override
  String get vendorsTab => 'विक्रेता';

  @override
  String get searchMaterialsHint => 'सामग्री खोजें...';

  @override
  String get usedMaterialBtn => 'उपयोग हुआ';

  @override
  String get orderMaterialBtn => 'मँगवाएँ';

  @override
  String get addMaterialBtn => 'सामग्री जोड़ें';

  @override
  String get adjustStockBtn => 'स्टॉक बदलें';

  @override
  String get transferStockBtn => 'दूसरी साइट भेजें';

  @override
  String get receiveDeliveryBtn => 'डिलीवरी प्राप्त करें';

  @override
  String get requestMaterialBtn => 'सामग्री माँगें';

  @override
  String get quickSelectMaterial => 'आम सामग्री चुनें';

  @override
  String get otherMaterialOption => 'अन्य सामग्री';

  @override
  String get itemNameLabel => 'सामग्री का नाम';

  @override
  String get itemNameHint => 'जैसे अल्ट्राटेक सीमेंट';

  @override
  String get categoryLabel => 'श्रेणी';

  @override
  String get unitLabel => 'इकाई';

  @override
  String get quantityLabel => 'मात्रा';

  @override
  String get currentStockLabel => 'मौजूदा स्टॉक';

  @override
  String get lowStockAlertLevel => 'कम स्टॉक चेतावनी स्तर';

  @override
  String inStockHint(String qty, String unit) {
    return 'साइट पर स्टॉक: $qty $unit';
  }

  @override
  String get outOfStockStatus => 'स्टॉक खत्म';

  @override
  String get lowStockStatus => 'कम स्टॉक';

  @override
  String get healthyStockStatus => 'स्टॉक उपलब्ध';

  @override
  String get destinationSiteLabel => 'गंतव्य साइट';

  @override
  String get vehicleNoLabel => 'गाड़ी नंबर (वैकल्पिक)';

  @override
  String get driverNameLabel => 'ड्राइवर का नाम (वैकल्पिक)';

  @override
  String get dispatchTransferBtn => 'ट्रांसफर भेजें';

  @override
  String get confirmReceivedBtn => 'प्राप्ति पुष्टि करें';

  @override
  String get qtyReceivedLabel => 'प्राप्त मात्रा';

  @override
  String get qtyDamagedLabel => 'खराब मात्रा';

  @override
  String get invoiceNumberLabel => 'बिल नंबर (वैकल्पिक)';

  @override
  String get billPhotoLabel => 'बिल फ़ोटो (वैकल्पिक)';

  @override
  String get deliveryPhotoLabel => 'डिलीवरी फ़ोटो (वैकल्पिक)';

  @override
  String get deliveryRecordedSuccess => 'डिलीवरी दर्ज हुई और स्टॉक अपडेट हुआ।';

  @override
  String get stockUpdatedSuccess => 'स्टॉक अपडेट हो गया।';

  @override
  String get transferDispatchedSuccess => 'सामग्री दूसरी साइट भेजी गई।';

  @override
  String get transferConfirmedSuccess => 'प्राप्त सामग्री स्टॉक में जुड़ गई।';

  @override
  String get requestSubmittedSuccess => 'सामग्री माँग भेज दी गई।';

  @override
  String get approveAndPoBtn => 'मंज़ूर करें';

  @override
  String get rejectBtn => 'अस्वीकार करें';

  @override
  String get markOrderedBtn => 'ऑर्डर किया गया चिह्नित करें';

  @override
  String get sharePoBtn => 'ऑर्डर शेयर करें';

  @override
  String get disputeBtn => 'विवाद दर्ज करें';

  @override
  String get markPaidBtn => 'भुगतान हो गया';

  @override
  String get checkBillBtn => 'बिल जाँचें';

  @override
  String get noStockYet => 'इस साइट पर अभी कोई सामग्री नहीं है।';

  @override
  String get noOrdersYet => 'अभी कोई ऑर्डर या ट्रांसफर नहीं है।';

  @override
  String get noVendorsYet => 'अभी कोई विक्रेता नहीं जोड़ा गया है।';

  @override
  String get addVendorBtn => 'विक्रेता जोड़ें';

  @override
  String get editVendorTitle => 'विक्रेता बदलें';

  @override
  String get vendorNameLabel => 'विक्रेता का नाम';

  @override
  String get contactPersonLabel => 'संपर्क व्यक्ति (वैकल्पिक)';

  @override
  String get addressLabel => 'पता (वैकल्पिक)';

  @override
  String get gstinLabel => 'GST नंबर (वैकल्पिक)';

  @override
  String get callBtn => 'कॉल';

  @override
  String get whatsappBtn => 'WhatsApp';

  @override
  String get paidStatus => 'भुगतान पूर्ण';

  @override
  String get disputedStatus => 'विवादित';

  @override
  String get pendingStatus => 'लंबित';

  @override
  String get approvedStatus => 'मंज़ूर';

  @override
  String get orderedStatus => 'ऑर्डर हो गया';

  @override
  String get deliveredStatus => 'पहुँच गया';

  @override
  String get rejectedStatus => 'अस्वीकृत';

  @override
  String get suggestWorkPlanTitle => 'कार्य योजना सुझाएँ';

  @override
  String get workScopeLabel => 'कहाँ लागू करें';

  @override
  String get wholeProjectOption => 'पूरा प्रोजेक्ट';

  @override
  String get specificFlatOption => 'एक फ़्लैट / क्षेत्र';

  @override
  String get buildingTypeHint =>
      'इमारत और काम का चरण लिखें (जैसे G+3 ईंट चिनाई)';

  @override
  String get generatePlanBtn => 'योजना सुझाएँ';

  @override
  String applySelectedTasksBtn(int count) {
    return '$count कार्य जोड़ें';
  }

  @override
  String suggestedTasksCount(int count) {
    return '$count सुझाए गए कार्य';
  }

  @override
  String get assistantTitle => 'साइट सहायक';

  @override
  String get chatTab => 'चैट';

  @override
  String get teamActivityTab => 'टीम गतिविधि';

  @override
  String get typeOrSpeakHint => 'सवाल पूछें या साइट अपडेट लिखें...';

  @override
  String get holdToSpeakHint => 'बोलने के लिए दबाकर रखें या टैप करें';

  @override
  String get listeningNow => 'सुन रहा है...';

  @override
  String get tapToStopRecording =>
      'रिकॉर्ड हो रहा है — भेजने के लिए फिर टैप करें';

  @override
  String get emptyAssistantTitle => 'अपनी भाषा में साइट अपडेट दर्ज करें';

  @override
  String get emptyAssistantSubtitle =>
      'कामगार संख्या, सामग्री माँग या काम की स्थिति बोलें या हिंदी, अंग्रेज़ी या बंगाली में लिखें।';

  @override
  String get examplePromptCrew => 'आज 5 राजमिस्त्री और 10 हेल्पर काम पर आए';

  @override
  String get examplePromptMaterial =>
      'फ़्लैट 201 के लिए 50 बोरी सीमेंट मँगवाएँ';

  @override
  String get examplePromptTask => 'फ़्लैट 104 में प्लास्टर पूरा हुआ';

  @override
  String get confirmSaveBtn => 'पुष्टि करें और सहेजें';

  @override
  String get adjustActionBtn => 'पहले बदलें';

  @override
  String get savedActionBadge => 'सहेजा गया';

  @override
  String get cancelledActionBadge => 'रद्द किया गया';

  @override
  String get pendingApprovalBadge => 'पुष्टि आवश्यक';

  @override
  String get supervisionEmpty => 'टीम से अभी कोई सहायक लॉग नहीं है।';

  @override
  String get sendTaskRemindersTitle => 'कार्य रिमाइंडर भेजें';

  @override
  String get customMessageOptional => 'संदेश (वैकल्पिक)';

  @override
  String get customMessageHint => 'टीम के लिए छोटा संदेश लिखें...';

  @override
  String sendReminderSelectedBtn(int count) {
    return 'भेजें ($count)';
  }

  @override
  String get remindAllMatchingBtn => 'सभी को याद दिलाएँ';

  @override
  String get noPendingReminders => 'कोई बाकी या विलंबित कार्य नहीं है।';

  @override
  String get reminderSentSuccess => 'रिमाइंडर भेजा गया।';

  @override
  String get overviewTitle => 'सारांश';

  @override
  String get weeklyReportBtn => 'साप्ताहिक रिपोर्ट';

  @override
  String get approvalsTitle => 'आपकी मंज़ूरी बाकी है';

  @override
  String get noApprovalsTitle => 'अभी कोई स्वीकृति लंबित नहीं है';

  @override
  String get projectHealthTitle => 'साइट प्रगति';

  @override
  String get upcomingMilestonesTitle => 'आने वाले चरण';

  @override
  String get dailySummaryBannerTitle => 'दैनिक साइट सारांश';

  @override
  String get recentActivityTitle => 'हाल की गतिविधि';

  @override
  String get transferInsteadBtn => 'दूसरी साइट से भेजें';

  @override
  String get resolveOnSiteBtn => 'कार्य खोलें';

  @override
  String get rejectReasonLabel => 'कारण';

  @override
  String get rejectReasonHint => 'अस्वीकार करने का कारण लिखें';

  @override
  String get teamTab => 'टीम और पहुँच';

  @override
  String get catalogTab => 'सामग्री सूची';

  @override
  String get ordersReportsTab => 'ऑर्डर और रिपोर्ट';

  @override
  String get addMemberBtn => 'सदस्य जोड़ें';

  @override
  String get changeRoleBtn => 'भूमिका बदलें';

  @override
  String get assignProjectsBtn => 'प्रोजेक्ट पहुँच';

  @override
  String get removeMemberBtn => 'हटाएँ';

  @override
  String removeMemberConfirm(String name) {
    return '\"$name\" को टीम से हटाएँ?';
  }

  @override
  String get addMaterialCatalogBtn => 'सूची आइटम जोड़ें';

  @override
  String get editMaterialCatalogTitle => 'सामग्री बदलें';

  @override
  String get standardRateLabel => 'मानक दर (INR)';

  @override
  String get activeItemLabel => 'सूची में सक्रिय';

  @override
  String get seedStandardCatalogBtn => 'मानक सामग्री जोड़ें';

  @override
  String get seedStandardVendorsBtn => 'उदाहरण विक्रेता जोड़ें';

  @override
  String get executiveReportBtn => 'कंपनी रिपोर्ट डाउनलोड';

  @override
  String sitesCountLabel(int count) {
    return '$count सक्रिय साइटें';
  }

  @override
  String workersTodayLabel(int count) {
    return 'आज $count कामगार';
  }

  @override
  String pendingOrdersLabel(int count) {
    return '$count मंज़ूरी बाकी';
  }

  @override
  String get syncRetryingMsg => 'बाकी अपडेट फिर से भेजे जा रहे हैं...';

  @override
  String syncRetryCount(int count) {
    return 'पुनः प्रयास ($count)';
  }

  @override
  String syncQueuedCount(int count) {
    return '$count कतार में';
  }

  @override
  String get syncDoneLabel => 'सिंक पूर्ण';

  @override
  String get updateStatusBtn => 'स्थिति बदलें';

  @override
  String get updateOrderStatusTitle => 'ऑर्डर स्थिति बदलें';

  @override
  String get orderStatusLockedBanner =>
      'डिलीवरी हो गई और बिल अपलोड है। स्थिति लॉक है और अब बदली नहीं जा सकती।';

  @override
  String get invoiceUploadedLabel => 'बिल अपलोड';

  @override
  String get invoiceMissingLabel => 'बिल अपलोड करें';

  @override
  String get uploadInvoiceToLockHint =>
      'डिलीवरी पक्की करने और स्थिति लॉक करने के लिए सप्लायर बिल या चालान अपलोड करें।';

  @override
  String get invoiceRequiredToLockNote => 'डिलीवरी और बिल अपलोड खुलेगा';

  @override
  String get viewInvoiceBtn => 'बिल देखें';

  @override
  String orderStatusUpdatedMsg(String status) {
    return 'ऑर्डर स्थिति \"$status\" हो गई';
  }

  @override
  String get noMatchingOrders => 'इस स्थिति में कोई ऑर्डर नहीं है।';

  @override
  String get orderStatusStepHint => 'अगला चरण चुनें या नीचे स्थिति बदलें';

  @override
  String get sendNotificationBtn => 'सूचना भेजें';

  @override
  String get allAssigneesOption => 'सभी सदस्य';

  @override
  String get noPhoneSavedMsg => 'इस व्यक्ति का फ़ोन नंबर सेव नहीं है।';

  @override
  String get notifyAndMessageTitle => 'सदस्य को सूचना या संदेश भेजें';

  @override
  String get taskTitleLabel => 'कार्य';

  @override
  String reminderSentSummary(int users, int tasks) {
    String _temp0 = intl.Intl.pluralLogic(
      users,
      locale: localeName,
      other: 'लोगों',
      one: 'व्यक्ति',
    );
    String _temp1 = intl.Intl.pluralLogic(
      tasks,
      locale: localeName,
      other: 'कार्यों',
      one: 'कार्य',
    );
    return '$users $_temp0 को $tasks $_temp1 का रिमाइंडर भेजा गया।';
  }

  @override
  String reminderInboxOnlyNote(int count) {
    return '$count के पास पुश डिवाइस नहीं है — इन-ऐप इनबॉक्स में सहेजा गया।';
  }

  @override
  String get appUpdatesTitle => 'ऐप अपडेट';

  @override
  String get appUpdatesDesc =>
      'अलग इंस्टॉलर डाउनलोड किए बिना सीधे नए UI और फ़ीचर अपडेट इंस्टॉल करें।';

  @override
  String currentVersionLabel(String version) {
    return 'इंस्टॉल किया गया संस्करण: v$version';
  }

  @override
  String get checkForUpdatesBtn => 'अपडेट जांचें';

  @override
  String get checkingForUpdatesLabel => 'अपडेट जांचे जा रहे हैं...';

  @override
  String appUpToDateLabel(String version) {
    return 'आप नवीनतम संस्करण (v$version) पर हैं।';
  }

  @override
  String updateAvailableTitle(String version) {
    return 'नया अपडेट उपलब्ध: v$version';
  }

  @override
  String get updateNowBtn => 'अपडेट करें';

  @override
  String downloadingUpdateLabel(int percent) {
    return 'अपडेट डाउनलोड हो रहा है... $percent%';
  }

  @override
  String get verifyingUpdateLabel => 'इंस्टॉलर सत्यापित किया जा रहा है...';

  @override
  String get installingUpdateLabel =>
      'अपडेट इंस्टॉल हो रहा है और ऐप रीस्टार्ट होगा...';

  @override
  String updateCheckFailedLabel(String error) {
    return 'अपडेट विफल: $error';
  }

  @override
  String get authMethodEmail => 'ईमेल और पासवर्ड';

  @override
  String get authMethodMobileOtp => 'मोबाइल और OTP';

  @override
  String get browserOtpWaitingTitle =>
      'अपने ब्राउज़र में OTP सत्यापन पूरा करें';

  @override
  String browserOtpWaitingSubtitle(String phone) {
    return 'हमने +91 $phone के लिए एक सत्यापन पेज खोला है। आगे बढ़ने के लिए वहाँ 6-अंकीय SMS कोड दर्ज करें।';
  }

  @override
  String get openBrowserAgain => 'ब्राउज़र फिर से खोलें';

  @override
  String get desktopOtpHint =>
      'SMS कोड से आपका मोबाइल नंबर सत्यापित करने के लिए एक सुरक्षित ब्राउज़र टैब खुलेगा।';

  @override
  String get selectTasksBtn => 'चुनें';

  @override
  String selectedTasksCount(int count) {
    return '$count चुने गए';
  }

  @override
  String deleteSelectedTasksBtn(int count) {
    return 'हटाएँ ($count)';
  }

  @override
  String deleteSelectedTasksTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'कार्य',
      one: 'कार्य',
    );
    return '$count $_temp0 हटाएँ?';
  }

  @override
  String deleteSelectedTasksConfirmMsg(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'कार्यों',
      one: 'कार्य',
    );
    return 'चयनित $count $_temp0 को स्थायी रूप से हटाएँ? इसे वापस नहीं लिया जा सकता।';
  }

  @override
  String tasksDeletedSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'कार्य',
      one: 'कार्य',
    );
    return '$count $_temp0 हटाए गए।';
  }

  @override
  String andMoreTasksCount(int count) {
    return '...और $count अन्य';
  }
}
