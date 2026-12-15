// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SiteSync';

  @override
  String get loginTitle => 'Login';

  @override
  String get emailLabel => 'Email';

  @override
  String get passwordLabel => 'Password';

  @override
  String get submitBtn => 'Submit';

  @override
  String get tasksTitle => 'Tasks';

  @override
  String get calendarTitle => 'Calendar';

  @override
  String get progressTitle => 'Progress';

  @override
  String get attendanceTitle => 'Attendance';

  @override
  String get materialsTitle => 'Materials';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get activeWorkspace => 'Active Workspace';

  @override
  String get languageLabel => 'Language';

  @override
  String get navProjects => 'Projects';

  @override
  String get navMyTasks => 'My Tasks';

  @override
  String get navDashboard => 'Overview';

  @override
  String get navAssistant => 'Assistant';

  @override
  String get appearance => 'Appearance';

  @override
  String get appearanceDescription => 'Choose light or dark mode.';

  @override
  String get systemTheme => 'System';

  @override
  String get lightTheme => 'Light';

  @override
  String get darkTheme => 'Dark';

  @override
  String get languageDescription =>
      'Choose the app language and automatic translation language.';

  @override
  String get textSize => 'Text Size';

  @override
  String get textSizeDescription => 'Make text larger and easier to read.';

  @override
  String get textScaleStandard => 'Standard';

  @override
  String get textScaleStandardDesc => 'Default text size';

  @override
  String get textScaleLarge => 'Large';

  @override
  String get textScaleLargeDesc => 'Easier to read outdoors';

  @override
  String get textScaleExtraLarge => 'Extra Large';

  @override
  String get textScaleExtraLargeDesc => 'Largest text size for maximum clarity';

  @override
  String get preview => 'Preview';

  @override
  String get previewHeading => 'Site workspace settings';

  @override
  String get previewBody =>
      'Buttons, forms, and task lists use this text size.';

  @override
  String get adminConsoleTitle => 'Admin Console';

  @override
  String get adminConsoleSubtitle =>
      'Manage team access, material prices, vendors, and orders.';

  @override
  String get notificationPreferences => 'Alerts & Summaries';

  @override
  String get notificationPreferencesDesc =>
      'Choose which site updates send a notification.';

  @override
  String get urgentAlertsTitle => 'Urgent Site Alerts';

  @override
  String get urgentAlertsDesc =>
      'Blocked tasks, low stock, bill mismatches, and pending orders.';

  @override
  String get dailySummaryTitle => 'Daily Evening Summary (8:00 PM)';

  @override
  String get dailySummaryDesc =>
      'Once-a-day summary of crew count, finished tasks, photos, and issues.';

  @override
  String get adminPinTitle => 'Admin Security PIN';

  @override
  String get adminPinSubtitleSet => '4-digit PIN is set for deleting projects.';

  @override
  String get adminPinSubtitleNotSet =>
      'Set a 4-digit PIN before deleting a project.';

  @override
  String get setAdminPin => 'Set PIN';

  @override
  String get changeAdminPin => 'Change PIN';

  @override
  String get enterFourDigitPin => 'New 4-digit PIN';

  @override
  String get confirmFourDigitPin => 'Confirm 4-digit PIN';

  @override
  String get pinMustBeFourDigits => 'Enter a 4-digit number.';

  @override
  String get pinsDoNotMatch => 'PINs do not match.';

  @override
  String get adminPinSaved => 'Admin PIN saved.';

  @override
  String get savePin => 'Save PIN';

  @override
  String get welcomeBack => 'Sign in';

  @override
  String get signInToContinue => 'Enter your email and password to continue.';

  @override
  String get createAccount => 'Create Account';

  @override
  String get createAccountSubtitle => 'Enter your details to get started.';

  @override
  String get fullName => 'Full Name';

  @override
  String get fullNameHint => 'Enter your name';

  @override
  String get enterNameError => 'Please enter your full name';

  @override
  String get confirmPassword => 'Confirm Password';

  @override
  String get reenterPasswordHint => 'Re-enter your password';

  @override
  String get sendVerificationCode => 'Send Code';

  @override
  String otpSentTo(String phone) {
    return 'Code sent to +91 $phone';
  }

  @override
  String get otpSentNotice => 'Code sent. Check your messages.';

  @override
  String get alreadyHaveAccount => 'Already have an account?';

  @override
  String get logIn => 'Sign In';

  @override
  String get resetPassword => 'Reset Password';

  @override
  String get enterPhonePrompt => 'Enter your mobile number';

  @override
  String get verifyIdentityPrompt => 'Enter the verification code';

  @override
  String get setNewPasswordPrompt => 'Set a new password';

  @override
  String get sendSmsPrompt => 'We will send a 6-digit code by SMS.';

  @override
  String otpSentPrompt(String phone) {
    return 'Enter the 6-digit code sent to +91 $phone';
  }

  @override
  String get choosePasswordPrompt =>
      'Choose a password with at least 6 characters.';

  @override
  String get verify => 'Verify';

  @override
  String get changeDetails => 'Change Details';

  @override
  String get passwordResetSuccess => 'Password updated. Please sign in.';

  @override
  String get recaptchaNotice =>
      'Protected by reCAPTCHA. Google Privacy Policy and Terms apply.';

  @override
  String get addFlat => 'Add Flat';

  @override
  String get flatNumber => 'Flat Number';

  @override
  String get flatNumberHint => 'E.g. 101';

  @override
  String get noFlatsYet => 'No flats yet.\nTap \"Add Flat\" to get started.';

  @override
  String get noFlatsAdded => 'No flats have been added yet.';

  @override
  String get downloadReports => 'Download Reports';

  @override
  String get downloadTaskReports => 'Download Task Reports';

  @override
  String get exportDaily => 'Daily Report';

  @override
  String get exportWeekly => 'Weekly Summary';

  @override
  String get exportMonthly => 'Monthly Report';

  @override
  String get exportCustom => 'Custom Date Range';

  @override
  String deleteFlat(String flatNumber) {
    return 'Delete Flat $flatNumber';
  }

  @override
  String get deleteFlatWarning =>
      'This removes the flat. Tasks inside it will be kept without a flat link. Continue?';

  @override
  String get markDone => 'Mark Done';

  @override
  String get unmarkDone => 'Mark Not Done';

  @override
  String get flat => 'Flat';

  @override
  String newTaskForFlat(String flatNumber) {
    return 'New Task for Flat $flatNumber';
  }

  @override
  String get titleLabel => 'Task Title';

  @override
  String get titleHint => 'E.g. Pour Foundation';

  @override
  String get notesLabel => 'Notes';

  @override
  String get notesHint => 'Add needed materials, warnings, or instructions...';

  @override
  String get noNotesProvided => 'No notes added.';

  @override
  String get saveTask => 'Save Task';

  @override
  String get editNotes => 'Edit Notes';

  @override
  String get saveNotes => 'Save Notes';

  @override
  String get deleteTask => 'Delete Task';

  @override
  String get deleteTaskConfirm => 'Delete this task?';

  @override
  String get noTasksYet => 'No tasks for this flat yet.';

  @override
  String finished(String date) {
    return 'Finished: $date';
  }

  @override
  String added(String date) {
    return 'Added: $date';
  }

  @override
  String addedBy(String name) {
    return 'Added by: $name';
  }

  @override
  String get unknownUser => 'Unknown user';

  @override
  String get untitled => 'Untitled';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get settings => 'Settings';

  @override
  String get logOut => 'Log Out';

  @override
  String get changePassword => 'Change Password';

  @override
  String get manageUsers => 'Manage Team';

  @override
  String get refresh => 'Refresh';

  @override
  String get deleteProject => 'Delete Project';

  @override
  String get deleteProjectWarning =>
      'This permanently deletes the project and all its tasks, calendar entries, and attendance records.';

  @override
  String get createProject => 'New Project';

  @override
  String get projectName => 'Project Name';

  @override
  String get projectNameHint => 'E.g. Greenview Residency';

  @override
  String get projectLocation => 'Location';

  @override
  String get projectLocationHint => 'E.g. Salt Lake Sector V';

  @override
  String get commitToDatabase => 'Save Project';

  @override
  String get noProjectsFound => 'No projects yet.';

  @override
  String get connectionError => 'Connection Error';

  @override
  String get mobileNumber => 'Mobile Number';

  @override
  String get mobileNumberHint => '98765 43210';

  @override
  String get sendOTP => 'Send Code';

  @override
  String get enterOTP => '6-Digit Code';

  @override
  String get verifySignIn => 'Verify & Sign In';

  @override
  String get changeNumber => 'Change Number';

  @override
  String get resendOTP => 'Resend Code';

  @override
  String resendIn(int seconds) {
    return 'Resend in ${seconds}s';
  }

  @override
  String get dontHaveAccount => 'Don\'t have an account?';

  @override
  String get signUp => 'Sign Up';

  @override
  String get signIn => 'Sign In';

  @override
  String get emailAddress => 'Email Address';

  @override
  String get emailHint => 'you@example.com';

  @override
  String get password => 'Password';

  @override
  String get passwordHint => 'Enter your password';

  @override
  String get forgotPassword => 'Forgot Password?';

  @override
  String get validMobileError => 'Enter a valid 10-digit mobile number';

  @override
  String get enterOTPError => 'Enter the 6-digit code';

  @override
  String get validEmailError => 'Enter a valid email address';

  @override
  String get enterPasswordError => 'Enter your password';

  @override
  String get currentPassword => 'Current Password';

  @override
  String get newPassword => 'New Password';

  @override
  String get newPasswordHint => 'At least 6 characters';

  @override
  String get confirmNewPassword => 'Confirm New Password';

  @override
  String get updatePassword => 'Update Password';

  @override
  String get fillAllFields => 'Please fill in all fields';

  @override
  String get passwordMinLength => 'New password must be at least 6 characters';

  @override
  String get passwordsDoNotMatch => 'Passwords do not match';

  @override
  String get passwordChangedSuccess => 'Password updated';

  @override
  String get projectDeletedSuccess => 'Project deleted.';

  @override
  String get exportFailed => 'Could not create report';

  @override
  String get importTasks => 'Copy Tasks';

  @override
  String get importTasksDescription => 'Copy tasks from another flat';

  @override
  String get importTasksInfo =>
      'Only task titles are copied. Notes stay empty.';

  @override
  String get selectSourceFlat => 'Select source flat';

  @override
  String get selectTasksToImport => 'Select tasks to copy';

  @override
  String get importSelected => 'Copy Selected';

  @override
  String get noOtherFlats => 'No other flats available.';

  @override
  String get noTasksToImport => 'This flat has no tasks to copy.';

  @override
  String get selectAtLeastOneTaskToImport => 'Select at least one task.';

  @override
  String get tasksImportedSuccess => 'Tasks copied.';

  @override
  String activeTab(int count) {
    return 'Active ($count)';
  }

  @override
  String archivedTab(int count) {
    return 'Archived ($count)';
  }

  @override
  String get searchProjectsHint => 'Search by project or location';

  @override
  String get noProjectsMatch => 'No projects match your search.';

  @override
  String get noArchivedProjects => 'No archived projects.';

  @override
  String get archiveProject => 'Archive Project';

  @override
  String get restoreProject => 'Restore to Active';

  @override
  String get permanentDelete => 'Delete Permanently';

  @override
  String get projectArchivedSuccess => 'Project moved to Archived.';

  @override
  String get projectRestoredSuccess => 'Project restored to Active.';

  @override
  String projectUpdateFailed(String error) {
    return 'Could not update project: $error';
  }

  @override
  String get upToDate => 'Up to date';

  @override
  String get oneUpdate => '1 update';

  @override
  String manyUpdates(int count) {
    return '$count updates';
  }

  @override
  String get retry => 'Retry';

  @override
  String get signOutReLogin => 'Sign Out & Sign In Again';

  @override
  String get projectLabel => 'Project';

  @override
  String get locationNotAdded => 'No location added';

  @override
  String get newProjectSubtitle => 'Set up a new construction site.';

  @override
  String get templateLabel => 'Setup Template';

  @override
  String get templateEmpty => 'Empty Project';

  @override
  String get templateEmptyDesc =>
      'Start fresh and add flats and tasks yourself';

  @override
  String get templateResidential => 'Residential Building (G+4)';

  @override
  String get templateResidentialDesc =>
      'Adds 8 flats, common areas, and standard checklists';

  @override
  String get templateCommercial => 'Commercial Fit-Out';

  @override
  String get templateCommercialDesc =>
      'Adds 6 commercial zones and fit-out phases';

  @override
  String get templateCopyExisting => 'Copy from Existing Project';

  @override
  String get templateCopyExistingDesc =>
      'Reuse flats and tasks from another site';

  @override
  String get selectProjectToCopy => 'Choose project to copy';

  @override
  String get selectProjectToCopyError => 'Select an existing project to copy.';

  @override
  String get enterProjectNameError => 'Enter a project name.';

  @override
  String get projectColorLabel => 'Site Color';

  @override
  String get siteLocationOptional => 'Site GPS Pin (Optional)';

  @override
  String get gpsPinNotSet => 'No location pin saved';

  @override
  String gpsCoordsLabel(String lat, String lng) {
    return 'Pin saved ($lat, $lng)';
  }

  @override
  String get getGps => 'Use Current Location';

  @override
  String get updateGps => 'Update';

  @override
  String get gpsRadiusLabel => 'Site radius (meters)';

  @override
  String get gpsUnavailableError =>
      'Location is off or unavailable. Check device GPS settings.';

  @override
  String createProjectFailed(String error) {
    return 'Could not create project: $error';
  }

  @override
  String get createProjectButton => 'Create Project';

  @override
  String get deleteProjectTitle => 'Delete Project';

  @override
  String get deleteProjectPermanentNote =>
      'All flats, tasks, attendance, and material records for this site will be permanently deleted.';

  @override
  String typeProjectNamePrompt(String name) {
    return 'Type \"$name\" to confirm';
  }

  @override
  String get projectNameMismatchError => 'Entered project name does not match.';

  @override
  String get enterAdminPinLabel => '4-digit Admin PIN';

  @override
  String get setPinInSettingsHint =>
      'No Admin PIN is set yet. Enter a new 4-digit PIN below (or set it in Settings).';

  @override
  String deleteProjectFailed(String error) {
    return 'Could not delete project: $error';
  }

  @override
  String get confirmDeleteBtn => 'Delete Permanently';

  @override
  String geofenceSwitchPrompt(String name) {
    return 'You appear to be at \"$name\". Switch to it?';
  }

  @override
  String get switchAction => 'Switch';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String unreadCountPill(int count) {
    return '$count unread';
  }

  @override
  String get markAllRead => 'Mark all read';

  @override
  String get noNotificationsTitle => 'No notifications';

  @override
  String get noNotificationsSubtitle =>
      'Task assignments, reminders, blockers, and site updates will appear here.';

  @override
  String get notifTypeUpdate => 'Update';

  @override
  String get notifTypeAssigned => 'Assigned';

  @override
  String get notifTypeReminder => 'Reminder';

  @override
  String get notifTypeBlocker => 'Blocked';

  @override
  String get notifTypeCompleted => 'Completed';

  @override
  String get notifTypeNewTask => 'New Task';

  @override
  String get notifTypeMaterial => 'Materials';

  @override
  String get notifTypeProject => 'Project';

  @override
  String get notifTypePhoto => 'Site Photo';

  @override
  String get notifTypeReport => 'Report';

  @override
  String fromSender(String name) {
    return 'From $name';
  }

  @override
  String get justNow => 'Just now';

  @override
  String minutesAgo(int minutes) {
    return '${minutes}m ago';
  }

  @override
  String hoursAgo(int hours) {
    return '${hours}h ago';
  }

  @override
  String moreAssignedTasks(int count) {
    return '+$count more tasks';
  }

  @override
  String get statusPending => 'Not Started';

  @override
  String get statusInProgress => 'In Progress';

  @override
  String get statusCompleted => 'Done';

  @override
  String get statusBlocked => 'Blocked';

  @override
  String get priorityHigh => 'High';

  @override
  String get priorityMedium => 'Normal';

  @override
  String get priorityLow => 'Low';

  @override
  String get stageBefore => 'Before';

  @override
  String get stageDuring => 'During';

  @override
  String get stageAfter => 'After';

  @override
  String get stageBlocker => 'Blocker';

  @override
  String get roleSuperAdmin => 'Super Admin';

  @override
  String get roleAdmin => 'Admin';

  @override
  String get roleSiteManager => 'Site Supervisor';

  @override
  String get roleViewer => 'Viewer';

  @override
  String get saveBtn => 'Save';

  @override
  String get closeBtn => 'Close';

  @override
  String get doneBtn => 'Done';

  @override
  String get undoBtn => 'Undo';

  @override
  String get clearBtn => 'Clear';

  @override
  String get addBtn => 'Add';

  @override
  String get editBtn => 'Edit';

  @override
  String get renameBtn => 'Rename';

  @override
  String get shareBtn => 'Share';

  @override
  String get moreActionsLabel => 'More options';

  @override
  String get confirmBtn => 'Confirm';

  @override
  String get skipBtn => 'Skip';

  @override
  String get continueBtn => 'Continue';

  @override
  String get understoodBtn => 'OK';

  @override
  String get optionalLabel => 'Optional';

  @override
  String get readAloudTooltip => 'Read aloud';

  @override
  String get stopReadingTooltip => 'Stop reading';

  @override
  String get markDefectTitle => 'Mark Defect';

  @override
  String get markDefectInstruction =>
      'Draw around any crack, leak, or issue on the photo.';

  @override
  String get applyMarkupBtn => 'Apply Markup';

  @override
  String applyMarkupCountBtn(int count) {
    return 'Apply ($count)';
  }

  @override
  String get addPhotoBtn => 'Add Photo';

  @override
  String get addPhotosBtn => 'Add Photos';

  @override
  String get takePhotoCamera => 'Take Photo';

  @override
  String get chooseFromGallery => 'Choose from Gallery';

  @override
  String get photoSourceLabel => 'Photo Source';

  @override
  String get workStageLabel => 'Work Stage';

  @override
  String get markDefectBtn => 'Mark Defect';

  @override
  String get defectMarkedBadge => 'Defect marked';

  @override
  String get recordVoiceNoteBtn => 'Add Voice Note (max 10s)';

  @override
  String recordingSecondsLeft(int seconds) {
    return 'Recording... ${seconds}s left';
  }

  @override
  String get stopRecordingBtn => 'Stop';

  @override
  String get voiceNoteAttached => 'Voice note attached';

  @override
  String get rerecordBtn => 'Re-record';

  @override
  String get captionLabel => 'Caption (optional)';

  @override
  String get captionHint => 'Describe what is shown in the photo...';

  @override
  String get uploadPhotoBtn => 'Upload Photo';

  @override
  String uploadPhotosCountBtn(int count) {
    return 'Upload ($count)';
  }

  @override
  String get uploadingLabel => 'Uploading...';

  @override
  String get photoUploadedSuccess => 'Photo uploaded.';

  @override
  String get photoQueuedOffline => 'Saved offline. Will upload when connected.';

  @override
  String get dailyLimitReachedTitle => 'Daily Photo Limit Reached';

  @override
  String dailyLimitReachedMsg(int limit) {
    return 'Today\'s limit of $limit photos for this site has been reached. Ask an admin to increase the limit or try again tomorrow.';
  }

  @override
  String photosLimitCountToday(int count, int limit) {
    return '$count/$limit today';
  }

  @override
  String photosCountToday(int count) {
    return '$count today';
  }

  @override
  String get noPhotosYet => 'No photos added yet.';

  @override
  String noPhotosForStage(String stage) {
    return 'No $stage photos yet.';
  }

  @override
  String get galleryEmpty => 'No project photos added yet.';

  @override
  String get preparingShare => 'Preparing photos to share...';

  @override
  String shareFailed(String error) {
    return 'Could not share photos: $error';
  }

  @override
  String photoCountLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String byUploader(String name) {
    return 'By $name';
  }

  @override
  String get playVoiceNote => 'Play voice note';

  @override
  String get stopVoiceNote => 'Stop voice note';

  @override
  String get micPermissionDenied =>
      'Microphone permission is needed to record a voice note.';

  @override
  String get attachmentsTitle => 'Files';

  @override
  String get noAttachments => 'No files attached';

  @override
  String get addFileBtn => 'Add File';

  @override
  String get renameFileTitle => 'Rename File';

  @override
  String get fileNameLabel => 'File Name';

  @override
  String get deleteFileTitle => 'Delete File';

  @override
  String deleteFileConfirm(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get couldNotOpenFile => 'Could not open this file on your device.';

  @override
  String uploadFailedFile(String name) {
    return 'Could not upload $name';
  }

  @override
  String get uploadChoicePhoto => 'Photo (Camera or Gallery)';

  @override
  String get uploadChoiceFile => 'Document / PDF / Drawing';

  @override
  String waitingOnTask(String title) {
    return 'Waiting on: $title';
  }

  @override
  String get dependencyNoticeTitle => 'Earlier Task Not Done';

  @override
  String dependencyNoticeBody(String title) {
    return '\"$title\" is not finished yet. Start this task anyway?';
  }

  @override
  String get startAnywayBtn => 'Start Anyway';

  @override
  String get assignTeamTitle => 'Assign Team';

  @override
  String get selectMembersSubtitle => 'Choose one or more team members';

  @override
  String get searchMembersHint => 'Search by name or role';

  @override
  String teamMembersCount(int count) {
    return '$count members';
  }

  @override
  String get selectAllBtn => 'Select all';

  @override
  String get deselectAllBtn => 'Clear selection';

  @override
  String get assignOptionalLabel => 'Assign team (optional)';

  @override
  String get tapToSelectMembers => 'Tap to choose people';

  @override
  String get addMoreBtn => 'Add more';

  @override
  String get noMembersMatch => 'No matching team members.';

  @override
  String get taskDetailsTitle => 'Task Details';

  @override
  String get newTaskTitle => 'New Task';

  @override
  String get editTaskTitle => 'Edit Task';

  @override
  String get taskTitleRequired => 'Enter a task title.';

  @override
  String get workLocationLabel => 'Work Location';

  @override
  String get flatOrAreaLabel => 'Flat';

  @override
  String get commonAreaLabel => 'Common Area';

  @override
  String get projectWideLabel => 'Whole Project';

  @override
  String get commonAreaNameLabel => 'Area Name';

  @override
  String get commonAreaNameHint => 'E.g. Lobby, Roof, Staircase';

  @override
  String get phaseLabel => 'Work Phase';

  @override
  String get noPhase => 'None';

  @override
  String get dueDateLabel => 'Due Date';

  @override
  String get noDueDate => 'No due date';

  @override
  String get priorityLabel => 'Priority';

  @override
  String get checklistStepsLabel => 'Checklist Steps';

  @override
  String get addStepHint => 'Add a step...';

  @override
  String get addStepBtn => 'Add Step';

  @override
  String get suggestStepsBtn => 'Suggest Steps';

  @override
  String stepsProgressLabel(int done, int total) {
    return '$done/$total steps';
  }

  @override
  String get createTaskBtn => 'Create Task';

  @override
  String get updateTaskBtn => 'Save Changes';

  @override
  String deleteTaskConfirmMsg(String title) {
    return 'Permanently delete \"$title\"?';
  }

  @override
  String get taskCreatedSuccess => 'Task created.';

  @override
  String get taskUpdatedSuccess => 'Task updated.';

  @override
  String get taskDeletedSuccess => 'Task deleted.';

  @override
  String get statusLabel => 'Status';

  @override
  String get siteNotesTitle => 'Site Notes';

  @override
  String get addNoteBtn => 'Add Note';

  @override
  String get noteHint => 'Write an observation or instruction...';

  @override
  String get markNeedsFollowUp => 'Needs follow-up';

  @override
  String get needsFollowUpBadge => 'Follow-up';

  @override
  String get resolveNoteBtn => 'Resolve';

  @override
  String get resolveNoteTitle => 'Resolve Note';

  @override
  String get resolutionHint => 'What was done to resolve this?';

  @override
  String get resolvedLabel => 'Resolved';

  @override
  String get noSiteNotesYet => 'No site notes yet.';

  @override
  String get sendReminderBtn => 'Remind Team';

  @override
  String get assignedToLabel => 'Assigned to';

  @override
  String get unassignedLabel => 'Unassigned';

  @override
  String get managePhasesMenu => 'Manage Phases';

  @override
  String get suggestWorkPlanMenu => 'Suggest Work Plan';

  @override
  String get sendRemindersMenu => 'Send Reminders';

  @override
  String get switchToBoardMenu => 'Board View';

  @override
  String get switchToChecklistMenu => 'Checklist View';

  @override
  String get copyToFlatsMenu => 'Copy to Other Flats';

  @override
  String get searchTasksHint => 'Search tasks, flats, or team';

  @override
  String get addTaskBtn => 'Add Task';

  @override
  String filterAllCount(int count) {
    return 'All ($count)';
  }

  @override
  String get filterAll => 'All';

  @override
  String get filterPending => 'Open';

  @override
  String get filterFollowUp => 'Follow-up';

  @override
  String get phasesTitle => 'Work Phases';

  @override
  String get addPhaseBtn => 'Add Phase';

  @override
  String get phaseNameLabel => 'Phase Name';

  @override
  String get phaseNameHint => 'E.g. Foundation, Brickwork, Plastering';

  @override
  String get phaseColorLabel => 'Color';

  @override
  String get loadDefaultPhases => 'Load Standard Phases';

  @override
  String get noPhasesYet => 'No work phases yet.';

  @override
  String deletePhaseConfirm(String name) {
    return 'Delete phase \"$name\"?';
  }

  @override
  String flatProgressSummary(int done, int total) {
    return '$done of $total done';
  }

  @override
  String get commonAreaGroupTitle => 'Common Areas';

  @override
  String get flatsGroupTitle => 'Flats';

  @override
  String get generalTasksTitle => 'Project Tasks';

  @override
  String get copyTasksToFlatsTitle => 'Copy Tasks to Other Flats';

  @override
  String get copyTasksToFlatsSubtitle =>
      'Select the flats that should receive these tasks:';

  @override
  String copyToCountFlatsBtn(int count) {
    return 'Copy to $count Flats';
  }

  @override
  String tasksCopiedCount(int count) {
    return 'Tasks copied to $count flats.';
  }

  @override
  String get myTasksTitle => 'My Tasks';

  @override
  String get noAssignedTasksTitle => 'No tasks assigned to you';

  @override
  String get noAssignedTasksSubtitle =>
      'When someone assigns a task to you, it will appear here.';

  @override
  String get noTasksInFilterTitle => 'No tasks in this tab';

  @override
  String openTasksTab(int count) {
    return 'Open ($count)';
  }

  @override
  String doneTasksTab(int count) {
    return 'Done ($count)';
  }

  @override
  String get dueTodayBadge => 'Due today';

  @override
  String get overdueBadge => 'Overdue';

  @override
  String dueOnDate(String date) {
    return 'Due $date';
  }

  @override
  String get scheduleTitle => 'Schedule';

  @override
  String get completedTodayLabel => 'Done on this day';

  @override
  String tasksForSelectedDay(String date) {
    return 'Tasks for $date';
  }

  @override
  String get noTasksScheduledDay => 'No tasks scheduled for this day.';

  @override
  String get overdueTasksHeader => 'Overdue';

  @override
  String dueOnSelectedDayHeader(String date) {
    return 'Due on $date';
  }

  @override
  String get shareToTaskTitle => 'Save File to Task';

  @override
  String get shareToTaskSubtitle =>
      'Choose which task should receive these files.';

  @override
  String filesReadyToAttach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files ready to attach',
      one: '1 file ready to attach',
    );
    return '$_temp0';
  }

  @override
  String get selectProjectLabel => 'Project';

  @override
  String get selectTaskLabel => 'Task';

  @override
  String get attachFilesBtn => 'Attach to Task';

  @override
  String get filesAttachedSuccess => 'Files attached to task.';

  @override
  String get noProjectsAvailable => 'No active projects available.';

  @override
  String get noTasksInProject => 'No tasks found in this project.';

  @override
  String get noMatchingTasks => 'No tasks match your filters.';

  @override
  String get siteCrewTitle => 'Today\'s Crew';

  @override
  String get addContractorBtn => 'Add Contractor';

  @override
  String get manageContractorsTitle => 'Contractors';

  @override
  String get contractorNameLabel => 'Contractor Name';

  @override
  String get contractorNameHint => 'E.g. Ramesh Tiwari';

  @override
  String get workNotesOptionalHint => 'Work done today (optional)';

  @override
  String get tradeHelpers => 'Helpers';

  @override
  String get tradeMasons => 'Masons';

  @override
  String get tradeEarthwork => 'Earthwork';

  @override
  String get tradeCentering => 'Centering';

  @override
  String totalCrewCount(int count) {
    return '$count workers';
  }

  @override
  String get saveAttendanceBtn => 'Save Today\'s Attendance';

  @override
  String get attendanceSavedSuccess => 'Attendance saved.';

  @override
  String get attendanceDraftNotice => 'Draft auto-saved locally';

  @override
  String get crewSummaryBtn => 'Crew Summary';

  @override
  String get exportExcelBtn => 'Export Excel';

  @override
  String deleteContractorConfirm(String name) {
    return 'Remove \"$name\" from the contractor list?';
  }

  @override
  String get noContractorsYet => 'No contractors added yet.';

  @override
  String get rollupPeriodToday => 'Today';

  @override
  String get rollupPeriodWeek => 'This Week';

  @override
  String get rollupPeriodMonth => 'This Month';

  @override
  String get contractorSummaryTitle => 'Crew Summary Across Sites';

  @override
  String totalWorkerDays(int count) {
    return '$count worker-days';
  }

  @override
  String get stockTab => 'Stock';

  @override
  String get ordersTab => 'Orders';

  @override
  String get vendorsBillsTab => 'Vendors & Bills';

  @override
  String get vendorsTab => 'Vendors';

  @override
  String get searchMaterialsHint => 'Search materials...';

  @override
  String get usedMaterialBtn => 'Used';

  @override
  String get orderMaterialBtn => 'Order';

  @override
  String get addMaterialBtn => 'Add Material';

  @override
  String get adjustStockBtn => 'Update Stock';

  @override
  String get transferStockBtn => 'Transfer to Another Site';

  @override
  String get receiveDeliveryBtn => 'Receive Delivery';

  @override
  String get requestMaterialBtn => 'Request Material';

  @override
  String get quickSelectMaterial => 'Quick Pick Common Item';

  @override
  String get otherMaterialOption => 'Other Material';

  @override
  String get itemNameLabel => 'Material Name';

  @override
  String get itemNameHint => 'E.g. Ultratech Cement';

  @override
  String get categoryLabel => 'Category';

  @override
  String get unitLabel => 'Unit';

  @override
  String get quantityLabel => 'Quantity';

  @override
  String get currentStockLabel => 'Current Stock';

  @override
  String get lowStockAlertLevel => 'Low Stock Alert Level';

  @override
  String inStockHint(String qty, String unit) {
    return 'In stock at site: $qty $unit';
  }

  @override
  String get outOfStockStatus => 'Out of stock';

  @override
  String get lowStockStatus => 'Low stock';

  @override
  String get healthyStockStatus => 'In stock';

  @override
  String get destinationSiteLabel => 'Destination Site';

  @override
  String get vehicleNoLabel => 'Vehicle Number (optional)';

  @override
  String get driverNameLabel => 'Driver Name (optional)';

  @override
  String get dispatchTransferBtn => 'Send Transfer';

  @override
  String get confirmReceivedBtn => 'Confirm Received';

  @override
  String get qtyReceivedLabel => 'Quantity Received';

  @override
  String get qtyDamagedLabel => 'Damaged Quantity';

  @override
  String get invoiceNumberLabel => 'Bill / Invoice Number (optional)';

  @override
  String get billPhotoLabel => 'Bill Photo (optional)';

  @override
  String get deliveryPhotoLabel => 'Delivery Photo (optional)';

  @override
  String get deliveryRecordedSuccess => 'Delivery saved and stock updated.';

  @override
  String get stockUpdatedSuccess => 'Stock updated.';

  @override
  String get transferDispatchedSuccess => 'Transfer sent to destination site.';

  @override
  String get transferConfirmedSuccess => 'Transfer received into stock.';

  @override
  String get requestSubmittedSuccess => 'Material request submitted.';

  @override
  String get approveAndPoBtn => 'Approve';

  @override
  String get rejectBtn => 'Reject';

  @override
  String get markOrderedBtn => 'Mark Ordered';

  @override
  String get sharePoBtn => 'Share Order';

  @override
  String get disputeBtn => 'Dispute';

  @override
  String get markPaidBtn => 'Mark Paid';

  @override
  String get checkBillBtn => 'Check Bill';

  @override
  String get noStockYet => 'No materials tracked on this site yet.';

  @override
  String get noOrdersYet => 'No material orders or transfers yet.';

  @override
  String get noVendorsYet => 'No vendors added yet.';

  @override
  String get addVendorBtn => 'Add Vendor';

  @override
  String get editVendorTitle => 'Edit Vendor';

  @override
  String get vendorNameLabel => 'Vendor Name';

  @override
  String get contactPersonLabel => 'Contact Person (optional)';

  @override
  String get addressLabel => 'Address (optional)';

  @override
  String get gstinLabel => 'GST Number (optional)';

  @override
  String get callBtn => 'Call';

  @override
  String get whatsappBtn => 'WhatsApp';

  @override
  String get paidStatus => 'Paid';

  @override
  String get disputedStatus => 'Disputed';

  @override
  String get pendingStatus => 'Pending';

  @override
  String get approvedStatus => 'Approved';

  @override
  String get orderedStatus => 'Ordered';

  @override
  String get deliveredStatus => 'Delivered';

  @override
  String get rejectedStatus => 'Rejected';

  @override
  String get suggestWorkPlanTitle => 'Suggest Work Plan';

  @override
  String get workScopeLabel => 'Apply to';

  @override
  String get wholeProjectOption => 'Entire Project';

  @override
  String get specificFlatOption => 'One Flat / Area';

  @override
  String get buildingTypeHint =>
      'Describe building size and stage (e.g. G+3 residential brickwork)';

  @override
  String get generatePlanBtn => 'Suggest Plan';

  @override
  String applySelectedTasksBtn(int count) {
    return 'Add $count Tasks';
  }

  @override
  String suggestedTasksCount(int count) {
    return '$count suggested tasks';
  }

  @override
  String get assistantTitle => 'Site Assistant';

  @override
  String get chatTab => 'Chat';

  @override
  String get teamActivityTab => 'Team Activity';

  @override
  String get typeOrSpeakHint => 'Ask a question or type a site update...';

  @override
  String get holdToSpeakHint => 'Tap or hold mic to speak';

  @override
  String get listeningNow => 'Listening...';

  @override
  String get tapToStopRecording => 'Recording — tap again to send';

  @override
  String get emptyAssistantTitle => 'Record a site update in your own words';

  @override
  String get emptyAssistantSubtitle =>
      'Speak or type in English, Hindi, or Bengali to log crew count, material requests, or task updates.';

  @override
  String get examplePromptCrew => '5 masons and 10 helpers worked today';

  @override
  String get examplePromptMaterial => 'Order 50 bags of cement for Flat 201';

  @override
  String get examplePromptTask => 'Plastering completed in Flat 104';

  @override
  String get confirmSaveBtn => 'Confirm & Save';

  @override
  String get adjustActionBtn => 'Edit First';

  @override
  String get savedActionBadge => 'Saved';

  @override
  String get cancelledActionBadge => 'Cancelled';

  @override
  String get pendingApprovalBadge => 'Needs confirmation';

  @override
  String get supervisionEmpty => 'No assistant updates from team members yet.';

  @override
  String get sendTaskRemindersTitle => 'Send Task Reminders';

  @override
  String get customMessageOptional => 'Message (optional)';

  @override
  String get customMessageHint => 'Write a short reminder note...';

  @override
  String sendReminderSelectedBtn(int count) {
    return 'Send ($count)';
  }

  @override
  String get remindAllMatchingBtn => 'Remind All';

  @override
  String get noPendingReminders => 'No open or overdue tasks need reminders.';

  @override
  String get reminderSentSuccess => 'Reminder sent.';

  @override
  String get overviewTitle => 'Overview';

  @override
  String get weeklyReportBtn => 'Weekly Report';

  @override
  String get approvalsTitle => 'Needs Your Approval';

  @override
  String get noApprovalsTitle => 'Nothing waiting for approval';

  @override
  String get projectHealthTitle => 'Site Progress';

  @override
  String get upcomingMilestonesTitle => 'Upcoming Phases';

  @override
  String get dailySummaryBannerTitle => 'Daily Site Summary';

  @override
  String get recentActivityTitle => 'Recent Activity';

  @override
  String get transferInsteadBtn => 'Transfer Instead';

  @override
  String get resolveOnSiteBtn => 'Open Task';

  @override
  String get rejectReasonLabel => 'Reason';

  @override
  String get rejectReasonHint => 'Why is this being rejected or disputed?';

  @override
  String get teamTab => 'Team & Access';

  @override
  String get catalogTab => 'Materials Catalog';

  @override
  String get ordersReportsTab => 'Orders & Reports';

  @override
  String get addMemberBtn => 'Add Member';

  @override
  String get changeRoleBtn => 'Change Role';

  @override
  String get assignProjectsBtn => 'Project Access';

  @override
  String get removeMemberBtn => 'Remove';

  @override
  String removeMemberConfirm(String name) {
    return 'Remove \"$name\" from the team?';
  }

  @override
  String get addMaterialCatalogBtn => 'Add Catalog Item';

  @override
  String get editMaterialCatalogTitle => 'Edit Catalog Item';

  @override
  String get standardRateLabel => 'Standard Rate (INR)';

  @override
  String get activeItemLabel => 'Active in catalog';

  @override
  String get seedStandardCatalogBtn => 'Add Standard Materials';

  @override
  String get seedStandardVendorsBtn => 'Add Sample Vendors';

  @override
  String get executiveReportBtn => 'Download Portfolio Report';

  @override
  String sitesCountLabel(int count) {
    return '$count active sites';
  }

  @override
  String workersTodayLabel(int count) {
    return '$count workers today';
  }

  @override
  String pendingOrdersLabel(int count) {
    return '$count waiting approval';
  }

  @override
  String get syncRetryingMsg => 'Retrying pending updates...';

  @override
  String syncRetryCount(int count) {
    return 'Retry ($count)';
  }

  @override
  String syncQueuedCount(int count) {
    return '$count waiting';
  }

  @override
  String get syncDoneLabel => 'Synced';

  @override
  String get updateStatusBtn => 'Update Status';

  @override
  String get updateOrderStatusTitle => 'Update Order Status';

  @override
  String get orderStatusLockedBanner =>
      'Delivered with invoice. Status is locked and cannot be changed.';

  @override
  String get invoiceUploadedLabel => 'Invoice Uploaded';

  @override
  String get invoiceMissingLabel => 'Upload Invoice';

  @override
  String get uploadInvoiceToLockHint =>
      'Upload the supplier bill or invoice to finalize delivery and lock order status.';

  @override
  String get invoiceRequiredToLockNote => 'Opens delivery & invoice upload';

  @override
  String get viewInvoiceBtn => 'View Invoice';

  @override
  String orderStatusUpdatedMsg(String status) {
    return 'Order status updated to $status';
  }

  @override
  String get noMatchingOrders => 'No orders match this status.';

  @override
  String get orderStatusStepHint => 'Tap the next stage or pick a status below';

  @override
  String get sendNotificationBtn => 'Send Notification';

  @override
  String get allAssigneesOption => 'All Assignees';

  @override
  String get noPhoneSavedMsg => 'No phone number saved for this person.';

  @override
  String get notifyAndMessageTitle => 'Notify or Message Assignee';

  @override
  String get taskTitleLabel => 'Task';

  @override
  String reminderSentSummary(int users, int tasks) {
    String _temp0 = intl.Intl.pluralLogic(
      users,
      locale: localeName,
      other: 'people',
      one: 'person',
    );
    String _temp1 = intl.Intl.pluralLogic(
      tasks,
      locale: localeName,
      other: 'tasks',
      one: 'task',
    );
    return 'Sent reminder to $users $_temp0 covering $tasks $_temp1.';
  }

  @override
  String reminderInboxOnlyNote(int count) {
    return '$count without push device — saved to their in-app inbox.';
  }

  @override
  String get appUpdatesTitle => 'App Updates';

  @override
  String get appUpdatesDesc =>
      'Install new UI and feature updates directly without manual installers.';

  @override
  String currentVersionLabel(String version) {
    return 'Installed version: v$version';
  }

  @override
  String get checkForUpdatesBtn => 'Check for Updates';

  @override
  String get checkingForUpdatesLabel => 'Checking for updates...';

  @override
  String appUpToDateLabel(String version) {
    return 'You are on the latest version (v$version).';
  }

  @override
  String updateAvailableTitle(String version) {
    return 'Update available: v$version';
  }

  @override
  String get updateNowBtn => 'Update';

  @override
  String downloadingUpdateLabel(int percent) {
    return 'Downloading update... $percent%';
  }

  @override
  String get verifyingUpdateLabel => 'Verifying installer...';

  @override
  String get installingUpdateLabel => 'Installing update and restarting...';

  @override
  String updateCheckFailedLabel(String error) {
    return 'Update failed: $error';
  }

  @override
  String get authMethodEmail => 'Email & Password';

  @override
  String get authMethodMobileOtp => 'Mobile & OTP';

  @override
  String get browserOtpWaitingTitle =>
      'Complete OTP verification in your browser';

  @override
  String browserOtpWaitingSubtitle(String phone) {
    return 'We opened a verification page for +91 $phone. Enter the 6-digit SMS code there to continue.';
  }

  @override
  String get openBrowserAgain => 'Open Browser Again';

  @override
  String get desktopOtpHint =>
      'Opens a secure browser tab to verify your mobile number with an SMS code.';

  @override
  String get selectTasksBtn => 'Select';

  @override
  String selectedTasksCount(int count) {
    return '$count selected';
  }

  @override
  String deleteSelectedTasksBtn(int count) {
    return 'Delete ($count)';
  }

  @override
  String deleteSelectedTasksTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tasks',
      one: 'Task',
    );
    return 'Delete $count $_temp0?';
  }

  @override
  String deleteSelectedTasksConfirmMsg(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'tasks',
      one: 'task',
    );
    return 'Permanently delete $count selected $_temp0? This cannot be undone.';
  }

  @override
  String tasksDeletedSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'tasks',
      one: 'task',
    );
    return '$count $_temp0 deleted.';
  }

  @override
  String andMoreTasksCount(int count) {
    return '...and $count more';
  }
}
