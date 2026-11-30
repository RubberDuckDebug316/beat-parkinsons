# Recipe Finished-Dish Images

This folder holds finished-dish photography for the shared recipe catalog (`parkinsons-oracle-recipes-1`, currently 6,470 recipes across 129 core ingredients).

## Canonical Path & Referencing Schema

Every recipe maps deterministically to a sharded relative path derived from its `core_ingredient` slug (matching its `recipes/<core-slug>.json` filename stem) and exact `id`:

```text
experiments/1000_see_what_sticks_food_all_recipes/images/<core-slug>/<recipe-id>.webp
```

Example:

- Recipe file: `experiments/1000_see_what_sticks_food_all_recipes/recipes/walnut.json`
- Recipe `id`: `walnut-breakfast-creamy-walnut-butter-banana-cinnamon-oats`
- Image file on disk: `experiments/1000_see_what_sticks_food_all_recipes/images/walnut/walnut-breakfast-creamy-walnut-butter-banana-cinnamon-oats.webp`
- JSON fields inside the recipe object (optional; auto-discovered by `recipes.embed` when the canonical file exists):
  ```json
  "image": "walnut/walnut-breakfast-creamy-walnut-butter-banana-cinnamon-oats.webp",
  "image_alt": "Warm bowl of creamy walnut butter rolled oats topped with sliced banana, cinnamon, chia seeds, and chopped toasted walnuts"
  ```
- Published web URL (local server & GitHub Pages): `recipes/images/<image>` (for example, `recipes/images/walnut/walnut-breakfast-creamy-walnut-butter-banana-cinnamon-oats.webp`).

## Strict Format & Budget Requirements

All recipe images are checked automatically by `ValidateRecipeImageFile` during `recipes.embed.lpr` and `recipes.tests.lpr` so all 6,470 dishes fit comfortably under GitHub Pages' 1 GB deployment limit while loading quickly on mobile devices:

| Requirement | Standard | Enforced Bounds |
| --- | --- | --- |
| Container format | **Lossy WebP (`.webp`)** (canonical) | `.webp` (or `.jpg`); lowercase extension |
| Dimensions | **`640 × 480` px** | 4:3 landscape (`480×360` to `1280×960`, ratio `1.333 ± 0.05`) |
| File size | **Target `20–45 KB`** (quality `78–82`, `method=6`) | Strict ceiling: **`81,920` bytes (80 KB)** |
| Color & metadata | sRGB, zero EXIF/XMP/GPS/ICC bloat | Must pass binary WebP/JPEG header parsing |
| Path rules | `<core-slug>/<recipe-id>.webp` | Lowercase ASCII `[a-z0-9-]`, single `/`, max 160 chars, no `..` |

## Visual Art Direction

- **Subject:** Depict the finished, ready-to-eat dish accurately reflecting the recipe's title, category (breakfast bowl/plate, lunch bowl/salad/soup, dinner entrée, smoothie glass, or juice glass), visible key ingredients, and garnishes.
- **Composition:** Natural 45-degree editorial tabletop angle (or overhead flat-lay for bowls/salads), centered plated dish occupying ~65–75% of the 4:3 frame, simple stoneware/ceramic dishware or clear glass on warm linen, pale oak, or matte stone surface.
- **Lighting & tone:** Soft natural daylight, warm appetizing editorial food photography matching *The Parkinson's Cookbook* palette (muted sage, warm cream, wood, natural produce colors).
- **Exclusions:** No baked-in text, labels, watermarks, logos, borders, hands, utensils obscuring the dish, or raw unprepped ingredients standing in for a cooked dish.

## Graceful Fallback & Validation

- Recipes without an image yet omit `"image"` (or leave it empty) and render a clean 4:3 reserved placeholder frame in the UI with zero `404` requests.
- Once an image is placed at `<core-slug>/<recipe-id>.webp`, `recipes.embed` automatically validates and binds it into `recipes.json`, and `web/build.ps1` / `scripts/bootstrap.sh` stage it into `<web-out>/recipes/images/`.
- If `"image"` is written explicitly in `recipes/<core-slug>.json`, the referenced file **must** exist and pass validation or the build will fail.
- Validate any batch before committing with:
  ```powershell
  ./scripts/bootstrap.ps1 -RunTests
  ```
