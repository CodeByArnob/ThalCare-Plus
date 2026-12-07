# ============================================================
# ThalCare+ ProGuard / R8 rules (R8 full-mode compatible)
# Targeted keep rules for Flutter engine, native receivers,
# JNI-bridged plugins, Gson models, Tink, and PDF/Printing.
# ============================================================

# --------------- App entrypoints & receivers ---------------
-keep class com.arnobrazz.thalcare_flutter.** { *; }

# --------------- Flutter engine entrypoints ---------------
-keep class io.flutter.app.FlutterApplication { *; }
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-keep class io.flutter.embedding.engine.FlutterJNI { *; }
-keep class io.flutter.embedding.engine.FlutterJNI$* { *; }
-keep class io.flutter.embedding.engine.plugins.FlutterPlugin
-keep class * implements io.flutter.embedding.engine.plugins.FlutterPlugin { *; }
-keep class io.flutter.embedding.android.FlutterActivity { *; }
-keep class io.flutter.embedding.android.FlutterFragmentActivity { *; }
-keep class io.flutter.view.FlutterCallbackInformation { *; }
-keep class io.flutter.plugin.common.** { *; }
-dontwarn io.flutter.**

# --------------- JNI bridge (path_provider_android, shared_preferences_android) ---------------
-keep class com.github.dart_lang.jni.** { *; }
-keep class com.github.dart_lang.jni_flutter.** { *; }
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-dontwarn io.flutter.plugins.sharedpreferences.**
-keep class kotlin.Result { *; }
-keep class kotlin.Result$Failure { *; }
-keep class kotlin.Unit { *; }
-keep class kotlin.coroutines.Continuation { *; }
-keep class kotlin.coroutines.intrinsics.CoroutineSingletons { *; }
-keep class kotlin.coroutines.intrinsics.IntrinsicsKt { *; }
-keep class kotlin.coroutines.intrinsics.IntrinsicsKt__IntrinsicsKt { *; }
-keep class kotlin.coroutines.intrinsics.IntrinsicsKt__IntrinsicsJvmKt { *; }
-keep class kotlin.jvm.internal.DefaultConstructorMarker { *; }
-keep class kotlin.enums.EnumEntries { *; }
-keepclassmembers class * extends androidx.datastore.preferences.protobuf.GeneratedMessageLite {
    <fields>;
    <init>(...);
}
-keepclasseswithmembernames,includedescriptorclasses class androidx.datastore.core.NativeSharedCounter {
    native <methods>;
}

# --------------- flutter_secure_storage & Tink ---------------
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-dontwarn com.it_nomads.fluttersecurestorage.**
-keepclassmembers class * extends com.google.crypto.tink.shaded.protobuf.GeneratedMessageLite {
    <fields>;
    <init>(...);
}
-dontwarn com.google.crypto.tink.**

# --------------- flutter_local_notifications & Gson (R8 full mode) ---------------
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn com.dexterous.flutterlocalnotifications.**
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken

# --------------- printing & PDF conversion ---------------
-keep class net.nfet.flutter.printing.** { *; }
-keep class android.print.PdfConvert { *; }
-keep class android.print.PdfConvert$* { *; }
-dontwarn net.nfet.flutter.printing.**

# --------------- share_plus, file_picker, permission_handler, url_launcher ---------------
-keep class dev.fluttercommunity.plus.share.** { *; }
-dontwarn dev.fluttercommunity.plus.share.**
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-dontwarn com.mr.flutter.plugin.filepicker.**
-keep class com.baseflow.permissionhandler.** { *; }
-dontwarn com.baseflow.permissionhandler.**
-keep class io.flutter.plugins.urllauncher.** { *; }
-dontwarn io.flutter.plugins.urllauncher.**

# --------------- Reflection & serialization attributes ---------------
-keepattributes Signature,
                RuntimeVisibleAnnotations,
                RuntimeVisibleParameterAnnotations,
                RuntimeVisibleTypeAnnotations,
                AnnotationDefault,
                EnclosingMethod,
                InnerClasses

# --------------- Platform & optional crypto warnings ---------------
-dontwarn android.**
-dontwarn androidx.**
-dontwarn org.bouncycastle.**
-dontwarn com.nimbusds.**
-dontwarn javax.crypto.**
-dontwarn java.security.**

# Preserve line numbers for crash stack traces
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
