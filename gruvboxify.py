#!/usr/bin/env python3
"""gruvboxify.py - remap SVG icon colors onto the gruvbox palette.

Every color in an SVG is snapped:
  * saturated colors -> nearest gruvbox accent HUE; saturation is clamped
    around that accent's own saturation (gruvbox is vivid in the warm
    hues, muted in the cool ones), lightness preserved (clamped).
  * near-neutral colors -> the exact nearest step of the warm gruvbox
    neutral ladder (bg0_hard..fg0), so grays become gruvbox's warm grays
    and pure white/black become fg0/bg0_hard.

Only color-bearing attributes are rewritten (fill, stroke, stop-color,
color, solid-color, flood-color, lighting-color), so id="..." / url(#..)
references are never touched. 3/4/6/8-digit hex and rgb()/rgba() are
supported; alpha is preserved. 'symbolic' directories are skipped.

Usage: gruvboxify.py [--dry-run] [--map] FILE_OR_DIR...
  --dry-run   print what would change, don't write
  --map       print the mapping reference and exit
"""
import re
import sys
import os
import colorsys
from collections import Counter

# ---------------------------------------------------------------- palette
# reference gruvbox accents; hue AND saturation are derived from the hex,
# so the cool hues stay muted exactly like the real palette.
ACCENT_HEX = {
    "red":    "#fb4934",
    "orange": "#fe8019",
    "yellow": "#fabd2f",
    "green":  "#b8bb26",
    "aqua":   "#8ec07c",
    "blue":   "#83a598",
    "purple": "#d3869b",
}
NEUTRAL_LADDER = [  # lightness-ordered warm gruvbox neutrals
    ("bg0_hard", "#1d2021"), ("bg0", "#282828"), ("bg0_soft", "#32302f"),
    ("bg1", "#3c3836"), ("bg2", "#504945"), ("bg3", "#665c54"),
    ("bg4", "#7c6f64"), ("fg4", "#a89984"), ("fg3", "#bdae93"),
    ("fg2", "#d5c4a1"), ("fg1", "#ebdbb2"), ("fg0", "#fbf1c7"),
]

def hx(h):
    h = h.lstrip("#")
    if len(h) == 3:
        h = "".join(c * 2 for c in h)
    return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))

# the theme's own colors must survive recoloring bit-exact (accent hexes,
# the neutral ladder, and the folder inner-gradient tints) - never re-derive
# them, just pass them through
EXACT_HEX = set(ACCENT_HEX.values()) | {nh for _, nh in NEUTRAL_LADDER} | {
    "#ff9a3d", "#feb87f",   # folder inner gradient (ac_orange_l + light tint)
}

def rgb2hsl(c):
    h, l, s = colorsys.rgb_to_hls(*[x / 255 for x in c])
    return h * 360, s, l

def hsl2rgb(h, s, l):
    r, g, b = colorsys.hls_to_rgb((h % 360) / 360, max(0.0, min(1.0, l)), max(0.0, min(1.0, s)))
    return (round(r * 255), round(g * 255), round(b * 255))

# derived accent reference table: {hue: (name, sat)}
ACCENTS = {}
for _name, _hex in ACCENT_HEX.items():
    _h, _s, _l = rgb2hsl(hx(_hex))
    ACCENTS[_h] = (_name, _s)
ACCENT_HUES = sorted(ACCENTS)

def nearest_accent(h):
    # red gets a small -4deg bias so crimson/pink-reds (hue ~350-360) snap
    # to gruvbox red instead of the pinkish gruvbox purple
    best, bd = None, 999
    for ah in ACCENT_HUES:
        eff = ah - 4 if ACCENTS[ah][0] == "red" else ah
        d = abs(h - eff) % 360
        d = min(d, 360 - d)
        if d < bd:
            best, bd = ACCENTS[ah], d
    return best  # (name, ref_sat)

def nearest_neutral(l):
    best, bd = None, 9
    for name, nh in NEUTRAL_LADDER:
        nl = rgb2hsl(hx(nh))[2]
        if abs(l - nl) < bd:
            best, bd = hx(nh), abs(l - nl)
    return best

# ---------------------------------------------------------------- mapping
def map_color(c):
    """rgb tuple -> mapped rgb tuple

    Classification uses chroma (max-min)/255, not HSL saturation, because
    HSL saturation inflates for light colors (gruvbox's own cream fg0 is
    HSL-sat 0.87!). Warm hues get a wider neutral band so cream/taupe
    plates and glyph grays stay on the neutral ladder instead of turning
    into vivid yellow; muted cool colors stay accents (gruvbox blue
    itself is only chroma 0.13).
    """
    h, s, l = rgb2hsl(c)
    if ("#%02x%02x%02x" % c) in EXACT_HEX:
        return c                             # already gruvbox: bit-exact pass
    chroma = (max(c) - min(c)) / 255
    warm = (h <= 75) or (h >= 335)      # red/orange/yellow half of the wheel
    if warm:
        neutral = chroma < 0.22 or (l > 0.75 and chroma < 0.28)
    else:
        neutral = chroma < 0.12
    if neutral:
        return nearest_neutral(l)
    name, ref_s = nearest_accent(h)     # snap hue to nearest accent hue
    lo, hi = ref_s * 0.65, min(ref_s * 1.35, 1.0)
    ns = min(max(s, lo), hi)
    nl = min(max(l, 0.13), 0.90)
    return hsl2rgb(next(a for a in ACCENT_HUES if ACCENTS[a][0] == name), ns, nl)

def map_token(tok):
    """'#hex' or 'rgb(...)' -> mapped token, or None if unchanged."""
    m = re.fullmatch(r"#([0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{3,4})", tok)
    if m:
        digits = m.group(1)
        alpha = ""
        if len(digits) in (3, 4):
            core, a = digits[:3], digits[3:]
            if a:
                alpha = a * 2 if len(a) == 1 else a
            core = "".join(ch * 2 for ch in core)
        elif len(digits) == 8:
            core, alpha = digits[:6], digits[6:]
        else:
            core = digits
        old = hx("#" + core)
        new = map_color(old)
        if new == old:
            return None
        out = "#%02x%02x%02x" % new
        return out + alpha if alpha else out
    m = re.fullmatch(r"rgba?\(\s*(\d+)[\s,]+(\d+)[\s,]+(\d+)\s*(?:[,/]\s*([\d.]+%?)\s*)?\)", tok)
    if m:
        r, g, b = (min(int(x), 255) for x in m.groups()[:3])
        a = m.group(4)
        old = (r, g, b)
        new = map_color(old)
        if new == old:
            return None
        if a:
            return "rgba(%d, %d, %d, %s)" % (new[0], new[1], new[2], a.strip())
        return "rgb(%d, %d, %d)" % new
    return None

# ------------------------------------------------------------ svg rewrite
ATTR_RE = re.compile(
    r'((?:fill|stroke|stop-color|color|solid-color|flood-color|'
    r'lighting-color)\s*[:=]\s*)'
    r'("?)(#(?:[0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{3,4})'
    r'|rgba?\([^)]*\))(\2)', re.I)
# NOTE: alternation must be longest-first (8, 6, then 3/4). In search
# mode an eager short alternative would otherwise match e.g. '#dede' out
# of '#dedede' and corrupt the file. The quote backreference makes quoted
# attributes safe regardless, but unquoted css (color:#hex;) needs this.

def rewrite_svg(text, stats):
    def sub(m):
        head, q, tok, q2 = m.groups()
        new = map_token(tok)
        stats[tok.lower()] += 1
        if new is None:
            return m.group(0)
        stats["changed"] += 1
        return head + q + new + q2
    return ATTR_RE.sub(sub, text)

# ---------------------------------------------------------------- driver
def process_path(path, dry=False):
    stats = Counter()
    changed_files = 0
    if os.path.isfile(path):
        files = [path]
    else:
        files = []
        for root, _, names in os.walk(path):
            parts = root.split(os.sep)
            if "symbolic" in parts:            # symbolic icons follow text color
                continue
            if any(p.endswith("@2x") for p in parts):   # HiDPI symlinks
                continue
            files += [os.path.join(root, n) for n in names
                      if n.endswith(".svg")]
    for f in files:
        with open(f, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        new = rewrite_svg(text, stats)
        if new != text:
            changed_files += 1
            if not dry:
                with open(f, "w", encoding="utf-8") as fh:
                    fh.write(new)
    return changed_files, len(files), stats

def main():
    args = sys.argv[1:]
    dry = "--dry-run" in args
    if "--map" in args:
        for ah in ACCENT_HUES:
            name, s = ACCENTS[ah]
            print(f"  {name:7s} hue {ah:6.1f}  ref-sat {s:.2f}")
        for name, h in NEUTRAL_LADDER:
            print(f"  {name:7s} {h}")
        return 0
    paths = [a for a in args if not a.startswith("--")]
    if not paths:
        print(__doc__)
        return 1
    for p in paths:
        cf, tf, stats = process_path(p, dry)
        where = "would change" if dry else "changed"
        print(f"{p}: {where} {cf}/{tf} svg files, "
              f"{stats['changed']} color tokens remapped")
    return 0

if __name__ == "__main__":
    sys.exit(main())
