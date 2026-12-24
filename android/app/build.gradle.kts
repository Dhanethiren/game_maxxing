import java.util.Properties
import java.io.FileInputStream

// Release signing: create android/key.properties (never commit it). See README.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Game statistics and crash reports (docs/DATA.md). Without the settings file
// the game builds and runs just the same, it only sends nothing.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}

// Saving progress in Google Play Games. The file comes from Play Console ("Get
// resources", docs/LAUNCH_STEPS.md). Without it the game hides that feature.
val hasGamesIds = file("src/main/res/values/games-ids.xml").exists()

dependencies {
    implementation("com.google.android.gms:play-services-games-v2:22.1.0")
    // The player's age group, where the law makes every app ask (Phone.kt).
    implementation("com.google.android.play:age-signals:0.0.6")
}

android {
    namespace = "com.gamemaxxing.blocks"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        resValues = true
    }

    defaultConfig {
        if (!hasGamesIds) resValue("string", "app_id", "0")
        // The Play Store package name. It can never change after the first upload.
        applicationId = "com.gamemaxxing.blocks"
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
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Uses your upload key when android/key.properties exists,
            // otherwise the debug key so local release builds still work.
            signingConfig = if (keystorePropertiesFile.exists())
                signingConfigs.getByName("release")
            else
                signingConfigs.getByName("debug")
            // Code shrinking (R8) is off: it is the prime suspect for the first
            // build failing to start, and the size saving is small.
            isMinifyEnabled = false
            isShrinkResources = false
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
