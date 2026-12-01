# دهب فون — تطبيق المحل

تطبيق Flutter لمحل موبايلات بيبيع ويشتري آيفون وأندرويد قطاعي وجملة. نفس التطبيق بيشتغل على:
- **موبايل صاحب المحل** (أندرويد أو آيفون): بيتابع الأرقام وهو بره، وبيمسح الـ IMEI بالكاميرا، وبيبيع ويشتري.
- **كمبيوتر المحل** (ويندوز): نفس البيانات، وبيمسح بقارئ الباركود العادي.

البيانات على Firebase وبتتزامن بين كل الأجهزة على طول. ولو النت فصل التطبيق بيكمّل شغل، وبيرفع اللي اتسجل أول ما النت يرجع.

## اللي في المرحلة الأولى
| الشاشة | فيها إيه |
|---|---|
| الرئيسية | مبيعات النهارده، المكسب، التلفونات اللي اتباعت (آيفون وأندرويد)، اللي في المخزن، الأجهزة القاعدة أكتر من ٣٠ يوم، فلوس العملاء والخزن، وتقرير اليوم على الواتساب |
| المخزن | كل جهاز لوحده بالـ IMEI ومواصفاته، والإكسسوارات بالكمية، والتوريد والجرد |
| بيع | مسح بالكاميرا أو القارئ، قطاعي أو جملة، خصم، دفع كامل أو جزء أو آجل، وحجز بعربون، وإرسال الفاتورة للعميل على واتساب |
| شراء من عميل | البطارية للآيفون والرامات للأندرويد، وiCloud وFRP والجمارك، وبيانات البايع ورقمه القومي |
| العملاء والموردين | التجار والعملاء والموردين والورش، وكشف حساب لكل واحد، وتحصيل ودفع |
| الخزن | كاش وفودافون كاش وإنستاباي وفيزا والبنك، والمصروفات والتحويلات |
| الموظفين | بايع ومدير وصاحب المحل، وكل واحد برقم سري |

## التشغيل لأول مرة

### ١. جهّز المشروع
```bash
git clone https://github.com/ghonem100/dahab-phone.git
cd dahab-phone
flutter create . --platforms=android,ios,windows --org com.dahabphone --project-name dahab_phone
flutter pub get
```
الأمر `flutter create .` بيضيف فولدرات android وios وwindows، ومش بيلمس فولدر `lib`.

### ٢. اربطه بـ Firebase
1. ادخل [console.firebase.google.com](https://console.firebase.google.com) واعمل مشروع جديد باسم `dahab-phone`.
2. من **Build ← Authentication ← Sign-in method** فعّل **Email/Password**.
3. من **Build ← Firestore Database** دوس **Create database** واختار أقرب منطقة (مثلاً `europe-west`).
4. من تاب **Rules** حط محتوى الملف `firestore.rules` اللي في المشروع، ودوس **Publish**.
5. على جهازك شغّل:
```bash
dart pub global activate flutterfire_cli
flutterfire configure --project=dahab-phone --platforms=android,ios,windows
```
الأمر ده بيكتب `lib/firebase_options.dart` بالمفاتيح الحقيقية مكان الملف المؤقت.

### ٣. إعدادات أندرويد
في `android/app/build.gradle` (أو `build.gradle.kts`) خلّي:
```
minSdkVersion 23
```
لأن Firebase Auth محتاجها.

### ٤. إعدادات آيفون (لو هتبني على ماك)
في `ios/Runner/Info.plist` ضيف:
```xml
<key>NSCameraUsageDescription</key>
<string>عشان تمسح الـ IMEI والباركود</string>
```
وفي `ios/Podfile` خلّي `platform :ios, '13.0'`.

### ٥. شغّل
```bash
flutter run            # على الموبايل المتوصل
flutter run -d windows # على الكمبيوتر
```
أول مرة: اعمل **حساب المحل** (إيميل وباسورد)، وبعدين **حساب صاحب المحل** باسمه ورقم سري. ومن «المزيد ← الموظفين» ضيف الباقيين.

### ٦. نسخة للتسليم
```bash
flutter build apk --release        # الملف: build/app/outputs/flutter-apk/app-release.apk
flutter build windows --release    # الفولدر: build/windows/x64/runner/Release
```

## إزاي البيانات متقسمة (Firestore)
| Collection | فيها |
|---|---|
| `units` | جهاز لكل IMEI — `status`: stock / reserved / sold |
| `items` | إكسسوارات وقطع غيار بالكمية |
| `invoices` | `kind`: sale / purchase (من مورد) / buy (من عميل) |
| `parties` + `parties/{id}/ledger` | العملاء والتجار والموردين، و`balance` بيتحدث مع كل حركة، والكشف في `ledger` |
| `money` + `meta/accounts` | كل حركة فلوس، ورصيد كل خزنة |
| `days/{yyyy-MM-dd}` | إجماليات اليوم، والرئيسية بتقرا مستند واحد بس |
| `staff`, `meta/shop` | الموظفين وبيانات المحل |

كل عملية (بيع، شراء، تحصيل…) بتتكتب في **batch واحد**: المخزن والفاتورة ورصيد العميل والخزنة وإجمالي اليوم بيتسجلوا مع بعض أو مفيش حاجة منهم بتتسجل. والـ batch ده بيشتغل كمان والنت فاصل.

## المرحلة التانية (لسه)
- طباعة الإيصال والملصقات من الكمبيوتر (باكدج `printing`)
- إشعارات بتوصل الموبايل وهو مقفول: تقرير آخر اليوم والنواقص (Cloud Functions + FCM، محتاجة خطة Blaze في Firebase)
- مرتجع بيع ومرتجع لمورد
- البدل: جهاز العميل القديم يتخصم من الفاتورة
- تقارير الشهر وتصدير Excel
- نقل بيانات المخزن من النظام القديم
