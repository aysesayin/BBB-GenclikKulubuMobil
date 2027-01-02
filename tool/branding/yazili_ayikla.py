# Yazılı kurum logosundan (assets/branding/kaynak/logo_yazili_1024.jpg: gradyan zemin + beyaz işaret ve yazı) beyaz
# yazıyı saydam zeminli olarak ayıklar. Logo değişirse bir kez çalıştırın; ardından README › Marka görselleri komutları.
#
#   python -I tool/branding/yazili_ayikla.py assets/branding/kaynak/logo_yazili_1024.jpg assets/branding/kaynak
#
# Yazılan: yazili.png (beyaz işaret + yazı, 1024×1024; alfa kenar yumuşatması ve harflerdeki doku korunur).
# Zemin düzgün bir gradyan olduğundan, yazının dışındaki piksellere ikinci derece yüzey oturtularak kestirilir.
# Gerekenler: Pillow, numpy.
import sys

import numpy as np
from PIL import Image, ImageFilter

src, out = sys.argv[1], sys.argv[2]
c = np.asarray(Image.open(src).convert('RGB').resize((1024, 1024), Image.LANCZOS)).astype(float)
n = c.shape[0]

# Yazıdan uzak pikseller (zemin örnekleri): beyaza yakın alan genişletilip dışarıda bırakılır.
near = np.asarray(Image.fromarray(((c.min(axis=2) > 120) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9))) > 0
ys, xs = np.nonzero(~near)
u, v = xs / n, ys / n
basis = lambda u, v: np.stack([np.ones_like(u), u, v, u * u, u * v, v * v], -1)
gy, gx = np.mgrid[0:n, 0:n] / n
bg = np.stack([basis(gx, gy) @ np.linalg.lstsq(basis(u, v), c[ys, xs, i], rcond=None)[0] for i in range(3)], -1)

# Beyaz yazının alfası: piksel = a·255 + (1−a)·zemin.
alpha = np.clip(((c - bg) / np.maximum(255 - bg, 20)).mean(axis=2), 0, 1)
alpha = np.where(alpha > .94, 1, np.where(alpha < .08, 0, alpha))
alpha[:4] = alpha[-4:] = 0  # JPEG kenar kırıntısı
alpha[:, :4] = alpha[:, -4:] = 0
mark = np.zeros((n, n, 4), np.uint8)
mark[..., :3] = 255
mark[..., 3] = (alpha * 255).round()
Image.fromarray(mark).save(f'{out}/yazili.png', optimize=True)
print(f'zemin örneği {len(xs)} piksel, yazı kapsaması %{(alpha > .5).mean() * 100:.1f}')
