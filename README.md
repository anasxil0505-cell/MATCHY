# MATCHY ⚽
منصة عربية لجمع لاعبي كرة القدم وإنشاء مباريات محلية. الواجهة مبنية كـ PWA-friendly web app ويمكن تغليفها لاحقاً كتطبيق Android/iOS باستخدام Capacitor.

## الميزات
- حسابات بالبريد الإلكتروني وكلمة المرور عبر Supabase Auth.
- إنشاء مباراة بالمدينة والملعب والتاريخ والوقت والسعة والمستوى.
- عرض المباريات القادمة والبحث حسب المدينة.
- الانضمام أو إلغاء الانضمام مع عدد اللاعبين.
- واجهة عربية RTL متجاوبة مع الهاتف.

## تشغيل الموقع محلياً / GitHub Pages
افتح `index.html`. يلزم اتصال بالإنترنت لتحميل مكتبة Supabase.

## إعداد قاعدة البيانات (ضروري للتشغيل متعدد المستخدمين)
1. أنشئ مشروعاً مجانياً في https://supabase.com/
2. من Project Settings → API انسخ Project URL و anon/public key.
3. في `index.html` استبدل:
   - `YOUR_SUPABASE_URL`
   - `YOUR_SUPABASE_ANON_KEY`
   بالقيم الخاصة بمشروعك. مفتاح anon مصمم للاستخدام في المتصفح مع RLS؛ لا تضع service_role key أبداً.
4. افتح SQL Editor في Supabase وشغّل محتوى `supabase/schema.sql`.
5. في Authentication → URL Configuration أضف رابط GitHub Pages ضمن Site URL و Redirect URLs.
6. فعّل تأكيد البريد الإلكتروني (موصى به).

## النشر
المستودع يحتوي GitHub Actions لنشر الموقع إلى GitHub Pages. من Settings → Pages اختر GitHub Actions كمصدر. بعد نجاح workflow سيكون الرابط:
https://anasxil0505-cell.github.io/MATCHY/

## APK و IPA لاحقاً
هذه المرحلة موقع ويب. لتحويله إلى APK و IPA لاحقاً نضيف Capacitor، ثم نبني Android عبر GitHub Actions، أما iOS فيحتاج macOS runner وتوقيع Apple مناسب. تسجيل الدخول وقاعدة البيانات سيظلان مشتركين مع الموقع.

## ملاحظات الأمان
- سياسات RLS تمنع المستخدم من إنشاء أو تعديل عضويات باسم مستخدم آخر.
- لا تشارك كلمات المرور أو مفاتيح الخدمة.
- لا تنشر أرقام هواتف اللاعبين أو مواقعهم الدقيقة للعامة.


## Deployment note

GitHub Pages deployment is triggered by each push to `main`. If a previous deployment attempt is retried, start a fresh workflow run from a new commit so each run contains exactly one `github-pages` artifact.


## ملاعب Google Maps والتدريب والتقييمات
- من شاشة المباريات اختر المدينة ثم اضغط **اكتشف ملاعب هذه المدينة القريبة منك**.
- يتطلب البحث عن الملاعب وصورها إعداد Google Maps Platform: فعّل **Maps JavaScript API** و **Places API (New)**، فعّل الفوترة، وأنشئ مفتاحاً مقيّداً بنطاق الموقع `https://anasxil0505-cell.github.io/*` وبواجهات Google المطلوبة فقط.
- ضع المفتاح في المتغير `GOOGLE_MAPS_API_KEY` داخل `index.html`. هذا مفتاح متصفح عام؛ لا تستخدم مفتاحاً سرياً أو service account، وقيّده بنطاق الموقع وواجهات API لتقليل إساءة الاستخدام.
- المسافة المعروضة هي المسافة الجغرافية المباشرة التقريبية بالكيلومترات، وليست مسافة الطريق بالسيارة.
- عند إنشاء المباراة يمكن للمنظّم جعل التدريب إلزامياً، ويكون موعده قبل بداية المباراة بساعة.
- بعد انتهاء المباراة، يمكن للمشاركين تقييم بعضهم من 1 إلى 5 نجوم. يُعرض متوسط التقييم في ملف اللاعب وقائمة اللاعبين.
- شغّل ملفات الترحيل الجديدة في مجلد `supabase/migrations` عند إعداد قاعدة بيانات جديدة. في المشروع المتصل حالياً تم تطبيق تغييرات قاعدة البيانات بالفعل.
