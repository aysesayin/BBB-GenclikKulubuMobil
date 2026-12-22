# Kurum logosundan (assets/branding/kaynak/logo_isaret_1024.jpg: gradyan zemin + beyaz işaret) ikon kaynaklarını
# ayıklar. Logo değişirse bir kez çalıştırın; ardından README › Marka görselleri komutları.
#
#   python -I tool/branding/logo_ayikla.py assets/branding/kaynak/logo_isaret_1024.jpg assets/branding/kaynak
#
# Yazılanlar:
# - isaret.png: beyaz işaret (koşan figür + tik), saydam zeminli 1024×1024; alfa kenar yumuşatması korunur.
# - zemin.png: işaretsiz gradyan, 1536×1536. Ortadaki 1024 kare logonun zeminidir (işaretin altı çevresinden
#   doldurulur); her yanda 256 px taşma payı Android uyarlanabilir simgesinin 108 dp tuvali içindir.
# Gerekenler: Pillow, numpy.
import sys

import numpy as np
from PIL import Image, ImageFilter

src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert('RGB')
a = np.asarray(im).astype(float)
n = a.shape[0]


def frame(arr):
    """Logonun kenarındaki beyaz çerçevenin kalınlığı."""
    k = 0
    while arr[k].mean() > 200:
        k += 1
    return k


t, b = frame(a), frame(a[::-1])
l, r = frame(a.transpose(1, 0, 2)), frame(a.transpose(1, 0, 2)[::-1])
c = np.asarray(im.crop((l + 1, t + 1, n - r - 1, n - b - 1)).resize((1024, 1024), Image.LANCZOS)).astype(float)

# İşaretin kapladığı alan (genişletilmiş): zemin burada çevresinden doldurulur.
hole = np.asarray(Image.fromarray(((c.min(axis=2) > 150) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(25))) > 0
known = (~hole).astype(float)
bg = c.copy()
filled = np.zeros_like(c)
done = np.zeros(c.shape[:2], bool)
for sigma in [6, 16, 40, 100]:  # normalleştirilmiş evrişim, küçükten büyüğe
    w = np.asarray(Image.fromarray((known * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(sigma))).astype(float) / 255
    est = np.stack(
        [np.asarray(Image.fromarray(np.clip(c[..., i] * known, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(sigma))).astype(float) for i in range(3)],
        -1,
    ) / np.maximum(w, 1e-4)[..., None]
    sel = ~done & (w > .05) & hole
    filled[sel] = est[sel]
    done |= sel
bg[hole] = filled[hole]
smooth = np.asarray(Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(24))).astype(float)
bg[hole] = smooth[hole]

# Beyaz işaretin alfası: piksel = a·255 + (1−a)·zemin.
alpha = np.clip(((c - bg) / np.maximum(255 - bg, 20)).mean(axis=2), 0, 1)
alpha[~hole] = 0
alpha = np.where(alpha > .96, 1, np.where(alpha < .04, 0, alpha))
mark = np.zeros((1024, 1024, 4), np.uint8)
mark[..., :3] = 255
mark[..., 3] = (alpha * 255).round()
Image.fromarray(mark).save(f'{out}/isaret.png', optimize=True)

pad = 256
wide = np.pad(np.clip(bg, 0, 255), ((pad, pad), (pad, pad), (0, 0)), mode='edge')
soft = np.asarray(Image.fromarray(wide.astype(np.uint8)).filter(ImageFilter.GaussianBlur(30))).astype(float)
ring = np.ones(wide.shape[:2], bool)
ring[pad:-pad, pad:-pad] = False
wide[ring] = soft[ring]
Image.fromarray(wide.astype(np.uint8)).save(f'{out}/zemin.png', optimize=True)

ys, xs = np.nonzero(alpha > .5)
d = np.hypot(xs - 512, ys - 512)
print(f'işaret: kutu ({xs.min()},{ys.min()})–({xs.max()},{ys.max()}), merkezden en uzak nokta {d.max():.0f} px')
