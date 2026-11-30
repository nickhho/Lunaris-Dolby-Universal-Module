# Manifest components are kept automatically by AGP.
# The effect classes call into the framework via reflection; keep their names for readable logs.
-keep class org.lunaris.dolby.audio.** { *; }
-keepattributes SourceFile,LineNumberTable
-dontwarn org.lsposed.hiddenapibypass.**
