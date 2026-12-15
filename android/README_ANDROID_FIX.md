# ملفات تصحيح خطأ Gradle و AGP في مشروع Flutter

استبدل الملفات التالية داخل مجلد `android/` في مشروعك ثم ارفعها إلى GitHub:

1. `android/gradle/wrapper/gradle-wrapper.properties`
   تم تحديث `distributionUrl` إلى `gradle-9.5.0-bin.zip`.

2. `android/settings.gradle`
   تم تحديث إصدار `com.android.application` إلى `9.1.1` ليتوافق مع الحد الأدنى المطلوب في Flutter.
   *(ملاحظة: إذا كان مشروعك يستخدم `settings.gradle.kts` بدلاً من `settings.gradle`، غيّر رقم نسخة `com.android.application` في `settings.gradle.kts` إلى `"9.1.1"`).*
