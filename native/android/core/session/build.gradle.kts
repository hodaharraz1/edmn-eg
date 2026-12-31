// :core:session — the signed-in session: tokens, installation id and their storage.
//
// Tokens never leave this module in plain form: the Android implementation keeps them encrypted with a key that lives
// in the Android Keystore (see KeystoreSessionStore), and the pure-Kotlin half (SessionManager) is unit-tested on the
// JVM against a fake store, so refresh, expiry and sign-out have a test that runs in CI without a device.
plugins {
    alias(libs.plugins.android.library)
}

android {
    namespace = "eg.edmn.azmn.core.session"
    // API 37 minor 1: see the note in gradle/libs.versions.toml. A plain `compileSdk = 37` can only express minor 0,
    // and Compose 1.13.0 refuses to be consumed by a module compiled against 37.0.
    compileSdk {
        version = release(libs.versions.compileSdk.get().toInt()) {
            minorApiLevel = libs.versions.compileSdkMinor.get().toInt()
        }
    }

    defaultConfig {
        minSdk = libs.versions.minSdk.get().toInt()
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation(libs.kotlinx.coroutines.core)
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}
