# MediaPipe Tasks Vision & Core JNI classes
-keep class com.google.mediapipe.** { *; }

# Google Flogger used by MediaPipe Graph.<clinit> (stack-frame caller inspection)
-keep class com.google.common.flogger.** { *; }
-dontwarn com.google.common.flogger.**
-keepattributes SourceFile,LineNumberTable

# Protobuf classes used by MediaPipe Tasks options & graph serialization
-keep class * extends com.google.protobuf.GeneratedMessageLite { *; }
-keep class com.google.protobuf.** { *; }

# TensorFlow Lite / tflite_flutter JNI & GPU delegate classes
-keep class org.tensorflow.lite.** { *; }
-dontwarn org.tensorflow.lite.**

# App native MethodChannel / EventChannel bridges
-keep class id.ai4sdgs.isyara.isyara_app.** { *; }

# Flutter embedding & DartJNI
-keep class io.flutter.** { *; }
-keep class com.github.dart_lang.** { *; }

# Suppress harmless optional warnings
-dontwarn com.google.auto.value.**
-dontwarn javax.annotation.**
-dontwarn org.checkerframework.**
-dontwarn com.google.errorprone.**
-dontwarn com.google.j2objc.**
-dontwarn org.codehaus.mojo.**
-dontwarn sun.misc.Unsafe

# Flutter optional Play Core deferred components & MediaPipe optional proto classes
-dontwarn com.google.android.play.core.splitcompat.SplitCompatApplication
-dontwarn com.google.android.play.core.splitinstall.SplitInstallException
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManager
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManagerFactory
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest$Builder
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest
-dontwarn com.google.android.play.core.splitinstall.SplitInstallSessionState
-dontwarn com.google.android.play.core.splitinstall.SplitInstallStateUpdatedListener
-dontwarn com.google.android.play.core.tasks.OnFailureListener
-dontwarn com.google.android.play.core.tasks.OnSuccessListener
-dontwarn com.google.android.play.core.tasks.Task
-dontwarn com.google.mediapipe.proto.CalculatorProfileProto$CalculatorProfile
-dontwarn com.google.mediapipe.proto.GraphTemplateProto$CalculatorGraphTemplate
