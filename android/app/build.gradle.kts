plugins {
    id("com.android.application")
    // El Flutter Gradle Plugin debe aplicarse después del de Android
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.tuinstituto.fitness_tracker"
    // IMPORTANTE: permission_handler 13 exige compilar contra el SDK 37
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.tuinstituto.fitness_tracker"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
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

// IMPORTANTE: Dependencia de biometría (va FUERA del bloque android { })
dependencies {
    implementation("androidx.biometric:biometric:1.1.0")
}
