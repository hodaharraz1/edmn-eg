import { and, eq, isNull, sql } from 'drizzle-orm';
import { db } from '@/server/db/client';
import {
  attributeOptions,
  attributes,
  categories,
  categoryAttributes,
  cmsBlocks,
  cmsPages,
  commissionRules,
  governorates,
  legalDocuments,
  listingPolicyRules,
  paymentMethods,
  rolePermissions,
  roles,
  systemSettings,
} from '@/server/db/schema';
import { ADDITIVE_ROLE_GRANTS, DEFAULT_ROLES } from '@/server/rbac/permissions';
import { audit } from '@/server/audit/audit';
import { SYSTEM_ACTOR } from '@/server/core/actor';
import { LEGAL_TEXTS, LEGAL_VERSION } from './legal-texts';
import { LEGAL_TEXTS_V12, LEGAL_V12_VERSION } from './legal-texts-v1_2';
import { LEGAL_TEXTS_V11, LEGAL_V11_VERSION } from './legal-texts-v1_1';
import type { LegalCode } from '@/server/modules/cms/service';
import { LEGAL_CODES } from '@/server/modules/cms/service';

/**
 * REFERENCE data — safe for every environment and idempotent (re-running never duplicates).
 * Contains NO commerce records, NO credentials and NO real financial account details.
 */

export const GOVERNORATES: [string, string, string][] = [
  ['CAI', 'القاهرة', 'Cairo'],
  ['GIZ', 'الجيزة', 'Giza'],
  ['ALX', 'الإسكندرية', 'Alexandria'],
  ['QLY', 'القليوبية', 'Qalyubia'],
  ['SHR', 'الشرقية', 'Sharqia'],
  ['DKH', 'الدقهلية', 'Dakahlia'],
  ['BHR', 'البحيرة', 'Beheira'],
  ['GHR', 'الغربية', 'Gharbia'],
  ['MNF', 'المنوفية', 'Monufia'],
  ['KFS', 'كفر الشيخ', 'Kafr El Sheikh'],
  ['DMT', 'دمياط', 'Damietta'],
  ['PTS', 'بورسعيد', 'Port Said'],
  ['ISM', 'الإسماعيلية', 'Ismailia'],
  ['SUZ', 'السويس', 'Suez'],
  ['FYM', 'الفيوم', 'Faiyum'],
  ['BNS', 'بني سويف', 'Beni Suef'],
  ['MNY', 'المنيا', 'Minya'],
  ['AST', 'أسيوط', 'Asyut'],
  ['SHG', 'سوهاج', 'Sohag'],
  ['QNA', 'قنا', 'Qena'],
  ['LXR', 'الأقصر', 'Luxor'],
  ['ASN', 'أسوان', 'Aswan'],
  ['RSE', 'البحر الأحمر', 'Red Sea'],
  ['NVL', 'الوادي الجديد', 'New Valley'],
  ['MTR', 'مطروح', 'Matrouh'],
  ['NSN', 'شمال سيناء', 'North Sinai'],
  ['SSN', 'جنوب سيناء', 'South Sinai'],
];

/**
 * Category tree. `bps` = INITIAL BENCHMARK commission (Amazon.eg-style category referral fees as
 * discussed by the business). These are editable business configuration, not fixed logic.
 */
interface CatSeed {
  slug: string;
  ar: string;
  en: string;
  icon?: string;
  bps?: number;
  restricted?: boolean;
  /** PKG-CATEGORIES-02: 'prohibited' blocks condition=USED in this category (inherited by its subtree). */
  used?: 'prohibited';
  /** Optional Arabic description (e.g. the antiquities warning on collectibles). */
  descAr?: string;
  children?: CatSeed[];
}
// PKG-CATEGORIES-02 addendum (owner iMessage phonemsg-01M8PFP21JDC33YC6WZAY8H32B): every top-level
// category gets an «أخرى في …» bucket so every product has a home. It inherits the parent's
// commission (no bps) and used-policy (ancestor walk); its photo is the parent's (app/web maps
// resolve `<slug>-other` to the parent image). Products placed here surface in an admin report
// so missing categories get added later.
function withOtherBucket(tree: CatSeed[]): CatSeed[] {
  for (const c of tree) {
    (c.children ??= []).push({ slug: `${c.slug}-other`, ar: `أخرى في ${c.ar}`, en: `Other in ${c.en}`, icon: 'Shapes' });
  }
  return tree;
}

export const CATEGORY_TREE: CatSeed[] = withOtherBucket([
  {
    slug: 'electronics', ar: 'إلكترونيات', en: 'Electronics', icon: 'Cpu', bps: 800,
    children: [
      { slug: 'mobile-phones', ar: 'موبايلات', en: 'Mobile Phones', icon: 'Smartphone', bps: 450 , descAr: 'موبايلات وسمارتفون جديدة ومستعملة وكل الماركات' },
      { slug: 'computers', ar: 'كمبيوتر ولابتوب', en: 'Computers & Laptops', icon: 'Laptop', bps: 400 , descAr: 'لابتوب وكمبيوتر مكتبي كامل جديد ومستعمل' },
      { slug: 'tablets', ar: 'تابلت', en: 'Tablets', icon: 'Tablet', bps: 400 , descAr: 'تابلت وايباد جديد ومستعمل' },
      { slug: 'game-consoles', ar: 'أجهزة ألعاب', en: 'Game Consoles', icon: 'Gamepad2', bps: 400 , descAr: 'بلايستيشن واكس بوكس ونينتندو واجهزة العاب' },
      { slug: 'video-games', ar: 'ألعاب فيديو', en: 'Video Games', icon: 'Joystick', bps: 1000 , descAr: 'العاب فيديو واسطوانات وحسابات العاب' },
      { slug: 'tvs', ar: 'تلفزيونات', en: 'TVs', icon: 'Tv', bps: 500 , descAr: 'تليفزيونات وشاشات سمارت جديدة ومستعملة' },
      { slug: 'home-entertainment', ar: 'صوتيات ومسرح منزلي', en: 'Home Entertainment', icon: 'Speaker', bps: 500 , descAr: 'سماعات وساوند بار ومسارح منزلية' },
      { slug: 'cameras', ar: 'كاميرات', en: 'Cameras', icon: 'Camera', bps: 700 , descAr: 'كاميرات تصوير وعدسات وكاميرات مراقبة' },
      { slug: 'electronics-accessories', ar: 'إكسسوارات إلكترونية', en: 'Consumer Electronics & Accessories', icon: 'Headphones', bps: 800 , descAr: 'اكسسوارات الكترونية وكابلات وشواحن عامة' },
      { slug: 'software', ar: 'برمجيات', en: 'Software', icon: 'AppWindow', bps: 1000 , descAr: 'برامج وويندوز ومفتاح تفعيل العاب وتطبيقات' },
      // PKG-CATEGORIES-02
      { slug: 'smart-wearables', ar: 'ساعات وأساور ذكية', en: 'Smart Wearables', icon: 'Watch', bps: 800 , descAr: 'ساعات واساور ذكية وسماعات معصم' },
      { slug: 'networking', ar: 'راوترات وشبكات', en: 'Networking', icon: 'Router', bps: 600 , descAr: 'راوترات واجهزة شبكات ومقويات اشارة' },
      { slug: 'printers-ink', ar: 'طابعات وأحبار', en: 'Printers & Ink', icon: 'Printer', bps: 600 , descAr: 'طابعات واحبار وسكانرات ومستلزمات طباعة' },
      { slug: 'storage-devices', ar: 'تخزين وفلاشات', en: 'Storage', icon: 'HardDrive', bps: 600 , descAr: 'هاردات وفلاشات وكروت ميموري وSSD' },
      { slug: 'pc-components', ar: 'قطع كمبيوتر وشاشات', en: 'PC Components & Monitors', icon: 'CircuitBoard', bps: 500 , descAr: 'قطع كمبيوتر وشاشات وكروت شاشة وتجميعات' },
      { slug: 'smart-home', ar: 'سمارت هوم', en: 'Smart Home', icon: 'HousePlug', bps: 800 , descAr: 'اجهزة سمارت هوم ولمبات وكاميرات ذكية' },
      { slug: 'mobile-accessories', ar: 'إكسسوارات موبايل', en: 'Mobile Accessories', icon: 'Cable', bps: 1200 , descAr: 'شواحن وجرابات واسكرينات واكسسوارات موبايل' },
    ],
  },
  {
    slug: 'appliances', ar: 'أجهزة منزلية', en: 'Appliances', icon: 'Refrigerator',
    children: [
      { slug: 'large-appliances', ar: 'أجهزة كبيرة', en: 'Large Appliances', icon: 'WashingMachine', bps: 500 , descAr: 'غسالات وثلاجات وبوتاجازات وديب فريزر وغسالات اطباق' },
      { slug: 'small-appliances', ar: 'أجهزة صغيرة', en: 'Small Appliances', icon: 'Blender', bps: 700 , descAr: 'خلاطات ومكانس وكاويات واجهزة مطبخ صغيرة' },
      // PKG-CATEGORIES-02
      { slug: 'ac-fans', ar: 'تكييفات ومراوح', en: 'ACs & Fans', icon: 'Fan', bps: 500 , descAr: 'تكييفات ومراوح جديدة ومستعملة' },
      { slug: 'water-heaters', ar: 'سخانات', en: 'Water Heaters', icon: 'Thermometer', bps: 500 , descAr: 'سخانات مياه كهرباء وغاز' },
      { slug: 'water-filters', ar: 'فلاتر مياه وكولديرات', en: 'Water Filters & Dispensers', icon: 'Filter', bps: 700 , descAr: 'فلاتر مياه وكولديرات وشموع فلاتر' },
      { slug: 'personal-care-appliances', ar: 'أجهزة عناية شخصية', en: 'Personal Care Appliances', icon: 'Wind', bps: 800, used: 'prohibited' , descAr: 'استشوار ومكاوي شعر وماكينات حلاقة' },
    ],
  },
  {
    slug: 'fashion', ar: 'أزياء', en: 'Fashion', icon: 'Shirt', bps: 1500,
    children: [
      { slug: 'men', ar: 'رجالي', en: 'Men', bps: 1500 , descAr: 'ملابس رجالي: تيشيرتات وبنطلونات وجواكت وقمصان' },
      { slug: 'women', ar: 'حريمي', en: 'Women', bps: 1500 , descAr: 'ملابس حريمي: فساتين وبلايز وعبايات وطرح' },
      { slug: 'kids-fashion', ar: 'أطفال', en: 'Kids', bps: 1500 , descAr: 'ملابس اطفال اولاد وبنات لكل الاعمار' },
      { slug: 'shoes', ar: 'أحذية', en: 'Shoes', icon: 'Footprints', bps: 1500 , descAr: 'احذية رجالي وحريمي واطفال وكوتشيات' },
      { slug: 'watches', ar: 'ساعات', en: 'Watches', icon: 'Watch', bps: 1200 , descAr: 'ساعات يد رجالي وحريمي ماركات' },
      // PKG-CATEGORIES-02 (العمولة زي الأب 1500)
      { slug: 'bags', ar: 'شنط', en: 'Bags', icon: 'Handbag' , descAr: 'شنط يد وشنط ظهر ومحافظ' },
      { slug: 'luggage', ar: 'شنط سفر', en: 'Luggage', icon: 'Luggage' , descAr: 'شنط سفر وعفش وشنط اطفال بعجل' },
      { slug: 'jewelry-accessories', ar: 'إكسسوارات ومجوهرات', en: 'Jewelry & Accessories', icon: 'Gem' , descAr: 'اكسسوارات ومجوهرات وسلاسل وخواتم' },
      { slug: 'eyewear', ar: 'نضارات', en: 'Eyewear', icon: 'Glasses' , descAr: 'نضارات شمس ونضارات نظر وعدسات' },
      { slug: 'innerwear-sleepwear', ar: 'ملابس داخلية وبيجامات', en: 'Innerwear & Sleepwear', icon: 'Shirt', used: 'prohibited' , descAr: 'ملابس داخلية وبيجامات ولانجيري' },
    ],
  },
  {
    slug: 'home', ar: 'المنزل والمطبخ', en: 'Home & Kitchen', icon: 'Sofa', bps: 1300,
    children: [
      { slug: 'furniture', ar: 'أثاث', en: 'Furniture', bps: 1300 , descAr: 'اثاث منزلي: غرف نوم وسفرة وانتريهات' },
      { slug: 'kitchen', ar: 'أدوات المطبخ', en: 'Kitchen', bps: 1300 , descAr: 'ادوات مطبخ: حلل واطباق ومعالق وسكاكين' },
      { slug: 'home-decor', ar: 'ديكور', en: 'Home Decor', bps: 1300 , descAr: 'ديكور منزل: ساعات حيطة وتابلوهات ومزهريات' },
      // PKG-CATEGORIES-02 (العمولة زي الأب 1300)
      { slug: 'bedding-bath', ar: 'مفروشات وحمامات', en: 'Bedding & Bath', icon: 'BedDouble', used: 'prohibited' , descAr: 'مفروشات وملايات وبطاطين وفوط' },
      { slug: 'lighting', ar: 'إضاءة', en: 'Lighting', icon: 'Lamp' , descAr: 'نجف واباليك واباجورات وسبوتات' },
      { slug: 'storage-organization', ar: 'تخزين وتنظيم', en: 'Storage & Organization', icon: 'Boxes' , descAr: 'تنظيم وتخزين: علب وسلال ومنظمات' },
      { slug: 'cleaning-tools', ar: 'أدوات تنظيف', en: 'Cleaning Tools', icon: 'Brush' , descAr: 'ادوات تنظيف: مكانس يدوية وممسحات وجردل' },
      { slug: 'carpets-rugs', ar: 'سجاد وموكيت', en: 'Carpets & Rugs', icon: 'Layers' , descAr: 'سجاد وموكيت وكليم ومشيات' },
    ],
  },
  {
    slug: 'beauty', ar: 'الجمال والعناية', en: 'Beauty', icon: 'Sparkles', bps: 1200,
    children: [
      { slug: 'perfumes', ar: 'عطور', en: 'Perfumes', bps: 1300 , descAr: 'عطور رجالي وحريمي وبخور ومسك' },
      { slug: 'skincare', ar: 'العناية بالبشرة', en: 'Skincare', bps: 1200 , descAr: 'عناية بالبشرة: كريمات وغسول وصن بلوك' },
      // PKG-CATEGORIES-02 (العمولة زي الأب 1200، والمستعمل ممنوع في الكل)
      { slug: 'makeup', ar: 'مكياج', en: 'Makeup', icon: 'Brush', used: 'prohibited' , descAr: 'ميكب ومكياج: روج وكحل وفاونديشن' },
      { slug: 'haircare', ar: 'العناية بالشعر', en: 'Haircare', icon: 'Scissors', used: 'prohibited' , descAr: 'عناية بالشعر: شامبو وبلسم وزيوت' },
      { slug: 'mens-grooming', ar: 'عناية رجالي', en: 'Men’s Grooming', icon: 'Droplet', used: 'prohibited' , descAr: 'عناية رجالي: شفرات ولوشن ومنتجات دقن' },
      { slug: 'personal-care', ar: 'عناية شخصية', en: 'Personal Care', icon: 'Soap', used: 'prohibited' , descAr: 'عناية شخصية: صابون وشاور ومعجون اسنان ومزيلات عرق' },
    ],
  },
  {
    slug: 'baby', ar: 'مستلزمات الأطفال', en: 'Baby', icon: 'Baby', bps: 900,
    children: [
      { slug: 'baby-feeding', ar: 'رضاعة وتغذية', en: 'Feeding', bps: 900 , descAr: 'رضاعة وتغذية: ببرونات ولهايات واطعمة اطفال' },
      { slug: 'diapers', ar: 'حفاضات ومناديل', en: 'Diapers & Wipes', bps: 900 , descAr: 'حفاضات ومناديل مبللة ومستلزمات تغيير' },
      { slug: 'strollers-car-seats', ar: 'عربيات ومقاعد سيارة', en: 'Strollers & Car Seats', bps: 900 , descAr: 'عربيات اطفال وكار سيت وحمالات' },
      { slug: 'baby-bath-care', ar: 'استحمام وعناية', en: 'Bath & Care', bps: 900 , descAr: 'استحمام وعناية بالبيبي: شامبو وبانيو وزيوت' },
      { slug: 'baby-nursery', ar: 'سراير وغرف نوم الأطفال', en: 'Nursery', bps: 900 , descAr: 'سراير وغرف نوم اطفال وموبايلات سرير' },
      // PKG-CATEGORIES-02
      { slug: 'maternity', ar: 'مستلزمات الأم والحمل', en: 'Maternity', icon: 'HeartHandshake', used: 'prohibited' , descAr: 'مستلزمات الام والحمل والرضاعة' },
    ],
  },
  {
    slug: 'toys', ar: 'ألعاب', en: 'Toys', icon: 'ToyBrick', bps: 1300,
    children: [
      { slug: 'educational-toys', ar: 'ألعاب تعليمية', en: 'Educational Toys', bps: 1300 , descAr: 'العاب تعليمية ومونتيسوري والعاب حروف وارقام' },
      { slug: 'dolls', ar: 'عرايس ودمى', en: 'Dolls', bps: 1300 , descAr: 'عرايس ودمى وبيوت عرايس' },
      { slug: 'board-games-puzzles', ar: 'ألعاب جماعية وبازل', en: 'Board Games & Puzzles', bps: 1300 , descAr: 'العاب جماعية وبازل وكوتشينة' },
      { slug: 'outdoor-toys', ar: 'ألعاب خارجية', en: 'Outdoor Play', bps: 1300 , descAr: 'العاب خارجية: مراجيح وترامبولين والعاب مياه' },
      { slug: 'rc-toys', ar: 'ألعاب ريموت كنترول', en: 'Remote Control Toys', bps: 1300 , descAr: 'العاب ريموت كنترول: عربيات وطيارات' },
    ],
  },
  {
    slug: 'sports', ar: 'رياضة ولياقة', en: 'Sports & Fitness', icon: 'Dumbbell',
    children: [
      { slug: 'fitness-equipment', ar: 'أجهزة وأدوات رياضية', en: 'Fitness Equipment' , descAr: 'اجهزة وادوات رياضية: دمبل وحبال ومشايات' },
      { slug: 'sportswear', ar: 'ملابس رياضية', en: 'Sportswear' , descAr: 'ملابس وادوات رياضية: ترنجات وكوتشيات رياضية' },
      { slug: 'cycling', ar: 'عجل وإكسسوارات', en: 'Cycling' , descAr: 'عجل واكسسواراته: بسكليتات وخوذ' },
      { slug: 'team-sports', ar: 'كرة قدم ورياضات جماعية', en: 'Team Sports' , descAr: 'كرة قدم ورياضات جماعية: كور وشباك ومستلزمات' },
      { slug: 'camping', ar: 'رحلات وتخييم', en: 'Camping & Outdoors' , descAr: 'رحلات وتخييم: خيام وشنط ظهر وادوات بر' },
      // PKG-CATEGORIES-02
      { slug: 'swimming', ar: 'سباحة', en: 'Swimming', icon: 'Waves', used: 'prohibited' , descAr: 'سباحة: مايوهات ونضارات وطواقي وعوامات' },
    ],
  },
  {
    // PKG-CLASSIFIEDS-01: renamed so it is never confused with the new classifieds section «سيارات ومركبات».
    slug: 'automotive', ar: 'مستلزمات السيارات', en: 'Automotive', icon: 'Car', bps: 1200,
    children: [
      { slug: 'car-accessories', ar: 'إكسسوارات السيارات', en: 'Car Accessories', bps: 1200 , descAr: 'اكسسوارات عربيات: فرش ومساحات وستاير' },
      { slug: 'car-electronics', ar: 'إلكترونيات السيارة', en: 'Car Electronics', bps: 1000 , descAr: 'الكترونيات عربية: شاشات وكاسيت وكاميرات خلفية' },
      { slug: 'car-care', ar: 'العناية بالسيارة', en: 'Car Care', bps: 1200 , descAr: 'عناية بالعربية: شامبو وواكس ومكانس' },
      { slug: 'tires-wheels', ar: 'إطارات وجنوط', en: 'Tires & Wheels', bps: 1000 , descAr: 'اطارات وجنوط ومساعدين' },
      { slug: 'motorcycles', ar: 'موتوسيكلات وإكسسواراتها', en: 'Motorcycles & Accessories', bps: 1200 , descAr: 'موتوسيكلات واكسسواراتها: خوذ وجواكت' },
      // PKG-CATEGORIES-02
      { slug: 'spare-parts', ar: 'قطع غيار', en: 'Spare Parts', icon: 'Cog', bps: 1000 , descAr: 'قطع غيار عربيات: بطاريات وفحمات وفلاتر' },
      { slug: 'oils-fluids', ar: 'زيوت وسوائل', en: 'Oils & Fluids', icon: 'Droplet', bps: 1000, used: 'prohibited' , descAr: 'زيوت وسوائل عربيات: زيت موتور ومياه رديتر' },
    ],
  },
  {
    slug: 'books', ar: 'كتب', en: 'Books', icon: 'BookOpen', bps: 700,
    children: [
      { slug: 'arabic-books', ar: 'كتب عربية', en: 'Arabic Books', bps: 700 , descAr: 'كتب عربية: روايات وكتب دينية وتنمية بشرية ومصاحف' },
      { slug: 'english-books', ar: 'كتب أجنبية', en: 'Foreign-language Books', bps: 700 , descAr: 'كتب اجنبية بالانجليزي روايات ومراجع' },
      { slug: 'kids-books', ar: 'كتب أطفال', en: 'Children’s Books', bps: 700 , descAr: 'كتب وقصص اطفال مصورة ومجلات' },
      { slug: 'educational-books', ar: 'كتب دراسية ومراجع', en: 'Textbooks & Reference', bps: 700 , descAr: 'كتب دراسية ومراجع وملخصات وسلاسل تعليمية' },
      { slug: 'stationery', ar: 'أدوات مكتبية', en: 'Stationery', bps: 1000 , descAr: 'ادوات مكتبية عامة: اقلام وكراسات واوراق' },
    ],
  },
  {
    slug: 'pet-supplies', ar: 'مستلزمات الحيوانات الأليفة', en: 'Pet Supplies', icon: 'PawPrint', bps: 1400,
    children: [
      { slug: 'pet-food', ar: 'أكل الحيوانات', en: 'Pet Food', bps: 1400 , descAr: 'اكل حيوانات اليفة: دراي فود قطط وكلاب وطيور' },
      { slug: 'cat-supplies', ar: 'مستلزمات القطط', en: 'Cat Supplies', bps: 1400 , descAr: 'مستلزمات قطط: رمل ولعب وسراير' },
      { slug: 'dog-supplies', ar: 'مستلزمات الكلاب', en: 'Dog Supplies', bps: 1400 , descAr: 'مستلزمات كلاب: طوق وسلسلة ولعب' },
      { slug: 'birds-fish', ar: 'طيور وأسماك زينة', en: 'Birds & Fish', bps: 1400 , descAr: 'طيور واسماك زينة واقفاص واحواض' },
    ],
  },
  {
    // Restricted: listings here always get enhanced moderation. No medicines or supplements.
    slug: 'health', ar: 'الصحة', en: 'Health', icon: 'HeartPulse', restricted: true,
    children: [
      { slug: 'medical-devices', ar: 'أجهزة قياس منزلية', en: 'Home Medical Devices', restricted: true , descAr: 'اجهزة قياس منزلية: ضغط وسكر وترمومتر' },
      { slug: 'first-aid', ar: 'إسعافات أولية', en: 'First Aid', restricted: true , descAr: 'اسعافات اولية: شاش ولصقات ومعقمات' },
      { slug: 'mobility-aids', ar: 'مستلزمات كبار السن والحركة', en: 'Mobility Aids', restricted: true , descAr: 'مستلزمات كبار السن والحركة: عكازات وكراسي متحركة' },
    ],
  },
  // ── PKG-CATEGORIES-02: five new top-level departments (owner spec 2026-11-30) ──
  {
    // Restricted: groceries always get enhanced manual review. Used items prohibited in the whole subtree.
    slug: 'groceries', ar: 'سوبر ماركت', en: 'Groceries', icon: 'ShoppingBasket', bps: 600, restricted: true, used: 'prohibited',
    children: [
      { slug: 'beverages', ar: 'مشروبات', en: 'Beverages', icon: 'CupSoda', restricted: true, used: 'prohibited' , descAr: 'مشروبات: شاي وقهوة ونسكافيه ومشروبات غازية' },
      { slug: 'rice-pasta-legumes', ar: 'أرز ومكرونة وبقوليات', en: 'Rice, Pasta & Legumes', icon: 'Wheat', restricted: true, used: 'prohibited' , descAr: 'ارز ومكرونة وبقوليات ودقيق' },
      { slug: 'canned-sauces', ar: 'معلبات وصلصات', en: 'Canned Food & Sauces', icon: 'Soup', restricted: true, used: 'prohibited' , descAr: 'معلبات وصلصات وتونة' },
      { slug: 'snacks-sweets', ar: 'سناكس وحلويات', en: 'Snacks & Sweets', icon: 'Candy', restricted: true, used: 'prohibited' , descAr: 'سناكس وحلويات وشيكولاتات' },
      { slug: 'breakfast-dairy', ar: 'فطار وألبان طويلة الأجل', en: 'Breakfast & Long-life Dairy', icon: 'Milk', restricted: true, used: 'prohibited' , descAr: 'فطار والبان طويلة الاجل: لبن وجبنة ومربى' },
      { slug: 'detergents-paper', ar: 'منظفات ومنتجات ورقية', en: 'Detergents & Paper', icon: 'SprayCan', bps: 800, restricted: true, used: 'prohibited' , descAr: 'منظفات ومنتجات ورقية: مساحيق وصابون غسيل ومناديل' },
    ],
  },
  {
    slug: 'tools-diy', ar: 'عدد وأدوات', en: 'Tools & Home Improvement', icon: 'Wrench', bps: 1000,
    children: [
      { slug: 'hand-tools', ar: 'عدد يدوية', en: 'Hand Tools', icon: 'Hammer' , descAr: 'عدد يدوية: مفكات ومفاتيح وشاكوش' },
      { slug: 'power-tools', ar: 'عدد كهربائية', en: 'Power Tools', icon: 'Drill' , descAr: 'عدد كهربائية: شنيور وصاروخ ورشاش' },
      { slug: 'electrical-supplies', ar: 'أدوات كهرباء', en: 'Electrical Supplies', icon: 'PlugZap' , descAr: 'ادوات كهرباء: لمبات وكابلات ومفاتيح برايز' },
      { slug: 'plumbing', ar: 'سباكة', en: 'Plumbing', icon: 'Droplets' , descAr: 'سباكة: خلاطات ومحابس واكواع' },
      { slug: 'paints', ar: 'دهانات ومستلزماتها', en: 'Paints & Supplies', icon: 'PaintRoller', used: 'prohibited' , descAr: 'دهانات ومستلزماتها: بويات وفرش ورولات' },
      { slug: 'safety-security', ar: 'أمان وحماية', en: 'Safety & Security', icon: 'ShieldCheck' , descAr: 'امان وحماية: كوالين وانذارات وطفايات' },
    ],
  },
  {
    slug: 'office-school', ar: 'مكتبة ومستلزمات مدارس', en: 'Office & School', icon: 'Backpack', bps: 1000,
    children: [
      { slug: 'school-supplies', ar: 'أدوات مدرسية', en: 'School Supplies', icon: 'PencilRuler', used: 'prohibited' , descAr: 'ادوات مدرسية: كشاكيل وكراسات وادوات هندسية' },
      { slug: 'school-bags', ar: 'شنط مدرسة ومقلمات', en: 'School Bags', icon: 'Backpack' , descAr: 'شنط مدرسة ومقلمات وعلب لانش' },
      { slug: 'art-supplies', ar: 'أدوات رسم وفنون', en: 'Art Supplies', icon: 'Palette', used: 'prohibited' , descAr: 'ادوات رسم وفنون: الوان وكانفس وفرش' },
      { slug: 'office-supplies', ar: 'أدوات مكتب', en: 'Office Supplies', icon: 'Paperclip' , descAr: 'ادوات مكتب: ورق وملفات وادوات تنظيم مكتب' },
      { slug: 'office-furniture', ar: 'أثاث مكتبي', en: 'Office Furniture', icon: 'Armchair', bps: 1300 , descAr: 'اثاث مكتبي: مكاتب وكراسي ودواليب ملفات' },
    ],
  },
  {
    slug: 'hobbies-crafts', ar: 'هوايات ومنتجات يدوية', en: 'Hobbies & Handmade', icon: 'Guitar', bps: 1200,
    children: [
      { slug: 'musical-instruments', ar: 'آلات موسيقية', en: 'Musical Instruments', icon: 'Music' , descAr: 'الات موسيقية: عود وجيتار وكيبورد وطبول' },
      { slug: 'egyptian-handmade', ar: 'منتجات يدوية مصرية', en: 'Egyptian Handmade', icon: 'Shapes' , descAr: 'منتجات يدوية مصرية: خيامية وصدف وسدوات' },
      {
        slug: 'collectibles', ar: 'تحف ومقتنيات', en: 'Collectibles', icon: 'Gem',
        descAr: 'تحف ومقتنيات وعملات وطوابع قديمة. تنبيه: بيع الآثار ممنوع قانوناً في مصر — أي منتج يُشتبه في كونه أثرياً يتحوّل للمراجعة اليدوية ولا يُعرض للبيع.',
      },
      { slug: 'craft-materials', ar: 'خامات أشغال يدوية', en: 'Craft Materials', icon: 'Scissors' , descAr: 'خامات اشغال يدوية: خيوط واقمشة وخرز' },
      { slug: 'party-occasions', ar: 'حفلات ومناسبات', en: 'Party & Occasions', icon: 'PartyPopper', used: 'prohibited' , descAr: 'حفلات ومناسبات: بالونات وفوانيس وزينة' },
    ],
  },
  {
    slug: 'garden', ar: 'حدائق وبلكونات', en: 'Garden & Balcony', icon: 'Flower2', bps: 1200,
    children: [
      { slug: 'pots-artificial-plants', ar: 'أصص ونباتات صناعية', en: 'Pots & Artificial Plants', icon: 'Flower' , descAr: 'اصص ونباتات صناعية ومشاتل' },
      { slug: 'gardening-tools', ar: 'أدوات زراعة', en: 'Gardening Tools', icon: 'Shovel' , descAr: 'ادوات زراعة: مقصات ورشاشات وخراطيم' },
      { slug: 'outdoor-furniture', ar: 'أثاث خارجي وبلكونات', en: 'Outdoor & Balcony Furniture', icon: 'RockingChair', bps: 1300 , descAr: 'اثاث خارجي وبلكونات: كراسي ومراجيح وشماسي' },
      { slug: 'bbq-outdoor', ar: 'شوي وجلسات خارجية', en: 'BBQ & Outdoor', icon: 'Flame' , descAr: 'شوي وجلسات خارجية: شوايات وفحم ومنقل' },
    ],
  },
]);

interface AttrSeed {
  code: string;
  ar: string;
  en: string;
  type: 'TEXT' | 'NUMBER' | 'SELECT' | 'MULTI_SELECT' | 'BOOLEAN';
  unit?: string;
  options?: [string, string][];
}
export const ATTRIBUTES: AttrSeed[] = [
  { code: 'model', ar: 'الموديل', en: 'Model', type: 'TEXT' },
  { code: 'storage', ar: 'سعة التخزين', en: 'Storage', type: 'SELECT', options: [['64GB', '64 جيجا'], ['128GB', '128 جيجا'], ['256GB', '256 جيجا'], ['512GB', '512 جيجا'], ['1TB', '1 تيرا']] },
  { code: 'ram', ar: 'الرامات', en: 'RAM', type: 'SELECT', options: [['4GB', '4 جيجا'], ['6GB', '6 جيجا'], ['8GB', '8 جيجا'], ['12GB', '12 جيجا'], ['16GB', '16 جيجا'], ['32GB', '32 جيجا']] },
  { code: 'color', ar: 'اللون', en: 'Color', type: 'SELECT', options: [['black', 'أسود'], ['white', 'أبيض'], ['silver', 'فضي'], ['gold', 'ذهبي'], ['blue', 'أزرق'], ['red', 'أحمر'], ['green', 'أخضر'], ['gray', 'رمادي'], ['beige', 'بيج']] },
  { code: 'warranty', ar: 'الضمان', en: 'Warranty', type: 'TEXT' },
  { code: 'screen_size', ar: 'حجم الشاشة', en: 'Screen size', type: 'NUMBER', unit: 'بوصة' },
  { code: 'processor', ar: 'المعالج', en: 'Processor', type: 'TEXT' },
  { code: 'dual_sim', ar: 'شريحتين', en: 'Dual SIM', type: 'BOOLEAN' },
  { code: 'size', ar: 'المقاس', en: 'Size', type: 'SELECT', options: [['XS', 'XS'], ['S', 'S'], ['M', 'M'], ['L', 'L'], ['XL', 'XL'], ['XXL', 'XXL']] },
  { code: 'shoe_size', ar: 'مقاس الحذاء', en: 'Shoe size', type: 'SELECT', options: [['38', '38'], ['39', '39'], ['40', '40'], ['41', '41'], ['42', '42'], ['43', '43'], ['44', '44'], ['45', '45']] },
  { code: 'material', ar: 'الخامة', en: 'Material', type: 'TEXT' },
  { code: 'capacity_l', ar: 'السعة', en: 'Capacity', type: 'NUMBER', unit: 'لتر' },
  { code: 'power_w', ar: 'القدرة', en: 'Power', type: 'NUMBER', unit: 'وات' },
  // PKG-CATEGORIES-02
  { code: 'expiry_date', ar: 'تاريخ الصلاحية', en: 'Expiry date', type: 'TEXT' },
  { code: 'net_weight', ar: 'الوزن أو الحجم', en: 'Weight or volume', type: 'TEXT' },
  { code: 'car_make', ar: 'ماركة العربية', en: 'Car make', type: 'TEXT' },
  { code: 'car_year_from', ar: 'سنة الصنع من', en: 'Year from', type: 'NUMBER' },
  { code: 'car_year_to', ar: 'سنة الصنع حتى', en: 'Year to', type: 'NUMBER' },
];

/** [category slug, attribute code, required, filterable, variantAxis] */
export const CATEGORY_ATTRIBUTES: [string, string, boolean, boolean, boolean][] = [
  ['mobile-phones', 'model', true, false, false],
  ['mobile-phones', 'storage', true, true, true],
  ['mobile-phones', 'ram', false, true, false],
  ['mobile-phones', 'color', false, true, true],
  ['mobile-phones', 'dual_sim', false, true, false],
  ['mobile-phones', 'warranty', false, false, false],
  ['computers', 'model', true, false, false],
  ['computers', 'processor', true, false, false],
  ['computers', 'ram', true, true, false],
  ['computers', 'storage', true, true, false],
  ['computers', 'screen_size', false, true, false],
  ['computers', 'warranty', false, false, false],
  ['tablets', 'storage', false, true, true],
  ['tvs', 'screen_size', true, true, false],
  ['tvs', 'warranty', false, false, false],
  ['fashion', 'color', false, true, true],
  ['fashion', 'material', false, false, false],
  ['men', 'size', false, true, true],
  ['women', 'size', false, true, true],
  ['kids-fashion', 'size', false, true, true],
  ['shoes', 'shoe_size', false, true, true],
  ['large-appliances', 'capacity_l', false, true, false],
  ['large-appliances', 'warranty', false, false, false],
  ['small-appliances', 'power_w', false, true, false],
  ['small-appliances', 'warranty', false, false, false],
  // PKG-CATEGORIES-02: expiry + weight/volume mandatory in every grocery category (brand enforced separately).
  ['beverages', 'expiry_date', true, false, false],
  ['beverages', 'net_weight', true, false, false],
  ['rice-pasta-legumes', 'expiry_date', true, false, false],
  ['rice-pasta-legumes', 'net_weight', true, false, false],
  ['canned-sauces', 'expiry_date', true, false, false],
  ['canned-sauces', 'net_weight', true, false, false],
  ['snacks-sweets', 'expiry_date', true, false, false],
  ['snacks-sweets', 'net_weight', true, false, false],
  ['breakfast-dairy', 'expiry_date', true, false, false],
  ['breakfast-dairy', 'net_weight', true, false, false],
  ['detergents-paper', 'expiry_date', true, false, false],
  ['detergents-paper', 'net_weight', true, false, false],
  // PKG-CATEGORIES-02: spare-parts filters (ماركة العربية، الموديل، سنة الصنع من/لحد) — filterable, not required.
  ['spare-parts', 'car_make', false, true, false],
  ['spare-parts', 'model', false, true, false],
  ['spare-parts', 'car_year_from', false, true, false],
  ['spare-parts', 'car_year_to', false, true, false],
];

/** [kind, pattern, reasonCode, scope?] — scope ALL (default) or USED_ONLY (PKG-CATEGORIES-02). */
export const POLICY_RULES: ['BLOCK_KEYWORD' | 'REVIEW_KEYWORD', string, string, ('ALL' | 'USED_ONLY')?][] = [
  ['BLOCK_KEYWORD', 'سلاح ناري', 'WEAPONS'],
  ['BLOCK_KEYWORD', 'مسدس', 'WEAPONS'],
  ['BLOCK_KEYWORD', 'ذخيرة', 'WEAPONS'],
  ['BLOCK_KEYWORD', 'مخدرات', 'DRUGS'],
  ['BLOCK_KEYWORD', 'حشيش', 'DRUGS'],
  ['BLOCK_KEYWORD', 'ترامادول', 'CONTROLLED_MEDICINE'],
  ['BLOCK_KEYWORD', 'بطاقة رقم قومي', 'IDENTITY_DOCUMENTS'],
  ['BLOCK_KEYWORD', 'عملات مزيفة', 'COUNTERFEIT_CURRENCY'],
  ['REVIEW_KEYWORD', 'كوبي', 'POSSIBLE_REPLICA'],
  ['REVIEW_KEYWORD', 'هاي كوبي', 'POSSIBLE_REPLICA'],
  ['REVIEW_KEYWORD', 'replica', 'POSSIBLE_REPLICA'],
  ['REVIEW_KEYWORD', 'مستورد بدون ضمان', 'WARRANTY_CHECK'],
  ['REVIEW_KEYWORD', 'دواء', 'MEDICAL'],
  // PKG-CATEGORIES-02: antiquities (illegal in Egypt), gold (deferred), medicines/supplements (deferred) → manual review.
  ['REVIEW_KEYWORD', 'أثري', 'ANTIQUITY'],
  ['REVIEW_KEYWORD', 'فرعوني أصلي', 'ANTIQUITY'],
  ['REVIEW_KEYWORD', 'قطعة أثرية', 'ANTIQUITY'],
  ['REVIEW_KEYWORD', 'دهب', 'GOLD'],
  ['REVIEW_KEYWORD', 'ذهب', 'GOLD'],
  ['REVIEW_KEYWORD', 'عيار 18', 'GOLD'],
  ['REVIEW_KEYWORD', 'عيار 21', 'GOLD'],
  ['REVIEW_KEYWORD', 'عيار 24', 'GOLD'],
  ['REVIEW_KEYWORD', 'أدوية', 'MEDICAL'],
  ['REVIEW_KEYWORD', 'مكمل غذائي', 'MEDICAL'],
  ['REVIEW_KEYWORD', 'مكملات', 'MEDICAL'],
  // PKG-CATEGORIES-02 used-only exclusions: inks/toner in printers-ink, filter cartridges in water-filters.
  ['REVIEW_KEYWORD', 'حبر', 'USED_INK', 'USED_ONLY'],
  ['REVIEW_KEYWORD', 'تونر', 'USED_INK', 'USED_ONLY'],
  ['REVIEW_KEYWORD', 'شمعة فلتر', 'USED_FILTER_CARTRIDGE', 'USED_ONLY'],
  ['REVIEW_KEYWORD', 'شمعات', 'USED_FILTER_CARTRIDGE', 'USED_ONLY'],
];

/**
 * Reference data in one of two modes:
 *
 *   bootstrap       developer / test / isolated preview databases. Also corrects seeded rows (governorate names,
 *                   promotes untouched seeded legal drafts, legacy CMS copy fix).
 *   insert-missing  STAGING and PRODUCTION (and the migrate step everywhere): ONLY inserts rows that do not exist.
 *                   It never updates, re-currents, replaces or deletes an existing row, so admin edits always win.
 *                   On an empty database it produces the same reference set as bootstrap
 *                   (tests/integration/deployment-safety.test.ts proves both properties).
 *
 * Both modes: SUPER_ADMIN always holds every permission (that role is not editable by design — rbac/staff.ts), and
 * permissions introduced later are granted once per grant id (rbac.additiveGrants), never re-added after removal.
 */
export type ReferenceMode = 'bootstrap' | 'insert-missing';

export async function seedReference(opts: { mode?: ReferenceMode } = {}) {
  const insertOnly = opts.mode === 'insert-missing';
  // Governorates
  for (const [i, [code, ar, en]] of GOVERNORATES.entries()) {
    const q = db.insert(governorates).values({ id: i + 1, code, nameAr: ar, nameEn: en, sortOrder: i });
    await (insertOnly ? q.onConflictDoNothing() : q.onConflictDoUpdate({ target: governorates.id, set: { code, nameAr: ar, nameEn: en } }));
  }
  // Roles & permissions
  for (const [code, r] of Object.entries(DEFAULT_ROLES)) {
    await db.insert(roles).values({ code, nameAr: r.nameAr, nameEn: r.nameEn, isSystem: true }).onConflictDoNothing();
    const existing = await db.select().from(rolePermissions).where(eq(rolePermissions.roleCode, code));
    if (!existing.length || code === 'SUPER_ADMIN') {
      for (const p of r.permissions) await db.insert(rolePermissions).values({ roleCode: code, permission: p }).onConflictDoNothing();
    }
  }
  // Permissions introduced later: granted once per (grant id), never re-added after an admin removed them.
  const [applied] = await db.select().from(systemSettings).where(eq(systemSettings.key, 'rbac.additiveGrants'));
  const done = new Set<string>(Array.isArray(applied?.value) ? (applied!.value as string[]) : []);
  for (const g of ADDITIVE_ROLE_GRANTS) {
    if (done.has(g.id)) continue;
    const [role] = await db.select().from(roles).where(eq(roles.code, g.role));
    if (role) for (const p of g.permissions) await db.insert(rolePermissions).values({ roleCode: g.role, permission: p }).onConflictDoNothing();
    done.add(g.id);
  }
  await db.insert(systemSettings).values({ key: 'rbac.additiveGrants', value: [...done] }).onConflictDoUpdate({ target: systemSettings.key, set: { value: [...done] } });
  // Payment methods (disabled until an admin configures destinations)
  const methods: [string, string, string, number][] = [
    ['INSTAPAY', 'إنستاباي', 'InstaPay', 1],
    ['VODAFONE_CASH', 'فودافون كاش', 'Vodafone Cash', 2],
    ['BANK_TRANSFER', 'تحويل بنكي', 'Bank transfer', 3],
    ['ORANGE_CASH', 'أورنج كاش', 'Orange Cash', 4],
    ['ETISALAT_CASH', 'إي آند كاش (اتصالات)', 'e& cash (Etisalat)', 5],
    ['WE_PAY', 'وي باي', 'WE Pay', 6],
    ['BM_WALLET', 'محفظة بنك مصر', 'Banque Misr wallet', 7],
    ['COD', 'الدفع عند الاستلام', 'Cash on delivery', 8],
  ];
  for (const [code, ar, en, sort] of methods) {
    await db
      .insert(paymentMethods)
      .values({ code: code as 'INSTAPAY', nameAr: ar, nameEn: en, sortOrder: sort, isEnabled: false, instructionsAr: 'حوّل المبلغ المطلوب بالضبط ثم ارفع صورة إيصال التحويل مع رقم العملية.' })
      .onConflictDoNothing();
  }
  // Categories
  const ids = new Map<string, string>();
  async function upsertCat(c: CatSeed, parent: { id: string; path: string[] } | null, sort: number) {
    let [row] = await db.select().from(categories).where(eq(categories.slug, c.slug));
    if (!row) {
      [row] = await db
        .insert(categories)
        .values({
          slug: c.slug,
          nameAr: c.ar,
          nameEn: c.en,
          icon: c.icon ?? null,
          parentId: parent?.id ?? null,
          sortOrder: sort,
          isRestricted: !!c.restricted,
          usedPolicy: c.used === 'prohibited' ? 'PROHIBITED' : 'ALLOWED',
          descriptionAr: c.descAr ?? null,
        })
        .returning();
      const path = [...(parent?.path ?? []), row.id];
      await db.update(categories).set({ path, depth: path.length - 1 }).where(eq(categories.id, row.id));
      row.path = path;
    } else {
      // PKG-CATEGORIES-02 addendum: on re-seed fill reference data the row lacks — the Arabic description
      // (addendum item 5) and the seeded used-prohibition. Admin-set values are only overwritten for
      // usedPolicy, where the seed enforces the safety/legal reference policy.
      const patch: { descriptionAr?: string; usedPolicy?: 'PROHIBITED' } = {};
      if (c.descAr && !row.descriptionAr) patch.descriptionAr = c.descAr;
      if (c.used === 'prohibited' && row.usedPolicy !== 'PROHIBITED') patch.usedPolicy = 'PROHIBITED';
      if (Object.keys(patch).length) [row] = await db.update(categories).set(patch).where(eq(categories.id, row.id)).returning();
    }
    ids.set(c.slug, row.id);
    for (const [i, ch] of (c.children ?? []).entries()) await upsertCat(ch, { id: row.id, path: row.path }, i);
  }
  for (const [i, c] of CATEGORY_TREE.entries()) await upsertCat(c, null, i);

  // Attributes
  const attrIds = new Map<string, string>();
  for (const a of ATTRIBUTES) {
    let [row] = await db.select().from(attributes).where(eq(attributes.code, a.code));
    if (!row) [row] = await db.insert(attributes).values({ code: a.code, nameAr: a.ar, nameEn: a.en, type: a.type, unit: a.unit ?? null }).returning();
    attrIds.set(a.code, row.id);
    for (const [i, [value, label]] of (a.options ?? []).entries()) {
      await db.insert(attributeOptions).values({ attributeId: row.id, value, labelAr: label, labelEn: value, sortOrder: i }).onConflictDoNothing();
    }
  }
  for (const [i, [cat, attr, req, filt, axis]] of CATEGORY_ATTRIBUTES.entries()) {
    await db
      .insert(categoryAttributes)
      .values({ categoryId: ids.get(cat)!, attributeId: attrIds.get(attr)!, isRequired: req, isFilterable: filt, isVariantAxis: axis, sortOrder: i })
      .onConflictDoNothing();
  }

  // Commission rules (benchmark seed; append-only, editable via admin)
  const [def] = await db.select().from(commissionRules).where(isNull(commissionRules.categoryId));
  const effective = new Date('2024-01-01T00:00:00Z');
  if (!def) {
    await db.insert(commissionRules).values({ categoryId: null, label: 'Other / افتراضي (معيار مبدئي قابل للتعديل)', percentBps: 1000, effectiveFrom: effective, notes: 'Initial benchmark — editable business configuration' });
  }
  async function seedRules(list: CatSeed[]) {
    for (const c of list) {
      if (c.bps !== undefined) {
        const catId = ids.get(c.slug)!;
        const [exists] = await db.select({ id: commissionRules.id }).from(commissionRules).where(eq(commissionRules.categoryId, catId));
        if (!exists) {
          await db.insert(commissionRules).values({ categoryId: catId, label: `${c.en} — معيار مبدئي`, percentBps: c.bps, effectiveFrom: effective, notes: 'Initial benchmark (category referral-fee approach) — editable' });
        }
      }
      await seedRules(c.children ?? []);
    }
  }
  await seedRules(CATEGORY_TREE);

  // Listing policy
  for (const [kind, pattern, reasonCode, scope] of POLICY_RULES) {
    const [exists] = await db.select({ id: listingPolicyRules.id }).from(listingPolicyRules).where(and(eq(listingPolicyRules.pattern, pattern), eq(listingPolicyRules.kind, kind)));
    if (!exists) await db.insert(listingPolicyRules).values({ kind, pattern, reasonCode, scope: scope ?? 'ALL' });
  }

  if (insertOnly) await insertMissingLegalDocuments();
  else await bootstrapLegalDocuments();

  // Homepage trust copy that described the old automatic release (content only; edited text is left alone).
  if (!insertOnly) {
    await db.execute(sql`update cms_blocks set data = replace(data::text, ${OLD_TRUST_COPY}, ${NEW_TRUST_COPY})::jsonb
    where data::text like ${'%' + OLD_TRUST_COPY + '%'}`);
  }
  await seedCmsAndPolicies();
  return { categories: ids.size, attributes: attrIds.size };
}

const OLD_TRUST_COPY = 'بعد ما تأكد الاستلام فقط يصبح صافي مستحق البائع متاحاً للسحب.';
const NEW_TRUST_COPY = 'تأكيدك للاستلام يثبت استحقاق البائع، والإدارة توافق يدويًا على إتاحة المبلغ له.';

/** Seeded legal versions per document, oldest first, with the status each is written with. */
function seededLegalVersions(code: LegalCode): { version: string; title: string; body: string; status: 'APPROVED' | 'DRAFT' }[] {
  const out: { version: string; title: string; body: string; status: 'APPROVED' | 'DRAFT' }[] = [];
  if (LEGAL_TEXTS[code]) out.push({ version: LEGAL_VERSION, title: LEGAL_CODES[code].title, body: LEGAL_TEXTS[code], status: 'APPROVED' });
  if (LEGAL_TEXTS_V11[code]) out.push({ version: LEGAL_V11_VERSION, title: LEGAL_CODES[code].title, body: LEGAL_TEXTS_V11[code]!, status: 'DRAFT' });
  if (LEGAL_TEXTS_V12[code]) out.push({ version: LEGAL_V12_VERSION, title: LEGAL_CODES[code].title, body: LEGAL_TEXTS_V12[code]!, status: 'DRAFT' });
  return out;
}

/**
 * insert-missing legal documents: missing seeded versions are added as NON-current rows; a document gets a current
 * version only when it has none at all (fresh install: the newest seeded version, exactly as bootstrap ends up).
 * The current version of an existing installation is never changed — publishing is an admin / counsel decision.
 */
async function insertMissingLegalDocuments() {
  for (const code of Object.keys(LEGAL_CODES) as LegalCode[]) {
    const versions = seededLegalVersions(code);
    if (!versions.length) continue;
    await db.transaction(async (tx) => {
      const rows = await tx.select().from(legalDocuments).where(eq(legalDocuments.code, code));
      const hasCurrent = rows.some((r) => r.isCurrent);
      const newest = versions[versions.length - 1];
      for (const v of versions) {
        if (rows.some((r) => r.version === v.version)) continue;
        const makeCurrent = !hasCurrent && v === newest;
        await tx.insert(legalDocuments).values({ code, version: v.version, title: v.title, body: v.body, status: v.status, isCurrent: makeCurrent, approvedAt: v.status === 'APPROVED' ? new Date() : null });
        await audit(tx, SYSTEM_ACTOR, {
          action: 'legal.reference_version_added',
          entityType: 'legal_document',
          entityId: `${code}@${v.version}`,
          newValues: { status: v.status, current: makeCurrent },
          reason: 'Reference data (insert-missing): seeded version added without changing the published version',
        });
      }
    });
  }
}

async function bootstrapLegalDocuments() {
  // Versions this seed writes; anything else was published by an admin and is left untouched.
  const SEEDED_LEGAL_VERSIONS: string[] = ['0.1-draft', '0.2-draft', LEGAL_VERSION, LEGAL_V11_VERSION, LEGAL_V12_VERSION];
  // Legal documents — DRAFT placeholders only (never fabricated final legal text)
  // Version 1.0 (approved by the company owner) replaces the untouched seeded drafts as a NEW version.
  // Documents an admin has since published under another version are left alone.
  for (const [code, meta] of Object.entries(LEGAL_CODES) as [LegalCode, (typeof LEGAL_CODES)[LegalCode]][]) {
    const rows = await db.select().from(legalDocuments).where(eq(legalDocuments.code, code));
    if (rows.some((r) => r.version === LEGAL_VERSION)) continue;
    const current = rows.find((r) => r.isCurrent);
    if (current && !(current.status === 'DRAFT' && ['0.1-draft', '0.2-draft'].includes(current.version))) continue;
    await db.transaction(async (tx) => {
      if (current) await tx.update(legalDocuments).set({ isCurrent: false }).where(eq(legalDocuments.id, current.id));
      await tx.insert(legalDocuments).values({ code, version: LEGAL_VERSION, title: meta.title, body: LEGAL_TEXTS[code], status: 'APPROVED', isCurrent: true, approvedAt: new Date() });
      await audit(tx, SYSTEM_ACTOR, { action: 'legal.published', entityType: 'legal_document', entityId: `${code}@${LEGAL_VERSION}`, newValues: { status: 'APPROVED' }, reason: 'Approved by the company owner (instruction of 2026-10-05)' });
    });
  }

  // Version 1.1 DRAFTS matching the hardened behaviour: published as the current version with status DRAFT
  // (public pages show «مسودة قيد المراجعة القانونية»). Never marked APPROVED automatically.
  for (const [code, body] of Object.entries(LEGAL_TEXTS_V11) as [LegalCode, string][]) {
    const rows = await db.select().from(legalDocuments).where(eq(legalDocuments.code, code));
    if (rows.some((r) => r.version === LEGAL_V11_VERSION)) continue;
    const current = rows.find((r) => r.isCurrent);
    // A version an admin published (anything the seed did not write) is never replaced by a seed draft.
    if (current && !SEEDED_LEGAL_VERSIONS.includes(current.version)) continue;
    await db.transaction(async (tx) => {
      if (current) await tx.update(legalDocuments).set({ isCurrent: false }).where(eq(legalDocuments.id, current.id));
      await tx.insert(legalDocuments).values({ code, version: LEGAL_V11_VERSION, title: LEGAL_CODES[code].title, body, status: 'DRAFT', isCurrent: true });
      await audit(tx, SYSTEM_ACTOR, { action: 'legal.draft_published_for_review', entityType: 'legal_document', entityId: `${code}@${LEGAL_V11_VERSION}`, newValues: { status: 'DRAFT', previous: current ? `${current.version}/${current.status}` : null }, reason: 'Production hardening: text aligned with the implemented business rules — LEGAL REVIEW REQUIRED' });
    });
  }
  // Version 1.2 DRAFTS (fee engine). Same rules: current, DRAFT, never auto-approved.
  for (const [code, body] of Object.entries(LEGAL_TEXTS_V12) as [LegalCode, string][]) {
    const rows = await db.select().from(legalDocuments).where(eq(legalDocuments.code, code));
    if (rows.some((r) => r.version === LEGAL_V12_VERSION)) continue;
    const current = rows.find((r) => r.isCurrent);
    if (current && !SEEDED_LEGAL_VERSIONS.includes(current.version)) continue;
    await db.transaction(async (tx) => {
      if (current) await tx.update(legalDocuments).set({ isCurrent: false }).where(eq(legalDocuments.id, current.id));
      await tx.insert(legalDocuments).values({ code, version: LEGAL_V12_VERSION, title: LEGAL_CODES[code].title, body, status: 'DRAFT', isCurrent: true });
      await audit(tx, SYSTEM_ACTOR, { action: 'legal.draft_published_for_review', entityType: 'legal_document', entityId: `${code}@${LEGAL_V12_VERSION}`, newValues: { status: 'DRAFT', previous: current ? `${current.version}/${current.status}` : null }, reason: 'Fee engine: dynamic service/protection fees, transfer costs, fee refund attribution — LEGAL REVIEW REQUIRED' });
    });
  }
}

/** Insert-only in both modes: CMS defaults on an empty homepage, pricing drafts, payout channels, policies. */
async function seedCmsAndPolicies() {
  // Homepage CMS defaults (editable from Admin → CMS)
  const [anyBlock] = await db.select({ id: cmsBlocks.id }).from(cmsBlocks).limit(1);
  if (!anyBlock) {
    // Order follows the homepage hierarchy.
    const blocks: (typeof cmsBlocks.$inferInsert)[] = [
      { type: 'HERO', title: 'الرئيسية', sortOrder: 0, data: { heading: 'كل اللي محتاجه من بائعين موثّقين', subheading: 'منتجات جديدة ومستعملة من متاجر مصرية تمت مراجعتها. ادفع لاضمن، والبائع ما يستلمش مستحقاته غير بعد استلامك وموافقة الإدارة.', ctaLabel: 'تسوّق العروض', ctaHref: '/deals' } },
      { type: 'FEATURED_CATEGORIES', title: 'تسوّق حسب التصنيف', sortOrder: 1, data: { categorySlugs: ['mobile-phones', 'computers', 'tvs', 'large-appliances', 'small-appliances', 'men', 'women', 'shoes', 'home', 'beauty', 'toys', 'sports'] } },
      { type: 'PRODUCT_RAIL', title: 'عروض اليوم', sortOrder: 2, data: { source: 'DEALS', limit: 8 } },
      { type: 'PRODUCT_RAIL', title: 'مقترحات لك', sortOrder: 3, data: { source: 'RECOMMENDED', limit: 8 } },
      { type: 'PRODUCT_RAIL', title: 'الأكثر مبيعاً', sortOrder: 4, data: { source: 'BEST_SELLERS', limit: 8 } },
      { type: 'PRODUCT_RAIL', title: 'مستعمل بحالة ممتازة', sortOrder: 5, data: { source: 'USED', limit: 8 } },
      { type: 'FEATURED_SELLERS', title: 'متاجر موثّقة', sortOrder: 6, data: { storeSlugs: [] } },
      { type: 'DEAL_CTA', title: 'صفقة خارج السوق', sortOrder: 7, data: { heading: 'لقيت حاجة برّه اضمن؟ اشتريها بأمان أكتر', body: 'لو اتفقت مع بائع على فيسبوك أو أي مكان، اعمل صفقة محمية: تدفع لاضمن، والبائع يستلم مستحقاته بعد تأكيدك للاستلام أو انتهاء مدة الفحص بدون اعتراض، وبموافقة الإدارة.', ctaLabel: 'ابدأ صفقة محمية' } },
      { type: 'TRUST', title: 'ليه تشتري من اضمن؟', sortOrder: 8, data: { items: [
        { title: 'بائعون تمت مراجعتهم', body: 'كل بائع يمر بمراجعة الهوية والمستندات قبل ما يبدأ البيع.' },
        { title: 'صور حقيقية للمستعمل', body: 'المنتج المستعمل يُعرض بصور القطعة نفسها مع حالتها وعيوبها.' },
        { title: 'شحن حسب المحافظة', body: 'كل بائع يحدد سعر ومدة الشحن لكل محافظة قبل الشراء.' },
        { title: 'دعم ونزاعات', body: 'فريق اضمن يراجع الشكاوى والنزاعات وفق سياسة النزاعات المعلنة.' },
      ] } },
      { type: 'TRUST', title: 'إزاي بنحمي مشترياتك؟', sortOrder: 9, data: { items: [
        { title: '١. تدفع لاضمن', body: 'التحويل يكون لحسابات اضمن المعلنة فقط، وفريقنا يتحقق من الدفع يدوياً.' },
        { title: '٢. البائع يشحن', body: 'البائع يرفع بوليصة الشحن، ورفعها لا يعني تحويل أي مستحقات له.' },
        { title: '٣. تستلم وتأكد', body: 'تأكيدك للاستلام يثبت استحقاق البائع، والإدارة توافق يدويًا على إتاحة المبلغ له.' },
        { title: '٤. مشكلة؟', body: 'تقدر تطلب إرجاع أو تفتح نزاع حسب السياسات قبل تأكيد الاستلام أو خلال المدة المحددة.' },
      ] } },
    ];
    await db.insert(cmsBlocks).values(blocks.map((b) => ({ ...b, placement: 'HOME' })));
  }
  // Help pages the apps link to (Account → عن أضمن, Support → الأسئلة الشائعة). Insert-missing by slug; an admin edit is kept.
  for (const page of STARTER_PAGES) {
    const [existing] = await db.select({ id: cmsPages.id }).from(cmsPages).where(eq(cmsPages.slug, page.slug)).limit(1);
    if (!existing) await db.insert(cmsPages).values({ ...page, isPublished: true });
  }
  // Fee engine configuration (data, editable from Admin). Pricing versions are seeded as DRAFTS and are
  // never activated by a seed on an existing database: activation goes through maker/checker in Admin.
  const { seedOwnerApprovedDrafts } = await import('@/server/modules/pricing/service');
  const { seedPayoutChannels } = await import('@/server/modules/pricing/payout-costs');
  const { seedRefundPolicyDraft } = await import('@/server/modules/pricing/refund-policy');
  // Trusted Used Commerce: the V1 used-condition policy (mobile phones). Never overwrites an admin-edited policy.
  const { seedUsedPolicies } = await import('@/server/modules/used/policies');
  await seedUsedPolicies();
  await seedOwnerApprovedDrafts();
  await seedPayoutChannels();
  await seedRefundPolicyDraft();
}

/** Starter text for the in-app help pages; the owner edits them from Admin → CMS → Pages. */
const STARTER_PAGES: { slug: string; title: string; body: string }[] = [
  {
    slug: 'about',
    title: 'عن أضمن',
    body: `أضمن منصة مصرية للبيع والشراء بأمان، تشغّلها شركة أضمن إي جي في الإسكندرية.

## إحنا بنعمل إيه؟
- سوق فيه بائعين تمت مراجعة هويتهم ومستنداتهم، لمنتجات جديدة ومستعملة.
- صفقة محمية: لو اتفقت مع حد برّه المنصة، تدفع لأضمن، والمبلغ يفضل محجوز لحد ما تستلم وتتأكد.
- البائع ما يستلمش مستحقاته غير بعد تأكيد الاستلام وموافقة فريق أضمن.

## ليه تثق فينا؟
- الفلوس بتتحوّل لحسابات أضمن المعلنة فقط، وأي حركة فلوس بيراجعها موظفين اتنين.
- كل الأسعار بالجنيه المصري، والشحن بيتحدد حسب المحافظة قبل الشراء.
- عندنا سياسة واضحة للإرجاع والنزاعات، وفريق دعم بيرد عليك.

## تواصل معانا
من صفحة المساعدة والدعم جوه التطبيق، أو على info@edmneg.com.`,
  },
  {
    slug: 'faq',
    title: 'الأسئلة الشائعة',
    body: `## يعني إيه صفقة محمية؟
لو اتفقت مع بائع على فيسبوك أو أي مكان، تعمل صفقة في أضمن وتدفع لأضمن. المبلغ يفضل محجوز، والبائع يستلمه بعد ما تأكد إن المنتج وصلك سليم، أو بعد انتهاء مدة الفحص من غير اعتراض.

## أدفع إزاي؟
بتحويل بنكي أو إنستاباي لحسابات أضمن المعلنة في التطبيق، وترفع إيصال التحويل. وفي طلبات السوق ممكن الدفع عند الاستلام لو متاح للمنتج. فريقنا بيراجع الإيصال قبل ما الطلب يتحرك.

## الفلوس بتوصل البائع إمتى؟
بعد ما تأكد الاستلام، أو تخلص مدة الفحص من غير اعتراض، وبعد موافقة فريق أضمن.

## لو المنتج وصل فيه مشكلة؟
اطلب إرجاع أو افتح نزاع من صفحة الطلب قبل ما تأكد الاستلام، أو خلال المدة المكتوبة في سياسة الإرجاع. فريقنا بيراجع الصور والأدلة من الطرفين.

## الشحن بيتحسب إزاي؟
كل بائع بيحدد سعر ومدة الشحن لكل محافظة، وبتشوفهم قبل ما تأكد الطلب.

## إزاي أبيع على أضمن؟
من الحساب ← مركز البائع ← قدّم طلب بائع. بنراجع بياناتك ومستنداتك، وبعد الموافقة تقدر تضيف منتجاتك.

## إزاي أسحب رصيدي؟
من المحفظة ← حسابات الاستلام، ضيف حساب بنكي أو إنستاباي باسمك. بعد التحقق منه تقدر تطلب سحب.

## أقفل حسابي إزاي؟
من الحساب ← حذف الحساب. لو عندك طلبات أو صفقات مفتوحة لازم تخلص الأول.`,
  },
];
