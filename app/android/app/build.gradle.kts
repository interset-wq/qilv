plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val flutterTargetPlatform = providers.gradleProperty("target-platform").orNull
    ?: throw org.gradle.api.GradleException(
        "Build Android with one --target-platform value, e.g. android-x64. " +
            "Use scripts/build-android.ps1 to select a matching Go ABI.",
    )
val (goTarget, androidAbi) = when (flutterTargetPlatform) {
    "android-x64" -> "android/amd64" to "x86_64"
    "android-arm64" -> "android/arm64" to "arm64-v8a"
    "android-arm" -> "android/arm" to "armeabi-v7a"
    else -> throw org.gradle.api.GradleException(
        "Unsupported or multi-ABI target '$flutterTargetPlatform'. " +
            "Choose android-x64, android-arm64, or android-arm.",
    )
}
val goCoreAar = layout.buildDirectory.file(
    "generated/go-core/$flutterTargetPlatform/qilvcore.aar",
)
val generateGoCore by tasks.registering(Exec::class) {
    val backendDirectory = rootProject.file("../../backend")
    val aarFile = goCoreAar.get().asFile
    inputs.property("flutterTargetPlatform", flutterTargetPlatform)
    inputs.files(fileTree(backendDirectory) {
        include("internal/**/*.go", "mobile/**/*.go", "go.mod", "go.sum")
    })
    outputs.file(aarFile)
    workingDir(backendDirectory)
    environment(
        "ANDROID_HOME",
        System.getenv("ANDROID_HOME")?.takeIf { it.isNotBlank() }
            ?: android.sdkDirectory.absolutePath,
    )
    environment(
        "ANDROID_NDK_HOME",
        System.getenv("ANDROID_NDK_HOME")?.takeIf { it.isNotBlank() }
            ?: file("${android.sdkDirectory}/ndk/${android.ndkVersion}").absolutePath,
    )
    doFirst {
        aarFile.parentFile.mkdirs()
    }
    commandLine(
        "go",
        "tool",
        "gomobile",
        "bind",
        "-target=$goTarget",
        "-javapkg=io.github.intersetwq.qilv.core",
        "-o=${aarFile.absolutePath}",
        "./mobile",
    )
}

android {
    namespace = "io.github.intersetwq.qilv"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.github.intersetwq.qilv"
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
        ndk {
            abiFilters += androidAbi
        }
    }

    packaging {
        jniLibs {
            excludes += listOf("armeabi-v7a", "arm64-v8a", "x86", "x86_64")
                .filter { it != androidAbi }
                .map { "lib/$it/**" }
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    implementation(files(goCoreAar).builtBy(generateGoCore))
}

tasks.named("preBuild").configure {
    dependsOn(generateGoCore)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
