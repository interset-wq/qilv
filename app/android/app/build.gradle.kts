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

val releaseKeystore = System.getenv("QILV_ANDROID_KEYSTORE")?.trim().orEmpty()
val releaseStorePassword = System.getenv("QILV_ANDROID_KEYSTORE_PASSWORD")?.trim().orEmpty()
val releaseKeyAlias = System.getenv("QILV_ANDROID_KEY_ALIAS")?.trim().orEmpty()
val releaseKeyPassword = System.getenv("QILV_ANDROID_KEY_PASSWORD")?.trim().orEmpty()
val releaseSigningReady = listOf(
    releaseKeystore,
    releaseStorePassword,
    releaseKeyAlias,
    releaseKeyPassword,
).all { it.isNotEmpty() }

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

    signingConfigs {
        if (releaseSigningReady) {
            create("release") {
                storeFile = file(releaseKeystore)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // Release signing credentials come from environment variables and
            // are never committed. The task graph guard below blocks release
            // tasks when they are missing instead of shipping debug-signed APKs.
            signingConfig = if (releaseSigningReady) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

gradle.taskGraph.whenReady {
    val hasReleaseTask = allTasks.any { task ->
        task.name.contains("Release") || task.name.contains("release")
    }
    if (hasReleaseTask && !releaseSigningReady) {
        throw GradleException(
            "Release builds require QILV_ANDROID_KEYSTORE, QILV_ANDROID_KEYSTORE_PASSWORD, " +
                "QILV_ANDROID_KEY_ALIAS, and QILV_ANDROID_KEY_PASSWORD.",
        )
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
