import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The overflow menu from the Flutter `SafetyMenuButton`: report the thing on screen, or block the party behind it. It draws
/// nothing when the customer is signed out or the target supports neither action, so no screen shows a dead menu.
struct SafetyMenu: View {
    @ObservedObject var model: AppModel
    let target: SafetyTarget

    @State private var showReport = false
    @State private var confirmBlock = false
    @State private var blocked = false
    @State private var problem: String?
    @State private var intent = IdempotencyIntent()

    private var reportKey: LocalizedStringKey {
        switch target.kind {
        case .product: return "reportListing"
        case .store: return "reportStore"
        case .user: return "reportUser"
        }
    }

    private var blockKey: LocalizedStringKey {
        target.kind == .user ? "blockUser" : "blockStore"
    }

    var body: some View {
        if model.session != nil && (target.canReport || target.canBlock) {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                Menu {
                    if target.canReport {
                        Button { showReport = true } label: {
                            Label { Text(reportKey) } icon: { Image(systemName: "flag") }
                        }
                    }
                    if target.canBlock {
                        Button { confirmBlock = true } label: {
                            Label { Text(blockKey) } icon: { Image(systemName: "hand.raised") }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(AzmnCairo.body(.semibold))
                        .foregroundStyle(AzmnColors.textSecondary)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("safetyMenu"))
                if blocked {
                    Text("blockDone").font(AzmnCairo.footnote).foregroundStyle(AzmnColors.success)
                }
                if let problem {
                    AzmnNotice(key: problemKey(problem), tone: .danger)
                }
            }
            .sheet(isPresented: $showReport) {
                ReportSheet(model: model, target: target)
            }
            .confirmationDialog(Text(blockKey), isPresented: $confirmBlock, titleVisibility: .visible) {
                Button(role: .destructive) { Task { await block() } } label: { Text(blockKey) }
                Button(role: .cancel) {} label: { Text("cancel") }
            } message: {
                Text("blockConfirmBody")
            }
        }
    }

    private func block() async {
        problem = nil
        do {
            try await model.gateway.block(target: target, idempotencyKey: intent.key)
            intent.onSuccess()
            blocked = true
        } catch {
            let code = Problem.code(error)
            intent.onFailure(code: code)
            problem = code
        }
    }
}

/// The report form: the reasons the server offers, an optional note, and one submit. It closes itself only when the
/// server accepted the report, so a failure stays on screen with the reason list intact.
private struct ReportSheet: View {
    @ObservedObject var model: AppModel
    let target: SafetyTarget

    @Environment(\.dismiss) private var dismiss
    @State private var reasons: Loadable<[ReportReasonData]> = .loading
    @State private var selected: String?
    @State private var note = ""
    @State private var sending = false
    @State private var problem: String?
    @State private var intent = IdempotencyIntent()
    @State private var attempt = 0

    private var reportKey: LocalizedStringKey {
        switch target.kind {
        case .product: return "reportListing"
        case .store: return "reportStore"
        case .user: return "reportUser"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                    Text("reportContentBody").font(AzmnCairo.subheadline).foregroundStyle(AzmnColors.textSecondary)
                    switch reasons {
                    case .loading:
                        ProgressView().frame(maxWidth: .infinity)
                    case .failed:
                        Text("reportReasonLoadFailed").font(AzmnCairo.subheadline).foregroundStyle(AzmnColors.textSecondary)
                        AzmnSecondaryButton(key: "retry") { attempt += 1 }
                    case .ready(let items):
                        AzmnCard {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(items) { reason in
                                    Button { selected = reason.id } label: {
                                        HStack {
                                            Text(reason.label).foregroundStyle(AzmnColors.textPrimary)
                                            Spacer()
                                            if selected == reason.id {
                                                Image(systemName: "checkmark").foregroundStyle(AzmnColors.success)
                                            }
                                        }
                                        .frame(minHeight: 44)
                                        .contentShape(Rectangle())
                                    }
                                }
                            }
                        }
                        AzmnField(key: "reportNoteHint", text: $note)
                        if let problem {
                            AzmnNotice(key: problemKey(problem), tone: .danger)
                        }
                        AzmnPrimaryButton(key: "sendReport", loading: sending) {
                            Task { await send() }
                        }
                    }
                }
                .padding(AzmnSpacing.md)
            }
            .background(AzmnColors.background)
            .navigationTitle(Text(reportKey))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("cancel") }
                }
            }
        }
        .task(id: attempt) { await load() }
    }

    private func load() async {
        do {
            let items = try await model.gateway.reportReasons()
            if selected == nil { selected = items.first?.id }
            reasons = .ready(items)
        } catch {
            reasons = .failed(Problem.code(error))
        }
    }

    private func send() async {
        guard let selected else { return }
        sending = true
        problem = nil
        do {
            try await model.gateway.report(
                target: target,
                reason: selected,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                idempotencyKey: intent.key
            )
            intent.onSuccess()
            dismiss()
        } catch {
            let code = Problem.code(error)
            intent.onFailure(code: code)
            problem = code
        }
        sending = false
    }
}
