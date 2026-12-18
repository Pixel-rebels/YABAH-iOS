# YABAH-iOS — منصة تاكسي يابة لنظام iOS

مشروع iOS ثنائي التطبيقات مبني بلغة **Swift 5.10+** و**SwiftUI** (يدعم **iOS 16+**، الاتجاه من اليمين لليسار **RTL**، والثيم الفاتح والداكن) مع حزمة محلية مشتركة `YabaCore`، ويتصل مباشرة بخادم التطوير `https://api-dev.yaba.taxi`.

## هيكل المشروع
- **`Packages/YabaCore`**: الحزمة المشتركة لجميع المكونات الأساسية:
  - `DesignSystem`: ألوان يابة (`YabaColors`)، خط `Tajawal` (`YabaTypography`)، ثيم الـ RTL (`YabaTheme`)، ومكونات الواجهة (`YabaPrimaryButton`, `YabaTextField`).
  - `Networking`: إعدادات الخادم (`YabaConfig`)، عميل الشبكة (`ApiClient`)، تجديد التوكن التلقائي (`AuthInterceptor`)، ومعالجة الأخطاء الموحدة (`ApiError`).
  - `Realtime`: عميل `PhoenixWebSocketClient` لبروتوكول Supabase Realtime v1.0.0.
  - `Storage`: حفظ الجلسة بأمان عبر `KeychainManager`.
  - `Models` & `Maps`: نماذج الجلسة والرحلة والمواقع + حسابات المسافات والتحقق من الأرقام العراقية (`GeoMath`).
- **`Apps/YabaPassenger`** (`yaba.taxi`): تطبيق الراكب.
- **`Apps/YabaCaptain`** (`taxi.yaba.captain`): تطبيق الكابتن.

## خطوات التشغيل الأولى على macOS / Xcode
1. انسخ ملفات خط **Tajawal** (`tajawal_regular.ttf`, `tajawal_medium.ttf`, `tajawal_bold.ttf`, `tajawal_extrabold.ttf`) من مشروع أندرويد (`app/src/main/res/font/`) إلى:
   `Packages/YabaCore/Sources/YabaCore/Resources/Fonts/`
2. افتح مجلد `YABAH-iOS` في Xcode على macOS (أو استخدم `xcodegen generate` مع `project.yml`):
   - أنشئ Workspace أو المشروعين (`YabaPassenger` و`YabaCaptain`) وأضف الحزمة المحلية `Packages/YabaCore` (`File > Add Package Dependencies... > Add Local...`).
   - اربط ملف `Info.plist` لكل تطبيق واضبط `PRODUCT_BUNDLE_IDENTIFIER` إلى `yaba.taxi` (للراكب) و`taxi.yaba.captain` (للكابتن).
   - حمّل `GoogleService-Info.plist` من Firebase Console لمشروع `yaba-taxi` (`BUNDLE_ID = yaba.taxi`) وضعه في `Apps/YabaPassenger/Resources/GoogleService-Info.plist`، ومثله لتطبيق الكابتن، ثم أضف مكتبة **GoogleMaps** عبر Swift Package Manager عند تفعيل الخريطة الفعلية.
3. للتحقق من تجميع `YabaCore` سحابياً من Windows، ارفع المجلد إلى GitHub ليتم تشغيل Workflows في `.github/workflows/`.
