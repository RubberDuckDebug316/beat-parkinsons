{ Copyright (c) 2026 beat-parkinsons contributors. All rights reserved. }
unit oraclenews;

{$mode delphi}{$H+}{$codepage utf8}

interface

uses
  SysUtils, JS, Web, oraclestatic, oraclevocab, oraclerecipes,
  parkinsonsoracle.recipes, parkinsonsoracle.news;

type
  TOracleNewsToolCall = reference to procedure(const ATool: String; AArguments: TJSObject;
    AReply: TOracleReply);

  TIngredientSymptomItem = record
    SymptomKey: String;
    FriendlyName: String;
    Trend: String;
    Tier: String;
    TierLabel: String;
    Confidence: Double;
    Preparation: String;
  end;
  TIngredientSymptomItems = array of TIngredientSymptomItem;

  TIngredientEvidenceSummary = class
  public
    Canonical: String;
    Loading: Boolean;
    Loaded: Boolean;
    TotalDirectional: Integer;
    EasesItems: TIngredientSymptomItems;
    WorsensItems: TIngredientSymptomItems;
    ErrorText: String;
  end;

  TOracleNewsPage = class
  private
    FCallTool: TOracleNewsToolCall;
    FNewsCatalog: TNewsCatalog;
    FRecipesCatalog: TRecipeCatalog;
    FResearchPool: TOracleResearchPool;
    FRecipesModal: TOracleRecipesModal;
    FEvidenceCache: TJSObject;
    FActiveSlug: String;
    FNewsLoading: Boolean;
    FNewsError: String;
    FRecipesLoading: Boolean;
    FRecipesLoaded: Boolean;
    FHoverEl: TJSHTMLElement;
    FHoverAnchor: TJSHTMLElement;
    FHoverIngredient: String;
    FHoverSeq: Integer;
    FHoverHideTimer: NativeInt;
    FModalDialog: TJSHTMLElement;
    FModalIngredient: String;
    FModalInvoker: TJSHTMLElement;
    FGlobalBound: Boolean;
    procedure EnsureHoverDOM;
    procedure EnsureModalDOM;
    procedure BindGlobalEvents;
    function GetOrCreateSummary(const ACanonical: String): TIngredientEvidenceSummary;
    procedure FetchIngredientEvidence(const ACanonical: String);
    function LookupPool(const AIngredient: String): TResearchIngredientInfo;
    function RecipeCountFor(const ACanonical: String): Integer;
    function LeanBadgeLabel(const AInfo: TResearchIngredientInfo;
      ASummary: TIngredientEvidenceSummary): String;
    function LeanTrendKey(const AInfo: TResearchIngredientInfo;
      ASummary: TIngredientEvidenceSummary): String;
    procedure PositionHoverCard(AAnchor: TJSHTMLElement);
    procedure ShowHoverCard(AAnchor: TJSHTMLElement; const ACanonical: String);
    procedure ScheduleHoverHide;
    procedure CancelHoverHide;
    procedure HideHoverCard;
    procedure OpenIngredientModal(const ACanonical: String; AInvoker: TJSHTMLElement);
    procedure RenderIngredientModalContent;
    procedure CloseIngredientModal;
    procedure BindIngredientChip(AElement: TJSHTMLElement; const ACanonical: String);
    procedure ApplyChipTheme(AElement: TJSHTMLElement; const ACanonical: String);
    procedure RefreshAllIngredientChips;
    function CreateInlineContent(const AText: String): TJSHTMLElement;
    function CreateMasthead(const AStatusText: String): TJSHTMLElement;
    procedure RenderLoading(const AMessage: String);
    procedure RenderError(const ATitle, AMessage: String);
    procedure Render;
    procedure RenderIndex(AHost: TJSHTMLElement);
    procedure RenderArticle(AHost: TJSHTMLElement; AArticle: TNewsArticle);
    procedure EnsureRecipesLoaded;
    procedure RefreshRelatedRecipesSidebar;
    function BuildRelatedRecipesSidebar(AArticle: TNewsArticle): TJSHTMLElement;
    function CollectRelatedRecipes(AArticle: TNewsArticle): TRecipeArray;
  public
    constructor Create(ACallTool: TOracleNewsToolCall);
    destructor Destroy; override;
    procedure Mount(const ASlug: String);
  end;

function ReadRequestedNewsRoute(out AIsNews: Boolean; out ASlug: String): Boolean;

implementation

uses
  StrUtils, Math, oraclegallery, parkinsonsoracle.trend;

function EncodeURIComponentNews(const AText: String): String; external name 'encodeURIComponent';

function ReadRequestedNewsRoute(out AIsNews: Boolean; out ASlug: String): Boolean;
var
  LRouteMeta: String;
  LSlugMeta: String;
  LParamNews: String;
  LParamView: String;
  LPath: String;
  LIdx: Integer;
  LRest: String;
begin
  AIsNews := False;
  ASlug := '';
  LRouteMeta := LowerCase(ReadOracleMeta('oracle-route'));
  LSlugMeta := NormalizeNewsSlug(ReadOracleMeta('oracle-news-slug'));
  if LRouteMeta = 'news' then
  begin
    AIsNews := True;
    Exit(True);
  end;
  if LRouteMeta = 'news-article' then
  begin
    AIsNews := True;
    ASlug := LSlugMeta;
    Exit(True);
  end;

  LParamNews := NormalizeNewsSlug(ReadOracleURLParam('news'));
  if LParamNews <> '' then
  begin
    AIsNews := True;
    ASlug := LParamNews;
    Exit(True);
  end;

  LParamView := LowerCase(ReadOracleURLParam('view'));
  if LParamView = 'news' then
  begin
    AIsNews := True;
    Exit(True);
  end;

  LPath := LowerCase(window.location.pathname);
  LIdx := Pos('/news', LPath);
  if LIdx > 0 then
  begin
    LRest := Copy(LPath, LIdx + 5, MaxInt);
    if (LRest = '') or (LRest = '/') or (LRest = '/index.html') then
    begin
      AIsNews := True;
      Exit(True);
    end;
    if StartsStr('/', LRest) then
    begin
      Delete(LRest, 1, 1);
      if EndsStr('/index.html', LRest) then
        LRest := Copy(LRest, 1, Length(LRest) - Length('/index.html'))
      else if EndsStr('/', LRest) then
        LRest := Copy(LRest, 1, Length(LRest) - 1);
      if (LRest <> '') and (Pos('/', LRest) = 0) and (LRest <> 'feed.xml') then
      begin
        AIsNews := True;
        ASlug := NormalizeNewsSlug(LRest);
        Exit(True);
      end;
    end;
  end;

  Result := False;
end;

function MakeEl(const ATag: String; const AClassName: String = '';
  const AText: String = ''): TJSHTMLElement;
begin
  Result := TJSHTMLElement(document.createElement(ATag));
  if AClassName <> '' then
    Result.className := AClassName;
  if AText <> '' then
    Result.textContent := AText;
end;

procedure BindNewsEvent(ATarget: TJSEventTarget; const AEventName: String;
  AHandler: TJSEventHandler);
begin
  if ATarget <> nil then
    ATarget.addEventListener(AEventName, AHandler);
end;

function MakeLink(const AHref, AClassName, AText: String;
  AExternal: Boolean = False): TJSHTMLAnchorElement;
begin
  Result := TJSHTMLAnchorElement(document.createElement('a'));
  Result.href := AHref;
  if AClassName <> '' then
    Result.className := AClassName;
  if AText <> '' then
    Result.textContent := AText;
  if AExternal then
  begin
    Result.setAttribute('target', '_blank');
    Result.setAttribute('rel', 'noopener');
  end;
end;

function TierDisplayLabel(const ATier: String; AConfidence: Double;
  const AVerdict: String): String;
var
  LLower: String;
  LVerdict: String;
begin
  LLower := LowerCase(Trim(ATier));
  LVerdict := LowerCase(Trim(AVerdict));
  if (LLower = 'high') or (LLower = 'strong') or (LLower = 'clinical_support') then
    Result := 'Strong clinical support'
  else if (LLower = 'moderate_clinical_link') or (LLower = 'moderate') then
    Result := 'Moderate clinical link'
  else if (LLower = 'limited_clinical_link') or (LLower = 'limited') then
    Result := 'Limited clinical link'
  else if (LLower = 'minimal_signal') or (LLower = 'minimal') or (LLower = 'early') then
    Result := 'Early signal'
  else if (AConfidence >= 70.0) or (LVerdict = 'true') or (LVerdict = 'false') then
    Result := 'Strong clinical support'
  else if AConfidence >= 55.0 then
    Result := 'Moderate clinical link'
  else if AConfidence >= 51.0 then
    Result := 'Limited clinical link'
  else if AConfidence >= 50.001 then
    Result := 'Early signal'
  else
    Result := 'Directional lean';
end;

function TierStrengthRank(const ATier: String; AConfidence: Double;
  const AVerdict: String): Integer;
var
  LLower: String;
  LVerdict: String;
begin
  LLower := LowerCase(Trim(ATier));
  LVerdict := LowerCase(Trim(AVerdict));
  if (LLower = 'high') or (LLower = 'strong') or (LLower = 'clinical_support') then
    Result := 4
  else if (LLower = 'moderate_clinical_link') or (LLower = 'moderate') then
    Result := 3
  else if (LLower = 'limited_clinical_link') or (LLower = 'limited') then
    Result := 2
  else if (LLower = 'minimal_signal') or (LLower = 'minimal') or (LLower = 'early') then
    Result := 1
  else if (AConfidence >= 70.0) or (LVerdict = 'true') or (LVerdict = 'false') then
    Result := 4
  else if AConfidence >= 55.0 then
    Result := 3
  else if AConfidence >= 51.0 then
    Result := 2
  else if AConfidence >= 50.001 then
    Result := 1
  else
    Result := 0;
end;

procedure SortSymptomItems(var AItems: TIngredientSymptomItems);
var
  LI, LJ: Integer;
  LTemp: TIngredientSymptomItem;
begin
  for LI := 0 to High(AItems) - 1 do
    for LJ := LI + 1 to High(AItems) do
    begin
      if (AItems[LJ].Confidence > AItems[LI].Confidence) or
        ((AItems[LJ].Confidence = AItems[LI].Confidence) and
         (CompareText(AItems[LJ].FriendlyName, AItems[LI].FriendlyName) < 0)) then
      begin
        LTemp := AItems[LI];
        AItems[LI] := AItems[LJ];
        AItems[LJ] := LTemp;
      end;
    end;
end;

procedure AddOrUpgradeSymptom(var AItems: TIngredientSymptomItems;
  const AItem: TIngredientSymptomItem);
var
  LIndex: Integer;
  LLen: Integer;
begin
  for LIndex := 0 to High(AItems) do
  begin
    if AItems[LIndex].SymptomKey = AItem.SymptomKey then
    begin
      if AItem.Confidence > AItems[LIndex].Confidence then
        AItems[LIndex] := AItem;
      Exit;
    end;
  end;
  LLen := Length(AItems);
  SetLength(AItems, LLen + 1);
  AItems[LLen] := AItem;
end;

function SymptomSummaryLine(const AItems: TIngredientSymptomItems; AMaxNames: Integer): String;
var
  LIndex: Integer;
  LLimit: Integer;
  LExtra: Integer;
begin
  Result := '';
  if Length(AItems) = 0 then
    Exit;
  LLimit := Min(Length(AItems), AMaxNames);
  for LIndex := 0 to LLimit - 1 do
  begin
    if LIndex > 0 then
      Result := Result + ', ';
    Result := Result + LowerCase(AItems[LIndex].FriendlyName);
  end;
  LExtra := Length(AItems) - LLimit;
  if LExtra > 0 then
    Result := Result + ' (+' + IntToStr(LExtra) + ' more)';
end;

function DialogIsOpen(ADialog: TJSHTMLElement): Boolean;
begin
  Result := False;
  if ADialog = nil then
    Exit;
  asm
    Result = Boolean(ADialog && ADialog.open);
  end;
end;

procedure DialogShowModal(ADialog: TJSHTMLElement);
begin
  if ADialog = nil then
    Exit;
  asm
    if (ADialog && !ADialog.open) {
      if (typeof ADialog.showModal === 'function') {
        ADialog.showModal();
      } else {
        ADialog.setAttribute('open', '');
      }
    }
  end;
end;

procedure DialogClose(ADialog: TJSHTMLElement);
begin
  if ADialog = nil then
    Exit;
  asm
    if (ADialog && ADialog.open) {
      if (typeof ADialog.close === 'function') {
        ADialog.close();
      } else {
        ADialog.removeAttribute('open');
      }
    }
  end;
end;

{ TOracleNewsPage }

constructor TOracleNewsPage.Create(ACallTool: TOracleNewsToolCall);
begin
  inherited Create;
  FCallTool := ACallTool;
  FEvidenceCache := TJSObject.new;
  FResearchPool := TOracleResearchPool.Create;
end;

destructor TOracleNewsPage.Destroy;
begin
  HideHoverCard;
  CloseIngredientModal;
  FRecipesModal.Free;
  FNewsCatalog.Free;
  FRecipesCatalog.Free;
  FResearchPool.Free;
  inherited Destroy;
end;

function TOracleNewsPage.LookupPool(const AIngredient: String): TResearchIngredientInfo;
var
  LNormalized: String;
begin
  LNormalized := NormalizeRecipeIngredient(AIngredient);
  if FResearchPool <> nil then
    Result := FResearchPool.Lookup(LNormalized)
  else
    Result := Default(TResearchIngredientInfo);
  if (not Result.InPool) and (FResearchPool <> nil) and (LNormalized <> AIngredient) then
    Result := FResearchPool.Lookup(AIngredient);
end;

function TOracleNewsPage.RecipeCountFor(const ACanonical: String): Integer;
var
  LMatches: TRecipeArray;
begin
  Result := 0;
  if (FRecipesCatalog = nil) or (Trim(ACanonical) = '') then
    Exit;
  LMatches := FRecipesCatalog.QueryByCoreIngredient(ACanonical);
  Result := Length(LMatches);
end;

function TOracleNewsPage.GetOrCreateSummary(const ACanonical: String): TIngredientEvidenceSummary;
var
  LKey: String;
  LVal: JSValue;
begin
  LKey := NormalizeRecipeIngredient(ACanonical);
  LVal := FEvidenceCache[LKey];
  if isDefined(LVal) and not isNull(LVal) then
    Exit(TIngredientEvidenceSummary(LVal));
  Result := TIngredientEvidenceSummary.Create;
  Result.Canonical := LKey;
  FEvidenceCache[LKey] := Result;
end;

procedure TOracleNewsPage.FetchIngredientEvidence(const ACanonical: String);
var
  LKey: String;
  LSummary: TIngredientEvidenceSummary;
  LArgs: TJSObject;
begin
  LKey := NormalizeRecipeIngredient(ACanonical);
  if (LKey = '') or (not Assigned(FCallTool)) then
    Exit;
  LSummary := GetOrCreateSummary(LKey);
  if LSummary.Loaded or LSummary.Loading then
    Exit;
  LSummary.Loading := True;
  LArgs := TJSObject.new;
  LArgs['ingredient'] := LKey;
  LArgs['scope'] := 'directional';
  LArgs['limit'] := 40;
  FCallTool('oracle_query', LArgs,
    procedure(AData: TJSObject; const AError: String)
    var
      LOptions: TJSArray;
      LIndex: Integer;
      LRow: TJSObject;
      LVerdict: String;
      LTrend: String;
      LSym: String;
      LItem: TIngredientSymptomItem;
      LConfStr: String;
    begin
      LSummary.Loading := False;
      LSummary.ErrorText := AError;
      if (AError = '') and (AData <> nil) then
      begin
        LSummary.Loaded := True;
        LSummary.EasesItems := nil;
        LSummary.WorsensItems := nil;
        LSummary.TotalDirectional := StrToIntDef(VocabularyText(AData, 'total_matches'), 0);
        LOptions := VocabularyItems(AData, 'options');
        for LIndex := 0 to LOptions.Length - 1 do
        begin
          LRow := TJSObject(LOptions[LIndex]);
          LVerdict := VocabularyText(LRow, 'verdict');
          LTrend := ClaimTrend(LVerdict, VocabularyText(LRow, 'hypothesis_direction'));
          LSym := Trim(VocabularyText(LRow, 'symptom'));
          if (LSym = '') or ((LTrend <> 'eases') and (LTrend <> 'worsens')) then
            Continue;
          LItem := Default(TIngredientSymptomItem);
          LItem.SymptomKey := LowerCase(LSym);
          LItem.FriendlyName := FriendlySymptom(LSym);
          LItem.Trend := LTrend;
          LItem.Tier := VocabularyText(LRow, 'tier');
          if LItem.Tier = '' then
            LItem.Tier := VocabularyText(LRow, 'evidence_tier');
          LConfStr := VocabularyText(LRow, 'confidence');
          LItem.Confidence := StrToFloatDef(LConfStr, 50.0);
          LItem.TierLabel := TierDisplayLabel(LItem.Tier, LItem.Confidence, LVerdict);
          LItem.Preparation := VocabularyText(LRow, 'preparation');
          if LTrend = 'eases' then
            AddOrUpgradeSymptom(LSummary.EasesItems, LItem)
          else
            AddOrUpgradeSymptom(LSummary.WorsensItems, LItem);
        end;
        SortSymptomItems(LSummary.EasesItems);
        SortSymptomItems(LSummary.WorsensItems);
      end;

      // Refresh live hover card or modal if currently showing this ingredient.
      if (FHoverEl <> nil) and (not FHoverEl.hidden) and
        (FHoverIngredient = LKey) and (FHoverAnchor <> nil) then
        ShowHoverCard(FHoverAnchor, LKey);
      if (FModalDialog <> nil) and DialogIsOpen(FModalDialog) and
        (FModalIngredient = LKey) then
        RenderIngredientModalContent;
    end);
end;

function TOracleNewsPage.LeanTrendKey(const AInfo: TResearchIngredientInfo;
  ASummary: TIngredientEvidenceSummary): String;
begin
  if (AInfo.InPool) and (AInfo.Trend <> '') then
    Exit(AInfo.Trend);
  if (ASummary <> nil) and ASummary.Loaded then
  begin
    if (Length(ASummary.EasesItems) > 0) and (Length(ASummary.WorsensItems) > 0) then
      Exit('mixed');
    if Length(ASummary.EasesItems) > 0 then
      Exit('eases');
    if Length(ASummary.WorsensItems) > 0 then
      Exit('worsens');
  end;
  Result := 'open';
end;

function TOracleNewsPage.LeanBadgeLabel(const AInfo: TResearchIngredientInfo;
  ASummary: TIngredientEvidenceSummary): String;
var
  LKey: String;
begin
  LKey := LeanTrendKey(AInfo, ASummary);
  if LKey = 'eases' then
    Result := 'May ease symptoms'
  else if LKey = 'mixed' then
    Result := 'Mixed evidence'
  else if LKey = 'worsens' then
    Result := 'May worsen symptoms'
  else if AInfo.InPool then
    Result := 'Still unclear (researched)'
  else
    Result := 'Culinary ingredient';
end;

procedure TOracleNewsPage.ApplyChipTheme(AElement: TJSHTMLElement; const ACanonical: String);
var
  LInfo: TResearchIngredientInfo;
  LKey: String;
begin
  if AElement = nil then
    Exit;
  LInfo := LookupPool(ACanonical);
  LKey := LeanTrendKey(LInfo, nil);
  AElement.setAttribute('data-ingredient', ACanonical);
  if LInfo.InPool then
    AElement.setAttribute('data-in-pool', 'true')
  else
    AElement.setAttribute('data-in-pool', 'false');
  AElement.setAttribute('data-trend', LKey);
end;

procedure TOracleNewsPage.RefreshAllIngredientChips;
var
  LNodes: TJSNodeList;
  LIndex: Integer;
  LEl: TJSHTMLElement;
  LIng: String;
begin
  LNodes := document.querySelectorAll('.news-ing-ref[data-ingredient]');
  for LIndex := 0 to LNodes.length - 1 do
  begin
    LEl := TJSHTMLElement(LNodes[LIndex]);
    LIng := LEl.getAttribute('data-ingredient');
    if LIng <> '' then
      ApplyChipTheme(LEl, LIng);
  end;
end;

procedure TOracleNewsPage.EnsureHoverDOM;
begin
  if FHoverEl <> nil then
    Exit;
  FHoverEl := MakeEl('div', 'news-ing-hover-card');
  FHoverEl.id := 'news-ing-hover-card';
  FHoverEl.setAttribute('role', 'tooltip');
  FHoverEl.hidden := True;
  document.body.appendChild(FHoverEl);

  BindNewsEvent(FHoverEl, 'pointerenter',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      CancelHoverHide;
      Result := True;
    end);
  BindNewsEvent(FHoverEl, 'pointerleave',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      ScheduleHoverHide;
      Result := True;
    end);
end;

procedure TOracleNewsPage.CancelHoverHide;
begin
  if FHoverHideTimer <> 0 then
  begin
    window.clearTimeout(FHoverHideTimer);
    FHoverHideTimer := 0;
  end;
end;

procedure TOracleNewsPage.ScheduleHoverHide;
var
  LSeq: Integer;
begin
  CancelHoverHide;
  LSeq := FHoverSeq;
  FHoverHideTimer := window.setTimeout(
    procedure
    begin
      FHoverHideTimer := 0;
      if LSeq = FHoverSeq then
        HideHoverCard;
    end, 220);
end;

procedure TOracleNewsPage.HideHoverCard;
begin
  Inc(FHoverSeq);
  CancelHoverHide;
  FHoverAnchor := nil;
  FHoverIngredient := '';
  if FHoverEl <> nil then
  begin
    FHoverEl.setAttribute('data-visible', 'false');
    FHoverEl.hidden := True;
  end;
end;

procedure TOracleNewsPage.PositionHoverCard(AAnchor: TJSHTMLElement);
var
  LAnchorRect: TJSDOMRect;
  LCardRect: TJSDOMRect;
  LVw, LVh: Double;
  LLeft, LTop: Double;
  LMargin, LGap: Double;
begin
  if (FHoverEl = nil) or (AAnchor = nil) then
    Exit;
  LMargin := 12;
  LGap := 10;
  LVw := window.innerWidth;
  LVh := window.innerHeight;
  LAnchorRect := AAnchor.getBoundingClientRect;
  LCardRect := FHoverEl.getBoundingClientRect;

  if (LAnchorRect.bottom + LGap + LCardRect.height <= LVh - LMargin) or
    (LAnchorRect.top - LGap - LCardRect.height < LMargin) then
  begin
    LTop := LAnchorRect.bottom + LGap;
    if LTop + LCardRect.height > LVh - LMargin then
      LTop := Max(LMargin, LVh - LMargin - LCardRect.height);
  end
  else
  begin
    LTop := LAnchorRect.top - LGap - LCardRect.height;
    if LTop < LMargin then
      LTop := LMargin;
  end;

  LLeft := (LAnchorRect.left + LAnchorRect.right) / 2 - LCardRect.width / 2;
  if LLeft + LCardRect.width > LVw - LMargin then
    LLeft := LVw - LMargin - LCardRect.width;
  if LLeft < LMargin then
    LLeft := LMargin;

  FHoverEl.style.setProperty('left', IntToStr(Round(LLeft)) + 'px');
  FHoverEl.style.setProperty('top', IntToStr(Round(LTop)) + 'px');
end;

procedure TOracleNewsPage.ShowHoverCard(AAnchor: TJSHTMLElement; const ACanonical: String);
var
  LKey: String;
  LInfo: TResearchIngredientInfo;
  LSummary: TIngredientEvidenceSummary;
  LTrendKey: String;
  LHead: TJSHTMLElement;
  LBody: TJSHTMLElement;
  LFoot: TJSHTMLElement;
  LEaseLine: String;
  LWorsenLine: String;
  LRecCount: Integer;
begin
  if AAnchor = nil then
    Exit;
  if (FModalDialog <> nil) and DialogIsOpen(FModalDialog) then
    Exit;
  EnsureHoverDOM;
  CancelHoverHide;
  Inc(FHoverSeq);

  LKey := NormalizeRecipeIngredient(ACanonical);
  FHoverAnchor := AAnchor;
  FHoverIngredient := LKey;
  LInfo := LookupPool(LKey);
  LSummary := GetOrCreateSummary(LKey);
  if (not LSummary.Loaded) and (not LSummary.Loading) then
    FetchIngredientEvidence(LKey);

  LTrendKey := LeanTrendKey(LInfo, LSummary);
  FHoverEl.setAttribute('data-trend', LTrendKey);
  FHoverEl.innerHTML := '';

  LHead := MakeEl('div', 'news-hover-head');
  LHead.appendChild(MakeEl('strong', 'news-hover-title', Capitalized(LKey)));
  LHead.appendChild(MakeEl('span', 'news-lean-pill news-lean-' + LTrendKey,
    LeanBadgeLabel(LInfo, LSummary)));
  FHoverEl.appendChild(LHead);

  LBody := MakeEl('div', 'news-hover-body');
  if LSummary.Loaded then
  begin
    LEaseLine := SymptomSummaryLine(LSummary.EasesItems, 4);
    LWorsenLine := SymptomSummaryLine(LSummary.WorsensItems, 2);
    if LEaseLine <> '' then
      LBody.appendChild(MakeEl('p', 'news-hover-line news-hover-ease',
        'Possible easing: ' + LEaseLine));
    if LWorsenLine <> '' then
      LBody.appendChild(MakeEl('p', 'news-hover-line news-hover-warn',
        'Watch-out: ' + LWorsenLine));
    if (LEaseLine = '') and (LWorsenLine = '') then
    begin
      if LInfo.InPool then
        LBody.appendChild(MakeEl('p', 'news-hover-line',
          'Reviewed in our catalog with no clear directional lean yet.'))
      else
        LBody.appendChild(MakeEl('p', 'news-hover-line',
          'Everyday culinary ingredient used across Parkinson’s-friendly dishes.'));
    end;
  end
  else
  begin
    if LInfo.InPool and (LInfo.EasesCount > 0) then
      LBody.appendChild(MakeEl('p', 'news-hover-line news-hover-loading',
        IntToStr(LInfo.EasesCount) + ' symptom easing signal' +
        IfThen(LInfo.EasesCount = 1, '', 's') + ' · Loading symptom details…'))
    else
      LBody.appendChild(MakeEl('p', 'news-hover-line news-hover-loading', 'Loading quick evidence notes…'));
  end;
  FHoverEl.appendChild(LBody);

  LFoot := MakeEl('div', 'news-hover-foot');
  LRecCount := RecipeCountFor(LKey);
  if LRecCount > 0 then
    LFoot.appendChild(MakeEl('span', 'news-hover-recipes',
      IntToStr(LRecCount) + ' cookbook recipes'));
  LFoot.appendChild(MakeEl('span', 'news-hover-hint', 'Click for full card'));
  FHoverEl.appendChild(LFoot);

  FHoverEl.hidden := False;
  PositionHoverCard(AAnchor);
  FHoverEl.setAttribute('data-visible', 'true');
end;

procedure TOracleNewsPage.EnsureModalDOM;
begin
  if FModalDialog <> nil then
    Exit;
  FModalDialog := MakeEl('dialog', 'news-ing-modal');
  FModalDialog.id := 'oracle-news-ingredient-modal';
  FModalDialog.setAttribute('data-oracle-ingredient-modal', 'true');
  FModalDialog.setAttribute('aria-labelledby', 'news-ing-modal-title');
  document.body.appendChild(FModalDialog);

  BindNewsEvent(FModalDialog, 'click',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      if AEvent.target = FModalDialog then
      begin
        CloseIngredientModal;
        Exit(False);
      end;
      Result := True;
    end);
  BindNewsEvent(FModalDialog, 'close',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      if (FModalInvoker <> nil) and document.body.contains(FModalInvoker) then
      begin
        try
          FModalInvoker.focus;
        except
        end;
      end;
      FModalInvoker := nil;
      Result := True;
    end);
end;

procedure TOracleNewsPage.OpenIngredientModal(const ACanonical: String; AInvoker: TJSHTMLElement);
var
  LKey: String;
begin
  HideHoverCard;
  EnsureModalDOM;
  LKey := NormalizeRecipeIngredient(ACanonical);
  FModalIngredient := LKey;
  FModalInvoker := AInvoker;
  FetchIngredientEvidence(LKey);
  EnsureRecipesLoaded;
  RenderIngredientModalContent;
  DialogShowModal(FModalDialog);
end;

procedure TOracleNewsPage.CloseIngredientModal;
begin
  if FModalDialog <> nil then
    DialogClose(FModalDialog);
end;

procedure TOracleNewsPage.RenderIngredientModalContent;
var
  LKey: String;
  LInfo: TResearchIngredientInfo;
  LSummary: TIngredientEvidenceSummary;
  LTrendKey: String;
  LShell, LHead, LTitleWrap, LThumb, LCloseBtn: TJSHTMLElement;
  LBody, LSec, LList, LRow, LActions: TJSHTMLElement;
  LThumbUrl, LTip, LTipSource, LTipUrl, LResearchUrl: String;
  LIndex, LRecCount: Integer;
  LRecipesBtn, LCloseFooterBtn: TJSHTMLElement;
begin
  if (FModalDialog = nil) or (FModalIngredient = '') then
    Exit;
  LKey := FModalIngredient;
  LInfo := LookupPool(LKey);
  LSummary := GetOrCreateSummary(LKey);
  LTrendKey := LeanTrendKey(LInfo, LSummary);
  LRecCount := RecipeCountFor(LKey);

  FModalDialog.innerHTML := '';
  LShell := MakeEl('div', 'news-ing-modal-shell');

  // Header
  LHead := MakeEl('div', 'news-ing-modal-head');
  LThumbUrl := IngredientThumbnailURL(LKey);
  if LThumbUrl <> '' then
  begin
    LThumb := MakeEl('img', 'news-ing-modal-thumb');
    LThumb.setAttribute('src', LThumbUrl);
    LThumb.setAttribute('alt', Capitalized(LKey));
    LHead.appendChild(LThumb);
  end;
  LTitleWrap := MakeEl('div', 'news-ing-modal-title-wrap');
  LRow := MakeEl('h2', 'news-ing-modal-title', Capitalized(LKey));
  LRow.id := 'news-ing-modal-title';
  LTitleWrap.appendChild(LRow);
  LTitleWrap.appendChild(MakeEl('span', 'news-lean-pill news-lean-' + LTrendKey,
    LeanBadgeLabel(LInfo, LSummary)));
  LHead.appendChild(LTitleWrap);

  LCloseBtn := MakeEl('button', 'news-ing-modal-close', '×');
  LCloseBtn.setAttribute('type', 'button');
  LCloseBtn.setAttribute('aria-label', 'Close ingredient summary');
  BindNewsEvent(LCloseBtn, 'click',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      CloseIngredientModal;
      Result := False;
    end);
  LHead.appendChild(LCloseBtn);
  LShell.appendChild(LHead);

  // Body
  LBody := MakeEl('div', 'news-ing-modal-body');

  if not LSummary.Loaded then
  begin
    if (not LSummary.Loading) and (LSummary.ErrorText <> '') then
      LBody.appendChild(MakeEl('p', 'news-modal-note',
        'Could not load symptom details right now (' + LSummary.ErrorText + '). Click the ingredient again to retry.'))
    else
      LBody.appendChild(MakeEl('p', 'news-modal-note',
        'Loading reviewed symptom findings from The Parkinson’s Cookbook evidence graph…'));
  end
  else
  begin
    // Easing symptoms section
    LSec := MakeEl('section', 'news-modal-section');
    LSec.appendChild(MakeEl('h3', 'news-modal-section-title', 'Possible symptom easing'));
    if Length(LSummary.EasesItems) > 0 then
    begin
      LList := MakeEl('ul', 'news-modal-symptom-list');
      for LIndex := 0 to High(LSummary.EasesItems) do
      begin
        LRow := MakeEl('li', 'news-modal-symptom-item news-symptom-ease');
        LRow.appendChild(MakeEl('span', 'news-symptom-name', LSummary.EasesItems[LIndex].FriendlyName));
        LRow.appendChild(MakeEl('span', 'news-symptom-tier', LSummary.EasesItems[LIndex].TierLabel));
        LList.appendChild(LRow);
      end;
      LSec.appendChild(LList);
    end
    else
    begin
      LSec.appendChild(MakeEl('p', 'news-modal-empty',
        'No directional symptom-easing lean recorded yet across reviewed studies.'));
    end;
    LBody.appendChild(LSec);

    // Watch-outs / worsening section (when applicable)
    if Length(LSummary.WorsensItems) > 0 then
    begin
      LSec := MakeEl('section', 'news-modal-section news-modal-section-warn');
      LSec.appendChild(MakeEl('h3', 'news-modal-section-title', 'Watch-outs & timing considerations'));
      LList := MakeEl('ul', 'news-modal-symptom-list');
      for LIndex := 0 to High(LSummary.WorsensItems) do
      begin
        LRow := MakeEl('li', 'news-modal-symptom-item news-symptom-warn');
        LRow.appendChild(MakeEl('span', 'news-symptom-name', LSummary.WorsensItems[LIndex].FriendlyName));
        LRow.appendChild(MakeEl('span', 'news-symptom-tier', LSummary.WorsensItems[LIndex].TierLabel));
        LList.appendChild(LRow);
      end;
      LSec.appendChild(LList);
      LBody.appendChild(LSec);
    end;
  end;

  // Shopping / kitchen tip from Ingredient Guides
  LTip := IngredientTipText(LKey);
  if LTip <> '' then
  begin
    LSec := MakeEl('section', 'news-modal-section news-modal-tip');
    LSec.appendChild(MakeEl('h3', 'news-modal-section-title', 'Kitchen & shopping note'));
    LSec.appendChild(MakeEl('p', '', LTip));
    LTipSource := IngredientTipSource(LKey);
    LTipUrl := IngredientTipURL(LKey);
    if (LTipSource <> '') and (LTipUrl <> '') then
      LSec.appendChild(MakeLink(LTipUrl, 'news-modal-tip-source', 'Source: ' + LTipSource, True));
    LBody.appendChild(LSec);
  end;

  LBody.appendChild(MakeEl('p', 'news-modal-disclaimer',
    'Evidence signals summarize published human, preclinical, and traditional sources in our catalog—they are not proven clinical treatments. Always review major dietary changes with your care team.'));
  LShell.appendChild(LBody);

  // Footer Actions
  LActions := MakeEl('div', 'news-ing-modal-actions');
  if LRecCount > 0 then
  begin
    LRecipesBtn := MakeEl('button', 'news-btn-primary',
      'Browse ' + IntToStr(LRecCount) + ' recipes');
    LRecipesBtn.setAttribute('type', 'button');
    BindNewsEvent(LRecipesBtn, 'click',
      function(AEvent: TEventListenerEvent): Boolean
      var
        LTargetIng: String;
      begin
        LTargetIng := LKey;
        CloseIngredientModal;
        if FRecipesModal = nil then
        begin
          FRecipesModal := TOracleRecipesModal.Create;
          FRecipesModal.SetResearchPool(FResearchPool);
        end;
        FRecipesModal.Open(LTargetIng, nil);
        Result := False;
      end);
    LActions.appendChild(LRecipesBtn);
  end;

  if LInfo.InPool then
    LResearchUrl := ResearchIngredientURL(LInfo)
  else
    LResearchUrl := OracleBasePath + '?ingredient=' + EncodeURIComponentNews(LKey);
  LActions.appendChild(MakeLink(LResearchUrl, 'news-btn-secondary', 'Explore full research →', False));

  LCloseFooterBtn := MakeEl('button', 'news-btn-ghost', 'Close');
  LCloseFooterBtn.setAttribute('type', 'button');
  BindNewsEvent(LCloseFooterBtn, 'click',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      CloseIngredientModal;
      Result := False;
    end);
  LActions.appendChild(LCloseFooterBtn);
  LShell.appendChild(LActions);

  FModalDialog.appendChild(LShell);
end;

procedure TOracleNewsPage.BindGlobalEvents;
begin
  if FGlobalBound then
    Exit;
  FGlobalBound := True;
  BindNewsEvent(window, 'scroll',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      if (FHoverEl <> nil) and (not FHoverEl.hidden) then
        HideHoverCard;
      Result := True;
    end);
  BindNewsEvent(window, 'resize',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      if (FHoverEl <> nil) and (not FHoverEl.hidden) then
        HideHoverCard;
      Result := True;
    end);
  BindNewsEvent(document, 'keydown',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      if TJSKeyboardEvent(AEvent).key = 'Escape' then
        HideHoverCard;
      Result := True;
    end);
end;

procedure TOracleNewsPage.BindIngredientChip(AElement: TJSHTMLElement; const ACanonical: String);
var
  LKey: String;
begin
  if AElement = nil then
    Exit;
  LKey := NormalizeRecipeIngredient(ACanonical);
  ApplyChipTheme(AElement, LKey);
  AElement.setAttribute('aria-haspopup', 'dialog');

  BindNewsEvent(AElement, 'pointerenter',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      if TJSPointerEvent(AEvent).pointerType = 'mouse' then
        ShowHoverCard(AElement, LKey);
      Result := True;
    end);
  BindNewsEvent(AElement, 'pointerleave',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      if TJSPointerEvent(AEvent).pointerType = 'mouse' then
        ScheduleHoverHide;
      Result := True;
    end);
  BindNewsEvent(AElement, 'focus',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      ShowHoverCard(AElement, LKey);
      Result := True;
    end);
  BindNewsEvent(AElement, 'blur',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      ScheduleHoverHide;
      Result := True;
    end);
  BindNewsEvent(AElement, 'click',
    function(AEvent: TEventListenerEvent): Boolean
    begin
      AEvent.preventDefault;
      AEvent.stopPropagation;
      OpenIngredientModal(LKey, AElement);
      Result := False;
    end);
end;

function TOracleNewsPage.CreateInlineContent(const AText: String): TJSHTMLElement;
var
  LSpan: TJSHTMLElement;
  LTokens: TNewsInlineTokens;
  LIndex: Integer;
  LTok: TNewsInlineToken;
  LChip: TJSHTMLElement;
  LDot: TJSHTMLElement;
begin
  LSpan := MakeEl('span');
  LTokens := ParseNewsInlineTokens(AText);
  for LIndex := 0 to High(LTokens) do
  begin
    LTok := LTokens[LIndex];
    case LTok.Kind of
      nikText:
        LSpan.appendChild(document.createTextNode(LTok.Text));
      nikBold:
        LSpan.appendChild(MakeEl('strong', '', LTok.Text));
      nikItalic:
        LSpan.appendChild(MakeEl('em', '', LTok.Text));
      nikCode:
        LSpan.appendChild(MakeEl('code', '', LTok.Text));
      nikLink:
        LSpan.appendChild(MakeLink(LTok.Target, 'news-inline-link', LTok.Text, True));
      nikIngredient:
        begin
          LChip := MakeEl('button', 'news-ing-ref');
          LChip.setAttribute('type', 'button');
          LDot := MakeEl('span', 'news-ing-dot');
          LDot.setAttribute('aria-hidden', 'true');
          LChip.appendChild(LDot);
          LChip.appendChild(document.createTextNode(LTok.Text));
          BindIngredientChip(LChip, LTok.Target);
          LSpan.appendChild(LChip);
        end;
    end;
  end;
  Result := LSpan;
end;

function TOracleNewsPage.CreateMasthead(const AStatusText: String): TJSHTMLElement;
var
  LHeader, LBrandGroup, LBrandLink, LHatSpan, LRight, LNav: TJSHTMLElement;
  LBase: String;
  LNewsLink, LHomeLink, LRssLink: TJSHTMLAnchorElement;
begin
  LBase := OracleBasePath;
  LHeader := MakeEl('header', 'news-masthead');

  LBrandGroup := MakeEl('div', 'news-brand-group');
  LBrandLink := MakeLink(LBase, 'news-brand-link', '', False);
  LBrandLink.setAttribute('aria-label', 'The Parkinson’s Cookbook');
  LBrandLink.appendChild(document.createTextNode('The '));
  LHatSpan := MakeEl('span', 'brand-p', 'P');
  LBrandLink.appendChild(LHatSpan);
  LBrandLink.appendChild(document.createTextNode('arkinson’s Cookbook'));
  LBrandGroup.appendChild(LBrandLink);
  LBrandGroup.appendChild(MakeEl('p', 'news-brand-subtitle', 'Everyday food notes, recipes & research'));
  LHeader.appendChild(LBrandGroup);

  LRight := MakeEl('div', 'news-masthead-right');
  LNav := MakeEl('nav', 'news-top-nav');
  LNav.setAttribute('aria-label', 'Primary navigation');
  LHomeLink := MakeLink(LBase, 'news-nav-pill', 'Research & Recipes', False);
  LNewsLink := MakeLink(LBase + 'news/', 'news-nav-pill news-nav-pill-active', 'News', False);
  LNewsLink.setAttribute('aria-current', 'page');
  LRssLink := MakeLink(LBase + 'news/feed.xml', 'news-nav-pill news-nav-rss', 'RSS', True);
  LNav.appendChild(LHomeLink);
  LNav.appendChild(LNewsLink);
  LNav.appendChild(LRssLink);
  LRight.appendChild(LNav);
  if AStatusText <> '' then
    LRight.appendChild(MakeEl('p', 'news-masthead-status', AStatusText));
  LHeader.appendChild(LRight);

  Result := LHeader;
end;

function TOracleNewsPage.CollectRelatedRecipes(AArticle: TNewsArticle): TRecipeArray;
var
  LIndex: Integer;
  LRec: TRecipe;
  LLen: Integer;
  LAllIngs: TNewsStrings;
  LMatches: TRecipeArray;
  LDup: Boolean;
  LCheck: Integer;
begin
  Result := nil;
  if (AArticle = nil) or (FRecipesCatalog = nil) then
    Exit;

  // 1. Explicit curated related_recipes IDs first (up to 4)
  for LIndex := 0 to High(AArticle.RelatedRecipes) do
  begin
    if Length(Result) >= 4 then
      Break;
    LRec := FRecipesCatalog.FindById(AArticle.RelatedRecipes[LIndex]);
    if LRec <> nil then
    begin
      LLen := Length(Result);
      SetLength(Result, LLen + 1);
      Result[LLen] := LRec;
    end;
  end;

  // 2. Fallback: fill up to 4 recipes matching article's featured/mentioned ingredients
  if Length(Result) < 3 then
  begin
    LAllIngs := AArticle.AllIngredients;
    for LIndex := 0 to High(LAllIngs) do
    begin
      if Length(Result) >= 4 then
        Break;
      LMatches := FRecipesCatalog.QueryByCoreIngredient(LAllIngs[LIndex]);
      if Length(LMatches) > 0 then
      begin
        LRec := LMatches[0];
        LDup := False;
        for LCheck := 0 to High(Result) do
          if Result[LCheck].Id = LRec.Id then
            LDup := True;
        if not LDup then
        begin
          LLen := Length(Result);
          SetLength(Result, LLen + 1);
          Result[LLen] := LRec;
        end;
      end;
    end;
  end;
end;

function TOracleNewsPage.BuildRelatedRecipesSidebar(AArticle: TNewsArticle): TJSHTMLElement;
var
  LAside, LPanel, LCard, LMeta, LPills, LMoreBtn, LAboutCard: TJSHTMLElement;
  LRecipes: TRecipeArray;
  LIndex, LIngIdx, LMaxPills: Integer;
  LRec: TRecipe;
  LBase, LRecipeUrl, LLeadIng: String;
  LAllIngs: TNewsStrings;
  LPill: TJSHTMLElement;
begin
  LBase := OracleBasePath;
  LAside := MakeEl('aside', 'news-sidebar');
  LAside.setAttribute('aria-label', 'Related recipes and resources');

  LPanel := MakeEl('section', 'news-sidebar-panel');
  LPanel.appendChild(MakeEl('h2', 'news-sidebar-heading', 'Related Recipes'));
  LPanel.appendChild(MakeEl('p', 'news-sidebar-sub',
    'Parkinson’s-friendly dishes built around ingredients featured in this article.'));

  if not FRecipesLoaded then
  begin
    LPanel.appendChild(MakeEl('p', 'news-sidebar-loading', 'Loading related recipes…'));
  end
  else
  begin
    LRecipes := CollectRelatedRecipes(AArticle);
    if Length(LRecipes) = 0 then
    begin
      LPanel.appendChild(MakeEl('p', 'news-sidebar-empty',
        'No direct recipe matches yet—explore the full recipe cookbook from the main workbench.'));
    end
    else
    begin
      for LIndex := 0 to High(LRecipes) do
      begin
        LRec := LRecipes[LIndex];
        LRecipeUrl := LBase + '?recipe=' + EncodeURIComponentNews(LRec.Id);
        LCard := MakeEl('article', 'news-recipe-card');

        LMeta := MakeEl('div', 'news-recipe-meta');
        LMeta.appendChild(MakeEl('span', 'news-recipe-cat', RecipeCategoryLabel(LRec.Category)));
        LMeta.appendChild(MakeEl('span', 'news-recipe-time',
          RecipeEffortLabel(LRec.Effort) + ' · ' + FormatMinutesLabel(LRec.TotalMinutes)));
        LCard.appendChild(LMeta);

        LPill := MakeEl('h3', 'news-recipe-title');
        LPill.appendChild(MakeLink(LRecipeUrl, 'news-recipe-title-link', LRec.Title, True));
        LCard.appendChild(LPill);
        LCard.appendChild(MakeEl('p', 'news-recipe-summary', LRec.Summary));

        LPills := MakeEl('div', 'news-recipe-ings');
        LMaxPills := Min(Length(LRec.Ingredients), 4);
        for LIngIdx := 0 to LMaxPills - 1 do
        begin
          LPill := MakeEl('button', 'news-ing-ref news-ing-ref-compact');
          LPill.setAttribute('type', 'button');
          LPill.appendChild(MakeEl('span', 'news-ing-dot'));
          LPill.appendChild(document.createTextNode(Capitalized(LRec.Ingredients[LIngIdx])));
          BindIngredientChip(LPill, LRec.Ingredients[LIngIdx]);
          LPills.appendChild(LPill);
        end;
        LCard.appendChild(LPills);

        LCard.appendChild(MakeLink(LRecipeUrl, 'news-recipe-cta', 'Open full recipe →', True));
        LPanel.appendChild(LCard);
      end;

      // Offer one-click access to the WFC recipe browser for the lead featured ingredient
      LAllIngs := AArticle.AllIngredients;
      LLeadIng := '';
      for LIndex := 0 to High(LAllIngs) do
        if RecipeCountFor(LAllIngs[LIndex]) > 0 then
        begin
          LLeadIng := LAllIngs[LIndex];
          Break;
        end;
      if LLeadIng <> '' then
      begin
        LMoreBtn := MakeEl('button', 'news-sidebar-more-btn',
          'Explore all ' + IntToStr(RecipeCountFor(LLeadIng)) + ' ' + LLeadIng + ' recipes');
        LMoreBtn.setAttribute('type', 'button');
        BindNewsEvent(LMoreBtn, 'click',
          function(AEvent: TEventListenerEvent): Boolean
          begin
            if FRecipesModal = nil then
            begin
              FRecipesModal := TOracleRecipesModal.Create;
              FRecipesModal.SetResearchPool(FResearchPool);
            end;
            FRecipesModal.Open(LLeadIng, LMoreBtn);
            Result := False;
          end);
        LPanel.appendChild(LMoreBtn);
      end;
    end;
  end;
  LAside.appendChild(LPanel);

  // Compact attribution & feed card
  LAboutCard := MakeEl('section', 'news-sidebar-panel news-sidebar-about');
  LAboutCard.appendChild(MakeEl('h2', 'news-sidebar-heading', 'Open Research Project'));
  LPill := MakeEl('p', 'news-sidebar-sub',
    'Every article is distilled from our open chronological literature archive by ');
  LPill.appendChild(MakeLink(AArticle.AuthorUrl, 'news-inline-link', AArticle.Author, True));
  LPill.appendChild(document.createTextNode(' with full study links and honest uncertainty notes.'));
  LAboutCard.appendChild(LPill);
  LAboutCard.appendChild(MakeLink(LBase + 'news/feed.xml', 'news-sidebar-feed-link',
    'Subscribe via RSS feed ↗', True));
  LAside.appendChild(LAboutCard);

  Result := LAside;
end;

procedure TOracleNewsPage.RenderIndex(AHost: TJSHTMLElement);
var
  LWrap, LHero, LGrid, LCard, LMeta, LChips, LFooter: TJSHTMLElement;
  LIndex, LIngIdx, LMaxIngs: Integer;
  LArticle: TNewsArticle;
  LBase, LArticleHref: String;
  LAllIngs: TNewsStrings;
  LChip: TJSHTMLElement;
begin
  LBase := OracleBasePath;
  document.title := 'News & Caregiver Research Digests · The Parkinson’s Cookbook';
  AHost.innerHTML := '';
  AHost.appendChild(CreateMasthead(IntToStr(FNewsCatalog.Count) + ' caregiver digests'));

  LWrap := MakeEl('div', 'news-page-wrap');

  LHero := MakeEl('section', 'news-index-hero');
  LHero.appendChild(MakeEl('p', 'news-eyebrow', 'Food-First Parkinson’s Research'));
  LHero.appendChild(MakeEl('h1', 'news-index-title', 'News & Caregiver Research Digests'));
  LHero.appendChild(MakeEl('p', 'news-index-lead',
    'Plain-language breakdowns of recent Parkinson’s nutrition studies, written for caregivers and families. Hover or tap any highlighted ingredient for quick evidence notes, or jump straight into matching recipes.'));
  LWrap.appendChild(LHero);

  LGrid := MakeEl('div', 'news-card-grid');
  for LIndex := 0 to FNewsCatalog.Count - 1 do
  begin
    LArticle := FNewsCatalog[LIndex];
    LArticleHref := LBase + 'news/' + LArticle.Slug + '/';
    LCard := MakeEl('article', 'news-index-card');

    LMeta := MakeEl('div', 'news-article-meta');
    LMeta.appendChild(MakeEl('span', 'news-category-pill', LArticle.Category));
    LMeta.appendChild(MakeEl('span', 'news-meta-sep',
      FormatNewsDisplayDate(LArticle.Published) + ' · ' +
      IntToStr(LArticle.ReadingMinutes) + ' min read'));
    LCard.appendChild(LMeta);

    LChip := MakeEl('h2', 'news-card-title');
    LChip.appendChild(MakeLink(LArticleHref, 'news-card-title-link', LArticle.Title, False));
    LCard.appendChild(LChip);
    LCard.appendChild(MakeEl('p', 'news-card-summary', LArticle.Summary));

    // Interactive ingredient preview pills right on the index card
    LAllIngs := LArticle.AllIngredients;
    if Length(LAllIngs) > 0 then
    begin
      LChips := MakeEl('div', 'news-card-ingredients');
      LMaxIngs := Min(Length(LAllIngs), 6);
      for LIngIdx := 0 to LMaxIngs - 1 do
      begin
        LChip := MakeEl('button', 'news-ing-ref news-ing-ref-compact');
        LChip.setAttribute('type', 'button');
        LChip.appendChild(MakeEl('span', 'news-ing-dot'));
        LChip.appendChild(document.createTextNode(Capitalized(LAllIngs[LIngIdx])));
        BindIngredientChip(LChip, LAllIngs[LIngIdx]);
        LChips.appendChild(LChip);
      end;
      LCard.appendChild(LChips);
    end;

    LFooter := MakeEl('div', 'news-card-footer');
    LChip := MakeEl('span', 'news-card-byline', 'By ');
    LChip.appendChild(MakeLink(LArticle.AuthorUrl, 'news-author-link', LArticle.Author, True));
    LFooter.appendChild(LChip);
    if Length(LArticle.RelatedRecipes) > 0 then
      LFooter.appendChild(MakeEl('span', 'news-card-recipe-count',
        IntToStr(Length(LArticle.RelatedRecipes)) + ' related recipes'));
    LFooter.appendChild(MakeLink(LArticleHref, 'news-read-more', 'Read digest →', False));
    LCard.appendChild(LFooter);

    LGrid.appendChild(LCard);
  end;
  LWrap.appendChild(LGrid);
  AHost.appendChild(LWrap);
end;

procedure TOracleNewsPage.RenderArticle(AHost: TJSHTMLElement; AArticle: TNewsArticle);
var
  LWrap, LLayout, LMain, LTopMeta, LByline, LTakeawaysBox, LTakeList: TJSHTMLElement;
  LBody, LListEl, LQuoteEl, LIngBox, LIngWrap, LRefsSec, LRefList, LRefLi, LRefLinks: TJSHTMLElement;
  LBlocks: TNewsBlocks;
  LIndex, LItemIdx: Integer;
  LBlock: TNewsBlock;
  LAllIngs: TNewsStrings;
  LChip: TJSHTMLElement;
  LBase, LArchiveHref: String;
  LRef: TNewsReference;
  LRev: String;
begin
  LBase := OracleBasePath;
  document.title := AArticle.Title + ' · News · The Parkinson’s Cookbook';
  AHost.innerHTML := '';
  AHost.appendChild(CreateMasthead(AArticle.Category + ' · ' + FormatNewsDisplayDate(AArticle.Published)));

  LWrap := MakeEl('div', 'news-page-wrap');
  LLayout := MakeEl('div', 'news-article-layout');
  LMain := MakeEl('article', 'news-article-card');

  // Breadcrumb + metadata
  LTopMeta := MakeEl('div', 'news-article-top');
  LTopMeta.appendChild(MakeLink(LBase + 'news/', 'news-back-link', '← All News', False));
  LTopMeta.appendChild(MakeEl('span', 'news-category-pill', AArticle.Category));
  LTopMeta.appendChild(MakeEl('span', 'news-meta-sep',
    FormatNewsDisplayDate(AArticle.Published) + ' · ' +
    IntToStr(AArticle.ReadingMinutes) + ' min read'));
  LMain.appendChild(LTopMeta);

  LMain.appendChild(MakeEl('h1', 'news-article-title', AArticle.Title));
  if AArticle.Subtitle <> '' then
    LMain.appendChild(MakeEl('p', 'news-article-subtitle', AArticle.Subtitle));

  LByline := MakeEl('div', 'news-article-byline');
  LChip := MakeEl('span', 'news-byline-author', 'By ');
  LChip.appendChild(MakeLink(AArticle.AuthorUrl, 'news-author-link', AArticle.Author, True));
  LByline.appendChild(LChip);
  LByline.appendChild(MakeEl('span', 'news-byline-hint',
    'Tip: hover or click any highlighted ingredient for quick evidence lean, possible easing notes, and recipes.'));
  LMain.appendChild(LByline);

  // Caregiver takeaways callout
  if Length(AArticle.Takeaways) > 0 then
  begin
    LTakeawaysBox := MakeEl('section', 'news-takeaways-box');
    LTakeawaysBox.appendChild(MakeEl('h2', 'news-takeaways-title', 'Caregiver Takeaways at a Glance'));
    LTakeList := MakeEl('ul', 'news-takeaways-list');
    for LIndex := 0 to High(AArticle.Takeaways) do
    begin
      LRefLi := MakeEl('li');
      LRefLi.appendChild(CreateInlineContent(AArticle.Takeaways[LIndex]));
      LTakeList.appendChild(LRefLi);
    end;
    LTakeawaysBox.appendChild(LTakeList);
    LMain.appendChild(LTakeawaysBox);
  end;

  // Article body blocks with reusable inline ingredient references
  LBody := MakeEl('div', 'news-article-body');
  LBlocks := ParseNewsMarkdownBlocks(AArticle.BodyMarkdown);
  for LIndex := 0 to High(LBlocks) do
  begin
    LBlock := LBlocks[LIndex];
    case LBlock.Kind of
      nbkHeading2:
        begin
          LListEl := MakeEl('h2');
          LListEl.appendChild(CreateInlineContent(LBlock.Text));
          LBody.appendChild(LListEl);
        end;
      nbkHeading3:
        begin
          LListEl := MakeEl('h3');
          LListEl.appendChild(CreateInlineContent(LBlock.Text));
          LBody.appendChild(LListEl);
        end;
      nbkParagraph:
        begin
          LListEl := MakeEl('p');
          LListEl.appendChild(CreateInlineContent(LBlock.Text));
          LBody.appendChild(LListEl);
        end;
      nbkQuote:
        begin
          LQuoteEl := MakeEl('blockquote', 'news-article-quote');
          LListEl := MakeEl('p');
          LListEl.appendChild(CreateInlineContent(LBlock.Text));
          LQuoteEl.appendChild(LListEl);
          LBody.appendChild(LQuoteEl);
        end;
      nbkBulletList:
        begin
          LListEl := MakeEl('ul');
          for LItemIdx := 0 to High(LBlock.Items) do
          begin
            LRefLi := MakeEl('li');
            LRefLi.appendChild(CreateInlineContent(LBlock.Items[LItemIdx]));
            LListEl.appendChild(LRefLi);
          end;
          LBody.appendChild(LListEl);
        end;
      nbkNumberedList:
        begin
          LListEl := MakeEl('ol');
          for LItemIdx := 0 to High(LBlock.Items) do
          begin
            LRefLi := MakeEl('li');
            LRefLi.appendChild(CreateInlineContent(LBlock.Items[LItemIdx]));
            LListEl.appendChild(LRefLi);
          end;
          LBody.appendChild(LListEl);
        end;
    end;
  end;
  LMain.appendChild(LBody);

  // Ingredients index tray
  LAllIngs := AArticle.AllIngredients;
  if Length(LAllIngs) > 0 then
  begin
    LIngBox := MakeEl('section', 'news-ingredients-tray');
    LIngBox.appendChild(MakeEl('h2', 'news-tray-title', 'Ingredients Mentioned in This Article'));
    LIngBox.appendChild(MakeEl('p', 'news-tray-sub',
      'Hover or click any ingredient to inspect its evidence lean, possible symptom easing, and recipes.'));
    LIngWrap := MakeEl('div', 'news-tray-chips');
    for LIndex := 0 to High(LAllIngs) do
    begin
      LChip := MakeEl('button', 'news-ing-ref');
      LChip.setAttribute('type', 'button');
      LChip.appendChild(MakeEl('span', 'news-ing-dot'));
      LChip.appendChild(document.createTextNode(Capitalized(LAllIngs[LIndex])));
      BindIngredientChip(LChip, LAllIngs[LIndex]);
      LIngWrap.appendChild(LChip);
    end;
    LIngBox.appendChild(LIngWrap);
    LMain.appendChild(LIngBox);
  end;

  // References
  if Length(AArticle.References) > 0 then
  begin
    LRev := ReadOracleMeta('oracle-revision');
    LRefsSec := MakeEl('section', 'news-references');
    LRefsSec.appendChild(MakeEl('h2', 'news-refs-title', 'References & Verified Sources'));
    LRefList := MakeEl('ol', 'news-refs-list');
    for LIndex := 0 to High(AArticle.References) do
    begin
      LRef := AArticle.References[LIndex];
      LRefLi := MakeEl('li', 'news-ref-item');
      LRefLi.appendChild(MakeEl('p', 'news-ref-citation', LRef.Citation));
      LRefLinks := MakeEl('div', 'news-ref-links');
      if LRef.Identifier <> '' then
        LRefLinks.appendChild(MakeEl('span', 'news-ref-id', LRef.Identifier));
      if LRef.Url <> '' then
        LRefLinks.appendChild(MakeLink(LRef.Url, 'news-ref-link', 'Published record ↗', True));
      if LRef.ArchivePath <> '' then
      begin
        if LRev <> '' then
          LArchiveHref := AArticle.AuthorUrl + '/blob/' + LRev + '/' + LRef.ArchivePath
        else
          LArchiveHref := AArticle.AuthorUrl + '/blob/master/' + LRef.ArchivePath;
        LRefLinks.appendChild(MakeLink(LArchiveHref, 'news-ref-link', 'Archive source ↗', True));
      end;
      LRefLi.appendChild(LRefLinks);
      LRefList.appendChild(LRefLi);
    end;
    LRefsSec.appendChild(LRefList);
    LMain.appendChild(LRefsSec);
  end;

  LMain.appendChild(MakeEl('p', 'news-caregiver-disclaimer',
    'Informational resource only: This article summarizes published research for caregivers and families and is not medical advice. Always consult a neurologist, pharmacist, or registered dietitian before making significant diet or supplement changes alongside Parkinson’s medications.'));

  LLayout.appendChild(LMain);
  LLayout.appendChild(BuildRelatedRecipesSidebar(AArticle));
  LWrap.appendChild(LLayout);
  AHost.appendChild(LWrap);
end;

procedure TOracleNewsPage.RenderLoading(const AMessage: String);
var
  LHost, LWrap, LCard: TJSHTMLElement;
begin
  LHost := TJSHTMLElement(document.getElementById('oracle'));
  if LHost = nil then
    Exit;
  LHost.innerHTML := '';
  LHost.appendChild(CreateMasthead('Loading news…'));
  LWrap := MakeEl('div', 'news-page-wrap');
  LCard := MakeEl('section', 'news-state-card');
  LCard.appendChild(MakeEl('h1', 'news-state-title', 'Loading News'));
  LCard.appendChild(MakeEl('p', '', AMessage));
  LWrap.appendChild(LCard);
  LHost.appendChild(LWrap);
end;

procedure TOracleNewsPage.RenderError(const ATitle, AMessage: String);
var
  LHost, LWrap, LCard: TJSHTMLElement;
begin
  LHost := TJSHTMLElement(document.getElementById('oracle'));
  if LHost = nil then
    Exit;
  LHost.innerHTML := '';
  LHost.appendChild(CreateMasthead('News'));
  LWrap := MakeEl('div', 'news-page-wrap');
  LCard := MakeEl('section', 'news-state-card');
  LCard.appendChild(MakeEl('h1', 'news-state-title', ATitle));
  LCard.appendChild(MakeEl('p', '', AMessage));
  LCard.appendChild(MakeLink(OracleBasePath + 'news/', 'news-btn-secondary', 'Back to News index', False));
  LWrap.appendChild(LCard);
  LHost.appendChild(LWrap);
end;

procedure TOracleNewsPage.Render;
var
  LHost: TJSHTMLElement;
  LArticle: TNewsArticle;
begin
  LHost := TJSHTMLElement(document.getElementById('oracle'));
  if LHost = nil then
    Exit;
  if FNewsLoading then
  begin
    RenderLoading('Loading caregiver research digests…');
    Exit;
  end;
  if (FNewsError <> '') or (FNewsCatalog = nil) then
  begin
    RenderError('News temporarily unavailable', FNewsError);
    Exit;
  end;
  if FActiveSlug <> '' then
  begin
    LArticle := FNewsCatalog.FindBySlug(FActiveSlug);
    if LArticle = nil then
      RenderError('Article not found',
        'We could not find a news digest matching "' + FActiveSlug + '".')
    else
      RenderArticle(LHost, LArticle);
  end
  else
    RenderIndex(LHost);
end;

procedure TOracleNewsPage.RefreshRelatedRecipesSidebar;
var
  LArticle: TNewsArticle;
  LOldSidebar: TJSElement;
  LParent: TJSNode;
  LNewSidebar: TJSHTMLElement;
begin
  if (FActiveSlug = '') or (FNewsCatalog = nil) then
    Exit;
  LArticle := FNewsCatalog.FindBySlug(FActiveSlug);
  if LArticle = nil then
    Exit;
  LOldSidebar := document.querySelector('.news-article-layout > .news-sidebar');
  if (LOldSidebar <> nil) and (LOldSidebar.parentNode <> nil) then
  begin
    LParent := LOldSidebar.parentNode;
    LNewSidebar := BuildRelatedRecipesSidebar(LArticle);
    LParent.replaceChild(LNewSidebar, LOldSidebar);
  end;
end;

procedure TOracleNewsPage.EnsureRecipesLoaded;
begin
  if (FRecipesCatalog <> nil) or FRecipesLoading then
    Exit;
  FRecipesLoading := True;
  GetOracleAsset(OracleBasePath + 'recipes.json',
    procedure(AData: TJSObject; const AError: String)
    var
      LLoaded: TRecipeCatalog;
    begin
      FRecipesLoading := False;
      if (AError = '') and (AData <> nil) then
      begin
        LLoaded := TRecipeCatalog.Create;
        try
          LLoaded.LoadFromJSObject(AData, False);
          FRecipesCatalog.Free;
          FRecipesCatalog := LLoaded;
          LLoaded := nil;
        except
          LLoaded.Free;
        end;
      end;
      FRecipesLoaded := True;
      if not FNewsLoading then
        RefreshRelatedRecipesSidebar;
      if (FHoverEl <> nil) and (not FHoverEl.hidden) and
        (FHoverIngredient <> '') and (FHoverAnchor <> nil) then
        ShowHoverCard(FHoverAnchor, FHoverIngredient);
      if (FModalDialog <> nil) and DialogIsOpen(FModalDialog) and
        (FModalIngredient <> '') then
        RenderIngredientModalContent;
    end);
end;

procedure TOracleNewsPage.Mount(const ASlug: String);
var
  LHost: TJSHTMLElement;
begin
  FActiveSlug := NormalizeNewsSlug(ASlug);
  FNewsLoading := True;
  FNewsError := '';
  FRecipesLoading := False;
  FRecipesLoaded := False;
  BindGlobalEvents;

  LHost := TJSHTMLElement(document.getElementById('oracle'));
  if LHost <> nil then
    LHost.setAttribute('data-oracle-news-page', 'true');
  document.body.setAttribute('data-oracle-news-page', 'true');

  // Load research pool for instant evidence-lean chip tinting.
  if Assigned(FCallTool) then
    FCallTool('oracle_filter_options', TJSObject.new,
      procedure(AData: TJSObject; const AError: String)
      begin
        if (AError = '') and (AData <> nil) then
        begin
          FResearchPool.LoadFromFilterIngredients(VocabularyItems(AData, 'ingredients'));
          if FRecipesModal <> nil then
            FRecipesModal.SetResearchPool(FResearchPool);
          RefreshAllIngredientChips;
          if (FHoverEl <> nil) and (not FHoverEl.hidden) and
            (FHoverIngredient <> '') and (FHoverAnchor <> nil) then
            ShowHoverCard(FHoverAnchor, FHoverIngredient);
          if (FModalDialog <> nil) and DialogIsOpen(FModalDialog) and
            (FModalIngredient <> '') then
            RenderIngredientModalContent;
        end;
      end);

  // Load news.json first; on article pages, also load recipes.json for the related recipes sidebar.
  if FActiveSlug <> '' then
    EnsureRecipesLoaded;

  // Load news.json and render interactive News UI.
  GetOracleAsset(OracleBasePath + 'news.json',
    procedure(AData: TJSObject; const AError: String)
    var
      LLoaded: TNewsCatalog;
    begin
      FNewsLoading := False;
      if AError <> '' then
      begin
        FNewsError := 'Unable to load news digests right now. Please try refreshing the page.';
      end
      else
      begin
        LLoaded := TNewsCatalog.Create;
        try
          LLoaded.LoadFromJSObject(AData, False);
          FNewsCatalog.Free;
          FNewsCatalog := LLoaded;
          LLoaded := nil;
        except
          on E: Exception do
          begin
            LLoaded.Free;
            FNewsError := 'Unable to read news catalog: ' + E.Message;
          end;
        end;
      end;
      Render;
    end);
end;

end.
