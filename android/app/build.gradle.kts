import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Only the developer's local file may supply release-signing credentials.
val releaseSigningFile = rootProject.file("key.properties")
val releaseSigning = Properties().apply {
    if (releaseSigningFile.isFile) {
        releaseSigningFile.inputStream().use { load(it) }
    }
}
val releaseStoreFile = releaseSigning.getProperty("storeFile")
    ?.takeIf { it.isNotBlank() }
    ?.let { rootProject.file(it) }

android {
    namespace = "ch.plzbingo.plzbingo"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Keep this identifier stable for updates of the published app.
        applicationId = "ch.plzbingo.plzbingo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = releaseStoreFile
            storePassword = releaseSigning.getProperty("storePassword")
            keyAlias = releaseSigning.getProperty("keyAlias")
            keyPassword = releaseSigning.getProperty("keyPassword")
            storeType = releaseSigning.getProperty("storeType", "JKS")
        }
    }

    buildTypes {
        release {
            // Do not fall back to the Android debug certificate.
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

// Keep debug builds/tests available even when the release keystore is absent,
// but refuse to assemble a release APK/AAB without complete signing settings.
val verifyReleaseSigning = tasks.register("verifyReleaseSigning") {
    doLast {
        check(releaseSigningFile.isFile) {
            "Release signing requires android/key.properties. See RELEASE.md."
        }
        val missing = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
            .filter { releaseSigning.getProperty(it).isNullOrBlank() }
        check(missing.isEmpty()) {
            "Release signing: missing " + missing.joinToString(", ") + " in android/key.properties."
        }
        check(releaseStoreFile?.isFile == true) {
            "Release signing keystore not found. Check storeFile in android/key.properties."
        }
        check(!releaseStoreFile!!.name.equals("debug.keystore", ignoreCase = true) &&
            !releaseSigning.getProperty("keyAlias").equals("androiddebugkey", ignoreCase = true)) {
            "Do not sign releases with the Android debug keystore."
        }
    }
}

tasks.matching {
    it.name == "preReleaseBuild" || it.name == "validateSigningRelease"
}.configureEach {
    dependsOn(verifyReleaseSigning)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
