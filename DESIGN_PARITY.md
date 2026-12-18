# دليل مطابقة التصميم 1:1 (`YABAH-DEV` Android → `YABAH-iOS`)

هذا الملف يوثّق كافة القيم التصميمية الفعلية المستخرجة من كود Jetpack Compose في مشروع **YABAH-DEV** ومقابلها الدقيق في مكتبة **YabaCore** وتطبيق **YabaPassenger** على iOS.

---

## 1. لوحة الألوان (Color Tokens — Light & Dark)

المصدر في أندرويد: `Color.kt`، `Theme.kt`، `YabaThemeTokens.kt`، `PlanningSheet.kt` (`PassengerSheetPalette`).

| الاسم في أندرويد (`YABAH-DEV`) | القيمة السداسية (Hex) | المقابل في iOS (`YabaColors` / `YabaSemanticPalette`) | الاستخدام الفعلي |
| :--- | :--- | :--- | :--- |
| `YabaTurquoise` / `YabahJadeTeal` | `#1AB3D9` | `YabaColors.turquoise` / `palette.primary` | اللون الرئيسي للأزرار والتحديد والـ Pickup Dot |
| `YabaTurquoiseBright` | `#29C5F6` | `YabaColors.turquoiseBright` | التدرج اللوني لبطاقة الفئة المختارة وهيدر القائمة |
| `YabaTurquoiseDeep` / `YabahJadeTealDark` | `#0096C7` | `YabaColors.turquoiseDeep` / `palette.secondary` | الحدود النشطة، نصوص الأيقونات، ونهاية التدرج |
| `YabaTurquoiseDarker` | `#0077B6` | `YabaColors.turquoiseDarker` | حالة الضغط والتباين العالي |
| `YabaTurquoiseLight` | `#5CE1FF` | `YabaColors.turquoiseLight` | `secondary` في الثيم الداكن وحلقات النبض |
| `YabaTurquoiseSoft` | `#E6F7FC` | `YabaColors.turquoiseSoft` / `palette.primaryContainer` (Light) | خلفيات الـ Badges والتنبيهات اللطيفة ورمز الدولة |
| `YabaDarkCharcoal` | `#2D3142` | `YabaColors.darkCharcoal` | زر "إنشاء حساب" / "بدء الرحلة" ومربع الوجهة |
| `YabaSurfaceOffWhite` / `MapCanvas` | `#F4F6F9` | `YabaColors.surfaceOffWhite` / `palette.background` (Light) | خلفية الشاشة الفاتحة وسطح الخريطة |
| `YabaSlateSubtle` / `InputSoft` | `#F8FAFC` | `YabaColors.slateSubtle` / `palette.surfaceVariant` (Light) | خلفية حقول الإدخال والبطاقات الفرعية |
| `YabaSlateDark` / `YabahMidnightNavy` | `#1E293B` | `YabaColors.slateDark` / `palette.onSurface` (Light) | لون النصوص الرئيسية في الوضع الفاتح |
| `YabahPureWhite` / `CardWhite` | `#FFFFFF` | `YabaColors.pureWhite` / `palette.surface` (Light) | خلفية البطاقات والـ Bottom Sheet |
| `YabahDeepNavySurface` | `#0F172A` | `YabaColors.deepNavySurface` / `palette.background` & `surface` (Dark) | خلفية الشاشات والـ Sheet في الوضع الداكن |
| `YabahNavyCard` | `#1E293B` | `YabaColors.navyCard` / `palette.surfaceVariant` (Dark) | خلفية البطاقات وحقول الإدخال في الوضع الداكن |
| `YabahMutedSlate` | `#94A3B8` | `YabaColors.mutedSlate` / `palette.onSurfaceVariant` | النصوص الثانوية والرموز غير النشطة |
| `YabahBorderLight` | `#E2E8F0` | `YabaColors.borderLight` / `palette.outline` (Light) | حدود البطاقات والحقول الفاتحة والـ Dividers |
| `YabahBorderDark` | `#334155` | `YabaColors.borderDark` / `palette.outline` (Dark) | حدود البطاقات والحقول الداكنة |
| `YabahSoftGold` / `GoldStar` | `#FBBF24` | `YabaColors.softGold` / `palette.tertiary` | نجوم التقييم وحدود شارة تقييم الكابتن |
| `YabahSoftGoldDark` | `#D97706` | `YabaColors.softGoldDark` | نصوص ذهبية داكنة |
| `YabahSoftGoldSurface` | `#FEF3C7` | `YabaColors.softGoldSurface` | خلفية بطاقات التحقق الذهبية |
| `YabahDangerRed` | `#EF4444` | `YabaColors.dangerRed` / `palette.error` | الأخطاء، زر الإلغاء، وتسجيل الخروج |
| `YabahDangerSurface` | `#FEE2E2` | `YabaColors.dangerSurface` | خلفية بطاقة الخطأ (`YabahErrorCard`) |
| `YabahSuccessGreen` | `#10B981` | `YabaColors.successGreen` / `palette.success` | الخصومات وحالة الاتصال الأخضر |
| `YabahSuccessSurface` | `#D1FAE5` | `YabaColors.successSurface` | خلفية حالات النجاح |
| `YabahWarningAmber` | `#F59E0B` | `YabaColors.warningAmber` / `palette.warning` | تنبيهات الصيانة والتحذيرات |
| `YabaParkTint` / `YabaTigrisRiver` | `#EBF5F0` / `#DCEEF8` | `YabaColors.parkTint` / `YabaColors.tigrisRiver` | ألوان الحدائق ونهر دجلة على الخريطة |
| `PassengerSheetPalette` Dark Accent | `#144236` / `#3B2809` / `#E7B85B` / `#FDE68A` | `YabaSemanticPalette.dark` (`accentBg`, `warnBg`, `warnBorder`, `warnFg`) | ألوان التمييز والتحذير في الوضع الداكن |
| `PassengerSheetPalette` Light Warn | `#FFFBEB` / `#92400E` | `YabaSemanticPalette.light` (`warnBg`, `warnFg`) | خلفية ونص تنبيهات الشيت الفاتحة |

---

## 2. مقياس الخطوط (`Tajawal` — `Type.kt` → `YabaTypography.swift`)

جميع الأنماط تستخدم خط **Tajawal** (`tajawal_regular.ttf` = 400، `tajawal_medium.ttf` = 500، `tajawal_bold.ttf` = 600/700، `tajawal_extrabold.ttf` = 800).

| نمط Material 3 (`Type.kt`) | الحجم (`sp` → `pt`) | ارتفاع السطر (`lineHeight`) | الوزن (`FontWeight`) | أرقام جدولية (`tnum`) | المقابل في `YabaTypography` |
| :--- | :---: | :---: | :--- | :---: | :--- |
| `displayLarge` | `32` | `40` | `ExtraBold` (800) | لا | `YabaTypography.displayLarge` |
| `headlineLarge` | `26` | `34` | `ExtraBold` (800) | لا | `YabaTypography.headlineLarge` |
| `headlineMedium` | `22` | `30` | `Bold` (700) | لا | `YabaTypography.headlineMedium` |
| `headlineSmall` | `20` | `28` | `Bold` (700) | لا | `YabaTypography.headlineSmall` |
| `titleLarge` | `19` | `26` | `Bold` (700) | نعم | `YabaTypography.titleLarge` |
| `titleMedium` | `16` | `23` | `Bold` (700) | نعم | `YabaTypography.titleMedium` |
| `titleSmall` | `14` | `20` | `Bold` (700) | نعم | `YabaTypography.titleSmall` |
| `bodyLarge` | `15` | `22` | `Normal` (400) | لا | `YabaTypography.bodyLarge` |
| `bodyMedium` | `13` | `19` | `Normal` (400) | لا | `YabaTypography.bodyMedium` |
| `bodySmall` | `12` | `17` | `Normal` (400) | لا | `YabaTypography.bodySmall` |
| `labelLarge` | `14` | `20` | `Bold` (700) | نعم | `YabaTypography.labelLarge` |
| `labelMedium` | `12` | `16` | `Medium` (500) | نعم | `YabaTypography.labelMedium` |
| `labelSmall` | `11` | `15` | `Medium` (500) | نعم | `YabaTypography.labelSmall` |

---

## 3. المسافات والزوايا والارتفاعات (`YabaDesignSystem.kt`, `YabaThemeTokens.kt`, `AuthFlowScreens.kt`)

| العنصر | القيمة في Compose (`dp`) | المقابل في `YabaMetrics` |
| :--- | :---: | :--- |
| المسافات القياسية (`YabaSpacing`) | `xs=4`, `sm=8`, `md=12`, `lg=16`, `xl=20`, `xxl=24` | `YabaMetrics.Spacing.*` |
| حشو صفحة الدخول (`AuthFlowScreens`) | أفقي `22`, عمودي `20`, عرض أقصى `520` | `YabaMetrics.Auth.horizontalPadding` |
| زوايا الشارات (`YabaRadius.badge`) | `10` (و`8` لرمز الدولة ولوحة السيارة، `6` لشارة الأكثر طلباً) | `YabaMetrics.Radius.badge` / `microBadge` |
| زوايا الحقول الصغيرة وأزرار الشيت | `14` | `YabaMetrics.Radius.input` |
| زوايا الأزرار الرئيسية والبطاقات الصغيرة (`YabaRadius.button` / `tile`) | `16` | `YabaMetrics.Radius.button` / `tile` |
| زوايا البطاقات (`YabaRadius.card`) | `20` (و`24` لبطاقة الدخول) | `YabaMetrics.Radius.card` / `authCard` |
| زوايا الـ Bottom Sheet العلوية | `24` (`DraggableThreeStateSheet`) / `28` (`YabaJourneyScreen`) | `YabaMetrics.Radius.sheet` / `journeySheet` |
| زوايا حبة البحث (`Stadium Pill`) | `28` (`PlanningSheetHeader`) | `YabaMetrics.Radius.pill` |
| ارتفاع الزر الرئيسي (`YabaTurquoiseButton`) | `54` | `YabaMetrics.Height.primaryButton` |
| ارتفاع الزر الثانوي (`Auth` / `Step`) | `52` / `50` / `48` | `YabaMetrics.Height.secondaryButton` / `compactButton` |
| ارتفاع شريط البحث العائم (`where_to_search_bar`) | `56` (حد أدنى) | `YabaMetrics.Height.searchPill` |
| مربعات رمز التحقق `OTP` (`otp_box_0..3`) | `60 × 60`, زاوية `16`, حد `2` عند الامتلاء و`1` عند الفراغ | `YabaMetrics.Size.otpBox` |
| مقبض الـ Bottom Sheet (`YabaSheetHandle`) | `40 × 4` (أو `36 × 4`) | `YabaMetrics.Size.sheetHandleWidth` / `Height` |
| عرض القائمة الجانبية (`Drawer`) | `292` (`YabaRedesignDrawerContent`) / `308` (`YabaNavigationDrawer`) | `YabaMetrics.Size.drawerWidth` |
| أزرار الخريطة العلوية العائمة | القائمة `48 × 48`، الرجوع `44 × 44` | `YabaMetrics.Size.floatingMenuButton` / `floatingBackButton` |

---

## 4. ألوان الخريطة والمسارات والـ Markers (`YabaGoogleMapStyles.kt`, `YabaGoogleMarkers.kt`, `BaghdadInteractiveMap.kt`)

| العنصر على الخريطة | القيمة الفاتحة (`Light`) | القيمة الداكنة (`Dark`) | السُمك / الشكل |
| :--- | :--- | :--- | :--- |
| خلفية الخريطة الأساسية | `#F4F6F9` | `#111A18` | `MapCanvas` |
| نهر دجلة / المياه (`water`) | `#BAE6FD` (`#DCEEF8`) | `#0E2532` | Geo fill |
| الحدائق (`poi.park`) | `#DCFCE7` (`#EBF5F0`) | `#142B23` | Geo fill |
| غلاف خط المسار (`routeCasingColor`) | `#FFFFFF` | `#0A1412` | عرض `18` للمسار الأساسي و`14` للثانوي |
| مسار حركة طبيعية (`NORMAL`) | `#16A34A` | `#22C55E` | عرض `11` |
| مسار حركة بطيئة (`SLOW`) | `#F59E0B` | `#FBBF24` | عرض `11` |
| مسار ازدحام (`TRAFFIC_JAM`) | `#DC2626` | `#EF4444` | عرض `11` |
| مسار افتراضي (`UNKNOWN`) | `#1AB3D9` | `#5CE1FF` | عرض `11` |
| المسار البديل (`alternativeRouteColor`) | `#94A3B8` (شفافية `0xBB`) | `#64748B` (شفافية `0xAA`) | عرض `11` |
| دبوس الانطلاق (`pickupPin`) | `#0F4D3F` + هالة `#FFFDF8` + نقطة `#F5EBD4` | `#16A34A` + هالة `#FFFDF8` + نقطة `#F5EBD4` | دائرة بمؤشر سفلي `40×52` |
| دبوس الوجهة (`dropoffPin`) | `#B88A4B` + مربع داخلي `#141918` + ساق `#1E293B` | `#B88A4B` + مربع `#141918` + ساق `#E7D7B1` | رأس مربع دائري الزوايا `40×52` |
| نقطة المستخدم (`userLocationDot`) | `#1D74F5` + حلقة بيضاء + هالة شفافة | `#1D74F5` + حلقة بيضاء + هالة شفافة | `32×32` |
| نقطة الخريطة التفاعلية (`PlaceDot`) | الانطلاق: دائرة `#1AB3D9` بحد `#FFFFFF` (`2dp`) | الوجهة: مربع دائري (`3dp`) `#1E293B` بحد `#1AB3D9` (`1.5dp`) | حجم `11×11` |
