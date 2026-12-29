# NewPipeExtractor usa Rhino (JavaScript) y reflexión.
-keep class org.schabi.newpipe.extractor.** { *; }
-keep class org.mozilla.javascript.** { *; }
-keep class org.mozilla.classfile.ClassFileWriter
-dontwarn org.mozilla.javascript.**
-dontwarn javax.script.**
-dontwarn java.beans.**
-dontwarn jdk.dynalink.**
-dontwarn org.jsoup.**
-dontwarn com.google.re2j.**
-dontwarn okhttp3.**
-dontwarn org.joda.**
-dontwarn org.slf4j.**
# WorkManager crea el trabajo por su nombre.
-keep class com.jisb.sonora.DownloadWorker { *; }
# WorkManager y su base también se crean por nombre, con su constructor: sin
# esto la versión final se cerraba al abrir (lo encontró la prueba en Android).
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.InputMerger { <init>(); }
-keep class * extends androidx.work.ListenableWorker {
    <init>(android.content.Context, androidx.work.WorkerParameters);
}
