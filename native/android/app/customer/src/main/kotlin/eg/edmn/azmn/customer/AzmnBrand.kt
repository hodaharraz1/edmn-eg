package eg.edmn.azmn.customer

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnSpinner
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle

/**
 * The EDMN logo, drawn from the same PNG files the Flutter app draws: `packages/edmn_design/assets/brand/`.
 * `scripts/native/generate-native-brand.ts` copies them into `res/drawable-mdpi|xhdpi|xxhdpi` byte for byte, so the
 * artwork is the Flutter artwork and this file only chooses the resource and the size. The names are the Dart enum's
 * own (`EdmnLogoVariant` in `packages/edmn_design/lib/src/components/brand.dart`).
 */
enum class AzmnLogoVariant(val drawable: Int) {
    /** Emblem + wordmark, for light backgrounds. */
    Full(R.drawable.brand_edmn_logo),

    /** Emblem + white wordmark, for the blue header and the splash. */
    OnDark(R.drawable.brand_edmn_logo_on_dark),

    /** Wings + shield only. */
    Emblem(R.drawable.brand_edmn_emblem),
    Wordmark(R.drawable.brand_edmn_wordmark),
    WordmarkOnDark(R.drawable.brand_edmn_wordmark_on_dark),
}

/** `EdmnLogo`: the image at a height, contained, never stretched. Default height is Flutter's 96. */
@Composable
fun AzmnLogo(
    variant: AzmnLogoVariant = AzmnLogoVariant.Full,
    height: Dp = 96.dp,
    label: String = "EDMN \u0623\u0636\u0645\u0646",
    modifier: Modifier = Modifier,
) {
    Image(
        painter = painterResource(variant.drawable),
        contentDescription = label,
        modifier = modifier.height(height),
        contentScale = ContentScale.Fit,
    )
}

/**
 * `EdmnMarketLockup`: the logo with the product label under it, in the brand accent on the dark background. The label is
 * text and not part of the artwork (the supplied logo has no word "market" in it), exactly as Flutter draws it.
 */
@Composable
fun AzmnMarketLockup(onDark: Boolean = true, height: Dp = 120.dp, modifier: Modifier = Modifier) {
    Column(modifier = modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        AzmnLogo(
            variant = if (onDark) AzmnLogoVariant.OnDark else AzmnLogoVariant.Full,
            height = height,
        )
        Text(
            text = stringResource(R.string.market_label),
            style = AzmnType.headerTitle.toTextStyle(),
            color = if (onDark) AzmnColors.accent else AzmnColors.primary,
        )
    }
}

/**
 * The board's background: `EdmnColors.headerGradient` (primaryDeep -> primaryDark -> primary). Flutter uses it for the
 * splash, the onboarding pages and the wallet balance card, and so does this app.
 */
@Composable
fun AzmnBrandBackground(modifier: Modifier = Modifier) {
    // Flutter's gradient is AlignmentDirectional.topStart to bottomEnd, so in Arabic it runs from the top right corner.
    val rightToLeft = LocalLayoutDirection.current == LayoutDirection.Rtl
    Box(
        modifier = modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(AzmnColors.primaryDeep, AzmnColors.primaryDark, AzmnColors.primary),
                    start = if (rightToLeft) Offset(Float.POSITIVE_INFINITY, 0f) else Offset.Zero,
                    end = if (rightToLeft) Offset(0f, Float.POSITIVE_INFINITY) else Offset.Infinite,
                )
            )
    )
}

/**
 * The splash: the brand gradient with the lockup and a spinner, shown until the session is restored. Flutter's
 * `SplashScreen` (`apps/customer_mobile/lib/src/features/auth/splash_onboarding.dart`) draws the same three things in the
 * same order, and neither has a fixed delay: the app leaves as soon as the restore answers.
 */
@Composable
fun AzmnSplash(modifier: Modifier = Modifier) {
    Box(modifier = modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        AzmnBrandBackground()
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            AzmnMarketLockup(height = 150.dp)
            Spacer(Modifier.height(AzmnSpacing.xxl))
            // Flutter's splash spinner: 24 across, stroke 2.5, in `onPrimary`
            // (`apps/customer_mobile/lib/src/features/auth/splash_onboarding.dart:54`).
            AzmnSpinner(size = 24.dp, stroke = 2.5.dp, color = AzmnColors.onPrimary)
        }
    }
}
