import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    // Firebase push is optional: the module applies it only when a google-services.json exists (see below).
    alias(libs.plugins.google.services) apply false
}

// Firebase push is optional, the same shape the Flutter delivery build uses: the workflow writes google-services.json
// from a secret on the runner and deletes it afterwards. Without that file the plugin is never applied, PUSH_ENABLED is
// false, and the app builds and runs with push off - no token, no prompt, no build failure.
val googleServicesJson = file("google-services.json")
if (googleServicesJson.exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// NATIVE-11: release signing. The keystore and its passwords never enter the repo: the delivery workflow writes
// native/android/keystore.properties and release-keystore.jks on the runner only (docs/mobile/ANDROID_PLAY.md). Without
// that file a release build stays unsigned, so a missing owner setup cannot produce a bundle that looks shippable.
val releaseKeystore = rootProject.file("keystore.properties")

android {
    namespace = "eg.edmn.azmn.customer"
    // API 37 minor 1: see the note in gradle/libs.versions.toml. A plain `compileSdk = 37` can only express minor 0,
    // and Compose 1.13.0 refuses to be consumed by a module compiled against 37.0.
    compileSdk {
        version = release(libs.versions.compileSdk.get().toInt()) {
            minorApiLevel = libs.versions.compileSdkMinor.get().toInt()
        }
    }

    defaultConfig {
        applicationId = "com.edmneg.edmn_customer"
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = libs.versions.targetSdk.get().toInt()
        // D4: 100000 + the CI run number, so the first native build is above TestFlight 81 and never goes backwards.
        // CI passes -PazmnVersionCode; the default keeps a local build installable.
        versionCode = (project.findProperty("azmnVersionCode") as String?)?.toInt() ?: 100001
        versionName = (project.findProperty("azmnVersionName") as String?) ?: "1.0.0"
        // Read by PushRegistration: false whenever the build carries no google-services.json.
        buildConfigField("boolean", "PUSH_ENABLED", googleServicesJson.exists().toString())
        // NATIVE-ENV-1: which server the build talks to, chosen at build time (-PazmnApiFlavor=production) instead of by
        // editing MainActivity. A property rather than a product flavour on purpose: flavours rename every Gradle task
        // (assembleDebug becomes assembleStagingDebug) and the CI and Play workflows call the plain names. Anything the
        // enum does not recognise falls back to LOCAL, so a typo cannot point a build at production.
        val apiFlavor = (project.findProperty("azmnApiFlavor") as String?) ?: "staging"
        buildConfigField("String", "API_FLAVOR", "\"$apiFlavor\"")
        // The instrumented purchase tour (src/androidTest/.../LocalPurchaseTourTest.kt), run by native-ci.yml's
        // android-tour job on an emulator against the tour's own local server.
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    signingConfigs {
        if (releaseKeystore.exists()) {
            create("release") {
                val props = Properties().apply { releaseKeystore.inputStream().use { load(it) } }
                storeFile = file(props.getProperty("storeFile"))
                storePassword = props.getProperty("storePassword")
                keyAlias = props.getProperty("keyAlias")
                keyPassword = props.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (releaseKeystore.exists()) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    buildFeatures {
        compose = true
        // VERSION_NAME is read for the device block the server binds a session to.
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
    // Optional push: the SDK is always on the classpath, but nothing starts it unless PUSH_ENABLED is true.
    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.messaging)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons.core)
    implementation(libs.androidx.core.ktx)
    // The feature modules. Each one owns its screens and reads R.string from :core:strings; the app only depends on them.
    implementation(project(":feature:classifieds"))
    implementation(project(":feature:messaging"))
    implementation(project(":feature:notifications"))
    implementation(libs.androidx.activity.compose)
    implementation(libs.kotlinx.coroutines.core)
    testImplementation(libs.junit)
    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.junit)
    debugImplementation(libs.androidx.compose.ui.test.manifest)
    implementation(libs.coil.compose)
    implementation(libs.coil.network.okhttp)
}
