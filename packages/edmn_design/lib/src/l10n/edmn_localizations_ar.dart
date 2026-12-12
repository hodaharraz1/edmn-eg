// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'edmn_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class EdmnLocalizationsAr extends EdmnLocalizations {
  EdmnLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appNameCustomer => 'أضمن';

  @override
  String get appNameAdmin => 'أضمن — الإدارة';

  @override
  String get retry => 'حاول تاني';

  @override
  String get cancel => 'إلغاء';

  @override
  String get confirm => 'تأكيد';

  @override
  String get signIn => 'تسجيل الدخول';

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get identifierLabel => 'البريد الإلكتروني أو رقم الموبايل';

  @override
  String get passwordLabel => 'كلمة المرور';

  @override
  String get fieldRequired => 'الحقل ده مطلوب';

  @override
  String get home => 'الرئيسية';

  @override
  String get categories => 'الأقسام';

  @override
  String get searchHint => 'ابحث عن منتج';

  @override
  String get noResults => 'مفيش نتائج';

  @override
  String get inStock => 'متوفر';

  @override
  String get outOfStock => 'غير متوفر';

  @override
  String get account => 'حسابي';

  @override
  String get devices => 'الأجهزة المسجّل دخولها';

  @override
  String get thisDevice => 'الجهاز ده';

  @override
  String get signOutDevice => 'خروج من الجهاز ده';

  @override
  String get signOutOtherDevices => 'خروج من كل الأجهزة التانية';

  @override
  String signedOutOthers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم الخروج من $count جهاز',
      many: 'تم الخروج من $count جهاز',
      few: 'تم الخروج من $count أجهزة',
      two: 'تم الخروج من جهازين',
      one: 'تم الخروج من جهاز واحد',
      zero: 'مفيش أجهزة تانية',
    );
    return '$_temp0';
  }

  @override
  String get testMoneyBanner =>
      'وضع تجريبي: المدفوعات تجريبية ولا يتم تحويل أموال حقيقية';

  @override
  String get updateRequiredTitle => 'تحديث مطلوب';

  @override
  String get updateRequiredBody =>
      'النسخة دي من التطبيق قديمة. حدّث التطبيق علشان تكمل.';

  @override
  String get mfaTitle => 'التحقق بخطوتين';

  @override
  String get mfaEnterCode => 'اكتب الرمز المكوّن من 6 أرقام من تطبيق المصادقة';

  @override
  String get mfaEnrollHint =>
      'أضف الحساب ده في تطبيق المصادقة باستخدام المفتاح التالي، وبعدين اكتب الرمز';

  @override
  String get verify => 'تحقق';

  @override
  String get permissions => 'الصلاحيات';

  @override
  String get language => 'اللغة';

  @override
  String get errorValidation => 'راجع البيانات اللي كتبتها';

  @override
  String get errorUnauthenticated =>
      'انتهت الجلسة أو بيانات الدخول غير صحيحة. سجّل الدخول تاني';

  @override
  String get errorForbidden => 'مش مسموح لك تعمل الإجراء ده';

  @override
  String get errorNotFound => 'مش لاقيين اللي بتدور عليه';

  @override
  String get errorConflict => 'حصل تعارض. حدّث الصفحة وحاول تاني';

  @override
  String get errorInvalidState => 'الإجراء ده مش متاح في الحالة الحالية';

  @override
  String get errorInsufficientStock => 'الكمية المطلوبة مش متوفرة';

  @override
  String get errorInsufficientBalance => 'الرصيد غير كافٍ';

  @override
  String get errorRateLimited => 'محاولات كتير. استنى شوية وجرّب تاني';

  @override
  String get errorMfaRequired => 'لازم تكمّل التحقق بخطوتين';

  @override
  String get errorStepUpRequired => 'أكّد هويتك برمز التحقق قبل الإجراء ده';

  @override
  String get errorIdentityRequired => 'لازم توثّق هويتك الأول';

  @override
  String get errorSellerRequired => 'الإجراء ده للبائعين بس';

  @override
  String get errorIdempotency => 'الطلب ده بيتنفّذ أو اتنفّذ قبل كده';

  @override
  String get errorInternal => 'حصلت مشكلة غير متوقعة. جرّب تاني';

  @override
  String errorReference(String reference) {
    return 'رقم المرجع: $reference';
  }

  @override
  String get errorNetwork => 'مفيش اتصال بالإنترنت. اتأكد من الشبكة وجرّب تاني';

  @override
  String get errorUnknown => 'حصلت مشكلة. جرّب تاني';

  @override
  String get loading => 'جاري التحميل…';

  @override
  String get loadMore => 'عرض المزيد';

  @override
  String get stateOfflineTitle => 'مفيش اتصال بالإنترنت';

  @override
  String get stateSessionExpiredTitle => 'انتهت جلستك';

  @override
  String get stateNoPermissionTitle => 'مش مسموح لك تشوف الصفحة دي';

  @override
  String get stateNotFoundTitle => 'مش موجود';

  @override
  String get stateErrorTitle => 'حصلت مشكلة';

  @override
  String get marketLabel => 'ماركت';

  @override
  String get appTagline => 'تسوق بأمان\nوضمان حقيقي';

  @override
  String get onboardingShopTitle => 'تسوق بأمان\nوضمان حقيقي';

  @override
  String get onboardingProtectTitle => 'فلوسك محفوظة\nلحد ما تستلم';

  @override
  String get onboardingDealTitle => 'أضمن صفقة\nلأي بيع وشراء';

  @override
  String get startNow => 'ابدأ الآن';

  @override
  String get skip => 'تخطي';

  @override
  String get next => 'التالي';

  @override
  String get haveAccount => 'لديك حساب بالفعل؟';

  @override
  String get welcomeTitle => 'مرحباً بك في أضمن ماركت';

  @override
  String get welcomeSubtitle =>
      'سجّل دخولك لمتابعة التسوق\nوإدارة طلباتك بسهولة';

  @override
  String get phoneHint => 'رقم الهاتف أو البريد';

  @override
  String get forgotPassword => 'نسيت كلمة المرور؟';

  @override
  String get or => 'أو';

  @override
  String get noAccount => 'ليس لديك حساب؟';

  @override
  String get createAccount => 'إنشاء حساب جديد';

  @override
  String get registerTitle => 'إنشاء حساب';

  @override
  String get fullNameHint => 'الاسم بالكامل';

  @override
  String get phoneOnlyHint => 'رقم الموبايل (01xxxxxxxxx)';

  @override
  String get emailOptionalHint => 'البريد الإلكتروني';

  @override
  String get newPasswordHint => 'كلمة المرور (8 حروف على الأقل)';

  @override
  String get acceptTerms =>
      'بإنشاء الحساب أنت موافق على الشروط وسياسة الخصوصية';

  @override
  String get invalidPhone => 'رقم موبايل مصري غير صحيح';

  @override
  String get passwordTooShort => 'كلمة المرور لازم تكون 8 حروف على الأقل';

  @override
  String get nameTooShort => 'اكتب اسمك بالكامل';

  @override
  String get forgotTitle => 'استعادة كلمة المرور';

  @override
  String get forgotBody =>
      'اكتب رقم موبايلك أو بريدك، وهنبعتلك رابط تغيير كلمة المرور لو الحساب موجود.';

  @override
  String get sendResetLink => 'إرسال الرابط';

  @override
  String get resetLinkSent =>
      'لو الحساب موجود، هيوصلك رابط تغيير كلمة المرور خلال دقائق.';

  @override
  String get verifyTitle => 'تأكيد الحساب';

  @override
  String get verifyPhoneBody => 'بعتنالك كود من 6 أرقام على رقمك. اكتبه هنا.';

  @override
  String get verifyEmailBody => 'بعتنالك كود من 6 أرقام على بريدك. اكتبه هنا.';

  @override
  String get codeHint => 'الكود (6 أرقام)';

  @override
  String get resendCode => 'إعادة إرسال الكود';

  @override
  String resendIn(int seconds) {
    return 'إعادة الإرسال بعد $seconds ث';
  }

  @override
  String get codeSent => 'تم إرسال الكود';

  @override
  String get verified => 'تم التأكيد';

  @override
  String get verifyPhone => 'تأكيد رقم الموبايل';

  @override
  String get verifyEmail => 'تأكيد البريد الإلكتروني';

  @override
  String get notVerified => 'غير مؤكد';

  @override
  String get signOutConfirm => 'عايز تسجل خروج من الجهاز ده؟';

  @override
  String get continueAsGuest => 'تصفح بدون تسجيل';

  @override
  String get homeTagline => 'توصيل سريع وآمن';

  @override
  String get shopSafeBadge => 'تسوق بأمان\nوضمان حقيقي';

  @override
  String get searchProductsHint => 'ابحث عن منتج أو متجر أو علامة تجارية';

  @override
  String get searchCategoryHint => 'ابحث عن قسم أو منتج';

  @override
  String get featuredProducts => 'منتجات مميزة';

  @override
  String get latestProducts => 'أحدث المنتجات';

  @override
  String get seeAll => 'عرض الكل';

  @override
  String get add => 'أضف';

  @override
  String get addToCart => 'أضف إلى السلة';

  @override
  String get addedToCart => 'اتضاف للسلة';

  @override
  String get viewCart => 'شوف السلة';

  @override
  String get buyNow => 'اشتري دلوقتي';

  @override
  String get protectedDealBannerTitle => 'أضمن صفقة';

  @override
  String get protectedDealBannerBody => 'تسوق بأمان وضمان حقيقي';

  @override
  String get shopNow => 'تسوق الآن';

  @override
  String get selectGovernorate => 'اختار المحافظة';

  @override
  String get deliverTo => 'التوصيل إلى';

  @override
  String get productTitle => 'المنتج';

  @override
  String brandLabel(Object name) {
    return 'العلامة التجارية: $name';
  }

  @override
  String soldBy(Object name) {
    return 'البائع: $name';
  }

  @override
  String get verifiedSeller => 'بائع موثّق';

  @override
  String get available => 'متوفر';

  @override
  String get unavailable => 'غير متوفر';

  @override
  String get productDescription => 'وصف المنتج';

  @override
  String get specifications => 'المواصفات';

  @override
  String get conditionNew => 'جديد';

  @override
  String get conditionUsed => 'مستعمل';

  @override
  String get conditionNotes => 'حالة المنتج';

  @override
  String get defects => 'العيوب';

  @override
  String get includedAccessories => 'الملحقات';

  @override
  String get warranty => 'الضمان';

  @override
  String get returnPolicy => 'سياسة الاسترجاع';

  @override
  String processingDays(int days) {
    return 'التجهيز خلال $days يوم';
  }

  @override
  String get reviews => 'التقييمات';

  @override
  String get noReviews => 'لسه مفيش تقييمات';

  @override
  String get chooseVariant => 'اختار النوع';

  @override
  String get share => 'مشاركة';

  @override
  String get sortBy => 'ترتيب';

  @override
  String get sortNewest => 'الأحدث';

  @override
  String get sortPriceAsc => 'السعر: من الأقل';

  @override
  String get sortPriceDesc => 'السعر: من الأعلى';

  @override
  String get sortRating => 'الأعلى تقييماً';

  @override
  String get filterCondition => 'الحالة';

  @override
  String get all => 'الكل';

  @override
  String get noProductsTitle => 'مفيش منتجات هنا';

  @override
  String get noProductsBody => 'جرّب كلمة تانية أو قسم تاني.';

  @override
  String get recentSearches => 'عمليات البحث الأخيرة';

  @override
  String get clear => 'مسح';

  @override
  String get searchTitle => 'البحث';

  @override
  String get subcategories => 'الأقسام الفرعية';

  @override
  String get reorder => 'إعادة الطلب';

  @override
  String get myOrders => 'طلباتي';

  @override
  String get cartTitle => 'السلة';

  @override
  String cartCount(int count) {
    return '($count منتجات)';
  }

  @override
  String get cartEmptyTitle => 'السلة فاضية';

  @override
  String get cartEmptyBody => 'ضيف منتجات من الأقسام وارجع هنا.';

  @override
  String get browseProducts => 'تصفح المنتجات';

  @override
  String get subtotal => 'الإجمالي الفرعي';

  @override
  String get shippingFee => 'رسوم التوصيل';

  @override
  String get buyerFee => 'رسوم الخدمة';

  @override
  String get codFee => 'رسوم الدفع عند الاستلام';

  @override
  String get discount => 'الخصم';

  @override
  String get couponCode => 'كود الخصم';

  @override
  String get couponHint => 'لو معاك كود خصم اكتبه هنا';

  @override
  String get applyCoupon => 'تطبيق';

  @override
  String get removeCoupon => 'إزالة';

  @override
  String couponApplied(String code) {
    return 'الكوبون $code شغال';
  }

  @override
  String get flashDeal => 'عرض فلاش';

  @override
  String flashEndsIn(String time) {
    return 'بيخلص خلال $time';
  }

  @override
  String get daysShort => 'يوم';

  @override
  String get hoursShort => 'ساعة';

  @override
  String get minutesShort => 'دقيقة';

  @override
  String flashSoldOf(String sold, String total) {
    return 'اتباع $sold من $total';
  }

  @override
  String get todaysDeals => 'عروض اليوم';

  @override
  String get availableCoupons => 'كوبونات ليك';

  @override
  String get total => 'الإجمالي';

  @override
  String get checkoutCta => 'إتمام الشراء';

  @override
  String get shippingNotPriced => 'هيتحدد بعد اختيار العنوان';

  @override
  String get noShippingToArea => 'البائع مش بيوصّل للمحافظة دي';

  @override
  String get issueUnavailable => 'غير متوفر حالياً';

  @override
  String get issueInsufficientStock => 'الكمية المطلوبة مش متوفرة';

  @override
  String issuePriceChanged(Object old) {
    return 'السعر اتغير من $old';
  }

  @override
  String get issueSellerUnavailable => 'البائع مش متاح حالياً';

  @override
  String get acknowledgePrices => 'موافق على الأسعار الجديدة';

  @override
  String get remove => 'حذف';

  @override
  String get removeFromCartConfirm => 'تحذف المنتج من السلة؟';

  @override
  String get clearCart => 'تفريغ السلة';

  @override
  String get clearCartConfirm =>
      'هتمسح كل المنتجات والكوبون من السلة. مش هتقدر ترجع في ده.';

  @override
  String get signInToCheckout => 'سجّل دخولك علشان تكمل الشراء';

  @override
  String get checkoutTitle => 'إتمام الطلب';

  @override
  String get stepAddress => 'العنوان';

  @override
  String get shippingFromStores => 'الشحن من كل متجر';

  @override
  String get freeShipping => 'شحن مجاني';

  @override
  String get stepDelivery => 'التوصيل';

  @override
  String get stepPayment => 'الدفع';

  @override
  String get stepConfirm => 'تأكيد';

  @override
  String get deliveryAddress => 'عنوان التوصيل';

  @override
  String get addAddress => 'إضافة عنوان';

  @override
  String get paymentMethod => 'طريقة الدفع';

  @override
  String get orderSummary => 'ملخص الطلب';

  @override
  String get itemsTotal => 'إجمالي المنتجات';

  @override
  String get placeOrder => 'تأكيد الطلب';

  @override
  String get continueLabel => 'متابعة';

  @override
  String paymentWindow(int hours) {
    return 'لازم تحوّل المبلغ خلال $hours ساعة، وبعدها الطلب بيتلغي تلقائياً.';
  }

  @override
  String get priceChangedReview =>
      'الإجمالي اتغير. راجع السعر الجديد قبل التأكيد.';

  @override
  String get orderPlacedTitle => 'تم إنشاء طلبك';

  @override
  String get orderPlacedBody => 'حوّل المبلغ وارفع الإيصال علشان نراجع الدفع.';

  @override
  String deliveryEta(int min, int max) {
    return 'التوصيل خلال $min–$max يوم';
  }

  @override
  String get noAddressesTitle => 'مفيش عناوين محفوظة';

  @override
  String get addressesTitle => 'عناوين التوصيل';

  @override
  String get addressLabelHint => 'اسم العنوان (البيت، الشغل…)';

  @override
  String get recipientHint => 'اسم المستلم';

  @override
  String get governorate => 'المحافظة';

  @override
  String get cityHint => 'المدينة / المنطقة';

  @override
  String get districtHint => 'الحي (اختياري)';

  @override
  String get streetHint => 'الشارع';

  @override
  String get buildingHint => 'رقم العمارة (لو موجود)';

  @override
  String get floorHint => 'الدور (لو موجود)';

  @override
  String get apartmentHint => 'الشقة (لو موجود)';

  @override
  String get landmarkHint => 'علامة مميزة (اختياري)';

  @override
  String get defaultAddress => 'العنوان الأساسي';

  @override
  String get save => 'حفظ';

  @override
  String get saved => 'تم الحفظ';

  @override
  String get edit => 'تعديل';

  @override
  String get delete => 'حذف';

  @override
  String get deleteAddressConfirm =>
      'تحذف العنوان ده؟ الطلبات القديمة مش هتتأثر.';

  @override
  String get ordersEmptyTitle => 'لسه مفيش طلبات';

  @override
  String get searchOrdersHint => 'ابحث في طلباتك';

  @override
  String get filterInProgress => 'قيد التنفيذ';

  @override
  String get filterDelivered => 'تم التوصيل';

  @override
  String get filterCancelled => 'ملغي';

  @override
  String get orderDetails => 'تفاصيل الطلب';

  @override
  String get trackOrder => 'تتبع الطلب';

  @override
  String get orderStatus => 'حالة الطلب';

  @override
  String get cancelOrder => 'إلغاء الطلب';

  @override
  String get cancelOrderConfirm =>
      'تلغي الطلب؟ المنتجات هترجع للبائع ومفيش فلوس اتدفعت.';

  @override
  String get orderCancelled => 'تم إلغاء الطلب';

  @override
  String get payNow => 'ادفع وارفع الإيصال';

  @override
  String get paymentTitle => 'الدفع';

  @override
  String get transferTo => 'حوّل المبلغ على';

  @override
  String get amountDue => 'المبلغ المطلوب';

  @override
  String payBefore(Object date) {
    return 'ادفع قبل $date';
  }

  @override
  String get testPaymentNotice =>
      'دفعة تجريبية: الأموال الحقيقية مقفولة. متحوّلش أي فلوس حقيقية.';

  @override
  String get uploadReceipt => 'إيصال التحويل';

  @override
  String get uploadReceiptHint => 'اختار صورة أو PDF للإيصال';

  @override
  String get claimedAmountHint => 'المبلغ اللي حوّلته (ج.م)';

  @override
  String get referenceHint => 'رقم العملية (اختياري)';

  @override
  String get payerNameHint => 'اسم المحوِّل (اختياري)';

  @override
  String get submitReceipt => 'إرسال الإيصال للمراجعة';

  @override
  String get receiptSubmitted =>
      'الإيصال وصل وتحت المراجعة. الدفع مش هيتأكد غير بعد مراجعة فريق أضمن.';

  @override
  String get receiptUnderReview => 'الإيصال تحت المراجعة';

  @override
  String receiptRejected(Object reason) {
    return 'الإيصال اترفض: $reason';
  }

  @override
  String get paymentConfirmed => 'تم تأكيد الدفع';

  @override
  String get paymentExpired => 'انتهت مهلة الدفع';

  @override
  String get submissions => 'الإيصالات المرسلة';

  @override
  String get confirmReceipt => 'تأكيد الاستلام';

  @override
  String get confirmReceiptConfirm =>
      'أكّد إنك استلمت الشحنة دي وكل حاجة سليمة؟ ده بيبدأ مستحقات البائع.';

  @override
  String get receiptConfirmed => 'تم تأكيد الاستلام';

  @override
  String get requestCancellation => 'طلب إلغاء';

  @override
  String get cancellationReasonHint => 'سبب الإلغاء';

  @override
  String get cancellationRequested => 'اتبعت طلب الإلغاء للبائع';

  @override
  String get reportProblem => 'الإبلاغ عن مشكلة';

  @override
  String get problemNotReceived => 'الشحنة موصلتش';

  @override
  String get problemProductIssue => 'مشكلة في المنتج';

  @override
  String get problemDescriptionHint =>
      'اوصف المشكلة بالتفصيل (10 حروف على الأقل)';

  @override
  String get problemReported => 'اتسجلت المشكلة وفريق أضمن هيتابع معاك';

  @override
  String sellerOrderLabel(Object store) {
    return 'شحنة من $store';
  }

  @override
  String trackingNumber(Object number) {
    return 'رقم الشحنة: $number';
  }

  @override
  String get refundStatus => 'حالة الاسترداد';

  @override
  String get refundUncertain => 'جاري التحقق من التحويل';

  @override
  String get disputeOpen => 'في نزاع مفتوح';

  @override
  String get shippingAddress => 'عنوان الشحن';

  @override
  String get statusPendingPayment => 'في انتظار الدفع';

  @override
  String get statusPaymentUnderReview => 'الدفع تحت المراجعة';

  @override
  String get statusPaid => 'تم الدفع';

  @override
  String get statusProcessing => 'قيد التنفيذ';

  @override
  String get statusCompleted => 'مكتمل';

  @override
  String get statusPartiallyCompleted => 'مكتمل جزئياً';

  @override
  String get statusClosedUnfulfilled => 'مغلق دون تنفيذ';

  @override
  String get statusCancelled => 'ملغي';

  @override
  String get stepOrderPlaced => 'تم إنشاء الطلب';

  @override
  String get stepPaymentConfirmed => 'تم تأكيد الدفع';

  @override
  String get stepOrderConfirmed => 'تم تأكيد الطلب';

  @override
  String get stepPreparing => 'جاري تجهيز الطلب';

  @override
  String get stepShipped => 'تم الشحن';

  @override
  String get stepOnTheWay => 'في طريقه إليك';

  @override
  String get stepDelivered => 'تم التوصيل';

  @override
  String get stepReceiptConfirmed => 'تأكيد الاستلام';

  @override
  String get stepCompleted => 'اكتمال الطلب';

  @override
  String get accountTitle => 'حسابي';

  @override
  String get personalInfo => 'البيانات الشخصية';

  @override
  String get paymentMethods => 'طرق الدفع';

  @override
  String get wallet => 'المحفظة';

  @override
  String get notifications => 'الإشعارات';

  @override
  String get helpSupport => 'المساعدة والدعم';

  @override
  String get aboutEdmn => 'عن أضمن ماركت';

  @override
  String get security => 'الأمان';

  @override
  String get changePassword => 'تغيير كلمة المرور';

  @override
  String get currentPasswordHint => 'كلمة المرور الحالية';

  @override
  String get passwordChanged =>
      'تم تغيير كلمة المرور وتم تسجيل الخروج من الأجهزة التانية';

  @override
  String get sellerCenter => 'مركز البائع';

  @override
  String get protectedDeal => 'أضمن صفقة';

  @override
  String get legal => 'الشروط والسياسات';

  @override
  String get signInPromptTitle => 'سجّل دخولك';

  @override
  String get signInPromptBody => 'سجّل دخولك علشان تتابع طلباتك وعناويـنك.';

  @override
  String get comingFromServer => 'الخدمة دي لسه مش متاحة في التطبيق';

  @override
  String get notAvailableYetBody =>
      'الخدمة دي شغالة على موقع أضمن، ولسه بنجهز لها واجهة في التطبيق.';

  @override
  String get openOnWebsite => 'افتح على الموقع';

  @override
  String get emailHint => 'البريد الإلكتروني';

  @override
  String get deliveryFailed => 'فشل التوصيل';

  @override
  String get paymentRejected => 'الإيصال اترفض';

  @override
  String get refundCompleted => 'تم الاسترداد';

  @override
  String get refundNotPaid => 'لم يتم الاسترداد';

  @override
  String get refundInProgress => 'الاسترداد جاري';

  @override
  String get sendCode => 'إرسال الكود';

  @override
  String get productsCount => 'منتج';

  @override
  String storeReturns(int days) {
    return 'المتجر بيقبل الاسترجاع خلال $days يوم';
  }

  @override
  String get storeNoVoluntaryReturns =>
      'المتجر مش بيقبل استرجاع اختياري، وحقوقك القانونية محفوظة';

  @override
  String get superseded => 'مستبدل';

  @override
  String get reorderEmptyTitle => 'مفيش طلبات مكتملة لسه';

  @override
  String get reorderEmptyBody => 'لما طلب يكتمل هتقدر تطلبه تاني من هنا بضغطة.';

  @override
  String get reorderNotice =>
      'إعادة الطلب بتضيف نفس المنتجات للسلة بسعر النهارده، وتقدر تراجعها قبل الدفع.';

  @override
  String get orderAgain => 'اطلب تاني';

  @override
  String reorderAdded(int count) {
    return 'اتضاف $count منتج للسلة';
  }

  @override
  String reorderPartial(int added, int failed) {
    return 'اتضاف $added منتج، و$failed مش متاح حالياً';
  }

  @override
  String get paymentMethodsNote =>
      'بتختار طريقة الدفع مع كل طلب. أضمن مش بيحفظ بيانات أي كارت.';

  @override
  String get destBankName => 'البنك';

  @override
  String get destAccountName => 'اسم الحساب';

  @override
  String get destAccountNumber => 'رقم الحساب';

  @override
  String get destInstapayAddress => 'عنوان إنستاباي';

  @override
  String get destWalletNumber => 'رقم المحفظة';

  @override
  String get sellerActive => 'نشط';

  @override
  String get sellerRestricted => 'مقيّد';

  @override
  String get sellerDraft => 'طلب لم يُرسل';

  @override
  String get sellerPendingReview => 'طلبك تحت المراجعة';

  @override
  String get sellerMoreInfo => 'مطلوب بيانات إضافية';

  @override
  String get sellerSuspended => 'موقوف';

  @override
  String get sellerRejected => 'مرفوض';

  @override
  String get notSellerTitle => 'انت مش بائع على أضمن لسه';

  @override
  String get notSellerBody =>
      'التسجيل كبائع ومراجعة المستندات بيتم حالياً من موقع أضمن (مركز البائع). بعد الموافقة هتدير متجرك من هنا.';

  @override
  String get sellerNotOperatingBody =>
      'هتقدر تستقبل الطلبات بعد موافقة فريق أضمن. تابع حالة طلبك من موقع أضمن.';

  @override
  String sellerRole(Object role) {
    return 'دورك: $role';
  }

  @override
  String get salesToday => 'المبيعات اليوم';

  @override
  String get ordersLast30 => 'الطلبات (30 يوم)';

  @override
  String get ordersToHandle => 'طلبات محتاجة تنفيذ';

  @override
  String get productsLive => 'المنتجات المعروضة';

  @override
  String get ratingLabel => 'التقييم';

  @override
  String get manageProducts => 'إدارة المنتجات';

  @override
  String get sellerOrders => 'الطلبات';

  @override
  String get earningsBalance => 'الأرباح والرصيد';

  @override
  String get viewMyStore => 'صفحة متجري للمشترين';

  @override
  String get sellerWebOnlyNote =>
      'إضافة منتج جديد وتعديل الصور والأسعار وأسعار الشحن وطلبات السحب متاحة حالياً من مركز البائع على الموقع.';

  @override
  String get soNew => 'جديد';

  @override
  String get soAccepted => 'مقبول';

  @override
  String get soReady => 'جاهز للشحن';

  @override
  String get noSellerOrders => 'مفيش طلبات هنا';

  @override
  String get stepConfirmOrder => 'قبول الطلب';

  @override
  String get stepStartProcessing => 'بدء التجهيز';

  @override
  String get stepMarkReady => 'جاهز للشحن';

  @override
  String get stepMarkShipped => 'تم الشحن';

  @override
  String get stepAcceptCancellation => 'الموافقة على الإلغاء';

  @override
  String get sellerStepConfirm => 'هتغيّر حالة الطلب. المشتري هيشوف التحديث.';

  @override
  String get acceptCancellationConfirm =>
      'هيتلغي الطلب والمبلغ هيرجع للمشتري حسب سياسة أضمن.';

  @override
  String get acceptCancellationNote => 'البائع وافق على طلب الإلغاء من التطبيق';

  @override
  String get commission => 'عمولة أضمن';

  @override
  String get sellerNet => 'صافي البائع';

  @override
  String get sellerNetNote =>
      'الصافي بيتحول لرصيدك بعد الاستلام وانتهاء الضمانات، مش فوراً.';

  @override
  String get waybillAttached => 'بوليصة الشحن مرفوعة';

  @override
  String get addShipment => 'بيانات الشحن';

  @override
  String get editShipment => 'تعديل بيانات الشحن';

  @override
  String get shipmentDetails => 'بيانات الشحن';

  @override
  String get carrierHint => 'شركة الشحن';

  @override
  String get trackingHint => 'رقم البوليصة (اختياري)';

  @override
  String get waybill => 'إثبات الشحن (بوليصة)';

  @override
  String get waybillHint => 'اختار صورة أو PDF للبوليصة';

  @override
  String stockLine(int onHand, int reserved, int available) {
    return 'المخزون $onHand · محجوز $reserved · متاح $available';
  }

  @override
  String get editStock => 'تعديل المخزون';

  @override
  String get stockOnHand => 'الكمية الموجودة';

  @override
  String reservedFloor(int reserved) {
    return 'لا تقل عن $reserved (محجوزة لطلبات قائمة)';
  }

  @override
  String get productLive => 'معروض';

  @override
  String get productDraft => 'مسودة';

  @override
  String get productInReview => 'تحت المراجعة';

  @override
  String get productRejected => 'مرفوض';

  @override
  String get productSuspended => 'موقوف';

  @override
  String get productArchived => 'مؤرشف';

  @override
  String get withdrawable => 'قابل للسحب';

  @override
  String get fundsPending => 'معلّق (لسه ما اتحررش)';

  @override
  String get fundsAvailable => 'رصيد متاح بالدفاتر';

  @override
  String get fundsHeld => 'محجوز لنزاعات/مرتجعات';

  @override
  String get fundsReserved => 'محجوز لسحب معتمد';

  @override
  String get fundsDebt => 'مديونية مسجلة';

  @override
  String get fundsUnsecured => 'مطالبات غير مغطاة';

  @override
  String get fundsNote =>
      'الأرقام من دفاتر أضمن. المحجوز والمديونية والمطالبات مش قابلة للسحب.';

  @override
  String openPayouts(int count) {
    return 'عندك $count طلب سحب قيد التنفيذ';
  }

  @override
  String get payoutOnWebNote =>
      'طلب السحب ومتابعته متاحين حالياً من مركز البائع على الموقع، ويتم اعتماده بمراجعة مزدوجة من فريق أضمن.';

  @override
  String get switchToSeller => 'مركز البائع';

  @override
  String get roleOwner => 'صاحب المتجر';

  @override
  String get roleManager => 'مدير المتجر';

  @override
  String get roleCatalog => 'مسؤول المنتجات';

  @override
  String get roleOrders => 'مسؤول الطلبات';

  @override
  String get roleFinance => 'المالية';

  @override
  String get roleSupport => 'الدعم';

  @override
  String get idApproved => 'الهوية موثّقة';

  @override
  String get idPending => 'الهوية تحت المراجعة';

  @override
  String get idMoreInfo => 'مطلوب استكمال بيانات الهوية';

  @override
  String get idRejected => 'اترفض توثيق الهوية';

  @override
  String get idIncomplete => 'الهوية لسه مش موثّقة';

  @override
  String get identityTitle => 'توثيق الهوية';

  @override
  String get identityWhy =>
      'توثيق البطاقة مطلوب قبل البيع وبعض العمليات المالية. فريق أضمن بيراجع الصور، والرقم القومي بيتخزن مشفّر ومش بيظهر تاني.';

  @override
  String identityLast4(Object last4) {
    return 'آخر 4 أرقام: $last4';
  }

  @override
  String get legalNameHint => 'الاسم الكامل كما في البطاقة (ثلاثي)';

  @override
  String get nationalIdHint => 'الرقم القومي (14 رقم)';

  @override
  String get idFront => 'صورة البطاقة (الوجه)';

  @override
  String get idBack => 'صورة البطاقة (الظهر)';

  @override
  String get pickImage => 'اختار صورة';

  @override
  String get pickDocument => 'اختار صورة أو PDF';

  @override
  String get submitForReview => 'إرسال للمراجعة';

  @override
  String get sentForReview => 'اتبعت للمراجعة';

  @override
  String get becomeSeller => 'ابدأ البيع على أضمن';

  @override
  String get becomeSellerBody =>
      'افتح متجرك: اختار نوع البائع، وثّق هويتك، ضيف بيانات المتجر والمستندات وحساب استلام الأموال، وبعدها فريق أضمن بيراجع الطلب.';

  @override
  String get checklist => 'خطوات الطلب';

  @override
  String get sellerTermsNote =>
      'بإرسال الطلب أنت موافق على اتفاقية البائع والعمولات وسياسات أضمن السارية.';

  @override
  String get ownerDetails => 'بيانات صاحب المتجر';

  @override
  String get businessDetails => 'بيانات النشاط';

  @override
  String get storeDetails => 'بيانات المتجر';

  @override
  String get payoutAccount => 'حساب استلام الأموال';

  @override
  String get documents => 'المستندات';

  @override
  String get sellerIndividual => 'فرد';

  @override
  String get sellerBusiness => 'شركة / نشاط تجاري';

  @override
  String get startApplication => 'ابدأ الطلب';

  @override
  String get acceptSellerAgreement => 'أوافق على اتفاقية البائع';

  @override
  String get readAgreement => 'اقرأ الاتفاقية';

  @override
  String get applicationIncomplete => 'كمّل كل الخطوات ووثّق هويتك الأول';

  @override
  String get businessName => 'الاسم القانوني للنشاط';

  @override
  String get commercialRegistration => 'رقم السجل التجاري';

  @override
  String get taxRegistration => 'رقم البطاقة الضريبية';

  @override
  String get businessAddress => 'عنوان النشاط';

  @override
  String get authorizedRepresentative => 'الممثل القانوني';

  @override
  String get storeName => 'اسم المتجر';

  @override
  String get storeDescription => 'وصف المتجر';

  @override
  String get returnAddress => 'عنوان الإرجاع';

  @override
  String get supportPhone => 'رقم خدمة العملاء (اختياري)';

  @override
  String get storeLogo => 'شعار المتجر (اختياري)';

  @override
  String get upload => 'رفع';

  @override
  String get holderName => 'اسم صاحب الحساب';

  @override
  String get walletProvider => 'مزود المحفظة';

  @override
  String get mobileWallet => 'محفظة موبايل';

  @override
  String get payoutAccountNote => 'فريق أضمن بيتحقق من الحساب قبل أي تحويل.';

  @override
  String get addProduct => 'إضافة منتج';

  @override
  String get productNameHint => 'اسم المنتج';

  @override
  String get category => 'القسم';

  @override
  String get editProduct => 'تعديل المنتج';

  @override
  String get moderationNote => 'ملاحظة المراجعة';

  @override
  String get revisionPending => 'في تعديل تحت المراجعة';

  @override
  String get beforeSubmit => 'قبل الإرسال للمراجعة';

  @override
  String get photos => 'الصور';

  @override
  String get tapToAdd => 'اضغط للإضافة';

  @override
  String get priceAndStock => 'السعر والمخزون';

  @override
  String get setPrice => 'حدد السعر والكمية';

  @override
  String get addVariant => 'إضافة نوع (مقاس / لون)';

  @override
  String productReturnCustom(int days) {
    return 'سياسة خاصة: إرجاع خلال $days يوم';
  }

  @override
  String get productReturnStoreDefault => 'سياسة المتجر الافتراضية';

  @override
  String get returnPolicyNotSet => 'لسه ما اتحددتش سياسة الإرجاع';

  @override
  String get hideProduct => 'إخفاء المنتج من المتجر';

  @override
  String get showProduct => 'إظهار المنتج في المتجر';

  @override
  String get viewAsBuyer => 'عرض كمشتري';

  @override
  String get keyFeaturesHint => 'مميزات المنتج (سطر لكل ميزة)';

  @override
  String get variantLabelHint => 'النوع (مثلاً: أسود / 128GB)';

  @override
  String get priceEgp => 'السعر (ج.م)';

  @override
  String get compareAtEgp => 'السعر قبل الخصم (اختياري)';

  @override
  String get customReturnPolicy => 'سياسة إرجاع خاصة بالمنتج';

  @override
  String get acceptsReturns => 'بيقبل الإرجاع الاختياري';

  @override
  String get processingDaysHint => 'أيام التجهيز';

  @override
  String get returnDaysHint => 'مدة الإرجاع (أيام)';

  @override
  String get shippingRates => 'الشحن حسب المحافظة';

  @override
  String get checkRates => 'راجع الأرقام قبل الحفظ';

  @override
  String get shippingRatesNote =>
      'فعّل المحافظات اللي بتشحن لها وحدد رسوم ومدة التوصيل. المشتري بيشوف الرسوم دي في السلة.';

  @override
  String get feeEgp => 'الرسوم';

  @override
  String get etaMin => 'من';

  @override
  String get etaMax => 'إلى';

  @override
  String get storeSettings => 'إعدادات المتجر';

  @override
  String get payoutRequests => 'طلبات السحب';

  @override
  String get requestPayout => 'طلب سحب';

  @override
  String get payoutHistory => 'سجل الطلبات';

  @override
  String get noPayouts => 'مفيش طلبات سحب';

  @override
  String get payoutRequestNote =>
      'طلب السحب بيتراجع من شخصين في فريق أضمن قبل التحويل. التطبيق مش بيحوّل فلوس.';

  @override
  String get payoutUnderReview => 'تحت المراجعة';

  @override
  String get payoutProcessing => 'جاري التنفيذ';

  @override
  String get payoutPaid => 'تم التحويل';

  @override
  String get payoutUncertain => 'جاري التحقق من التحويل';

  @override
  String get payoutRejected => 'مرفوض';

  @override
  String get payoutNotTransferred => 'لم يتم التحويل';

  @override
  String get payoutUncertainNote =>
      'مش واضح لسه إذا التحويل وصل. فريق أضمن بيتحقق، ومحدش هيعيد التحويل قبل التأكد.';

  @override
  String paidReference(Object ref) {
    return 'مرجع التحويل: $ref';
  }

  @override
  String get cancelRequest => 'إلغاء الطلب';

  @override
  String get cancelPayoutConfirm => 'تلغي طلب السحب ده؟';

  @override
  String maxWithdrawable(Object amount) {
    return 'أقصى مبلغ متاح: $amount';
  }

  @override
  String get amountEgp => 'المبلغ (ج.م)';

  @override
  String get transferCost => 'تكلفة التحويل';

  @override
  String get youReceive => 'هتستلم';

  @override
  String get reviewAmount => 'مراجعة المبلغ';

  @override
  String get sendRequest => 'إرسال الطلب';

  @override
  String get payoutRequested => 'اتبعت طلب السحب للمراجعة';

  @override
  String get payoutAlreadyRequested => 'الطلب ده متسجل بالفعل';

  @override
  String get continueApplication => 'كمّل طلب البائع';

  @override
  String get acceptChange => 'قبول التعديل';

  @override
  String get acceptOffer => 'قبول العرض';

  @override
  String get acceptOfferConfirm =>
      'بقبول العرض تصبح الشروط ملزمة للطرفين وتنتقل للدفع.';

  @override
  String get cancelDeal => 'إلغاء الصفقة';

  @override
  String get changeMessageHint => 'اكتب التعديل المطلوب بوضوح';

  @override
  String get codeWarning => 'لا تعطِ الكود إلا عند استلام المنتج فعليًا وفحصه.';

  @override
  String get copyLink => 'نسخ الرابط';

  @override
  String get dealAwaitingRelease => 'بانتظار تحويل المبلغ للبائع';

  @override
  String get dealBuyerOnly => 'المشتري هو من يبدأ الصفقة ثم يدعو البائع برابط.';

  @override
  String get dealBuyerPays => 'إجمالي ما تدفعه';

  @override
  String get dealChangeRequested => 'مطلوب تعديل';

  @override
  String get dealConfirmReceiptConfirm =>
      'بتأكيد الاستلام تقرّ بأن المنتج مطابق، ويُستحق المبلغ للبائع بعد مراجعة أضمن.';

  @override
  String get dealDeadlineHint => 'مدة التسليم بالأيام';

  @override
  String get dealDelivered => 'تم الشحن';

  @override
  String get dealDeliveryHint => 'طريقة التسليم (مندوب، شركة شحن، استلام يدوي)';

  @override
  String get dealDescriptionHint => 'وصف المنتج وحالته بالتفصيل';

  @override
  String get dealDraft => 'مسودة';

  @override
  String get dealFeesNote =>
      'رسوم الخدمة ومبلغ الشحن يحسبهما أضمن ويظهران قبل الدفع.';

  @override
  String get dealFundsHeld => 'المبلغ محجوز لدى أضمن';

  @override
  String get dealHubBody =>
      'ادفع بأمان لأي شخص خارج المتجر. أضمن يحجز المبلغ لحد ما تستلم.';

  @override
  String get dealInspection => 'فترة الفحص';

  @override
  String get dealInspectionHint => 'أيام الفحص بعد الاستلام';

  @override
  String get dealInvited => 'تمت دعوة البائع';

  @override
  String get dealLinkHint => 'رابط الإعلان (اختياري)';

  @override
  String get dealLocationPrivacy => 'عنوانك لا يظهر للبائع إلا بعد الدفع.';

  @override
  String get dealMoneyNote =>
      'المبالغ محسوبة من أضمن ولا تتغير إلا بموافقة الطرفين.';

  @override
  String get dealNoReleaseNote =>
      'تحويل المبلغ أو استرداده يتم من فريق أضمن بعد المراجعة، وليس من التطبيق.';

  @override
  String get dealOfferPending => 'عرض بانتظار ردك';

  @override
  String get dealOnHold => 'الصفقة موقوفة مؤقتًا للمراجعة.';

  @override
  String get dealRoleBuyer => 'أنت المشتري';

  @override
  String get dealRoleSeller => 'أنت البائع';

  @override
  String get dealSaved => 'تم حفظ الصفقة';

  @override
  String get dealSavedBody => 'راجع التفاصيل ثم أرسل رابط الدعوة للبائع.';

  @override
  String get dealSellerJoined => 'انضم البائع';

  @override
  String get dealSellerNameHint => 'اسم البائع';

  @override
  String get dealSellerPhoneHint => 'رقم موبايل البائع';

  @override
  String get dealSellerReceives => 'صافي ما تستلمه';

  @override
  String get dealStepDeliver => 'التسليم';

  @override
  String get dealStepDelivery => 'التسليم';

  @override
  String get dealStepHold => 'حجز المبلغ';

  @override
  String get dealStepItem => 'المنتج';

  @override
  String get dealStepLocation => 'العنوان';

  @override
  String get dealStepPrice => 'السعر';

  @override
  String get dealStepRelease => 'تحويل للبائع';

  @override
  String get dealTermsAccept => 'أوافق على شروط أضمن صفقة.';

  @override
  String get dealTermsHint => 'شروط إضافية (اختياري)';

  @override
  String get dealTermsHistory => 'سجل الشروط';

  @override
  String get dealTimeline => 'مراحل الصفقة';

  @override
  String get dealTitleHint => 'اسم المنتج';

  @override
  String get dealTlAgreed => 'اتفاق الطرفين';

  @override
  String get dealTlConfirmed => 'تأكيد الاستلام';

  @override
  String get dealTlCreated => 'إنشاء الصفقة';

  @override
  String get dealTlHandover => 'التحقق من التسليم';

  @override
  String get dealTlHeld => 'حجز المبلغ';

  @override
  String get dealTlInvited => 'دعوة البائع';

  @override
  String get dealTlPaid => 'مراجعة الدفع';

  @override
  String get dealTlReleased => 'تحويل المبلغ';

  @override
  String get dealTlShipped => 'الشحن';

  @override
  String get dealUnitPriceHint => 'سعر الوحدة بالجنيه';

  @override
  String get dealsActive => 'جارية';

  @override
  String get dealsClosed => 'منتهية';

  @override
  String get declineDeal => 'رفض الصفقة';

  @override
  String get deliveryCode => 'كود التسليم';

  @override
  String get screenshotWarning =>
      'متشاركش الكود ده مع حد غير المندوب وقت الاستلام';

  @override
  String get qaTitle => 'أسئلة وأجوبة';

  @override
  String qaSeeAll(Object count) {
    return 'شوف كل الأسئلة ($count)';
  }

  @override
  String get qaEmpty => 'لسه محدش سأل. اسأل أول سؤال.';

  @override
  String get qaAskHint => 'اسأل البائع عن المنتج…';

  @override
  String get qaAsk => 'اسأل';

  @override
  String get qaLoginToAsk => 'سجّل دخولك علشان تسأل';

  @override
  String get qaRuleNote =>
      'مينفعش تكتب أرقام أو روابط. التعامل لازم يفضل جوه أضمن علشان فلوسك تبقى محمية.';

  @override
  String get qaQuestionPublished =>
      'سؤالك اتنشر. أول ما البائع يرد هيوصلك إشعار.';

  @override
  String get qaAnswer => 'ردّ';

  @override
  String get qaAnswerAgain => 'ردّ تاني';

  @override
  String get qaAnswerHint => 'اكتب ردك هنا…';

  @override
  String get qaAnswerPublished => 'ردك اتنشر';

  @override
  String qaHelpful(Object count) {
    return 'مفيد ($count)';
  }

  @override
  String get qaSellerBadge => 'البائع';

  @override
  String get qaVerifiedBuyerBadge => 'مشتري مؤكد';

  @override
  String get qaUsedSellerNote =>
      'الإجابة دي من البائع. اتأكد من صور القطعة الحقيقية ووصف العيوب.';

  @override
  String get qaSearchHint => 'دوّر في الأسئلة…';

  @override
  String get qaNoSearchResults => 'مفيش أسئلة مطابقة للبحث.';

  @override
  String get qaMyQuestions => 'أسئلتي';

  @override
  String get qaMyEmpty => 'لسه مسألتش عن أي منتج.';

  @override
  String get qaStatusPending => 'قيد المراجعة';

  @override
  String get qaStatusRejected => 'مترفوض';

  @override
  String get sellerQaTitle => 'أسئلة العملاء';

  @override
  String sellerQaPending(Object count) {
    return '$count بانتظار ردك';
  }

  @override
  String get sellerQaEmpty => 'مفيش أسئلة لسه. أول ما عميل يسأل هيظهر هنا.';

  @override
  String sellerQaAvgResponse(Object duration) {
    return 'متوسط أول رد: $duration';
  }

  @override
  String get dashTitle => 'لوحة المتجر';

  @override
  String get dashNetPayable => 'صافي المستحق';

  @override
  String get dashNetPayableHint => 'مطابق لكشف حساب البائع';

  @override
  String get dashGross => 'إجمالي المبيعات';

  @override
  String get dashOrders => 'الطلبات';

  @override
  String get dashViews => 'المشاهدات';

  @override
  String get dashConversion => 'نسبة التحويل';

  @override
  String get dashAov => 'متوسط الطلب';

  @override
  String get dashAwaitingShipping => 'بانتظار الشحن';

  @override
  String get dashAvgQaResponse => 'متوسط أول رد على الأسئلة';

  @override
  String get dashAttention => 'محتاج انتباهك';

  @override
  String get dashViewsNoSales => 'مشاهدات من غير مبيعات';

  @override
  String get dashLowStock => 'مخزون قليل';

  @override
  String get dashStaleQuestions => 'أسئلة مستنية ردك من أكتر من يوم';

  @override
  String get dashConditionNew => 'جديد';

  @override
  String get dashConditionUsed => 'مستعمل';

  @override
  String get dashCsv => 'تنزيل الطلبات CSV';

  @override
  String get dashNoCompare => 'مفيش مقارنة';

  @override
  String dashMinutes(Object count) {
    return '$count د';
  }

  @override
  String dashHours(Object count) {
    return '$count س';
  }

  @override
  String dashDays(Object count) {
    return '$count يوم';
  }

  @override
  String get dashToday => 'النهاردة';

  @override
  String get dash7d => '٧ أيام';

  @override
  String get dash30d => '٣٠ يوم';

  @override
  String get dash90d => '٩٠ يوم';

  @override
  String get dashFirstResponse => 'أول رد على الأسئلة';

  @override
  String get dashDaily => 'المبيعات اليومية';

  @override
  String get dashTopProducts => 'أكتر منتجاتك مبيعًا';

  @override
  String get dashCondition => 'جديد مقابل مستعمل';

  @override
  String dashAttentionAwaiting(Object count) {
    return '$count طلب بانتظار الشحن';
  }

  @override
  String dashAttentionNoSales(Object title) {
    return '$title: مشاهدات من غير مبيعات';
  }

  @override
  String dashAttentionLowStock(Object count, Object title) {
    return '$title: باقي $count بس';
  }

  @override
  String dashAttentionQuestion(Object title) {
    return 'سؤال مستني ردك: $title';
  }

  @override
  String get dashExportCsv => 'تنزيل CSV';

  @override
  String get enterDeliveryCode => 'إدخال كود التسليم';

  @override
  String get haveInvitation => 'معايا رابط دعوة';

  @override
  String get howDealWorks => 'إزاي أضمن صفقة بتشتغل؟';

  @override
  String get howDealWorksBody =>
      '1. المشتري ينشئ الصفقة ويدعو البائع.\n2. البائع يرسل عرضه والمشتري يوافق.\n3. المشتري يدفع وأضمن يراجع الإيصال ويحجز المبلغ.\n4. البائع يشحن، والمشتري يعطيه كود التسليم.\n5. بعد الفحص والتأكيد يحوّل أضمن المبلغ للبائع.';

  @override
  String get inviteLinkHint => 'الصق رابط الدعوة';

  @override
  String get inviteLinkReady => 'رابط الدعوة جاهز — أرسله للبائع فقط';

  @override
  String get inviteSeller => 'دعوة البائع';

  @override
  String get joinDeal => 'الانضمام للصفقة';

  @override
  String get joinDealBody => 'لو البائع أنت، الصق الرابط اللي وصلك من المشتري.';

  @override
  String get makeOffer => 'إرسال عرض';

  @override
  String get markShippedDeal => 'تم الشحن';

  @override
  String get newDeal => 'صفقة جديدة';

  @override
  String get newDeliveryCode => 'إرسال كود جديد';

  @override
  String get newInviteLink => 'رابط دعوة جديد';

  @override
  String get noActiveCode => 'لا يوجد كود تسليم نشط حاليًا.';

  @override
  String get noDeals => 'لا توجد صفقات';

  @override
  String get offerSent => 'تم إرسال العرض';

  @override
  String get quantityHint => 'الكمية';

  @override
  String get rejectChange => 'رفض التعديل';

  @override
  String get rejectOffer => 'رفض العرض';

  @override
  String get rejectOfferConfirm => 'رفض العرض ينهي التفاوض على هذه الصفقة.';

  @override
  String get requestChange => 'طلب تعديل';

  @override
  String get reviewDeal => 'مراجعة الصفقة';

  @override
  String get revokeInvite => 'إلغاء رابط الدعوة';

  @override
  String get sendOffer => 'إرسال العرض';

  @override
  String get shipNoteHint => 'تفاصيل الشحن (الشركة، رقم البوليصة)';

  @override
  String get showDeliveryCode => 'عرض كود التسليم';

  @override
  String codeExpires(String time, int attempts) {
    return 'صالح حتى $time · المحاولات المتبقية $attempts';
  }

  @override
  String get dealMoneyOffer =>
      'مبالغ العرض الحالي محسوبة من أضمن، وتصبح نهائية بعد موافقة الطرفين.';

  @override
  String get dealMoneyIndicative =>
      'مبالغ تقديرية لحين وصول عرض البائع؛ الرسوم النهائية تُحسب عند الاتفاق.';

  @override
  String get dealAwaitingBuyer => 'بانتظار رد المشتري';

  @override
  String get dealAwaitingSeller => 'بانتظار رد البائع';

  @override
  String get dealPartySeller => 'البائع';

  @override
  String get dealPartyBuyer => 'المشتري';

  @override
  String get termsProposed => 'مقترح';

  @override
  String get termsAccepted => 'مقبول';

  @override
  String get termsRejected => 'مرفوض';

  @override
  String get termsSuperseded => 'استُبدل بنسخة أحدث';

  @override
  String get attachFile => 'إرفاق ملف';

  @override
  String get attachmentHint => 'صورة أو PDF (اختياري)';

  @override
  String get conversationReadOnly => 'المحادثة دي للقراءة بس دلوقتي.';

  @override
  String get dealConversation => 'محادثة الصفقة';

  @override
  String get edmnTeam => 'فريق أضمن';

  @override
  String get filterAll => 'الكل';

  @override
  String get filterDeals => 'الصفقات';

  @override
  String get filterOrders => 'الطلبات';

  @override
  String get filterUnread => 'غير مقروءة';

  @override
  String get helpWithDeal => 'مساعدة بخصوص الصفقة';

  @override
  String get helpWithOrder => 'مساعدة بخصوص الطلب';

  @override
  String get imageAttachment => 'صورة مرفقة';

  @override
  String get messageBuyer => 'مراسلة المشتري';

  @override
  String get messageHidden => 'الرسالة دي اتخفت بواسطة فريق أضمن';

  @override
  String get messageNotSentRetry =>
      'الرسالة ما اتبعتتش. اضغط إرسال تاني، ومش هتتكرر.';

  @override
  String get messageSeller => 'مراسلة البائع';

  @override
  String get messages => 'الرسائل';

  @override
  String get messagesEvidenceNote =>
      'الرسائل للتواصل بس: أي تأكيد استلام أو تغيير في السعر لازم يتم من أزرار الطلب أو الصفقة. ما تبعتش بيانات دفع أو كلمات سر.';

  @override
  String get myTickets => 'تذاكري';

  @override
  String get newTicket => 'تذكرة جديدة';

  @override
  String get noConversations => 'لا توجد محادثات';

  @override
  String get noConversationsBody =>
      'المحادثة بتتفتح من الطلب بعد تأكيد الدفع، أو من الصفقة بعد انضمام البائع.';

  @override
  String get noTickets => 'مافيش تذاكر لحد دلوقتي';

  @override
  String get pdfAttachment => 'ملف PDF مرفق';

  @override
  String get rateService => 'قيّم الخدمة';

  @override
  String get ratingCommentHint => 'تعليق (اختياري)';

  @override
  String get reopenReasonHint => 'ليه عايز تعيد فتح التذكرة؟';

  @override
  String get reopenTicket => 'إعادة فتح التذكرة';

  @override
  String get replyReopensTicket => 'ردك هيعيد فتح التذكرة.';

  @override
  String get reportDataRequest => 'طلب بيانات مش محتاجها';

  @override
  String get reportFraud => 'محاولة نصب';

  @override
  String get reportInappropriate => 'محتوى غير لائق';

  @override
  String get reportMessage => 'الإبلاغ عن الرسالة';

  @override
  String get reportMessageBody =>
      'البلاغ بيوصل لفريق أضمن للمراجعة. محدش بيتعاقب تلقائيًا.';

  @override
  String get reportNoteHint => 'تفاصيل إضافية (اختياري)';

  @override
  String get reportOther => 'سبب آخر';

  @override
  String get reportSent => 'تم إرسال البلاغ';

  @override
  String get seenByOther => 'اتقرت';

  @override
  String get send => 'إرسال';

  @override
  String get sendReport => 'إرسال البلاغ';

  @override
  String get sendTicket => 'إرسال التذكرة';

  @override
  String get sent => 'اتبعتت';

  @override
  String get startConversation => 'ابدأ المحادثة';

  @override
  String get storeMessages => 'رسائل المتجر';

  @override
  String get supportIntro =>
      'فريق أضمن موجود يساعدك في الطلبات والدفع والصفقات والحساب.';

  @override
  String get thanksForRating => 'شكرًا على تقييمك';

  @override
  String get ticketAboutThis =>
      'التذكرة هتترتبط بالطلب أو الصفقة اللي فتحتها منها.';

  @override
  String get ticketBody => 'اشرح المشكلة بالتفصيل';

  @override
  String get ticketBodyShort => 'اشرح طلبك في 10 حروف على الأقل';

  @override
  String get ticketClosed => 'مغلقة';

  @override
  String get ticketEscalated => 'محوّلة لفريق متخصص';

  @override
  String get ticketInProgress => 'جاري العمل عليها';

  @override
  String get ticketOpen => 'مفتوحة';

  @override
  String get ticketPrivacyNote =>
      'ما تكتبش كلمة السر أو رقم البطاقة. فريق أضمن عمره ما هيطلبهم.';

  @override
  String get ticketResolved => 'تم الحل';

  @override
  String get ticketSent => 'تم إرسال التذكرة';

  @override
  String get ticketSubject => 'الموضوع';

  @override
  String get ticketSubjectShort => 'اكتب موضوع واضح (5 حروف على الأقل)';

  @override
  String get ticketTitle => 'تذكرة دعم';

  @override
  String get ticketType => 'نوع المشكلة';

  @override
  String get ticketTypeAccount => 'الحساب';

  @override
  String get ticketTypeOrder => 'طلب';

  @override
  String get ticketTypePayment => 'الدفع';

  @override
  String get ticketTypeProduct => 'منتج';

  @override
  String get ticketTypeRefund => 'استرداد';

  @override
  String get ticketTypeReturn => 'إرجاع';

  @override
  String get ticketTypeSellerFinance => 'أرباح المتجر';

  @override
  String get ticketTypeShipping => 'الشحن';

  @override
  String get ticketTypeTechnical => 'مشكلة تقنية';

  @override
  String get ticketWaitingSeller => 'في انتظار البائع';

  @override
  String get ticketWaitingYou => 'في انتظار ردك';

  @override
  String get typeMessage => 'اكتب رسالتك';

  @override
  String get writeReply => 'اكتب ردك';

  @override
  String get you => 'أنت';

  @override
  String maxAttachments(int count) {
    return 'تقدر ترفق $count ملفات بالكتير';
  }

  @override
  String get faq => 'الأسئلة الشائعة';

  @override
  String get returnsPolicy => 'سياسة الإرجاع';

  @override
  String get protectedDealTerms => 'شروط أضمن صفقة';

  @override
  String get accountHolderMustMatch =>
      'اسم صاحب الحساب لازم يطابق اسمك في التحقق من الهوية.';

  @override
  String get accountNeedsInfo => 'مطلوب معلومات';

  @override
  String get accountNumberHint => 'رقم الحساب (اختياري لو كتبت الـ IBAN)';

  @override
  String get accountRejected => 'مرفوض';

  @override
  String get accountSubmitted => 'اتبعت للمراجعة. هيتفعّل بعد تحقق فريق أضمن.';

  @override
  String get accountUnderReview => 'قيد المراجعة';

  @override
  String get accountVerified => 'متحقق منه';

  @override
  String get activityTestNotice =>
      'عملية تجريبية: الأموال الحقيقية مقفولة ومفيش فلوس اتحولت.';

  @override
  String get addReceivingAccount => 'إضافة حساب استلام';

  @override
  String get amountEgpHint => 'المبلغ بالجنيه';

  @override
  String get amountInvalid => 'اكتب مبلغ صحيح (جنيه وقروش لحد رقمين)';

  @override
  String get availableToWithdraw => 'متاح للسحب';

  @override
  String get balanceAvailable => 'متاح';

  @override
  String get balanceAvailableHint => 'تقدر تطلب سحبه دلوقتي';

  @override
  String get balanceAwaitingRelease => 'مستحق وبانتظار الاعتماد';

  @override
  String get balanceAwaitingReleaseHint =>
      'المشتري أكد، وفريق أضمن بيعتمد التحويل لرصيدك';

  @override
  String get balanceBreakdown => 'تفاصيل الرصيد';

  @override
  String get balanceBySource => 'حسب المصدر';

  @override
  String get balanceClaims => 'مطالبات مفتوحة';

  @override
  String get balanceClaimsHint => 'مطالبات نزاع/إرجاع مش مغطاة برصيد — مش فلوس';

  @override
  String get balanceDebt => 'مديونية';

  @override
  String get balanceDebtHint => 'لازم تتسوّى قبل أي سحب';

  @override
  String get balanceHeld => 'محجوز';

  @override
  String get balanceHeldHint => 'بسبب نزاع أو مراجعة — مش قابل للسحب';

  @override
  String get balancePaidOut => 'اتحوّل لك';

  @override
  String get balancePending => 'معلّق';

  @override
  String get balancePendingHint => 'اتدفع ولسه في فترة التوصيل أو رد المشتري';

  @override
  String get balanceReserved => 'محجوز لطلب سحب';

  @override
  String get balanceReservedHint => 'طلب سحب اتعتمد ولسه بيتحوّل';

  @override
  String get bankNameHint => 'اسم البنك';

  @override
  String get checkAmount => 'مراجعة المبلغ';

  @override
  String get dateLabel => 'التاريخ';

  @override
  String get destDealsOnly => 'مستحقات الصفقات المحمية فقط';

  @override
  String get destStoreAndDeals => 'حساب المتجر: المتجر + الصفقات';

  @override
  String get destinationLabel => 'الوجهة';

  @override
  String get edmnFees => 'رسوم أضمن';

  @override
  String get filterPayments => 'مدفوعات';

  @override
  String get filterPayouts => 'سحب';

  @override
  String get filterRefunds => 'مستردات';

  @override
  String get financialStatement => 'كشف الحساب';

  @override
  String get fundsByOrder => 'المبالغ حسب الطلب أو الصفقة';

  @override
  String get holderNameFull => 'اسم صاحب الحساب كامل';

  @override
  String get ibanHint => 'IBAN (EG + 27 رقم)';

  @override
  String get ledgerEntries => 'الحركات';

  @override
  String get methodBank => 'تحويل بنكي';

  @override
  String get methodInstapay => 'إنستاباي';

  @override
  String get methodLabel => 'الطريقة';

  @override
  String get methodWallet => 'محفظة موبايل';

  @override
  String get noActivity => 'مفيش حركات لحد دلوقتي';

  @override
  String get noPayoutRequests => 'مفيش طلبات سحب';

  @override
  String get noPrepaidBalance =>
      'أضمن ما بيحتفظش برصيد مدفوع مقدمًا: الدفع بيكون لكل طلب أو صفقة، والمستردات بترجع لوسيلة الدفع الأصلية.';

  @override
  String get noReceivingAccounts => 'مفيش حسابات استلام';

  @override
  String get noteLabel => 'ملاحظة';

  @override
  String get openFromHistory => 'افتح العملية من سجل المعاملات';

  @override
  String get payoutBlockDebt => 'عليك مديونية لازم تتسوّى قبل أي سحب.';

  @override
  String get payoutBlockIdentity => 'لازم تتحقق من هويتك قبل طلب أي سحب.';

  @override
  String get payoutBlockNoAccount =>
      'أضف حساب استلام واستنى التحقق منه قبل السحب.';

  @override
  String get payoutBlockNothing => 'مفيش رصيد متاح للسحب دلوقتي.';

  @override
  String get payoutDestination => 'هيتحوّل على';

  @override
  String get payoutDoesNotFit => 'المبلغ أكبر من المتاح للسحب على الوجهة دي.';

  @override
  String get payoutPreviewNote =>
      'ده تقدير من الخادم. التوزيع النهائي بيتحدد وقت الاعتماد.';

  @override
  String get payoutRequestAlreadySent => 'الطلب ده اتسجل قبل كده';

  @override
  String get payoutRequestSent => 'تم استلام طلب السحب';

  @override
  String get payoutTestNotice =>
      'طلب تجريبي: الأموال الحقيقية مقفولة، ومفيش أي تحويل هيتم.';

  @override
  String get receivingAccounts => 'حسابات الاستلام';

  @override
  String get receivingAccountsNote =>
      'أي حساب جديد بيتراجع من فريق أضمن قبل ما يستقبل فلوس.';

  @override
  String get recentActivity => 'آخر الحركات';

  @override
  String get referenceNumber => 'الرقم المرجعي';

  @override
  String get refundsTotal => 'مستردات';

  @override
  String get removeAccount => 'إيقاف الحساب';

  @override
  String get removeAccountConfirm =>
      'مش هتقدر تستخدم الحساب ده تاني في طلبات جديدة.';

  @override
  String get searchByReference => 'ابحث برقم الطلب أو المرجع';

  @override
  String get sendPayoutRequest => 'إرسال طلب السحب';

  @override
  String get sourceStore => 'مبيعات المتجر';

  @override
  String get testTag => 'تجريبي';

  @override
  String get totalSales => 'إجمالي المبيعات';

  @override
  String get transactionDetails => 'تفاصيل العملية';

  @override
  String get transactionHistory => 'سجل المعاملات';

  @override
  String get transferReference => 'مرجع التحويل';

  @override
  String get viewAll => 'عرض الكل';

  @override
  String get walletNumberHint => 'رقم المحفظة';

  @override
  String get walletProviderHint => 'مزود المحفظة (فودافون كاش، اتصالات كاش…)';

  @override
  String get walletTestNotice =>
      'أرصدة تجريبية: الأموال الحقيقية مقفولة، والمبالغ دي مش فلوس حقيقية قابلة للتحويل.';

  @override
  String activityPayment(String ref) {
    return 'دفع $ref';
  }

  @override
  String activityRefund(String ref) {
    return 'استرداد $ref';
  }

  @override
  String activityPayout(String ref) {
    return 'طلب سحب $ref';
  }

  @override
  String orderRef(String ref) {
    return 'طلب $ref';
  }

  @override
  String payoutMinimum(String amount) {
    return 'الحد الأدنى $amount';
  }

  @override
  String payoutRequestResult(String number) {
    return 'رقم الطلب #$number. فريق أضمن هيراجعه ويعتمده، ومفيش فلوس بتتحرك قبل الاعتماد.';
  }

  @override
  String payoutConfirmBody(String amount, String destination) {
    return 'هتطلب سحب $amount على $destination. الطلب بيتراجع ويتعتمد من فريق أضمن.';
  }

  @override
  String get noEarningsYet =>
      'لسه مفيش مستحقات ليك. لما تبيع في متجرك أو كبائع في صفقة محمية، مستحقاتك هتظهر هنا.';

  @override
  String get acceptRefundNote =>
      'القبول بيطلب استرداد للوحدات المرتجعة بسعر الشراء المسجل. فريق أضمن هو اللي بيعتمد ويحوّل.';

  @override
  String get acceptReturnRefund => 'قبول الإرجاع وطلب الاسترداد';

  @override
  String get addEvidenceFile => 'إرفاق دليل';

  @override
  String get againstYou => 'مفتوح عليك';

  @override
  String get approveReturn => 'الموافقة على الإرجاع';

  @override
  String get buyerParty => 'المشتري';

  @override
  String get chooseItemToReturn => 'اختار منتج واحد على الأقل وكميته';

  @override
  String get chooseReason => 'اختار السبب';

  @override
  String get claimedAmount => 'المبلغ المطلوب';

  @override
  String get contactSupportAboutDispute => 'تواصل مع الدعم بخصوص النزاع';

  @override
  String get decFullRefund => 'استرداد كامل';

  @override
  String get decPartialRefund => 'استرداد جزئي';

  @override
  String get decRejectClaim => 'رفض المطالبة';

  @override
  String get decReleaseToSeller => 'المبلغ للبائع';

  @override
  String get decReplacement => 'استبدال المنتج';

  @override
  String get decReturnRequired => 'مطلوب إرجاع المنتج';

  @override
  String get describeMore => 'اشرح السبب في 10 حروف على الأقل';

  @override
  String get describeMore20 => 'احكي اللي حصل في 20 حرف على الأقل';

  @override
  String get disputeConversation => 'الردود';

  @override
  String get disputeDescriptionHint => 'احكي اللي حصل بالتفصيل';

  @override
  String get disputeFreezeNote =>
      'طول ما النزاع مفتوح، مستحقات البائع عن الطلب ده بتفضل متجمّدة لحد ما فريق أضمن ياخد قراره.';

  @override
  String get disputeFundsFrozen =>
      'المبلغ المتعلق بالنزاع متجمّد لحد قرار فريق أضمن.';

  @override
  String get disputeLabel => 'نزاع';

  @override
  String get disputeOpened => 'تم فتح النزاع';

  @override
  String get disputeReasonTitle => 'نوع المشكلة';

  @override
  String get disputeTryFirst =>
      'جرّب الأول تتواصل مع البائع أو تطلب إرجاع. لو المشكلة ما اتحلتش، افتح نزاع.';

  @override
  String get drNotReceived => 'ما استلمتش الطلب';

  @override
  String get drSellerUnresponsive => 'البائع مش بيرد';

  @override
  String get dspAwaitingInfo => 'مطلوب معلومات';

  @override
  String get dspClosed => 'مغلق';

  @override
  String get dspOpen => 'مفتوح';

  @override
  String get dspResolved => 'صدر القرار';

  @override
  String get dspUnderReview => 'قيد المراجعة';

  @override
  String get edmnDecision => 'قرار فريق أضمن';

  @override
  String get escalateHint => 'اشرح ليه محتاج فريق أضمن يتدخل';

  @override
  String get escalateToEdmn => 'تحويل لفريق أضمن (نزاع)';

  @override
  String get evidenceTitle => 'الأدلة';

  @override
  String get iShippedItBack => 'بعت المنتج للبائع';

  @override
  String get includeShippingRefund => 'استرداد مصاريف الشحن كمان';

  @override
  String get markReturnReceived => 'استلمت المنتج المرتجع';

  @override
  String get myDisputes => 'النزاعات';

  @override
  String get myReturns => 'طلبات الإرجاع';

  @override
  String get noDisputes => 'مفيش نزاعات';

  @override
  String get noMessagesYet => 'لسه مفيش ردود';

  @override
  String get noReturns => 'مفيش طلبات إرجاع';

  @override
  String get openDispute => 'فتح نزاع';

  @override
  String get orderRefLabel => 'طلب';

  @override
  String get photosRequired => 'ارفع صور توضّح المشكلة';

  @override
  String get publishReview => 'نشر التقييم';

  @override
  String get rateProducts => 'قيّم المنتجات';

  @override
  String get reasonWindowClosed => 'انتهت مدة الإرجاع لهذا السبب';

  @override
  String get refundByEdmnNote =>
      'الاسترداد بيتعتمد ويتحوّل من فريق أضمن لوسيلة الدفع الأصلية — مش من التطبيق.';

  @override
  String get refundRequested => 'تم طلب الاسترداد';

  @override
  String get rejectReasonHint => 'سبب الرفض (بيظهر للمشتري)';

  @override
  String get rejectReturn => 'رفض الإرجاع';

  @override
  String get requestReturn => 'طلب إرجاع';

  @override
  String get restockItems => 'رجّع الكمية للمخزون';

  @override
  String get retApproved => 'اتقبل';

  @override
  String get retDisputed => 'محوّل لفريق أضمن';

  @override
  String get retInTransit => 'في الطريق للبائع';

  @override
  String get retReceived => 'البائع استلم';

  @override
  String get retRefundPending => 'الاسترداد قيد الاعتماد';

  @override
  String get retRefunded => 'المبلغ اترد';

  @override
  String get retRejected => 'مرفوض';

  @override
  String get retRequested => 'تم الطلب';

  @override
  String get returnDescriptionHint => 'اشرح سبب الإرجاع بالتفصيل';

  @override
  String get returnLabel => 'إرجاع';

  @override
  String get returnNotDelivered =>
      'تقدر تطلب الإرجاع بعد ما تأكّد استلام الطلب.';

  @override
  String get returnNothingLeft =>
      'كل الوحدات في الطلب ده اترجعت أو عليها طلب إرجاع.';

  @override
  String get returnReason => 'سبب الإرجاع';

  @override
  String get returnRefundNote =>
      'لو الإرجاع اتقبل، الاسترداد بيتعتمد من فريق أضمن ويرجع لوسيلة الدفع الأصلية.';

  @override
  String get returnRequestSent => 'تم إرسال طلب الإرجاع';

  @override
  String get returnShipBuyerPays => 'مصاريف شحن المرتجع على المشتري';

  @override
  String get returnShipByReason =>
      'مصاريف الشحن حسب السبب: على البائع لو المنتج معيب أو مختلف';

  @override
  String get returnShipSellerPays => 'مصاريف شحن المرتجع على البائع';

  @override
  String get returnWindowClosed =>
      'انتهت مدة الإرجاع. لو المنتج معيب، تقدر تفتح نزاع.';

  @override
  String get returnWindowTitle => 'مدة الإرجاع';

  @override
  String get returnedItems => 'المنتجات المرتجعة';

  @override
  String get reviewAfterDelivery => 'التقييم متاح بعد استلام الطلب.';

  @override
  String get reviewBodyHint => 'اكتب رأيك (اختياري)';

  @override
  String get reviewPublished => 'تم نشر التقييم';

  @override
  String get reviewTitleHint => 'عنوان التقييم (اختياري)';

  @override
  String get reviewVerifiedNote =>
      'التقييم متاح بس للمشتري الفعلي، ومرة واحدة لكل منتج ولكل طلب.';

  @override
  String get reviewed => 'اتقيّم';

  @override
  String get rrChangedMind => 'غيرت رأيي';

  @override
  String get rrCounterfeit => 'شاكك إنه مش أصلي';

  @override
  String get rrDamaged => 'وصل تالف';

  @override
  String get rrDefective => 'معيب / مش شغال';

  @override
  String get rrMissingParts => 'ناقص أجزاء';

  @override
  String get rrNotAsDescribed => 'مش مطابق للوصف';

  @override
  String get rrOther => 'سبب تاني';

  @override
  String get rrWrongItem => 'منتج مختلف';

  @override
  String get sellerParty => 'البائع';

  @override
  String get sendReturnRequest => 'إرسال طلب الإرجاع';

  @override
  String get shipBackTitle => 'ابعت المنتج على';

  @override
  String get startInspection => 'بدء الفحص';

  @override
  String get storeDecision => 'قرار البائع';

  @override
  String get storeDisputes => 'نزاعات المتجر';

  @override
  String get storeReturnRequests => 'مرتجعات المتجر';

  @override
  String get theClaim => 'المطالبة';

  @override
  String get viewDispute => 'عرض النزاع';

  @override
  String get whichItems => 'هترجع إيه؟';

  @override
  String get writeReview => 'اكتب تقييم';

  @override
  String get youOpenedIt => 'أنت فتحته';

  @override
  String changeOfMindUntil(String date) {
    return 'الإرجاع لأي سبب لحد $date';
  }

  @override
  String protectedUntil(String date) {
    return 'المنتج المعيب أو المختلف لحد $date';
  }

  @override
  String shippedBackWith(String carrier, String tracking) {
    return 'اتشحن مع $carrier — رقم التتبع $tracking';
  }

  @override
  String rateStore(String store) {
    return 'قيّم المتجر $store';
  }

  @override
  String starRatingLabel(int count) {
    return '$count من 5 نجوم';
  }

  @override
  String evidenceLabel(int max) {
    return 'صور أو مستندات (حتى $max)';
  }

  @override
  String returnWindowBody(int days, int statutory) {
    return 'مدة الإرجاع $days يوم من الاستلام (الحد القانوني $statutory يوم).';
  }

  @override
  String returnableOf(int n, int total) {
    return 'متاح للإرجاع $n من $total';
  }

  @override
  String get disputeClaimHint => 'المبلغ اللي بتطالب بيه بالجنيه (اختياري)';

  @override
  String get previousPage => 'الصفحة السابقة';

  @override
  String get downloadPdf => 'تنزيل ملف PDF';

  @override
  String get activityMoneyModeUnknown =>
      'نوع الأموال لهذه العملية القديمة غير متاح. راجع الدعم للتأكد.';

  @override
  String get payoutNetAmount => 'صافي المبلغ المتوقع استلامه';

  @override
  String get confirmPasswordHint => 'أكّد كلمة المرور الجديدة';

  @override
  String get devicePushNote =>
      'إشعارات الموبايل (Push) بتشتغل لما تسمح للتطبيق بيها من إعدادات جهازك.';

  @override
  String get haveResetLink => 'معايا رابط إعادة التعيين';

  @override
  String get markAllRead => 'تعليم الكل كمقروء';

  @override
  String get messageNotifications => 'تنبيهات الرسائل';

  @override
  String get noNotifications => 'مفيش إشعارات لحد دلوقتي';

  @override
  String get noUnreadNotifications => 'مفيش إشعارات جديدة';

  @override
  String get notificationSettings => 'إعدادات الإشعارات';

  @override
  String get passwordChangedBody =>
      'اتسجّل خروجك من كل الأجهزة. ادخل بكلمة المرور الجديدة.';

  @override
  String get passwordRules => '8 حروف على الأقل، وفيها حروف وأرقام.';

  @override
  String get passwordsDoNotMatch => 'كلمتين المرور مش متطابقين';

  @override
  String get pasteResetLink => 'الصق رابط إعادة التعيين اللي وصلك';

  @override
  String get prefEmail => 'إيميل لما ما أكونش متصل';

  @override
  String get prefEmailHint => 'بعد فترة لو الرسالة ما اتقرتش';

  @override
  String get prefInApp => 'داخل التطبيق';

  @override
  String get prefPush => 'إشعارات Push';

  @override
  String get prefPushHint => 'على الأجهزة اللي فعّلتها';

  @override
  String get prefPushPreview => 'عرض نص الرسالة في الإشعار';

  @override
  String get prefPushPreviewHint => 'مقفول افتراضيًا لحماية خصوصيتك';

  @override
  String get appPushSection => 'إشعارات التطبيق';

  @override
  String get prefOrdersPush => 'طلباتي';

  @override
  String get prefOrdersPushHint => 'تأكيد الدفع، الشحن، الاستلام، الاسترجاع';

  @override
  String get prefDealsPush => 'صفقاتي';

  @override
  String get prefDealsPushHint => 'دعوات الصفقات والنزاعات';

  @override
  String get prefWalletPush => 'محفظتي';

  @override
  String get prefWalletPushHint => 'الشحن، السحب، تحرير الأموال';

  @override
  String get prefStaffPush => 'طلبات الموافقة والبلاغات';

  @override
  String get prefStaffPushHint => 'للموظفين فقط';

  @override
  String get pushBannerView => 'عرض';

  @override
  String get pushExplainerTitle => 'خلي أضمن يبلّغك';

  @override
  String get pushExplainerBody =>
      'علشان نبلغك بحالة طلبك وفلوسك لحظة بلحظة، فعّل إشعارات الموبايل.';

  @override
  String get pushExplainerEnable => 'فعّل الإشعارات';

  @override
  String get pushExplainerLater => 'مش دلوقتي';

  @override
  String get pushEnableFromSettings => 'تفعيل إشعارات الموبايل على الجهاز ده';

  @override
  String get photoCaptureNow => '📷 صوّر دلوقتي';

  @override
  String get photoPickFromGallery => '🖼️ اختار من الصور';

  @override
  String get photoPickFile => '📄 اختار ملف';

  @override
  String get prefSound => 'صوت التنبيه';

  @override
  String get requestNewResetLink => 'اطلب رابط جديد';

  @override
  String get resetLinkInvalid =>
      'الرابط ده مش صحيح. الصق الرابط كامل زي ما وصلك.';

  @override
  String get resetPasswordBody =>
      'اختار كلمة مرور جديدة. الرابط بيستخدم مرة واحدة وليه مدة صلاحية.';

  @override
  String get resetPasswordTitle => 'إعادة تعيين كلمة المرور';

  @override
  String get saveNewPassword => 'حفظ كلمة المرور الجديدة';

  @override
  String get securityNotificationsNote =>
      'إشعارات الأمان بتوصلك دايمًا ومش بتتقفل من هنا.';

  @override
  String unreadCount(int n) {
    return 'غير مقروءة ($n)';
  }

  @override
  String get resetLinkExpired =>
      'الرابط ده انتهت صلاحيته أو اتستخدم قبل كده، أو اتطلب رابط أحدث منه. اطلب رابط جديد.';

  @override
  String get wishlistTitle => 'المفضلة';

  @override
  String get wishlistEmpty => 'المفضلة فاضية';

  @override
  String get wishlistEmptyHint =>
      'احفظ المنتجات اللي عجبتك بالضغط على القلب، وهتلاقيها هنا. المنتجات غير المتاحة دلوقتي مش بتظهر.';

  @override
  String get wishlistAdd => 'أضف للمفضلة';

  @override
  String get wishlistRemove => 'شيل من المفضلة';

  @override
  String get wishlistAdded => 'اتضاف للمفضلة';

  @override
  String get wishlistRemoved => 'اتشال من المفضلة';

  @override
  String get pageNotFoundTitle => 'الصفحة دي مش موجودة';

  @override
  String get pageNotFoundBody =>
      'الرابط غير صحيح أو مبقاش متاح. ارجع للرئيسية وكمّل من هناك.';

  @override
  String get adminDashboard => 'لوحة القيادة';

  @override
  String get adminRangeToday => 'اليوم';

  @override
  String get adminRange7d => '٧ أيام';

  @override
  String get adminRange30d => '٣٠ يوم';

  @override
  String get adminRange90d => '٩٠ يوم';

  @override
  String get adminRange365d => 'سنة';

  @override
  String get adminKpiGmv => 'إجمالي قيمة البضائع (GMV)';

  @override
  String get adminKpiRevenue => 'إيرادات أضمن';

  @override
  String get adminKpiOrders => 'الطلبات (المدفوعة / الكل)';

  @override
  String get adminKpiDeals => 'الصفقات المحمية';

  @override
  String get adminKpiBuyers => 'مشترون نشطون';

  @override
  String get adminKpiSellers => 'بائعون نشطون';

  @override
  String get adminKpiReturnRate => 'نسبة المرتجعات';

  @override
  String get adminKpiDisputeRate => 'نسبة النزاعات';

  @override
  String get adminQueues => 'قوائم الانتظار التشغيلية';

  @override
  String get adminQueueSellers => 'طلبات بائعين للمراجعة';

  @override
  String get adminQueueProducts => 'منتجات للمراجعة';

  @override
  String get adminQueuePayments => 'مدفوعات للتحقق';

  @override
  String get adminQueueWithdrawals => 'سحوبات قيد التنفيذ';

  @override
  String get adminQueueRefunds => 'مستردات بانتظار الصرف';

  @override
  String get adminQueueDisputes => 'نزاعات مفتوحة';

  @override
  String get adminQueueTickets => 'تذاكر دعم مفتوحة';

  @override
  String get adminQueueDeliveries => 'شحنات بلا تأكيد استلام';

  @override
  String get adminTopCategories => 'أعلى التصنيفات';

  @override
  String get adminTopSellers => 'أعلى البائعين';

  @override
  String get adminNoData => 'لا توجد بيانات في الفترة دي';

  @override
  String get adminTestMoneyNotice =>
      'كل المبالغ هنا من مدفوعات تجريبية وليست إيرادات حقيقية.';

  @override
  String get adminReadOnlyNotice =>
      'عرض فقط: الموافقات والإجراءات المالية من لوحة الإدارة على الويب.';

  @override
  String get adminAccount => 'الحساب والأمان';

  @override
  String get adminMonitoring => 'المتابعة';

  @override
  String get adminSellerApplications => 'طلبات البائعين';

  @override
  String get adminIdentityReviews => 'التحقق من الهوية (KYC)';

  @override
  String get adminOrders => 'الطلبات والشحن';

  @override
  String get adminDeals => 'الصفقات المضمونة';

  @override
  String get adminDisputes => 'النزاعات والشكاوى';

  @override
  String get adminAccountClosures => 'طلبات إغلاق الحسابات';

  @override
  String get adminAuditLog => 'سجل العمليات';

  @override
  String get adminTabPending => 'قيد المراجعة';

  @override
  String get adminTabNeedsInfo => 'بانتظار معلومات';

  @override
  String get adminTabWaitingCustomer => 'بانتظار العميل';

  @override
  String get adminTabApproved => 'تم التحقق';

  @override
  String get adminTabRejected => 'مرفوض';

  @override
  String get adminTabAllOrders => 'كل الطلبات';

  @override
  String get adminTabFollowUp => 'شحنات بلا تأكيد استلام';

  @override
  String get adminTabActive => 'جارية';

  @override
  String get adminTabDisputed => 'متنازع عليها';

  @override
  String get adminTabDone => 'منتهية';

  @override
  String get adminTabOpen => 'مفتوحة';

  @override
  String get adminTabMine => 'مسندة إليّ';

  @override
  String get adminTabClosed => 'منتهية';

  @override
  String get adminEmptyList => 'مفيش عناصر هنا دلوقتي';

  @override
  String get adminLoadMore => 'عرض المزيد';

  @override
  String get adminDocsComplete => 'المستندات كاملة';

  @override
  String get adminDocsMissing => 'مستندات ناقصة';

  @override
  String get adminSellerUnconfirmed => 'البائع لم ينضم بعد';

  @override
  String get adminKindDeal => 'صفقة مضمونة';

  @override
  String get adminKindReturn => 'مرتجع';

  @override
  String get adminKindOrder => 'طلب';

  @override
  String get adminAssignedToMe => 'مسند إليك';

  @override
  String get adminSearchOrders => 'رقم الطلب أو اسم العميل';

  @override
  String get adminDecisionsOnWeb =>
      'عرض فقط. القرارات (موافقة/رفض، حسم النزاع، إتاحة الأموال) من لوحة الإدارة على الويب، والأسماء مختصرة لحماية البيانات.';

  @override
  String get adminStatusPendingReview => 'قيد المراجعة';

  @override
  String get adminStatusMoreInfo => 'مطلوب معلومات';

  @override
  String get adminStatusApproved => 'مقبول';

  @override
  String get adminStatusRejected => 'مرفوض';

  @override
  String get adminStatusReverify => 'إعادة تحقق';

  @override
  String get adminStatusOpen => 'مفتوح';

  @override
  String get adminStatusUnderReview => 'تحت المراجعة';

  @override
  String get adminStatusAwaitingInfo => 'بانتظار معلومات';

  @override
  String get adminStatusResolved => 'تم الحسم';

  @override
  String get adminStatusClosed => 'مغلق';

  @override
  String get adminStatusActive => 'نشطة';

  @override
  String get adminStatusDisputed => 'عليها نزاع';

  @override
  String get adminStatusRefunded => 'مستردة';

  @override
  String get adminStatusShipped => 'في الطريق';

  @override
  String get adminSectionSummary => 'الملخص';

  @override
  String get adminSectionTimeline => 'سجل الحالة';

  @override
  String get adminSectionChecklist => 'قائمة المتطلبات';

  @override
  String get adminSectionDocuments => 'المستندات (بيانات فقط)';

  @override
  String get adminSectionReviewTrail => 'سجل المراجعة';

  @override
  String get adminSectionItems => 'المنتجات';

  @override
  String get adminSectionShipment => 'الشحنة';

  @override
  String get adminSectionTracking => 'تتبع الشحن';

  @override
  String get adminSectionMessages => 'الرسائل والملاحظات';

  @override
  String get adminSectionEvidence => 'الأدلة (بيانات فقط)';

  @override
  String get adminSectionDisputes => 'النزاعات المرتبطة';

  @override
  String get adminFieldStatus => 'الحالة';

  @override
  String get adminFieldType => 'النوع';

  @override
  String get adminFieldRisk => 'المخاطر';

  @override
  String get adminFieldGovernorate => 'المحافظة';

  @override
  String get adminFieldStore => 'المتجر';

  @override
  String get adminFieldSubmitted => 'تاريخ الإرسال';

  @override
  String get adminFieldReviewed => 'تاريخ المراجعة';

  @override
  String get adminFieldReviewer => 'المراجِع';

  @override
  String get adminFieldReason => 'السبب';

  @override
  String get adminFieldCustomer => 'العميل';

  @override
  String get adminFieldPlaced => 'تاريخ الطلب';

  @override
  String get adminFieldPaid => 'تاريخ الدفع';

  @override
  String get adminFieldMerchandise => 'المنتجات';

  @override
  String get adminFieldShipping => 'الشحن';

  @override
  String get adminFieldGrand => 'الإجمالي';

  @override
  String get adminFieldPayment => 'الدفع';

  @override
  String get adminFieldCarrier => 'شركة الشحن';

  @override
  String get adminFieldTracking => 'رقم التتبع';

  @override
  String get adminFieldExpected => 'الموعد المتوقع';

  @override
  String get adminFieldBuyer => 'المشتري';

  @override
  String get adminFieldSeller => 'البائع';

  @override
  String get adminFieldBuyerPays => 'يدفع المشتري';

  @override
  String get adminFieldSellerGets => 'يستلم البائع';

  @override
  String get adminFieldDealTotal => 'قيمة الصفقة';

  @override
  String get adminFieldHold => 'تجميد مالي';

  @override
  String get adminFieldEvidence => 'صور الأدلة';

  @override
  String get adminFieldClaimant => 'المدّعي';

  @override
  String get adminFieldRespondent => 'المدّعى عليه';

  @override
  String get adminFieldAssignee => 'المسؤول';

  @override
  String get adminFieldClaimed => 'المبلغ المطالب';

  @override
  String get adminFieldSubject => 'مرتبط بـ';

  @override
  String get adminFieldReasonCode => 'السبب';

  @override
  String get adminYes => 'نعم';

  @override
  String get adminNo => 'لا';

  @override
  String get adminUnassigned => 'غير مسند';

  @override
  String get adminInternalNote => 'ملاحظة داخلية';

  @override
  String get adminAssign => 'إسناد';

  @override
  String get adminAssignTo => 'إسناد النزاع إلى';

  @override
  String get adminAddNote => 'إضافة ملاحظة داخلية';

  @override
  String get adminNoteHint => 'الملاحظة تظهر لفريق أضمن فقط، ولا تصل للأطراف';

  @override
  String get adminSave => 'حفظ';

  @override
  String get adminCancel => 'إلغاء';

  @override
  String get adminAssigned => 'تم إسناد النزاع';

  @override
  String get adminNoteAdded => 'تمت إضافة الملاحظة';

  @override
  String get adminMe => 'أنا';

  @override
  String get adminDocsNoPermission => 'عرض المستندات يحتاج صلاحية المستندات';

  @override
  String get adminSearch => 'بحث';

  @override
  String get adminActorAll => 'الكل';

  @override
  String get adminFilterAction => 'اسم الإجراء (مثال: dispute)';

  @override
  String get adminNoTimeline => 'لا توجد أحداث بعد';

  @override
  String get storeMedia => 'صور المتجر';

  @override
  String get storeBannerLabel => 'صورة الغلاف';

  @override
  String get storeLogoLabel => 'الشعار';

  @override
  String get changeBanner => 'تغيير الغلاف';

  @override
  String get changeLogo => 'تغيير الشعار';

  @override
  String get storeMediaHint =>
      'صور JPG أو PNG أو WebP فقط. السيرفر بيراجع الملف قبل ما يظهر للعملاء.';

  @override
  String get storeMediaSaved => 'اتحفظت صورة المتجر';

  @override
  String get markOutOfStock => 'وقف البيع (نفد المخزون)';

  @override
  String get markOutOfStockConfirm =>
      'المخزون هيتصفّر ما عدا الكميات المحجوزة لطلبات قائمة. تقدر تزوده تاني من المخزون.';

  @override
  String get markedOutOfStock => 'اتوقف البيع على المنتج';

  @override
  String get archiveProduct => 'أرشفة المنتج';

  @override
  String get archiveProductConfirm =>
      'المنتج هيختفي من المتجر، وسجل الطلبات القديمة هيفضل زي ما هو. مش هتقدر ترجعه من التطبيق.';

  @override
  String get productArchivedDone => 'اتأرشف المنتج';

  @override
  String get confirmAction => 'تأكيد';

  @override
  String get qtyIncrease => 'زيادة الكمية';

  @override
  String get qtyDecrease => 'تقليل الكمية';

  @override
  String get addProductPhoto => 'إضافة صورة للمنتج';

  @override
  String get searchGovernorate => 'ابحث عن المحافظة';

  @override
  String get noGovernorates => 'لا توجد محافظات متاحة حاليًا';

  @override
  String get noGovernorateMatch => 'لا توجد محافظة بهذا الاسم';

  @override
  String get governorateUnavailable =>
      'هذه المحافظة غير متاحة. اختر محافظة من القائمة';

  @override
  String get copyPhone => 'نسخ رقم الهاتف';

  @override
  String get copiedToClipboard => 'تم النسخ';

  @override
  String get copyTrackingNumber => 'نسخ رقم التتبع';

  @override
  String get downloadReceipt => 'تحميل الإيصال';

  @override
  String get receiptFailed => 'تعذر تحميل الإيصال. حاول تاني';

  @override
  String get soAwaitingPayment => 'بانتظار دفع المشتري';

  @override
  String get soPaymentReview => 'الدفع قيد المراجعة';

  @override
  String get soPreparing => 'قيد التجهيز';

  @override
  String get soShipped => 'تم الشحن';

  @override
  String get soAwaitingBuyer => 'تم التوصيل – بانتظار تأكيد المشتري';

  @override
  String get soReceived => 'استلمه المشتري – المستحقات قيد المراجعة';

  @override
  String get soCompleted => 'مكتمل';

  @override
  String get soDeliveryFailed => 'تعذّر التوصيل';

  @override
  String get soCancelled => 'ملغي';

  @override
  String get soHintAwaitingPayment =>
      'لم يتم تأكيد دفع المشتري بعد. لا تجهّز الطلب حتى يتم تأكيد الدفع.';

  @override
  String get soHintPaid => 'تم تأكيد الدفع. راجع الطلب ثم اضغط «تأكيد الطلب».';

  @override
  String get soHintConfirmed =>
      'أكدت الطلب. ابدأ تجهيزه أو حدّده جاهزًا للشحن.';

  @override
  String get soHintProcessing =>
      'الطلب قيد التجهيز. عند الانتهاء حدّده «جاهز للشحن».';

  @override
  String get soHintReady =>
      'الطلب جاهز. سجّل بيانات الشحنة وبوليصة الشحن ثم أكّد الشحن.';

  @override
  String get soHintShipped =>
      'الطلب في الطريق إلى المشتري. لا يلزم أي إجراء منك الآن.';

  @override
  String get soHintAwaitingBuyer =>
      'تم التوصيل. أمام المشتري مهلة لتأكيد الاستلام أو الإبلاغ عن مشكلة.';

  @override
  String get soHintReceived =>
      'استلم المشتري الطلب. مستحقاتك معلّقة حتى تراجعها أضمن وتعتمدها.';

  @override
  String get soHintCompleted => 'اكتمل الطلب واعتمدت أضمن تحويل مستحقاته.';

  @override
  String get soHintFailed =>
      'تعذّر توصيل الطلب. سيتواصل معك فريق أضمن بشأن الخطوات التالية.';

  @override
  String get soHintCancelled => 'تم إلغاء الطلب. لا تقم بشحنه.';

  @override
  String get adminReturns => 'المرتجعات';

  @override
  String get adminAlertsInbox => 'التنبيهات التشغيلية';

  @override
  String get adminCustomers => 'العملاء';

  @override
  String get adminSupportInbox => 'تذاكر الدعم';

  @override
  String get adminTabReturnsPending => 'بانتظار القرار';

  @override
  String get adminTabReturnsActive => 'قيد التنفيذ';

  @override
  String get adminTabReturnsDone => 'منتهية أو محوّلة';

  @override
  String get adminSearchReturns => 'ابحث برقم المرتجع';

  @override
  String get adminCod => 'الدفع عند الاستلام (COD)';

  @override
  String get adminTabCodAwaiting => 'بانتظار كشف الشحن';

  @override
  String get adminTabCodShortfalls => 'عجز مفتوح';

  @override
  String get adminStatusCodCollected => 'اتسلّم، بانتظار التحصيل';

  @override
  String get adminSearchCustomers => 'ابحث بالاسم أو البريد أو الموبايل';

  @override
  String get adminTabAllAlerts => 'الكل';

  @override
  String get adminStageDue => 'مستحق';

  @override
  String get adminStageOverdue => 'متأخر';

  @override
  String get adminStagePre => 'قبل الموعد';

  @override
  String get adminTabAllCustomers => 'كل العملاء';

  @override
  String get adminStatusReturnRequested => 'طلب إرجاع جديد';

  @override
  String get adminStatusReturnInTransit => 'في الطريق للبائع';

  @override
  String get adminStatusReturnReceived => 'استلمه البائع';

  @override
  String get adminStatusReturnInspection => 'قيد الفحص';

  @override
  String get adminStatusRefundPending => 'الاسترداد بانتظار الاعتماد';

  @override
  String get adminStatusInProgress => 'قيد المعالجة';

  @override
  String get adminStatusWaitingCustomer => 'بانتظار العميل';

  @override
  String get adminStatusWaitingSeller => 'بانتظار البائع';

  @override
  String get adminStatusEscalated => 'محوّلة لمستوى أعلى';

  @override
  String get adminStatusSuspended => 'موقوف';

  @override
  String get adminRetNextRequested =>
      'مراجعة الطلب وقبوله أو رفضه (البائع في تطبيقه أو الإدارة من لوحة الويب)';

  @override
  String get adminRetNextApproved => 'بانتظار شحن المنتج من العميل';

  @override
  String get adminRetNextInTransit => 'تسجيل استلام المرتجع';

  @override
  String get adminRetNextReceived => 'بدء الفحص';

  @override
  String get adminRetNextInspection =>
      'قرار الاسترداد (يصرفه فريق المالية بموافقة شخصين)';

  @override
  String get adminRetNextRefundPending =>
      'اعتماد وصرف الاسترداد من فريق المالية (شخصان)';

  @override
  String get adminRetNextClosed => 'لا شيء — مغلق';

  @override
  String get adminRetNextDisputed => 'يُتابع من خلال النزاع';

  @override
  String get adminFieldNextStep => 'الخطوة التالية';

  @override
  String get adminFieldRefund => 'مبلغ الاسترداد';

  @override
  String get adminFieldEvidenceCount => 'صور الإثبات';

  @override
  String get adminFieldStatutory => 'ضمن المدة القانونية';

  @override
  String get adminFieldDecision => 'سبب القرار';

  @override
  String get adminFieldInspection => 'ملاحظة الفحص';

  @override
  String get adminFieldEmail => 'البريد الإلكتروني';

  @override
  String get adminFieldUserId => 'معرف المستخدم';

  @override
  String get adminFieldPhone => 'الموبايل';

  @override
  String get adminVerified => 'موثّق';

  @override
  String get adminNotVerified => 'غير موثّق';

  @override
  String get adminFieldLastLogin => 'آخر دخول';

  @override
  String get adminFieldJoined => 'تاريخ التسجيل';

  @override
  String get adminSectionAddresses => 'العناوين (المدينة والمحافظة فقط)';

  @override
  String get adminSectionActivity => 'النشاط';

  @override
  String get adminSectionRecentOrders => 'أحدث الطلبات';

  @override
  String get adminCountOrders => 'الطلبات';

  @override
  String get adminCountReturns => 'المرتجعات';

  @override
  String get adminCountDisputes => 'النزاعات';

  @override
  String get adminCountTickets => 'تذاكر الدعم';

  @override
  String get adminCountDeals => 'الصفقات المحمية';

  @override
  String get adminCountReviews => 'التقييمات';

  @override
  String get adminCustomerManageOnWeb =>
      'تغيير حالة العميل يتم من لوحة الويب فقط.';

  @override
  String get adminReturnsOnWeb =>
      'قرارات المرتجعات والاسترداد لا تتم من هذا التطبيق: البائع يقرر من تطبيقه، والاسترداد يعتمده ويصرفه فريق المالية من لوحة الويب بموافقة شخصين.';

  @override
  String get adminAlertsOnWeb =>
      'قواعد التنبيهات تُضبط من لوحة الويب. هذه القائمة للمتابعة فقط.';

  @override
  String get adminAlertRulesSection => 'القواعد المفعّلة';

  @override
  String adminAlertSent(int count) {
    return 'أُرسل $count مرة';
  }

  @override
  String get adminFieldPriority => 'الأولوية';

  @override
  String get adminFromSeller => 'من بائع';

  @override
  String get adminAttachment => 'مرفق';

  @override
  String get adminReply => 'الرد على العميل';

  @override
  String get adminReplyHint =>
      'يظهر الرد للعميل باسم فريق الدعم ويصله إشعار. الرد لا يغلق التذكرة ولا يقبل مرفقات.';

  @override
  String get adminReplySend => 'إرسال الرد';

  @override
  String get adminReplySent => 'تم إرسال الرد';

  @override
  String get adminSupportOnWeb =>
      'الإسناد وتغيير الحالة والملاحظات الداخلية تتم من لوحة الويب.';

  @override
  String get accountDeletion => 'حذف الحساب';

  @override
  String get accountDeletionBody =>
      'طلب حذف الحساب بيسجّل طلب عند فريق أضمن، ومش بيمسح أي حاجة في الحال. لو عندك عمليات أو مستحقات لسه مفتوحة هنقولك إيه اللي لازم يتقفل الأول. بيانات الطلبات والمدفوعات بتفضل محفوظة حسب سياسة الاحتفاظ.';

  @override
  String get accountDeletionReasonHint => 'سبب الحذف (اختياري)';

  @override
  String get accountDeletionSubmit => 'إرسال طلب حذف الحساب';

  @override
  String get accountDeletionConfirm =>
      'متأكد إنك عايز تطلب حذف حسابك؟ تقدر تلغي الطلب في أي وقت قبل ما يتنفّذ.';

  @override
  String get accountDeletionSent =>
      'اتسجّل طلبك، وفريق أضمن هيكمّله بعد مراجعة الحساب';

  @override
  String get accountDeletionPending => 'طلب حذف الحساب قيد التنفيذ';

  @override
  String get accountDeletionPendingBody =>
      'فريق أضمن هيكمّل إغلاق الحساب بعد ما يتأكد إن كل العمليات اتقفلت. تقدر تلغي الطلب في أي وقت.';

  @override
  String get accountDeletionBlockedTitle => 'مش هينفع تقفل حسابك دلوقتي';

  @override
  String get accountDeletionBlockedBody =>
      'خلّص العمليات دي الأول وبعدها تقدر تطلب حذف الحساب:';

  @override
  String get accountDeletionCancel => 'إلغاء طلب الحذف';

  @override
  String get accountDeletionCancelled => 'اتلغى طلب حذف الحساب';

  @override
  String get accountDeletionRequestedAt => 'تاريخ الطلب';

  @override
  String get accountDeletionCancelConfirm =>
      'متأكد إنك عايز تلغي طلب حذف الحساب؟ هيبقى حسابك شغال عادي.';

  @override
  String get marketingConsentLabel =>
      'أوافق على استقبال عروض ورسائل تسويق من أضمن (اختياري — تقدر تلغيها في أي وقت من الإعدادات)';

  @override
  String get marketingConsentTitle => 'رسائل وعروض التسويق';

  @override
  String get marketingConsentSubtitle =>
      'استقبال عروض ورسائل تسويق على موبايلك وبريدك. مقفولة افتراضيًا وتقدر تلغيها في أي وقت.';

  @override
  String get errorFeatureDisabled => 'الخاصية دي مش متاحة دلوقتي';

  @override
  String get walletBalanceLabel => 'رصيد المحفظة';

  @override
  String get walletDeposit => 'إيداع';

  @override
  String get depositTitle => 'إيداع في المحفظة';

  @override
  String get depositMethodLabel => 'طريقة الإيداع';

  @override
  String get depositMethodInstapay => 'إنستاباي';

  @override
  String get depositMethodBank => 'تحويل بنكي';

  @override
  String get depositMethodWallet => 'محفظة إلكترونية';

  @override
  String get depositMethodWalletHint =>
      'فودافون كاش، أورانج كاش، اتصالات كاش، WE Pay أو أي محفظة';

  @override
  String get depositTransferTo =>
      'حوّل المبلغ على الحساب ده، وبعدها ارفع صورة الإيصال';

  @override
  String depositRemainingToday(String amount) {
    return 'المتاح للإيداع النهاردة: $amount (الحد اليومي مشترك مع إيصالات الدفع)';
  }

  @override
  String depositOverLimit(String amount) {
    return 'المبلغ أكبر من المتاح للإيداع النهاردة ($amount)';
  }

  @override
  String get depositNoMethods => 'مفيش طرق إيداع متاحة دلوقتي';

  @override
  String get depositSubmit => 'إرسال الإيصال';

  @override
  String get depositSubmitted =>
      'الإيصال وصل وتحت المراجعة. هيتضاف لرصيدك بعد ما فريق أضمن يتأكد من التحويل.';

  @override
  String get depositsList => 'إيداعاتي';

  @override
  String get noDeposits => 'لسه معملتش أي إيداع';

  @override
  String get depositPending => 'قيد المراجعة';

  @override
  String get depositCredited => 'اتضاف لرصيدك';

  @override
  String get depositRejected => 'مرفوض';

  @override
  String get depositCancelled => 'ملغي';

  @override
  String depositRejectedReason(String reason) {
    return 'السبب: $reason';
  }

  @override
  String get depositCancel => 'إلغاء الإيداع';

  @override
  String depositPendingCount(String count) {
    return 'إيداعات قيد المراجعة: $count';
  }

  @override
  String get shopByCategory => 'اشترى حسب الفئة';

  @override
  String get offersLabel => 'عروض';

  @override
  String get homeLabel => 'المنزل';

  @override
  String discountPercentLabel(int percent) {
    return 'خصم $percent%';
  }

  @override
  String get searchHintPhones => 'آيفون 15';

  @override
  String get searchHintWatches => 'ساعة كاسيو';

  @override
  String get searchHintConsoles => 'بلايستيشن 5';

  @override
  String get searchHintAppliances => 'غسالة تورنيدو';

  @override
  String get captchaTitle => 'تأكيد إنك مش روبوت';

  @override
  String get captchaRequiredError =>
      'محتاجين نتأكد إنك مش روبوت قبل الدخول. كمّل التحقق وجرّب تاني.';

  @override
  String get captchaLoadFailed =>
      'تعذّر تحميل التحقق. اتأكد من الاتصال وحاول تاني.';

  @override
  String get safetyMenu => 'خيارات الأمان';

  @override
  String get reportListing => 'الإبلاغ عن الإعلان';

  @override
  String get reportStore => 'الإبلاغ عن المتجر';

  @override
  String get reportUser => 'الإبلاغ عن المستخدم';

  @override
  String get reportContentBody =>
      'البلاغ بيوصل لفريق أضمن للمراجعة. محدش بيتعاقب تلقائيًا.';

  @override
  String get reportReasonLoadFailed => 'تعذّر تحميل أسباب البلاغ. حاول تاني.';

  @override
  String get blockStore => 'حظر المتجر';

  @override
  String get blockUser => 'حظر المستخدم';

  @override
  String get blockConfirmBody =>
      'مش هتشوف منتجات الطرف ده ومش هيقدر يبعتلك رسائل. الطلبات والفلوس الجارية ما بتتأثرش.';

  @override
  String get blockDone => 'تم الحظر';

  @override
  String get unblock => 'فك الحظر';

  @override
  String get unblockDone => 'تم فك الحظر';

  @override
  String get blockedListTitle => 'المحظورون';

  @override
  String get blockedListEmpty => 'مفيش حد محظور';

  @override
  String get blockedListEmptyBody =>
      'لو حظرت متجر أو مستخدم هيظهر هنا وتقدر تفك الحظر في أي وقت.';

  @override
  String get blockedKindStore => 'متجر';

  @override
  String get blockedKindUser => 'مستخدم';

  @override
  String get privacyPolicy => 'سياسة الخصوصية';

  @override
  String get supportContact => 'الدعم والتواصل';

  @override
  String get adminSafetyReports => 'بلاغات السلامة';

  @override
  String get adminSafetyEmpty => 'مفيش بلاغات في الحالة دي';

  @override
  String get adminSafetyStatusNew => 'جديد';

  @override
  String get adminSafetyStatusReview => 'قيد المراجعة';

  @override
  String get adminSafetyStatusRemoved => 'تمت الإزالة';

  @override
  String get adminSafetyStatusRejected => 'مرفوض';

  @override
  String get adminSafetyStartReview => 'ابدأ المراجعة';

  @override
  String get adminSafetyRemove => 'إزالة';

  @override
  String get adminSafetyReject => 'رفض البلاغ';

  @override
  String get adminSafetyNoteHint => 'سبب القرار (مطلوب)';

  @override
  String get adminSafetyDecided => 'تم تسجيل القرار';

  @override
  String get adminSafetyReviewStarted => 'بدأت المراجعة';

  @override
  String get adminSafetyReasonSCAM => 'نصب أو احتيال';

  @override
  String get adminSafetyReasonPROHIBITED_ITEM => 'منتج ممنوع بيعه';

  @override
  String get adminSafetyReasonCOUNTERFEIT => 'منتج مقلّد أو مش أصلي';

  @override
  String get adminSafetyReasonINAPPROPRIATE => 'محتوى مش لائق';

  @override
  String get adminSafetyReasonHARASSMENT => 'إزعاج أو إساءة';

  @override
  String get adminSafetyReasonWRONG_INFO => 'بيانات أو صور مضللة';

  @override
  String get adminSafetyReasonOTHER => 'سبب تاني';

  @override
  String get showAllProducts => 'عرض كل المنتجات';

  @override
  String searchSuggestion(String query, String category) {
    return 'ملقيناش «$query» بالظبط، بس دي منتجات قسم «$category»';
  }

  @override
  String get browseCategory => 'تصفّح القسم';

  @override
  String get pickOnMap => '📍 حدد موقعي على الخريطة';

  @override
  String get mapPickerTitle => 'حدد العنوان على الخريطة';

  @override
  String get mapSearchHint => 'دوّر على منطقة أو شارع';

  @override
  String get myLocation => 'موقعي الحالي';

  @override
  String get confirmLocation => 'تأكيد الموقع';

  @override
  String get locatingAddress => 'بنحدد العنوان…';

  @override
  String get quickLocationTitle => 'موقع التوصيل';

  @override
  String get quickLocationBody =>
      'اختار المحافظة والمنطقة وشوف مصاريف الشحن ومدة التوصيل، من غير اسم أو رقم موبايل.';

  @override
  String get pinOptional => 'الدبوس على الخريطة (اختياري)';

  @override
  String get pinSet => 'الدبوس اتحط ✓';

  @override
  String get saveLocation => 'حفظ الموقع';

  @override
  String get quickLocationCardTitle => 'موقعك السريع';

  @override
  String get quickLocationUse => 'استخدمه كعنوان توصيل';

  @override
  String get quickLocationSuggest => 'مفيش عناوين محفوظة — احفظ موقعك كعنوان';

  @override
  String get addressUnknown => 'حرّك الخريطة لحد ما العنوان يظهر';

  @override
  String get deliveryEgyptOnly => 'التوصيل داخل مصر بس';

  @override
  String get openSettings => 'افتح الإعدادات';

  @override
  String get locationAutoFillNote =>
      'اتملت من الخريطة — كمّل رقم العمارة والدور والشقة';

  @override
  String get adminSafetyReasonDuplicate => 'بلاغ مكرر';

  @override
  String get adminSafetyReasonNotFound => 'الإعلان مش موجود';

  @override
  String get socialGoogleFailed => 'تعذّر الدخول بجوجل. جرّب تاني أو ادخل بالإيميل.';

  @override
  String get socialAppleFailed => 'تعذّر الدخول بآبل. جرّب تاني أو ادخل بالإيميل.';

  @override
  String get socialLinkFailed => 'تعذّر ربط الحساب. جرّب تاني.';

  @override
  String get socialEmailRegisteredTitle => 'الإيميل ده متسجل عندنا';

  @override
  String socialEmailRegisteredBody(String email) {
    return '$email\nاكتب كلمة مرور حسابك عشان نربط الحسابين.';
  }

  @override
  String get socialLinkAccount => 'ربط الحساب';

  @override
  String get socialPhoneTitle => 'رقم الموبايل';

  @override
  String get socialPhoneBody => 'محتاجين رقم موبايلك عشان الطلبات والتوصيل.';

  @override
  String get socialPhoneInvalid => 'الرقم مش صحيح أو متسجل على حساب تاني.';

  @override
  String get socialSignInGoogle => 'الدخول بحساب Google';

  @override
  String get socialSignInApple => 'الدخول بحساب Apple';

  @override
  String get later => 'بعدين';

  @override
  String get productSuspendedNotice => 'المنتج موقوف من فريق أضمن، والتعديل عليه مقفول لحد ما المراجعة تخلص.';

  @override
  String shareProductText(String name, String price, String link) {
    return 'شوف ده على أضمن: $name بـ $price $link';
  }

  @override
  String shareStoreText(String name, String link) {
    return 'شوف متجر $name على أضمن: $link';
  }

  @override
  String shareDealText(String title, String link) {
    return 'شوف الصفقة دي على أضمن: $title $link';
  }

  @override
  String get recentlyViewedTitle => 'شفتها قبل كده';

  @override
  String get clearHistory => 'مسح السجل';

  @override
  String get historyCleared => 'اتمسح سجل المشاهدة';

  @override
  String get emptyRecentlyViewed => 'لسه مشفتش منتجات';

  @override
  String get sellerPromotions => 'الكوبونات والعروض';

  @override
  String get createCoupon => 'إنشاء كوبون';

  @override
  String get myCoupons => 'كوبونات متجرك';

  @override
  String get myFlashDeals => 'عروض الفلاش بتاعتك';

  @override
  String get dealPrice => 'سعر العرض بالجنيه';

  @override
  String get dealQuantity => 'كمية العرض';

  @override
  String get startsAtLabel => 'يبدأ';

  @override
  String get endsAtLabel => 'ينتهي';

  @override
  String get couponType => 'نوع الخصم';

  @override
  String get typePercent => 'نسبة مئوية';

  @override
  String get typeFixed => 'مبلغ ثابت';

  @override
  String get typeFreeShipping => 'شحن مجاني';

  @override
  String get percentLabel => 'النسبة %';

  @override
  String get amountLabel => 'المبلغ بالجنيه';

  @override
  String get maxDiscountLabel => 'أقصى خصم (اختياري)';

  @override
  String get minOrderLabel => 'أقل قيمة طلب (اختياري)';

  @override
  String get usageLimitLabel => 'عدد الاستخدامات الكلي (اختياري)';

  @override
  String get perCustomerLimitLabel => 'مرات العميل الواحد';

  @override
  String get firstOrderOnlyLabel => 'أول طلب بس';

  @override
  String get stackWithFlashLabel => 'يتجمّع مع عروض الفلاش';

  @override
  String get couponCreated => 'اتعمل الكوبون وهو شغال دلوقتي';

  @override
  String get flashSubmitted => 'اتبعت العرض للمراجعة — هيوصلك إشعار لما يتقبل';

  @override
  String get noCouponsYet => 'لسه مفيش كوبونات';

  @override
  String get noFlashDealsYet => 'لسه مفيش عروض مقدمة';

  @override
  String get pauseLabel => 'إيقاف';

  @override
  String get resumeLabel => 'تشغيل';

  @override
  String get couponStatusDraft => 'مسودة';

  @override
  String get couponStatusPending => 'بانتظار الاعتماد';

  @override
  String get couponStatusActive => 'نشط';

  @override
  String get couponStatusPaused => 'موقوف مؤقتًا';

  @override
  String get couponStatusExpired => 'منتهي';

  @override
  String get flashStatusPending => 'بانتظار الاعتماد';

  @override
  String get flashStatusActive => 'شغال';

  @override
  String get flashStatusRejected => 'مرفوض';

  @override
  String get flashStatusEnded => 'انتهى';

  @override
  String get flashStatusCancelled => 'ملغي';

  @override
  String get flashReviewNote =>
      'العرض بيشتغل بعد اعتماد الإدارة، وسعره لازم يكون أقل من أقل سعر في آخر ٣٠ يوم';

  @override
  String soldOfLabel(String sold, String total) {
    return 'اتباع $sold من $total';
  }

  @override
  String get pickProduct => 'اختار المنتج';

  @override
  String get pickVariantOptional =>
      'النسخة (اختياري — بدونها العرض على كل النسخ)';

  @override
  String get allVariants => 'كل النسخ';

  @override
  String get conditionLabel => 'حالة المنتج';

  @override
  String get conditionNewAndUsed => 'جديد ومستعمل';

  @override
  String get conditionNewOnly => 'جديد فقط';

  @override
  String get adminPromotions => 'الكوبونات والعروض';

  @override
  String get adminPromotionsReadonlyNote =>
      'عرض فقط — الإنشاء والاعتماد من لوحة تحكم الويب';

  @override
  String get adminUsageReport => 'تقرير الاستخدام والتكلفة';

  @override
  String get adminAppliedCount => 'مطبّق';

  @override
  String get adminReservedCount => 'محجوز';

  @override
  String get adminReleasedCount => 'متحرر';

  @override
  String get adminDiscountCost => 'تكلفة الخصم الفعلية';

  @override
  String get adminBudgetCap => 'سقف الميزانية';

  @override
  String get adminBudgetRemaining => 'المتبقي من الميزانية';

  @override
  String get adminNoBudgetCap => 'بدون سقف';

  @override
  String get adminBaselinePrice => 'أقل سعر ٣٠ يوم';

  @override
  String get adminTabPaused => 'موقوف';

  @override
  String get adminTabExpired => 'منتهي';

  @override
  String get adminTabEnded => 'انتهى';

  @override
  String get adminTabAll => 'الكل';

  @override
  String get adminCoupons => 'الكوبونات';

  @override
  String get adminFlashDeals => 'عروض الفلاش';

  @override
  String get alertPriceDrop => 'نبّهني لو السعر نزل';

  @override
  String get alertBackInStock => 'نبّهني لما يرجع';

  @override
  String get alertOn => 'التنبيه شغّال';

  @override
  String get alertSetDone => 'تمام، هنبلغك';

  @override
  String get alertCancelledDone => 'اتلغى التنبيه';

  @override
  String installmentLine(int months, String amount) {
    return 'قسّطها على $months شهر: $amount في الشهر';
  }

  @override
  String get installmentMockNote => 'أسعار تجريبية للتجربة بس';

  @override
  String get classifieds => 'الإعلانات';

  @override
  String get classifiedsTagline =>
      'بيع واشتري عربيات وعقارات. مفيش عمولة ومفيش دفع جوه التطبيق.';

  @override
  String get classifiedsSearchHint => 'دوّر في الإعلانات';

  @override
  String get classifiedsCategories => 'الأقسام';

  @override
  String get classifiedsLatest => 'أحدث الإعلانات';

  @override
  String get classifiedsBrowseAll => 'شوف الكل';

  @override
  String get classifiedsMyAds => 'إعلاناتي';

  @override
  String classifiedsMyAdsCount(int active, int max) {
    return '$active من $max إعلان شغّال';
  }

  @override
  String get classifiedsFavorites => 'المحفوظة';

  @override
  String get classifiedsPhoneRequests => 'طلبات الأرقام';

  @override
  String get classifiedsNewAd => 'أضف إعلان';

  @override
  String get classifiedsEmptyTitle => 'مفيش إعلانات هنا لسه';

  @override
  String get classifiedsEmptyMessage => 'جرّب تغيّر القسم أو الفلتر.';

  @override
  String get classifiedsEmptyMineTitle => 'مفيش إعلانات ليك';

  @override
  String get classifiedsEmptyMineMessage =>
      'أول إعلان ليك بيتراجع من فريقنا قبل ما ينشر.';

  @override
  String get classifiedsEmptyFavoritesTitle => 'مفيش إعلانات محفوظة';

  @override
  String get classifiedsEmptyFavoritesMessage =>
      'اضغط على علامة الحفظ في أي إعلان وهتلاقيه هنا.';

  @override
  String get classifiedsEmptyPhoneRequestsTitle => 'مفيش طلبات أرقام';

  @override
  String get classifiedsEmptyPhoneRequestsMessage =>
      'لما حد يطلب رقمك على إعلانك هيظهر هنا.';

  @override
  String get classifiedsFilters => 'فلتر';

  @override
  String get classifiedsFiltersApply => 'طبّق';

  @override
  String get classifiedsFiltersClear => 'امسح الفلاتر';

  @override
  String get classifiedsSort => 'الترتيب';

  @override
  String get classifiedsSortNewest => 'الأحدث';

  @override
  String get classifiedsSortCheapest => 'الأرخص';

  @override
  String get classifiedsSortPriciest => 'الأغلى';

  @override
  String get classifiedsPriceRange => 'السعر';

  @override
  String get classifiedsPriceFrom => 'من (جنيه)';

  @override
  String get classifiedsPriceTo => 'لـ (جنيه)';

  @override
  String get classifiedsGovernorate => 'المحافظة';

  @override
  String get classifiedsArea => 'المنطقة';

  @override
  String get classifiedsBrand => 'الماركة';

  @override
  String get classifiedsModel => 'الموديل';

  @override
  String get classifiedsYearFrom => 'سنة الصنع من';

  @override
  String get classifiedsYearTo => 'سنة الصنع لـ';

  @override
  String get classifiedsMileageMax => 'أقصى كيلومترات';

  @override
  String get classifiedsTransmission => 'ناقل الحركة';

  @override
  String get classifiedsFuel => 'الوقود';

  @override
  String get classifiedsListingKind => 'نوع الإعلان';

  @override
  String get classifiedsPropertyType => 'نوع العقار';

  @override
  String get classifiedsAreaSqm => 'المساحة (م²)';

  @override
  String get classifiedsRoomsMin => 'أقل عدد غرف';

  @override
  String get classifiedsFinishing => 'التشطيب';

  @override
  String get classifiedsNegotiable => 'قابل للتفاوض';

  @override
  String get classifiedsSpecs => 'المواصفات';

  @override
  String get classifiedsDescription => 'الوصف';

  @override
  String get classifiedsLocation => 'المكان';

  @override
  String get classifiedsAdvertiser => 'المعلن';

  @override
  String classifiedsMemberSince(String date) {
    return 'عضو من $date';
  }

  @override
  String get classifiedsRequestPhone => 'اطلب رقم التليفون';

  @override
  String get classifiedsPhonePending => 'طلبك وصل للمعلن ومستني موافقته.';

  @override
  String get classifiedsPhoneApproved => 'المعلن وافق على طلبك.';

  @override
  String get classifiedsPhoneDeclined => 'المعلن رفض طلب الرقم.';

  @override
  String get classifiedsMessageAdvertiser => 'كلّم المعلن';

  @override
  String get classifiedsSaveAd => 'احفظ الإعلان';

  @override
  String get classifiedsSavedAd => 'متحفظ';

  @override
  String get classifiedsSavedToast => 'اتحفظ — هتلاقيه في المحفوظة';

  @override
  String get classifiedsUnsavedToast => 'اتشال من المحفوظة';

  @override
  String get classifiedsDiscardDraftConfirm => 'لو خرجت هتفقد الإعلان اللي بدأته. تخرج؟';

  @override
  String get classifiedsReport => 'بلّغ عن الإعلان';

  @override
  String get classifiedsReportReason => 'سبب البلاغ';

  @override
  String get classifiedsReportNote => 'تفاصيل إضافية (اختياري)';

  @override
  String get classifiedsReportDone => 'وصلنا بلاغك، شكرًا.';

  @override
  String get classifiedsReportPickReason => 'اختار سبب البلاغ الأول';

  @override
  String get classifiedsSafetyTitle => 'خد بالك قبل أي دفع';

  @override
  String classifiedsExpiresAt(String date) {
    return 'الإعلان شغّال لحد $date';
  }

  @override
  String get classifiedsMine => 'إعلانك';

  @override
  String get classifiedsStatusDRAFT => 'مسودة';

  @override
  String get classifiedsStatusPENDING => 'تحت المراجعة';

  @override
  String get classifiedsStatusACTIVE => 'شغّال';

  @override
  String get classifiedsStatusSOLD => 'اتباع';

  @override
  String get classifiedsStatusRENTED => 'اتأجر';

  @override
  String get classifiedsStatusEXPIRED => 'منتهي';

  @override
  String get classifiedsStatusREJECTED => 'مرفوض';

  @override
  String get classifiedsStatusREMOVED => 'متشال';

  @override
  String get classifiedsActionPublish => 'انشر الإعلان';

  @override
  String get classifiedsActionRenew => 'جدّد الإعلان';

  @override
  String get classifiedsActionEdit => 'عدّل';

  @override
  String get classifiedsActionSold => 'خلاص اتباع';

  @override
  String get classifiedsActionRented => 'خلاص اتأجر';

  @override
  String get classifiedsActionRemove => 'شيل الإعلان';

  @override
  String get classifiedsPublishedReview =>
      'الإعلان اتبعت للمراجعة وهينشر بعد موافقة فريقنا.';

  @override
  String get classifiedsPublishedLive => 'الإعلان اتنشر.';

  @override
  String get classifiedsRenewed => 'الإعلان اتجدّد.';

  @override
  String get classifiedsStatusUpdated => 'الإعلان اتحدّث.';

  @override
  String get classifiedsPhoneRequestSent => 'بعتنا طلبك للمعلن.';

  @override
  String get classifiedsDecisionDone => 'اتسجل قرارك.';

  @override
  String classifiedsMaxReached(int max) {
    return 'وصلت للحد الأقصى $max إعلانات شغّالة.';
  }

  @override
  String get classifiedsNeedVerifiedPhone =>
      'لازم تأكد رقم تليفونك الأول قبل ما تنشر.';

  @override
  String get classifiedsWizardTitle => 'إعلان جديد';

  @override
  String get classifiedsStepSection => 'القسم';

  @override
  String get classifiedsStepDetails => 'التفاصيل';

  @override
  String get classifiedsStepPrice => 'السعر والمكان';

  @override
  String get classifiedsStepPhotos => 'الصور';

  @override
  String get classifiedsStepReview => 'مراجعة';

  @override
  String get classifiedsNext => 'اللي بعده';

  @override
  String get classifiedsBack => 'رجوع';

  @override
  String get classifiedsTitleField => 'عنوان الإعلان';

  @override
  String get classifiedsTitleHint => 'مثال: تويوتا كورولا ٢٠١٩ أوتوماتيك';

  @override
  String get classifiedsCategoryField => 'القسم الفرعي';

  @override
  String get classifiedsDescriptionHint =>
      'اكتب حالة العربية أو الشقة بالتفصيل';

  @override
  String get classifiedsPhotosHint =>
      'من ٣ لـ ٢٠ صورة. أول صورة هي اللي بتظهر في القايمة.';

  @override
  String classifiedsPhotosCount(int count, int min) {
    return '$count صورة — محتاج $min على الأقل';
  }

  @override
  String get classifiedsAddPhoto => 'ضيف صورة';

  @override
  String get classifiedsSubmit => 'ابعت الإعلان';

  @override
  String get classifiedsWizardDone => 'الإعلان اتحفظ.';

  @override
  String get classifiedsRequired => 'مطلوب';

  @override
  String get classifiedsInvalidNumber => 'رقم غلط';

  @override
  String get classifiedsGovernoratePick => 'اختار المحافظة';

  @override
  String get classifiedsOptional => 'اختياري';

  @override
  String classifiedsResultsCount(int total) {
    return '$total إعلان';
  }

  @override
  String get classifiedsReviewNote =>
      'راجع بياناتك قبل الإرسال. النشر مجاني ومفيش أي دفع في التطبيق.';

  @override
  String get classifiedsEditTitle => 'عدّل الإعلان';

  @override
  String get classifiedsDraftSaved => 'المسودة اتحفظت.';

  @override
  String get brandToyota => 'تويوتا';

  @override
  String get brandHyundai => 'هيونداي';

  @override
  String get brandKia => 'كيا';

  @override
  String get brandChevrolet => 'شيفروليه';

  @override
  String get brandNissan => 'نيسان';

  @override
  String get brandBmw => 'بي إم دبليو';

  @override
  String get brandMercedes => 'مرسيدس';

  @override
  String get brandFiat => 'فيات';

  @override
  String get brandRenault => 'رينو';

  @override
  String get brandSkoda => 'سكودا';

  @override
  String get brandMg => 'إم جي';

  @override
  String get brandChery => 'شيري';

  @override
  String get brandOther => 'أخرى';

  @override
  String get transmissionAutomatic => 'أوتوماتيك';

  @override
  String get transmissionManual => 'مانيوال';

  @override
  String get fuelPetrol => 'بنزين';

  @override
  String get fuelDiesel => 'سولار';

  @override
  String get fuelGas => 'غاز';

  @override
  String get fuelElectric => 'كهرباء';

  @override
  String get fuelHybrid => 'هايبرد';

  @override
  String get conditionZero => 'زيرو';

  @override
  String get finishingBrick => 'على الطوب';

  @override
  String get finishingSemiFinished => 'نص تشطيب';

  @override
  String get finishingFullyFinished => 'تشطيب كامل';

  @override
  String get finishingSuperLux => 'سوبر لوكس';

  @override
  String get propertyApartment => 'شقة';

  @override
  String get propertyVilla => 'فيلا';

  @override
  String get propertyTownhouse => 'تاون هاوس';

  @override
  String get propertyShop => 'محل';

  @override
  String get propertyOffice => 'مكتب';

  @override
  String get propertyClinic => 'عيادة';

  @override
  String get propertyLand => 'أرض';

  @override
  String get propertyChalet => 'شاليه';

  @override
  String get propertyOther => 'أخرى';

  @override
  String get listingKindSale => 'بيع';

  @override
  String get listingKindRent => 'إيجار';

  @override
  String get furnishedYes => 'مفروش';

  @override
  String get furnishedNo => 'مش مفروش';

  @override
  String get paymentCash => 'كاش';

  @override
  String get paymentInstallment => 'تقسيط';

  @override
  String get classifiedsEngineCc => 'سعة المحرك (CC)';

  @override
  String get classifiedsColor => 'اللون';

  @override
  String get classifiedsOwnersCount => 'عدد الملاك';

  @override
  String get classifiedsLicenseValidUntil => 'الرخصة سارية لحد (YYYY-MM)';

  @override
  String get classifiedsRooms => 'عدد الغرف';

  @override
  String get classifiedsBathrooms => 'عدد الحمامات';

  @override
  String get classifiedsFloor => 'الدور';

  @override
  String get classifiedsDownPayment => 'المقدم (جنيه)';

  @override
  String get classifiedsCompound => 'الكمبوند';

  @override
  String get classifiedsSpecsInvalid => 'كمّل مواصفات القسم الأول';

  @override
  String get reportReasonScam => 'احتيال أو نصب';

  @override
  String get reportReasonWrongPrice => 'السعر غلط';

  @override
  String get reportReasonDuplicate => 'إعلان مكرر';

  @override
  String get reportReasonNotFound => 'الحاجة مش موجودة';

  @override
  String get reportReasonOther => 'سبب تاني';

  @override
  String get classifiedsApprove => 'وافق';

  @override
  String get classifiedsDecline => 'ارفض';

  @override
  String get classifiedsDescriptionTooShort => 'الوصف لازم 30 حرف على الأقل';

  @override
  String get classifiedsPickSection => 'اختار القسم الأول';

  @override
  String get classifiedsPickCategory => 'اختار القسم الفرعي';

  @override
  String get classifiedsRemoveConfirm =>
      'الإعلان هيتشال من القايمة ومش هيتشاف تاني. متأكد؟';

  @override
  String get classifiedsCondition => 'الحالة';

  @override
  String classifiedsShareText(String title, String price, String link) {
    return '$title — $price على أضمن: $link';
  }

  @override
  String get retInspecting => 'قيد الفحص لدى البائع';

  @override
  String get checkoutLocationChange => 'تغيير الموقع';

  @override
  String get checkoutLocationMissing =>
      'اختار مكان التوصيل عشان نحدد مصاريف الشحن.';

  @override
  String get checkoutSavedAddresses => 'أو اختار عنوان محفوظ';

  @override
  String get recipientDetailsTitle => 'بيانات المستلم';

  @override
  String get recipientDetailsHint =>
      'اسم المستلم ورقمه بنطلبهم هنا بس، وقت تأكيد الطلب — مش محتاجينهم عشان تعرف الشحن.';

  @override
  String get checkoutExtraDetails => 'تفاصيل إضافية (اختياري)';

  @override
  String get checkoutHideExtra => 'إخفاء التفاصيل';
}
