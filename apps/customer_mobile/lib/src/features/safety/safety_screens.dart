import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/ui.dart';
import '../../providers.dart';

/// User safety (App Store 1.2): report a listing, a store or a user, and block a store or a user.
/// A block hides the store's listings from this customer and stops messages in both directions. It never touches
/// an order, a deal or money already in flight.

final reportReasonsProvider = FutureProvider<List<ListReportReasonsResponseItemsItem>>((ref) => ref.watch(mobileApiProvider).reportReasons());

/// My blocks (null when signed out or the call failed: listings then simply stay visible, the server still enforces).
final myBlocksProvider = FutureProvider<MyBlocks?>((ref) async {
  if (!ref.watch(signedInProvider)) return null;
  try {
    return await ref.watch(mobileApiProvider).myBlocks();
  } catch (_) {
    return null;
  }
});

/// Public slugs of the stores I blocked, used to hide their listings in lists.
final blockedStoreSlugsProvider = Provider<Set<String>>((ref) {
  final b = ref.watch(myBlocksProvider).value;
  if (b == null) return const {};
  return {for (final i in b.items) if (i.type == 'SELLER' && i.storeSlug != null) i.storeSlug!};
});

enum SafetyKind { product, store, user }

/// What a Report / Block menu acts on. [blockType] and [blockId] / [storeSlug] are null when this thing cannot be blocked.
class SafetyTarget {
  const SafetyTarget({required this.kind, required this.targetId, this.storeSlug, this.blockType, this.blockId});
  final SafetyKind kind;
  final String? targetId; // report target id (product id, seller id or user id)
  final String? storeSlug; // block a store by slug
  final String? blockType; // 'SELLER' | 'USER'
  final String? blockId;
  bool get canReport => targetId != null || (kind == SafetyKind.store && storeSlug != null);
  bool get canBlock => storeSlug != null || (blockType != null && blockId != null);
}

String _reportTargetType(SafetyKind k) => switch (k) { SafetyKind.product => 'PRODUCT', SafetyKind.store => 'SELLER', SafetyKind.user => 'USER' };

/// ⋮ menu with Report and Block. Hidden when nothing can be done. Touch target is at least 48.
class SafetyMenuButton extends ConsumerWidget {
  const SafetyMenuButton({super.key, required this.target});
  final SafetyTarget target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    if (!ref.watch(signedInProvider) || (!target.canReport && !target.canBlock)) return const SizedBox.shrink();
    final reportLabel = switch (target.kind) { SafetyKind.product => t.reportListing, SafetyKind.store => t.reportStore, SafetyKind.user => t.reportUser };
    final blockLabel = target.kind == SafetyKind.user ? t.blockUser : t.blockStore;
    return PopupMenuButton<String>(
      key: const Key('safety-menu'),
      tooltip: t.safetyMenu,
      iconColor: EdmnColors.onPrimary,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: Icon(Icons.more_vert_rounded, semanticLabel: t.safetyMenu),
      onSelected: (v) async {
        if (v == 'report') {
          await showEdmnBottomSheet(context, title: reportLabel, child: ReportForm(target: target));
        } else {
          await confirmAndBlock(context, ref, target);
        }
      },
      itemBuilder: (_) => [
        if (target.canReport) PopupMenuItem(key: const Key('safety-report'), value: 'report', height: 48, child: Text(reportLabel)),
        if (target.canBlock) PopupMenuItem(key: const Key('safety-block'), value: 'block', height: 48, child: Text(blockLabel)),
      ],
    );
  }
}

Future<void> confirmAndBlock(BuildContext context, WidgetRef ref, SafetyTarget target) async {
  final t = EdmnLocalizations.of(context);
  final label = target.kind == SafetyKind.user ? t.blockUser : t.blockStore;
  if (!await showEdmnConfirmation(context, title: label, message: t.blockConfirmBody, confirmLabel: label, destructive: true)) return;
  if (!context.mounted) return;
  final ok = await runAction(
    context,
    () async {
      await ref.read(mobileApiProvider).addBlock(
            targetType: target.blockType ?? 'SELLER',
            targetId: target.blockId,
            storeSlug: target.blockId == null ? target.storeSlug : null,
            idempotencyKey: newIdempotencyKey(),
          );
      ref.invalidate(myBlocksProvider);
    },
    success: t.blockDone,
  );
  if (ok && context.mounted && Navigator.of(context).canPop()) Navigator.of(context).maybePop();
}

class ReportForm extends ConsumerStatefulWidget {
  const ReportForm({super.key, required this.target});
  final SafetyTarget target;
  @override
  ConsumerState<ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends ConsumerState<ReportForm> {
  String? _reason;
  final _note = TextEditingController();
  final _key = IntentKey();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final reasons = ref.watch(reportReasonsProvider);
    return reasons.when(
      loading: () => const Padding(padding: EdgeInsets.all(EdmnSpacing.lg), child: Center(child: CircularProgressIndicator())),
      error: (_, _) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(t.reportReasonLoadFailed),
        const SizedBox(height: EdmnSpacing.sm),
        EdmnSecondaryButton(label: t.retry, onPressed: () => ref.invalidate(reportReasonsProvider)),
      ]),
      data: (items) {
        final selected = _reason ?? (items.isEmpty ? null : items.first.code);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t.reportContentBody, style: EdmnType.secondary.copyWith(color: EdmnColors.textSecondary)),
          const SizedBox(height: EdmnSpacing.sm),
          if (selected != null)
            EdmnRadioCard<String>(
              value: selected,
              onChanged: (v) => setState(() => _reason = v),
              options: [for (final r in items) EdmnRadioOption(value: r.code, label: r.label, icon: Icons.flag_outlined)],
            ),
          const SizedBox(height: EdmnSpacing.sm),
          EdmnTextField(key: const Key('report-note'), controller: _note, hint: t.reportNoteHint, maxLines: 3, maxLength: 500),
          const SizedBox(height: EdmnSpacing.md),
          EdmnPrimaryButton(
            key: const Key('report-content-submit'),
            label: t.sendReport,
            loading: _busy,
            onPressed: selected == null
                ? null
                : () async {
                    setState(() => _busy = true);
                    final ok = await runAction(
                      context,
                      () => ref.read(mobileApiProvider).createReport(
                            targetType: _reportTargetType(widget.target.kind),
                            targetId: widget.target.targetId,
                            storeSlug: widget.target.targetId == null ? widget.target.storeSlug : null,
                            reason: selected,
                            note: _note.text.trim(),
                            idempotencyKey: _key.value,
                          ),
                      success: t.reportSent,
                    );
                    if (ok) _key.reset();
                    if (mounted) setState(() => _busy = false);
                    if (ok && context.mounted) Navigator.pop(context);
                  },
          ),
        ]);
      },
    );
  }
}

/// Account → «المحظورون»: everything I blocked, with unblock.
class BlockedScreen extends ConsumerWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final blocks = ref.watch(myBlocksProvider);
    return EdmnAppScaffold(
      title: t.blockedListTitle,
      body: AsyncView(
        value: blocks,
        onRetry: () => ref.invalidate(myBlocksProvider),
        data: (b) {
          final items = b?.items ?? const <MyBlocksItemsItem>[];
          if (items.isEmpty) return EdmnEmptyState(key: const Key('blocked-empty'), icon: Icons.block_rounded, title: t.blockedListEmpty, message: t.blockedListEmptyBody);
          return ListView(padding: const EdgeInsetsDirectional.all(EdmnSpacing.screen), children: [
            EdmnMenuGroup(children: [
              for (final i in items)
                EdmnMenuItem(
                  key: Key('blocked-${i.targetId}'),
                  icon: i.type == 'SELLER' ? Icons.storefront_outlined : Icons.person_off_outlined,
                  title: i.name,
                  subtitle: i.type == 'SELLER' ? t.blockedKindStore : t.blockedKindUser,
                  trailing: TextButton(
                    key: Key('unblock-${i.targetId}'),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: () async {
                      final ok = await runAction(
                        context,
                        () async {
                          await ref.read(mobileApiProvider).removeBlock(targetType: i.type, targetId: i.targetId, idempotencyKey: newIdempotencyKey());
                          ref.invalidate(myBlocksProvider);
                        },
                        success: t.unblockDone,
                      );
                      if (!ok) return;
                    },
                    child: Text(t.unblock),
                  ),
                ),
            ]),
          ]);
        },
      ),
    );
  }
}
