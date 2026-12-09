import java.io.File
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseKeyProperties = Properties()
val releaseKeyFile = listOf(
    rootProject.file("key.properties"),
    File(System.getProperty("user.home"), ".android/talkbuddy-key.properties"),
).firstOrNull { it.exists() }

if (releaseKeyFile != null) {
    FileInputStream(releaseKeyFile).use { releaseKeyProperties.load(it) }
}

val hasReleaseSigning = releaseKeyFile != null &&
    !releaseKeyProperties.getProperty("storeFile").isNullOrBlank() &&
    !releaseKeyProperties.getProperty("storePassword").isNullOrBlank() &&
    !releaseKeyProperties.getProperty("keyAlias").isNullOrBlank() &&
    !releaseKeyProperties.getProperty("keyPassword").isNullOrBlank()

android {
    namespace = "ai.talkbuddy.talkbuddy"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "ai.talkbuddy.talkbuddy"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                val configuredPath = releaseKeyProperties.getProperty("storeFile")
                val candidate = File(configuredPath)
                storeFile = if (candidate.isAbsolute) candidate else File(releaseKeyFile!!.parentFile, configuredPath)
                storePassword = releaseKeyProperties.getProperty("storePassword")
                keyAlias = releaseKeyProperties.getProperty("keyAlias")
                keyPassword = releaseKeyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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

dependencies {
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("com.google.firebase:firebase-messaging:24.1.1")
}
