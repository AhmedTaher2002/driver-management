# نسخة العرض (Angular) — إدارة الأسطول

نسخة عرض للواجهة بس: نفس شاشات تطبيق Flutter، ببيانات تجريبية ثابتة في الملفات، من غير سيرفر ولا قاعدة بيانات ولا مزامنة حقيقية.

## تشغيل محلي

```bash
npm install
npx ng serve        # http://localhost:4200
```

## بناء نسخة للنشر

```bash
npx ng build --base-href ./
```

الإخراج في `dist/fleet-preview/browser`. المجلد ده كله يترفع زي ما هو على أي استضافة ملفات ثابتة (Netlify Drop، GitHub Pages، Cloudflare Pages، أي Apache/Nginx).

- الراوتنج بمسارات عادية (مش hash)، فلازم `base href` يطابق مكان النشر + الاستضافة ترجع `index.html` لأي مسار (SPA fallback).
- المنشور على الستيجنج: `npx ng build --base-href /ng/` وبعدها ارفع `dist/fleet-preview/browser` على `~/www/ng/` (مع `.htaccess` بتاع الـfallback).
- للجذر: `npx ng build --base-href /`.

## عنوان السيرفر

الواجهة بتقرأ عنوان الـAPI من `public/config.json` أول ما تفتح:

```json
{ "apiBase": "https://driver-management.<account>.workers.dev" }
```

ولو العنوان فاضي، بتفضل نسخة عرض محلية زي ما هي. العنوان كمان بيتغير من شاشة
الإعدادات على الجهاز نفسه، واللي بيتحفظ هناك بيغلب اللي في الملف.

## النشر على Cloudflare Pages

| الإعداد | القيمة |
| --- | --- |
| Root directory | `web_demo` |
| Build command | `npm ci && npx ng build` |
| Build output directory | `dist/fleet-preview/browser` |

`public/_redirects` فيه الـSPA fallback (`/* /index.html 200`)، فمش محتاج إعداد
إضافي.

## الشاشات

1. `/login` اختيار الدور
2. `/dashboard` لوحة المدير
3. `/drivers` السواقين
4. `/vehicles` العربيات
5. `/trips` الرحلات (اعتماد/رفض)
6. `/expenses` المصاريف (اعتماد/رفض)
7. `/accounts` الحسابات والدفتر
8. `/reports` التقارير
9. `/tracking` أجهزة التتبع
10. `/sync` مركز المزامنة
11. `/settings` الإعدادات

### شاشات السواق

12. `/driver` لوحة السواق (رحلاتي، مستحقاتي، تسجيل سريع، آخر نشاط)
13. `/driver/trips` رحلاتي — و`/driver/trips/:id` تفاصيل الرحلة
14. `/driver/entry` تسجيل جديد: تفويين / مصروف / صيانة / كارت طريق + صور
15. `/driver/toll-cards` كروت الطريق
16. `/driver/expenses` مصاريفي
17. `/driver/sync` المزامنة (طابور محلي)
18. `/driver/more` إعداداتي

التبديل بين المدير والسواق من `/login`، أو من زرار «تغيير الدور» في الهيدر.

## حدود النسخة

- البيانات في `src/app/data/demo-data.ts` ومحفوظة في الذاكرة وقت التشغيل؛ أي تعديل يضيع مع إعادة تحميل الصفحة.
- مفيش ربط حقيقي بـeTrack، ومفيش مزامنة P2P، ومفيش قاعدة بيانات مشفرة. دي موجودة في مشروع Flutter.
- التطبيق الفعلي للموبايل: مشروع Flutter في `~/projects/fleet_system`.
