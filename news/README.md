# Beat Parkinson’s News & Caregiver Research Digests

This folder holds editorial **News** articles authored by `beat-parkinsons` for **The Parkinson’s Cookbook** (`https://parkinsonscookbook.com/news/`). It is intentionally separate from the archival `research/` publication store so primary studies, clinical registries, and cultural records remain untouched while plain-language caregiver summaries can draw from them transparently.

## Authoring Format (`news/articles/*.md`)

Each Markdown article under `news/articles/` starts with `---` frontmatter followed by standard Markdown headings (`##`, `###`), paragraphs, bullet/numbered lists, blockquotes, and a `## References` section:

```markdown
---
slug: url-friendly-article-slug
title: Clear, Caregiver-Focused Headline
subtitle: Short deck explaining the study and why it matters in the kitchen.
published: 2026-11-29
updated: 2026-11-29
author: beat-parkinsons
author_url: https://github.com/mr-highball/beat-parkinsons
category: Clinical Trial Digest
reading_minutes: 6
summary: One-to-two sentence search/social summary.
tags: mediterranean-diet, caregivers, gut-brain-axis
related_recipes:
- walnut-breakfast-creamy-walnut-butter-banana-cinnamon-oats
- kale-lunch-massaged-lacinato-kale-apple-celery-walnut-salad
featured_ingredients: olive oil, walnut, salmon, oats
takeaways:
- Plain-language takeaway for caregivers with optional [[olive oil]] references.
---

Article body...

## References
1. Author(s). Study Title. Journal. Publication Date. | PMID: 12345678 · DOI: 10.xxxx/xxxx | https://pubmed.ncbi.nlm.nih.gov/12345678/ | research/2025-2029/Source-Text/Example.txt
```

## Reusable Ingredient References

Mention any food, herb, spice, or culinary oil using double square brackets:

- `[[olive oil]]` — renders an interactive inline ingredient chip linked to canonical `olive oil`.
- `[[walnut|toasted walnuts]]` — displays `toasted walnuts` while linking to canonical `walnut`.
- `[[ingredient:ground turmeric|warm turmeric]]` — optional explicit `ingredient:` prefix; aliases normalize automatically through `NormalizeRecipeIngredient` in [parkinsonsoracle.recipes.pas](../experiments/tools/parkinsons-oracle/parkinsonsoracle.recipes.pas).

When rendered on the site, hovering over any referenced ingredient opens a quick-consideration floating popover (evidence lean, possible symptom easing, caution notes, and cookbook recipe count), and clicking opens a full interactive floating modal linking straight to the ingredient’s research record and recipes.

## Automated Build, Validation & Crawler SEO

You never need to manually edit `sitemap.xml`, `robots.txt`, or RSS feeds. Every local web build (`experiments/tools/parkinsons-oracle/web/build.ps1`), static Pages build (`experiments/tools/parkinsons-oracle/build-pages.ps1`), and GitHub Actions deploy (`.github/workflows/pages.yml`) automatically runs `news.embed.lpr` and `news.tests.lpr` to:

1. Validate frontmatter, dates, `related_recipes` IDs against the shared recipe catalog, and `archive_path` references against `research/`.
2. Emit `news.json` for the interactive Nyx/`pas2js` web app.
3. Generate semantic, crawler-indexable static HTML pages (`/news/index.html` and `/news/<slug>/index.html`) with OpenGraph tags, Twitter Cards, and Schema.org `NewsArticle` JSON-LD.
4. Regenerate `sitemap.xml`, `robots.txt`, and `news/feed.xml` (RSS 2.0) automatically on every deploy.
