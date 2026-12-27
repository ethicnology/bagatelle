import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}
val hasReleaseKeystore = keystorePropertiesFile.exists() ||
    System.getenv("BAGATELLE_KEYSTORE_FILE") != null
val allowDebugSignedRelease = project.findProperty("allowDebugSignedRelease") == "true" ||
    System.getenv("ORG_GRADLE_PROJECT_allowDebugSignedRelease") == "true"
val missingReleaseKeystore = "Production release keystore required (configure android/key.properties or BAGATELLE_KEYSTORE_*), or set ORG_GRADLE_PROJECT_allowDebugSignedRelease=true for local/CI verification."
if (!hasReleaseKeystore && !allowDebugSignedRelease &&
    gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }
) {
    throw GradleException(missingReleaseKeystore)
}
fun signingValue(property: String, environment: String): String =
    (keystoreProperties.getProperty(property) ?: System.getenv(environment))
        ?.takeIf { it.isNotBlank() }
        ?: error("Bagatelle: missing release signing configuration: $property")

android {
    namespace = "org.ethicnology.bagatelle"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "org.ethicnology.bagatelle"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = file(signingValue("storeFile", "BAGATELLE_KEYSTORE_FILE"))
                storePassword = signingValue("storePassword", "BAGATELLE_KEYSTORE_PASSWORD")
                keyAlias = signingValue("keyAlias", "BAGATELLE_KEY_ALIAS")
                keyPassword = signingValue("keyPassword", "BAGATELLE_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else if (allowDebugSignedRelease) {
                logger.lifecycle("Bagatelle: explicit debug signing enabled for release verification only")
                signingConfigs.getByName("debug")
            } else {
                null
            }
        }
    }
}

// Aggregate tasks may pull in release tasks without naming Release on the CLI.
if (!hasReleaseKeystore && !allowDebugSignedRelease) {
    val requireReleaseSigning = tasks.register("requireReleaseSigning") {
        doLast { throw GradleException(missingReleaseKeystore) }
    }
    tasks.configureEach {
        if (name in setOf("packageRelease", "packageReleaseBundle")) {
            dependsOn(requireReleaseSigning)
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
