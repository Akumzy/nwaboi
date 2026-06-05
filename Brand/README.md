# Nwaboi Brand Assets

This folder contains source logo assets for Nwaboi.

## Files

- `nwaboi-logo.svg`: horizontal logo lockup for README, release notes, and web surfaces.
- `nwaboi-mark.svg`: square mark for previews, stickers, and compact placements.
- `nwaboi-app-icon.svg`: 1024px source artwork for the macOS app icon.
- `nwaboi-logo.png`, `nwaboi-mark.png`, `nwaboi-app-icon.png`: raster exports generated from the SVG sources.

## Design Notes

The mark combines a focused viewport frame with an `N` signal monogram. The dark frame gives it utility-app weight, while the teal/green diagonal reads as assisted action without relying on generic sparkles.

Core colors:

- Ink: `#142322`
- Signal teal: `#0B8E87`
- Signal green: `#49C86D`
- Surface: `#EEF5F0`

Regenerate exports with:

```sh
chmod +x scripts/generate_brand_assets.sh
./scripts/generate_brand_assets.sh
```
