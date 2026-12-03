/// PKG-QA-SELLERSTATS-01 — «أسئلتي»: the customer's own questions with moderation state.
library;

import 'package:edmn_api/mobile.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../common/ui.dart';
import '../../providers.dart';

final myQuestionsProvider = FutureProvider.family<MyQuestionsPage, int>((ref, page) => ref.watch(mobileApiProvider).myQuestions(page: page));

class MyQuestionsScreen extends ConsumerWidget {
  const MyQuestionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final mine = ref.watch(myQuestionsProvider(1));
    return EdmnAppScaffold(
      title: t.qaMyQuestions,
      body: AsyncView(
        value: mine,
        skeleton: true,
        onRetry: () => ref.invalidate(myQuestionsProvider(1)),
        data: (r) => r.questions.isEmpty
            ? EdmnEmptyState(key: const Key('my-questions-empty'), icon: Icons.help_outline_rounded, title: t.qaMyEmpty)
            : ListView(padding: const EdgeInsetsDirectional.all(EdmnSpacing.screen), children: [
                for (final q in r.questions) _MyQuestionTile(q: q),
              ]),
      ),
    );
  }
}

class _MyQuestionTile extends StatelessWidget {
  const _MyQuestionTile({required this.q});
  final MyQuestionsPageQuestionsItem q;

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final (label, tone) = q.status == 'PENDING' ? (t.qaStatusPending, EdmnTone.warning) : (t.qaStatusRejected, EdmnTone.danger);
    return EdmnCard(
      key: Key('my-question-${q.id}'),
      onTap: () => context.push('/products/${Uri.encodeComponent(q.slug)}/questions'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(q.questionText, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary))),
          if (q.status != 'PUBLISHED') EdmnStatusChip(label: label, tone: tone),
        ]),
        Text('${q.productTitle} · ${formatDateTime(context, q.createdAt)}', style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
      ]),
    );
  }
}
