#!/usr/bin/env python3
"""Сборка ресурсов iOS-приложения «Облако» из файлов сайта облака.

Берёт иконки из /srv/sites/cloud/m/m.js (словарь P), шрифты из /srv/sites/cloud/fonts,
бренд-иконку из /srv/sites/cloud/icons — и раскладывает PDF/PNG в Resources/Assets.xcassets.
© ChDV
"""
import json
import re
import subprocess
import sys
from pathlib import Path

CLOUD = Path("/srv/sites/cloud")
ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "Resources" / "Assets.xcassets"
FONTS = ROOT / "Resources" / "Fonts"

SVG_TPL = (
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" '
    'fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
    "{body}</svg>"
)


def write_json(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def imageset(name: str, pdf: Path, template: bool = True) -> None:
    d = ASSETS / f"{name}.imageset"
    d.mkdir(parents=True, exist_ok=True)
    target = d / f"{name}.pdf"
    target.write_bytes(pdf.read_bytes())
    props = {"preserves-vector-representation": True}
    if template:
        props["template-rendering-intent"] = "template"
    write_json(d / "Contents.json", {
        "images": [{"filename": target.name, "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
        "properties": props,
    })


def render_svg(svg: str, out: Path, width: float, height: float) -> None:
    import cairosvg
    cairosvg.svg2pdf(bytestring=svg.encode(), write_to=str(out), output_width=width, output_height=height)


def make_icons(tmp: Path) -> int:
    src = (CLOUD / "m" / "m.js").read_text(encoding="utf-8")
    block = src[src.index("const P = {"):src.index("};", src.index("const P = {"))]
    icons = dict(re.findall(r"^\s{2}([\w]+): '(.*?)',\s*$", block, re.MULTILINE))
    if not icons:
        sys.exit("не нашёл иконки в m.js")
    n = 0
    for name, body in icons.items():
        body = body.replace('fill="currentColor"', 'fill="#000"')
        svg = SVG_TPL.format(body=body)
        pdf = tmp / f"{name}.pdf"
        render_svg(svg, pdf, 24, 24)
        imageset(f"ic_{name}", pdf)
        n += 1
    folder = re.search(r"const FOLDER_SVG = '(.*?)';", src, re.S).group(1)
    pdf = tmp / "folder.pdf"
    render_svg(folder, pdf, 40, 32)
    imageset("folder", pdf, template=False)
    return n + 1


def make_app_icon(tmp: Path) -> None:
    # Полноразмерная иконка: фон без скруглений (iOS маскирует сам) + знак из favicon.
    svg = (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">'
        '<defs><radialGradient id="bgg" cx="35%" cy="28%" r="85%">'
        '<stop offset="0" stop-color="#0B2748"/><stop offset="1" stop-color="#04101F"/></radialGradient>'
        '<linearGradient id="g" x1="0" y1="0" x2="1" y2="1">'
        '<stop offset="0" stop-color="#00D8FE"/><stop offset="1" stop-color="#00E9A5"/></linearGradient></defs>'
        '<rect width="512" height="512" fill="url(#bgg)"/>'
        '<svg x="87" y="87" width="337.9" height="337.9" viewBox="66 46 380 420">'
        '<path d="M256 60 L427.5 159 L427.5 357 L256 456 L84.5 357 L84.5 159 Z" fill="#0A1E3A" '
        'stroke="url(#g)" stroke-width="22" stroke-linejoin="round"/>'
        '<path d="M190 336 h118 a52 52 0 0 0 2 -104 a74 74 0 0 0 -140 -8 a54 54 0 0 0 20 112 z" fill="#00D8FE"/>'
        "</svg></svg>"
    )
    import cairosvg
    d = ASSETS / "AppIcon.appiconset"
    d.mkdir(parents=True, exist_ok=True)
    cairosvg.svg2png(bytestring=svg.encode(), write_to=str(d / "AppIcon.png"), output_width=1024, output_height=1024)
    write_json(d / "Contents.json", {
        "images": [{"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
        "info": {"author": "xcode", "version": 1},
    })
    # Логотип для launch screen — знак на прозрачном фоне.
    mark = (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="66 46 380 420" width="380" height="420">'
        '<path d="M256 60 L427.5 159 L427.5 357 L256 456 L84.5 357 L84.5 159 Z" fill="#0A1E3A" '
        'stroke="url(#g)" stroke-width="22" stroke-linejoin="round"/>'
        '<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">'
        '<stop offset="0" stop-color="#00D8FE"/><stop offset="1" stop-color="#00E9A5"/></linearGradient></defs>'
        '<path d="M190 336 h118 a52 52 0 0 0 2 -104 a74 74 0 0 0 -140 -8 a54 54 0 0 0 20 112 z" fill="#00D8FE"/>'
        "</svg>"
    )
    pdf = tmp / "launch-logo.pdf"
    render_svg(mark, pdf, 190, 210)
    imageset("LaunchLogo", pdf, template=False)
    # Цвет фона launch screen.
    c = ASSETS / "LaunchBackground.colorset"
    c.mkdir(parents=True, exist_ok=True)
    write_json(c / "Contents.json", {
        "colors": [{
            "color": {
                "color-space": "srgb",
                "components": {"alpha": "1.000", "blue": "0x2a", "green": "0x18", "red": "0x0a"},
            },
            "idiom": "universal",
        }],
        "info": {"author": "xcode", "version": 1},
    })
    # Белый логотип-надпись для экрана входа.
    logo = (CLOUD / "d" / "img" / "brand-logo.svg").read_text(encoding="utf-8")
    pdf = tmp / "logo-cloud.pdf"
    render_svg(logo, pdf, 316, 75)
    imageset("LogoCloud", pdf, template=False)


def fix_names(f, family: str, subfamily: str, ps_name: str, weight: int) -> None:
    """Приводит name-таблицу к нормальным именам: iOS различает шрифты по PostScript-имени."""
    full = family if subfamily == "Regular" else f"{family} {subfamily}"
    name = f["name"]
    name.names = []
    for nid, val in [(1, family), (2, subfamily), (3, f"{ps_name};1.0"), (4, full),
                     (6, ps_name), (16, family), (17, subfamily)]:
        name.setName(val, nid, 3, 1, 0x409)
    os2 = f["OS/2"]
    os2.usWeightClass = weight
    os2.fsSelection = (os2.fsSelection & ~0b100001) | (0b100000 if weight >= 700 else 0) | (0b1 if subfamily == "Regular" else 0)
    f["head"].macStyle = 1 if weight >= 700 else 0


def make_fonts(tmp: Path) -> None:
    from fontTools.ttLib import TTFont
    from fontTools.varLib.instancer import instantiateVariableFont

    FONTS.mkdir(parents=True, exist_ok=True)
    specs = [
        ("space-grotesk-500.woff2", "SpaceGrotesk-Medium.ttf", None, "Space Grotesk", "Medium", "SpaceGrotesk-Medium", 500),
        ("space-grotesk-700.woff2", "SpaceGrotesk-Bold.ttf", None, "Space Grotesk", "Bold", "SpaceGrotesk-Bold", 700),
        ("inter.woff2", "Inter-Regular.ttf", {"wght": 400}, "Inter", "Regular", "Inter-Regular", 400),
        ("inter.woff2", "Inter-Medium.ttf", {"wght": 500}, "Inter", "Medium", "Inter-Medium", 500),
        ("inter.woff2", "Inter-SemiBold.ttf", {"wght": 600}, "Inter", "SemiBold", "Inter-SemiBold", 600),
        ("inter.woff2", "Inter-Bold.ttf", {"wght": 700}, "Inter", "Bold", "Inter-Bold", 700),
        ("jetbrains-mono.woff2", "JetBrainsMono-Regular.ttf", {"wght": 400}, "JetBrains Mono", "Regular", "JetBrainsMono-Regular", 400),
        ("jetbrains-mono.woff2", "JetBrainsMono-Medium.ttf", {"wght": 500}, "JetBrains Mono", "Medium", "JetBrainsMono-Medium", 500),
    ]
    for src_name, out_name, axes, family, subfamily, ps_name, weight in specs:
        f = TTFont(CLOUD / "fonts" / src_name)
        f.flavor = None
        if axes and "fvar" in f:
            f = instantiateVariableFont(f, axes)
        fix_names(f, family, subfamily, ps_name, weight)
        f.save(FONTS / out_name)


def main() -> None:
    tmp = ROOT / ".asset-tmp"
    tmp.mkdir(exist_ok=True)
    ASSETS.mkdir(parents=True, exist_ok=True)
    write_json(ASSETS / "Contents.json", {"info": {"author": "xcode", "version": 1}})
    n = make_icons(tmp)
    make_app_icon(tmp)
    make_fonts(tmp)
    print(f"иконок: {n}; шрифты и AppIcon готовы")


if __name__ == "__main__":
    main()
