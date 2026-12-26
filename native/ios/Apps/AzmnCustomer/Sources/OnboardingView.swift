import AzmnCore
import SwiftUI

/// The board's "البداية": three pages, the dots, the white start pill and the sign-in link, on the brand gradient.
/// Flutter draws the same screen in `apps/customer_mobile/lib/src/features/auth/splash_onboarding.dart`
/// (`OnboardingScreen`), with the same three titles, the same buttons in the same order and the same generated words.
struct OnboardingView: View {
    /// Called when the buyer leaves: `true` when the sign-in link was tapped, so the app opens the login after it.
    let onFinish: (Bool) -> Void

    @State private var page = 0

    private let titles: [LocalizedStringKey] = [
        "onboardingShopTitle", "onboardingProtectTitle", "onboardingDealTitle",
    ]

    private var last: Bool { page == titles.count - 1 }

    var body: some View {
        ZStack {
            AzmnBrandBackground()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button { onFinish(false) } label: {
                        Text("skip")
                            .font(AzmnCairo.body(.semibold))
                            .foregroundStyle(AzmnColors.onPrimary)
                    }
                }
                .padding(.horizontal, AzmnSpacing.xl)
                .padding(.top, AzmnSpacing.sm)

                TabView(selection: $page) {
                    ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                        VStack(spacing: 0) {
                            AzmnMarketLockup(height: 150)
                            Spacer().frame(height: AzmnSpacing.xxl)
                            Text(title)
                                .font(AzmnCairo.font(size: 28, weight: .bold))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(AzmnColors.onPrimary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                AzmnPageDots(count: titles.count, index: page, onDark: true)
                Spacer().frame(height: AzmnSpacing.xl)
                AzmnPrimaryButton(
                    key: last ? "startNow" : "next",
                    color: AzmnColors.surface,
                    contentColor: AzmnColors.primary
                ) {
                    if last {
                        onFinish(false)
                    } else {
                        withAnimation(.easeOut(duration: 0.3)) { page += 1 }
                    }
                }
                .padding(.horizontal, AzmnSpacing.xl)
                Spacer().frame(height: AzmnSpacing.sm)
                HStack(spacing: 0) {
                    Text("haveAccount")
                        .font(AzmnCairo.body)
                        .foregroundStyle(AzmnColors.onPrimary)
                    Button { onFinish(true) } label: {
                        Text("signIn")
                            .font(AzmnCairo.body(.semibold))
                            .foregroundStyle(AzmnColors.accent)
                            .underline()
                    }
                }
                Spacer().frame(height: AzmnSpacing.md)
            }
        }
    }
}

/// `EdmnPageDots`: one 8-point circle per page, the current one in white and the rest in the accent, three points apart.
struct AzmnPageDots: View {
    let count: Int
    let index: Int
    var onDark = false

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { dot in
                Circle()
                    .fill(color(for: dot))
                    .frame(width: 8, height: 8)
            }
        }
        .animation(.easeOut(duration: 0.2), value: index)
    }

    private func color(for dot: Int) -> Color {
        if dot == index { return onDark ? AzmnColors.onPrimary : AzmnColors.primary }
        return onDark ? AzmnColors.accent : AzmnColors.disabled
    }
}
