import AzmnCore
import SwiftUI
import UIKit

/// The EDMN logo, drawn from the same PNG files the Flutter app draws: `packages/edmn_design/assets/brand/`.
/// `scripts/native/generate-native-brand.ts` copies them into the bundle byte for byte at each density, so the artwork
/// is the Flutter artwork and this file only chooses the name and the size. The asset names are the Dart enum's own
/// (`EdmnLogoVariant` in `packages/edmn_design/lib/src/components/brand.dart`).
enum AzmnLogoVariant: String {
    /// Emblem + wordmark, for light backgrounds.
    case full = "edmn_logo"
    /// Emblem + white wordmark, for the blue header and the splash.
    case onDark = "edmn_logo_on_dark"
    /// Wings + shield only.
    case emblem = "edmn_emblem"
    case wordmark = "edmn_wordmark"
    case wordmarkOnDark = "edmn_wordmark_on_dark"
}

/// `EdmnLogo`: the image at a height, contained, never stretched. The default height is Flutter's 96 and the label is
/// the same sentence Flutter gives a screen reader.
struct AzmnLogo: View {
    var variant: AzmnLogoVariant = .full
    var height: CGFloat = 96
    var label = "EDMN \u{0623}\u{0636}\u{0645}\u{0646}"

    var body: some View {
        if let image = UIImage(named: variant.rawValue) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(height: height)
                .accessibilityLabel(Text(label))
        }
    }
}

/// `EdmnMarketLockup`: the logo with the product label under it, in the brand accent on the dark background. The label
/// is text and not part of the artwork (the supplied logo has no word "market" in it), exactly as Flutter draws it.
struct AzmnMarketLockup: View {
    var onDark: Bool = true
    var height: CGFloat = 120

    var body: some View {
        VStack(spacing: 0) {
            AzmnLogo(variant: onDark ? .onDark : .full, height: height)
            Text("marketLabel")
                .font(AzmnCairo.title3(.bold))
                .foregroundStyle(onDark ? AzmnColors.accent : AzmnColors.primary)
        }
    }
}

/// The splash: the brand gradient with the lockup and a spinner, shown until the session is restored. Flutter's
/// `SplashScreen` (`apps/customer_mobile/lib/src/features/auth/splash_onboarding.dart`) draws the same three things in
/// the same order, and neither has a fixed delay: the app leaves as soon as the restore answers.
struct AzmnSplash: View {
    var body: some View {
        ZStack {
            AzmnBrandBackground()
            VStack(spacing: 0) {
                AzmnMarketLockup(height: 150)
                Spacer().frame(height: AzmnSpacing.xxl)
                // `splash_onboarding.dart:54`: 24 square, 2.5pt stroke, in the colour of the text on the brand.
                AzmnSpinner(size: 24, stroke: 2.5, color: AzmnColors.onPrimary)
            }
        }
    }
}

/// The board's background: `EdmnColors.headerGradient` (primaryDeep, primaryDark, primary). Flutter uses it for the
/// splash, the onboarding pages and the wallet balance card, and so does this app. The direction is directional:
/// Flutter's `AlignmentDirectional.topStart` is the top right corner in Arabic.
struct AzmnBrandBackground: View {
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        LinearGradient(
            colors: [AzmnColors.primaryDeep, AzmnColors.primaryDark, AzmnColors.primary],
            startPoint: layoutDirection == .rightToLeft ? .topTrailing : .topLeading,
            endPoint: layoutDirection == .rightToLeft ? .bottomLeading : .bottomTrailing
        )
        .ignoresSafeArea()
    }
}
