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
