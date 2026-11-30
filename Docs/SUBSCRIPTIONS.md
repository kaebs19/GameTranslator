# الاشتراكات (أسبوعي وشهري)

## كيف تعمل في التطبيق
- **مجانًا:** 30 دقيقة من **الترجمة المباشرة** كل يوم، أي الكاميرا وألعاب الجوال، وتتجدد عند منتصف الليل بتوقيت الجهاز.
- **تبويب «فوري»** (صورة واحدة للشاشة بالكاميرا، أو صورة، أو آخر لقطة شاشة): مجاني دائمًا وبلا حد.
- **عند انتهاء الدقائق:** تتوقف الكاميرا، أو تتوقف قراءة ألعاب الجوال مؤقتًا، وتظهر شاشة الاشتراك.
- **المشترك:** لا يُحسب له وقت.
- **الكود:**
  - العدّاد: `Shared/Subscription/DailyUsage.swift` و`GameTranslator/Core/Subscription/TranslationAllowance.swift`، ومحفوظ في App Group.
  - المتجر: `SubscriptionStore.swift` (StoreKit 2).
  - الشاشة: `Features/Subscription`.
- **ملاحظة:** العدّاد محفوظ على الجهاز. حذف التطبيق وإعادة تثبيته يعيد الدقائق، وهذا مقبول في الإصدار الأول.

## ما تجهّزه في App Store Connect (مرة واحدة)
1. **Business ← Agreements:** وقّع **Paid Apps Agreement**، وأكمل بيانات البنك والضرائب. بدونها لا تعمل الاشتراكات.
2. افتح التطبيق، ثم **Monetization ← Subscriptions**، ثم أنشئ مجموعة اسمها `Game Translator Pro`.
3. داخل المجموعة أنشئ اشتراكين بهذين المعرّفين **حرفيًا** (التطبيق يبحث عنهما):

   | Product ID | المدة | الاسم المعروض (عربي / إنجليزي) |
   |---|---|---|
   | `com.gametranslator.pro.weekly` | 1 Week | أسبوعي / Weekly |
   | `com.gametranslator.pro.monthly` | 1 Month | شهري / Monthly |

4. **لكل اشتراك:**
   - السعر.
   - الوصف: «ترجمة مباشرة بلا حد» / «Unlimited live translation».
   - **Review Screenshot:** لقطة لشاشة الاشتراك من التطبيق.
5. في صفحة نسخة التطبيق، قسم **In-App Purchases and Subscriptions**: أضف الاشتراكين، حتى يُراجعا مع هذه النسخة.
6. **في وصف التطبيق:** أضف سطرًا فيه رابط شروط الاستخدام:
   `Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`
   رابط سياسة الخصوصية موجود أصلًا.

## التجربة قبل النشر
- **على جهازك من Xcode:**
  1. أنشئ ملف إعدادات StoreKit: **File ← New ← File ← StoreKit Configuration File**، وفعّل **Sync this file with an app in App Store Connect**. يأخذ المنتجات بعد إنشائها في الخطوة السابقة.
  2. فعّله من **Edit Scheme ← Run ← Options ← StoreKit Configuration**.
- **في TestFlight:** الشراء حقيقي الشكل لكنه مجاني (Sandbox)، والاشتراك الأسبوعي يتجدد كل بضع دقائق.
