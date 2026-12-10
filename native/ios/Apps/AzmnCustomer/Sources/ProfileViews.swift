import AzmnCore
import SwiftUI

/// The profile: the name and the marketing choice. The name saves on the button; the marketing switch saves the moment
/// it is flipped, the way the Flutter screen does, and carries the server's own name so a half-typed name is never sent
/// by a side effect.
///
/// Nothing here keeps its own copy of the profile: `model.profile` is the server's answer, and a save replaces it.
struct ProfileEditView: View {
    @ObservedObject var model: AppModel

    @State private var name = ""
    @State private var marketing = false
    @State private var filled = false
    @State private var saving = false
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?

    private var nameOk: Bool { name.trimmingCharacters(in: .whitespaces).count >= 3 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                AzmnField(
                    key: "fullNameHint",
                    text: $name,
                    isError: !name.isEmpty && !nameOk,
                    supporting: !name.isEmpty && !nameOk ? "nameTooShort" : nil
                )
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
                if let notice {
                    AzmnNotice(key: notice, tone: .success)
                }
                AzmnPrimaryButton(key: "save", loading: saving, enabled: nameOk) {
                    Task { await save() }
                }
                AzmnSectionHeader(key: "marketingConsentTitle")
                Text("marketingConsentSubtitle")
                    .font(AzmnCairo.subheadline)
                    .foregroundStyle(AzmnColors.textSecondary)
                Toggle(isOn: $marketing) {
                    Text("marketingConsentTitle").font(AzmnCairo.subheadline).foregroundStyle(AzmnColors.textPrimary)
                }
                .disabled(saving)
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("personalInfo")
        .task {
            guard !filled else { return }
            name = model.profile?.fullName ?? ""
            marketing = model.profile?.marketingOptIn ?? false
            filled = true
        }
        // Only a change the user made: the fill above lands on the server's own value, so it saves nothing.
        .onChange(of: marketing) { _, value in
            guard filled, value != (model.profile?.marketingOptIn ?? false) else { return }
            Task { await saveMarketing(value) }
        }
    }

    private func save() async {
        saving = true
        failure = nil
        notice = nil
        let code = await model.updateMe(fullName: name)
        saving = false
        if let code {
            failure = code
        } else {
            notice = "saved"
        }
    }

    /// The switch saves by itself, with the name the server already has: a name half-typed in the box above is the
    /// button's business, not the switch's.
    private func saveMarketing(_ value: Bool) async {
        saving = true
        failure = nil
        notice = nil
        let code = await model.updateMe(fullName: model.profile?.fullName ?? name, marketingOptIn: value)
        saving = false
        if let code {
            failure = code
        } else {
            notice = "saved"
        }
    }
}
