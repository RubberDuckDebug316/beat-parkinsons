{ Copyright (c) 2026 beat-parkinsons contributors. All rights reserved. }
program NewsTests;

{$mode delphi}{$H+}{$codepage utf8}

uses
  SysUtils, StrUtils, parkinsonsoracle.recipes, parkinsonsoracle.news;

var
  GChecks: Integer = 0;

procedure Check(ACondition: Boolean; const AMessage: String);
begin
  if not ACondition then
    raise Exception.Create('FAIL: ' + AMessage);
  Inc(GChecks);
end;

procedure Run;
var
  LRepo: String;
  LNewsDir: String;
  LRecipesDir: String;
  LTokens: TNewsInlineTokens;
  LMentioned: TNewsStrings;
  LBlocks: TNewsBlocks;
  LHtml: String;
  LCatalog: TNewsCatalog;
  LRoundTrip: TNewsCatalog;
  LRecipes: TRecipeCatalog;
  LJson: String;
  LIndex: Integer;
  LRecIdx: Integer;
  LRefIdx: Integer;
  LArticle: TNewsArticle;
  LArchivePath: String;
  LSelected: TRecipeArray;
  LAllIngs: TNewsStrings;
  LFixture: TNewsArticle;
  LHasBlackTea, LRejected: Boolean;
begin
  LRepo := '.';
  if ParamCount >= 1 then
    LRepo := ParamStr(1);
  LRepo := IncludeTrailingPathDelimiter(ExpandFileName(LRepo));
  LNewsDir := LRepo + 'news' + PathDelim + 'articles';
  LRecipesDir := LRepo + 'experiments' + PathDelim +
    '1000_see_what_sticks_food_all_recipes' + PathDelim + 'recipes';

  // 1. Slug, date, and RFC-822 formatting checks.
  Check(NormalizeNewsSlug('Hello, World! 2026') = 'hello-world-2026', 'NormalizeNewsSlug strips punctuation.');
  Check(IsValidNewsDate('2026-11-29'), 'IsValidNewsDate accepts valid ISO date.');
  Check(not IsValidNewsDate('2026-02-30'), 'IsValidNewsDate rejects invalid calendar date.');
  Check(not IsValidNewsDate('11/29/2026'), 'IsValidNewsDate rejects non-ISO date.');
  Check(FormatNewsDisplayDate('2026-11-29') = 'November 29, 2026', 'FormatNewsDisplayDate formats readable date.');
  Check(FormatNewsRfc822Date('2026-11-29') = 'Sun, 29 Nov 2026 12:00:00 GMT',
    'FormatNewsRfc822Date formats RSS pubDate.');

  // 2. Reusable inline ingredient reference parser checks.
  LTokens := ParseNewsInlineTokens(
    'Stir [[extra-virgin olive oil|olive oil]], [[walnuts]], and [[ingredient:ground turmeric|warm turmeric]] with **bold** care and [PubMed](https://pubmed.ncbi.nlm.nih.gov/42992162/).');
  Check(Length(LTokens) = 11, 'Inline parser yields expected token count (' + IntToStr(Length(LTokens)) + ').');
  Check((LTokens[1].Kind = nikIngredient) and (LTokens[1].Target = 'olive oil') and
    (LTokens[1].Text = 'olive oil'), 'Pipe syntax normalizes canonical ingredient and preserves display text.');
  Check((LTokens[3].Kind = nikIngredient) and (LTokens[3].Target = 'walnut') and
    (LTokens[3].Text = 'walnuts'), 'Bare ingredient syntax normalizes plural alias.');
  Check((LTokens[5].Kind = nikIngredient) and (LTokens[5].Target = 'turmeric') and
    (LTokens[5].Text = 'warm turmeric'), 'Explicit ingredient: prefix normalizes alias.');
  Check((LTokens[7].Kind = nikBold) and (LTokens[7].Text = 'bold'), 'Bold token parsed.');
  Check((LTokens[9].Kind = nikLink) and (LTokens[9].Text = 'PubMed') and
    (LTokens[9].Target = 'https://pubmed.ncbi.nlm.nih.gov/42992162/'), 'Markdown HTTPS link parsed.');

  LMentioned := ExtractMentionedIngredients(
    'Try [[walnuts]] with [[walnut|toasted walnuts]] and [[ingredient:black pepper]].');
  Check(Length(LMentioned) = 2, 'ExtractMentionedIngredients deduplicates canonical names.');
  Check((LMentioned[0] = 'walnut') and (LMentioned[1] = 'black pepper'),
    'ExtractMentionedIngredients preserves appearance order.');

  // 3. Block parser & static SEO HTML renderer checks.
  LBlocks := ParseNewsMarkdownBlocks(
    '## Kitchen Summary' + #10 + #10 +
    'Add [[olive oil]] daily.' + #10 + #10 +
    '- First tip with [[walnut]]' + #10 +
    '- Second tip' + #10 + #10 +
    '> Food supports care plans without replacing medication.');
  Check(Length(LBlocks) = 4, 'Markdown block parser identifies heading, paragraph, list, quote.');
  Check(LBlocks[0].Kind = nbkHeading2, 'First block is h2.');
  Check(LBlocks[2].Kind = nbkBulletList, 'Third block is bullet list.');
  Check(Length(LBlocks[2].Items) = 2, 'Bullet list captures both items.');
  Check(LBlocks[3].Kind = nbkQuote, 'Fourth block is quote.');

  LHtml := RenderNewsMarkdownToStaticHtml('Pair [[turmeric]] with [[black pepper]].', '../../');
  Check(Pos('data-ingredient="turmeric"', LHtml) > 0, 'Static HTML emits data-ingredient attribute.');
  Check(Pos('href="../../?ingredient=black%20pepper"', LHtml) > 0,
    'Static HTML emits encoded fallback ingredient link.');

  // 4. Repository news articles & cross-validation against recipe store and archive files.
  LCatalog := TNewsCatalog.Create;
  LRecipes := TRecipeCatalog.Create;
  try
    LCatalog.LoadFromDirectory(LNewsDir);
    LRecipes.LoadFromDirectory(LRecipesDir);
    Check(LCatalog.Count >= 2, 'News catalog loads at least two published articles.');
    for LIndex := 0 to LCatalog.Count - 1 do
    begin
      LArticle := LCatalog[LIndex];
      Check(LArticle.Slug <> '', 'Article has non-empty slug.');
      Check(LArticle.Title <> '', 'Article ' + LArticle.Slug + ' has title.');
      Check(LArticle.Subtitle <> '', 'Article ' + LArticle.Slug + ' has subtitle.');
      Check(LArticle.Author = 'beat-parkinsons',
        'Article ' + LArticle.Slug + ' uses beat-parkinsons author.');
      Check(StartsText('https://github.com/', LArticle.AuthorUrl),
        'Article ' + LArticle.Slug + ' links author to repository URL.');
      Check(IsValidNewsDate(LArticle.Published),
        'Article ' + LArticle.Slug + ' has valid published date.');
      Check(Length(LArticle.Takeaways) >= 3,
        'Article ' + LArticle.Slug + ' includes caregiver takeaways.');
      Check((Length(LArticle.RelatedRecipes) >= 1) and (Length(LArticle.RelatedRecipes) <= 4),
        'Article ' + LArticle.Slug + ' links 1-4 related recipes.');
      for LRecIdx := 0 to High(LArticle.RelatedRecipes) do
        Check(LRecipes.FindById(LArticle.RelatedRecipes[LRecIdx]) <> nil,
          'Article ' + LArticle.Slug + ' related recipe exists: ' + LArticle.RelatedRecipes[LRecIdx]);
      Check(Length(LArticle.MentionedIngredients) >= 1,
        'Article ' + LArticle.Slug + ' uses reusable [[ingredient]] references.');
      Check(Length(LArticle.References) >= 2,
        'Article ' + LArticle.Slug + ' cites structured references.');
      for LRefIdx := 0 to High(LArticle.References) do
      begin
        Check(LArticle.References[LRefIdx].Citation <> '',
          'Article ' + LArticle.Slug + ' reference has citation text.');
        if LArticle.References[LRefIdx].ArchivePath <> '' then
        begin
          LArchivePath := LRepo + StringReplace(LArticle.References[LRefIdx].ArchivePath, '/', PathDelim, [rfReplaceAll]);
          Check(FileExists(LArchivePath),
            'Article ' + LArticle.Slug + ' archive reference exists: ' + LArticle.References[LRefIdx].ArchivePath);
        end;
      end;
    end;

    // A symptom-linked article may curate one recipe without generic padding.
    LArticle := LCatalog.FindBySlug('magnetic-stimulation-freezing-of-gait-small-trial');
    Check(LArticle <> nil, 'Freezing-of-gait digest is present.');
    Check((Length(LArticle.RelatedRecipes) = 1) and
      (LArticle.RelatedRecipes[0] = 'black-tea-juice-lemon-mint-iced-cooler'),
      'Freezing digest curates only the MCP-linked black tea cooler.');
    LAllIngs := LArticle.AllIngredients;
    Check((Length(LAllIngs) = 1) and (LAllIngs[0] = 'black tea'),
      'Freezing digest has only the black tea ingredient linkage.');
    Check((Length(LArticle.MentionedIngredients) = 1) and
      (LArticle.MentionedIngredients[0] = 'black tea'),
      'Freezing digest body and takeaways contain no generic ingredient mentions.');
    LSelected := ResolveNewsRelatedRecipes(LArticle, LRecipes);
    Check((Length(LSelected) = 1) and
      (LSelected[0].Id = 'black-tea-juice-lemon-mint-iced-cooler'),
      'Reader recipe selection contains exactly the one curated recipe.');
    LHasBlackTea := False;
    for LRecIdx := 0 to High(LSelected[0].Ingredients) do
      if LSelected[0].Ingredients[LRecIdx] = 'black tea' then
        LHasBlackTea := True;
    Check(LHasBlackTea, 'The selected catalog recipe actually contains black tea.');

    LFixture := LArticle.Clone;
    try
      SetLength(LAllIngs, 2);
      LAllIngs[0] := 'black tea';
      LAllIngs[1] := 'oats';
      LFixture.FeaturedIngredients := LAllIngs;
      LSelected := ResolveNewsRelatedRecipes(LFixture, LRecipes);
      Check((Length(LSelected) = 1) and
        (LSelected[0].Id = 'black-tea-juice-lemon-mint-iced-cooler'),
        'Explicit selection is not padded by generic ingredient fallbacks.');

      LFixture.RelatedRecipes := nil;
      LSelected := ResolveNewsRelatedRecipes(LFixture, LRecipes);
      Check(Length(LSelected) = 2,
        'Articles without curated IDs retain legacy ingredient matching.');

      SetLength(LAllIngs, 1);
      LAllIngs[0] := 'missing-recipe-id';
      LFixture.RelatedRecipes := LAllIngs;
      LRejected := False;
      try
        LSelected := ResolveNewsRelatedRecipes(LFixture, LRecipes);
      except
        on E: EConvertError do
          LRejected := True;
      end;
      Check(LRejected, 'Unknown explicit recipe IDs are rejected instead of replaced.');
    finally
      LFixture.Free;
    end;

    // 5. JSON round-trip check.
    LJson := LCatalog.ToJSONString(False);
    LRoundTrip := TNewsCatalog.Create;
    try
      LRoundTrip.LoadFromJSONString(LJson);
      Check(LRoundTrip.Count = LCatalog.Count, 'News JSON round-trip preserves article count.');
      Check(LRoundTrip[0].Slug = LCatalog[0].Slug, 'News JSON round-trip preserves ordering.');
      Check(Length(LRoundTrip[0].References) = Length(LCatalog[0].References),
        'News JSON round-trip preserves references.');
      Check(Length(LRoundTrip[0].RelatedRecipes) = Length(LCatalog[0].RelatedRecipes),
        'News JSON round-trip preserves related recipes.');
    finally
      LRoundTrip.Free;
    end;

    WriteLn(GChecks, ' news model, ingredient reference, and SEO checks passed.');
  finally
    LRecipes.Free;
    LCatalog.Free;
  end;
end;

begin
  SetMultiByteConversionCodePage(CP_UTF8);
  try
    Run;
  except
    on LException: Exception do
    begin
      WriteLn(StdErr, LException.Message);
      Halt(1);
    end;
  end;
end.
