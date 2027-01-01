/// Arabic UI text for Sabtawya.
///
/// A plain Dart class instead of generated ARB localisations: the app ships in
/// Arabic only, and this keeps every label in one reviewable place.
///
/// Terminology: a *servant* is خادم, a *child* is مخدوم (boy = ولد, girl = بنت).
class AppStrings {
  const AppStrings._();

  // ---------------------------------------------------------------- general
  static const appTitle = 'خدمة 3:6 ابتدائي السبت';
  static const appSubtitle = 'خدمتك كلها في مكان واحد';
  static const churchName =
      'كنيسة السيدة العذراء مريم و القديس اثناسيوس الرسولي بمدينة نصر';
  static const save = 'حفظ';
  static const rename = 'تغيير الاسم';
  static const cancel = 'إلغاء';
  static const delete = 'حذف';
  static const edit = 'تعديل';
  static const search = 'بحث';
  static const enableNotifications = 'فعّل الإشعارات';
  static const enableNotificationsBody =
      'عشان يوصلك الإشعار على الموبايل حتى والتطبيق مقفول.';
  static const notificationsOn = 'الإشعارات شغّالة على الجهاز ده';
  static const notificationsDenied =
      'الإشعارات مقفولة. افتحها من إعدادات الموبايل أو المتصفح للموقع ده.';
  static const notificationsPillOn = 'شغّالة';
  static const notificationsPillOff = 'مقفولة';
  static const notificationsPillNone = 'مش متاحة';
  static const notificationsHowTo = 'دوس عشان تعرف تفتحها إزاي';
  static const notificationsTapToEnable = 'دوس عشان تفعّلها';
  static const notificationsBlockedTitle = 'افتح الإشعارات في 3 خطوات';
  static const notificationsNoneTitle = 'الإشعارات مش متاحة هنا';
  static const notificationsNoneBody =
      'المتصفح ده مش بيوصّل إشعارات. ضيف التطبيق للشاشة الرئيسية وافتحه من '
      'الأيقونة.';
  static const notificationsStepsIos = [
    'افتح إعدادات الآيفون ودوس «الإشعارات»',
    'اختار «سبتاوية»',
    'فعّل «السماح بالإشعارات» وارجع افتح التطبيق',
  ];
  static const notificationsStepsInstalled = [
    'دوس مطوّل على أيقونة التطبيق واختار «معلومات التطبيق»',
    'دوس «الإشعارات»',
    'فعّلها وارجع افتح التطبيق',
  ];
  static const notificationsStepsBrowser = [
    'دوس على العلامة اللي جنب عنوان الموقع فوق',
    'افتح «الأذونات» أو «إعدادات الموقع» واختار «الإشعارات»',
    'اختار «سماح» وافتح الموقع من تاني',
  ];
  static const notificationsDiagnostics = 'تشخيص الإشعارات';
  static const notificationsDiagnosticsHelp =
      'مفتوحة ومش بتوصل؟ افتحها وابعتلنا النص';
  static const installTitle = 'ضيف التطبيق للشاشة الرئيسية';
  static const installSteps =
      'من سفاري دوس على زر المشاركة ⬆️ تحت، واختار «إضافة إلى الشاشة الرئيسية» '
      'وبعدين «إضافة». افتح الأيقونة الجديدة وسجّل الدخول، عشان توصلك الإشعارات.';
  static const noResults = 'مفيش نتايج';
  static const yearEndTitle = 'قفل السنة';
  static const retry = 'إعادة المحاولة';
  static const confirm = 'تأكيد';
  static const close = 'إغلاق';
  static const loading = 'بيتحمّل…';
  static const noData = 'مفيش بيانات';
  static const all = 'الكل';
  static const filterButton = 'فلتر';
  static const filterShowOnly = 'اعرض مين؟';
  static const filterGender = 'أولاد ولا بنات؟';
  static const filterBadge = 'كسبوا وسام';
  static const filterStatus = 'حالة المخدوم';
  static const filterActive = 'النشطين';
  static String filterRemove(String label) => 'شيل فلتر $label';
  static String filterShowing(int shown, int total) => 'ظاهر $shown من $total';
  static const quickAbsent = 'محتاج افتقاد';
  static const quickBirthdayMonth = 'عيد ميلاده الشهر ده';
  static const quickMissingInfo = 'بيانات ناقصة';
  static const badgeFilterLoadFailed =
      'مقدرناش نحمّل الأوسمة دلوقتي. جرّب تاني.';
  static const active = 'نشط';
  static const inactive = 'غير نشط';
  static const optional = 'اختياري';
  static const deacon = 'شماس';
  static const yes = 'نعم';
  static const no = 'لا';
  static const total = 'الإجمالي';
  static const points = 'طايو';
  static const notes = 'ملاحظات';
  static const saved = 'اتحفظ بنجاح';
  static String saveFailedFor(List<String> classes) =>
      'ما اتحفظش: ${classes.join('، ')}. الباقي اتحفظ، اضغط حفظ تاني.';
  static const somethingWentWrong = 'حصلت مشكلة، جرّب تاني';
  static const noPermission = 'مالكش صلاحية تعمل ده';
  static const refresh = 'تحديث';
  static const unknown = 'غير معروف';

  // ------------------------------------------------------------------- auth
  static const login = 'تسجيل الدخول';
  static const logout = 'تسجيل الخروج';
  static const email = 'البريد الإلكتروني';
  static const password = 'كلمة المرور';
  static const forgotPassword = 'نسيت كلمة المرور؟';
  static const resetPassword = 'استعادة كلمة المرور';
  static const resetPasswordHint =
      'اكتب بريدك الإلكتروني وهنبعتلك رابط استعادة كلمة المرور.';
  static const resetLinkSent =
      'لو البريد ده مسجّل عندنا، هيوصله رابط الاستعادة';
  static const sendResetLink = 'إرسال الرابط';
  static const setNewPassword = 'تعيين كلمة مرور جديدة';
  static const newPassword = 'كلمة المرور الجديدة';
  static const confirmNewPassword = 'تأكيد كلمة المرور الجديدة';
  static const passwordChanged = 'اتغيّرت كلمة المرور';
  static const backToLogin = 'العودة لتسجيل الدخول';
  static const signUp = 'إنشاء حساب جديد';
  static const signUpHint =
      'اعمل حسابك واستنى أمين الخدمة يفعّله علشان تظهرلك فصولك.';
  static const noAccountYet = 'معندكش حساب؟ اعمل حساب جديد';
  static const fullName = 'الاسم بالكامل';
  static const fullNameRequired = 'الاسم مطلوب';
  static const nameArabicOnly = 'اكتب الاسم بالعربي';
  static const nameThreeParts =
      'اكتب الاسم ثلاثي على الأقل: الاسم واسم الأب واسم الجد';
  static const birthDateRequired = 'تاريخ الميلاد مطلوب';
  static const servantMobileRequired = 'رقم الموبايل مطلوب';
  static const confirmPassword = 'تأكيد كلمة المرور';
  static const passwordsDoNotMatch = 'كلمتا المرور مش متطابقتين';
  static const passwordTooShort = 'كلمة المرور لازم تكون 8 حروف على الأقل';
  static const confirmEmailTitle = 'تأكيد البريد الإلكتروني';
  static const confirmEmailBody =
      'بعتنالك رسالة تأكيد على بريدك الإلكتروني. افتح الرابط وبعدين سجّل دخولك.';
  static const emailAlreadyUsed = 'البريد ده مستخدم قبل كده';
  static const emailDisposable =
      'ما ينفعش التسجيل ببريد مؤقت. استخدم بريدك الشخصي اللي بتستعمله على طول.';
  static String emailTypo(String? suggestion) => suggestion == null
      ? 'شكل البريد مكتوب غلط. راجعه وبعدين سجّل.'
      : 'تقصد $suggestion ؟ صحّح البريد وبعدين سجّل.';
  static String emailDomainNoMail(String domain) =>
      'النطاق $domain مابيستقبلش رسائل. اتأكد إن البريد مكتوب صح.';
  static const emailRejected =
      'ما ينفعش التسجيل بالبريد ده. استخدم بريدك الشخصي الصح.';
  static const invalidEmail = 'البريد الإلكتروني مش صح';
  static const nameAlreadyUsed =
      'الاسم ده متسجّل قبل كده. لو عندك حساب سجّل دخولك، أو اكتب اسمك كامل بشكل مختلف.';
  static const emailRequired = 'البريد الإلكتروني مطلوب';
  static const emailInvalid = 'صيغة البريد الإلكتروني مش صح';
  static const passwordRequired = 'كلمة المرور مطلوبة';
  static const invalidCredentials = 'البريد الإلكتروني أو كلمة المرور مش صح';
  static const accountInactiveTitle = 'الحساب لسه متفعّلش';
  static const accountInactiveBody =
      'حسابك اتعمل بس لسه مستني أمين الخدمة يفعّله. كلّمه علشان يفعّله.';
  static const accountNotFoundTitle = 'البريد ده مش متسجّل';
  static const accountNotFoundBody =
      'البريد ده مش متسجّل عندنا. كلّم أمين الخدمة يبعتلك دعوة.';
  static const accountRejectedTitle = 'الطلب اترفض';
  static const accountRejectedBody =
      'طلب التسجيل بتاعك اترفض. كلّم أمين الخدمة تعرف التفاصيل.';
  static const signUpSuccess = 'حسابك اتعمل — مستني موافقة أمين الخدمة';
  static const logoutAndRetry = 'الخروج والمحاولة بحساب آخر';
  static const confirmLogout = 'عايز تسجّل خروج؟';
  static String confirmLogoutPending(int n) =>
      'عندك $n تغيير لسه ما اتبعتش. هيفضل محفوظ على الموبايل ده وهيتبعت لما '
      'تسجّل دخولك تاني. عايز تسجّل خروج؟';

  // -------------------------------------------------------------- setup gate
  static const setupMissingTitle = 'إعداد غير مكتمل';
  static const setupMissingBody =
      'لم يتم تهيئة بيانات الاتصال بقاعدة البيانات. برجاء تشغيل التطبيق مع تمرير '
      'SUPABASE_URL و SUPABASE_ANON_KEY.';

  // -------------------------------------------------------------- navigation
  static const dashboard = 'الرئيسية';
  static const myClasses = 'فصلي';
  static const classesNav = 'الفصول';
  static const childrenNav = 'المخدومين';
  static const attendanceNav = 'الحضور';
  static const more = 'المزيد';
  static const settings = 'الإعدادات';

  // --------------------------------------------------------------- dashboard
  static const welcome = 'مرحباً';
  static const totalClasses = 'الفصول';
  static const totalServants = 'الخدام';
  static const totalChildren = 'المخدومين';
  static const totalPoints = 'إجمالي الطايوهات';
  static const nextAttendance = 'موعد الحضور القادم';
  static const lastAttendance = 'آخر سبت للحضور';
  static String classRecordedOn(String day) => 'اتسجّل حضور $day';
  static String classNotRecordedOn(String day) => 'لسه ما اتسجّلش حضور $day';
  static String classWeekAttendance(String day) => 'اتسجّل حضور سبت $day';
  static String presentOutOf(int present, int total) =>
      'حضر $present من $total';
  static const recordNow = 'سجّل الحضور';
  static const classNeedsServant = 'محتاج خادم';
  static const allChildren = 'كل المخدومين';
  static const allChildrenHint = 'كل الفصول، بالفلاتر والبحث';

  /// Children absent two Saturdays or more in a row. Not «محتاجين افتقاد»:
  /// that name belongs to the follow-up list on the home, a different rule.
  static String needFollowUpCount(int n) => '$n غابوا سبتين أو أكتر';
  static const notRecordedShort = 'ما اتسجلش';
  static String recordSaturday(String day) => 'سجّل حضور $day';
  static String absentCount(int n) => '$n غايب';
  static const allGood = '✓ تمام';
  static const aboutClass = 'أخبار الفصل';
  static const classHealthHow = 'الفصل ماشي إزاي؟';
  static const addNewChild = 'ضيف مخدوم جديد للفصل';
  static const classAttendanceHistory = 'حضور الفصل كل سبت';
  // The class page's short action labels, under round icons.
  static const quickHistory = 'حضور كل سبت';
  static const quickMessage = 'رسالة للأهالي';
  static const quickContacts = 'أرقام الأهالي';
  static const quickAddChild = 'مخدوم جديد';
  static const showDetails = 'التفاصيل';
  static const hideDetails = 'إخفاء التفاصيل';

  /// "3 مخدومين" for 3 to 10, "15 مخدوم" otherwise, as said in Egyptian.
  static String _count(int n, String few, String many) =>
      '$n ${n >= 3 && n <= 10 ? few : many}';
  static String childrenInClass(int n) => _count(n, 'مخدومين', 'مخدوم');
  static String servantsInClass(int n) => n == 1
      ? 'خادم واحد'
      : n == 2
          ? 'خادمين'
          : _count(n, 'خدام', 'خادم');
  static String boysCountText(int n) => _count(n, 'ولاد', 'ولد');
  static String girlsCountText(int n) => _count(n, 'بنات', 'بنت');
  static String classChildrenCount(int n) => 'المخدومين · $n';
  static const healthShort = 'صحة الفصل';
  static String healthChipTooltip(int score) =>
      'صحة الفصل $score من 100: من حضور الأطفال وتسجيل الحضور والتحضير والافتقاد';
  static const noAttendanceYet = 'لسه ما اتسجّلش حضور';
  static const noBirthdaysToday = 'مفيش أعياد ميلاد النهارده';
  static const showUpcoming = 'السبوت القادمة';
  static const averageAttendance = 'متوسط الحضور';
  static const activityLogTitle = 'سجل التعديلات';
  static const logClear = 'مسح التصفية';
  static const logByServant = 'مين عدّل؟';
  static const logAnyServant = 'كل الخدام';
  static const logSearchServant = 'ابحث باسم الخادم';
  static const logByChild = 'يخص مين؟';
  static const logAnyChild = 'كل المخدومين';
  static const logSearchChild = 'ابحث باسم المخدوم';
  static const logByEntity = 'إيه اللي اتعدّل؟';
  static const logEntityAll = 'كل التعديلات';
  static const logEntityAttendance = 'الحضور';
  static const logEntityChildren = 'بيانات المخدومين';
  static const logEntityAssignments = 'تعيين الخدام';
  static const logEntityAccounts = 'الحسابات';
  static const logByPeriod = 'إمتى؟';
  static const logPeriodAll = 'كل الأوقات';
  static const logPeriodToday = 'اليوم';
  static const logPeriodWeek = 'آخر 7 أيام';
  static const logPeriodMonth = 'آخر 30 يوم';
  static const logEmpty = 'مفيش تعديلات لسه';
  static const logEmptyFiltered = 'مفيش تعديلات بالتصفية دي';
  static const logLoadMore = 'عرض المزيد';
  static const loadFailed = 'ما قدرناش نحمّل';
  static const missingInfoTitle = 'بيانات ناقصة';
  static const missingAny = 'أي بيان ناقص';
  static const missingNone = 'مفيش بيانات ناقصة';
  static const missingNoneAny = 'كل المخدومين بياناتهم كاملة.';
  static String missingNoneField(String field) => 'كل المخدومين عندهم $field.';
  static const missingProgressAll = 'اكتمال بيانات المخدومين';
  static String missingProgressField(String field) => 'اكتمال: $field';
  static String missingCount(int n) => n == 0
      ? 'كله كامل'
      : n == 1
          ? 'مخدوم واحد ناقص'
          : '$n مخدوم ناقص';
  static String missingDoneOf(int done, int total) => 'اكتمل $done من $total';
  static const missingAskFamily = 'اطلب البيانات من الأسرة على واتساب';
  static String askedAlready(int days) => days <= 0
      ? 'اتطلب النهارده'
      : days == 1
          ? 'اتطلب امبارح'
          : days == 2
              ? 'اتطلب من يومين'
              : 'اتطلب من $days أيام';
  static const askAgainQuestion = 'تبعت للأسرة تاني؟';
  static const askAgain = 'ابعت تاني';
  static String missingOnChild(String fields) => 'ناقص: $fields';
  static const missingEditChild = 'كمّل البيانات';
  static const noClassesAssigned = 'لسه ما اتعيّنش ليك أي فصل';
  static const noClassesAssignedBody = 'كلّم أمين الخدمة يعيّنك على فصل.';

  // ----------------------------------------------------------------- classes
  static const classesTitle = 'الفصول';
  static const classLabel = 'الفصل';
  static const className = 'اسم الفصل';
  static const classDescription = 'الوصف';
  static const addClass = 'إضافة فصل';
  static const editClass = 'تعديل الفصل';
  static const archiveClass = 'أرشفة الفصل';
  static const restoreClass = 'إعادة تنشيط الفصل';
  static const deleteClass = 'حذف الفصل';
  static const confirmDeleteClass =
      'الفصل وكل جلسات الحضور بتاعته هيتمسحوا نهائي. تكمّل؟';
  static const classDeleted = 'اتحذف الفصل';
  static const classHasChildren =
      'ما ينفعش تحذف فصل فيه مخدومين. انقلهم لفصل تاني الأول أو استخدم الأرشفة.';
  static const classNameRequired = 'اسم الفصل مطلوب';
  static const patronSaint = 'شفيع الفصل';
  static const patronName = 'اسم الشفيع';
  static const patronPhoto = 'صورة الشفيع';
  static const noPatron = 'لسه ما اتحدّدش شفيع';
  static const childrenCount = 'عدد المخدومين';
  static const assignedServants = 'خدام الفصل';
  static const servantIsMe = 'أنت';
  static const servantInactive = 'غير مفعّل';
  static const selectClass = 'اختر الفصل';
  static const noClasses = 'مفيش فصول';
  static const confirmArchiveClass =
      'الفصل هيتخفي من القوائم النشطة وبياناته كلها هتفضل محفوظة. تكمّل؟';

  // ---------------------------------------------------------------- servants
  static const servantsTitle = 'الخدام';
  static const addServant = 'إضافة خادم';
  static const servantName = 'اسم الخادم';
  static const servantData = 'بيانات الخادم';
  static const confessor = 'آب الاعتراف';
  static const occupation = 'الدراسة أو العمل';
  static const servantDataHint = 'البيانات دي بتظهر لأمين الخدمة بس.';
  static const mobile = 'رقم الموبايل';
  static const role = 'الصلاحية';
  static const roleAdmin = 'أمين الخدمة';
  static const roleServant = 'خادم';
  static const roleServantFemale = 'خادمة';
  static const roleGeneralServant = 'خادم عام';
  static const permissionViewAll = 'كل الفصول';
  static const permissionViewAllHint =
      'يشوف كل الفصول والمخدومين والحضور والتقارير';
  static const permissionAttendance = 'حضور كل الفصول';
  static const permissionAttendanceHint = 'يسجّل حضور أي فصل';
  static const permissionCompetitions = 'المسابقة';
  static const permissionCompetitionsHint = 'يضيف المسابقات ويسجّل درجاتها';
  static const permissionEvents = 'رحلات كل الفصول';
  static const permissionEventsHint = 'يسجّل حجز ودفع أي مخدوم';
  static const viewOnly = 'للعرض بس';
  static const permissionCreateEvent = 'إضافة رحلة أو نشاط';
  static const permissionCreateEventHint = 'يضيف رحلة أو نشاط جديد للخدمة';
  static const permissionTayioFairs = 'إضافة معرض الطايو';
  static const permissionTayioFairsHint = 'يضيف معرض طايو جديد ويعدّله ويقفله';
  static const permissionBirthdays = 'أعياد ميلاد كل الفصول';
  static const permissionBirthdaysHint =
      'يتابع أعياد ميلاد كل المخدومين ويسجّل مين استلم هديته';
  static const fairNeedsConnection = 'محتاج نت عشان تسجّل في المعرض';

  // ── معارض الطايو
  static const fairsTitle = 'معارض الطايو';
  static const sundaySchoolChampions = 'أبطال مدارس الأحد';
  static const classChampions = 'أبطال الفصل';
  static const rankingTab = 'الترتيب';
  static String classChampionsOf(String name) => 'أبطال فصل $name';
  static const fairNew = 'معرض جديد';
  static const fairEdit = 'تعديل المعرض';
  static const fairStatusOpen = 'مفتوح';
  static const fairStatusUpcoming = 'قريب';
  static const fairStatusFinished = 'خلص';
  static const fairOpenPill = 'المعرض مفتوح';
  static String fairDaysLeft(int n) => n <= 0
      ? 'النهارده'
      : n == 1
          ? 'بكرة'
          : n == 2
              ? 'باقي يومين'
              : 'باقي $n ${n <= 10 ? 'أيام' : 'يوم'}';
  static const fairOpenToday = 'مفتوح النهارده بس';
  static String fairHeldOn(String days) => 'كان $days';
  static const fairDay = 'يوم المعرض (سبت)';
  static const fairNoSaturdayLeft = 'مفيش سبت باقي في السنة دي';
  static String fairCame(int came, int total) => '✓ حضروا $came من $total';
  static const fairsEmpty = 'لسه مفيش معارض السنة دي';
  static const fairsEmptyHint =
      'المعرض بيتعمل يوم سبت، والمخدومين بيستخدموا فيه الطايو بتاعهم';
  static const fairName = 'اسم المعرض';
  static const fairPeriod = 'الطايو اللي يتحسب في المعرض';
  static const fairFrom = 'من يوم';
  static const fairTo = 'لحد يوم';
  static const fairNameRequired = 'اكتب اسم المعرض';
  static const fairRangeReversed = '«من» لازم تكون قبل «لحد»';
  static String fairRangeLine(String from, String to) =>
      'الطايو من $from ← $to';
  static const fairBoxAll = 'الكل';
  static const fairBoxCame = 'حضروا';
  static const fairBoxNotYet = 'لسه';
  static const fairBoxDidntCome = 'ما حضروش';
  static String fairCameOf(int came, int total) => '$came من $total';
  static String fairAvailable(int n) => '🪙 معاه $n';
  static const fairHas = 'معاه';
  static String fairEarnedShort(int n) => 'كسب $n';
  static const fairOver = 'المعرض خلص';
  static String fairOpensOn(String day) => 'التسجيل هيفتح يوم $day';
  static const fairChildPage = 'صفحة المخدوم';
  static String fairAlsoOn(String days) => 'واتعمل كمان يوم $days';
  static String fairSpent(int n) => '✓ استخدم $n';
  static const fairRecord = '🪙 استخدم';
  static const fairChildUses = 'استخدم هنا';
  static const fairDidntCome = 'ما حضرش';
  static const fairRecordSpend = '🪙 سجّل استخدام طايو';
  static const fairCloseNow = 'قفل المعرض دلوقتي';
  static const fairReopen = 'افتح المعرض تاني';
  static const fairCloseConfirm =
      'تقفل المعرض دلوقتي؟ التسجيل هيقف لحد ما تفتحه تاني.';
  static const fairSearch = 'دوّر باسم المخدوم';
  static const fairNoSpends = 'لسه ما حدّش استخدم طايو في المعرض ده';
  static const fairCancelSpend = 'تلغي الاستخدام ده؟ الطايو هيرجع للمخدوم.';
  static const fairEditSpend = 'تعديل';
  static const fairUndoSpend = 'إلغاء';
  static String fairEditSpendTitle(String name) => 'تعديل استخدام $name';
  static String fairEditWas(int n) => 'كان $n طايو';
  static String fairEditMax(int n) => 'أقصى حاجة $n';
  static String fairEdited(String name) =>
      name.isEmpty ? 'اتعدّل' : 'اتعدّل · $name';
  static const fairEditSaved = 'اتعدّل — الطايو اتحسب تاني';
  static const fairUndoSaved = 'اتلغى — الطايو رجع للمخدوم';
  static const fairUndoConfirm = 'إلغاء الاستخدام';
  static const fairBack = 'رجوع';
  static const fairPickChild = 'اختار المخدوم';
  static const fairChildNotHere = 'المخدوم ده مش في قايمة المعرض';
  static String fairCameOnlyCount(int n) => '✓ حضروا $n';
  static const fairAlreadyCame = '✓ حضر';
  static const fairAll = 'كله';
  static const fairClear = 'مسح';
  static String fairConfirm(int n) => 'تأكيد — اخصم $n طايو';
  static const fairConfirmEmpty = 'اكتب كام طايو الأول';
  static String fairLeft(int n) => 'هيفضل معاه $n';
  static String fairOnlyHas(int n) => 'معاه $n بس';
  static String fairDoneSpent(String name, int n) => '$name استخدم $n طايو';
  static String fairDoneLeft(int n) => 'معاه دلوقتي $n — بيترحّل للمعرض الجاي';
  static const fairRankKept = 'ترتيبه ومستواه ما اتغيروش';
  static const fairAnotherChild = 'مخدوم تاني';
  static String fairOpenChild(String name) => 'افتح صفحة $name';
  static const fairDoneClose = 'تمام';
  static const fairAmountLabel = 'كام طايو؟';
  static const fairAmountHint = 'اكتب الرقم هنا';
  static const homeFairRecord = 'سجّل استخدام ←';
  static String homeFairRecorded(int n) => 'اتسجّل $n';
  static const walletTitle = 'محفظة الطايو';
  static const walletEarned = 'كسبهم للمعرض';
  static const walletSpent = 'استخدمهم';
  static const walletAvailable = 'يقدر يستخدم دلوقتي';
  static String walletRecordIn(String fair) => 'سجّل استخدام في «$fair»';
  static const fairFormNote =
      'التسجيل بيفتح يوم السبت اللي اخترته بس. ولو احتجته سبت تاني، دوس «افتح المعرض تاني». '
      'وبيتحسب الطايو اللي كل مخدوم جمعه في الفترة دي بس، والفترات ما تدخلش في بعض. '
      'اللي بيفضل معاه بيترحّل للمعرض الجاي، وبيتصفّر في «قفل السنة».';
  static const permissionOpensViewAll = 'بتفتح «كل الفصول» معاها';
  static const permissionsGroupClasses = 'الفصول والمخدومين';
  static const permissionsGroupService = 'الخدمة';
  static const permissionsClear = 'شيل الكل';
  static const permissionsNotice = 'بعد الحفظ بيتبعت إشعار بكل صلاحية جديدة';
  static String permissionsCount(int on, int all) => 'مفعّل $on من $all';
  static String permissionsButton(int on) =>
      on == 0 ? 'إضافة صلاحيات' : 'صلاحيات إضافية · $on';
  static const pendingRequests = 'طلبات الانضمام';
  static const notificationsTitle = 'الإشعارات';
  static const noNotifications = 'مفيش إشعارات';
  static const markAllRead = 'تعليم الكل كمقروء';
  static const pendingRequestsBody =
      'طلبات محتاجة موافقتك قبل ما أصحابها يشوفوا أي بيانات.';
  static const noPendingRequests = 'مفيش طلبات انضمام';
  static const acceptRequest = 'قبول';
  static const rejectRequest = 'رفض';
  static const confirmRejectRequest = 'الطلب هيترفض وصاحبه مش هيقدر يدخل.';
  static const requestAccepted = 'الطلب اتقبل';
  static const requestRejected = 'الطلب اترفض';
  static const assignedClasses = 'الفصل المعين';
  static const activateServant = 'تنشيط';
  static const deactivateServant = 'إلغاء التنشيط';
  static const pendingInvites = 'دعوات في انتظار التسجيل';
  static const allServants = 'الكل';
  static const servantsShort = 'خدام';
  static const adminsShort = 'أمناء';
  static const moreActions = 'خيارات';
  static const inviteCreated =
      'الدعوة اتعملت. الخادم يسجّل بنفس البريد الإلكتروني وحسابه هيتفعّل لوحده.';
  static const inviteHint =
      'الحساب هيتفعّل والفصل هيتعيّن لوحدهم أول ما الخادم يسجّل بالبريد ده.';
  static const servantOneClass = 'الخادم يُعيَّن على فصل واحد فقط.';
  static const deleteInvite = 'حذف الدعوة';
  static const noServants = 'مفيش خدام';
  static const classesWithoutServant = 'فصول بلا خادم';
  static const servantsWithoutClass = 'خدام بلا فصل';
  static const servantsWithoutClassTitle = 'خدام لسه من غير فصل';
  static const classHasNoServant = 'مفيش خادم في الفصل ده لسه';
  static String servantsCountOf(int n) => n == 1 ? 'خادم واحد' : '$n خدام';
  static const allCollected = 'اتحصّل المبلغ كله';
  static const noServantsHint =
      'مفيش خدام في الفصل ده لسه. أمين الخدمة هو اللي بيعيّن الخدام.';
  static const classFollowUp = 'متابعة الفصل';
  static String pointsOf(int n) => '$n طايو';
  static const followBirthdays = 'أعياد الشهر';
  static const followMissing = 'بيانات ناقصة';
  static const followBirthdaysHint = 'عيد ميلادهم الشهر ده';
  static const followMissingHint = 'ناقصهم تاريخ الميلاد';
  static const championsTitle = 'أبطال الالتزام';
  static const tierCommitted = 'ملتزم';
  static const tierGold = 'ملتزم ذهبي';
  static String absentFor(int n) => 'غاب $n';
  static String unpaidCount(int n) => '$n لسه ما دفعوش';
  static String startedCount(int n) => '$n بدأ الدفع';
  static String stillOweCount(int n) => '$n لسه عليهم فلوس';
  static const everyonePaid = 'كله دفع ✓';
  static const yourClass = 'فصلك';
  static const homeRecordNow = 'سجّل الحضور';
  static const showClasses = 'عرض الفصول';
  static const hideClasses = 'إخفاء الفصول';
  static const birthdaysToday = 'أعياد ميلاد النهارده';
  static String birthdaysSummary(int kids, int servants) => [
        if (kids > 0) '$kids مخدوم',
        if (servants > 0) '$servants خادم',
      ].join(' • ');
  static const nextSaturdayCard = 'السبت الجاي';
  static const prepProgressTitle = 'تحضير الفصول';
  static const showLesson = 'عرض الدرس';
  static const hideLesson = 'إخفاء الدرس';
  static const prepNotYet = 'لسه';
  static String prepDoneOf(int n, int total) => '$n من $total';
  static const cameLastSaturday = 'حضر السبت اللي فات';
  static const neverCame = 'لسه ما حضرش';
  static const servantNameRequired = 'اسم الخادم مطلوب';

  // ------------------------------------------------------------- assignments
  static const assignmentsTitle = 'تعيين الخدام';
  static const assignServant = 'تعيين خادم';
  static const committedStreak = 'أبطال الالتزام';
  static const committedStreakHint =
      '4 سبوت ورا بعض = وسام «ملتزم»، و12 = «ملتزم ذهبي». شجّعهم!';
  static const committedTierNear = 'على الطريق';
  static const oneLeftForCommitted = 'باقي سبت على وسام «ملتزم»';
  static String leftForGold(int n) =>
      n == 1 ? 'باقي سبت على «ملتزم ذهبي»' : 'باقي $n على «ملتزم ذهبي»';
  static const noCommittedYet = 'لسه مفيش مخدومين ملتزمين';
  static const deleteVisit = 'تحذف الافتقاد ده؟';
  static const visitDeleted = 'اتحذف الافتقاد';
  static const myData = 'تعديل بياناتي';
  static const myDataHint =
      'عدّل بياناتك الشخصية: الاسم، الموبايل، تاريخ الميلاد، العنوان وغيرها.';
  static const deleteServant = 'حذف الخادم';
  static const confirmDeleteServant =
      'حساب الخادم ده هيتمسح نهائي مع تحضيراته وحضوره. مفيش رجوع.';
  static const removeServant = 'إزالة من الفصل';
  static const servantAssigned = 'الخادم اتعيّن';
  static const servantMoved = 'الخادم اتنقل للفصل الجديد';
  static const servantRemoved = 'الخادم اتشال';
  static const noServantToAssign = 'كل الخدام في الفصل ده بالفعل';
  static const currentClass = 'الفصل الحالي';

  // ---------------------------------------------------------------- children
  static const childrenTitle = 'المخدومين';
  static const addChild = 'إضافة مخدوم';
  // Under it on the servant home.
  static String homeAddChildTo(String className) =>
      'طفل جديد في $className؟ سجّله من هنا';
  static const homeAddChildHint = 'طفل جديد؟ سجّله في فصله من هنا';

  // «+ طفل جديد» on the attendance sheet.
  static const sheetNewChild = 'مخدوم جديد';
  static const motherMobileRequired = 'اكتب موبايل الأم';
  static const similarMarkPresent = 'علّمه حاضر';
  static String quickAdded(String name) =>
      '$name اتعلّم حضور. دوس «احفظ» عشان يتسجّل';
  static const editChild = 'تعديل بيانات المخدوم';
  static const childProfile = 'ملف المخدوم';
  static const childName = 'اسم المخدوم';
  static const childCode = 'كود المخدوم';
  static const childCodeHint = 'يُولَّد تلقائياً عند إضافة المخدوم';
  static const childCodePending = 'سيظهر بعد الحفظ';
  static const childMobile = 'موبايل المخدوم';
  static const gender = 'النوع';
  static const boy = 'ولد';
  static const girl = 'بنت';
  static const boys = 'أولاد';
  static const girls = 'بنات';
  static const boysServants = 'خدام ولاد';
  static const girlsServants = 'خدام بنات';
  static const birthDate = 'تاريخ الميلاد';
  static const age = 'السن';
  static const years = 'سنة';
  static String yearsCount(int n) => n >= 3 && n <= 10 ? '$n سنين' : '$n سنة';
  static const pickDateTitle = 'اختر التاريخ';
  static const pickDateChooseToday = 'اختار النهارده';
  static const pickDateTodayOutside = 'النهارده برّه الفترة المتاحة';
  static const pickBirthDate = 'اختر تاريخ الميلاد';
  static const birthYear = 'السنة';
  static const birthMonth = 'الشهر';
  static const birthDay = 'اليوم';
  static const birthPickYear = 'اختار سنة الميلاد';
  static const birthPickMonth = 'اختار الشهر';
  static const birthPickDay = 'اختار اليوم';
  static const birthDone = 'تمام';
  static const addPhoto = 'إضافة صورة';
  static const changePhoto = 'تغيير الصورة';
  static const takePhoto = 'التصوير بالكاميرا';
  static const fromGallery = 'اختيار من الصور';
  static const removePhoto = 'حذف الصورة';
  static const photoTooLarge = 'حجم الصورة كبير. الحد الأقصى 5 ميجابايت.';
  static const photoTypeNotSupported =
      'صيغة الصورة مش مدعومة. استخدم JPG أو PNG.';
  static const motherMobile = 'موبايل الأم';
  static const fatherMobile = 'موبايل الأب';
  static const confessionFather = 'أب الاعتراف';
  static const school = 'المدرسة';
  static const address = 'العنوان';
  static const personalInfo = 'البيانات الشخصية';
  static const parentsInfo = 'بيانات الوالدين';
  static const churchInfo = 'البيانات الكنسية';
  static const schoolInfo = 'المدرسة والعنوان';
  static const schoolOnly = 'المدرسة';
  static const homeInfo = 'السكن';
  static const extraInfo = 'بيانات إضافية (اختياري)';
  static const extraInfoHint = 'الوالدين، الكنيسة، المدرسة، السكن، ملاحظات';
  static const childNameRequired = 'اسم المخدوم مطلوب';
  static const mobileEgyptInvalid = 'رقم موبايل مصري: 11 رقم يبدأ بـ 01';
  static String similarChildHint(String name, String className) =>
      'في مخدوم شبهه: $name — $className';
  static const similarChildOpen = 'افتح';
  static const noChildren = 'مفيش مخدومين';
  static const noChildrenBody = 'ابدأ بإضافة مخدوم أو استيراد قائمة من Excel.';
  static const childSaved = 'اتحفظت بيانات المخدوم';
  static const moveChild = 'نقل المخدوم لفصل آخر';
  static const moveChildBody =
      'اختار الفصل الجديد. كل سجلات الحضور القديمة هتفضل محفوظة.';
  static const childMoved = 'المخدوم اتنقل';
  static const newClass = 'الفصل الجديد';
  static const deactivateChild = 'إلغاء تنشيط المخدوم';
  static const activateChild = 'تنشيط المخدوم';
  static const confirmDeactivateChild =
      'المخدوم هيتخفي من قوائم الحضور الجاية وكل سجلاته ودرجاته القديمة هتفضل محفوظة. '
      'تكمّل؟';
  static const childDeactivated = 'المخدوم اتوقّف';
  static const childActivated = 'المخدوم اتفعّل';
  static const inactiveChip = 'غير النشطين';
  static const createdAt = 'تاريخ الإضافة';
  static const updatedAt = 'آخر تحديث';
  static const visitsSection = 'تسجيل افتقاد';
  static const visitByPhone = 'تليفون';
  static const visitByWhatsApp = 'واتساب';
  static const visitAtHome = 'زيارة منزلية';
  static const visitWhen = 'إمتى اتعمل؟';
  static const yesterday = 'إمبارح';
  static const otherDate = 'تاريخ تاني';
  static const visitNotesOptional = 'ملاحظات (اختياري)';
  static const visitNotesHint = 'مثلاً: ردّت والدته وقالت إنه تعبان';
  static const recordVisit = 'سجّل الافتقاد';
  static const pickVisitDate = 'اختر تاريخ الافتقاد';
  static const visitsSaved = 'اتحفظت بيانات الافتقاد';
  static const visitHistory = 'سجل الافتقادات';
  static const undo = 'تراجع';
  static const undoEditTitle = 'التراجع عن هذا التعديل';
  static const undoEditMessage =
      'البيانات هترجع زي ما كانت قبل التعديل ده. ومش هينفع لو اتغيّرت بعده.';
  static const undoDone = 'اتراجع';
  static const healthNotesTitle = 'ملاحظات صحية وخاصة';
  static const healthNotesHint =
      'حساسية، حالة صحية، ظروف أسرية... (يراها خدام الفصل والأمين فقط)';
  static const healthNotesEmpty = 'مفيش ملاحظات';
  static const healthNotesSaved = 'اتحفظت الملاحظات';
  static const healthNotesPrivate = 'خاصة: لا يراها غير خدام الفصل والأمين';
  static const noVisitHistory = 'لسه مفيش سجل افتقادات';
  static const childBirthdaysTitle = 'أعياد ميلاد المخدومين';
  static const servantBirthdays = 'أعياد ميلاد الخدام';
  static const childBirthdaysShort = 'المخدومين';
  static const servantBirthdaysShort = 'الخدام';
  static const dayOfMonth = 'اليوم';
  static const pickMonths = 'اختر الشهور';
  static const thisMonth = 'هذا الشهر';
  static const pickMonthToExport = 'اختر الشهر للتصدير';
  static const pickMonth = 'اختر الشهر';
  static const wholeYear = 'السنة كلها';
  static const allClasses = 'كل الفصول';
  static const pickClasses = 'اختر فصلاً أو أكثر';
  static const absenceFollowUp = 'افتقاد الغايبين';
  static const decliningAttendance = 'حضور في تراجع';
  static const decliningEmpty = 'مفيش مخدومين حضورهم في تراجع';
  static const decliningEmptyBody =
      'هنا بتظهر الحالات اللي حضورها قلّ بوضوح في آخر 4 سبوت عن الـ 4 اللي قبلهم';
  static String decliningLine(int recent, int previous) =>
      'كان $previous٪ وبقى $recent٪';
  static const searchEverything = 'ابحث عن مخدوم أو فصل أو صفحة';
  static const searchHint = 'اكتب حرفين على الأقل';
  static const searchPages = 'صفحات';
  static const searchQuickPages = 'صفحات سريعة';
  static String searchNothing(String query) => 'مفيش نتايج لـ «$query»';
  static const searchNothingHint =
      'جرّب اسم مخدوم أو فصل، أو اسم صفحة زي «أعياد الميلاد» أو «الرحلات»';
  static String searchShowAll(int n) => 'عرض الكل ($n)';
  static const recentChildren = 'آخر مخدومين فتحتهم';
  static const recentChildrenClear = 'مسح';
  static const activityReport = 'الممارسات الروحية';
  static const activityByClass = 'الحضور حسب الممارسة الروحية';
  static const saturdaysHeld = 'السبوت حتى الآن';
  static const weeklyAttendance = 'الحضور كل سبت';
  static String attendedOf(int came, int of) => '$came من $of مخدوم';
  static String onlyRecordedClasses(int recorded, int of) =>
      'في الفصول اللي سجّلت: $recorded من $of';
  static String notRecordedClasses(List<String> names) =>
      '${names.length == 1 ? 'فصل لم يسجّل' : names.length == 2 ? 'فصلين لم يسجّلوا' : '${names.length} فصول لم يسجّلوا'} الحضور: ${names.join('، ')}';
  static String saturdayDetail(String date, int came, int of, int pct) =>
      'سبت $date: حضر $came من $of ($pct%)';
  static String attendedOn(String date) => 'حضروا سبت $date';

  /// Percentage points from the Saturday before, with both numbers.
  static String pointsChange(int diff, int from, int to) => diff == 0
      ? 'زي السبت اللي قبله ($to%)'
      : diff > 0
          ? 'أعلى $diff بالمئة من السبت اللي قبله (من $from% لـ $to%)'
          : 'أقل ${-diff} بالمئة من السبت اللي قبله (من $from% لـ $to%)';
  static String saturdaysMissed(List<String> dates) => dates.length == 1
      ? 'سبت ${dates.single} ما اتسجلش'
      : 'سبوت ${dates.join('، ')} ما اتسجلتش';
  static String weekNotRecorded(String date) => 'سبت $date: ما اتسجلش';
  static String weekBreak(String date) => 'سبت $date: إجازة، مفيش درس';
  static const todayNoneYet = 'النهارده: لسه محدش سجّل';
  static String todayProgress(int done, int all) =>
      'النهارده: سجّل $done من $all فصول';
  static const stillRecording = 'لسه بيسجّلوا:';
  static const notRecordedLabel = 'ما سجّلوش الحضور:';
  static const tapClassToRecord = 'دوس على الفصل عشان تسجّل حضوره';
  static String ownClassNotRecorded(String date) =>
      'فصلك لسه ما سجّلش حضور سبت $date';
  static const ownClassNotRecordedToday = 'فصلك لسه ما سجّلش حضور النهارده';
  static String serviceWide(int pct) => 'الخدمة كلها $pct%';
  static const todayBar = 'النهارده';
  static const breakShort = 'إجازة';
  static const legendHigh = '60% وأكثر';
  static const legendMid = '40–59%';
  static const legendLow = 'أقل من 40%';
  static const goalLine = 'الهدف 60%';
  static const followUpHow = 'كيف تم افتقاد';
  static const followUpNoteGeneric = 'افتقاد بعد غياب ورا بعض';
  static const logCall = 'سجّل افتقاد';
  static const firstVisitNote = 'افتقاد بعد أول مرة حضور';
  static const absenceAlertSettings = 'تنبيهات الغياب';
  static const absenceAlertNotLoaded = 'ما اتحمّلتش. دوس وجرّب تاني';
  static String absenceAlertSummary(List<int> levels) =>
      levels.length == 1 && levels.first == 1
          ? 'بعد سبت غياب واحد'
          : 'بعد ${levels.join(' و')} سبوت متتالية';
  static const followUpPhone = 'مكالمة تليفون';
  static const followUpWhatsApp = 'رسالة واتساب';
  static const followUpHome = 'زيارة منزلية';
  static String followUpNote(int n) => 'افتقاد بعد غياب $n سبوت ورا بعض';
  static const lastPresent = 'آخر حضور';
  static const followedUpOn = 'تم الافتقاد';
  static const notFollowedUp = 'لسه ما اتفتقدش';
  static const markFollowedUp = 'تم الافتقاد';
  static const noAbsences = 'مفيش غياب متكرر';
  static const noAbsencesBody =
      'كل المخدومين حضروا الفترة اللي فاتت. ربنا يبارك';
  static String updateAvailable(String v) => 'فيه إصدار جديد ($v)';
  static const updateNow = 'حدّث دلوقتي';
  static String visitBy(String name) => 'بواسطة $name';
  static const changeHistory = 'سجل التغييرات';
  static String showAllCount(int n) => 'عرض الكل ($n)';
  static const changeAdded = 'إضافة المخدوم';
  static const changeEdited = 'تعديل بيانات المخدوم';
  static const changeAttendance = 'تسجيل الحضور';
  static const updateRequiredTitle = 'تحديث مطلوب';
  static String updateRequiredBody(String v) =>
      'لازم تحدّث التطبيق للإصدار $v علشان تكمل استخدامه.';
  static String updateDownloading(int p) => 'بيتحمّل التحديث… $p٪';
  static const updateInstalling = 'اضغط «تثبيت» في الشاشة اللي ظهرتلك';
  static const updateNeedsPermission =
      'اسمح للتطبيق بتثبيت التحديثات من الإعدادات، وبعدين جرّب تاني';
  static const updateBadFile = 'الملف ما اتحمّلش كامل. جرّب تاني';
  static const updateFailed = 'ما قدرناش نحدّث من جوه التطبيق';
  static const updateNotFinished =
      'التثبيت ما كملش. اضغط «حدّث دلوقتي» وجرّب تاني';
  static const updateOpenPage = 'صفحة التحميل';
  static const updateManual = 'مش بيكمل؟ حمّله من الصفحة';
  static const checkForUpdates = 'شوف التحديثات';
  static const checkingForUpdates = 'بندوّر على تحديثات…';
  static String upToDate(String v) => 'معاك آخر إصدار ($v)';
  static const updateCheckFailed =
      'ما قدرناش نشوف التحديثات. اتأكد من الإنترنت وجرّب تاني';
  static const updateReloadBody =
      'افتح الإصدار الجديد دلوقتي؟ كل اللي سجلته محفوظ.';
  static const updateReload = 'إعادة التحميل';
  static String classesCount(int n) => n <= 10 ? '$n فصول' : '$n فصل';
  static const done = 'تم';
  static String monthsCount(int n) => n <= 10 ? '$n شهور' : '$n شهر';
  static const birthdayPassed = 'عدّى السنة دي';
  static String giftReceived(bool girl) =>
      girl ? 'استلمت الهدية' : 'استلم الهدية';
  static String giftNotReceived(bool girl) =>
      girl ? 'لسه ما استلمتش الهدية' : 'لسه ما استلمش الهدية';
  static const giftMark = 'سجّل استلام الهدية';
  static const giftFilterNotYet = 'لسه';
  static const giftFilterReceived = 'استلموا الهدية';
  static const giftExportNotYet = 'لسه ما استلموش الهدية';
  static const giftNoneLeft = 'كلهم استلموا هداياهم 🎉';
  static const giftNoneReceived = 'لسه محدش استلم هديته';
  static String giftSaved(String name, bool girl) =>
      '$name: ${giftReceived(girl)}';
  static String giftUndoTitle(bool girl) => '${giftNotReceived(girl)}؟';
  static String giftUndoConfirm(bool girl) =>
      girl ? 'أيوه، ما استلمتش' : 'أيوه، ما استلمش';
  static String giftMarkedBy(String? name, String? day) => [
        'الهدية اتسجّلت',
        if (name != null) 'من $name',
        if (day != null) 'يوم $day',
      ].join(' ');
  static const birthdayTomorrow = 'بكرة';
  static const todayShort = 'اليوم';
  static String birthdayInDays(int days) =>
      days <= 10 ? 'بعد $days أيام' : 'بعد $days يوم';
  static String birthdaysCount(int n) => n == 1
      ? 'عيد ميلاد واحد'
      : n == 2
          ? 'عيدا ميلاد'
          : n <= 10
              ? '$n أعياد ميلاد'
              : '$n عيد ميلاد';
  static const personName = 'الاسم';
  static const turningAgeColumn = 'يكمل (سنة)';
  static const attendanceSummary = 'ملخص الحضور';
  static const searchChildHint = 'ابحث بالاسم أو الموبايل أو الكود';

  // ----------------------------------------------------------------- filters
  static const filters = 'تصفية';
  static const clearFilters = 'شيل الفلاتر';
  static const sortBy = 'ترتيب حسب';
  static const sortNameUp = 'الاسم: من أ إلى ي';
  static const sortNameDown = 'الاسم: من ي إلى أ';
  static const sortAgeUp = 'الأصغر سنًا الأول';
  static const sortAgeDown = 'الأكبر سنًا الأول';
  static const allMonths = 'كل الشهور';

  // A child's attendance log (profile), one month at a time.
  static const logPresent = 'حضر';
  static const logAbsent = 'غاب';
  static String logAttendedOf(int attended, int held) =>
      'حضر $attended من $held';
  static String logPoints(int points) => '$points طايو';
  static String logUnrecorded(int n) =>
      n == 1 ? 'سبت ما اتسجّلش' : '$n سبوت ما اتسجّلوش';
  static const logNoMatch = 'مفيش سبوت بالاختيار ده';
  static const logNoLesson = 'مفيش درس';
  static String logNoLessonCount(int n) =>
      n == 1 ? 'سبت بلا درس' : '$n سبوت بلا درس';
  static String logSaturdays(int n) => n == 1
      ? 'سبت واحد'
      : n == 2
          ? 'سبتان'
          : n <= 10
              ? '$n سبوت'
              : '$n سبت';
  static String logLastTime(String since) => 'آخر مرة $since';
  static const recordedOnly = 'تم تسجيلهم';
  static const showingOf = 'عرض';
  static const resultsCount = 'نتيجة';

  // -------------------------------------------------------------- attendance
  static const attendanceTitle = 'الحضور';
  static const sundaySchool = 'حضور مدارس الأحد';
  static const vespers = 'حضور عشية';
  static const mass = 'حضور قداس';
  static const confession = 'الاعتراف';
  static const sundaySchoolShort = 'مدارس الأحد';
  static const vespersShort = 'عشية';
  static const massShort = 'قداس';
  static const confessionShort = 'اعتراف';

  // A servant's افتقاد (their activity; the children's قداس is [mass]).
  static const servantVisit = 'الافتقاد';
  static const visitShort = 'افتقاد';
  static const attendanceDate = 'تاريخ الحضور';
  static const selectSaturday = 'اختر السبت';
  static const attendanceHistory = 'سجل الحضور';
  static const neverAttended = 'لم يحضر بعد';
  static const attendanceRate = 'نسبة الحضور';
  static const birthdaysTitle = 'أعياد الميلاد';
  static const birthdayExportList = 'قائمة الأسماء';
  static const birthdayExportShow = 'عرض الأسماء';
  static const birthdayExportSlides = 'عرض أعياد الميلاد';
  static String birthdaySlidesMonth(String month) => 'أعياد ميلاد $month';
  static const birthdaySlidesWish = 'كل سنة وإنتوا طيبين';
  static const birthdaySlidesCall = 'دلوقتي هننده أسماء فصل';
  static String birthdaySlidesWishTo({required bool girl}) =>
      girl ? 'كل سنة وإنتي طيبة' : 'كل سنة وإنت طيب';
  static const birthdaysEmpty = 'مفيش أعياد ميلاد الشهر ده';
  static const birthdaysEmptyBody =
      'اختار شهر تاني أو ضيف تاريخ الميلاد للمخدومين.';
  static const turningAge = 'يكمل';
  static const birthdayToday = 'عيد ميلاده النهارده';
  static const calendarTitle = 'التقويم';
  static const calendarNothing = 'مفيش حاجة في اليوم ده';
  static const calendarMonthBirthdays = 'عيد ميلاد';
  static const calendarMonthEvents = 'فعالية';
  static const calendarMonthEmpty = 'مفيش حاجة في الشهر ده';
  static const today = 'اليوم';
  static const previousMonth = 'الشهر السابق';
  static const nextMonth = 'الشهر التالي';
  static const sessionLocked = 'جلسة مغلقة';
  static const sessionLockedBody =
      'أمين الخدمة قفل الجلسة دي وما ينفعش تتعدّل.';
  static const markAllPresent = 'علّم الكل حضور';
  static const sheetActions = 'خيارات';
  static const clearAll = 'امسح كل العلامات';

  // The attendance roster: finding a child, compact rows, unsaved marks.
  static const attendanceSearchHint = 'ابحث باسم المخدوم';
  static const attendedChip = 'حضور';
  static const notAttendedChip = 'غياب';
  static const notMarkedYetChip = 'لسه';
  static const nobodyAttended = 'لسه مفيش حد حضر';
  static const everyoneAttended = 'كله حضر، مفيش حد غايب';
  static const nobodyAbsentYet = 'لسه مفيش غياب متسجّل';
  static const everyoneMarked = 'كله اتسجّل، مفيش حد ناقص';
  static const compactView = 'عرض مختصر';
  static const fullView = 'عرض كامل';
  static const markAllWhich = 'علّم الكل حضور في:';
  static const allActivities = 'كل الممارسات الروحية';
  static const markedAllPresent = 'اتعلّموا كلهم';
  static const markedAllCleared = 'اتمسحت العلامات';
  static String followedUpProgress(int done, int total) =>
      'تم افتقاد $done من $total غايبين';
  static String draftRestored(int n) => n == 1
      ? 'رجّعنا علامات مخدوم ما اتحفظتش'
      : 'رجّعنا علامات $n مخدوم ما اتحفظتش';
  static const ignoreDraft = 'تجاهل';
  static const attendanceNotSaved = 'علامات الحضور لسه ما اتحفظتش';
  static const needsAttention = 'محتاج متابعة';
  // The same three as the tiles on «متابعة المخدومين».
  static const attnAbsence = 'محتاجين افتقاد';
  static const attnDeclining = 'حضوره في تراجع';
  static const attnMissing = 'بيانات ناقصة';
  static const attnPreps = 'تحضيرات مستنية مراجعتك';
  static const attnInvites = 'طلبات انضمام';
  static const swipeAllPresent = 'حاضر في الكل';
  static const swipeClear = 'مسح العلامات';
  static const swipeSunday = 'حضور مدارس الأحد';
  static const swipeSundayOff = 'شيل العلامة';
  static const swipeTip = 'أسرع: اسحب الاسم شمال يتعلّم حضور مدارس الأحد';
  static const messageSentAgain = 'اتبعتت، ابعتها تاني';
  static const previousSaturday = 'السبت اللي قبله';
  static const nextSaturday = 'السبت اللي بعده';

  // ── the child's profile: status strip, tabs, follow-up
  static const profileInactive = 'المخدوم ده متوقف';
  static String profileAbsentRun(int n) => 'غايب آخر $n سبوت ورا بعض';
  static const profileNeverFollowedUp = 'محدش اتصل بيه ولا زاره لسه';
  static String profileLastFollowUp(int days) => 'آخر افتقاد من $days يوم';
  static const profileBirthdayToday = 'النهارده عيد ميلاده';
  static const profileTabOverview = 'نظرة عامة';
  static const profileTabAttendance = 'الحضور';
  static const profileTabData = 'البيانات';
  static const profileTabFollowUp = 'الافتقاد';
  static String attendedSaturdays(int came, int of) => 'حضر $came من $of سبت';
  static const profileMoreActions = 'خيارات أكتر';
  static const attendanceChip = 'حضور السنة';
  static const levelsTitle = 'المستويات';
  static String levelsHint(String practices) =>
      'مستوى المخدوم بيتحدد بعدد الطايوهات اللي جمعها السنة دي. بياخد '
      '$practices + 10 طايو على كل وسام يكسبه. كل ما الطايوهات تزيد، بيطلع '
      'لمستوى أعلى. والعدّاد بيبدأ من جديد مع كل سنة.';

  /// What each activity gives, from the year's settings.
  static String practicePoints({
    int sundaySchool = 5,
    int vespers = 5,
    int mass = 5,
    int confession = 5,
  }) =>
      sundaySchool == vespers && vespers == mass && mass == confession
          ? '$sundaySchool طايو على كل ممارسة روحية حضرها (مدارس الأحد، '
              'القداس، العشية، الاعتراف)'
          : 'مدارس الأحد $sundaySchool، القداس $mass، العشية $vespers، '
              'الاعتراف $confession طايو';
  static String levelFrom(int points) =>
      points == 0 ? 'من البداية' : 'من $points طايو';
  static const levelYouAreHere = 'مستواه دلوقتي';
  static const levelReached = 'عدّاه';
  static String levelPointsLeft(int n) => 'باقي $n طايو';
  static String servantsMarkedOf(int marked, int total) =>
      'اتسجّل $marked من $total خادم';
  static String prepsWaitingReview(int n) =>
      n == 1 ? 'تحضير مستني مراجعة' : '$n تحضيرات مستنية مراجعة';
  static const generalServantShort = 'خادم عام';
  static String trendUp(int points) => 'الحضور الشهر ده أحسن بـ $points%';
  static String trendDown(int points) => 'الحضور الشهر ده أقل بـ $points%';

  // Servant badges and the monthly report.
  static const servantBadgeFaithful = 'خادم أمين';
  static const servantBadgeGreatPrep = 'تحضير متميّز';
  static const servantBadgeMeeting = 'اجتماع ثابت';
  static const servantBadgeConfession = 'قلب نقي';
  static const servantBadgeVisit = 'خادم مفتقد';
  static const servantBadgeFaithfulRule = 'خدمة وتحضير متبعت 4 سبوت ورا بعض';
  static const servantBadgeGreatPrepRule = '5 تحضيرات اتقبلت';
  static const servantBadgeMeetingRule = 'اجتماع الخدام كل سبت في شهر كامل';
  static const servantBadgeConfessionRule = 'اعتراف كل شهر، 3 شهور ورا بعض';
  static const servantBadgeVisitRule = 'افتقاد كل شهر، 3 شهور ورا بعض';
  static const badgeEarnedShort = 'اتاخد ✓';
  static const monthReportTitle = 'تقرير الشهر';
  static const sendMonthReport = 'ابعت تقرير الشهر';

  // One servant's year: the admin's page of them and their own «خدمتي».
  static const thisYear = 'السنة دي';
  static String outOfSaturdays(int n) =>
      n >= 3 && n <= 10 ? 'من $n سبوت' : 'من $n سبت';
  static const everySaturday = 'كل سبت';
  static const markDone = 'تم';
  static const markNotDone = 'لأ';
  static String prepsCommentedCount(int n) => n == 1
      ? 'تحضير عليه تعليق'
      : n == 2
          ? 'تحضيرين عليهم تعليق'
          : '$n ${n <= 10 ? 'تحضيرات' : 'تحضير'} عليهم تعليق';
  static const openComment = 'افتح';
  static String missingPrepsHint(int n) => n == 1
      ? 'ناقصك تحضير واحد، دوس على السهم وارفعه'
      : n == 2
          ? 'ناقصك تحضيرين، دوس على السهم وارفعهم'
          : 'ناقصك $n ${n <= 10 ? 'تحضيرات' : 'تحضير'}، '
              'دوس على السهم وارفعهم';
  static const badgeTapHint = 'دوس على الوسام تعرف بيتاخد إزاي';
  static String reportHeader(String month, String name) =>
      'تقرير $month لـ $name:';
  static String reportPreps(int n) => 'تحضير $n';
  static const reportThanks = 'ربنا يبارك تعب محبتك 🙏';
  static const sendToServant = 'ابعته للخادم على واتساب';
  static const shareReport = 'مشاركة';

  static String profileBirthdayIn(int days) =>
      days == 1 ? 'عيد ميلاده بكرة' : 'عيد ميلاده بعد $days أيام';

  static const syncedAll = 'تمام، كل اللي سجّلته اتبعت ✓';

  // ── points and badges
  static const badgesTitle = 'الأوسمة';
  static const gamePointsLabel = 'طايوهات السنة دي';
  static const attendancePoints = 'طايو الحضور';
  static const badgePointsMissing =
      'طايوهات الأوسمة ما اتحمّلتش، فالمجاميع ناقصة. جرّب تاني.';
  static const pointsWord = 'طايو';
  static String toNextLevel(int n, String level) =>
      'باقي $n طايو وتبقى «$level»';
  static const topLevelReached = 'وصلت لأعلى مستوى';
  static String saturdaysInARow(int n) => switch (n) {
        1 => 'سبت واحد',
        2 => 'سبتين',
        > 10 => '$n سبت',
        _ => '$n سبوت',
      };
  static const inARow = 'ورا بعض';

  /// «الأول» for a boy, «الأولى» for a girl.
  static String rankInClass(int rank, {bool girl = false}) => switch (rank) {
        1 => girl ? 'الأولى' : 'الأول',
        2 => girl ? 'التانية' : 'التاني',
        3 => girl ? 'التالتة' : 'التالت',
        _ => 'رقم $rank',
      };
  static const inClassLink = 'في الفصل ›';
  static String badgesOf(int earned, int all) => '$earned من $all';
  static String earnedOnDay(String day) => 'اتاخد $day';
  static const notYet = 'لسه';
  static String progressOf(int done, int of) => '$done من $of';
  static const levelSeed = 'بذرة';
  static const levelSprout = 'نبتة';
  static const levelTree = 'شجرة';
  static const levelFruit = 'ثمرة';
  static const badgeStreak4 = 'ملتزم';
  static const badgeStreak4Rule =
      '4 سبوت ورا بعض أو أكتر. بيفضل معاه طول ما الحضور مكمّل.';
  static const badgeMassMonth = 'ليتورجي';
  static const badgeMassMonthRule =
      'حضر القداس كل أسبوع في شهر كامل (3 سبوت على الأقل).';
  static const badgeStarYear = 'نجم السنة';
  static const badgeStarYearRule =
      'الأول في فصله بس على مدار السنة كلها (بتتحدد لما السنة تخلص).';
  static const badgeStarSchool = 'نجم مدارس الأحد';
  static const badgeStarSchoolRule =
      'الأول في مدارس الأحد كلها (كل الفصول) على مدار السنة (بتتحدد لما السنة تخلص).';
  static const badgeVespersMonth = 'عشية';
  static const badgeVespersMonthRule =
      'حضر العشية كل أسبوع في شهر كامل (3 سبوت على الأقل).';
  static const badgeMassMonthPending =
      'الشهر لسه ما خلصش. الوسام بيتسجّل أول ما يخلص لو فضل حاضر كل سبت.';
  static const badgeFullDay = 'يوم كامل';
  static const badgeFullDayRule =
      'حضر مدارس الأحد والعشية والقداس في نفس السبت 5 مرات.';
  static const badgeConfession3 = 'قلب نقي';
  static const badgeConfession3Rule = 'اعترف كل شهر، 3 شهور ورا بعض.';
  static const badgeStarMonth = 'نجم الشهر';
  static const badgeStarMonthRule = 'الأول في الفصل في طايوهات شهر خلص.';
  static const badgeStreak16 = 'ملتزم ذهبي';
  static const badgeStreak16Rule =
      '12 سبت ورا بعض أو أكتر. بيفضل معاه طول ما الحضور مكمّل.';
  static String classRankingOf(String className) => 'ترتيب فصل $className';
  static const seeAll = 'عرض الكل';
  static String badgesCount(int n) => '$n أوسمة';
  static String rankingPointsNote(String practices) =>
      'الطايوهات من الحضور ($practices) + 10 لكل وسام، وبتظهر بنفس الشكل في '
      'التقارير والـ Excel.';
  static const noRankingYet = 'لسه مفيش طايوهات الشهر ده';
  static const newBadge = 'وسام جديد';
  static String newBadgesCount(int n) => '$n أوسمة جديدة';
  static String badgeWonBy(String child, String badge, {required bool girl}) =>
      girl
          ? '$child خدت وسام «$badge». برافو عليها!'
          : '$child خد وسام «$badge». برافو عليه!';
  static String badgeBonus(int n) => '+$n طايو مكافأة';
  static String congratsParents({required bool girl}) =>
      girl ? 'ابعت تهنئة لأهلها' : 'ابعت تهنئة لأهله';
  static String congratsMessage(String child, String badge,
          {required bool girl}) =>
      girl
          ? 'مبروك! $child خدت النهارده وسام «$badge» في خدمة السبت. ربنا يبارك فيها ويفرّحكم بيها 🌟'
          : 'مبروك! $child خد النهارده وسام «$badge» في خدمة السبت. ربنا يبارك فيه ويفرّحكم بيه 🌟';
  static String sendCongratsTo(String child) => 'تهنئة لأهل $child';
  static const badgeOk = 'تمام';

  // ── the welcome tour
  static const tourMenu = 'جولة في التطبيق';
  static const tourSkip = 'تخطي';
  static const tourNext = 'التالي';
  static const tourStart = 'يلا نبدأ';
  static const tourWelcomeTitle = 'أهلاً بيك في سبتاوية';
  static const tourWelcomeBody =
      'كل حاجة للخدمة في مكان واحد: الحضور، المخدومين، المتابعة والتحضير. خلّينا نوريك أهم حاجات في دقيقة.';
  static const tourAttendanceTitle = 'الحضور في ثواني';
  static const tourAttendanceBody =
      'دوس على الممارسة الروحية تحت اسم كل مخدوم، أو اسحب الاسم شمال يتعلّم حضور مدارس الأحد ويمين تشيلها. وفي الآخر دوس «احفظ». شغال من غير نت كمان.';
  static const tourAttendanceGeneralBody =
      'تقدر تسجّل الحضور لأي فصل: دوس على الممارسة الروحية تحت اسم المخدوم، أو اسحب الاسم شمال يتعلّم حضور مدارس الأحد. وفي الآخر دوس «احفظ».';
  static const tourFollowUpTitle = 'محدش يفوتك';
  static const tourFollowUpServantBody =
      'في صفحة فصلك هتلاقي «متابعة الفصل»: الغايبين والبيانات الناقصة وأعياد الميلاد، وعدد كل واحدة جنبها. اضغط على أي طفل تكلّم أهله أو تبعتلهم واتساب.';
  static const tourFollowUpGeneralBody =
      'افتح أي فصل هتلاقي «متابعة الفصل»: الغايبين والبيانات الناقصة، وعدد كل واحدة جنبها. اضغط على أي واحدة تفتحلك القايمة.';
  static const tourFollowUpAdminBody =
      '«محتاج متابعة» في الرئيسية: الغايبين، البيانات الناقصة، التحضيرات اللي مستنية مراجعة وطلبات الانضمام، كل واحدة بعددها.';
  static const tourPrepTitle = 'ارفع تحضيرك';
  static const tourPrepBody =
      'من «خدمتي» ارفع تحضير الدرس قبل السبت، وتحت كل درس هتلاقي وسائل إيضاح وأفكار من خدام تانيين.';
  static const tourMoreTitle = 'التقارير والتقويم';
  static const tourMoreBody =
      'في «المزيد»: معارض الطايو، أعياد الميلاد، الرحلات والتقويم. وفيه بحث يوصلك لأي حاجة بسرعة.';
  static const tourClassesTitle = 'الفصول ومخدومينها';
  static const tourClassesBody =
      'تاب الفصول فيه كل فصل وحالته، واضغط على الفصل تلاقي مخدومينه جوّاه. و«كل المخدومين» فوق بيجمعهم كلهم.';
  static const backToAttendance = 'ارجع احفظ';
  static const noSearchMatch = 'مفيش مخدوم بالبحث ده';
  static const backToTop = 'إلى أعلى';

  // A Saturday with no lesson, or a save with nobody ticked.
  static String breakDayBanner(String title) =>
      'السبت ده $title — مفيش درس ومش بيتسجّل حضور.';
  static const breakReasonTitle = 'السبب إيه؟';
  static const breakReasonFeast = 'عيد';
  static const breakReasonTrip = 'رحلة';
  static const breakReasonParty = 'حفلة';
  static const breakReasonFunDay = 'يوم ترفيهي';
  static const breakReasonOther = 'حاجة تانية';
  static const breakFeastHint = 'أنهي عيد؟';
  static const breakNeedReason = 'اختار السبب علشان تحفظ';
  static const breakNeedAnswers =
      'اختار إيه اللي يحصل للدرس وللحضور علشان تحفظ';
  static const breakReasonTextHint = 'اكتب السبب';
  static const breakHoliday = 'إجازة';
  static const breakActivity = 'رحلة أو نشاط';
  static const breakNone = 'يوم درس عادي';
  static const markNoLesson = 'السبت ده إجازة أو رحلة';
  static const breakSheetTitle = 'فيه درس السبت ده؟';
  static const breakNoneHint = 'السبت ده فيه درس زي العادة';
  static const breakActivityHint = 'رحلة، حفلة أو يوم نشاط';
  static const breakHolidayHint = 'عيد أو إجازة';
  static const breakWhatNext = 'إيه اللي يحصل للدرس؟';
  static const breakPostponeTitle = 'الدرس يتأجل أسبوع';
  static const breakPostponeHint = 'الدروس اللي بعده كلها تتأخر أسبوع.';
  static const breakCancelTitle = 'الدرس يتلغى';
  static const breakCancelHint = 'باقي الدروس في مواعيدها.';

  /// A holiday that does not postpone is simply a day without a lesson; a نشاط
  /// ترفيهي says whether its lesson was cancelled or moved.
  static String breakSummary(
    String reason, {
    required bool postponed,
    bool holiday = false,
  }) =>
      postponed
          ? '$reason — الدرس اتأجل للأسبوع اللي بعده'
          : holiday
              ? '$reason — مفيش درس'
              : '$reason — الدرس اتلغى';
  static const breakAttendanceQuestion = 'حضور الأطفال في اليوم ده؟';
  static const breakAttendanceTakenTitle = 'هيتسجّل ويتحسب';
  static const breakAttendanceTakenHint =
      'الحضور بيتحسب في المستوى والأوسمة زي أي سبت.';
  static const breakAttendanceNotTakenTitle = 'مش هيتسجّل';
  static const breakAttendanceNotTakenHint =
      'اليوم ده بيطلع من كل حسابات الأطفال.';
  static String activityCountedBanner(String title) =>
      '$title — مفيش درس، لكن الحضور بيتسجّل وبيتحسب.';
  static const activityDayTag = 'نشاط';
  static String activityServantsBanner(String title) =>
      '$title — حضور الخدام بيتسجّل وبيتحسب زي أي سبت، لكن مفيش تحضير.';
  static const changeSaturday = 'تعديل الإجازة أو النشاط';
  static const noLessonThisSaturday = 'لا درس هذا السبت';
  static const breakHasRecords =
      'اتسجّل حضور اليوم ده قبل كده: مش هيتحسب في أبطال الالتزام ولا الغياب.';
  static const change = 'تغيير';
  static const nobodyPresentTitle = 'ما علّمتش على أي مخدوم';
  static String nobodyPresentBody(int n) =>
      'لو حفظت دلوقتي، الـ $n مخدوم كلهم هيتسجّلوا غياب. لو مكانش فيه درس '
      'النهارده ماتحفظش.';
  static const saveAsAbsent = 'سجّلهم غياب';
  static const nobodyCame = 'محدش حضر السبت ده';
  static const nobodyCameTitle = 'محدش حضر السبت ده؟';
  static String nobodyCameBody(int n, {required bool admin}) =>
      'الـ $n مخدوم كلهم هيتسجّلوا غياب. لو مكانش فيه درس أصلًا، '
      '${admin ? 'اختار «$markNoLesson» من «$sheetActions».' : 'قول لأمين الخدمة يعلّمه إجازة.'}';

  // The save button says what it will write.
  static String saveCounts(int came, int absent) =>
      'احفظ: $came حضور، $absent غياب';
  static const saveRestAbsent = 'اللي من غير علامة هيتسجّل غياب';
  static String saveOnly(String classes) => '$classes بس، الباقي مش هيتسجّل';
  static const savedShort = 'اتحفظ';
  static String countsLine(int came, int absent) => '$came حضور، $absent غياب';
  static const markWhoCame = 'علّم على اللي حضر';
  static String classesWord(int n) => switch (n) {
        1 => 'فصل واحد',
        2 => 'فصلين',
        <= 10 => '$n فصول',
        _ => '$n فصل',
      };
  static String confirmSaveTitle(String classes) => 'نحفظ حضور $classes؟';
  static String confirmSaveBody(String day) =>
      '$day. اللي من غير علامة هيتسجّل غياب.';
  static const classesNotSaved = 'فصول لسه من غير علامات، مش هتتسجّل';
  static const saveNow = 'احفظ';
  static const attendanceSaved = 'اتسجّل الحضور';
  static const attendanceSavedOffline =
      'اتحفظ على الموبايل • هيتبعت لما النت يرجع';
  static const offlineMode = 'مفيش نت — اللي بتسجّله محفوظ على الموبايل';
  static String pendingSyncCount(int n) => '$n تغيير مستني يتبعت';
  static String failedSyncCount(int n) => '$n ما اتقبلش';
  static const syncingNow = 'بيتزامن...';
  static const lessonOfWeek = 'درس الأسبوع ده';
  static const lessonSchedule = 'برنامج الدروس';

  // صلوات (المزيد): the servants' prayers before and after the lesson.
  static const prayersTitle = 'صلوات';
  static const prayerCopied = 'الصلاة اتنسخت';
  static const prayersIntro =
      'صلّي قبل ما تبدأ خدمتك وبعد ما تخلصها. اقراها بهدوء، أو بصوت عالي مع الخدام.';
  static String prayerReadTime(int n) =>
      n == 1 ? 'قراءة دقيقة' : 'قراءة $n دقايق';
  static const textBigger = 'تكبير الخط';
  static const textSmaller = 'تصغير الخط';
  static const copy = 'نسخ';
  static const noLessonThisWeek = 'مفيش درس الأسبوع ده';
  static const jumpToUpcomingLesson = 'الأسبوع الجاي';
  static const lessonUpcoming = 'القادم';
  static const page = 'ص';
  static const pulpit = 'المنبر';
  static const hymns = 'الترانيم / الألحان';
  static const lessonForPrep = 'الدرس المطلوب تحضيره';
  static const editLesson = 'تعديل الدرس';
  static const lessonTitleLabel = 'عنوان الدرس';
  static const lessonPageLabel = 'الصفحة';
  static const syncTitle = 'المزامنة';
  static const syncNow = 'مزامنة الآن';
  static const syncPending = 'في الانتظار';
  static const syncFailed = 'السيرفر ما قبلهاش';
  static const syncNothing = 'كله اتبعت';
  static const syncRetry = 'إعادة المحاولة';
  static const syncDiscard = 'تجاهل';
  static const waitForSave = 'لحظة، الحضور بيتحفظ';
  static const syncUnreadable = 'حاجات محفوظة ما اتقرتش';
  static const syncUnreadableBody =
      'فيه حاجات اتسجلت من غير نت على الجهاز ده والملف بتاعها مش بيفتح. '
      'راجع آخر حضور ومدفوعات سجلتهم. هنجرّب نقراها تاني لما تقفل البرنامج وتفتحه.';
  static const needsConnection = 'الإجراء ده محتاج نت';
  static const noSessionsTitle = 'مفيش جلسات حضور';
  static const noSessionsBody =
      'لسه ما اتعملتش جلسات للفصل ده. راجع سنة الحضور من إعدادات أمين الخدمة.';
  static const recordedCount = 'تم تسجيلهم';
  static const presentOf = 'حضر';
  static String showMoreCount(int n) => 'عرض المزيد ($n)';
  static const upcomingSaturdays = 'باقي السنة';
  static const searchServantHint = 'ابحث باسم الخادم';
  static const servantDirectory = 'دليل الخدام';
  static const noServantMobile = 'مفيش رقم';
  static const callerIdTitle = 'اسم المتصل';
  static const callerIdSwitch = 'إظهار اسم المتصل من المخدومين';
  static const callerIdHelp = 'يظهر اسمه وفصله وهو بيتصل. دوس تعرف أكتر';
  static const callerIdAndroidOnly = 'في تطبيق الأندرويد بس';
  static const callerIdBody =
      'لما حد من أهالي مخدومينك يتصل بيك، يظهر اسمه وفصله حتى لو رقمه مش '
      'محفوظ عندك. الأرقام بتتحفظ على موبايلك بس وتتمسح لما تقفل الخاصية '
      'أو تسجل خروج. في بعض الموبايلات لازم تسمح للتطبيق يشتغل في الخلفية، '
      'وعلى الآيفون فعّل «سبتاوية» من الإعدادات > الهاتف > حظر المكالمات '
      'والتعرّف على المتصل.';
  static const callerIdAsk =
      'لما حد من أهالي مخدومينك يتصل بيك، هيظهر اسمه وفصله حتى لو رقمه مش '
      'محفوظ عندك. الموبايل هيطلب إذن الهاتف وسجل المكالمات علشان يعرف '
      'الرقم، والأرقام بتفضل على موبايلك بس. تقدر تقفلها في أي وقت من '
      'الإعدادات.';
  static const callerIdAllow = 'تفعيل';
  static const callerIdScreenHint =
      'علشان الاسم يتكتب على الشاشة وقت المكالمة، اسمح للتطبيق بالظهور فوق '
      'التطبيقات. من غيره بيظهر في إشعار بس. لو الإذن مقفول، افتح معلومات '
      'التطبيق ومن القائمة ⋮ اسمح بالإعدادات المقيّدة.';
  static const callerIdScreenAsk =
      'علشان اسم المتصل يتكتب على الشاشة وقت المكالمة، الموبايل محتاج إنك '
      'تسمح للتطبيق «بالظهور فوق التطبيقات». هتتفتح صفحة الإعدادات، فعّل '
      'الإذن وارجع للتطبيق.';
  static const callerIdScreenAllow = 'السماح بالظهور على الشاشة';
  static const callerIdDenied =
      'ما اتسمحش. فعّل الإذن من إعدادات التطبيق وجرّب تاني';
  static const contactsExportTitle = 'جهات اتصال المخدومين';
  static const contactsExportBody =
      'حمّل ملف بأرقام الأمهات والآباء والمخدومين وافتحه على موبايلك '
      'علشان يتحفظوا في جهات الاتصال. بعدها هيظهرلك اسم المتصل (زي «أم مينا جورج – '
      'فصل 5 بنات») حتى لو رقمه مش محفوظ عندك.';
  static const contactsExportWho = 'مين يتحفظ؟';
  static const contactsMothers = 'الأمهات';
  static const contactsFathers = 'الآباء';
  static const contactsChildren = 'المخدومين';
  static String contactsCount(int n) => '$n جهة اتصال';
  static const contactsNone = 'مفيش أرقام تتحفظ';
  static const contactsDownload = 'تحميل ملف جهات الاتصال';
  static const contactsFileName = 'جهات اتصال المخدومين';
  static const contactsPrivacy =
      'الأرقام دي هتتحفظ في جهات اتصال موبايلك. استخدمها في خدمتك بس.';
  static const callChild = 'المخدوم';
  static const callMother = 'الأم';
  static const callFather = 'الأب';
  static const showLess = 'عرض أقل';
  static const ofWord = 'من';
  static const notTakenYet = 'لسه ما اتسجّلش';
  static const upcomingSaturday = 'سبت قادم';
  static const clearAllConfirm = 'مسح كل العلامات لهذا السبت؟';
  static const clearAllConfirmBody =
      'كل علامات الحضور على الشاشة هتتمسح. مفيش حاجة هتتحفظ غير لما تضغط حفظ.';
  static const unsavedChanges = 'تغييرات غير محفوظة';
  static const unsavedChangesBody = 'عندك تغييرات ما اتحفظتش. تخرج وتتجاهلها؟';
  static const discard = 'تجاهل';
  static const lastModifiedBy = 'آخر تعديل بواسطة';
  static const attendanceYears = 'سنوات الحضور';
  static const attendanceYear = 'سنة الحضور';
  static const addAttendanceYear = 'إضافة سنة حضور';
  static const editAttendanceYear = 'تعديل سنة الحضور';
  static const yearName = 'اسم السنة';
  static const startDate = 'تاريخ البداية';
  static const endDate = 'تاريخ النهاية';
  static const currentYear = 'السنة الحالية';
  static const setAsCurrent = 'تعيين كسنة حالية';
  static const pointsPerActivity = 'طايوهات كل ممارسة روحية';
  static const generateSessions = 'إنشاء جلسات السبوت';
  static const sessionsGenerated = 'الجلسات اتعملت';
  static const yearNameRequired = 'اسم السنة مطلوب';
  static const endBeforeStart = 'تاريخ النهاية لازم يكون بعد تاريخ البداية';
  static const maxPoints = 'الحد الأقصى للطايوهات';

  // ----------------------------------------------------------------- reports
  static const classReport = 'تقرير الفصل';
  static const monthlyReport = 'التقرير الشهري';
  static const overallReport = 'التقرير العام';
  static const month = 'الشهر';
  static const attendedSessions = 'السبوت المحضورة';
  static const rank = 'الترتيب';
  static const periodFilter = 'الفترة';
  static const periodFrom = 'من';
  static const periodTo = 'إلى';
  static const periodAllYear = 'السنة كلها';
  static const periodYearStart = 'أول السنة';
  static const periodToday = 'النهاردة';
  static const pointsInPeriod = 'طايوهات الفترة';

  // ------------------------------------------------------------------- excel
  static const importChildren = 'استيراد مخدومين من Excel';
  static const importTitle = 'استيراد من Excel';
  static const pickFile = 'اختيار ملف';
  static const pickFileHint = 'اختر ملف بصيغة xlsx';
  static const downloadTemplate = 'تنزيل ملف نموذج';
  static const templateSaved = 'اتعمل ملف النموذج';
  static const importMode = 'نمط الاستيراد';
  static const importModeAdd = 'إضافة الجدد فقط';
  static const importModeUpdate = 'تحديث الموجودين فقط';
  static const importModeAddUpdate = 'إضافة وتحديث';
  static const importPreview = 'معاينة البيانات';
  static const importConfirm = 'تأكيد الاستيراد';
  static const importRowsInvalid = 'صفوف بها أخطاء';
  static const importRowsNew = 'جديد';
  static const importRowsExisting = 'تحديث';
  static const importRowsSkipped = 'هتتجاهل';
  static const importDone = 'اتعمل الاستيراد';
  static const importInserted = 'اتضاف';
  static const importUpdated = 'اتحدّث';
  static const importNoValidRows = 'مفيش صفوف صحيحة للاستيراد';
  static const importEmptyFile = 'الملف مفيهوش بيانات';
  static const importMissingHeader =
      'ما قدرناش نتعرف على أعمدة الملف. استخدم ملف النموذج.';
  static const importErrorNameMissing = 'اسم المخدوم ناقص';
  static const importErrorGenderMissing = 'النوع ناقص أو مش مفهوم (ولد/بنت)';
  static const importErrorDuplicateInFile = 'مكرر في نفس الملف';
  static const importErrorNotFound = 'مفيش مخدوم مطابق';
  static const importErrorExists = 'مخدوم موجود بالفعل';
  static const importErrorMobile = 'رقم موبايل مش صح';
  static const importErrorBirthDate = 'تاريخ ميلاد مش صح';
  static const importWillMoveClass = 'هيتنقل للفصل ده';
  static const export = 'تصدير';
  static const exportTitle = 'تصدير Excel';
  static const excelReportsTitle = 'تقارير Excel';
  static const exportChildren = 'قائمة المخدومين';
  static const exportAttendanceSheet = 'كشف حضور سبت';
  static const exportMonthlyAttendance = 'الحضور الشهري';
  static const exportYearlyAttendance = 'الحضور السنوي';
  static const exportClassReport = 'تقرير الفصل';
  static const exportDone = 'اتعمل الملف';

  // -------------------------------------------------------- servant activities
  static const myActivities = 'خدمتي';
  static const activitiesNav = 'تقييم الخدام';
  static const exportServantMonthly = 'تقرير شهري - الخدام';
  static const exportServantYearly = 'تقرير سنوي - الخدام';
  static const servantActivities = 'تقييم الخدام';

  /// The same card on the servant's own page, where the numbers are theirs.
  static const myActivityReport = 'تقييمي';
  static const lessonPrep = 'تحضير الدرس';
  static const servantMeetingShort = 'اجتماع الخدمة';
  static const servantMeetingOneWord = 'اجتماع';
  static const submitLessonPrep = 'رفع تحضير الدرس';
  static const noSessionForLesson = 'مفيش جلسة للفصل ده في السبت ده.';
  static const prepPending = 'قيد المراجعة';
  static const prepsReview = 'راجعها';
  static const olderUpdates = 'تحديثات قبل كده فاتتك';
  static const prepAccepted = 'مقبول';
  static const prepCommented = 'يوجد تعليق';

  // نشاط الخدام (admin): the tabs and the chips on each servant's row.
  static const servantsTab = 'متابعة الخدام';
  static const servantAttendanceTab = 'حضور الخدام';
  static const chipService = 'خدمة';
  static const chipMeeting = 'اجتماع';
  static const chipPrep = 'تحضير';
  static const statServants = 'خادم';
  static const statSaturdays = 'سبت';
  static const sortServantName = 'الاسم';
  static const sortServantLowest = 'الأقل حضوراً';
  static const sortServantLeastPrep = 'الأقل تحضيراً';
  static const sortServantPending = 'قيد المراجعة';
  static const groupServantsByClass = 'تقسيم بالفصول';
  static const generalServantsGroup = 'خدام عامين';
  static const allServantsCame = 'الكل حضروا';
  static String prepRate(int sent, int held) => 'تحضير $sent/$held';
  static String prepCount(int sent) => 'تحضير $sent';
  static const prepOneWord = 'تحضير';
  static String prepsWaiting(int n) =>
      n == 1 ? 'تحضير مستني مراجعة' : '$n تحضيرات مستنية مراجعة';
  static const prepNotSent = 'ما بعتش تحضير';
  static const prepMarkedByHand = 'تحضير اتسجّل يدوي';
  static const acceptPrep = 'قبول';
  static const noLessonPreps = 'مفيش تحضيرات مرفوعة';
  static const noLessonPrepsBody = 'ارفع تحضيرك لأول سبت.';
  static const noAttendanceRecords = 'مفيش سجلات حضور';
  static const pickPhotos = 'اختيار صور';
  static const pickPdf = 'اختيار PDF';
  static const pdfFile = 'ملف PDF';
  static const openFile = 'افتح الملف';
  static const downloadFile = 'نزّل الملف';

  /// The first word of a downloaded prep's name.
  static const prepFileWord = 'تحضير';
  static const pickAPdfFile = 'اختر ملف بصيغة PDF';
  static const submittedSuccessfully = 'التحضير اترفع';
  static const reviewedSuccessfully = 'اتراجع';
  static const enterComment = 'اكتب التعليق';
  static const commentRequired = 'التعليق مطلوب';
  static const noPhotosSelected = 'اختار صورة أو ملف PDF واحد على الأقل';
  static const lessonPrepTitle = 'تحضير الدرس';

  // The prep page: fixing after a comment, sending back, uploading.
  static const prepTimelineTitle = 'التعليقات';
  static String prepComments(int n) => 'التعليقات ($n)';
  static const prepEventComment = 'تعليق للتعديل';
  static const prepEventResent = 'اتبعت تاني للمراجعة';
  static const prepEventAccepted = 'اتقبل';
  static const prepHistoryFailed = 'ما قدرناش نجيب كل التعليقات';
  static const prepReviewHint =
      'اكتب تعليقك وابعته للخادم يعدّل ويرسل تاني، أو اقبل التحضير ومعاه '
      'التعليق.';
  static const prepSendBack = 'إرسال للمراجعة والتعديل';
  static const prepAcceptWithComment = 'قبول مع التعليق';
  static const prepFixHint = 'عدّل الملفات حسب التعليق ثم أرسل للمراجعة تاني';
  static const prepResend = 'أرسل للمراجعة تاني';
  static const prepResent = 'اتبعت التحضير للمراجعة من جديد';
  static const prepUploadAdded = 'ارفع الملفات المضافة';
  static const prepAddFilesHint = 'أضف صور التحضير أو ملف PDF';
  static const prepNewFiles = 'جديد';
  static const prepSharedAsExample = 'تمت مشاركته كمثال للخدام';
  static const prepSharedShort = 'مثال';
  static const prepTodoTitle = 'تحضير السبت القادم';
  static const prepTodoNotSent = 'لسه ما اتبعتش';
  static const prepTodoUpload = 'ارفع التحضير';
  static const removeFileTitle = 'حذف هذا الملف من التحضير؟';
  static const couldNotLoad = 'ما قدرناش نحمّل';
  static const uploadNeedsInternet =
      'رفع التحضير يحتاج إنترنت. حاول تاني لما يرجع الاتصال.';
  static String uploadingProgress(int done, int total) => 'رفع $done من $total';
  static String uploadFailedSome(int n) => n == 1
      ? 'ملف واحد ما اترفعش — جرّب تاني'
      : '$n ملفات ما اترفعوش — جرّب تاني';

  // -------------------------------------------------------------- competitions
  static const competitions = 'المسابقات';
  static const competitionNew = 'مسابقة جديدة';
  static const competitionName = 'اسم المسابقة';
  static const competitionNameHint = 'مثلاً: إنجيل لوقا';
  static const competitionNameRequired = 'اكتب اسم المسابقة';
  static const deleteCompetition = 'حذف المسابقة';
  static const competitionGone = 'المسابقة دي اتحذفت';
  static const competitionsEmptyYear = 'لسه مفيش مسابقات السنة دي';
  static const competitionsOfYear = 'مسابقات السنة';
  static const competitionNewHint =
      'مسابقة جديدة = كتاب أو موضوع جديد بمراحله وأجزاءه';
  static String competitionNowIn(String stage) => 'دلوقتي: $stage';
  static const competitionNotStarted = 'لسه ما بدأتش';
  static const competitionFinished = 'خلصت 🎉';
  static String competitionMarkedOf(int held, int total) =>
      held == 0 ? 'لسه مفيش درجات متسجلة' : 'اتسجّلت درجات $held من $total جزء';
  static String competitionPaperOf(int n, int total) => 'جزء $n من $total';
  static String competitionStageOf(String stage, int total) =>
      total > 1 ? '$stage من ${stagesCountLabel(total)}' : stage;
  static String competitionEnterMarksOf(String title) => 'سجّل درجات $title';
  static const competitionsNoYear = 'مفيش سنة حالية';
  static const competitionsRanking = 'الترتيب';
  static const competitionsSummary = 'ملخص الفصول';
  static const competitionGifts = 'الهدايا';
  static const competitionGiftsWho =
      'هدية المرحلة للي وصلوا لمستوى أول أو تاني أو تالت فيها.';
  static const competitionGiftsNoStages = 'لسه مفيش مراحل';
  static const competitionGiftsNoLevel = 'محدش وصل لمستوى في المرحلة دي';
  static String competitionGiftsProgress(int n, int of) =>
      'اتسلّمت $n من $of هدية';
  static const competitionGiftsHow =
      'للي وصلوا لمستوى في المرحلة دي. دوس «سلّم الهدية» أول ما المخدوم ياخدها.';
  static const competitionGiftsSearch = 'دوّر بالاسم';
  static const competitionGiftsNoName = 'مفيش حد بالاسم ده';
  static const giftHandOver = 'سلّم الهدية';
  static const giftNotYetShort = 'لسه';
  static String competitionProgress(int held, int total) =>
      held == 0 ? 'لسه مفيش درجات متسجلة' : 'اتسجّلت درجات $held من $total جزء';
  static const competitionStageDone = 'خلصت';
  static const competitionCloseStage = 'قفل المرحلة';
  static const competitionReopenStage = 'افتح المرحلة تاني';
  static const competitionStageClosed = 'مقفولة';
  static const competitionStageClosedHint =
      'المرحلة مقفولة: سجّل مين استلم هديتها.';
  static const competitionStageReadyHint =
      'كل أجزاء المرحلة اتسجّلت درجاتها. اقفلها عشان تبدأ تسجّل الهدايا.';
  static const competitionGiveGifts = 'سجّل الهدايا';
  static String competitionCloseStageAsk(String stage) =>
      'تقفل $stage؟ بعدها تقدر تسجّل مين استلم هديتها.';
  static String competitionReopenStageAsk(String stage) =>
      'تفتح $stage تاني؟ الهدايا اللي اتسجّلت هتفضل زي ما هي، بس مش هتقدر تسجّل غيرها لحد ما تقفلها.';
  static const competitionGiftsStageOpen = 'المرحلة دي لسه مفتوحة';
  static const competitionGiftsStageOpenBody =
      'اقفل المرحلة لما تخلص، وبعدها تسجّل مين استلم هديته.';
  static const competitionGiftsStageOpenWait =
      'الهدايا بتتسجّل بعد ما المسؤول عن المسابقة يقفل المرحلة.';
  static const competitionStageNow = 'دلوقتي';
  static const competitionStageLater = 'لسه';
  static String competitionCountedOf(int held, int total) => '$held/$total';
  static const cumulativeScores = 'المجموع التراكمي';
  static const totalMarks = 'مجموع الدرجات';
  static const noScoresYet = 'لسه مفيش درجات';
  static const noScoresYetBody = 'الترتيب بيظهر بعد ما تتسجل درجات أول جزء.';

  // Stages and papers.
  static const competitionStage = 'المرحلة';
  static const competitionAddStage = 'مرحلة كمان';
  static const competitionNewStage = 'مرحلة جديدة';
  static const competitionStageName = 'اسم المرحلة';
  static const competitionStageNameRequired = 'اكتب اسم المرحلة';
  static const deleteStage = 'حذف المرحلة';
  static String competitionStageNumber(int n) =>
      '$competitionStage ${switch (n) {
        1 => 'الأولى',
        2 => 'التانية',
        3 => 'التالتة',
        4 => 'الرابعة',
        5 => 'الخامسة',
        6 => 'السادسة',
        7 => 'السابعة',
        8 => 'التامنة',
        9 => 'التاسعة',
        10 => 'العاشرة',
        _ => '$n',
      }}';

  /// The names of one or two stages, else how many.
  static String stagesNamed(List<String> names) =>
      names.length <= 2 ? names.join(' و') : stagesCountLabel(names.length);
  static String stagesCountLabel(int n) => switch (n) {
        0 => 'مفيش مراحل',
        1 => 'مرحلة واحدة',
        2 => 'مرحلتين',
        _ => _count(n, 'مراحل', 'مرحلة'),
      };
  static const competitionPapers = 'الأجزاء';
  static const competitionPaper = 'جزء';
  static const competitionNewPaper = 'جزء جديد';
  static const competitionEditPaper = 'تعديل الجزء';
  static const competitionDeletePaper = 'حذف الجزء';
  static const competitionInStage = 'جزء في المرحلة دي';
  static const paperName = 'اسم الجزء';
  static const paperNameRequired = 'اكتب اسم الجزء';
  static const paperDay = 'يوم الجزء';
  static String competitionPaperNumber(int n) => 'جزء $n';
  static String papersCountLabel(int n) => switch (n) {
        0 => 'مفيش أجزاء',
        1 => 'جزء واحد',
        2 => 'جزئين',
        _ => _count(n, 'أجزاء', 'جزء'),
      };
  static const competitionMaxMark = 'الدرجة من';
  static String competitionOutOf(int max) => '$competitionMaxMark $max';
  static const competitionFirstSaturday = 'أول سبت';
  static const competitionPapersNumber = 'عدد الأجزاء';
  static const competitionMorePapers = 'زوّد جزء';
  static const competitionFewerPapers = 'شيل جزء';
  static const competitionPaperDays = 'الأسماء والأيام';
  static const competitionPaperDaysHint = 'اضغط على جزء علشان تغيّر اسمه';
  static String competitionCreate(int papers) =>
      'اعمل المسابقة (${papersCountLabel(papers)})';
  static String competitionCreateStage(int papers) =>
      'ضيف المرحلة (${papersCountLabel(papers)})';
  static const competitionCreated = 'المسابقة اتعملت';
  static String competitionsFromTo(String from, String to) => '$from لـ $to';

  // Their Saturdays.
  static const postponeWeek = 'تأجيل أسبوع';
  static const advanceWeek = 'تقديم أسبوع';
  static const competitionDateLocked = 'يومه ما يتغيرش علشان ليه درجات متسجلة.';
  static const competitionNoRoom =
      'مفيش سبت فاضي قبل الأجزاء اللي ليها درجات. اختار يوم تاني.';
  static const competitionWeekTaken = 'السبت اللي قبله مش فاضي';
  static const competitionWillMove = 'هيتأخر كمان:';
  static String competitionsMore(int n) => 'و$n كمان';
  static const competitionAfterYearStart = 'آخر جزء هيبقى';
  static String competitionAfterYear(String day, String end) =>
      '$competitionAfterYearStart $day، بعد آخر السنة ($end).';
  static const competitionOnBreak = 'السبت ده إجازة';
  static const competitionNext = 'الجزء الجاي';
  static const competitionTodayPaper = 'جزء النهارده';
  static const competitionNextSaturday = 'جزء السبت الجاي';
  static const competitionLatePaper = 'جزء مستني درجاته';
  static const competitionLateHint = 'يومه عدّى ولسه درجاته ما اتسجلتش.';
  static const competitionToday = 'النهارده';
  static const competitionThisSaturday = 'السبت الجاي';
  static const competitionAwaitingMarks = 'مستني الدرجات';
  static String competitionPostpone(
          String title, String day, bool others, List<String> pushed) =>
      'يوم «$title» هيبقى $day'
      '${others ? '، وكل اللي بعده هيتأخر أسبوع' : ''}.'
      '${pushed.isEmpty ? '' : ' ده هيأخر كمان '
          '${pushed.map((n) => '«$n»').join(' و')}.'}';
  static String competitionAdvance(String title, String day, bool others) =>
      'يوم «$title» هيبقى $day'
      '${others ? '، وكل اللي بعده هيتقدم أسبوع' : ''}.';

  // Deleting.
  static const competitionMarkedDelete =
      'فيه درجات متسجلة. أمين الخدمة بس يقدر يحذف.';
  static const competitionPaperGone = 'الجزء ده اتغير أو اتحذف';
  static String _withMarks(int marks) => marks == 0
      ? ''
      : '\nفيه ${marksCountLabel(marks)}. '
          '${marks == 1 ? 'هتتحذف ومش هترجع' : 'هتتحذف كلها ومش هترجع'}.';
  static String competitionDeletePaperAsk(String title, int marks) =>
      'تحذف «$title»؟${_withMarks(marks)}';
  static String competitionDeleteStageAsk(String name, int papers) =>
      papers == 0
          ? 'تحذف «$name»؟'
          : 'تحذف «$name» و${papersCountLabel(papers)} فيها؟';
  static String competitionDeleteAsk(String name, int papers, int marks) =>
      '${competitionDeleteStageAsk(name, papers)}${_withMarks(marks)}';

  // Marks, and who handed in.
  static const markSaved = 'الدرجات اتحفظت';
  static const competitionEnterMarks = 'سجّل الدرجات';
  static String competitionHandedIn(int n, int of) => 'سلّموا $n من $of';
  static const competitionWhoHandedIn = 'اللي سلّموا';
  static String competitionOf(int n, int of) => '$n من $of';
  static const competitionMissing = 'لسه ماسلّموش';
  static String competitionPaperHandedIn(int n, int of) =>
      'الجزء ده سلّمه $n من $of';
  static const competitionAllHandedIn = 'كلهم سلّموا الجزء ده';
  static const competitionAllHandedSome = 'كلهم سلّموا جزء على الأقل';
  static const competitionHandedInTab = 'سلّموا';
  static const competitionNobodyHandedPaper = 'محدش سلّم الجزء ده';
  static const competitionNobodyHandedIn = 'محدش سلّم ولا جزء';
  static const competitionByPapers = 'حسب الجزء';
  static const competitionByChildren = 'حسب المخدوم';
  static const competitionShowingAll = 'كل مخدوم سلّم كام جزء';
  static const competitionShowingNone = 'دول ماسلّموش ولا جزء لحد دلوقتي';
  static const competitionShowingSome = 'دول سلّموا جزء أو أكتر';
  static const competitionNoneAtAll = 'ماسلّموش خالص';
  static const competitionAllChildren = 'كل المخدومين';
  static const competitionPaperNoMarks =
      'لما تتسجّل، هتلاقي هنا مين سلّم ومين لسه.';
  static const competitionNobodyInLevel = 'مفيش حد في المستوى ده';
  static const competitionNoneHandedIn = 'محدش سلّم من الفصول دي';
  static String competitionHandedNone({required bool girl}) =>
      '${girl ? 'ماسلّمتش' : 'ماسلّمش'} ولا جزء';
  static String competitionLastHandedIn(String title, String day) =>
      'آخر جزء: $title • $day';
  static const competitionsUnstaged = 'أجزاء قديمة';
  static const competitionsUnstagedHint =
      'مش تبع مسابقة، فمش محسوبة في الترتيب.';

  // Ranking.
  static const competitionAllOf = 'كل';
  static const competitionAll = 'المراحل';
  static const competitionSoFar = 'المسابقة لحد دلوقتي';
  static const competitionWhole = 'المسابقة كلها';
  static String competitionRankingLine(
          String what, int held, int papers, int max) =>
      '$what: ${papersCountLabel(held)}'
      '${held < papers ? ' من $papers' : ''}، الدرجة من $max';
  static const competitionLevelWord = 'مستوى';
  static String competitionLevelOf(String level) =>
      level == competitionLevelNone
          ? '$level $competitionLevelWord'
          : '$competitionLevelWord $level';

  // Importing the grades sheet.
  static const competitionSheetWrong = 'ده مش شيت الدرجات';
  static const competitionImport = 'استيراد من شيت الدرجات';
  static const competitionImportTitle = 'استيراد الدرجات';
  static const competitionImportName = 'إنجيل لوقا';
  static const competitionImportHint =
      'نزّل الشيت من جوجل كملف Excel واختاره هنا. '
      'مفيش حاجة هتتحفظ قبل ما تراجعها.';
  static const competitionImportPick = 'اختيار الشيت';
  static const competitionImportBefore = 'قبل ما نحفظ';
  static String marksCountLabel(int n) => switch (n) {
        0 => 'مفيش درجات',
        1 => 'درجة واحدة',
        2 => 'درجتين',
        _ => _count(n, 'درجات', 'درجة'),
      };
  static String competitionImportIn(int papers, String? stage) => papers == 0
      ? 'الشيت لسه فاضي'
      : 'في ${papersCountLabel(papers)}'
          '${stage == null ? '' : ' من $stage'}';
  static String competitionImportMatched(int n) => switch (n) {
        0 => 'مفيش اسم مطابق',
        1 => 'اسم واحد مطابق',
        2 => 'اسمين مطابقين',
        _ => '${_count(n, 'أسماء', 'اسم')} ${n > 10 ? 'مطابق' : 'مطابقة'}',
      };
  static const competitionImportMatchedHint = 'نفس الاسم ونفس الفصل في التطبيق';
  static String competitionImportWaiting(int n) => switch (n) {
        1 => 'اسم واحد محتاج قرارك',
        2 => 'اسمين محتاجين قرارك',
        _ => '${_count(n, 'أسماء', 'اسم')} '
            '${n > 10 ? 'محتاج' : 'محتاجة'} قرارك',
      };
  static const competitionImportWaitingHint = 'اربطهم بمخدوم أو سيبهم';
  static const competitionImportUnknown = 'أسماء مش لاقيينها';
  static const competitionImportLink = 'اربط';
  static const competitionImportSkip = 'سيبه';
  static const competitionImportSkipped = 'مش هيتاخد';
  static const competitionImportChange = 'غيّر الاختيار';
  static String competitionImportLinked(String name) => 'اتربط بـ «$name»';
  static String competitionImportAhead(String title, String day) =>
      '«$title» ليه درجات ويومه لسه ما جاش ($day). اختار سبت أقدم.';
  static const competitionImportNoRoom =
      'فيه أجزاء ليها درجات في نفس الأيام. اختار سبت تاني، أو لو الشيت '
      'اتنقل قبل كده احذف المسابقة القديمة الأول.';
  static const competitionImportOldHint =
      'اللي عليه علامة هيتحذف بدرجاته. شيل العلامة لو عايز تسيبه.';
  static const competitionImportBad = 'خانات مش مفهومة';
  static const competitionImportBadHint = 'مش هتتاخد. سجّلها بإيدك بعد كده:';
  static String competitionImportWill(int marks) => marks == 0
      ? 'هننقل المراحل والأجزاء. الشيت لسه مفيهوش درجات.'
      : 'هننقل ${marksCountLabel(marks)} للتطبيق.';
  static String competitionImportDeletes(int papers) =>
      'وهنحذف ${papersCountLabel(papers)} من الأجزاء القديمة '
      'بكل درجاتها، ومش هترجع.';
  static const competitionImportConfirm = 'استيراد';
  static const competitionImportDone = 'الدرجات اتنقلت';
  static String competitionImportAdded(int added) => added == 0
      ? 'الشيت كان مفيهوش درجات'
      : 'اتضافت ${marksCountLabel(added)}';
  static const competitionImportFromNow =
      'من النهارده سجّلوا الدرجات من التطبيق';
  static const competitionImportOpen = 'افتح المسابقات';
  static const competitionLevelFirstFrom = 'اول من';
  static const competitionLevelSecondFrom = 'تانى من';
  static const competitionLevelThirdFrom = 'تالت من';
  static const competitionLevelsOrder =
      'كل نسبة لازم تبقى أقل من اللي قبلها، من 1 لـ 100';
  static const competitionLevelsHint =
      'النسبة = مجموع الدرجات ÷ درجات الأجزاء اللي اتعملت';
  static const competitionLevelFirst = 'اول';
  static const competitionLevelSecond = 'تانى';
  static const competitionLevelThird = 'تالت';
  static const competitionLevelNone = 'بدون';
  static const competitionExportTitle = 'تصدير الدرجات';
  static const gradesExportSheet = 'شيت الدرجات';
  static const competitionExportPapers = 'أجزاء أختارها';

  // The sheet that asks which file to make.
  static const exportPickFile = 'عايز تعمل إيه؟';
  static const exportWhich = 'لأنهي مرحلة؟';
  static const exportStageNoMarks = 'لسه مفيش درجات في اللي اخترته';
  static const exportManyStages = 'ممكن تختار أكتر من مرحلة';
  static const exportContents = 'هيتعمل لمين؟';
  static const exportMakeSheet = 'اعمل الشيت';
  static const exportMakeSlides = 'اعمل العرض';
  static String namesCount(int n) => switch (n) {
        1 => 'اسم واحد',
        2 => 'اسمين',
        _ => _count(n, 'أسماء', 'اسم'),
      };
  static const celebrationExport = 'عرض الاحتفال';
  static const celebrationNobody = 'لسه مفيش حد وصل لمستوى';
  static String celebrationTitle(String competition) => 'أبطال $competition';
  static const celebrationEnd = 'ألف مبروك';
  static String championsCount(int n) => n == 1
      ? 'بطل واحد'
      : n == 2
          ? 'بطلين'
          : _count(n, 'أبطال', 'بطل');
  static const xlsGrades = 'الدرجات';
  static const xlsLevelsSummary = 'ملخص المستويات';
  static const xlsLevelFrom = 'من نسبة';
  static const xlsChosenStages = 'المراحل المختارة';
  static const xlsOverallLevel = 'المستوى العام';
  static String xlsStageTotal(String stage, int max) =>
      'مجموع $stage\n(من $max)';
  static String xlsStageLevel(String stage) => 'مستوى $stage';
  static String xlsYearTotal(int max) => 'المجموع الكلي\n(من $max)';
  static String xlsYearPercent(int max) => 'النسبة %\n(من $max)';
  static const exportCompetitionsHint = 'اختار الأجزاء';
  static const selectAll = 'تحديد الكل';
  static const clearSelection = 'إلغاء التحديد';
  static const exportSelected = 'تصدير المحدد';
  static const mark = 'الدرجة';
  static const competitionDateTaken =
      'فيه جزء تاني في نفس اليوم. اختار يوم تاني';

  // ------------------------------------------------------------------- events
  static const events = 'الرحلات والأنشطة';
  static const addEvent = 'إضافة رحلة أو نشاط';
  static const eventNew = 'رحلة أو نشاط جديد';

  // The tabs of an activity's page, and its overview.
  static const eventTabOverview = 'الملخص';
  static const eventTabResponsibilities = 'المهام';
  static const eventTabPreps = 'التحضيرات';
  static const eventTabPayments = 'الدفع';

  /// The money tab of a free activity: bookings only.
  static const eventTabBooking = 'الحجز';
  static const eventAbout = 'عن النشاط';

  // ── Trips and activities redesign ──────────────────────────────────────────
  static const eventsUpcoming = 'الجاية';
  static const eventsPast = 'اللي فاتت';
  static const eventsMine = 'ليّا دور فيها';
  static const eventsSearchHint = 'دوّر باسم الرحلة أو النشاط';
  static const eventsNoneUpcoming = 'مفيش حاجة جاية لسه';
  static const eventsNoneUpcomingBody =
      'أول ما تتضاف رحلة أو نشاط هتلاقيها هنا.';
  static const eventsNonePast = 'مفيش رحلات قديمة';
  static const eventsNoneMine = 'مفيش حاجة ليك هنا';
  static const eventsNoneMineBody =
      'هنا الرحلات اللي إنت جاي فيها أو قائدها أو عليك فيها مهمة أو تحضير.';
  static const eventsNoMatch = 'مفيش نتايج للبحث ده';
  static String eventNext(String kind) => 'أقرب $kind';
  static const eventToday = 'النهارده!';
  static const eventOngoing = 'شغّال دلوقتي';
  static const eventTomorrow = 'بكرة';
  static String eventDaysLeft(int n) =>
      n == 2 ? 'بعد يومين' : (n <= 10 ? 'باقي $n أيام' : 'باقي $n يوم');
  static String eventDaysAgo(int n) =>
      n == 1 ? 'كانت امبارح' : (n == 2 ? 'من يومين' : 'من $n يوم');
  static const daysUnit = 'أيام';
  static const dayUnit = 'يوم';
  static String eventReadiness(int pct) => 'جاهزين $pct%';
  static String eventBookedChip(int n) => n == 1 ? 'حاجز واحد' : '$n حاجزين';
  static String eventSeatsLeft(int n) =>
      n == 0 ? 'الأماكن كملت' : (n == 1 ? 'فاضل مكان واحد' : 'فاضل $n أماكن');
  static String eventSeatsOf(int booked, int capacity) =>
      'محجوز $booked من $capacity';
  static const eventMeet = 'التجمع';
  static const eventReturn = 'الرجوع';
  static const eventPlace = 'المكان';
  static const eventOpenMap = 'افتح الخريطة';
  static const eventSeats = 'الأماكن';
  static const eventKindLabel = 'نوعه إيه؟';
  static const eventPlaceLabel = 'المكان (اختياري)';
  static const eventPlaceHint = 'دير الأنبا بيشوي';
  static const eventMapLabel = 'لينك الخريطة (اختياري)';
  static const eventMapHint = 'https://maps.app.goo.gl/…';
  static const eventMapInvalid = 'اللينك لازم يبدأ بـ http';
  static const eventMeetLabel = 'ميعاد التجمع (اختياري)';
  static const eventReturnLabel = 'ميعاد الرجوع (اختياري)';
  static const eventPickTime = 'اختار الساعة';
  static const eventClearTime = 'شيل الميعاد';
  static const eventReturnDayLabel = 'يوم الرجوع';
  static const eventReturnDayHint = 'لو المؤتمر أكتر من يوم';
  static const eventSameDay = 'نفس اليوم';
  static const eventReturnDayClear = 'بيرجعوا نفس اليوم';
  static String eventDaysCount(int n) => n == 2 ? 'يومين' : '$n أيام';
  static String eventLasts(String days) => 'المؤتمر $days';
  static const eventCapacityLabel = 'عدد الأماكن (اختياري)';
  static const eventCapacityHint = 'سيبها فاضية لو مفيش حد';
  static const eventCapacityInvalid = 'عدد الأماكن لازم يكون رقم أكبر من صفر';
  static String eventSaveNew(String theKind) => 'ضيف $theKind';
  static const eventSaveEdit = 'احفظ التعديلات';
  static const eventStepsTitle = 'خطوات التجهيز';
  static const eventStepLeader = 'اختيار القائد';
  static const eventStepJobs = 'توزيع المهام';
  static const eventStepPreps = 'التحضيرات الروحية';
  static const eventStepMoney = 'تحصيل الفلوس';
  static const eventStepDay = 'الأتوبيسات';
  static const busesCount = 'عدد الأتوبيسات';
  static String busName(int n) => 'أتوبيس $n';
  static String busesSummary(int n) => n == 1 ? 'أتوبيس واحد' : '$n أتوبيسات';
  static const busesNone = 'لسه مفيش أتوبيسات: حدّد العدد';
  static const busesNoLeader = 'من غير مسؤول';
  static const busesPickLeader = 'مسؤول الأتوبيس';
  static const busesPickLeaderHint = 'هيسجّل ركوب أطفال الأتوبيس ده يوم الرحلة';
  static const busesPickClasses = 'الفصول اللي راكبة الأتوبيس';
  static String busesKids(int n) => '$n طفل';
  static String busesClassesLeft(int n) =>
      n == 1 ? 'فصل حاجز من غير أتوبيس' : '$n فصول حاجزة من غير أتوبيس';
  static String busesLeadersLeft(int n) =>
      n == 1 ? 'أتوبيس من غير مسؤول' : '$n أتوبيسات من غير مسؤول';
  static String busesOnOther(int n) => 'على أتوبيس $n';
  static String busesClassesMissing(List<String> names) =>
      'فصول لسه من غير أتوبيس: ${names.join('، ')}';
  static const busesOfMyClass = 'شوف أتوبيس فصلك، ويوم الرحلة سجّل ركوب أطفالك';
  static String busesMine(int n) => 'إنت مسؤول ${busName(n)}';
  static const busesNotMine = 'فصلك لسه ما اتحطش على أتوبيس';
  static const busReady = 'جاهز';
  static const busNeedsLeader = 'ناقص مسؤول';
  static const busNeedsClasses = 'مفيش فصول';
  static const busLeaderLabel = 'المسؤول';
  static const busClassesLabel = 'الفصول';
  static const busPickLeader = 'اختار المسؤول';
  static const busAddClasses = 'ضيف فصول';
  static const busEditClasses = 'تعديل الفصول';
  static const busNobody = 'لسه محدش';
  static const busNoClassesShort = 'لسه مفيش فصول';
  static const busesNoBus = 'من غير أتوبيس';
  static const busesScreenTitle = 'الأتوبيسات';
  static const busesTabPlan = 'التوزيع';
  static const busesTabBoarding = 'الركوب';
  static const busesHelpers = 'بيساعد في التوزيع';
  static const busesHelpersHint =
      'بيعدّلوا الأتوبيسات ويسجّلوا ركوب الكل، زي القائد';
  static const busesHelpersPick = 'اختار';
  static const busesHelpersNone = 'لسه محدش';
  static const eventNeedsBuses = 'هيحتاج أتوبيسات';
  static const eventNeedsBusesHint =
      'هتظهر «الأتوبيسات» في الملخص: التوزيع والركوب';
  static const eventStepNotNeeded = 'مش مطلوب';
  static String eventStepCount(int done, int total) => '$done من $total';
  static String eventItemsLeft(int n) => n == 1
      ? 'فاضل حاجة واحدة'
      : n == 2
          ? 'فاضل حاجتين'
          : 'فاضل $n حاجات';
  static const eventAllReady = 'كل الخطوات خلصت، ربنا معاكم!';
  static String eventHintJobsLeft(int n) =>
      n == 1 ? 'فاضل مهمة واحدة تخلص' : 'فاضل $n مهام تخلص';
  static String eventHintPrepsLeft(int n) =>
      n == 1 ? 'فاضل تحضير واحد يتقبل' : 'فاضل $n تحضيرات تتقبل';
  static const eventHintNoBookings = 'لسه محدش اتحجز';
  static const eventPickLeaderShort = 'اختار';
  static const eventAllPaidCheer = 'كل الحاجزين دفعوا! 🎉';
  static const eventAllPrepsCheer = 'كل التحضيرات اتقبلت! 🎉';
  static const tripDayOpen = 'يوم الرحلة: سجّل الركوب';
  static String tripDayCount(int on, int total) => '$on من $total ركبوا';
  static const tripDayAll = 'الكل';
  static const tripDayOn = 'ركب';
  static const tripDayNotYet = 'لسه';
  static String tripDayTab(String label, int n) => '$label · $n';
  static const tripDayAllBuses = 'كل الأتوبيسات';
  static const tripDaySearch = 'دوّر باسم المخدوم';
  static const tripDayEmpty = 'محدش حاجز في الرحلة دي';
  static const tripDayEmptyBody = 'احجز للأطفال الأول من تبويب الدفع.';
  static const tripDayAllOn = 'الكل ركب! على بركة الله 🚌';
  static const tripDayMyClassOn = 'كل أطفال فصلك ركبوا 👏';
  static const tripDayAllClass = 'كلهم ركبوا';
  static const tripDayHint = 'دوس على الطفل لما يركب';
  static const waitingOnYou = 'مستني منك';
  static String prepDueIn(int days) => switch (days) {
        0 => 'النهارده',
        1 => 'بكرة',
        2 => 'باقي يومين',
        _ => 'باقي $days أيام',
      };
  static String prepLateBy(int days) => switch (days) {
        1 => 'متأخر يوم',
        2 => 'متأخر يومين',
        _ => 'متأخر $days أيام',
      };
  // The leader of an activity.
  static const eventLeader = 'قائد النشاط';
  static const eventNoLeader = 'لسه ما اتحددش قائد';
  static const eventPickLeader = 'اختار قائد النشاط';
  static const eventNoLeaderOption = 'بدون قائد';
  static const eventLeaderHint = 'القائد بيراجع التحضيرات ويتابع كل المهام.';
  // Jobs (المسؤوليات) of an activity.
  static const jobsMine = 'مهامي';
  static const jobsOpen = 'المفتوحة';
  static const jobUnassigned = 'بلا مسؤول';
  static const jobSelfAdded = 'أضافها الخادم';
  static const jobStateTodo = 'لسه ما بدأتش';
  static const jobStateDoing = 'شغال عليها';
  static const jobStateDone = 'تمت';
  static const jobChecklist = 'قائمتك';
  static const jobNoItems = 'لسه مفيش بنود';
  static const jobAddItem = 'أضف بند';
  static const jobItemGive = 'خلّي خادم تاني يعمله';
  static const jobItemGiveHint =
      'لو الخادم مش على المهمة دي، هيتضاف عليها عشان يشوف البند ويعلّم عليه، ويوصله إشعار.';
  static const jobItemTakeBack = 'شيل الخادم من البند';
  static const jobNotes = 'ملاحظات التقدّم';
  static const jobNotesHint = 'اكتب آخر التطورات';
  static const jobNotesAutoSave = 'بتتحفظ لوحدها';
  static const jobRemove = 'احذف المهمة';
  static const jobRemoveBody = 'المهمة هتتشال من النشاط بكل بنودها.';
  static String prepUploadProgress(int done, int total) =>
      'بنرفع $done من $total';
  static String eventDutiesTitle(String title) => 'عليك في «$title»';
  static const prepNudge = 'ذكّره الآن';
  static const prepNudged = 'اتبعت التذكير';
  static const prepsAdd = 'اطلب تحضير من خادم';
  static const prepsEmpty = 'مفيش تحضيرات لسه';
  static const prepsEmptyBody =
      'أمين الخدمة يطلب من الخدام تحضيرات روحية: كلمة، تأمل، قصة قديس، ترانيم.';
  static String prepsStartReview(int n) => 'ابدأ مراجعة $n تحضير ←';
  static const prepDueLabel = 'الموعد';
  static const prepStatusAssigned = 'مستني التحضير';
  static const prepTopicLabel = 'موضوع التحضير';
  static const prepBriefLabel = 'المطلوب بالظبط (اختياري)';
  static const prepTopics = [
    'كلمة الرحلة',
    'تأمل روحي',
    'قصة قديس',
    'ترانيم وصلاة',
  ];
  static const prepWho = 'مين هيحضّر؟ (واحد أو أكتر)';
  static const prepAssignSave = 'ابعت الطلب للخادم';
  static const prepFulfilSend = 'إرسال للمراجعة';
  static const prepCancelRequest = 'إلغاء الطلب';
  static const prepCancelBody = 'هيتشال الطلب من الخادم.';
  static const prepFilesTitle = 'الملفات';
  static const prepCamera = 'تصوير';
  static const prepPhotos = 'صور';
  static const prepPdf = 'PDF';
  static const prepNoFilesYet = 'لسه ما اتضافتش ملفات';
  static const prepFilesHint = 'صوّر التحضير أو ارفع صور أو ملف PDF';
  static const prepSendNeedsFile = 'أضف ملف واحد على الأقل علشان تقدر تبعت';
  static const prepBriefTitle = 'المطلوب';
  static const paymentDeadline = 'آخر ميعاد للدفع';
  static const paymentDeadlineHint = 'اختياري: بنفكّر أمين الخدمة قبلها بيوم';
  static const paymentOverdue = 'عدّى الميعاد';
  static const prepEventSubmitted = 'اتبعت للمراجعة';
  static const prepEventAssigned = 'اتطلب التحضير';
  static const jobsAdd = 'وزّع مهمة على خادم';
  static const jobsAddOwn = 'أضيف مهمة عليّا';
  static const jobTitleLabel = 'اسم المهمة';
  static const jobNoteLabel = 'ملاحظة (اختياري)';
  static const jobTemplates = [
    'حجز الأتوبيسات',
    'أكل ومياه',
    'إسعافات أولية',
    'كشف الأسماء',
    'الألعاب والمسابقات',
  ];
  static const jobWho = 'مين عليها؟';
  static const jobDueLabel = 'الموعد النهائي';
  static const jobNoDue = 'حدّد آخر موعد (اختياري)';
  static const jobAssignSave = 'كلّفه وابعتله إشعار';
  static const jobAddOwnSave = 'إضافة';
  static const jobAddOwnHint =
      'هتظهر لأمين الخدمة بعلامة «أضافها الخادم» ويوصله إشعار.';
  static const jobHandOverConfirm = 'تأكيد';
  static const jobWhoHint =
      'ضيف حد معاك، أو شيل نفسك وضيف حد يستلمها. اللي اتضاف يوصله إشعار.';
  static const jobWhoLeaveToSomeone = 'لو هتسيبها، ضيف حد يستلمها';
  static const jobWhoOnlyAdminRemoves = 'أمين الخدمة بس يقدر يشيل حد تاني';
  static const jobDoneSwitch = 'خلصت ✓';
  static const jobChangeWhoHint =
      'اختار مين عليها. اللي اتضاف واللي اتشال يوصلهم إشعار.';
  static const jobChangeWhoNone = 'من غير مسؤول';
  static const prepReassign = 'غيّر مين بيحضّر';
  static const prepReassignHint =
      'اختار واحد أو أكتر. أي حد فيهم يقدر يبعته، واللي اتضاف واللي اتشال يوصلهم إشعار. '
      'لو غيّرتهم كلهم، التحضير يبدأ من الأول.';
  static const prepReassignDone = 'اتغيّر مين بيحضّر';
  static const prepEventReassigned = 'اتحوّل لخادم تاني';
  static const noJobs = 'مفيش مهام لسه';
  static const noJobsBody = 'أمين الخدمة هيوزّعها هنا.';
  static String jobDue(String date) => 'قبل $date';
  static String myOpenJobs(int n) =>
      n == 1 ? 'عندك مهمة لسه مخلصتهاش' : 'عندك $n مهام لسه مخلصتهاش';
  static String myPrepsTodo(int n) =>
      n == 1 ? 'تحضير مطلوب منك' : '$n تحضيرات مطلوبة منك';
  static String myPrepsReturned(int n) =>
      n == 1 ? 'تحضير رجع لك بتعليق' : '$n تحضيرات رجعت لك بتعليق';
  static String prepsToReview(int n) =>
      n == 1 ? 'تحضير مستني مراجعتك' : '$n تحضيرات مستنية مراجعتك';
  static String jobsUnassigned(int n) =>
      n == 1 ? 'مهمة مفيش حد عليها' : '$n مهام مفيش حد عليها';
  static String editEvent(String theKind) => 'تعديل $theKind';
  static String deleteEvent(String theKind) => 'حذف $theKind';

  /// [theKind] is «الرحلة», «المؤتمر»… (EventKind.theLabel).
  static String eventTitleLabel(String theKind) => 'اسم $theKind';
  static String eventDateLabel(String theKind) => 'تاريخ $theKind';
  static const eventCost = 'التكلفة (ج.م)';
  static const eventDescription = 'وصف (اختياري)';
  static String eventTitleRequired(String theKind) => 'اسم $theKind مطلوب';
  static const eventCostRequired = 'التكلفة مطلوبة';
  static const eventCostFreeHint = 'اكتب 0 لو مجاني';
  static String confirmDeleteEvent(String theKind) =>
      'تحذف $theKind؟ الحجوزات والمدفوعات هتتحذف كمان.';
  static const addPayment = 'سجّل الدفعة';
  static const deletePayment = 'حذف الدفعة';
  static const paymentAmount = 'المبلغ المدفوع (ج.م)';
  static const paymentNotes = 'ملاحظة (اختياري)';
  static const totalPaid = 'المدفوع';
  static const exportEvent = 'نزّل كشف Excel';
  static const exportEventHint = 'اختر الحالات المطلوبة في الملف';
  static const reserveWithoutPay = 'احجز من غير دفع';
  static const cancelReservation = 'إلغاء الحجز';
  static String cancelReservationBody(String theKind) =>
      'حجز المخدوم ده في $theKind هيتلغى. المدفوعات ما بتتأثرش.';
  static const reservedSaved = 'اتحجز';
  static String reservedIn(String title) => 'اتحجز في «$title»';

  /// Several events are coming: which one is this child booking?
  static const bookWhich = 'يحجز في إيه؟';
  static const bookWhichFailed = 'ما قدرناش نجيب حجوزات المخدوم ده.';
  static const reservationCancelled = 'الحجز اتلغى';
  static const reservedUnpaidStatus = 'حاجز (لسه ما دفعش)';

  /// «حجز رحلة», «حجز يوم روحي»: the button says what is being booked.
  static String bookKind(String kind) => 'حجز $kind';

  /// Several events are coming: the button asks which one.
  static const bookAny = 'حجز';
  static const bookedShort = 'حاجز';
  static const bookedPartShort = 'دفع جزء';
  static const bookedPaidShort = 'مدفوع';
  static const pickEvent = 'اختر النشاط';
  static String updateRequiredWeb(String v) =>
      'لازم تحدّث للنسخة $v عشان تكمّل. دوس «$updateReload».';
  static const installRow = 'أضف التطبيق للشاشة الرئيسية';
  static const installAction = 'ثبّت التطبيق';
  static const installBody =
      'يبقى ليه أيقونة على الموبايل، ويفتح أسرع ومن غير نت.';
  static const installStepsOther =
      'من قايمة المتصفح (⋮) اختار «تثبيت التطبيق» أو «إضافة إلى الشاشة الرئيسية».';
  static const appLockRow = 'قفل التطبيق بالبصمة';
  static const appLockHelp =
      'يطلب البصمة أو الوش لما تفتح التطبيق، أو ترجعله بعد ٥ دقايق.';
  static const appLockedTitle = 'التطبيق مقفول';
  static const appLockOpen = 'افتح بالبصمة';
  static const appLockOpenFace = 'افتح بالوش';
  static const appLockFailed =
      'ما اتفتحش. جرّب تاني، أو سجّل خروج وادخل بكلمة السر.';
  static const appLockNotChanged = 'ما اتغيّرش حاجة. جرّب تاني.';
  static const appLockPasskeyName = 'قفل الشاشة';
  static const passkeyLogin = 'الدخول بالبصمة';
  static const passkeyHelp =
      'تدخل من الموبايل ده بالبصمة أو الوش من غير كلمة السر.';
  static const passkeyOfferYes = 'أيوه ضيفها';
  static const passkeyOfferNo = 'مش دلوقتي';
  static const passkeyLoginFace = 'الدخول بالوش';
  static String passkeyHello(String name) => 'أهلاً يا $name';
  static const passkeyHelloNoName = 'أهلاً بيك';
  static const passkeyUsePassword = 'ادخل بكلمة السر';
  static const passkeyWaiting = 'مستنيين البصمة…';
  static const passkeyWaitingFace = 'مستنيين الوش…';
  static const passkeyDone = 'تمام، ثانية واحدة…';
  static const passkeyCancelled = 'اتلغى. دوس تاني لما تحب';
  static const passkeySheetTitle = 'ادخل أسرع المرة الجاية';
  static const passkeyBenefitNoPassword = 'من غير ما تفتكر كلمة السر';
  static const passkeyBenefitPrivate = 'بصمتك بتفضل على موبايلك';
  static const passkeyBenefitPrivateFace = 'وشك بيفضل على موبايلك';
  static const passkeyLater = 'تقدر تضيفها بعدين من الإعدادات';
  static const passkeyRetry = 'جرّب تاني';
  static const passkeySheetClose = 'تمام';
  static const passkeyOn = 'متفعّلة';
  static const securityGroup = 'الدخول والأمان';
  static const callsGroup = 'المكالمات';
  static const notificationsAndCallsGroup = 'الإشعارات والمكالمات';
  static const adminGroup = 'لأمين الخدمة';
  static const passkeyAdded = 'البصمة اتضافت';
  static const passkeyRemoved = 'البصمة اتشالت';
  static const passkeyNotThisOne =
      'البصمة دي مش بتاعة الدخول. جرّب تاني واختار التانية، أو ادخل بكلمة السر.';
  static const passkeyGone =
      'البصمة دي ما بقتش شغالة. ادخل بكلمة السر وضيفها تاني.';
  static const passkeyFailed = 'ما نفعش. جرّب تاني، أو ادخل بكلمة السر.';
  static const passkeyTooMany =
      'وصلت لأقصى عدد بصمات. شيل واحدة من موبايل تاني الأول.';
  static String sharedPickDate(int n) =>
      n == 1 ? 'الملف ده تحضير لأنهي سبت؟' : 'الملفات دي ($n) تحضير لأنهي سبت؟';
  static const sharedNotForYou = 'رفع التحضير لخدام الفصول بس.';
  static const sharedNoDates = 'مفيش سبت قريب ترفع له التحضير.';
  static String bookingFor(String title) => 'حجز $title';
  static String bookedOf(int n, int m) => 'حاجز $n من $m';
  static const paymentStatus = 'الحالة';
  static const serialNo = 'م';
  static const remaining = 'المتبقي';
  static const paidInFull = 'مسدَّد';
  static const paymentSaved = 'الدفعة اتحفظت';
  static const paymentDeleted = 'الدفعة اتحذفت';
  static const noPayments = 'مفيش مدفوعات';
  static const paymentAmountRequired = 'المبلغ مطلوب';
  static const paymentAmountInvalid = 'المبلغ لازم يكون أكبر من صفر';
  static const paymentAmountExceeds = 'المبلغ أكبر من المتبقي';
  static const paymentMethodLabel = 'طريقة الدفع';
  static const paymentMethodCash = 'كاش';
  static const paymentMethodTayo = 'كيتي';
  static const confirmDeletePayment = 'تحذف الدفعة دي؟';
  // On ملف المخدوم.
  static String tripsOwed(String amount) => 'لسه باقي $amount';
  static String tripPaidOf(String paid, String cost) => 'دفع $paid من $cost';
  static const tripNotBooked = 'لسه محجزش';
  static String moreTrips(int n) => n == 1 ? 'ونشاط كمان' : 'و$n نشاطات كمان';
  static String marksOf(int mark, int max) => '$mark من $max';
  static String inCompetitions(int n) =>
      n == 1 ? 'في مسابقة واحدة' : 'في $n مسابقات';
  static const collected = 'محصَّل';
  static const partialPay = 'بدأ الدفع';
  static const bookedTab = 'حاجزين';
  static const nobodyHere = 'مفيش';
  static const nobodyHereBody = 'جرّب فلتر تاني أو امسح البحث';
  static const bookedNoPay = 'حاجز بدون دفع';

  static const eventFree = 'مجاني';

  /// A free activity: who booked, with no money.
  static String eventFreeBooked(int n) =>
      n == 0 ? 'مجاني • لسه محدش حجز' : 'مجاني • $n حاجزين';
  static const freeBookedPill = 'حاجز';
  static const searchEventHint = 'دوّر باسم المخدوم';
  static const bookAction = 'احجز له';
  static const eventPrice = 'الاشتراك';
  static String paymentsCount(int n) => 'المدفوعات ($n)';
  static const tapAgainForAllBooked = 'دوس عليها تاني عشان ترجع لكل الحاجزين';
  static const tapToFilter = 'دوس على حالة عشان تشوف أصحابها';
  static const payAction = 'سجّل دفعة';
  static const startPayAction = 'سجّل أول دفعة';
  static String payAllLeft(String amount) => 'الباقي كله ($amount)';
  static String payHalf(String amount) => 'النص ($amount)';
  static String leftOnThem(String amount) => 'الباقي عليه $amount ج.م';
  static const allPaidCheer = 'دفع الاشتراك كله، شكرًا! 🎉';
  static const nobodyBooked = 'لسه محدش حجز';
  static String costEach(String amount) => 'الاشتراك $amount ج.م';
  static String ofAmount(String amount) => 'من $amount ج.م';
  static String leftShort(String amount) => 'باقي $amount';
  static String paidAndLeft(String paid, String left) =>
      'دفع\u00A0$paid  •  باقي\u00A0$left';
  static String fromBooked(int n) => 'من $n حاجزين';
  static const unknownClass = 'فصل غير معروف';
  static String classHeading(String name) =>
      name.startsWith('فصل') ? name : 'فصل $name';

  // ---------------------------------------------------------------- settings
  static const settingsTitle = 'الإعدادات';
  static const account = 'الحساب';
  static const version = 'الإصدار';
  static const changePassword = 'تغيير كلمة المرور';
  static const currentPassword = 'كلمة المرور الحالية';
  static const currentPasswordRequired = 'كلمة المرور الحالية مطلوبة';
  static const newPasswordRequired = 'كلمة المرور الجديدة مطلوبة';
  static const confirmNewPasswordRequired = 'تأكيد كلمة المرور الجديدة مطلوب';
  // ---- UI polish: labels, tooltips
  static const pillChildren = 'مخدومين';

  // ── المزيد ────────────────────────────────────────────────────────────────
  static const moreFollowUp = 'المتابعة';
  static const moreReportsExcel = 'التقارير والإكسل';
  static const moreService = 'الخدمة';
  static const moreAdmin = 'الإدارة';
  static const moreApp = 'التطبيق';
  static const whatsNewTitle = 'جديد في سبتاوية';
  static String versionLabel(String version, int build) =>
      'الإصدار $version ($build)';
  static const showPassword = 'إظهار كلمة المرور';
  static const hidePassword = 'إخفاء كلمة المرور';
  static const clearSearch = 'مسح البحث';
  static const call = 'اتصال';
  static const whatsapp = 'رسالة واتساب';
  static String whatsappTo(String who) => 'واتساب $who';
  static const whatsappBirthday = 'تهنئة بواتساب';
  static const copyNumber = 'نسخ الرقم';
  static const locationTitle = 'الموقع على الخريطة';
  static const locationAddPrompt = 'أضف موقع بيت المخدوم على الخريطة';
  static const locationOpen = 'عرض على الخريطة';
  static const locationDirections = 'اتجاهات للوصول';
  static const locationClear = 'مسح الموقع';
  static const locationPasteLabel = 'ألصق رابط الموقع أو الإحداثيات';
  static const locationUseCurrent = 'استخدم موقعي الحالي';
  static const locationLocating = 'جارٍ تحديد موقعك...';
  static const locationNotRecognised =
      'مش قادرين نقرا الموقع من النص ده. ألصق رابط من خرائط جوجل أو الإحداثيات '
      '(مثال: 30.0561, 31.3416).';
  static const locationShortLink =
      'مش قادرين نفتح الرابط المختصر دلوقتي. جرّب تاني بعد شوية، أو انسخ الرابط '
      'الكامل أو الإحداثيات من خرائط جوجل.';
  static const locationNamedPlace =
      'الرابط ده لمكان معروف بالاسم أو العنوان، ومفيهوش نقطة دقيقة لبيت '
      'المخدوم. افتحه في خرائط جوجل، واضغط مطولاً على مكان البيت بالظبط '
      'لتحط دبوس، وشارك الرابط ده. أو استخدم «موقعي الحالي» وإنت قدام البيت.';
  static const locationFromPlacePage =
      'الرابط ده لمكان معروف بالاسم، فالموقع اتحدد من صفحته وممكن يكون '
      'تقريبي. اضغط «عرض على الخريطة» وتأكد إنه بيت المخدوم قبل الحفظ.';
  static const locationReadingLink = 'جارٍ قراءة الرابط...';
  static const locationClipboardEmpty =
      'مفيش حاجة منسوخة. افتح خرائط جوجل وانسخ رابط المكان الأول.';
  static const locationPasteButton = 'لصق رابط من الحافظة';
  static const locationTypeInstead = 'أو اكتب الرابط أو الإحداثيات';
  static const locationAtHomeTitle = 'إنت عند بيت المخدوم دلوقتي؟';
  static const locationAtHomeBody = 'هنسجّل مكانك الحالي كموقع البيت.';
  static const locationAtHomeConfirm = 'أيوه، أنا هناك';
  static const locationHelp = 'إزاي؟';
  static const locationHelpTitle = 'إزاي تجيب رابط الموقع';
  static const locationChange = 'تغيير';
  static const locationHowTo =
      'من خرائط جوجل: اضغط على المكان، ثم شارك، ثم انسخ الرابط المختصر، وارجع هنا';
  static const locationEdit = 'تعديل الموقع';
  static const locationSave = 'حفظ الموقع';
  static const locationSaved = 'تم حفظ الموقع';
  static String locationWeakFix(int meters) =>
      'دقة الموقع ضعيفة (حوالي $meters متر). الأفضل تقف بره المبنى وتجرّب تاني.';
  static const locationOutsideEgypt =
      'الموقع ده خارج مصر. اتأكد إنه الرابط الصح.';
  static const locationServiceOff =
      'خدمة الموقع مقفولة في التليفون. افتحها وجرّب تاني.';
  static const locationDenied = 'مفيش إذن للوصول لموقعك. وافق عليه وجرّب تاني.';
  static const locationDeniedForever =
      'إذن الموقع مرفوض. فعّله من إعدادات التطبيق في التليفون.';
  static const locationTimeout =
      'ما قدرناش نحدد موقعك. اتأكد إنك في مكان مفتوح وجرّب تاني.';
  static const locationFailed = 'تعذّر تحديد الموقع.';
  static const numberCopied = 'تم نسخ الرقم';
  static const clearField = 'مسح';
  static const noPhoneNumber = 'مفيش رقم';

  // ── Duplicate child warning ────────────────────────────────────────────────
  static const similarTitle = 'يمكن الطفل ده متسجل قبل كده';
  static const similarBody =
      'لقينا طفل شبهه في البيانات. اتأكد إنه مش نفس الطفل قبل ما تضيفه.';
  static const similarSaveAnyway = 'حفظ على أي حال';
  static const similarBack = 'رجوع';
  static const similarOpen = 'فتح الملف';
  static const similarInactive = 'غير نشط';
  static String similarReason(String reason) => switch (reason) {
        'same_name' => 'نفس الاسم',
        'same_first_and_father' => 'نفس الاسم الأول واسم الأب',
        _ => 'نفس الاسم الأول ونفس رقم التليفون',
      };
  static String similarRow(String name, String className) =>
      'يشبه: $name ($className)';
  static const similarSkipRow = 'لا تضف';
  static String similarImportWarning(int n) =>
      'تنبيه: $n ${n == 1 ? 'صف يشبه طفلًا مسجلًا' : 'صفوف تشبه أطفالًا مسجلين'}';

  // ── Announcements ──────────────────────────────────────────────────────────
  static const announcementsTitle = 'الإعلانات';
  static const announcementsMoreTitle = 'رسائل وأخبار للخدام';
  static const newAnnouncement = 'إعلان جديد';
  static const noAnnouncements = 'مفيش إعلانات';
  static const noAnnouncementsBody =
      'اكتب إعلانًا يوصل للخدام في الجرس وكإشعار على التليفون.';
  static const announcementTitleLabel = 'العنوان';
  static const announcementBodyLabel = 'نص الإعلان';
  static const announcementAudience = 'يوصل لمين؟';
  static const audienceAll = 'كل الخدام';
  static const audienceServants = 'خدام الفصول';
  static const audienceGeneral = 'الخدام العامين';
  static const audiencePeople = 'خدام بالاسم';
  static const audienceBoys = 'خدام الولاد';
  static const audienceGirls = 'خدام البنات';
  static const audienceAllHint = 'كل الحسابات النشطة';
  static const audienceServantsHint = 'الخدام والخادمات من غير العامين';
  static const audienceGeneralHint = 'الخدام العامين بس';
  static const audienceBoysHint = 'الرجالة، حسب النوع المسجّل في الحساب';
  static const audienceGirlsHint = 'السيدات، حسب النوع المسجّل في الحساب';
  static const audienceClassesHint = 'خدام الفصول اللي تختارها';
  static const audiencePeopleHint = 'تختارهم واحد واحد';
  static const includeGeneral = 'معاهم الخدام العامين';
  static String withGeneral(String audience) =>
      '$audience ومعاهم الخدام العامين';
  static const announcementMessageSection = 'الرسالة';
  static String announcementGoesTo(String audience) => 'هيوصل لـ: $audience';
  static const pickerAll = 'الكل';
  static const pickerSelectAll = 'اختار الكل';
  static const pickerClear = 'امسح الاختيار';
  static const unreadTab = 'لسه';
  static const readTab = 'قرأوه';
  static const everyoneRead = 'الكل قرأ الإعلان';
  static const nobodyRead = 'لسه محدش قرأه';
  static const announcementOptions = 'خيارات الإعلان';
  static const pickPeople = 'اختار الخدام';
  static const pickPeopleFirst = 'اختار خادم واحد على الأقل';
  static const searchServants = 'دوّر بالاسم';
  static String peopleChosen(int n) => 'اخترت $n';
  static const peopleDone = 'تمام';
  static const noServantMatch = 'مفيش خادم بالاسم ده';
  static String andOthers(int n) => 'و$n غيرهم';
  static const audienceClasses = 'فصول محددة';
  static const pickClassesFirst = 'اختر فصلًا واحدًا على الأقل';
  static const sendAnnouncement = 'إرسال الإعلان';
  static String confirmSendAnnouncement(String audience) =>
      'هيوصل الإعلان لـ: $audience، في الجرس وكإشعار. متأكد؟';
  static String announcementSent(int n) => 'اتبعت لـ $n';
  static const announcementNeedsConnection =
      'إرسال الإعلان محتاج إنترنت. اتصل وجرّب تاني.';
  static String readOf(int read, int total) => 'قرأه $read من $total';
  static const notReadYet = 'لسه ما قراش';
  static const readAt = 'قرأه';
  static const remindOnWhatsApp = 'تذكير على واتساب';
  static String announcementReminder(String first, String title) =>
      'سلام ونعمة يا $first، فيه إعلان جديد في تطبيق سبتاوية: «$title». '
      'افتحه من الجرس لما يكون عندك وقت. ربنا يبارك خدمتك.';
  static const announcement = 'إعلان';
  static const deleteAnnouncement = 'حذف الإعلان';
  static const confirmDeleteAnnouncement =
      'هيتشال الإعلان من عند كل اللي وصلهم. متأكد؟';
  static const requiredField = 'مطلوب';

  // ── Who is coming to an event ──────────────────────────────────────────────
  static const rsvpTitle = 'جاي معانا؟';
  static const rsvpForServants = 'للخدام';
  static const rsvpClosedTitle = 'مين خدام معانا';
  static const rsvpWho = 'مين جاي؟';
  static const rsvpAsk = 'اسأل الخدام';
  static const rsvpAskClass = 'اسأل خدام فصلي';
  static const rsvpAskAgain = 'فكّر اللي ما ردوش';
  static String rsvpAskedNote(String since, int waiting) => waiting == 0
      ? 'سألت $since، والكل رد 👏'
      : 'سألت $since • لسه $waiting ما ردوش';
  static const rsvpPickAnswer = 'اختار ردك بضغطة';
  static String rsvpYourAnswer(String choice) => 'ردك: «$choice» • تقدر تغيّره';
  static const rsvpClosedNote = 'اليوم عدّى والردود اتقفلت';
  static const rsvpMe = 'إنت';
  static String rsvpStat(String label, int n) => '$label $n';
  static const rsvpMyClass = 'خدام فصلك';
  static const rsvpAllServants = 'كل الخدام';
  static const rsvpNoAnswer = 'لسه ما ردوش';
  static const rsvpNoClass = 'من غير فصل';
  static String rsvpAsked(int n) =>
      n == 0 ? 'مفيش حد محتاج يتسأل دلوقتي' : 'اتبعت السؤال لـ $n';

  // ── Announcement questions ─────────────────────────────────────────────────
  static const pollSection = 'إضافة سؤال';
  static const pollAboutAnything =
      'اسأل عن أي حاجة: العنوان ونص الإعلان هما السؤال، وهنا بتختار شكل الرد.';
  static const pollTapToAnswer = 'اضغط على ردك';
  static const pollAnswered = 'ردك اتسجل، وتقدر تغيّره';
  static const pollNone = 'من غير سؤال';
  static const pollRsvp = 'تأكيد حضور';
  static const pollCustom = 'اختيارات من عندك';
  static const rsvpChoices = ['جاي', 'مش جاي', 'لسه مش عارف'];
  static String pollChoice(int n) => 'الاختيار $n';
  static const pollAddChoice = 'اختيار كمان';
  static const pollRemoveChoice = 'شيل الاختيار';
  static const pollMulti = 'يقدروا يختاروا أكتر من رد';
  static const pollMultiHint = 'لو مقفولة، كل واحد يختار رد واحد بس';
  static const pollCloses = 'الردود تتقفل';
  static const pollNeverCloses = 'من غير ميعاد';
  static const pollNeedsChoices = 'اكتب اختيارين على الأقل';
  static const pollRepeated = 'فيه اختيار متكرر';
  static const pollClosesInPast = 'ميعاد قفل الردود لازم يكون لسه جاي';
  static const pollClosed = 'الردود اتقفلت';
  static String pollOpenUntil(String when) => 'تقدر تغيّر ردك لحد $when';
  static const pollOpen = 'تقدر تغيّر ردك في أي وقت';
  static const pollTapMany = 'تقدر تختار أكتر من واحد';
  static const pollNeedsConnection = 'الرد محتاج إنترنت. اتصل وجرّب تاني.';
  static const pollLoadFailed = 'السؤال ما اتحمّلش. افتح الإعلان تاني.';
  static const answersTab = 'الردود';
  static String notAnswered(int n) => 'لسه ما ردوش ($n)';
  static const everyoneAnswered = 'الكل رد';
  static const nobodyChose = 'محدش اختاره لسه';
  static const remindUnanswered = 'فكّرهم بإشعار';
  static String reminded(int n) =>
      n == 0 ? 'اتفكّروا كلهم النهارده قبل كده' : 'اتبعت تذكير لـ $n';
  static String answeredOf(int n, int total) => 'رد $n من $total';

  /// One choice and how many chose it, on the sent announcement's card.
  static String optionCount(String option, int n) => '$option: $n';

  // ── Parent messages ────────────────────────────────────────────────────────
  static const parentMessages = 'رسالة للأهالي';
  static const newMessage = 'رسالة جديدة';
  static const messageText = 'نص الرسالة';
  static const messageTagsHint = 'اضغط لإضافة: ';
  static String messagesSent(int sent, int total) => 'اتبعت $sent من $total';
  static const openNext = 'افتح التالي';
  static const allMessagesSent = 'اتبعتت كل الرسائل';
  static const familiesNoNumber = 'بدون رقم واتساب';
  static const messagePreview = 'شكل الرسالة';
  static const writeMessageFirst = 'اكتب الرسالة الأول';
  static const noChildrenToMessage = 'مفيش أطفال في القائمة دي';
  static String messageFamilies(int n) => '$n ${n == 1 ? 'أسرة' : 'أسر'}';

  // ── Class health ───────────────────────────────────────────────────────────
  static const healthServants = 'الخدام';
  static const healthChildren = 'الأطفال النشطين';
  static const healthTaken = 'سبوت اتسجّل حضورها';
  static const healthPresent = 'نسبة الحضور';
  static const healthPrep = 'التحضيرات اللي اتبعتت';
  static const healthFollowUp = 'الغايبين اللي اتسأل عليهم';
  static String outOf(int a, int b) => '$a من $b';
  static const healthGood = 'ماشي كويس';
  static const healthToFollow = 'ممكن أحسن';
  static const healthNeedsSupport = 'محتاج دعم';
  static const healthFrom = 'الدرجة محسوبة من الأربع حاجات دي:';
  static const healthNoAbsent = 'مفيش غياب متكرر';
  static const openClass = 'فتح الفصل';

  // ── Lesson materials ───────────────────────────────────────────────────────
  static const materialsTitle = 'وسائل الإيضاح';
  static const materialsLink = 'وسائل الإيضاح';
  static String gradeLabel(int grade) => 'صف $grade';
  static const noMaterials =
      'لسه مفيش مواد للدرس ده. لو عندك فيديو أو صورة أو ملف ساعدك، ضيفه هنا لباقي الخدام.';
  static const allGrades = 'لكل الصفوف';
  static const forAllGrades = 'لكل الصفوف في نفس الأسبوع';
  static const addMaterial = 'إضافة رابط أو ملف';
  static const deleteMaterial = 'حذف المادة';
  static const materialAdded = 'تمت الإضافة';
  static const materialLink = 'رابط';
  static const materialFile = 'ملف';
  static const materialTitle = 'الاسم';
  static const materialUrl = 'الرابط';
  static const materialBadUrl = 'اكتب رابط يبدأ بـ https://';
  static const picture = 'صورة';
  static const pickFileFirst = 'اختر الملف الأول';
  // «وسائل الإيضاح» of an activity's prep.
  static const prepAidsFromManager = 'من أمين الخدمة';
  static const prepAidsFromServant = 'من الخادم';
  static const prepAidAdd = 'إضافة وسيلة إيضاح';
  static const prepAidAddHint = 'لينك أو ملف PDF أو صورة';
  static const prepAidRemove = 'حذف وسيلة الإيضاح';
  static const prepAidsDraftHint =
      'مرجع أو صورة أو فيديو يساعد الخادم (اختياري)';
  static String prepAidsUploadFailed(int n) => n == 1
      ? 'الطلب اتبعت، بس وسيلة إيضاح ما اترفعتش: ضيفها من الطلب'
      : 'الطلب اتبعت، بس $n وسائل إيضاح ما اترفعوش: ضيفهم من الطلب';
  static String prepAidsCount(int n) => n == 1 ? 'وسيلة' : '$n وسائل';
  static const materialUnavailable = 'الملف مش متاح دلوقتي';
  static const sharedPrepsTitle = 'تحضيرات مميزة';
  static const prepFile = 'ملف';
  static const sharePrep = 'مشاركة كمثال لخدام نفس الصف';
  static const sharePrepHint =
      'هيظهر التحضير ده تحت «وسائل الإيضاح» لنفس الدرس عند كل الخدام.';
  static const sharePrepNoLesson = 'السبت ده ماكانش فيه درس، فمينفعش يتشارك.';
  static const sharePrepNeedsAccept = 'اقبل التحضير الأول عشان تقدر تشاركه.';
  static const prepShared = 'تمت المشاركة';
  static const prepsInboxTitle = 'التحضيرات';
  static const prepsReviewed = 'اتراجعت';
  static String prepsPendingChip(int n) => 'قيد المراجعة ($n)';
  static String reviewAllInRow(int n) => 'راجع ورا بعض ($n)';
  static String prepPosition(int i, int n) => '$i من $n';
  static const skip = 'تخطي';
  static const prepsAllReviewed = 'خلصت المراجعة';
  static const noPendingPreps = 'مفيش تحضيرات مستنية مراجعة 👌';
  static const noReviewedPreps = 'لسه مفيش تحضيرات اتراجعت';
  static String prepFilesCount(int n) => n == 1
      ? 'ملف واحد'
      : n == 2
          ? 'ملفين'
          : n <= 10
              ? '$n ملفات'
              : '$n ملف';
  static const prepUnshared = 'اتشال من المشاركة';

  // ---- Excel reports: plain-language headings and the «اقرأني» sheet
  static const xlsExportedOn = 'تاريخ التصدير';
  static const xlsLevel = 'المستوى';
  static const xlsLevelExcellent = 'ممتاز';
  static const xlsLevelGood = 'جيد';
  static const xlsLevelFollowUp = 'محتاج متابعة';
  static const xlsAttended = 'حضر كام سبت';
  static const xlsHeld = 'من أصل (عدد السبوت)';
  static const xlsMissed = 'غاب كام سبت';
  static const xlsAttendancePct = 'نسبة الحضور %';
  static const xlsPoints = 'الطايوهات';
  static const xlsHowToRead = 'اقرأني';
  static const xlsServantName = 'اسم الخادم';
  static const xlsServantTotal = 'مجموع الممارسات الروحية';
  static const xlsCame = 'حضر';
  static const xlsAbsent = 'غاب';
  static String xlsCount(int n) => 'العدد: $n';
  static String xlsAverage(num pct) => 'متوسط الحضور: ${pct.round()}%';
  static String xlsBest(String name, num pct) =>
      'الأفضل حضورًا: $name (${pct.round()}%)';
  static String xlsNeedFollowUp(List<String> names) => names.isEmpty
      ? 'محتاجين متابعة (أقل من 50%): مفيش 👌'
      : 'محتاجين متابعة (أقل من 50%): '
          '${names.length > 8 ? '${names.take(8).join('، ')} و${names.length - 8} آخرين' : names.join('، ')}';
  static const xlsLegendLevels =
      'المستوى: ممتاز = 75% أو أكتر • جيد = من 50% لـ 74% • محتاج متابعة = أقل من 50%';
  static const xlsLegendColors =
      'الألوان: أخضر = ممتاز • أصفر = جيد • أحمر = محتاج متابعة • الذهبي والفضي والبرونزي = أول ٣ في الترتيب';
  static const xlsLegendPct =
      'نسبة الحضور = عدد السبوت اللي حضرها ÷ عدد السبوت اللي اتعملت لحد دلوقتي';
  static const xlsLegendPoints =
      'الطايوهات = نقاط الحضور (مدارس الأحد وعشية وقداس واعتراف) + نقاط الأوسمة';
  static const xlsLegendRank =
      'الترتيب = الأكتر طايوهات أولًا، ولو اتساووا يبقى الأعلى حضورًا. الترتيب بيبدأ من 1 في كل فصل';
  static const xlsLegendRankAll =
      'الترتيب = الأكتر طايوهات أولًا، ولو اتساووا يبقى الأعلى حضورًا. أول صفحة الترتيب على كل الفصول، وفي صفحة كل فصل بيبدأ من 1';
  static const xlsLegendFilter =
      'تقدر تفلتر أو ترتب أي عمود بالسهم اللي جنب العنوان';
  static String xlsOutOf(String what, int count) => '$what (من $count)';

  /// A practice of the yearly servants' report, on two lines: how many times,
  /// and the percentage of what is expected ([pct] null: nothing is).
  static String xlsPractice(int count, num? pct) => <String>[
        'عدد المرات: $count',
        if (pct != null) 'النسبة المئوية: ${pct.round()}%',
      ].join('\n');
  static String xlsCommitmentAverage(num pct) =>
      'متوسط الالتزام: ${pct.round()}%';
  static const xlsServantCommitmentMeaning =
      'متوسط الالتزام = نسب مدارس الأحد واجتماع الخدمة والافتقاد، مجموعة ÷ 3. '
      'مثال: 100% و50% و30% = 180 ÷ 3 = 60%';
  static String xlsServantExpected(int saturdays, int months) =>
      'المطلوب للـ 100%: مدارس الأحد والاجتماع كل سبت ($saturdays)، '
      'والافتقاد والاعتراف مرة كل شهر ($months). الاعتراف والتحضير ليهم نسبتهم لوحدهم ومش محسوبين في المتوسط';

  // ── الخادم المتابع ──────────────────────────────────────────────────────
  static const followServant = 'الخادم المتابع';
  static const followNone = 'من غير خادم';
  static const followYou = 'أنت';
  static const followAll = 'الفصل كله';
  static const followEmptyHere = 'مفيش حد في القايمة دي';
  static const followEmptyHereBody = 'جرّب قايمة خادم تاني.';

  /// One name for the follow-up screen, wherever it is reached from.
  static const followThisWeek = absenceFollowUp;
  static const followMine = 'أنا';
  static const followLongAbsent = 'غابوا سبتين أو أكتر';
  static const followLastSaturday = 'غابوا السبت اللي فات';
  static const followDone = 'اتفتقدوا';
  static const followAgain = 'سجّل افتقاد تاني';
  static const followLastContact = 'آخر افتقاد';
  static const followPresent = 'مش غايبين';
  static String followSaturdays(int n) => '$n سبوت';
  static const followThisWeekHint = 'غابوا ولسه ما اتفتقدوش';
  static const followKidsTitle = 'متابعة المخدومين';
  static const kindAbsent = attnAbsence;
  static const kindDeclining = attnDeclining;
  static const followDecliningTitle = 'حضورهم في تراجع';
  static const followMissingTitle = 'بياناتهم ناقصة';
  static const fillInfo = 'كمّل البيانات';
  static String decliningChip(int before, int now) =>
      'في تراجع: من $before% لـ $now%';
  static const checkedOn = 'اطمنت عليه';
  static String missingChip(String field) => 'ناقص: $field';
  static String followByChip(String name) => 'بيفتقده: $name';
  static const followWho = 'توزيع الافتقاد';
  static const followWeekly = 'بيتوزع من جديد كل سبت، على غياب الأسبوع بس.';
  static String followProgress(int done, int total) => 'تم $done من $total';
  static const followNobodyYet = 'لسه ماخدش حد';
  static String followSplitCount(int n) =>
      n == 1 ? 'وزّع الغايب على الخدام' : 'وزّع الـ $n بالتساوي على الخدام';
  static const followAllDone = 'تمام';
  static String followDue(int n) => '$n للافتقاد';
  static const followSplitEvenly = 'وزّع بالتساوي';
  static const followSplitPreview = 'معاينة التوزيع';
  static const followSplitHint =
      'لغياب الأسبوع ده اللي لسه من غير خادم بس، متوزعين عشوائي بالتساوي وبيتغيروا كل أسبوع.';
  static const followPick = 'اختار الخادم المتابع';
  static const followChange = 'تغيير';
  static String followChildren(int n) => n == 1
      ? 'مخدوم واحد'
      : n <= 10
          ? '$n مخدومين'
          : '$n مخدوم';

  // جدول مهام السبت
  static const dutyTitle = 'توزيع خدمة السبت';
  static const dutyFill = 'وزّع السبوت الجاية';
  static const dutyFilled = 'الجدول اتملى لـ ٨ سبوت';
  static const dutyNextSaturdays = 'السبوت الجاية';
  static const dutyBreak = 'إجازة أو نشاط — مفيش جدول';
  static const dutyNoSaturdays = 'مفيش سبوت جاية في السنة دي';
  static const dutyNoJobs = 'مفيش مهام لسه';
  static const dutyNotFilled = 'لسه ما اتملاش';
  static const dutyNobody = 'مفيش حد';
  static const dutyPickServants = '+ اختار خدام';
  static String dutyUnassigned(int n) => switch (n) {
        1 => 'مهمة واحدة لسه من غير خدام',
        2 => 'مهمتين لسه من غير خدام',
        <= 10 => '$n مهام لسه من غير خدام',
        _ => '$n مهمة لسه من غير خدام',
      };
  static const dutyManage = 'المهام والخدام';
  static const dutyManageHint = 'ضيف مهمة أو غيّر مين بيخدم فيها';
  static const dutySearchServant = 'دوّر على خادم';
  static String dutyAddPicked(int n) => 'إضافة ($n)';
  static const dutyEdited = 'اتغيّر بالإيد';
  static const dutyPickHint = 'غيّر الاسم للسبت ده بس. الدور بيكمل عادي بعده.';
  static const dutyTheirTurn = 'صاحب الدور';
  static const dutyJobs = 'مهام السبت';
  static const dutyAddJob = 'مهمة جديدة';
  static const dutyNoMembers = 'لسه مفيش خدام';
  static const dutyJobName = 'اسم المهمة';
  static const dutyNameRequired = 'اكتب اسم المهمة.';
  static const dutyWholeService = 'الخدمة كلها';
  static const dutyOneClass = 'فصل واحد';
  static const dutyPickClass = 'اختار الفصل';
  static const dutyMembers = 'الخدام بالدور';
  static const dutyAddServant = 'إضافة خادم';
  static const dutyDeleteJob = 'حذف المهمة';
  static const dutyDeleteJobBody =
      'هتتشال من الجدول من النهارده. السبوت اللي فاتت بتفضل في السجل.';
  static const prepShort = 'التحضير';
  static const dutyShort = 'المهام';
  static const dutyHistory = 'السبوت اللي فاتت';
  static const dutyNoHistory = 'لسه مفيش سبوت فاتت';
  static const dutyYourTurn = 'دورك السبت ده';
  static String dutyThisSaturday(String day) => 'السبت ده — $day';
}
