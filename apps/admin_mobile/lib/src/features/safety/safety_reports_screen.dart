import 'package:edmn_api/admin.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';
import '../auth/mfa_screen.dart';

/// Reports queue (needs `safety.review`; the server enforces it and audits every action).
/// States: NEW, UNDER_REVIEW, REMOVED, REJECTED. A decision needs a written reason.
final safetyReportsProvider = FutureProvider.autoDispose.family<AdminListSafetyReportsResponse, String>((ref, status) => ref.watch(adminApiProvider).safetyReports(status: status));

String safetyReason(EdmnLocalizations t, String code) => switch (code) {
      'SCAM' => t.adminSafetyReasonSCAM,
      'PROHIBITED_ITEM' => t.adminSafetyReasonPROHIBITED_ITEM,
      'COUNTERFEIT' => t.adminSafetyReasonCOUNTERFEIT,
      'INAPPROPRIATE' => t.adminSafetyReasonINAPPROPRIATE,
      'HARASSMENT' => t.adminSafetyReasonHARASSMENT,
      'WRONG_INFO' => t.adminSafetyReasonWRONG_INFO,
      // FIX-CLSREASON-01: classifieds reports now arrive as codes; these two keep their meaning instead of
      // collapsing into OTHER. An unknown code still shows as it is (the `_` branch below).
      'WRONG_PRICE' => t.adminSafetyReasonWRONG_INFO,
      'DUPLICATE' => t.adminSafetyReasonDuplicate,
      'NOT_FOUND' => t.adminSafetyReasonNotFound,
      'OTHER' => t.adminSafetyReasonOTHER,
      _ => code,
    };

String safetyStatus(EdmnLocalizations t, String code) => switch (code) {
      'NEW' => t.adminSafetyStatusNew,
      'UNDER_REVIEW' => t.adminSafetyStatusReview,
      'REMOVED' => t.adminSafetyStatusRemoved,
      'REJECTED' => t.adminSafetyStatusRejected,
      _ => code,
    };

class SafetyReportsScreen extends ConsumerStatefulWidget {
  const SafetyReportsScreen({super.key});
  @override
  ConsumerState<SafetyReportsScreen> createState() => _SafetyReportsState();
}

class _SafetyReportsState extends ConsumerState<SafetyReportsScreen> {
  static const _tabs = ['NEW', 'UNDER_REVIEW', 'REMOVED', 'REJECTED'];
  String _status = 'NEW';

  Future<void> _run(Future<void> Function() action, String done, {bool afterStepUp = false}) async {
    try {
      await action();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      ref.invalidate(safetyReportsProvider);
    } on ApiFailure catch (e) {
      if (e.code == ApiErrorCode.stepUpRequired && !afterStepUp && mounted) {
        if (await promptStepUp(context, ref)) return _run(action, done, afterStepUp: true);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(apiErrorMessage(context, e)),
        action: SnackBarAction(label: EdmnLocalizations.of(context).retry, onPressed: () => _run(action, done)),
      ));
    }
  }

  Future<void> _decide(AdminListSafetyReportsResponseItemsItem r, String decision) async {
    final t = EdmnLocalizations.of(context);
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(decision == 'REMOVED' ? t.adminSafetyRemove : t.adminSafetyReject),
        content: TextField(key: const Key('decision-note'), controller: note, maxLines: 3, decoration: InputDecoration(hintText: t.adminSafetyNoteHint)),
        actions: [
          TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
          FilledButton(key: const Key('decision-confirm'), style: FilledButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => Navigator.pop(ctx, true), child: Text(t.confirm)),
        ],
      ),
    );
    final text = note.text.trim();
    if (ok != true || text.length < 3 || !mounted) return;
    // FIX-NOTEKEY-01: the key was minted before the dialog; it now belongs to the decision note, and the
    // retry action in the error snackbar replays it instead of deciding twice.
    final key = newIdempotencyKey();
    await _run(() => ref.read(adminApiProvider).decideSafetyReport(r.id, decision: decision, note: text, idempotencyKey: key), t.adminSafetyDecided);
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final data = ref.watch(safetyReportsProvider(_status));
    return Scaffold(
      appBar: AppBar(title: Text(t.adminSafetyReports)),
      body: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            for (final s in _tabs)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  key: Key('tab-$s'),
                  label: Text('${safetyStatus(t, s)}${data.value == null ? '' : ' (${_count(data.value!.counts, s)})'}'),
                  selected: _status == s,
                  onSelected: (_) => setState(() => _status = s),
                ),
              ),
          ]),
        ),
        Expanded(
          child: data.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(safetyReportsProvider(_status))),
            data: (d) => d.items.isEmpty
                ? Center(key: const Key('safety-empty'), child: Text(t.adminSafetyEmpty))
                : ListView(children: [for (final r in d.items) _tile(t, r)]),
          ),
        ),
      ]),
    );
  }

  int _count(AdminListSafetyReportsResponseCounts c, String s) => switch (s) { 'NEW' => c.NEW, 'UNDER_REVIEW' => c.UNDER_REVIEW, 'REMOVED' => c.REMOVED, _ => c.REJECTED };

  Widget _tile(EdmnLocalizations t, AdminListSafetyReportsResponseItemsItem r) => Card(
        key: Key('report-${r.id}'),
        margin: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 6),
        child: Padding(
          padding: const EdgeInsetsDirectional.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.targetLabel, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('${safetyReason(t, r.reason)} · ${safetyStatus(t, r.status)}'),
            if (r.note != null && r.note!.isNotEmpty) Padding(padding: const EdgeInsetsDirectional.only(top: 4), child: Text(r.note!)),
            if (r.resolutionNote != null) Padding(padding: const EdgeInsetsDirectional.only(top: 4), child: Text(r.resolutionNote!)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              if (r.status == 'NEW')
                OutlinedButton(
                  key: Key('review-${r.id}'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => _run(() => ref.read(adminApiProvider).startSafetyReview(r.id, idempotencyKey: newIdempotencyKey()), t.adminSafetyReviewStarted),
                  child: Text(t.adminSafetyStartReview),
                ),
              if (r.status == 'UNDER_REVIEW') ...[
                FilledButton(key: Key('remove-${r.id}'), style: FilledButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => _decide(r, 'REMOVED'), child: Text(t.adminSafetyRemove)),
                OutlinedButton(key: Key('reject-${r.id}'), style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => _decide(r, 'REJECTED'), child: Text(t.adminSafetyReject)),
              ],
            ]),
          ]),
        ),
      );
}
