#!/usr/bin/env bash
# بيبني workout-plan.apk. بيشتغل على GitHub Actions، وكل الملفات بالمجلد الرئيسي.
set -euo pipefail

# نفس مفتاح التوقيع بكل بناء، عشان كل تحديث يتثبت فوق القديم بدون ما تمسح التطبيق
mkdir -p ~/.android
cp debug.keystore ~/.android/debug.keystore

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
sed -i 's/android:label="[^"]*"/android:label="جدول تمارين نوار"/' android/app/src/main/AndroidManifest.xml

flutter pub get
dart run flutter_launcher_icons
flutter build apk --release

cp build/app/outputs/flutter-apk/app-release.apk workout-plan.apk
echo "تم: workout-plan.apk"
