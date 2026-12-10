import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The terms and the privacy policy, as the content API approves them. The screen shows the document it receives and
/// never a bundled copy, so the app cannot show wording legal has already replaced.
struct LegalView: View {
    @ObservedObject var model: AppModel
    let slug: String

    @State private var document: LegalDocumentData?
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let document {
                    Text(document.title).font(AzmnCairo.title3(.bold)).foregroundStyle(AzmnColors.textPrimary)
                    Text(document.body).font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary)
                } else if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                } else {
                    ProgressView()
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("legal")
        .task { await load() }
    }

    private func load() async {
        failure = nil
        do {
            document = try await model.gateway.legalDocument(
                slug: slug,
                installationId: await model.installationId()
            )
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
    }
}
