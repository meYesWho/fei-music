# SuperLyricApi 混淆规则
-keep class com.hchen.superlyricapi.** { *; }

# shared_preferences_android 2.5.x: Kotlin 方法经 JNI 按名查找，
# R8 会改名/裁剪导致运行时 NoSuchMethodError（启动登录页即崩），整包保留
-keep class io.flutter.plugins.sharedpreferences.** { *; }
