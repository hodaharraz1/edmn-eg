import AzmnCore
import SwiftUI

/// What 0.2 proves end to end: the signed-in surface is the server's answer to `/me`, not a local guess. While the
/// request is in flight the stored session's name is shown, so the screen is never blank.
struct MeView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    private var name: String {
        model.profile?.fullName ?? model.session?.fullName ?? ""
    }

    var body: some View {
        VStack(spacing: AzmnSpacing.sm) {
            Text(name)
                .font(AzmnCairo.title2(.bold))
                .foregroundStyle(AzmnColors.textPrimary)
            if let email = model.profile?.email, !email.isEmpty {
                Text(email)
                    .font(AzmnCairo.body)
                    .foregroundStyle(AzmnColors.textSecondary)
            }
            Button {
                router.push(.feature(feature: "deals", screen: "root", args: [:]))
            } label: {
                Text("protectedDeal")
                    .font(AzmnCairo.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: AzmnSizes.secondaryButtonHeight)
            }
            .foregroundStyle(AzmnColors.textPrimary)
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.button).stroke(AzmnColors.border))
            .padding(.top, AzmnSpacing.xl)
            Button {
                router.push(.feature(feature: "seller", screen: "root", args: [:]))
            } label: {
                Text("sellerCenter")
                    .font(AzmnCairo.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: AzmnSizes.secondaryButtonHeight)
            }
            .foregroundStyle(AzmnColors.textPrimary)
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.button).stroke(AzmnColors.border))
            .padding(.top, AzmnSpacing.sm)
            Button {
                router.push(.feature(feature: "account", screen: "root", args: [:]))
            } label: {
                Text("accountTitle")
                    .font(AzmnCairo.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: AzmnSizes.secondaryButtonHeight)
            }
            .foregroundStyle(AzmnColors.textPrimary)
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.button).stroke(AzmnColors.border))
            .padding(.top, AzmnSpacing.sm)
            Button {
                router.push(.feature(feature: "account", screen: "legal", args: ["slug": "terms"]))
            } label: {
                Text("legal")
                    .font(AzmnCairo.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: AzmnSizes.secondaryButtonHeight)
            }
            .foregroundStyle(AzmnColors.textPrimary)
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.button).stroke(AzmnColors.border))
            .padding(.top, AzmnSpacing.sm)
            Button {
                router.push(.feature(feature: "account", screen: "legal", args: ["slug": "privacy"]))
            } label: {
                Text("privacyPolicy")
                    .font(AzmnCairo.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: AzmnSizes.secondaryButtonHeight)
            }
            .foregroundStyle(AzmnColors.textPrimary)
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.button).stroke(AzmnColors.border))
            .padding(.top, AzmnSpacing.sm)
            Button {
                Task { await model.signOut() }
            } label: {
                Text("signOut")
                    .font(AzmnCairo.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: AzmnSizes.secondaryButtonHeight)
            }
            .foregroundStyle(AzmnColors.textPrimary)
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.button).stroke(AzmnColors.border))
            .padding(.top, AzmnSpacing.sm)
        }
        .padding(.horizontal, AzmnSpacing.screen)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AzmnColors.background)
    }
}
