# نشر تطبيق التلفزيون على Google Play

التطبيق: `TVApps/android`. المعرّف `app.subgg.tv`، والنسخة `2.0` (versionCode 3).

## نموذج «Create app» في Play Console
| الحقل | القيمة |
|---|---|
| App name | `Game Translator TV` (وأضف الاسم العربي `مترجم الألعاب TV` لاحقًا في ترجمات الصفحة) |
| Package name | `app.subgg.tv` (**حرفيًا**: هو `applicationId` في التطبيق ولا يتغير بعد الإنشاء). الاسم `com.gametranslator.tv` مستخدم على أندرويد بمفتاح شخص آخر، فلا يمكن تسجيله. |
| Default language | English (United States) أو Arabic، كما تفضّل |
| App or game | App |
| Free or paid | Free |

ثم أكّد الإقرارات (Developer Program Policies وUS export laws) واضغط **Create app**.

## مفتاح الرفع والبناء
1. أنشئ المفتاح مرة واحدة على جهازك، واحفظ الملف وكلمة المرور في مكان آمن:
   ```bash
   keytool -genkeypair -v -keystore ~/gametranslator-tv-upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
   ```
2. أنشئ الملف `TVApps/android/keystore.properties` (لا يُرفع إلى git):
   ```
   storeFile=/Users/<you>/gametranslator-tv-upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```
3. ابنِ الحزمة:
   ```bash
   cd TVApps/android && gradle bundleRelease
   ```
   الملف: `app/build/outputs/bundle/release/app-release.aab`، وارفعه في **Testing ← Internal testing ← Create release**.
4. بعد نشر الاختبار الداخلي: في الآيفون غيّر `TVAppInstall.isOnGooglePlay` إلى `true`، فيظهر زر «ثبّت على التلفزيون من Google Play» أولًا، ويبقى التنزيل المباشر تحت «طرق أخرى».

**تنبيه:** ملف `subgg.app/tv.apk` الحالي موقّع بمفتاح تجريبي (debug). من ثبّته منه سيحتاج إلى حذفه قبل تثبيت نسخة Google Play، لأن التوقيعين مختلفان. ارفع إلى الموقع لاحقًا نسخة موقّعة بمفتاح الرفع نفسه.

## ما تجهّزه (مرة واحدة)
1. **حساب Google Play Console للمطوّرين:** رسوم لمرة واحدة، 25 دولارًا. الحسابات الشخصية الجديدة تطلب اختبارًا مغلقًا مع 12 شخصًا لمدة 14 يومًا قبل النشر للجميع.
2. **مفتاح التوقيع:** فعّل **Play App Signing**، وأنشئ مفتاح رفع (upload key) واحفظه في مكان آمن. لا تضعه في المستودع.
3. **البناء للرفع:** يحتاج `signingConfig` للإصدار، ثم:
   ```bash
   cd TVApps/android && gradle bundleRelease
   ```
   الملف الناتج: `app/build/outputs/bundle/release/app-release.aab`.

## نقاط تراجعها Google قبل القبول
- **الظهور فوق التطبيقات (`SYSTEM_ALERT_WINDOW`):** هي أساس التطبيق، فاشرحها في الوصف وفي ملاحظات المراجعة. بعض أجهزة Google TV تخفي هذا الإعداد، فالتطبيق يعرض للمستخدم طريقة السماح به.
- **خدمة تعمل في المقدمة (`FOREGROUND_SERVICE_SPECIAL_USE`):** تطلب Google نموذج تصريح. نص مقترح:
  > Shows translated game subtitles received from the user's own phone over the local network, on top of the TV input the user is watching. Runs only while the user keeps the app connected.
- **إذن الإنترنت (`INTERNET`):** يُستخدم للشبكة المحلية فقط، أي اتصال TCP من جوال المستخدم. لا اتصال بأي خادم.
- **Data safety:** لا يجمع التطبيق أي بيانات ولا يشاركها. النص يصل من الجوال ويُعرض ثم يُنسى، ومفتاح الربط محفوظ على التلفزيون.
- **Android TV:** صورة banner موجودة (`@drawable/banner`). ارفع لقطات شاشة تلفزيون بمقاس 1920×1080.
- **سياسة الخصوصية:** https://subgg.app/privacy/

## نصوص الصفحة

### الاسم (30 حرفًا)
- AR: `مترجم الألعاب TV`
- EN: `Game Translator TV`

### الوصف القصير (80 حرفًا)
- AR: `اعرض ترجمة الألعاب العربية فوق شاشة التلفزيون، يرسلها جوالك مباشرة.`
- EN: `Show your phone's Arabic game translation right on your TV screen.`

### الوصف الكامل (AR)
تطبيق مرافق لتطبيق «مترجم الألعاب» على الآيفون.

يقرأ جوالك ترجمة اللعبة الإنجليزية ويترجمها إلى العربية، ثم يرسلها إلى هذا التطبيق، فيعرضها سطرًا واضحًا فوق الصورة على التلفزيون.

• بلا إنترنت: الجوال والتلفزيون يتصلان مباشرة داخل شبكة بيتك.
• نص فقط: لا تُرسل صور ولا فيديو، ولا يُحفظ شيء.
• ربط آمن: امسح رمز QR أو اكتب 6 أرقام مرة واحدة.
• تحكم في مكان السطر وحجمه بجهاز التحكم.

يحتاج تطبيق «مترجم الألعاب» على الآيفون. يعمل على Google TV وAndroid TV التي تسمح بالظهور فوق التطبيقات.

### Full description (EN)
Companion app for Game Translator on iPhone.

Your phone reads the game's English text, translates it into Arabic and sends it here, where it is shown as a clear line over the picture on your TV.

• No internet: phone and TV talk directly inside your home network.
• Text only: no images or video are sent, nothing is stored.
• Secure pairing: scan a QR code or type 6 digits once.
• Move and resize the line with the remote.

Requires Game Translator on iPhone. Works on Google TV and Android TV devices that allow drawing over other apps.

### الفئة
Tools.

**لا تضع** أسماء ألعاب أو شعارات أو كلمة PlayStation في الاسم أو الأيقونة أو الصور.
