# Shared Food Experiment Recipe Collection

This directory is the common recipe store for `1000_see_what_sticks_food` and Parkinson's Oracle. Each JSON file under `recipes/` follows the `parkinsons-oracle-recipes-1` schema and deserializes directly into `TRecipeCatalog` / `TRecipe` in `experiments/tools/parkinsons-oracle/parkinsonsoracle.recipes.pas`.

## Schema (`parkinsons-oracle-recipes-1`)

```json
{
  "schema": "parkinsons-oracle-recipes-1",
  "recipes": [
    {
      "id": "unique-recipe-slug",
      "title": "Human-readable recipe title",
      "core_ingredient": "celery stalk",
      "category": "breakfast | lunch | dinner | smoothies | juices",
      "effort": "low | medium | high",
      "prep_minutes": 10,
      "cook_minutes": 6,
      "servings": 2,
      "summary": "Short description of the dish.",
      "image": "celery-stalk/unique-recipe-slug.webp",
      "image_alt": "Finished bowl of the plated dish described visually.",
      "ingredients": ["celery stalk", "black pepper", "onion"],
      "ingredient_details": [
        {
          "key": "celery stalk",
          "amount": 2,
          "unit": "stalks",
          "item": "celery stalk",
          "note": "finely diced"
        }
      ],
      "equipment": ["Medium skillet", "Cutting board", "Chef's knife"],
      "steps": ["Step 1", "Step 2", "Step 3"],
      "tips": ["Helpful preparation or storage tip."],
      "tags": ["savory", "quick"]
    }
  ]
}
```

### Field Notes

- `core_ingredient` is normalized (`NormalizeRecipeIngredient`) and directly queryable via `TRecipe.HasCoreIngredient` and `TRecipeCatalog.QueryByCoreIngredient`.
- `ingredients` stores normalized ingredient names used by the WFC constraint solver and multi-ingredient filtering.
- `cook_minutes`, `image`, `image_alt`, `ingredient_details`, `equipment`, and `tips` are optional in JSON for backward compatibility and power the full recipe view (serving scaler, printable sheet, ingredient checklist, cook mode, finished-dish photo frame, and kitchen tips).
- `image` uses the canonical relative path `<core-slug>/<recipe-id>.webp` (or `.jpg`) stored under [`images/`](images/README.md) and served at `recipes/images/<image>`. If omitted in JSON, `recipes.embed` automatically discovers and validates matching files under `images/<core-slug>/<recipe-id>.webp`. See [`images/README.md`](images/README.md) for dimensions, size caps, and visual style standards.
- Inside `ingredient_details`, numeric `amount` values scale cleanly into kitchen fractions (`1/4`, `1/2`, `1 1/2`, etc.); unmeasured seasonings can omit `amount` and supply `amount_text` (for example `"to taste"` or `"1 pinch"`).

## Current Coverage

The catalog contains **6,470 low- to medium-effort recipes** across **129 ingredients** with a "May ease" lean in the seven food experiment rounds. Each entry includes measured ingredients, cook time, equipment, steps, and tips.

Cold-pressed flaxseed oil, ground ginger, dried sweet basil, and roasted asparagus each have five recipes that use the preparation in the Round 1 claim, one for each of breakfast, lunch, dinner, smoothies, and juices. These four collections contain 55 recipes each. The other 125 collections contain 50 each.

- **Fruits (21 files, 1,050 recipes — 10 each across Breakfast, Lunch, Dinner, Smoothies, Juices):** `apple.json`, `apricot.json`, `banana.json`, `blackberry.json`, `blueberry.json`, `cantaloupe.json`, `cherry.json`, `cranberry.json`, `date.json`, `fig.json`, `grape.json`, `kiwi-fruit.json`, `lemon.json`, `mango.json`, `orange.json`, `papaya.json`, `plum.json`, `pomegranate-arils.json`, `raspberry.json`, `strawberry.json`, `tomato.json`
- **Vegetables & Mushrooms (23 files, 1,155 recipes):**
  - **5-category (12 files, 600 recipes — 10 per category):** `arugula.json`, `beetroot.json`, `bell-pepper.json`, `broccoli.json`, `butternut-squash.json`, `carrot.json`, `celery-leaf.json`, `celery-stalk.json`, `cucumber.json`, `kale.json`, `romaine-lettuce.json`, `sweet-potato.json`
  - **Roasted asparagus (1 file, 55 recipes — 17 Breakfast, 17 Lunch, 19 Dinner, 1 Smoothie, 1 Juice):** `asparagus.json`
  - **Savory meal-only (10 files, 500 recipes — 16 Breakfast, 16 Lunch, 18 Dinner per file):** `artichoke.json`, `brussels-sprouts.json`, `button-mushroom.json`, `eggplant.json`, `garlic.json`, `leek.json`, `okra.json`, `onion.json`, `oyster-mushroom.json`, `shiitake-mushroom.json`
- **Nuts, Seeds, Whole Grains & Breads (19 files, 950 recipes):**
  - **5-category (18 files, 900 recipes — 10 per category):** `almond.json`, `barley.json`, `brazil-nut.json`, `brown-rice.json`, `buckwheat-groats.json`, `cashew.json`, `chia-seed.json`, `flaxseed.json`, `hemp-hearts.json`, `macadamia-nut.json`, `millet.json`, `oats.json`, `peanut.json`, `pecan.json`, `pistachio.json`, `pumpkin-seed.json`, `sesame-seed.json`, `walnut.json`
  - **Savory meal-only (1 file, 50 recipes — 16 Breakfast, 16 Lunch, 18 Dinner):** `rye-bread.json`
- **Brews, Fermented Dairy & Dark Chocolate (8 files, 400 recipes — 10 per category):** `black-tea.json`, `chamomile.json`, `coffee.json`, `dark-chocolate.json`, `green-tea.json`, `kefir.json`, `rooibos.json`, `yogurt.json`
- **Culinary Oils (10 files, 505 recipes — 11 per category for flaxseed oil, 10 for other oils):** `almond-oil.json`, `flaxseed-oil.json`, `hempseed-oil.json`, `olive-oil.json`, `pumpkin-seed-oil.json`, `rice-bran-oil.json`, `safflower-oil.json`, `sesame-oil.json`, `sunflower-oil.json`, `walnut-oil.json`
- **Proteins & Legumes (12 files, 600 recipes — 16 Breakfast, 16 Lunch, 18 Dinner; smoothies and juices intentionally omitted):** `beef.json`, `chicken.json`, `chickpeas.json`, `clams.json`, `edamame.json`, `fava-beans.json`, `lamb.json`, `mackerel.json`, `mussels.json`, `oysters.json`, `salmon.json`, `tuna.json`
- **Herbs (16 files, 805 recipes — 11 per category for basil, 10 for other herbs):** `basil.json`, `bay-leaf.json`, `cilantro.json`, `culinary-lavender.json`, `curry-leaf.json`, `dill-weed.json`, `lemon-balm.json`, `marjoram.json`, `peppermint.json`, `rosemary.json`, `sage.json`, `shiso.json`, `spearmint.json`, `summer-savory.json`, `tarragon.json`, `thyme.json`
- **Spices & Culinary Seeds (20 files, 1,005 recipes — 11 per category for ginger, 10 for other spices and seeds):** `anise-seed.json`, `annatto.json`, `black-pepper.json`, `caraway.json`, `cayenne-pepper.json`, `celery-seed.json`, `cinnamon.json`, `clove.json`, `coriander-seed.json`, `cumin.json`, `dill-seed.json`, `fennel-seed.json`, `fenugreek-seed.json`, `ginger.json`, `nigella-seed.json`, `saffron.json`, `sichuan-pepper.json`, `sumac.json`, `turmeric.json`, `vanilla.json`
