# Peeder V1 Android R8 / ProGuard keep rules
# Preserve Firebase Realtime Database, Auth, Messaging, and Crashlytics metadata.

-keepattributes Signature
-keepattributes *Annotation*
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# Firebase Realtime Database serialization & listeners
-keep class com.google.firebase.database.** { *; }
-keep class io.flutter.plugins.firebase.database.** { *; }

# Firebase Messaging & Auth plugins
-keep class io.flutter.plugins.firebase.messaging.** { *; }
-keep class io.flutter.plugins.firebase.auth.** { *; }
-keep class io.flutter.plugins.firebase.crashlytics.** { *; }
