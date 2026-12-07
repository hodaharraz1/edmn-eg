// :feature:messaging - the chat list and one conversation. Filled by NATIVE-06B.
//
// The module exists from NATIVE-06A so the shell's wiring (settings.gradle.kts, the app's dependency) resolves while the
// package that fills it lands. It carries no screens yet: an empty module compiles, a missing one fails the build.
plugins {
    alias(libs.plugins.android.library)
}

android {
    namespace = "eg.edmn.azmn.feature.messaging"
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
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    api(project(":core:network"))
}
