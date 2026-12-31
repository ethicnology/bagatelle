import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val unsignedRelease = System.getenv("BAGATELLE_UNSIGNED_RELEASE") == "true"
val requireProductionSigning = System.getenv("BAGATELLE_REQUIRE_PRODUCTION_SIGNING") == "true"
val debugSigningRequested = project.findProperty("allowDebugSignedRelease") == "true" ||
    System.getenv("ORG_GRADLE_PROJECT_allowDebugSignedRelease") == "true"
if (unsignedRelease && requireProductionSigning) {
    throw GradleException("BAGATELLE_UNSIGNED_RELEASE conflicts with BAGATELLE_REQUIRE_PRODUCTION_SIGNING.")
}
if (unsignedRelease && debugSigningRequested) {
    throw GradleException("BAGATELLE_UNSIGNED_RELEASE conflicts with allowDebugSignedRelease.")
}
if (unsignedRelease && project.hasProperty("android.injected.signing.store.file")) {
    throw GradleException("BAGATELLE_UNSIGNED_RELEASE conflicts with injected Android signing.")
}
val allowDebugSignedRelease = !requireProductionSigning && debugSigningRequested
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (!unsignedRelease && keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}
val hasReleaseKeystore = !unsignedRelease &&
    (keystorePropertiesFile.exists() || System.getenv("BAGATELLE_KEYSTORE_FILE") != null)
val missingReleaseKeystore = if (requireProductionSigning) {
    "Production release keystore required for distribution (configure android/key.properties or BAGATELLE_KEYSTORE_*). Debug signing is disabled."
} else {
    "Production release keystore required (configure android/key.properties or BAGATELLE_KEYSTORE_*), or set ORG_GRADLE_PROJECT_allowDebugSignedRelease=true for local/CI verification."
}
if (!unsignedRelease && !hasReleaseKeystore && !allowDebugSignedRelease &&
    gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }
) {
    throw GradleException(missingReleaseKeystore)
}
fun signingValue(property: String, environment: String): String =
    (keystoreProperties.getProperty(property) ?: System.getenv(environment))
        ?.takeIf { it.isNotBlank() }
        ?: error("Bagatelle: missing release signing configuration: $property")

val inviteHttpsHost = providers.gradleProperty("bagatelleInviteHost").orNull
val appLinksManifest = inviteHttpsHost?.let { host ->
    val dnsName = Regex(
        """(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?"""
    )
    require(host.length <= 253 && dnsName.matches(host)) {
        "bagatelleInviteHost must be a lowercase DNS hostname, without scheme, port, or path"
    }
    val template = file("src/main/AndroidManifest.xml").readText()
    val marker = "<!-- Optional verified HTTPS App Links -->"
    check(template.contains(marker)) { "Optional App Links marker missing from manifest" }
    layout.buildDirectory.file("generated/appLinks/AndroidManifest.xml").get().asFile.apply {
        parentFile.mkdirs()
        val manifest = template.replace(marker, """
            <intent-filter android:autoVerify="true">
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="https" android:host="${'$'}{inviteHttpsHost}"/>
            </intent-filter>
        """.trimIndent())
        if (!exists() || readText() != manifest) writeText(manifest)
    }
}

android {
    namespace = "org.ethicnology.bagatelle"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion
    if (appLinksManifest != null) {
        sourceSets.getByName("main").manifest.srcFile(appLinksManifest)
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.ethicnology.bagatelle"
        if (providers.gradleProperty("bagatelleSecurityProbe").orNull == "true") {
            applicationIdSuffix = ".securityprobe"
        }
        if (inviteHttpsHost != null) {
            manifestPlaceholders["inviteHttpsHost"] = inviteHttpsHost
        }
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
if (!unsignedRelease && !hasReleaseKeystore && !allowDebugSignedRelease) {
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
