## Flutter Local Notifications & Gson R8/ProGuard Rules
# Required for flutter_local_notifications < v19 under AGP 8+ R8 full mode

-keep class com.dexterous.** { *; }

# Preserve generic type metadata required by Gson TypeToken
-keepattributes Signature
-keepattributes *Annotation*

-dontwarn sun.misc.**

# Suppress R8 missing-class errors for unused Flutter deferred components (Play Core)
-dontwarn com.google.android.play.core.**

# Keep Gson TypeAdapter / Serializer / Deserializer interfaces
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer

# Prevent R8 from stripping @SerializedName fields
-keepclassmembers,allowobfuscation class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# Retain generic signatures of TypeToken and its anonymous subclasses (R8 3.0+)
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken

# General Flutter engine / plugin safety rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }