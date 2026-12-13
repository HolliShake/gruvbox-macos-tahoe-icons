# MacTahoe-icon-theme — Gruvbox Edition

This is the upstream [MacTahoe icon theme](https://github.com/vinceliuice/MacTahoe-icon-theme)
fully recolored for the **Gruvbox-Orange-Dark** GTK theme — folders, app
icons, system icons, everything. One helper script rebuilds and reinstalls
the whole thing after every upstream update.

## Previews

![Stock and Gruvbox app icons comparison](preview-gruvbox-apps-beforeafter.png)

![Stock app icons](preview-gruvbox-apps.png)

![Gruvbox folders compared with upstream blue](preview-gruvbox.png)

## How the colors match your GTK theme

| Icon color                  | Gruvbox-Orange-Dark token |
|-----------------------------|---------------------------|
| Folder body `#fe8019`       | `@ac_orange`              |
| Inner-folder gradient `#ff9a3d` / `#feb87f` | `@ac_orange_l` + derived light tint |
| Folder paper / glyphs `#ebdbb2` | `@fg1`                |
| Shadows & strokes `#282828` | `@bg0`                    |

## How app icons are gruvboxified

`gruvboxify.py` remaps every color of every installed icon onto the gruvbox
palette (≈146,000 color tokens across the theme):

- **Saturated colors** snap to the nearest gruvbox accent *hue* — brand
  blues become gruvbox's muted teal `#83a598`-family, warm colors become
  gruvbox red/orange/yellow, purples become gruvbox purple. Saturation is
  clamped around each accent's own (gruvbox is vivid in warm hues, muted
  in cool ones), lightness is preserved, so glyph contrast survives.
- **Near-neutral colors** snap to the exact warm gruvbox neutral ladder
  (`bg0_hard`…`fg0`): pure white → `#fbf1c7` cream plates, black →
  `#1d2021`, grays → gruvbox's warm grays.
- The theme's own gruvbox colors pass through **bit-exact** (the palette
  is a fixed point of the mapping), so folders and already-correct icons
  are never touched.
- Only color attributes are rewritten (`fill`, `stroke`, `stop-color`,
  CSS `color:`); `id=`/`url(#…)` references are untouched, alpha is kept,
  and the tool is idempotent (verified by a regression battery).

Deliberate exclusions: `symbolic/` icons (follow your GTK text color),
`status/` panel icons (upstream light/dark sed logic; semantic battery/
network colors), and the cursor theme's rainbow spinner (cursors are a
separate shared theme, `MacTahoe`/`MacTahoe-dark`, not per-variant).

## Quick start

```bash
./gruvbox.sh install            # install + recolor everything
./gruvbox.sh install -b         # same, with bold panel icons
./gruvbox.sh install -d /some/icons -n MyName   # custom destination / name
GRUVBOX_APPS=0 ./gruvbox.sh install   # folders only, stock app icons
```

Then select **`MacTahoe-gruvbox`** in your icon-theme settings (installs
go to `~/.local/share/icons`, or `/usr/share/icons` as root).

## Gruvbox variants

The install command creates all three theme variants:

- **`MacTahoe-gruvbox`** — standard variant
- **`MacTahoe-gruvbox-light`** — light desktop variant
- **`MacTahoe-gruvbox-dark`** — dark desktop variant

They share the Gruvbox folder colors; the light and dark variants use the
installer's corresponding icon and status-icon layouts.

## Updating when upstream changes

```bash
./gruvbox.sh update
```

One command, always conflict-free. It:

1. restores the pristine upstream `install.sh` (so `git pull` can never conflict),
2. `git pull --ff-only`,
3. regenerates `colors/color-gruvbox` from upstream's `color-blue` template,
4. re-applies the `install.sh` patch (idempotent), and
5. reinstalls + re-gruvboxifies everything.

Other subcommands:

```bash
./gruvbox.sh check      # how many upstream commits am I behind?
./gruvbox.sh build      # regenerate the folder variant + patch only
./gruvbox.sh remove     # uninstall the gruvbox themes
./gruvbox.sh help
```

## Why it survives upstream updates

- Gruvbox icons are **generated files**, rebuilt from upstream templates on
  every run — nothing to merge.
- The `install.sh` patch is **idempotent text insertion** (6 lines), verified
  and syntax-checked after applying.
- The folder template's source accent is **auto-detected** (survives upstream
  changing their blue).
- App recoloring runs on the **installed** theme, not the repo, so upstream
  icon updates are picked up automatically on the next `update`.

## Customization

```bash
GRUVBOX_FG=#fbf1c7 ./gruvbox.sh build      # fg0 paper instead of fg1
GRUVBOX_DARK=#1d2021 ./gruvbox.sh build    # bg0_hard shadows instead of bg0
python3 gruvboxify.py --map               # show the color mapping table
python3 gruvboxify.py --dry-run <dir>      # preview a recolor
```

## Requirements

bash 4+, git, sed, awk; **python3** for the app-icon recoloring (without
python3 the theme still installs, just with stock app colors).

## Credits

The original MacTahoe icon theme was created by **Vince Liuice**:
[MacTahoe-icon-theme](https://github.com/vinceliuice/MacTahoe-icon-theme).
The original theme credits the [WhiteSur-icon-theme](https://github.com/vinceliuice/WhiteSur-icon-theme)
as its source. This Gruvbox edition builds on their original work.

## Notes

- `./install.sh -t gruvbox ...` also works standalone (but without the
  app recoloring step — prefer `./gruvbox.sh install`).
- `blue-folder*.svg` legacy alias icons get recolored to gruvbox teal like
  everything else (upstream keeps them blue in its own variants).
- `./gruvbox.sh update` pulls from whatever `origin` your clone points to.
- To uninstall everything (upstream + gruvbox): `./install.sh -u`.
