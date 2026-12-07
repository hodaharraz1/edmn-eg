// :app:admin - the admin app, generated from the admin API spec only.
//
// The admin client is generated inside this module, not in :core:network, for the same reason the iOS package has two
// targets: the customer app must not link the admin API surface, and the admin app must not link the customer one.
// The spec is the copy scripts/native/generate-native-api.ts --stage puts in native/android/core/network/spec; its
// SHA-256 is what native/api-spec.lock reviews, and nothing generated is committed.
import javax.inject.Inject
import java.util.Properties
import org.gradle.process.ExecOperations

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    // The generated models are kotlinx.serialization types, so the compiler plugin has to be on this module too.
    alias(libs.plugins.kotlin.serialization)
}

// The staged admin spec (45 paths, 47 operations). Read, never written: the source of truth is openapi/admin.v1.json.
val adminSpec = layout.projectDirectory.file("../../core/network/spec/admin.v1.json")
val generatedApi = layout.buildDirectory.dir("generated/openapi-admin")

// The generator as a resolvable configuration instead of the Gradle plugin (same reasoning as :core:network: the
// plugin's compatibility with a brand-new Gradle is a moving target, and this needs nothing but the build's JDK).
val openApiGenerator: Configuration by configurations.creating {
    isCanBeConsumed = false
    isCanBeResolved = true
}

/**
 * Generates the Kotlin admin client into its own declared output directory, registered through the Variant API below
 * (AGP 9 rejects a Provider inside the old SourceSet API).
 */
abstract class GenerateAdminClient : DefaultTask() {
    @get:InputFile
    abstract val spec: RegularFileProperty

    @get:OutputDirectory
    abstract val outputDir: DirectoryProperty

    @get:Classpath
    abstract val generatorClasspath: ConfigurableFileCollection

    @get:Input
    abstract val generatorMainClass: Property<String>

    @get:Inject
    abstract val exec: ExecOperations

    @TaskAction
    fun generate() {
        if (!spec.get().asFile.exists()) {
            error(
                "${spec.get().asFile} is missing: run " +
                    "`node --experimental-strip-types scripts/native/generate-native-api.ts --stage` from the repo root first",
            )
        }
        exec.javaexec {
            classpath = generatorClasspath
            mainClass.set(generatorMainClass.get())
            args(
                "generate",
                "-i", spec.get().asFile.absolutePath,
                "-g", "kotlin",
                "--library", "jvm-okhttp4",
                "-o", outputDir.get().asFile.absolutePath,
                // Same mappings as the customer client: free-form objects become JsonElement instead of Map<String, Any?>,
                // and "type":"number" becomes Double instead of BigDecimal, and kotlinx.serialization serializes neither.
                // Two free-form fields and two number fields live in the admin spec.
                "--type-mappings", "AnyType=JsonElement,number=kotlin.Double",
                "--import-mappings", "JsonElement=kotlinx.serialization.json.JsonElement",
                "--additional-properties",
                "packageName=eg.edmn.azmn.admin.api,sourceFolder=src/main/kotlin," +
                    "omitGradleWrapper=true,serializationLibrary=kotlinx_serialization",
                "--global-property", "apiTests=false,modelTests=false",
            )
        }
    }
}

val generateAdminApi = tasks.register<GenerateAdminClient>("generateAdminApi") {
    group = "build"
    description = "Generates the Kotlin admin client from openapi/admin.v1.json"
    spec.set(adminSpec)
    outputDir.set(generatedApi)
    generatorClasspath.from(openApiGenerator)
    generatorMainClass.set("org.openapitools.codegen.OpenAPIGenerator")
}

// NATIVE-11: release signing. The keystore and its passwords never enter the repo: the delivery workflow writes
// native/android/keystore.properties and release-keystore.jks on the runner only (docs/mobile/ANDROID_PLAY.md). Without
// that file a release build stays unsigned, so a missing owner setup cannot produce a bundle that looks shippable.
val releaseKeystore = rootProject.file("keystore.properties")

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
        // renewal does not lock out installed copies - see docs/mobile/CERT_PINNING.md and NATIVE_SNAPSHOT_BUDGET.md.
        // A debug/local build passes -PazmnAdminCertPins= and gets no pinning.
        val pins = (project.findProperty("azmnAdminCertPins") as String?)
            ?: "sha256/kyIdQCeYOw+bv45234LK7q0mwBLbt0CMbjFylHSIzhg="
        buildConfigField("String", "AZMN_CERT_PINS", "\"$pins\"")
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
        buildConfig = true
    }

    // The Arabic/English strings are generated by scripts/native/generate-native-l10n.ts into the customer app's res
    // tree, which is where the generator writes them for both apps (one ARB, one output). This module copies the two
    // values files into its own build directory rather than sharing the customer's res root, so the two themes.xml
    // files cannot collide.

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // The generated client's models use java.time; minSdk is 24, so it is desugared rather than raised.
        isCoreLibraryDesugaringEnabled = true
    }
}

// The generated Kotlin lands under <out>/src/main/kotlin; registering the output root is enough, because a Kotlin source
// root is read recursively. This is the Variant API route AGP 9 requires for a generated directory.
androidComponents {
    onVariants { variant ->
        variant.sources.kotlin?.addGeneratedSourceDirectory(generateAdminApi, GenerateAdminClient::outputDir)
    }
}

/**
 * The admin app's strings, copied from the generated customer resources: the app ships the same Arabic sentences as the
 * customer app (adminDashboard, adminSafetyReports, ...), and the generator owns them. A missing file here means the
 * generator was not run, which fails the resource merge instead of silently dropping labels.
 */
val syncAdminStrings by tasks.registering(Copy::class) {
    // The base file has to land in values/, exactly like the English one lands in values-en/. Copied to the root of the
    // generated directory it is not a resource file, so R.string is never generated and every R.string.* in this app
    // fails to resolve.
    from("../customer/src/main/res/values/strings.xml") { into("values") }
    from("../customer/src/main/res/values-en/strings.xml") { into("values-en") }
    into(layout.buildDirectory.dir("generated/adminStrings"))
}

// NATIVE-09-06-fix-1: AGP 9 refuses a Provider in the SourceSet API ("You cannot add Provider instances to the Android
// SourceSet API"), which failed this module's configuration before anything compiled. The copied directory is
// registered through the Variant API instead, and `preBuild` already depends on the copy, so the two values files are
// on disk before the resource merge reads them.
androidComponents {
    onVariants { variant ->
        val strings = layout.buildDirectory.dir("generated/adminStrings").get().asFile
        strings.mkdirs()
        variant.sources.res?.addStaticSourceDirectory(strings.absolutePath)
    }
}

tasks.named("preBuild") {
    dependsOn(generateAdminApi)
    dependsOn(syncAdminStrings)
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
    // Named directly as well as through :core:network: the session rules (one refresh, offline is not sign-out) are
    // what this app's login and MFA gate stand on.
    implementation(project(":core:session"))
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.activity.compose)
    implementation(libs.kotlinx.coroutines.core)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.okhttp)

    openApiGenerator(libs.openapi.generator.cli)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}
