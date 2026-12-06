plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "eg.edmn.azmn.admin"
    // API 37 minor 1: see the note in gradle/libs.versions.toml. A plain `compileSdk = 37` can only express minor 0,
    // and Compose 1.13.0 refuses to be consumed by a module compiled against 37.0.
    compileSdk {
        version = release(libs.versions.compileSdk.get().toInt()) {
            minorApiLevel = libs.versions.compileSdkMinor.get().toInt()
        }
    }

    defaultConfig {
        applicationId = "com.edmneg.admin.edmn_admin"
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = libs.versions.targetSdk.get().toInt()
        // D4: 100000 + the CI run number, so the first native build is above TestFlight 81 and never goes backwards.
        // CI passes -PazmnVersionCode; the default keeps a local build installable.
        versionCode = (project.findProperty("azmnVersionCode") as String?)?.toInt() ?: 100001
        versionName = (project.findProperty("azmnVersionName") as String?) ?: "1.0.0"

        // SEC-163: the admin app pins the production certificate. Two pins, always (current + next), so a routine
        // renewal does not lock out installed copies — see docs/mobile/CERT_PINNING.md and NATIVE_SNAPSHOT_BUDGET.md.
        // A debug/local build passes -PazmnAdminCertPins= and gets no pinning.
        val pins = (project.findProperty("azmnAdminCertPins") as String?)
            ?: "sha256/kyIdQCeYOw+bv45234LK7q0mwBLbt0CMbjFylHSIzhg="
        buildConfigField("String", "AZMN_CERT_PINS", "\"$pins\"")
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // The generated client's models use java.time; minSdk is 24, so it is desugared rather than raised.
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
    implementation(project(":core:design"))
    implementation(project(":core:network"))
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.activity.compose)
    implementation(libs.kotlinx.coroutines.core)
}
