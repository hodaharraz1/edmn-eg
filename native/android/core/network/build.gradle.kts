// :core:network — the generated API client and the one gateway the session module talks to.
//
// The client is generated at build time from openapi/mobile.v1.json (staged here by
// scripts/native/generate-native-api.ts --stage) and never committed: 800+ generated files in a diff hide the hand
// written code and go stale silently. The spec's SHA-256 is what is reviewed (native/api-spec.lock).
import javax.inject.Inject
import org.gradle.process.ExecOperations

plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.serialization)
}

val openApiSpec = layout.projectDirectory.file("spec/mobile.v1.json")
val generatedApi = layout.buildDirectory.dir("generated/openapi")

// The generator CLI as a resolvable configuration instead of the Gradle plugin: the plugin's compatibility with a
// brand-new Gradle is a moving target, and this needs nothing but a JDK (17, already the build's).
val openApiGenerator: Configuration by configurations.creating {
    isCanBeConsumed = false
    isCanBeResolved = true
}

/**
 * The generator as its own task with a declared output directory. AGP 9 rejects a `Provider` inside the old SourceSet API
 * ("You cannot add Provider instances to the Android SourceSet API"), so the generated directory is registered through
 * the Variant API below, which needs a task whose output it can own.
 */
abstract class GenerateOpenApiClient : DefaultTask() {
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
                // Two mappings the spec cannot express, both because the generator's Kotlin default type does not
                // serialize:
                // - Free-form objects ({"type":"object","additionalProperties":{}}) come out as Map<String, Any?>, which
                //   kotlinx.serialization cannot serialize ("Serializer for element of type kotlin.Any? has not been
                //   found"). Mapping the generator's AnyType to JsonElement keeps the spec untouched and fixes every
                //   such field at once (4 in mobile.v1.json, 2 in admin.v1.json).
                // - "type":"number" comes out as java.math.BigDecimal, which kotlinx.serialization cannot serialize
                //   either ("Serializer for element of type java.math.BigDecimal? has not been found"): the 9 rating and
                //   rate fields under components/schemas in mobile.v1.json (24 "type":"number" occurrences in the whole
                //   file, the rest are parameters). No money field is affected, since money is integer piastres. Double
                //   keeps the JSON wire shape and leaves the spec untouched.
                "--type-mappings", "AnyType=JsonElement,number=kotlin.Double",
                "--import-mappings", "JsonElement=kotlinx.serialization.json.JsonElement",
                "--additional-properties",
                "packageName=eg.edmn.azmn.core.network.api,sourceFolder=src/main/kotlin," +
                    "omitGradleWrapper=true,serializationLibrary=kotlinx_serialization",
                "--global-property", "apiTests=false,modelTests=false",
            )
        }
    }
}

val generateApi = tasks.register<GenerateOpenApiClient>("generateApi") {
    group = "build"
    description = "Generates the Kotlin client from openapi/mobile.v1.json"
    spec.set(openApiSpec)
    outputDir.set(generatedApi)
    generatorClasspath.from(openApiGenerator)
    generatorMainClass.set("org.openapitools.codegen.OpenAPIGenerator")
}

android {
    namespace = "eg.edmn.azmn.core.network"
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
        // The generated client's models use java.time; minSdk is 24, so it is desugared rather than raised.
        isCoreLibraryDesugaringEnabled = true
    }
}

// The generated Kotlin lands under <out>/src/main/kotlin; registering the output root is enough, because a Kotlin source
// root is read recursively. This is the Variant API route AGP 9 requires for a generated directory.
androidComponents {
    onVariants { variant ->
        variant.sources.kotlin?.addGeneratedSourceDirectory(generateApi, GenerateOpenApiClient::outputDir)
    }
}

tasks.named("preBuild") { dependsOn(generateApi) }

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring(libs.desugar.jdk.libs)
    api(project(":core:session"))
    implementation(libs.kotlinx.coroutines.core)
    implementation(libs.kotlinx.serialization.json)
    api(libs.okhttp)

    openApiGenerator(libs.openapi.generator.cli)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.okhttp.mockwebserver)
}
