/// PKG-QA-SELLERSTATS-01 — «أسئلة العملاء»: seller Q&A inbox, unanswered first, quick reply inline.
library;

import 'package:edmn_api/mobile.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/ui.dart';
import '../../providers.dart';

final sellerQaInboxProvider = FutureProvider.family<SellerQaInbox, int>((ref, page) => ref.watch(mobileApiProvider).sellerQaInbox(page: page));

/// Pending count for the home badge (page 1 carries it).
final sellerQaPendingProvider = FutureProvider<int>((ref) async => (await ref.watch(mobileApiProvider).sellerQaInbox()).pendingCount);

String _responseDuration(EdmnLocalizations t, double? minutes) {
  if (minutes == null) return '—';
  if (minutes < 60) return t.dashMinutes('${minutes.round()}');
  if (minutes < 1440) return t.dashHours('${(minutes / 60).round()}');
  return t.dashDays('${(minutes / 1440).round()}');
}

class SellerQuestionsScreen extends ConsumerStatefulWidget {
  const SellerQuestionsScreen({super.key});

  @override
  ConsumerState<SellerQuestionsScreen> createState() => _SellerQuestionsScreenState();
}

class _SellerQuestionsScreenState extends ConsumerState<SellerQuestionsScreen> {
  // FIX-QAPAGING-01: the screen always asked for page 1, so older questions could never be reached.
  // Pages beyond the first are appended here and cleared whenever page 1 is reloaded.
  int _page = 1;
  final List<SellerQaInboxQuestionsItem> _more = [];
  bool _loadingMore = false;

  Future<void> _loadMore(SellerQaInbox first) async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await ref.read(sellerQaInboxProvider(_page + 1).future);
      if (!mounted) return;
      setState(() {
        _page += 1;
        _more.addAll(next.questions);
      });
    } catch (e) {
      if (mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final inbox = ref.watch(sellerQaInboxProvider(1));
    return EdmnAppScaffold(
      title: t.sellerQaTitle,
      body: AsyncView(
        value: inbox,
        skeleton: true,
        onRetry: () => ref.invalidate(sellerQaInboxProvider(1)),
        data: (r) => Column(children: [
          Padding(
            padding: const EdgeInsetsDirectional.all(EdmnSpacing.screen),
            child: Row(children: [
              if (r.pendingCount > 0) EdmnStatusChip(key: const Key('qa-pending-badge'), label: t.sellerQaPending('${r.pendingCount}'), tone: EdmnTone.warning),
              const Spacer(),
              Text(t.sellerQaAvgResponse(_responseDuration(t, r.avgFirstResponseMinutes)), style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
            ]),
          ),
          Expanded(
            child: r.questions.isEmpty
                ? EdmnEmptyState(key: const Key('seller-qa-empty'), icon: Icons.help_outline_rounded, title: t.sellerQaEmpty)
                : RefreshIndicator(
                    onRefresh: () {
                      // A refresh starts from page 1 again, so the appended pages are dropped.
                      setState(() {
                        _page = 1;
                        _more.clear();
                      });
                      return ref.refresh(sellerQaInboxProvider(1).future);
                    },
                    child: ListView(padding: const EdgeInsetsDirectional.symmetric(horizontal: EdmnSpacing.screen), children: [
                      for (final q in r.questions) _SellerQuestionTile(q: q),
                      for (final q in _more) _SellerQuestionTile(q: q),
                      if (r.questions.length + _more.length < r.total)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.sm, bottom: EdmnSpacing.lg),
                          child: EdmnSecondaryButton(
                            key: const Key('qa-load-more'),
                            label: t.loadMore,
                            loading: _loadingMore,
                            onPressed: _loadingMore ? null : () => _loadMore(r),
                          ),
                        ),
                    ]),
                  ),
          ),
        ]),
      ),
    );
  }
}

class _SellerQuestionTile extends ConsumerWidget {
  const _SellerQuestionTile({required this.q});
  final SellerQaInboxQuestionsItem q;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    return EdmnCard(
      key: Key('seller-question-${q.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(q.questionText, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary))),
          if (!q.answered) EdmnStatusChip(label: t.sellerQaPending('1'), tone: EdmnTone.warning),
        ]),
        Text('${q.askerFirstName} · ${formatDateTime(context, q.createdAt)} · ${q.productTitle}', style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
        for (final a in q.answers)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xs),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsetsDirectional.all(EdmnSpacing.sm),
              decoration: BoxDecoration(color: EdmnColors.surface, borderRadius: BorderRadius.circular(EdmnRadii.small)),
              child: Text(a.answerText, style: EdmnType.body.copyWith(color: EdmnColors.textPrimary)),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: Key('seller-answer-${q.id}'),
            onPressed: () => showEdmnBottomSheet(context, title: t.qaAnswer, child: _SellerAnswerForm(questionId: q.id)),
            icon: const Icon(Icons.reply_rounded, size: EdmnSizes.iconSm),
            label: Text(q.answered ? t.qaAnswerAgain : t.qaAnswer),
          ),
        ),
      ]),
    );
  }
}

class _SellerAnswerForm extends ConsumerStatefulWidget {
  const _SellerAnswerForm({required this.questionId});
  final String questionId;

  @override
  ConsumerState<_SellerAnswerForm> createState() => _SellerAnswerFormState();
}

class _SellerAnswerFormState extends ConsumerState<_SellerAnswerForm> {
  final _text = TextEditingController();
  final _intent = IntentKey();
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final t = EdmnLocalizations.of(context);
    if (_text.text.trim().length < 2 || _busy) return;
    setState(() => _busy = true);
    try {
      final r = await ref.read(mobileApiProvider).answerProductQuestion(widget.questionId, _text.text.trim(), idempotencyKey: _intent.value);
      if (!mounted) return;
      Navigator.of(context).pop();
      ref.invalidate(sellerQaInboxProvider);
      ref.invalidate(sellerQaPendingProvider);
      // FIX-SNACKBARS-01: shared helper for the success message too.
      showEdmnMessage(context, r.status == 'PENDING' ? (r.heldMessage ?? t.qaStatusPending) : t.qaAnswerPublished);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showEdmnMessage(context, apiErrorMessage(context, e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      EdmnTextField(key: const Key('seller-answer-text'), controller: _text, hint: t.qaAnswerHint, maxLines: 3, maxLength: 2000),
      Padding(
        padding: const EdgeInsetsDirectional.symmetric(vertical: EdmnSpacing.xs),
        child: Text(t.qaRuleNote, style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
      ),
      EdmnPrimaryButton(key: const Key('seller-answer-submit'), label: t.qaAnswer, loading: _busy, onPressed: _submit),
    ]);
  }
}
