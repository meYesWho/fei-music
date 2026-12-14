import java.io.FileInputStream
import java.io.File
import java.util.Properties
import java.security.KeyStore
import java.security.MessageDigest

plugins {
    id("com.android.application")
    //id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

data class ReleaseProfile(
    val propertiesFile: File,
    val certificateFile: File,
    val properties: Properties,
) {
    fun isConfigured() = propertiesFile.exists() && listOf(
        "storeFile", "storePassword", "keyAlias", "keyPassword"
    ).all { !properties.getProperty(it).isNullOrBlank() }
}

fun releaseProfile(name: String): ReleaseProfile {
    val profileFile = rootProject.file("key.$name.properties")
    val propertiesFile = if (name == "kugou" && !profileFile.exists()) {
        rootProject.file("key.properties")
    } else if (name == "kuwo" && !profileFile.exists()) {
        rootProject.file("key.properties")
    } else profileFile
    val properties = Properties()
    if (propertiesFile.exists()) properties.load(FileInputStream(propertiesFile))
    return ReleaseProfile(
        propertiesFile,
        rootProject.file("release-certificate-$name.sha256").let {
            if (!it.exists()) rootProject.file("release-certificate.sha256") else it
        },
        properties,
    )
}

val kugouProfile = releaseProfile("kugou")
val kuwoProfile = releaseProfile("kuwo")

gradle.taskGraph.whenReady {
    val releaseTasks = allTasks.filter { it.project == project && it.name.contains("Release") }
    for (task in releaseTasks) {
        val profile = when {
            task.name.contains("KuwoCompat", ignoreCase = true) -> "kuwo" to kuwoProfile
            task.name.contains("KugouCompat", ignoreCase = true) -> "kugou" to kugouProfile
            else -> continue
        }
        val (name, signing) = profile
        check(signing.isConfigured()) {
            "${name} release 签名未配置完整，请检查 android/key.$name.properties。"
        }
        val signingStore = rootProject.file(signing.properties.getProperty("storeFile"))
        check(signingStore.isFile) { "${name} release keystore 不存在：${signingStore.path}" }
        check(signing.certificateFile.isFile) { "缺少固定证书指纹：${signing.certificateFile.path}" }
        val store = KeyStore.getInstance(signingStore, signing.properties.getProperty("storePassword").toCharArray())
        val alias = signing.properties.getProperty("keyAlias")
        check(store.isKeyEntry(alias)) { "${name} release keystore 中不存在指定的私钥别名。" }
        val fingerprint = MessageDigest.getInstance("SHA-256")
            .digest(store.getCertificate(alias).encoded).joinToString("") { "%02x".format(it) }
        check(fingerprint.equals(signing.certificateFile.readText().trim(), ignoreCase = true)) {
            "${name} release 证书与固定证书不一致，拒绝构建。"
        }
    }
}

android {
    namespace = "com.hoilai.mm.music"
    // permission_handler_android requires API 37; min/target SDK stay independent.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        create("kugouRelease") {
            if (kugouProfile.isConfigured()) {
                storeFile = rootProject.file(kugouProfile.properties.getProperty("storeFile"))
                storePassword = kugouProfile.properties.getProperty("storePassword")
                keyAlias = kugouProfile.properties.getProperty("keyAlias")
                keyPassword = kugouProfile.properties.getProperty("keyPassword")
            }
        }
        create("kuwoRelease") {
            if (kuwoProfile.isConfigured()) {
                storeFile = rootProject.file(kuwoProfile.properties.getProperty("storeFile"))
                storePassword = kuwoProfile.properties.getProperty("storePassword")
                keyAlias = kuwoProfile.properties.getProperty("keyAlias")
                keyPassword = kuwoProfile.properties.getProperty("keyPassword")
            }
        }
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.hoilai.mm.music"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // 不能用 flutter.minSdkVersion（CI 的 Flutter 3.47.1 解析为 24）：
        // 车载歌词依赖 SuperLyricApi 3.4 的 AAR 清单声明 minSdk 26（Android 8.0），
        // 低于 26 会在 Manifest 合并阶段直接失败：
        //   "uses-sdk:minSdkVersion 24 cannot be smaller than version 26 declared
        //    in library com.github.HChenX:SuperLyricApi"
        // Android 8.0（2017 年发布）覆盖 99%+ 活跃设备，直接提到 26。
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        ndk {
            abiFilters.clear()
            abiFilters.add("arm64-v8a")
        }
    }

    flavorDimensions += "mediaIdentity"
    productFlavors {
        create("kugouCompat") {
            dimension = "mediaIdentity"
            applicationId = "com.kugou.android"
            signingConfig = signingConfigs.getByName("kugouRelease")
        }
        create("kuwoCompat") {
            dimension = "mediaIdentity"
            applicationId = "cn.kuwo.player"
            signingConfig = signingConfigs.getByName("kuwoRelease")
        }
    }

    buildTypes {
        release {
            ndk {
                abiFilters.clear()
                abiFilters.add("arm64-v8a")
            }
            // Optimize native startup code and remove unused plugin classes.
            isMinifyEnabled = true
            // Keep resource packaging unchanged while measuring code optimization.
            isShrinkResources = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
        debug {
            isMinifyEnabled = false
        }
    }
}
kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}


// === 依赖解析策略：对 JitPack 等按需构建的仓库不缓存失败结果，确保一次冷启动失败后
// 等若干秒再次构建时能重新尝试拉取（而不是被 Gradle 本地缓存的 "404 / module not found"
// 结果一直挡住）。
configurations.all {
    resolutionStrategy {
        // changing 模块（例如 JitPack 的版本号固定但 artifact 是懒构建）不缓存
        cacheChangingModulesFor(0, "seconds")
        // 动态版本（1.+、[1.0, 2.0) 等）不缓存，本项目未用，保留默认即可。
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    // SuperLyricApi（https://github.com/HChenX/SuperLyricApi 3.4）
    // AAR 通过 JitPack 发布。JitPack 是"首次请求时才在服务器端懒构建"，
    // 所以把该依赖标记为 `changing = true`，配合上面的
    // `cacheChangingModulesFor(0 seconds)` 让 Gradle 不会永远缓存首次 404。
    // 同时在 CI workflow 里做了 JitPack 冷启动失败 → sleep 90s → 重试的兜底。
    implementation("com.github.HChenX:SuperLyricApi:3.4") {
        isChanging = true
    }
}

flutter {
    source = "../.."
}
