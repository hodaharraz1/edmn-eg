/** Domain events that produce notifications. Templates use {{var}} placeholders. */
export const EVENT_TEMPLATES = {
  SELLER_APPLICATION_SUBMITTED: { title: 'تم استلام طلب الانضمام كبائع', body: 'استلمنا طلبك لمتجر "{{store}}" وهو الآن قيد المراجعة.', sms: false },
  SELLER_APPROVED: { title: 'تمت الموافقة على حساب البائع', body: 'مبروك! تمت الموافقة على متجرك "{{store}}". يمكنك الآن إضافة منتجاتك.', sms: true },
  SELLER_REJECTED: { title: 'تحديث على طلب الانضمام', body: 'لم تتم الموافقة على طلبك.{{#reason}} السبب: {{reason}}{{/reason}}', sms: false },
  SELLER_MORE_INFO_REQUIRED: { title: 'مطلوب معلومات إضافية', body: 'نحتاج معلومات إضافية لاستكمال مراجعة طلبك: {{reason}}', sms: false },
  SELLER_STATUS_CHANGED: { title: 'تغيير حالة حساب البائع', body: 'تم تغيير حالة حسابك إلى: {{status}}.{{#reason}} السبب: {{reason}}{{/reason}}', sms: false },
  PRODUCT_SUBMITTED: { title: 'تم إرسال المنتج للمراجعة', body: 'المنتج "{{product}}" قيد المراجعة الآن.', sms: false },
  PRODUCT_APPROVED: { title: 'تمت الموافقة على المنتج', body: 'تمت الموافقة على "{{product}}" وأصبح متاحاً للعملاء.', sms: false },
  PRODUCT_REJECTED: { title: 'المنتج يحتاج تعديلات', body: 'لم تتم الموافقة على "{{product}}".{{#reason}} السبب: {{reason}}{{/reason}}', sms: false },
  PRODUCT_SUSPENDED: { title: 'تم إيقاف منتج', body: 'تم إيقاف "{{product}}".{{#reason}} السبب: {{reason}}{{/reason}}', sms: false },
  // PKG-PROMO-01: staff decision on a seller-submitted flash deal.
  FLASH_DEAL_REVIEWED: { title: 'عرض الفلاش بتاعك {{result}}', body: 'عرض "{{product}}" {{result}}.', sms: false },
  ORDER_CREATED: { title: 'طلبك #{{order}} اتسجل', body: 'المبلغ المطلوب {{amount}}. ادفع وارفع إثبات الدفع قبل {{due}}.', sms: true },
  PAYMENT_SUBMITTED: { title: 'إثبات الدفع وصلنا', body: 'إثبات الدفع للطلب #{{order}} وصلنا، وبنراجعه دلوقتي.', sms: false },
  PAYMENT_CONFIRMED: { title: 'الدفع اتأكد', body: 'دفع الطلب #{{order}} اتأكد. البائع هيبدأ يجهّز طلبك.', sms: true },
  PAYMENT_REJECTED: { title: 'إثبات الدفع اترفض', body: 'مقدرناش نأكد الدفع للطلب #{{order}}. السبب: {{reason}}. تقدر ترفع إثبات جديد.', sms: true },
  SELLER_NEW_ORDER: { title: 'طلب جديد #{{order}}', body: 'لديك طلب جديد مدفوع بقيمة {{amount}}. يرجى تأكيده وتجهيزه.', sms: true },
  SELLER_ORDER_CONFIRMED: { title: 'البائع أكّد طلبك', body: '{{store}} أكّد طلبك #{{order}} وبيجهّزه دلوقتي.', sms: false },
  SELLER_ORDER_CANCELLED: { title: 'جزء من طلبك اتلغى', body: 'الطلب #{{order}} من {{store}} اتلغى. السبب: {{reason}}. لو كنت دفعت، طلب استرداد المبلغ اتسجل وبيتراجع من الإدارة قبل التحويل.', sms: true },
  ORDER_SHIPPED: { title: 'طلبك اتشحن', body: 'الطلب #{{order}} اتشحن مع {{carrier}}. رقم التتبع: {{tracking}}', sms: true },
  /** PKG-SHIPPING-01: carrier webhook moved the shipment (IN_TRANSIT/DELIVERED/FAILED/... ). */
  /** PKG-ENGAGE-01: wishlist/product alerts (price fell ≥5% / back in stock). */
  // PKG-QA-SELLERSTATS-01: product Q&A.
  SELLER_NEW_QUESTION: { title: 'سؤال جديد على منتجك', body: 'عميل سأل عن "{{product}}". الرد السريع بيرفع تقييمك.', sms: false },
  QUESTION_ANSWERED: { title: 'سؤالك اترد عليه', body: 'في رد جديد على سؤالك عن "{{product}}".', sms: false },
  QA_HELD_FOR_REVIEW: { title: '{{kind}} محجوز للمراجعة', body: 'في {{kind}} في أسئلة المنتجات محتاج قرار مراجعة.', sms: false },
  PRICE_DROP_ALERT: { title: 'السعر نزل على منتج في تنبيهاتك', body: '{{product}} بقى {{price}} بدل {{was}}.', sms: false },
  BACK_IN_STOCK_ALERT: { title: 'منتج رجع متاح', body: '{{product}} رجع متاح تاني. الحق قبل ما يخلص.', sms: false },
  ORDER_SHIPMENT_UPDATE: { title: 'تحديث شحن طلبك', body: 'الطلب #{{order}}: {{status}}', sms: false },
  BUYER_RECEIPT_CONFIRMED: { title: 'المشتري أكّد استلام الطلب', body: 'أكّد المشتري استلام الطلب #{{order}}. مستحقاتك ({{amount}}) بقت «مستحقة وفي انتظار موافقة الإدارة» — لسه مش متاحة للسحب.', sms: false },
  SELLER_FUNDS_RELEASED: { title: 'الإدارة أتاحت مستحقات طلب', body: 'تمت إتاحة {{amount}} من الطلب #{{order}} في رصيدك المتاح للسحب بعد موافقة الإدارة.', sms: false },
  SELLER_DELIVERY_REPORT_DUE: { title: 'مطلوب دليل التسليم خلال 24 ساعة', body: 'شركة الشحن أفادت بتسليم الطلب #{{order}}. ارفع دليل التسليم قبل {{due}}، وإلا الطلب يتحول لمراجعة فريق العمليات.', sms: false },
  BUYER_RESPONSE_WINDOW_OPENED: { title: 'طلبك اتسلم؟ عندك 24 ساعة', body: 'الطلب #{{order}} اتسلم حسب شركة الشحن والبائع. لو وصلك تمام أكّد الاستلام، ولو ماوصلكش أو فيه مشكلة بلّغنا قبل {{due}}.', sms: true },
  TIMEOUT_ENTITLEMENT: { title: 'انتهت مهلة الرد على الاستلام', body: 'انتهت مهلة الـ24 ساعة للطلب #{{order}} بدون اعتراض. المبلغ لسه عند اضمن ومش هيتحوّل للبائع إلا بموافقة الإدارة، وحقك في الإرجاع أو النزاع حسب السياسة لسه قائم.', sms: false },
  CANCELLATION_REQUESTED: { title: 'طلب إلغاء من المشتري', body: 'المشتري طلب إلغاء الطلب #{{order}} قبل الشحن. الشحن موقوف لحد ما الطلب يتحسم.', sms: false },
  SHIPMENT_EXCEPTION: { title: 'مشكلة في شحن طلبك', body: 'فيه مشكلة في شحن الطلب #{{order}}. فريق اضمن بيتابعها، ومفيش أي مبلغ هيتحول للبائع لحد ما تتحل.', sms: true },
  SELLER_RESPONSE_OVERDUE: { title: 'تأخير في تأكيد الطلب', body: 'الطلب #{{order}} لسه ما اتأكدش من البائع في الوقت المحدد. فريق اضمن بيتابع.', sms: false },
  SHIPMENT_OVERDUE: { title: 'تأخير في الشحن', body: 'الطلب #{{order}} عدّى موعد الشحن المتوقع. فريق اضمن بيتابع مع البائع.', sms: false },
  REFUND_UPDATED: { title: 'تحديث على الاسترداد', body: '{{status}} — المبلغ {{amount}}.', sms: false },
  ACCOUNT_CLOSURE: { title: 'طلب إغلاق الحساب', body: '{{status}}', sms: false },
  DEAL_ENTITLED: { title: 'الصفقة في انتظار موافقة الإدارة', body: 'الصفقة #{{deal}} مستحقة للبائع وفي انتظار موافقة الإدارة على الإتاحة.', sms: false },
  DELIVERY_FOLLOW_UP: { title: 'طلبك وصلك؟', body: 'الطلب #{{order}} اتشحن من فترة. لو استلمته أكّد الاستلام، ولو فيه مشكلة تواصل معانا.', sms: true },
  RETURN_REQUESTED: { title: 'طلب إرجاع جديد', body: 'تم تقديم طلب إرجاع #{{ret}} على الطلب #{{order}}.', sms: false },
  RETURN_UPDATED: { title: 'تحديث على طلب الإرجاع', body: 'حالة طلب الإرجاع #{{ret}}: {{status}}', sms: false },
  REFUND_PAID: { title: 'المبلغ اترد', body: 'اترد لك مبلغ {{amount}}. رقم المرجع: {{reference}}', sms: true },
  DISPUTE_OPENED: { title: 'النزاع اتفتح', body: 'النزاع #{{dispute}} اتفتح، وفريق اضمن هيراجعه.', sms: false },
  DISPUTE_UPDATED: { title: 'تحديث على النزاع', body: 'فيه تحديث جديد على النزاع #{{dispute}}.', sms: false },
  DISPUTE_RESOLVED: { title: 'النزاع اتحسم', body: 'النزاع #{{dispute}} اتحسم. القرار: {{decision}}', sms: true },
  WITHDRAWAL_REQUESTED: { title: 'تم استلام طلب السحب', body: 'طلب السحب #{{wd}} بمبلغ {{amount}} قيد المراجعة.', sms: false },
  WITHDRAWAL_UPDATED: { title: 'تحديث على طلب السحب', body: 'حالة طلب السحب #{{wd}}: {{status}}', sms: true },
  PAYOUT_METHOD_CHANGED: { title: 'تم تغيير بيانات استلام الأموال', body: 'تمت إضافة بيانات استلام أموال جديدة لحسابك. لو مش انت اللي عملت كده كلّمنا فورًا.', sms: true },
  EXTERNAL_DEAL_INVITED: { title: 'دعوة لصفقة محمية', body: '{{buyer}} بيدعوك لصفقة محمية على اضمن: {{deal}} بقيمة {{amount}}. {{link}}', sms: true },
  EXTERNAL_DEAL_ACCEPTED: { title: 'البائع وافق على الصفقة', body: 'البائع وافق على الصفقة #{{deal}}. كمّل الدفع.', sms: true },
  EXTERNAL_DEAL_REJECTED: { title: 'البائع رفض الصفقة', body: 'البائع رفض الصفقة #{{deal}}.{{#reason}} السبب: {{reason}}{{/reason}}', sms: false },
  /** Sent to the seller when the BUYER rejects the seller's offer. */
  EXTERNAL_DEAL_OFFER_REJECTED: { title: 'المشتري رفض عرضك', body: 'المشتري رفض عرضك في الصفقة #{{deal}} واتلغت.', sms: false },
  EXTERNAL_DEAL_ACTIVE: { title: 'الصفقة بقت نشطة', body: 'الدفع للصفقة #{{deal}} اتأكد. البائع يقدر يسلّم المنتج دلوقتي.', sms: true },
  EXTERNAL_DEAL_CANCELLED: { title: 'الصفقة اتلغت', body: 'الصفقة #{{deal}} اتلغت.{{#reason}} السبب: {{reason}}{{/reason}}', sms: false },
  /** Provider-started SERVICE/ADVANCE link claimed: the claimer is now the buyer and must accept the price. */
  EXTERNAL_DEAL_PROVIDER_CLAIMED: { title: 'حد قبل عرضك', body: 'حد قبل اللينك بتاع الصفقة #{{deal}} وبقى هو المشتري. مستنيين موافقته على السعر قبل الدفع.', sms: false },
  EXTERNAL_DEAL_PRICE_PENDING_BUYER: { title: 'راجع السعر ووافق', body: 'انت دخلت صفقة #{{deal}}. راجع السعر والتفاصيل وبعدها وافق عشان تقدر تدفع.', sms: false },
  /** SERVICE/ADVANCE: the delivering side declared delivery (no handover code exists for these types). */
  EXTERNAL_DEAL_DELIVERY_DECLARED: { title: 'التسليم اتسجّل', body: 'الطرف اللي سلّم سجّل تسليم الصفقة #{{deal}} ورفع إثبات. راجع التسليم وبعدها اختار: تمام، أو فيه مشكلة. معادك لحد {{due}}.', sms: false },
  EXTERNAL_DEAL_DELIVERED: { title: 'البائع شحن الصفقة', body: 'البائع سجّل شحن الصفقة #{{deal}}. ما تدّيش رمز الاستلام للبائع أو المندوب غير بعد ما تستلم المنتج فعليًا.', sms: false },
  /** Carries the one-time code: sent by SMS to the buyer only, redacted at rest after delivery / expiry, never logged. */
  DEAL_DELIVERY_OTP: { title: 'رمز استلام الصفقة', body: 'رمز استلام صفقة اضمن #{{deal}}: {{code}} — لا تعطه لأحد إلا عند استلام المنتج فعليًا. صالح حتى {{expires}}.', sms: true },
  DEAL_HANDOVER_VERIFIED: { title: 'التسليم اتأكد', body: 'تسليم الصفقة #{{deal}} اتأكد. افحص المنتج وبعدها اختار: استلمته والمنتج مطابق، أو فيه مشكلة، أو ما استلمتوش.', sms: false },
  DEAL_DELIVERY_REVIEW: { title: 'الصفقة عند فريق العمليات', body: 'الصفقة #{{deal}} اتحوّلت لمراجعة فريق العمليات، والمبلغ متوقّف عند اضمن لحد القرار.', sms: false },
  /** Buyer ↔ seller messages: never include the message text (it may be private). */
  MESSAGE_FROM_SELLER: { title: 'رسالة جديدة من البائع', body: 'عندك رسالة جديدة من {{party}} على {{ref}}. افتح اضمن عشان تشوفها.', sms: false },
  MESSAGE_FROM_BUYER: { title: 'رسالة جديدة من المشتري', body: 'عندك رسالة جديدة من المشتري على {{ref}}. افتح اضمن عشان ترد.', sms: false },
  /** Current message events (the two above are kept only to render historical rows). Never include message text. */
  MESSAGE_RECEIVED: { title: 'رسالة جديدة من {{party}}', body: 'بخصوص {{ref}}', sms: false },
  MESSAGE_ATTACHMENT_RECEIVED: { title: 'مرفق جديد من {{party}}', body: 'بخصوص {{ref}}', sms: false },
  EXTERNAL_DEAL_COMPLETED: { title: 'الصفقة اكتملت', body: 'الصفقة #{{deal}} اكتملت بعد موافقة الإدارة على إتاحة مستحقات البائع. المستحقات بقت في «رصيد الصفقات المحمية» للبائع، وتحويلها بيتم بس لما البائع يطلب سحب على «بيانات استلام الأموال» المتحقق منها والإدارة تعتمده.', sms: false },
  SUPPORT_REPLY: { title: 'رد جديد على تذكرة الدعم', body: 'فيه رد جديد على التذكرة #{{ticket}}.', sms: false },
  REVIEW_RECEIVED: { title: 'تقييم جديد', body: 'حصلت على تقييم جديد ({{rating}}/5).', sms: false },
  ACCOUNT_SECURITY: { title: 'تنبيه أمني', body: '{{message}}', sms: false },
  // ── Batch 1.5 (never any identity number, document, bank / wallet detail in these bodies)
  IDENTITY_UPDATED: { title: 'تحديث على التحقق من الهوية', body: 'حالة التحقق من هويتك: {{status}}. {{reason}}', sms: false },
  RECEIVING_DESTINATION_UPDATED: { title: 'تحديث على بيانات استلام الأموال', body: 'حالة {{destination}}: {{status}}. {{reason}}', sms: false },
  WALLET_TOPUP_SUBMITTED: { title: 'إيصال الإيداع وصلنا', body: 'إيصال إيداع {{amount}} وصلنا وبنراجعه دلوقتي.', sms: false },
  WALLET_TOPUP_CREDITED: { title: 'اتضاف لرصيد محفظتك', body: 'اتضاف {{amount}} لرصيد محفظتك في أضمن بعد مراجعة الإيصال.', sms: true },
  WALLET_TOPUP_REJECTED: { title: 'إيصال الإيداع اترفض', body: 'مقدرناش نضيف إيداع {{amount}} لمحفظتك. السبب: {{reason}}', sms: true },
  FINANCE_MOVEMENT_DECIDED: { title: 'قرار على طلب حركة مالية', body: '{{kind}}: {{decision}}', sms: false },
  FINANCE_MOVEMENT_REQUESTED: { title: 'طلب حركة مالية بانتظار الاعتماد', body: '{{kind}} — فيه طلب جديد محتاج معتمد (Checker).', sms: false },
  SAFETY_REPORT_FILED: { title: 'بلاغ جديد بانتظار المراجعة', body: 'وصل بلاغ جديد ({{target}}) وهيظهر في قائمة مراجعة السلامة.', sms: false },
  SUPPORT_TICKET_REOPENED: { title: 'تمت إعادة فتح تذكرة الدعم', body: 'التذكرة #{{ticket}} اتفتحت تاني وبدأت دورة متابعة جديدة.', sms: false },
  // PKG-CLASSIFIEDS-01: classified ads (vehicles + real estate). Free, no money ever moves.
  CLASSIFIED_LISTING_SUBMITTED: { title: 'إعلانك وصلنا', body: 'إعلان "{{listing}}" اتسجل. لو ده أول إعلان ليك هيتراجع يدوي قبل ما ينزل.', sms: false },
  CLASSIFIED_LISTING_APPROVED: { title: 'إعلانك اتنشر', body: 'إعلان "{{listing}}" بقى ظاهر للناس لمدة 60 يوم.', sms: true },
  CLASSIFIED_LISTING_REJECTED: { title: 'إعلانك محتاج تعديل', body: 'إعلان "{{listing}}" ماتنشرش.{{#reason}} السبب: {{reason}}{{/reason}}', sms: false },
  CLASSIFIED_PHONE_REVEAL_REQUESTED: { title: 'حد طلب رقم تليفونك', body: 'في حد مهتم بإعلان "{{listing}}" وطلب رقم تليفونك. وافق أو ارفض من صفحة إعلاناتك.', sms: false },
  CLASSIFIED_PHONE_REVEAL_DECIDED: { title: 'رد المعلن على طلب الرقم', body: 'المعلن {{result}} طلب رقم تليفونه لإعلان "{{listing}}".', sms: false },
  /** Proactive alerts (deadline / SLA / aging / stock). Body is built from safe references only. */
  OPS_ALERT: { title: '{{title}}', body: '{{body}}', sms: false },
} as const;

export type EventName = keyof typeof EVENT_TEMPLATES;

/** `{{#x}}…{{/x}}` renders its content only when `x` is set (e.g. no dangling «السبب: » without a reason). */
export function render(template: string, vars: Record<string, string | number | null | undefined>): string {
  const withSections = template.replace(/\{\{#(\w+)\}\}([\s\S]*?)\{\{\/\1\}\}/g, (_m, k: string, inner: string) => {
    const v = vars[k];
    return v === null || v === undefined || String(v).trim() === '' ? '' : inner;
  });
  return withSections.replace(/\{\{(\w+)\}\}/g, (_m, k: string) => {
    const v = vars[k];
    return v === null || v === undefined ? '' : String(v);
  });
}
