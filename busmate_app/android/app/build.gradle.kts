
plugins {
    id("com.android.application")
    id("com.google.gms.google-services")

    // Flutter Gradle Plugin must be applied after Android and Kotlin plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.busmate_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.example.busmate_app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val signingFile = System.getenv("AUGO_STORE")
    if (signingFile != null) {
        signingConfigs.create("campus") {
            storeFile = file(signingFile)
            keyAlias = System.getenv("AUGO_ALIAS")
            storePassword = System.getenv("AUGO_PASSWORD")
            keyPassword = System.getenv("AUGO_KEY_PASSWORD") ?: System.getenv("AUGO_PASSWORD")
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("campus")
        }
    }
}

gradle.taskGraph.whenReady {
    if (allTasks.any { it.project == project && it.name in listOf("assembleRelease", "bundleRelease") }) {
        check(!System.getenv("AUGO_STORE").isNullOrBlank()) { "Use the AU GO signed build script for releases." }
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
