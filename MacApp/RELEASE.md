# نشر تطبيق الماك

التوقيع والرفع يقوم بهما صاحب الحساب. السكربت يستخدم الشهادات الموجودة في سلسلة المفاتيح فقط، ولا يغيّر شيئًا فيها.

نسخة الماك تُضاف إلى **نفس سجل التطبيق** في App Store Connect («مترجم الألعاب»)، بنفس معرّف الحزمة `com.gametranslator`. هكذا يشتري المستخدم مرة واحدة، فيحصل على نسخة الآيفون والماك (Universal Purchase).

## الطريق 1: Mac App Store و TestFlight للماك

### 1. الشهادات (مرة واحدة)
في Xcode: **Settings ← Accounts**، ثم اختر الفريق، ثم **Manage Certificates**، ثم **+**، وأضف:
- **Apple Distribution**
- **Mac Installer Distribution**

### 2. ملف التعريف (Provisioning Profile)
1. افتح developer.apple.com، ثم **Certificates, Identifiers & Profiles** ← **Profiles** ← **+**.
2. اختر **Mac App Store Connect**.
3. اختر App ID `com.gametranslator`، ثم شهادة Apple Distribution.
4. نزّل الملف، مثلًا إلى `~/Downloads/GameTranslatorMac.provisionprofile`.

### 3. إضافة الماك إلى سجل التطبيق
في App Store Connect: افتح التطبيق، ثم **+** بجانب iOS App، ثم **macOS App**.

### 4. البناء والرفع
```bash
MAC_PROFILE=~/Downloads/GameTranslatorMac.provisionprofile BUILD_NUMBER=1 MacApp/build-app.sh appstore
```
- ينتج `MacApp/build/appstore/GameTranslatorMac-1.0-1.pkg`.
- ارفعه بتطبيق **Transporter** من Mac App Store: اسحب الملف إليه، ثم اضغط Deliver.
- ارفع `BUILD_NUMBER` مع كل رفع جديد.

### 5. صفحة المتجر للماك
- **لقطات شاشة للماك:** 2880×1800 أو 1440×900، من 1 إلى 10 لقطات.
- **ملاحظات المراجعة:** انسخها من `Docs/APP_REVIEW_NOTES.md`، قسم «Mac app».
- **App Privacy:** الإجابات نفسها التي في الآيفون. البيانات الوحيدة: «Other User Content» ومعرّف الجهاز، وكلاهما اختياري وغير مرتبط بالهوية، فقط عند تفعيل الترجمة المحسّنة.
- **الوصف:** لا تذكر أسماء الألعاب أو شعاراتها. اكتب «يعمل مع تطبيق Remote Play على الماك».

## الطريق 2: تنزيل مباشر من الموقع (subgg.app)

يحتاج شهادة **Developer ID Application**. لا ينشئها إلا صاحب الحساب (Account Holder) من developer.apple.com.

مرة واحدة: احفظ بيانات التوثيق (Notarization). استخدم «كلمة مرور خاصة بالتطبيق» من account.apple.com:
```bash
xcrun notarytool store-credentials subgg-notary --apple-id <بريدك> --team-id ZN3Z5KRWM7
```

ثم:
```bash
MacApp/build-app.sh direct
```
ينتج `MacApp/build/direct/GameTranslatorMac-1.0.dmg`، موقّعًا وموثّقًا من Apple، جاهزًا لرفعه إلى الموقع.

## قبل كل إصدار
```bash
cd MacApp && swift test
```
وجرّب البناء المحلي (`MacApp/build-app.sh`) مع لعبة حقيقية.
