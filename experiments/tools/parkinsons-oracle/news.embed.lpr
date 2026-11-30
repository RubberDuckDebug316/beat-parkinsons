{ Copyright (c) 2026 beat-parkinsons contributors. All rights reserved. }
program OracleNewsExport;

{$mode delphi}{$H+}{$codepage utf8}

uses
  SysUtils, StrUtils, Classes, fpjson, parkinsonsoracle.compat,
  parkinsonsoracle.recipes, parkinsonsoracle.news;

procedure SaveUtf8File(const AFilePath, AContent: String);
var
  LDir: String;
  LStream: TStringStream;
begin
  LDir := ExtractFileDir(AFilePath);
  if (LDir <> '') and not DirectoryExists(LDir) then
    ForceDirectories(LDir);
  LStream := TStringStream.Create(UTF8String(AContent));
  try
    LStream.SaveToFile(AFilePath);
  finally
    LStream.Free;
  end;
end;

function SafeJsonLd(AObj: TJSONObject): String;
begin
  Result := StringReplace(AObj.AsJSON, '</', '<\/', [rfReplaceAll]);
end;

function CleanOrigin(const AOrigin: String): String;
begin
  Result := Trim(AOrigin);
  if Result = '' then
    Result := CDefaultSiteOrigin;
  while (Length(Result) > 0) and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
end;

function BuildCloudflareSnippet: String;
begin
  Result :=
    '  <script>' + #10 +
    '    if (location.protocol === ''https:'' && (location.hostname === ''parkinsonscookbook.com'' || location.hostname === ''www.parkinsonscookbook.com'')) {' + #10 +
    '      const beacon = document.createElement(''script'');' + #10 +
    '      beacon.type = ''module'';' + #10 +
    '      beacon.src = ''https://static.cloudflareinsights.com/beacon.min.js'';' + #10 +
    '      beacon.setAttribute(''data-cf-beacon'', ''{"token": "a2ab227e1ff0475183dfc4a234afc6d8"}'');' + #10 +
    '      document.body.appendChild(beacon);' + #10 +
    '    }' + #10 +
    '  </script>' + #10;
end;

function BuildRobotsTxt(const ASiteOrigin: String): String;
begin
  Result :=
    'User-agent: *' + #10 +
    'Allow: /' + #10 +
    #10 +
    'Sitemap: ' + ASiteOrigin + '/sitemap.xml' + #10;
end;

function BuildSitemapXml(ACatalog: TNewsCatalog; const ASiteOrigin: String): String;
var
  LIndex: Integer;
  LArticle: TNewsArticle;
  LLatest: String;
begin
  LLatest := ACatalog.LatestDate;
  Result :=
    '<?xml version="1.0" encoding="UTF-8"?>' + #10 +
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">' + #10 +
    '  <url>' + #10 +
    '    <loc>' + EscapeXmlText(ASiteOrigin + '/') + '</loc>' + #10;
  if LLatest <> '' then
    Result := Result + '    <lastmod>' + EscapeXmlText(LLatest) + '</lastmod>' + #10;
  Result := Result +
    '    <changefreq>weekly</changefreq>' + #10 +
    '    <priority>1.0</priority>' + #10 +
    '  </url>' + #10 +
    '  <url>' + #10 +
    '    <loc>' + EscapeXmlText(ASiteOrigin + '/news/') + '</loc>' + #10;
  if LLatest <> '' then
    Result := Result + '    <lastmod>' + EscapeXmlText(LLatest) + '</lastmod>' + #10;
  Result := Result +
    '    <changefreq>weekly</changefreq>' + #10 +
    '    <priority>0.9</priority>' + #10 +
    '  </url>' + #10;
  for LIndex := 0 to ACatalog.Count - 1 do
  begin
    LArticle := ACatalog[LIndex];
    Result := Result +
      '  <url>' + #10 +
      '    <loc>' + EscapeXmlText(ASiteOrigin + '/news/' + LArticle.Slug + '/') + '</loc>' + #10 +
      '    <lastmod>' + EscapeXmlText(LArticle.EffectiveUpdated) + '</lastmod>' + #10 +
      '    <changefreq>monthly</changefreq>' + #10 +
      '    <priority>0.8</priority>' + #10 +
      '  </url>' + #10;
  end;
  Result := Result + '</urlset>' + #10;
end;

function BuildRssFeedXml(ACatalog: TNewsCatalog; const ASiteOrigin: String): String;
var
  LIndex: Integer;
  LArticle: TNewsArticle;
  LLink: String;
  LPubRfc: String;
  LLatestRfc: String;
begin
  LLatestRfc := FormatNewsRfc822Date(ACatalog.LatestDate);
  Result :=
    '<?xml version="1.0" encoding="UTF-8"?>' + #10 +
    '<rss version="2.0" xmlns:atom="http://www.w3.org/2005/Atom">' + #10 +
    '  <channel>' + #10 +
    '    <title>The Parkinson&#x2019;s Cookbook &#x2014; News &amp; Caregiver Research Digests</title>' + #10 +
    '    <link>' + EscapeXmlText(ASiteOrigin + '/news/') + '</link>' + #10 +
    '    <atom:link href="' + EscapeXmlText(ASiteOrigin + '/news/feed.xml') +
      '" rel="self" type="application/rss+xml" />' + #10 +
    '    <description>Plain-language caregiver digests of recent Parkinson&#x2019;s nutrition studies, paired with practical food-first recipes and transparent references.</description>' + #10 +
    '    <language>en-us</language>' + #10;
  if LLatestRfc <> '' then
    Result := Result + '    <lastBuildDate>' + EscapeXmlText(LLatestRfc) + '</lastBuildDate>' + #10;
  for LIndex := 0 to ACatalog.Count - 1 do
  begin
    LArticle := ACatalog[LIndex];
    LLink := ASiteOrigin + '/news/' + LArticle.Slug + '/';
    LPubRfc := FormatNewsRfc822Date(LArticle.Published);
    Result := Result +
      '    <item>' + #10 +
      '      <title>' + EscapeXmlText(LArticle.Title) + '</title>' + #10 +
      '      <link>' + EscapeXmlText(LLink) + '</link>' + #10 +
      '      <guid isPermaLink="true">' + EscapeXmlText(LLink) + '</guid>' + #10;
    if LPubRfc <> '' then
      Result := Result + '      <pubDate>' + EscapeXmlText(LPubRfc) + '</pubDate>' + #10;
    Result := Result +
      '      <category>' + EscapeXmlText(LArticle.Category) + '</category>' + #10 +
      '      <description>' + EscapeXmlText(LArticle.Summary) + '</description>' + #10 +
      '    </item>' + #10;
  end;
  Result := Result +
    '  </channel>' + #10 +
    '</rss>' + #10;
end;

function BuildNewsIndexHtml(ACatalog: TNewsCatalog; const ASiteOrigin, ARevision: String): String;
var
  LIndex: Integer;
  LArticle: TNewsArticle;
  LCanonical: String;
  LDescription: String;
  LJsonLd: TJSONObject;
  LBlogPosts: TJSONArray;
  LPost: TJSONObject;
  LAuthorObj: TJSONObject;
  LCards: String;
  LRevMeta: String;
begin
  LCanonical := ASiteOrigin + '/news/';
  LDescription := 'Plain-language digests of recent Parkinson''s nutrition research written for caregivers and families, paired with everyday recipes and verified references.';
  LJsonLd := TJSONObject.Create;
  try
    LJsonLd.Add('@context', 'https://schema.org');
    LJsonLd.Add('@type', 'CollectionPage');
    LJsonLd.Add('name', 'News & Caregiver Research Digests - The Parkinson''s Cookbook');
    LJsonLd.Add('description', LDescription);
    LJsonLd.Add('url', LCanonical);
    LBlogPosts := TJSONArray.Create;
    for LIndex := 0 to ACatalog.Count - 1 do
    begin
      LArticle := ACatalog[LIndex];
      LPost := TJSONObject.Create;
      LPost.Add('@type', 'NewsArticle');
      LPost.Add('headline', LArticle.Title);
      LPost.Add('description', LArticle.Summary);
      LPost.Add('datePublished', LArticle.Published);
      LPost.Add('dateModified', LArticle.EffectiveUpdated);
      LPost.Add('url', ASiteOrigin + '/news/' + LArticle.Slug + '/');
      LAuthorObj := TJSONObject.Create;
      LAuthorObj.Add('@type', 'Organization');
      LAuthorObj.Add('name', LArticle.Author);
      LAuthorObj.Add('url', LArticle.AuthorUrl);
      LPost.Add('author', LAuthorObj);
      LBlogPosts.Add(LPost);
    end;
    LJsonLd.Add('hasPart', LBlogPosts);

    LCards := '';
    for LIndex := 0 to ACatalog.Count - 1 do
    begin
      LArticle := ACatalog[LIndex];
      LCards := LCards +
        '      <article class="news-static-card">' + #10 +
        '        <p class="news-static-meta">' + EscapeHtmlText(LArticle.Category) +
          ' &middot; <time datetime="' + EscapeHtmlText(LArticle.Published) + '">' +
          EscapeHtmlText(FormatNewsDisplayDate(LArticle.Published)) + '</time>' +
          ' &middot; ' + IntToStr(LArticle.ReadingMinutes) + ' min read</p>' + #10 +
        '        <h2><a href="' + EscapeHtmlText(LArticle.Slug) + '/">' +
          EscapeHtmlText(LArticle.Title) + '</a></h2>' + #10 +
        '        <p>' + EscapeHtmlText(LArticle.Summary) + '</p>' + #10 +
        '        <p class="news-static-byline">By <a href="' + EscapeHtmlText(LArticle.AuthorUrl) +
          '" target="_blank" rel="noopener">' + EscapeHtmlText(LArticle.Author) + '</a></p>' + #10 +
        '      </article>' + #10;
    end;

    LRevMeta := '';
    if ARevision <> '' then
      LRevMeta := '  <meta name="oracle-revision" content="' + EscapeHtmlText(ARevision) + '">' + #10;

    Result :=
      '<!doctype html>' + #10 +
      '<html lang="en">' + #10 +
      '<head>' + #10 +
      '  <meta charset="utf-8">' + #10 +
      '  <meta name="viewport" content="width=device-width, initial-scale=1">' + #10 +
      '  <meta name="color-scheme" content="light">' + #10 +
      LRevMeta +
      '  <meta name="oracle-base" content="../">' + #10 +
      '  <meta name="oracle-route" content="news">' + #10 +
      '  <title>News &amp; Caregiver Research Digests &middot; The Parkinson&rsquo;s Cookbook</title>' + #10 +
      '  <meta name="description" content="' + EscapeHtmlText(LDescription) + '">' + #10 +
      '  <link rel="canonical" href="' + EscapeHtmlText(LCanonical) + '">' + #10 +
      '  <link rel="alternate" type="application/rss+xml" title="The Parkinson&rsquo;s Cookbook News" href="feed.xml">' + #10 +
      '  <meta property="og:type" content="website">' + #10 +
      '  <meta property="og:site_name" content="The Parkinson&rsquo;s Cookbook">' + #10 +
      '  <meta property="og:title" content="News &amp; Caregiver Research Digests &middot; The Parkinson&rsquo;s Cookbook">' + #10 +
      '  <meta property="og:description" content="' + EscapeHtmlText(LDescription) + '">' + #10 +
      '  <meta property="og:url" content="' + EscapeHtmlText(LCanonical) + '">' + #10 +
      '  <meta name="twitter:card" content="summary">' + #10 +
      '  <meta name="twitter:title" content="News &amp; Caregiver Research Digests &middot; The Parkinson&rsquo;s Cookbook">' + #10 +
      '  <meta name="twitter:description" content="' + EscapeHtmlText(LDescription) + '">' + #10 +
      '  <script type="application/ld+json">' + SafeJsonLd(LJsonLd) + '</script>' + #10 +
      '  <link rel="icon" href="data:,">' + #10 +
      '  <link rel="stylesheet" href="../oracle.css">' + #10 +
      '  <script src="../rtl.js" defer></script>' + #10 +
      '  <script src="../app.js" defer></script>' + #10 +
      '</head>' + #10 +
      '<body>' + #10 +
      '  <main id="oracle">' + #10 +
      '    <section class="news-static-shell">' + #10 +
      '      <nav class="news-static-nav"><a href="../">The Parkinson&rsquo;s Cookbook</a> &middot; <strong>News</strong> &middot; <a href="feed.xml">RSS Feed</a></nav>' + #10 +
      '      <h1>News &amp; Caregiver Research Digests</h1>' + #10 +
      '      <p>' + EscapeHtmlText(LDescription) + '</p>' + #10 +
      LCards +
      '    </section>' + #10 +
      '  </main>' + #10 +
      '  <noscript>JavaScript enhances ingredient hover notes and interactive recipe cards. Full article text and references remain readable above.</noscript>' + #10 +
      '  <script>window.addEventListener(''DOMContentLoaded'', function () { rtl.run(); });</script>' + #10 +
      BuildCloudflareSnippet +
      '</body>' + #10 +
      '</html>' + #10;
  finally
    LJsonLd.Free;
  end;
end;

function BuildArticleHtml(AArticle: TNewsArticle; ARecipes: TRecipeCatalog;
  const ASiteOrigin, ARevision, ARepoUrl: String): String;
var
  LCanonical: String;
  LJsonLd: TJSONObject;
  LAuthorObj: TJSONObject;
  LPubObj: TJSONObject;
  LMainEntity: TJSONObject;
  LKeywords: String;
  LIndex: Integer;
  LTags: TNewsStrings;
  LTakeawaysHtml: String;
  LRecipesHtml: String;
  LRefsHtml: String;
  LRecipe: TRecipe;
  LRef: TNewsReference;
  LRevMeta: String;
  LArchiveHref: String;
begin
  LCanonical := ASiteOrigin + '/news/' + AArticle.Slug + '/';
  LKeywords := '';
  LTags := AArticle.Tags;
  for LIndex := 0 to High(LTags) do
  begin
    if LIndex > 0 then
      LKeywords := LKeywords + ', ';
    LKeywords := LKeywords + LTags[LIndex];
  end;

  LJsonLd := TJSONObject.Create;
  try
    LJsonLd.Add('@context', 'https://schema.org');
    LJsonLd.Add('@type', 'NewsArticle');
    LJsonLd.Add('headline', AArticle.Title);
    LJsonLd.Add('description', AArticle.Summary);
    LJsonLd.Add('datePublished', AArticle.Published);
    LJsonLd.Add('dateModified', AArticle.EffectiveUpdated);
    LJsonLd.Add('articleSection', AArticle.Category);
    if LKeywords <> '' then
      LJsonLd.Add('keywords', LKeywords);
    LAuthorObj := TJSONObject.Create;
    LAuthorObj.Add('@type', 'Organization');
    LAuthorObj.Add('name', AArticle.Author);
    LAuthorObj.Add('url', AArticle.AuthorUrl);
    LJsonLd.Add('author', LAuthorObj);
    LPubObj := TJSONObject.Create;
    LPubObj.Add('@type', 'Organization');
    LPubObj.Add('name', 'The Parkinson''s Cookbook');
    LPubObj.Add('url', ASiteOrigin + '/');
    LJsonLd.Add('publisher', LPubObj);
    LMainEntity := TJSONObject.Create;
    LMainEntity.Add('@type', 'WebPage');
    LMainEntity.Add('@id', LCanonical);
    LJsonLd.Add('mainEntityOfPage', LMainEntity);

    LTakeawaysHtml := '';
    if Length(AArticle.Takeaways) > 0 then
    begin
      LTakeawaysHtml := '        <section class="news-static-takeaways"><h2>Caregiver Takeaways at a Glance</h2><ul>' + #10;
      for LIndex := 0 to High(AArticle.Takeaways) do
        LTakeawaysHtml := LTakeawaysHtml + '          <li>' +
          RenderNewsInlineToStaticHtml(AArticle.Takeaways[LIndex], '../../') + '</li>' + #10;
      LTakeawaysHtml := LTakeawaysHtml + '        </ul></section>' + #10;
    end;

    LRecipesHtml := '';
    if Length(AArticle.RelatedRecipes) > 0 then
    begin
      LRecipesHtml := '      <aside class="news-static-sidebar"><h2>Related Recipes</h2><ul>' + #10;
      for LIndex := 0 to High(AArticle.RelatedRecipes) do
      begin
        LRecipe := ARecipes.FindById(AArticle.RelatedRecipes[LIndex]);
        if LRecipe <> nil then
          LRecipesHtml := LRecipesHtml +
            '        <li><a href="../../?recipe=' + EscapeHtmlText(LRecipe.Id) + '">' +
            EscapeHtmlText(LRecipe.Title) + '</a> &mdash; ' + EscapeHtmlText(LRecipe.Summary) + '</li>' + #10;
      end;
      LRecipesHtml := LRecipesHtml + '      </ul></aside>' + #10;
    end;

    LRefsHtml := '';
    if Length(AArticle.References) > 0 then
    begin
      LRefsHtml := '        <section class="news-static-refs"><h2>References</h2><ol>' + #10;
      for LIndex := 0 to High(AArticle.References) do
      begin
        LRef := AArticle.References[LIndex];
        LRefsHtml := LRefsHtml + '          <li>' + EscapeHtmlText(LRef.Citation);
        if LRef.Identifier <> '' then
          LRefsHtml := LRefsHtml + ' (' + EscapeHtmlText(LRef.Identifier) + ')';
        if LRef.Url <> '' then
          LRefsHtml := LRefsHtml + ' &middot; <a href="' + EscapeHtmlText(LRef.Url) +
            '" target="_blank" rel="noopener">Published record</a>';
        if LRef.ArchivePath <> '' then
        begin
          if ARevision <> '' then
            LArchiveHref := ARepoUrl + '/blob/' + ARevision + '/' + LRef.ArchivePath
          else
            LArchiveHref := ARepoUrl + '/blob/master/' + LRef.ArchivePath;
          LRefsHtml := LRefsHtml + ' &middot; <a href="' + EscapeHtmlText(LArchiveHref) +
            '" target="_blank" rel="noopener">Archive source</a>';
        end;
        LRefsHtml := LRefsHtml + '</li>' + #10;
      end;
      LRefsHtml := LRefsHtml + '        </ol></section>' + #10;
    end;

    LRevMeta := '';
    if ARevision <> '' then
      LRevMeta := '  <meta name="oracle-revision" content="' + EscapeHtmlText(ARevision) + '">' + #10;

    Result :=
      '<!doctype html>' + #10 +
      '<html lang="en">' + #10 +
      '<head>' + #10 +
      '  <meta charset="utf-8">' + #10 +
      '  <meta name="viewport" content="width=device-width, initial-scale=1">' + #10 +
      '  <meta name="color-scheme" content="light">' + #10 +
      LRevMeta +
      '  <meta name="oracle-base" content="../../">' + #10 +
      '  <meta name="oracle-route" content="news-article">' + #10 +
      '  <meta name="oracle-news-slug" content="' + EscapeHtmlText(AArticle.Slug) + '">' + #10 +
      '  <title>' + EscapeHtmlText(AArticle.Title) + ' &middot; News &middot; The Parkinson&rsquo;s Cookbook</title>' + #10 +
      '  <meta name="description" content="' + EscapeHtmlText(AArticle.Summary) + '">' + #10 +
      '  <link rel="canonical" href="' + EscapeHtmlText(LCanonical) + '">' + #10 +
      '  <link rel="alternate" type="application/rss+xml" title="The Parkinson&rsquo;s Cookbook News" href="../feed.xml">' + #10 +
      '  <meta property="og:type" content="article">' + #10 +
      '  <meta property="og:site_name" content="The Parkinson&rsquo;s Cookbook">' + #10 +
      '  <meta property="og:title" content="' + EscapeHtmlText(AArticle.Title) + '">' + #10 +
      '  <meta property="og:description" content="' + EscapeHtmlText(AArticle.Summary) + '">' + #10 +
      '  <meta property="og:url" content="' + EscapeHtmlText(LCanonical) + '">' + #10 +
      '  <meta property="article:published_time" content="' + EscapeHtmlText(AArticle.Published) + '">' + #10 +
      '  <meta property="article:modified_time" content="' + EscapeHtmlText(AArticle.EffectiveUpdated) + '">' + #10 +
      '  <meta property="article:author" content="' + EscapeHtmlText(AArticle.AuthorUrl) + '">' + #10 +
      '  <meta name="twitter:card" content="summary">' + #10 +
      '  <meta name="twitter:title" content="' + EscapeHtmlText(AArticle.Title) + '">' + #10 +
      '  <meta name="twitter:description" content="' + EscapeHtmlText(AArticle.Summary) + '">' + #10 +
      '  <script type="application/ld+json">' + SafeJsonLd(LJsonLd) + '</script>' + #10 +
      '  <link rel="icon" href="data:,">' + #10 +
      '  <link rel="stylesheet" href="../../oracle.css">' + #10 +
      '  <script src="../../rtl.js" defer></script>' + #10 +
      '  <script src="../../app.js" defer></script>' + #10 +
      '</head>' + #10 +
      '<body>' + #10 +
      '  <main id="oracle">' + #10 +
      '    <div class="news-static-shell">' + #10 +
      '      <nav class="news-static-nav"><a href="../../">The Parkinson&rsquo;s Cookbook</a> &middot; <a href="../">News</a></nav>' + #10 +
      '      <article class="news-static-article">' + #10 +
      '        <p class="news-static-meta">' + EscapeHtmlText(AArticle.Category) +
        ' &middot; <time datetime="' + EscapeHtmlText(AArticle.Published) + '">' +
        EscapeHtmlText(FormatNewsDisplayDate(AArticle.Published)) + '</time>' +
        ' &middot; ' + IntToStr(AArticle.ReadingMinutes) + ' min read</p>' + #10 +
      '        <h1>' + EscapeHtmlText(AArticle.Title) + '</h1>' + #10;
    if AArticle.Subtitle <> '' then
      Result := Result + '        <p class="news-static-subtitle">' + EscapeHtmlText(AArticle.Subtitle) + '</p>' + #10;
    Result := Result +
      '        <p class="news-static-byline">By <a href="' + EscapeHtmlText(AArticle.AuthorUrl) +
        '" target="_blank" rel="noopener">' + EscapeHtmlText(AArticle.Author) + '</a></p>' + #10 +
      LTakeawaysHtml +
      RenderNewsMarkdownToStaticHtml(AArticle.BodyMarkdown, '../../') +
      LRefsHtml +
      '      </article>' + #10 +
      LRecipesHtml +
      '    </div>' + #10 +
      '  </main>' + #10 +
      '  <noscript>JavaScript enables interactive ingredient hover notes, ingredient modals, and recipe previews. The complete article and references remain readable above.</noscript>' + #10 +
      '  <script>window.addEventListener(''DOMContentLoaded'', function () { rtl.run(); });</script>' + #10 +
      BuildCloudflareSnippet +
      '</body>' + #10 +
      '</html>' + #10;
  finally
    LJsonLd.Free;
  end;
end;

procedure Run;
var
  LRepo: String;
  LOutDir: String;
  LSiteOrigin: String;
  LRevision: String;
  LRepoUrl: String;
  LNewsDir: String;
  LRecipesDir: String;
  LNews: TNewsCatalog;
  LRoundTrip: TNewsCatalog;
  LRecipes: TRecipeCatalog;
  LJson: String;
  LHash: String;
  LIndex: Integer;
  LRecIdx: Integer;
  LArticle: TNewsArticle;
  LRecipeId: String;
  LRefIdx: Integer;
  LArchiveFile: String;
begin
  if (ParamCount < 2) or (ParamCount > 5) then
    raise EArgumentException.Create(
      'Usage: news.embed REPOSITORY OUTPUT_DIR [SITE_ORIGIN] [ORACLE_REVISION] [REPO_URL]');

  LRepo := IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(1)));
  LOutDir := IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(2)));
  if ParamCount >= 3 then
    LSiteOrigin := CleanOrigin(ParamStr(3))
  else
    LSiteOrigin := CDefaultSiteOrigin;
  if ParamCount >= 4 then
  begin
    LRevision := Trim(ParamStr(4));
    if (LRevision = '-') or SameText(LRevision, 'none') or
      StartsText('http://', LRevision) or StartsText('https://', LRevision) then
      LRevision := '';
  end
  else
    LRevision := '';
  if ParamCount >= 5 then
    LRepoUrl := CleanOrigin(ParamStr(5))
  else
    LRepoUrl := CDefaultNewsAuthorUrl;

  LNewsDir := LRepo + 'news' + PathDelim + 'articles';
  LRecipesDir := LRepo + 'experiments' + PathDelim +
    '1000_see_what_sticks_food_all_recipes' + PathDelim + 'recipes';

  LNews := TNewsCatalog.Create;
  LRecipes := TRecipeCatalog.Create;
  try
    LNews.LoadFromDirectory(LNewsDir);
    if LNews.Count = 0 then
      raise EConvertError.Create('No news articles found in ' + LNewsDir);
    LRecipes.LoadFromDirectory(LRecipesDir);

    // Validate related recipes and archive reference paths for every article.
    for LIndex := 0 to LNews.Count - 1 do
    begin
      LArticle := LNews[LIndex];
      for LRecIdx := 0 to High(LArticle.RelatedRecipes) do
      begin
        LRecipeId := LArticle.RelatedRecipes[LRecIdx];
        if LRecipes.FindById(LRecipeId) = nil then
          raise EConvertError.Create('News article "' + LArticle.Slug +
            '" references unknown recipe ID: ' + LRecipeId);
      end;
      for LRefIdx := 0 to High(LArticle.References) do
      begin
        if LArticle.References[LRefIdx].ArchivePath <> '' then
        begin
          LArchiveFile := LRepo + StringReplace(LArticle.References[LRefIdx].ArchivePath, '/', PathDelim, [rfReplaceAll]);
          if not FileExists(LArchiveFile) then
            raise EConvertError.Create('News article "' + LArticle.Slug +
              '" references missing archive file: ' + LArticle.References[LRefIdx].ArchivePath);
        end;
      end;
    end;

    LJson := LNews.ToJSONString(False);
    LRoundTrip := TNewsCatalog.Create;
    try
      LRoundTrip.LoadFromJSONString(LJson);
      if LRoundTrip.Count <> LNews.Count then
        raise EConvertError.Create('News catalog round-trip count mismatch.');
    finally
      LRoundTrip.Free;
    end;

    SaveUtf8File(LOutDir + 'news.json', LJson);
    SaveUtf8File(LOutDir + 'robots.txt', BuildRobotsTxt(LSiteOrigin));
    SaveUtf8File(LOutDir + 'sitemap.xml', BuildSitemapXml(LNews, LSiteOrigin));
    SaveUtf8File(LOutDir + 'news' + PathDelim + 'feed.xml', BuildRssFeedXml(LNews, LSiteOrigin));
    SaveUtf8File(LOutDir + 'news' + PathDelim + 'index.html',
      BuildNewsIndexHtml(LNews, LSiteOrigin, LRevision));

    for LIndex := 0 to LNews.Count - 1 do
    begin
      LArticle := LNews[LIndex];
      SaveUtf8File(LOutDir + 'news' + PathDelim + LArticle.Slug + PathDelim + 'index.html',
        BuildArticleHtml(LArticle, LRecipes, LSiteOrigin, LRevision, LRepoUrl));
    end;

    LHash := ComputeSha256Hex(RawByteString(UTF8String(LJson)));
    WriteLn('news_articles=', LNews.Count, ' latest=', LNews.LatestDate,
      ' bytes=', Length(UTF8String(LJson)), ' sha256=', LHash);
  finally
    LRecipes.Free;
    LNews.Free;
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
