# دليل مطابقة التصميم 1:1 (`YABA` Android `vc23` → `YABAH-iOS`)

هذا الملف يوثّق كافة القيم التصميمية الفعلية المستخرجة من كود Jetpack Compose الرسمي في مشروع **YABA** (`#03 Baghdad Green on Sand Beige` — `Color.kt`, `Theme.kt`, `YabaThemeTokens.kt`, `Type.kt`, `YabaDesignSystem.kt`) ومقابلها الحرفي في `YabaCore` وتطبيق `YabaPassenger` على iOS.

---

## 1. لوحة الألوان الرسمية (`#03 Baghdad Green on Sand Beige`)

| الاسم في أندرويد (`Color.kt` / `YabaThemeTokens.kt`) | القيمة السداسية (Hex) | المقابل في iOS (`DesignSystem.Colors` / `YabaColors`) | الاستخدام الفعلي |
| :--- | :--- | :--- | :--- |
| `YabaBaghdadGreen` | `#0F4D3F` | `YabaColors.baghdadGreen` / `palette.primary` | اللون الرئيسي للأزرار والفئة المختارة ودبوس الانطلاق |
| `YabaBaghdadGreenBright` / `Light` | `#166552` / `#1B6C59` | `YabaColors.baghdadGreenBright` / `baghdadGreenLight` | تدرج الهيدر والشعار وشاشة الصيانة |
| `YabaBaghdadGreenDeep` | `#072B23` | `YabaColors.baghdadGreenDeep` | نهاية تدرج بطاقة الفئة المختارة وهيدر القائمة الجانبية وبطاقة وصول الكابتن |
| `YabaHistoricGold` | `#B88A4B` | `YabaColors.historicGold` / `palette.tertiary` | نجوم التقييم، شارة "الأكثر طلباً"، دبوس الوجهة، وحدود الأمان |
| `YabaSandBeige` | `#E7D7B1` | `YabaColors.sandBeige` / `palette.secondary` | خلفية شاشة الدخول، كبسولة المحافظة، ومقبض الـ Bottom Sheet |
| `YabaSandBeigeLight` | `#F4EAD1` | `YabaColors.sandBeigeLight` | شريط مشاركة الرحلة مع العائلة والشارات الذهبية الفاتحة |
| `YabaSandBeigeSoft` | `#F3ECE0` | `YabaColors.sandBeigeSoft` / `palette.surfaceVariant` (Light) | خلفية الشارات الفرعية وبادج `+964 🇮🇶` |
| `YabaWarmIvoryBg` | `#FAF8F4` | `YabaColors.warmIvoryBg` / `palette.background` & `subtleBg` (Light) | الخلفية الفاتحة والحقول وبطاقات المسار والفئات غير المختارة |
| `YabaMintSoft` | `#E7F1EC` | `YabaColors.mintSoft` / `palette.accentBg` (Light) | خلفية شريط المسافة/الوقت/الكروة، بطاقة الدفع النقدي، وخانات الـ OTP الممتلئة |
| `YabaIraqiCharcoal` | `#13221D` | `YabaColors.iraqiCharcoal` / `palette.onSurface` (Light) | النصوص الرئيسية، زر "إنشاء حساب"، وحدود لوحة المركبة العراقية |
| `YabahPureWhite` | `#FFFFFF` | `YabaColors.pureWhite` / `palette.surface` (Light) | سطح الـ Bottom Sheet وبطاقة الدخول والأزرار العائمة |
| `YabahDeepNavySurface` / `NavyCard` | `#0A241E` / `#11352C` | `YabaColors.deepNavySurface` / `navyCard` (Dark) | أسطح الوضع الداكن |
| `YabahBorderLight` / `BorderDark` | `#E5DAC2` / `#1E5245` | `YabaColors.borderLight` / `borderDark` | الحدود الدقيقة والفواصل |
| `YabahDangerRed` / `DangerSurface` | `#DC2626` / `#FDECEC` | `YabaColors.dangerRed` / `dangerSurface` | الأخطاء، زر الإلغاء، وتسجيل الخروج |
| `YabahSuccessGreen` / `SuccessSurface` | `#158458` / `#E6F4ED` | `YabaColors.successGreen` / `successSurface` | حالة الطريق السالك وحالات التوثيق والنجاح |
| `YabahWarningAmber` / `WarningSurface` | `#C87A24` / `#FFFBEB` | `YabaColors.warningAmber` / `warningSurface` | تنبيهات الازدحام والتقييد المؤقت |

---

## 2. مقياس الخطوط (`Type.kt` → `YabaTypography.swift`)

تُسجّل الحزمة خطوط **IBM Plex Sans Arabic** و **Tajawal** المدمجة (`TajawalWeight = IBMPlexWeight` مطابقة لـ `val TajawalFamily = IbmPlexSansArabicFamily` في `Type.kt`) مع دعم الأرقام الجدولية (`yabaTabularNumerals()`).

| نمط Material 3 (`Type.kt`) | الحجم (`pt`) | الوزن | أرقام جدولية (`tnum`) | المقابل في `YabaTypography` |
| :--- | :---: | :--- | :---: | :--- |
| `displayLarge` | `32` | `Bold` | لا | `YabaTypography.displayLarge` |
| `headlineLarge` | `26` | `Bold` | لا | `YabaTypography.headlineLarge` |
| `headlineMedium` | `22` | `Bold` | لا | `YabaTypography.headlineMedium` / `ExtraBold` |
| `headlineSmall` | `20` | `Bold` | لا | `YabaTypography.headlineSmall` / `ExtraBold` |
| `titleLarge` | `19` | `Bold` | نعم | `YabaTypography.titleLarge` / `ExtraBold` |
| `titleMedium` | `16` | `SemiBold` / `Bold` | نعم | `YabaTypography.titleMedium` / `ExtraBold` |
| `titleSmall` | `14` | `Medium` / `SemiBold` / `Bold` | نعم | `YabaTypography.titleSmall` / `Bold` / `ExtraBold` |
| `bodyLarge` | `15` | `Regular` / `Medium` / `Bold` | لا | `YabaTypography.bodyLarge` / `Medium` / `Bold` |
| `bodyMedium` | `13` | `Regular` / `SemiBold` | لا | `YabaTypography.bodyMedium` / `Bold` |
| `bodySmall` | `12` | `Regular` / `SemiBold` | لا | `YabaTypography.bodySmall` / `Bold` |
| `labelLarge` | `14` | `SemiBold` / `Bold` | نعم | `YabaTypography.labelLarge` / `Bold` / `ExtraBold` |
| `labelMedium` | `12` | `Medium` / `SemiBold` / `Bold` | نعم | `YabaTypography.labelMedium` / `Bold` / `ExtraBold` |
| `labelSmall` | `11` | `Medium` / `SemiBold` / `Bold` | نعم | `YabaTypography.labelSmall` / `Bold` / `ExtraBold` |

---

## 3. الأبعاد والزوايا والاتجاه (`YabaMetrics.swift`)

- **الاتجاه:** واجهة `RTL` عربية/كردية كاملة (`LayoutDirection.rightToLeft`) مع تثبيت اتجاه حقول الأرقام، خانات الـ `OTP`، واللوحات العراقية على `LTR` (`LayoutDirection.leftToRight`).
- **الأزرار العلوية العائمة على الخريطة:** `44 × 44` متناظرة (`floatingMenuButton` و `floatingBackButton`).
- **مقبض الـ Bottom Sheet:** `42 × 4` بلون `SandBeige` (`#E7D7B1`) وزوايا علوية `28pt`.
- **زر "إلى أين؟" الرئيسي:** ارتفاع `58pt` وزاوية `18pt`؛ الأزرار الرئيسية للخطوات `54pt` وزاوية `16pt`؛ أزرار "مراسلة / اتصال" `50pt` وزاوية `14pt`.
- **خانات الـ OTP:** 6 خانات بارتفاع `54pt` وزاوية `14pt` ومسافة `8pt` بإظهار الأرقام الحقيقية وسط الخانة (`LTR` بدون إخفاء أو نقاط سرية).
