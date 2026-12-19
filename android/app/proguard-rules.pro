# Alaa Studio Pro — R8 keep rules.
# FFmpegKit loads native libraries and calls back into Java/Kotlin via JNI,
# so its public API must keep its exact names.
-keep class com.arthenica.ffmpegkit.** { *; }
-keep class com.arthenica.smartexception.** { *; }
-dontwarn com.arthenica.**

# Flutter embedding + plugin registrant (also covered by Flutter's own
# consumer rules, kept here explicitly for safety).
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-dontwarn io.flutter.**

# uCrop (image_cropper) activity and its parcelable options.
-keep class com.yalantis.ucrop.** { *; }
-dontwarn com.yalantis.ucrop.**

# Keep the app's own activity (referenced from AndroidManifest).
-keep class com.alaadev.studiopro.MainActivity { *; }

# Preserve generic signatures / annotations used by plugins at runtime.
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes EnclosingMethod
-keepattributes InnerClasses
