pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "AzmnNative"

include(":core:design", ":core:network", ":core:session", ":core:strings", ":app:customer", ":app:admin")
// The feature packages. Their modules are added by the packages that own them (NATIVE-06 and the others); this line is
// the wiring those packages rely on, so they never have to touch this file.
include(":feature:classifieds", ":feature:messaging", ":feature:notifications")
