# خطوط تطبيق يابة (Tajawal Fonts)

للحفاظ على الهوية البصرية المطابقة لتطبيق أندرويد، انسخ ملفات الخطوط الأربعة التالية من مشروع أندرويد إلى هذا المجلد (`Packages/YabaCore/Sources/YabaCore/Resources/Fonts/`):

المصدر في أندرويد:
`app/src/main/res/font/`

الملفات المطلوبة:
- `tajawal_regular.ttf`
- `tajawal_medium.ttf`
- `tajawal_bold.ttf`
- `tajawal_extrabold.ttf`

يتم تحميل هذه الملفات تلقائياً عبر `YabaTypography.registerBundledFontsIfNeeded()` من `Bundle.module` دون الحاجة لتعديل `Info.plist` يدوياً.
