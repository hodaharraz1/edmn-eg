/// PKG-QA-SELLERSTATS-01 — product questions & answers.
/// Public list (PUBLISHED only, blocks hidden, first names only), ask dialog with the owner rule
/// note, helpful votes, and the full questions screen with search. The server enforces everything.
library;

import 'package:edmn_api/mobile.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../common/ui.dart';
import '../../providers.dart';
import 'catalog_providers.dart';

final productQuestionsProvider = FutureProvider.family<ProductQuestionsPage, (String, int, String?)>(
    (ref, args) => ref.watch(mobileApiProvider).productQuestions(args.$1, page: args.$2, q: args.$3));

/// Opening the product screen pings the aggregate view counter (one per device per 30 minutes,
/// nothing about the visitor stored). The seller's own views are excluded on the server.
final productViewPingProvider = FutureProvider.family<void, String>((ref, productId) async {
  final installationId = await ref.read(sessionStoreProvider).installationId();
  await ref.read(mobileApiProvider).recordProductViewPing(productId, installationId);
});

/// Top questions for the product page: first page, answered first (server order), capped at 3.
class ProductQaSection extends ConsumerWidget {
  const ProductQaSection({super.key, required this.productId, required this.slug, required this.isUsed});
  final String productId;
  final String slug;
  final bool isUsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final qa = ref.watch(productQuestionsProvider((productId, 1, null)));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(t.qaTitle, style: EdmnType.cardTitle.copyWith(color: EdmnColors.primaryDark, fontWeight: FontWeight.w800))),
        qa.when(
          data: (r) => r.total > 3
              ? TextButton(key: const Key('qa-see-all'), onPressed: () => context.push('/products/${Uri.encodeComponent(slug)}/questions'), child: Text(t.qaSeeAll('${r.total}')))
              : const SizedBox.shrink(),
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
        ),
      ]),
      qa.when(
        loading: () => const Padding(padding: EdgeInsetsDirectional.all(EdmnSpacing.md), child: Center(child: CircularProgressIndicator())),
        error: (e, _) => Text(apiErrorMessage(context, e), style: EdmnType.secondary.copyWith(color: EdmnColors.error)),
        data: (r) => r.questions.isEmpty
            ? Text(t.qaEmpty, key: const Key('qa-empty'), style: EdmnType.body.copyWith(color: EdmnColors.textSecondary))
            : Column(children: [for (final q in r.questions.take(3)) QaQuestionTile(question: q, isUsed: isUsed)]),
      ),
      const SizedBox(height: EdmnSpacing.xs),
      EdmnPrimaryButton(key: const Key('qa-ask'), label: t.qaAsk, icon: Icons.chat_bubble_outline_rounded, onPressed: () => showAskQuestionSheet(context, ref, productId: productId, slug: slug)),
      Padding(
        padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xxs),
        child: Text(t.qaRuleNote, style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
      ),
    ]);
  }
}

/// One question with its published answers and helpful votes.
class QaQuestionTile extends ConsumerWidget {
  const QaQuestionTile({super.key, required this.question, required this.isUsed});
  final ProductQuestionsPageQuestionsItem question;
  final bool isUsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: EdmnSpacing.xs),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(question.questionText, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
        Text('${question.askerFirstName} · ${formatDateTime(context, question.createdAt)}', style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
        for (final a in question.answers) ...[
          const SizedBox(height: EdmnSpacing.xxs),
          Container(
            width: double.infinity,
            padding: const EdgeInsetsDirectional.all(EdmnSpacing.sm),
            decoration: BoxDecoration(color: EdmnColors.surface, borderRadius: BorderRadius.circular(EdmnRadii.small)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.answerText, style: EdmnType.body.copyWith(color: EdmnColors.textPrimary)),
              const SizedBox(height: EdmnSpacing.xxs),
              Row(children: [
                EdmnStatusChip(label: a.answererType == 'SELLER' ? t.qaSellerBadge : t.qaVerifiedBuyerBadge, tone: a.answererType == 'SELLER' ? EdmnTone.info : EdmnTone.success),
                const SizedBox(width: EdmnSpacing.xs),
                Expanded(child: Text('${a.answererFirstName} · ${formatDateTime(context, a.createdAt)}', style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary))),
                _HelpfulButton(kind: 'answer', id: a.id, count: a.helpfulCount),
              ]),
              if (isUsed && a.answererType == 'SELLER')
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xxs),
                  child: Text(t.qaUsedSellerNote, style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
                ),
            ]),
          ),
        ],
        Align(alignment: AlignmentDirectional.centerStart, child: _HelpfulButton(kind: 'question', id: question.id, count: question.helpfulCount)),
      ]),
    );
  }
}

class _HelpfulButton extends ConsumerWidget {
  const _HelpfulButton({required this.kind, required this.id, required this.count});
  final String kind;
  final String id;
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    return TextButton.icon(
      key: Key('qa-helpful-$kind-$id'),
      onPressed: () => runAction(context, () async {
        await ref.read(mobileApiProvider).voteQaHelpful(kind, id, idempotencyKey: IntentKey().value);
        ref.invalidate(productQuestionsProvider);
      }, success: null),
      icon: const Icon(Icons.thumb_up_alt_outlined, size: EdmnSizes.iconSm, color: EdmnColors.textSecondary),
      label: Text(t.qaHelpful('$count'), style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
    );
  }
}

/// Ask-a-question sheet. A held question (filter hit) shows the server message instead of a success.
Future<void> showAskQuestionSheet(BuildContext context, WidgetRef ref, {required String productId, required String slug}) {
  return showEdmnBottomSheet(context, title: EdmnLocalizations.of(context).qaAskHint, child: _AskQuestionForm(productId: productId));
}

class _AskQuestionForm extends ConsumerStatefulWidget {
  const _AskQuestionForm({required this.productId});
  final String productId;

  @override
  ConsumerState<_AskQuestionForm> createState() => _AskQuestionFormState();
}

class _AskQuestionFormState extends ConsumerState<_AskQuestionForm> {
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
    if (_text.text.trim().length < 3 || _busy) return;
    setState(() => _busy = true);
    try {
      final r = await ref.read(mobileApiProvider).askProductQuestion(widget.productId, _text.text.trim(), idempotencyKey: _intent.value);
      if (!mounted) return;
      Navigator.of(context).pop();
      ref.invalidate(productQuestionsProvider);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.status == 'PENDING' ? (r.heldMessage ?? t.qaStatusPending) : t.qaQuestionPublished)));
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
      EdmnTextField(key: const Key('qa-question-text'), controller: _text, hint: t.qaAskHint, maxLines: 3, maxLength: 1000),
      Padding(
        padding: const EdgeInsetsDirectional.symmetric(vertical: EdmnSpacing.xs),
        child: Text(t.qaRuleNote, style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
      ),
      EdmnPrimaryButton(key: const Key('qa-submit'), label: t.qaAsk, loading: _busy, onPressed: _submit),
    ]);
  }
}

/// Full questions list for a product, with search. Resolves the product from the slug route.
class ProductQuestionsScreen extends ConsumerWidget {
  const ProductQuestionsScreen({super.key, required this.slug});
  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = ref.watch(productProvider(slug));
    return AsyncView(
      value: product,
      onRetry: () => ref.invalidate(productProvider(slug)),
      data: (p) => _ProductQuestionsBody(productId: p.id, isUsed: p.condition == 'USED'),
    );
  }
}

class _ProductQuestionsBody extends ConsumerStatefulWidget {
  const _ProductQuestionsBody({required this.productId, required this.isUsed});
  final String productId;
  final bool isUsed;

  @override
  ConsumerState<_ProductQuestionsBody> createState() => _ProductQuestionsBodyState();
}

class _ProductQuestionsBodyState extends ConsumerState<_ProductQuestionsBody> {
  final _search = TextEditingController();
  int _page = 1;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final q = _search.text.trim().isEmpty ? null : _search.text.trim();
    final qa = ref.watch(productQuestionsProvider((widget.productId, _page, q)));
    return EdmnAppScaffold(
      title: t.qaTitle,
      body: Column(children: [
        Padding(
          padding: const EdgeInsetsDirectional.all(EdmnSpacing.screen),
          child: EdmnTextField(
            key: const Key('qa-search'),
            controller: _search,
            hint: t.qaSearchHint,
            icon: Icons.search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => setState(() => _page = 1),
          ),
        ),
        Expanded(
          child: AsyncView(
            value: qa,
            onRetry: () => ref.invalidate(productQuestionsProvider((widget.productId, _page, q))),
            data: (r) => r.questions.isEmpty
                ? EdmnEmptyState(icon: Icons.help_outline_rounded, title: q == null ? t.qaEmpty : t.qaNoSearchResults)
                : ListView(padding: const EdgeInsetsDirectional.symmetric(horizontal: EdmnSpacing.screen), children: [
                    for (final question in r.questions) QaQuestionTile(question: question, isUsed: widget.isUsed),
                    if (r.total > _page * 20)
                      TextButton(onPressed: () => setState(() => _page++), child: Text(t.qaSeeAll('${r.total}'))),
                  ]),
          ),
        ),
      ]),
    );
  }
}
