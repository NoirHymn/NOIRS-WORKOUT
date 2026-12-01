#!/usr/bin/env bash
# بيبني workout-plan.apk. بيشتغل على GitHub Actions، وكل الملفات بالمجلد الرئيسي.
set -euo pipefail

# رتّب الملفات بالشكل اللي بيحتاجه Flutter
mkdir -p lib assets
cp main.dart lib/main.dart
cp index.html icon.png icon_bg.png icon_fg.png assets/
cp pubspec.yaml /tmp/pubspec.yaml

# ولّد مشروع أندرويد (ما بيتخزّن بالـ repo)
flutter create --platforms=android --org com.noir --project-name workout_schedule .

# رجّع ملفاتنا إذا Flutter بدّلها
cp main.dart lib/main.dart
cp /tmp/pubspec.yaml pubspec.yaml

# اسم التطبيق تحت الأيقونة
sed -i "s/android:label=\"[^\"]*\"/android:label=\"Noir's Fitness\"/" android/app/src/main/AndroidManifest.xml

# file_picker بدها compileSdk أعلى من قالب Flutter (بتفشل checkReleaseAarMetadata)
for f in android/app/build.gradle android/app/build.gradle.kts; do
  if [ -f "$f" ]; then
    sed -i -E 's/^([[:space:]]*)compileSdk(Version)?[[:space:]]*=?[[:space:]]*.*/\1compileSdk = 36/' "$f"
    grep -n "compileSdk" "$f" || true
  fi
done
echo "android.suppressUnsupportedCompileSdk=36" >> android/gradle.properties

# عطّل مهام lint بكل المشروع والمكتبات (بتكرّش داخلياً مع webview_flutter_android)
mkdir -p ~/.gradle/init.d
cat > ~/.gradle/init.d/no-lint.gradle << 'GRADLE'
allprojects {
    tasks.configureEach { t ->
        if (t.name.startsWith('lintVital') || t.name.startsWith('lintAnalyze') || t.name.startsWith('lintReport')) {
            t.enabled = false
        }
    }
}
GRADLE

# فرض compileSdk على كل المكتبات (file_picker نفسها كانت أقدم من اللي بتحتاجه)
cat > ~/.gradle/init.d/compile-sdk.gradle << 'GRADLE'
allprojects {
    afterEvaluate { p ->
        def a = p.extensions.findByName('android')
        if (a != null) { a.compileSdkVersion(36) }
    }
}
GRADLE

flutter pub get
dart run flutter_launcher_icons
if ! flutter build apk --release 2>&1 | tee /tmp/build.log; then
  echo "=== سبب الفشل ==="
  grep -nE "What went wrong|requires|Dependency|compileSdk|minSdk|AAR|Execution failed" -A4 /tmp/build.log | head -80
  exit 1
fi

cp build/app/outputs/flutter-apk/app-release.apk workout-plan.apk
echo "تم: workout-plan.apk"
