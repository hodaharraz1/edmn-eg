import 'dart:async';

import 'package:flutter/material.dart';

import '../tokens.dart';
import '../components/floating_nav.dart' show EdmnFloatingNavItem;
import 'bell_toggle.dart';
import 'copy_button.dart';
import 'download_ring.dart';
import 'hold_to_confirm.dart';
import 'ink_switch.dart';
import 'like_burst.dart';
import 'motion_navigation.dart';
import 'odometer_stepper.dart';
import 'paper_plane_send.dart';
import 'pebble_rating.dart';
import 'strength_meter.dart';
import 'swipe_to_confirm.dart';
import 'tide_progress.dart';

/// One screen that renders every motion widget in the package, each working. Developer / review screen: it has no
/// data, no network and no money. Open it with `apps/customer_mobile/lib/motion_showcase_main.dart`.
class EdmnMotionShowcase extends StatefulWidget {
  const EdmnMotionShowcase({super.key});

  @override
  State<EdmnMotionShowcase> createState() => _EdmnMotionShowcaseState();
}

class _EdmnMotionShowcaseState extends State<EdmnMotionShowcase> {
  bool _notify = true;
  bool _cod = false;
  bool _liked = false;
  int _likes = 128;
  int _qty = 8;
  double _tide = .4;
  String _confirmed = '';
  bool _bell = false;
  int _rating = 0;
  String _password = '';
  int _tab = 0;
  EdmnDownloadState _dl = EdmnDownloadState.idle;
  double _dlProgress = 0;
  Timer? _dlTimer;

  @override
  void dispose() {
    _dlTimer?.cancel();
    super.dispose();
  }

  void _startDownload() {
    setState(() {
      _dl = EdmnDownloadState.loading;
      _dlProgress = 0;
    });
    _dlTimer?.cancel();
    _dlTimer = Timer.periodic(const Duration(milliseconds: 40), (t) {
      final next = _dlProgress + (_dlProgress > .8 ? .006 : .012);
      if (next >= 1) {
        t.cancel();
        setState(() {
          _dlProgress = 1;
          _dl = EdmnDownloadState.done;
        });
        Timer(const Duration(milliseconds: 1700), () {
          if (mounted) setState(() => _dl = EdmnDownloadState.idle);
        });
      } else {
        setState(() => _dlProgress = next);
      }
    });
  }

  void _cancelDownload() {
    _dlTimer?.cancel();
    setState(() => _dl = EdmnDownloadState.idle);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EdmnColors.background,
      appBar: AppBar(title: const Text('حركات أضمن')),
      body: ListView(
        padding: const EdgeInsets.all(EdmnSpacing.md),
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: EdmnSpacing.md),
            child: Text(
              '١٣ عنصر تفاعلي. جرّب كل واحد بإيدك.',
              style: TextStyle(color: EdmnColors.textSecondary, fontSize: 13),
            ),
          ),
          _Card(
            title: 'مفتاح الحبر',
            note: 'اضغط للتشغيل',
            child: Wrap(
              spacing: 24,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                EdmnInkSwitch(
                  value: _notify,
                  onChanged: (v) => setState(() => _notify = v),
                  semanticLabel: 'الإشعارات',
                ),
                EdmnInkSwitch(
                  value: _cod,
                  onChanged: (v) => setState(() => _cod = v),
                  semanticLabel: 'الدفع عند الاستلام',
                ),
              ],
            ),
          ),
          _Card(
            title: 'اضغط مطولاً للتأكيد',
            note: 'اضغط واستمر ثانية',
            child: Column(
              children: [
                EdmnHoldToConfirm(
                  label: 'اضغط مطولاً للحذف',
                  hint: 'استمر في الضغط للحذف',
                  doneLabel: 'تم الحذف',
                  onConfirmed: () => setState(() => _confirmed = 'تم'),
                ),
                if (_confirmed.isNotEmpty) const SizedBox(height: 0),
              ],
            ),
          ),
          _Card(
            title: 'عدّاد الكمية',
            note: 'اضغط أو استمر في الضغط',
            child: EdmnOdometerStepper(
              value: _qty,
              onChanged: (v) => setState(() => _qty = v),
              decreaseLabel: 'إنقاص',
              increaseLabel: 'زيادة',
            ),
          ),
          _Card(
            title: 'إعجاب بانفجار',
            note: 'اضغط على القلب',
            child: EdmnLikeBurst(
              liked: _liked,
              count: _likes,
              semanticLabel: 'إضافة للمفضلة',
              onChanged: (v) => setState(() {
                _liked = v;
                _likes += v ? 1 : -1;
              }),
            ),
          ),
          _Card(
            title: 'زر النسخ',
            note: 'اضغط لنسخ كود الخصم',
            child: const EdmnCopyButton(
              text: 'EDMN10',
              label: 'نسخ الكود EDMN10',
              doneLabel: 'تم النسخ',
            ),
          ),
          _Card(
            title: 'تقدم المد',
            note: 'اضغط لزيادة ٢٥٪ وعند الامتلاء يفرغ',
            child: EdmnTideProgress(
              value: _tide,
              semanticLabel: 'تقدم الطلب',
              onTap: () => setState(
                () =>
                    _tide = _tide >= .999 ? 0 : ((_tide + .25) * 4).round() / 4,
              ),
            ),
          ),
          _Card(
            title: 'إرسال بالطائرة الورقية',
            note: 'اضغط للإرسال',
            child: const EdmnPaperPlaneSend(
              label: 'إرسال',
              doneLabel: 'تم الإرسال',
              onSend: _noop,
            ),
          ),
          _Card(
            title: 'حلقة التحميل',
            note: 'اضغط للتحميل، واضغط أثناءه للإلغاء',
            child: EdmnDownloadRing(
              label: 'تحميل',
              doneLabel: 'اكتمل التحميل',
              loadingLabel: 'جاري التحميل، اضغط للإلغاء',
              state: _dl,
              progress: _dlProgress,
              onStart: _startDownload,
              onCancel: _cancelDownload,
            ),
          ),
          _Card(
            title: 'جرس الإشعارات',
            note: 'اضغط للتشغيل',
            child: EdmnBellToggle(
              on: _bell,
              badge: 3,
              semanticLabel: 'الإشعارات',
              onChanged: (v) => setState(() => _bell = v),
            ),
          ),
          _Card(
            title: 'التقييم بالحصى',
            note: 'اختر من ١ إلى ٥',
            child: EdmnPebbleRating(
              value: _rating,
              words: const ['', 'سيئ', 'ضعيف', 'مقبول', 'جيد', 'ممتاز'],
              onChanged: (v) => setState(() => _rating = v),
            ),
          ),
          _Card(
            title: 'قوة كلمة المرور',
            note: 'اكتب أي كلمة',
            child: Column(
              children: [
                TextField(
                  obscureText: false,
                  textDirection: TextDirection.ltr,
                  onChanged: (v) => setState(() => _password = v),
                  decoration: const InputDecoration(hintText: 'Password'),
                ),
                const SizedBox(height: 12),
                EdmnStrengthMeter(
                  password: _password,
                  labels: const [
                    'قصيرة جداً',
                    'ضعيفة',
                    'متوسطة',
                    'جيدة',
                    'قوية',
                  ],
                ),
              ],
            ),
          ),
          _Card(
            title: 'اسحب للتأكيد',
            note: 'اسحب الزر حتى النهاية',
            child: const EdmnSwipeToConfirm(
              label: 'اسحب لتأكيد الطلب',
              onConfirmed: _noop,
            ),
          ),
          _Card(
            title: 'شريط التنقل السفلي',
            note: 'اضغط على تبويب',
            child: SizedBox(
              height: 80,
              child: EdmnMotionNavigation(
                currentIndex: _tab,
                onTap: (i) => setState(() => _tab = i),
                items: const [
                  EdmnFloatingNavItem(
                    icon: Icons.home_outlined,
                    activeIcon: Icons.home_rounded,
                    label: 'الرئيسية',
                  ),
                  EdmnFloatingNavItem(
                    icon: Icons.grid_view_outlined,
                    activeIcon: Icons.grid_view_rounded,
                    label: 'الأقسام',
                  ),
                  EdmnFloatingNavItem(
                    icon: Icons.account_balance_wallet_outlined,
                    activeIcon: Icons.account_balance_wallet_rounded,
                    label: 'المحفظة',
                  ),
                  EdmnFloatingNavItem(
                    icon: Icons.shopping_bag_outlined,
                    activeIcon: Icons.shopping_bag_rounded,
                    label: 'طلباتي',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void _noop() {}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.note, required this.child});
  final String title;
  final String note;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: EdmnSpacing.md),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(EdmnRadii.card),
          border: Border.all(color: EdmnColors.border),
        ),
        padding: const EdgeInsets.all(EdmnSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const Spacer(),
                Text(
                  note,
                  style: const TextStyle(
                    fontSize: 12,
                    color: EdmnColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: EdmnSpacing.md),
            Center(child: child),
          ],
        ),
      ),
    );
  }
}
