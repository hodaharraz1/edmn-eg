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

class SellerQuestionsScreen extends ConsumerWidget {
  const SellerQuestionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                    onRefresh: () => ref.refresh(sellerQaInboxProvider(1).future),
                    child: ListView(padding: const EdgeInsetsDirectional.symmetric(horizontal: EdmnSpacing.screen), children: [
                      for (final q in r.questions) _SellerQuestionTile(q: q),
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.status == 'PENDING' ? (r.heldMessage ?? t.qaStatusPending) : t.qaAnswerPublished)));
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiErrorMessage(context, e))));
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
