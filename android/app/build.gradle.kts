import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.shunshou.shunshou_ledger"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.shunshou.shunshou_ledger"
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

        // Reuse Flutter's public build configuration for the verified OAuth callback.
        val defines = project.findProperty("dart-defines")?.toString().orEmpty()
            .split(',').filter { it.isNotEmpty() }
            .map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
            .associate { it.substringBefore('=') to it.substringAfter('=', "") }
        val host = defines["BAIDU_REDIRECT_HOST"].orEmpty()
        val name = defines["BAIDU_APP_NAME"].orEmpty()
        // Keep the App Link off whenever BaiduConfig.parse would disable binding in Dart.
        val enabled = host.length <= 253 && host.matches(
            Regex("""(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]"""),
        ) && defines["BAIDU_APP_KEY"].orEmpty().matches(Regex("[a-zA-Z0-9_-]{1,128}")) &&
            name.isNotEmpty() && name == name.trim() && !name.startsWith('.') && !name.endsWith('.') &&
            name.toByteArray(Charsets.UTF_8).size <= 255 &&
            !Regex("""[\p{Cc}\p{Cf}<>|:"*?/\\%#]""").containsMatchIn(name)
        manifestPlaceholders["baiduHost"] = if (enabled) host else "disabled.invalid"
        manifestPlaceholders["baiduEnabled"] = enabled.toString()
        manifestPlaceholders["baiduLaunchMode"] = if (enabled) "singleTask" else "singleTop"
        // Use the launcher component itself. Without configuration it must not handle web links.
        manifestPlaceholders["baiduLinkAction"] =
            if (enabled) "android.intent.action.VIEW" else "com.shunshou.shunshou_ledger.BAIDU_DISABLED"
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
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
