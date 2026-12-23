import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_icon.dart';

/// Görsel yokken ya da yüklenirken yer tutucu: nötr zeminde yalnız kurum logosu (ortak karar 0048 "habersiz içerik
/// yok": panelden girilmeyen stok görsel gösterilmez). Logo, uygulama içi işaretin ([mark]) aynısıdır; dekoratiftir,
/// ekran okuyucuya okunmaz.
class BrandPlaceholder extends StatelessWidget {
  const BrandPlaceholder({super.key, this.logoSize = 56});

  final double logoSize;

  /// Gençlik Kulübü işareti: kurum logosundaki nokta + tik (assets/branding/kaynak/isaret.png'den izlendi; uygulama
  /// simgesi ve açılış ekranı da bu logodan). [a] nokta, [b] tik rengi.
  static String mark(String a, String b) =>
      '<svg viewBox="97 97 830 830"><circle cx="369" cy="482" r="75" fill="$a"/><path fill="$b" d="'
      'M851 111 Q856 109 859 109 Q862 109 863 110 Q864 111 864 113 Q864 115 862 120 Q859 125 823 166 '
      'Q788 208 772 228 Q757 247 741 268 Q725 290 712 308 Q699 327 684 350 Q669 372 655 394 Q641 417 '
      '625 444 Q609 472 595 498 Q581 523 566 552 Q552 580 541 604 Q530 627 519 652 Q508 677 496 706 '
      'Q484 735 473 762 Q462 790 452 820 Q441 850 432 878 Q423 905 421 908 Q418 912 416 913 Q413 914 '
      '410 914 Q407 914 404 913 Q401 912 400 911 Q399 910 391 898 Q383 885 342 818 Q301 752 287 730 '
      'Q272 709 254 684 Q235 659 229 653 Q224 647 220 644 Q216 641 212 638 Q209 636 204 633 Q198 630 '
      '194 628 Q189 627 184 626 Q179 625 174 625 Q168 624 164 625 Q159 626 160 620 Q162 614 165 606 '
      'Q169 598 172 593 Q176 588 180 584 Q185 579 191 576 Q196 573 203 571 Q210 569 217 568 Q224 567 '
      '234 568 Q244 568 250 569 Q256 571 262 573 Q269 576 277 580 Q286 585 295 591 Q304 598 312 604 '
      'Q320 611 327 618 Q334 625 348 641 Q361 657 375 677 Q389 697 421 636 Q453 575 470 544 Q487 514 '
      '498 494 Q510 475 524 452 Q538 430 551 410 Q565 389 578 370 Q591 352 606 333 Q620 314 635 296 '
      'Q651 277 665 261 Q680 245 696 228 Q713 212 725 201 Q737 190 753 177 Q769 164 787 151 Q805 138 '
      '820 128 Q835 118 840 116 Q846 113 851 111Z '
      '"/></svg>';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: p.sf2,
      child: Center(child: SvgArt(mark(p.logoA.hex, p.logoB.hex), width: logoSize, height: logoSize)),
    );
  }
}
