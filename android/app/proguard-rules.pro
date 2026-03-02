# ProGuard Rules for Face Attendance App
# Generated: 27/01/2026

# ============================================
# FLUTTER & DART
# ============================================
# Flutter framework
-keep class io.flutter.** { *; }
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn io.flutter.**

# ============================================
# FIREBASE
# ============================================
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# Firebase Messaging
-keep class com.google.firebase.messaging.** { *; }
-keep class com.google.firebase.iid.** { *; }

# ============================================
# GOOGLE ML KIT (Face Detection)
# ============================================
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.vision.** { *; }
-dontwarn com.google.mlkit.**

# ============================================
# CAMERA & IMAGE
# ============================================
# CameraX
-keep class androidx.camera.** { *; }
-dontwarn androidx.camera.**

# Image Picker
-keep class io.flutter.plugins.imagepicker.** { *; }

# ============================================
# LOCATION & PERMISSIONS
# ============================================
# Geolocator
-keep class com.baseflow.geolocator.** { *; }
-keep class com.google.android.gms.location.** { *; }

# Permission Handler
-keep class com.baseflow.permissionhandler.** { *; }

# ============================================
# LOCAL NOTIFICATIONS
# ============================================
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# ============================================
# HTTP & NETWORK
# ============================================
# OkHttp (used by http package)
-dontwarn okhttp3.**
-dontwarn okio.**
-keep class okhttp3.** { *; }
-keep class okio.** { *; }

# ============================================
# DATABASE
# ============================================
# SQLite / Sqflite
-keep class com.davidmartos96.sqflite_sqlcipher.** { *; }

# ============================================
# KOTLIN & COROUTINES
# ============================================
-keep class kotlin.** { *; }
-keep class kotlin.Metadata { *; }
-dontwarn kotlin.**
-keepclassmembers class **$WhenMappings {
    <fields>;
}
-keepclassmembers class kotlin.Metadata {
    public <methods>;
}

# Coroutines
-keepnames class kotlinx.coroutines.internal.MainDispatcherFactory {}
-keepnames class kotlinx.coroutines.CoroutineExceptionHandler {}
-keepclassmembernames class kotlinx.** {
    volatile <fields>;
}

# ============================================
# GENERAL ANDROID
# ============================================
# Keep native methods
-keepclasseswithmembernames class * {
    native <methods>;
}

# Keep custom views
-keepclasseswithmembers class * {
    public <init>(android.content.Context, android.util.AttributeSet);
}

# Keep Parcelables
-keep class * implements android.os.Parcelable {
    public static final android.os.Parcelable$Creator *;
}

# Keep Serializable
-keepnames class * implements java.io.Serializable
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    !static !transient <fields>;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}

# ============================================
# REMOVE LOGGING (Production)
# ============================================
# Remove Log.v, Log.d, Log.i (keep Log.w and Log.e)
-assumenosideeffects class android.util.Log {
    public static *** v(...);
    public static *** d(...);
    public static *** i(...);
}

# ============================================
# OPTIMIZATION
# ============================================
# Optimization is safe with these settings
-optimizations !code/simplification/arithmetic,!code/simplification/cast,!field/*,!class/merging/*
-optimizationpasses 5
-allowaccessmodification
-dontpreverify

# ============================================
# DEBUGGING (Comment out for production)
# ============================================
# Uncomment for easier debugging of ProGuard issues:
# -dontobfuscate
# -keepattributes SourceFile,LineNumberTable
-keepattributes *Annotation*
-keepattributes Signature
-keepattributes Exceptions

# ============================================
# CUSTOM APP CLASSES
# ============================================
# If you have custom Kotlin/Java classes that are accessed via reflection,
# add keep rules here. For example:
# -keep class ai.azvision.faceattendance.** { *; }
