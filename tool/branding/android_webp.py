"""Android görsellerini (res/drawable-*, res/mipmap-*) kayıpsız WebP'ye çevirir, PNG'leri siler: aynı görüntü, ~%40 küçük.

    python tool/branding/android_webp.py        (Pillow ister)

Simge ya da açılış görseli PNG olarak yeniden üretildikten sonra çalıştırılır (flutter_native_splash:create,
flutter_launcher_icons, render_app_icons_test). Çalıştırılmazsa derleme "Duplicate resources" hatası verir.
"""
import glob
import os

from PIL import Image, ImageChops

RES = os.path.join(os.path.dirname(__file__), '..', '..', 'android', 'app', 'src', 'main', 'res')

for png in sorted(glob.glob(os.path.join(RES, '*', '*.png'))):
    webp = png[:-4] + '.webp'
    image = Image.open(png)
    image = image.convert('RGBA' if image.mode in ('RGBA', 'LA', 'P') else 'RGB')
    if image.size == (1, 1):
        continue
    image.save(webp, 'WEBP', lossless=True, quality=100, method=6, exact=True)
    if ImageChops.difference(image, Image.open(webp).convert(image.mode)).getbbox():
        raise SystemExit(f'{png}: WebP aynı çıkmadı')
    os.remove(png)
    print(os.path.relpath(webp, RES), os.path.getsize(webp))
