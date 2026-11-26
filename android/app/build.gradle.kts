import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.isFile) {
    FileInputStream(keystorePropertiesFile).use { stream ->
        keystoreProperties.load(stream)
    }
}

fun resolveSigningValue(propKey: String, vararg envKeys: String): String? {
    val fromProps = keystoreProperties.getProperty(propKey)?.trim()
    if (!fromProps.isNullOrEmpty()) {
        return fromProps
    }
    for (envKey in envKeys) {
        val fromEnv = System.getenv(envKey)?.trim()
        if (!fromEnv.isNullOrEmpty()) {
            return fromEnv
        }
    }
    return null
}

val releaseStoreFilePath = resolveSigningValue(
    "storeFile",
    "MC00_KEYSTORE_FILE",
    "ANDROID_KEYSTORE_PATH",
    "KEYSTORE_FILE",
)
val releaseStoreFile = releaseStoreFilePath?.let { path ->
    val candidate = File(path)
    if (candidate.isAbsolute) candidate else rootProject.file(path)
}
val releaseStorePassword = resolveSigningValue(
    "storePassword",
    "MC00_KEYSTORE_PASSWORD",
    "ANDROID_KEYSTORE_PASSWORD",
    "KEYSTORE_PASSWORD",
)
val releaseKeyAlias = resolveSigningValue(
    "keyAlias",
    "MC00_KEY_ALIAS",
    "ANDROID_KEY_ALIAS",
    "KEY_ALIAS",
)
val releaseKeyPassword = resolveSigningValue(
    "keyPassword",
    "MC00_KEY_PASSWORD",
    "ANDROID_KEY_PASSWORD",
    "KEY_PASSWORD",
)

val hasReleaseKeystore = releaseStoreFile != null &&
    releaseStoreFile.isFile &&
    !releaseStorePassword.isNullOrEmpty() &&
    !releaseKeyAlias.isNullOrEmpty() &&
    !releaseKeyPassword.isNullOrEmpty()

android {
    namespace = "com.mc00.flash"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.mc00.flash"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "WARNING [mc00Flash]: Release keystore not configured via android/key.properties " +
                        "or CI environment variables. Falling back to debug signing config and " +
                        "appending -debugsigned suffix to release APK outputs.",
                )
                signingConfigs.getByName("debug")
            }
        }
    }

    applicationVariants.configureEach {
        if (buildType.name == "release" && !hasReleaseKeystore) {
            outputs.configureEach {
                @Suppress("DEPRECATION")
                val apkOutput = this as? com.android.build.gradle.api.ApkVariantOutput
                if (apkOutput != null &&
                    apkOutput.outputFileName.endsWith(".apk") &&
                    !apkOutput.outputFileName.endsWith("-debugsigned.apk")
                ) {
                    apkOutput.outputFileName =
                        apkOutput.outputFileName.removeSuffix(".apk") + "-debugsigned.apk"
                }
            }
            assembleProvider.configure {
                doLast {
                    val flutterApkDir = layout.buildDirectory.dir("outputs/flutter-apk").get().asFile
                    if (flutterApkDir.isDirectory) {
                        flutterApkDir.listFiles()
                            ?.filter { file ->
                                file.isFile &&
                                    file.name.endsWith("-release.apk") &&
                                    !file.name.endsWith("-debugsigned.apk")
                            }
                            ?.forEach { releaseApk ->
                                val debugSignedApk = File(
                                    flutterApkDir,
                                    releaseApk.name.removeSuffix(".apk") + "-debugsigned.apk",
                                )
                                releaseApk.copyTo(debugSignedApk, overwrite = true)
                            }
                    }
                }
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
