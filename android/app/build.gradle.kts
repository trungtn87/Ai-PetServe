import java.security.KeyStore
import java.security.MessageDigest

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.trungtn87.petserve"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    testOptions.unitTests.isIncludeAndroidResources = true

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.trungtn87.petserve"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Health Connect cần Android 8 trở lên.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    providers.environmentVariable("PETSERVE_KEYSTORE_PATH").orNull?.let { path ->
        signingConfigs.getByName("debug").storeFile = file(path)
    }

    buildTypes {
        release {
            // Updates for this Owner retain the certificate used by the installed APK line.
            signingConfig = signingConfigs.getByName("debug")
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

val ownerSigning = android.signingConfigs.getByName("debug")
val verifyOwnerCertificate = tasks.register("verifyOwnerCertificate") {
    doLast {
        val file = requireNotNull(ownerSigning.storeFile)
        check(file.isFile) { "Missing compatible PetServe keystore. Release build stopped." }
        val store = KeyStore.getInstance(file, requireNotNull(ownerSigning.storePassword).toCharArray())
        val certificate = requireNotNull(store.getCertificate(ownerSigning.keyAlias))
        val digest = MessageDigest.getInstance("SHA-256").digest(certificate.encoded)
            .joinToString("") { "%02x".format(it) }
        check(digest == "a2d822353a0e0b85d1c54e3daee2fccb6969b8bd9855a6ec15f3ae32f22b8498") {
            "PetServe signing certificate mismatch. Release build stopped."
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach { dependsOn(verifyOwnerCertificate) }

repositories {
    maven("https://jitpack.io") {
        content { includeModule("cz.adaptech.tesseract4android", "tesseract4android") }
    }
}

dependencies {
    implementation("cz.adaptech.tesseract4android:tesseract4android:4.9.0")
    implementation("androidx.health.connect:connect-client:1.1.0")
    implementation("com.google.android.gms:play-services-location:21.4.0")
    implementation("com.google.android.gms:play-services-fitness:21.2.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.16.1")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
