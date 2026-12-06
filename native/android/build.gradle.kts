// Root build. Versions live in gradle/libs.versions.toml and nowhere else.
// AGP 9 has built-in Kotlin, so org.jetbrains.kotlin.android is not applied anywhere: applying it fails the build.
plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.android.library) apply false
    alias(libs.plugins.kotlin.compose) apply false
    alias(libs.plugins.kotlin.serialization) apply false
}
