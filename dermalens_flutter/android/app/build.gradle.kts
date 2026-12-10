plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.dermalens_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.example.dermalens_app"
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

// Kotlin 2.4 DSL (kotlinOptions {} is deprecated)
kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

// tflite_flutter 0.11.0 pins org.tensorflow:tensorflow-lite 2.11.0, whose
// sibling artifacts (-api, -gpu, -gpu-api) all share the "org.tensorflow.lite"
// namespace. TFLite ≥2.16.1 gives them unique namespaces, which AGP 9's
// manifest validation requires — force the newer (binary-compatible) versions.
configurations.all {
    resolutionStrategy.force(
        "org.tensorflow:tensorflow-lite:2.16.1",
        "org.tensorflow:tensorflow-lite-api:2.16.1",
        "org.tensorflow:tensorflow-lite-gpu:2.16.1",
        "org.tensorflow:tensorflow-lite-gpu-api:2.16.1",
    )
}
