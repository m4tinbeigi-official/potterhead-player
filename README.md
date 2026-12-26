# Potterhead Player

پلیر بومی macOS برای پخش آنلاین و آفلاین فیلم‌ها، سریال‌ها و ویدیوهای هری پاتر متصل به `https://tv.potterhead.ir`.

## ویژگی‌های نسخه ۱.۰

- **ورود اجباری با پیامک (`sms.ir`):** ذخیره ایمن نشست ۳۰ روزه در **Keychain** مک.
- **استریم و دانلود امن آفلاین:** پخش آنلاین **HLS** (`H.264` و `HEVC HDR`) و دانلود همان فایل‌ها با رمزگذاری تکه‌تکه **AES-256-GCM (`PHV1`)** داخل حافظه اختصاصی اپلیکیشن همراه با توقف و ادامه دانلود (HTTP Range) و سرور پخش داخلی روی `127.0.0.1`.
- **همگام‌سازی کامل با سایت:** ادامه تماشا، لیست من، پروفایل، تم گروه‌های هاگوارتز، دیدگاه‌ها و امتیازدهی.
- **امکانات سینمایی:** زیرنویس دوزبانه فارسی و انگلیسی با تنظیم فونت و آفست، واژه‌نامه تعاملی دنیای جادوگری، پیش‌نمایش تصویری تایم‌لاین (`sprites.vtt`)، رد کردن خلاصه و تیتراژ، پنل **X-Ray** با محافظ اسپویلر، **AirPlay**، **Picture-in-Picture**، کلیدهای مدیای مک و میانبرهای صفحه‌کلید (`Space`, `←/→`, `↑/↓`, `M`, `F`, `S`, `X`, `C`, `Esc`).
- **فونت و ظاهر:** فارسی راست‌به‌چپ با فونت تعبیه‌شده `Vazirmatn` و تم دارک ابسیدین و طلایی به‌همراه تم‌های چهار گروه هاگوارتز.

## پیش‌نیازها

- macOS 14.0 (Sonoma) یا بالاتر
- Xcode 15+ یا Command Line Tools با Swift 5.10+

## تست و بیلد

```bash
# اجرای تست‌های واحد و یکپارچه (با Xcode)
swift test

# اجرای تست‌ها با Command Line Tools (بدون Xcode.app)
swift test \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xswiftc -Xfrontend -Xswiftc -disable-cross-import-overlays \
  -Xlinker -F -Xlinker /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -rpath -Xlinker /Library/Developer/CommandLineTools/Library/Developer/Frameworks

# ساخت فایل اجرایی .app
./scripts/build-app.sh release

# ساخت فایل نصبی .dmg
./scripts/build-dmg.sh
```

## اجرای سرور تست محلی (فقط حالت Debug)

برای تست کامل تمام جریان‌ها بدون نیاز به سرور آنلاین (نیازمند `node` و `ffmpeg`):

```bash
node scripts/mock-server.mjs --port 5055
# سپس اپ Debug را اجرا کنید:
POTTERHEAD_SERVER_URL=http://127.0.0.1:5055 swift run
# کد تایید پیامک آزمایشی: 123456
```

## اتصال به ریپوی GitHub مستقل

```bash
git remote add origin https://github.com/<USERNAME>/potterhead-player.git
git push -u origin main
```
