// :feature:classifieds - the two sections, the browse and filter screens, one listing, my ads, saved ads, the
// phone-number requests and the new-ad wizard. Ads only: no cart, no checkout, no payment anywhere in this module.
//
// The strings come from :core:strings, which the l10n generator fills from the ARB files; a literal in this module
// would be copy that no translator ever sees, so there is none. Images are drawn by the caller (the app module owns
// RemoteImage) and photos are picked by the caller too, so the 1600px/q80 pipeline exists exactly once.
plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "eg.edmn.azmn.feature.classifieds"
    compileSdk {
        version = release(libs.versions.compileSdk.get().toInt()) {
            minorApiLevel = libs.versions.compileSdkMinor.get().toInt()
        }
    }

    defaultConfig {
        minSdk = libs.versions.minSdk.get().toInt()
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring(libs.desugar.jdk.libs)
    api(project(":core:network"))
    implementation(project(":core:design"))
    implementation(project(":core:strings"))
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons.core)
    implementation(libs.androidx.activity.compose)
    implementation(libs.kotlinx.coroutines.core)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}
