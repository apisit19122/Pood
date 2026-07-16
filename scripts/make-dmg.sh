#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# build .app ให้สดใหม่ก่อนเสมอ
./scripts/bundle.sh

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" scripts/Info.plist)
STAGING="dist/dmg-staging"
DMG="dist/Pood-${VERSION}.dmg"

rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
cp -R dist/Pood.app "$STAGING/"
ln -s /Applications "$STAGING/Applications"

cat > "$STAGING/วิธีติดตั้ง.txt" <<'EOF'
วิธีติดตั้ง Pood — แอปพิมพ์ตามเสียงพูด ไทย+อังกฤษ (macOS 14 ขึ้นไป)

1. ลาก Pood ไปที่โฟลเดอร์ Applications (ไอคอนข้าง ๆ กันนี้เลย)

2. เปิดครั้งแรก: คลิกขวาที่ Pood ใน Applications → Open → กด Open ยืนยัน
   (แอปนี้เป็นแอปแจกฟรี ไม่ได้ notarize กับ Apple — macOS จึงเตือนเฉพาะครั้งแรก)

   ถ้าเปิดไม่ได้และขึ้นว่าไฟล์เสียหาย ("damaged") ให้เปิด Terminal แล้วรัน:
   xattr -d com.apple.quarantine /Applications/Pood.app
   แล้วเปิดแอปใหม่อีกครั้ง

3. แอปจะเปิดหน้าตั้งค่าครั้งแรกอัตโนมัติ ทำตามทีละขั้น:
   - ใส่ OpenRouter API key ของคุณเอง แล้วกด "ทดสอบ key"
     (สร้าง key ได้ที่ https://openrouter.ai — ต้องเติมเครดิตเล็กน้อย
     ค่าใช้จ่ายถูกมาก ประมาณ 0.01 บาทต่อการพูดหนึ่งครั้ง)
   - อนุญาตสิทธิ์ไมโครโฟน
   - เปิดสิทธิ์ Accessibility ใน System Settings ตามที่แอปพาไป
   - ตั้ง System Settings → Keyboard → "Press 🌐 key to" = Do Nothing
   - ทดลองพูดครั้งแรกเพื่อจบการตั้งค่า

4. วิธีใช้: คลิกช่องข้อความในแอปไหนก็ได้ → กดปุ่ม Fn (🌐) ค้างไว้ → พูด →
   ปล่อยปุ่ม → ข้อความจะถูกพิมพ์ให้เอง

ปุ่มที่ใช้:
  Fn (🌐) กดค้าง     พูดแล้วปล่อยเพื่อพิมพ์ (push-to-talk)
  Fn (🌐) กดสั้น     เริ่มอัดแบบไม่ต้องกดค้าง — กดอีกทีเพื่อหยุดและพิมพ์
  Esc / คลิกแคปซูล   ยกเลิกระหว่างอัดหรือรอผล

เปลี่ยนปุ่มลัด / โมเดล / คำศัพท์เฉพาะ ได้จากไอคอนไมค์บน menu bar → เปิด Settings…
EOF

hdiutil create -volname "Pood" -srcfolder "$STAGING" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGING"

echo "สร้างเสร็จ: $DMG"
echo "ส่งไฟล์นี้ให้คนอื่นได้เลย — ในดิสก์อิมเมจมีวิธีติดตั้งแนบไว้แล้ว"
