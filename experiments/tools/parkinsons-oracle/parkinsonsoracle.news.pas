{ Copyright (c) 2026 beat-parkinsons contributors. All rights reserved. }
unit parkinsonsoracle.news;

{$mode delphi}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, fpjson, {$IFDEF PAS2JS}JS,{$ENDIF} parkinsonsoracle.recipes;

const
  CNewsSchema = 'parkinsons-oracle-news-1';
  CDefaultNewsAuthor = 'beat-parkinsons';
  CDefaultNewsAuthorUrl = 'https://github.com/mr-highball/beat-parkinsons';
  CDefaultSiteOrigin = 'https://parkinsonscookbook.com';

type
  TNewsStrings = array of String;

  TNewsInlineKind = (
    nikText,
    nikBold,
    nikItalic,
    nikCode,
    nikLink,
    nikIngredient
  );

  TNewsInlineToken = record
    Kind: TNewsInlineKind;
    Text: String;
    Target: String;
  end;
  TNewsInlineTokens = array of TNewsInlineToken;

  TNewsBlockKind = (
    nbkHeading2,
    nbkHeading3,
    nbkParagraph,
    nbkBulletList,
    nbkNumberedList,
    nbkQuote
  );

  TNewsBlock = record
    Kind: TNewsBlockKind;
    Text: String;
    Items: TNewsStrings;
  end;
  TNewsBlocks = array of TNewsBlock;

  TNewsReference = record
    Id: Integer;
    Citation: String;
    Url: String;
    Identifier: String;
    ArchivePath: String;
  end;
  TNewsReferences = array of TNewsReference;

  TNewsArticle = class(TObject)
  private
    FSlug: String;
    FTitle: String;
    FSubtitle: String;
    FPublished: String;
    FUpdated: String;
    FAuthor: String;
    FAuthorUrl: String;
    FCategory: String;
    FReadingMinutes: Integer;
    FSummary: String;
    FTakeaways: TNewsStrings;
    FTags: TNewsStrings;
    FRelatedRecipes: TNewsStrings;
    FFeaturedIngredients: TNewsStrings;
    FMentionedIngredients: TNewsStrings;
    FBodyMarkdown: String;
    FReferences: TNewsReferences;
  public
    property Slug: String read FSlug write FSlug;
    property Title: String read FTitle write FTitle;
    property Subtitle: String read FSubtitle write FSubtitle;
    property Published: String read FPublished write FPublished;
    property Updated: String read FUpdated write FUpdated;
    property Author: String read FAuthor write FAuthor;
    property AuthorUrl: String read FAuthorUrl write FAuthorUrl;
    property Category: String read FCategory write FCategory;
    property ReadingMinutes: Integer read FReadingMinutes write FReadingMinutes;
    property Summary: String read FSummary write FSummary;
    property Takeaways: TNewsStrings read FTakeaways write FTakeaways;
    property Tags: TNewsStrings read FTags write FTags;
    property RelatedRecipes: TNewsStrings read FRelatedRecipes write FRelatedRecipes;
    property FeaturedIngredients: TNewsStrings read FFeaturedIngredients write FFeaturedIngredients;
    property MentionedIngredients: TNewsStrings read FMentionedIngredients write FMentionedIngredients;
    property BodyMarkdown: String read FBodyMarkdown write FBodyMarkdown;
    property References: TNewsReferences read FReferences write FReferences;

    function EffectiveUpdated: String;
    function AllIngredients: TNewsStrings;
    function Clone: TNewsArticle;
    function ToJSON: TJSONObject;
    class function FromJSON(AObject: TJSONObject): TNewsArticle;
  end;

  TNewsArticleArray = array of TNewsArticle;

  TNewsCatalog = class(TObject)
  private
    FSchema: String;
    FArticles: TNewsArticleArray;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TNewsArticle;
    procedure SortArticles;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Add(AArticle: TNewsArticle);
    function FindBySlug(const ASlug: String): TNewsArticle;
    function LatestDate: String;
    function ToJSON: TJSONObject;
    function ToJSONString(AFormatted: Boolean = False): String;
    procedure LoadFromJSON(AData: TJSONObject; AAppend: Boolean = False);
    procedure LoadFromJSONString(const AText: String; AAppend: Boolean = False);
    {$IFDEF PAS2JS}
    procedure LoadFromJSObject(AData: TJSObject; AAppend: Boolean = False);
    {$ELSE}
    class function ParseMarkdownArticle(const AMarkdown, ASourceName: String): TNewsArticle;
    procedure LoadFromMarkdownFile(const AFilePath: String; AAppend: Boolean = True);
    procedure LoadFromDirectory(const ADirectory: String);
    procedure SaveToFile(const AFilePath: String; AFormatted: Boolean = False);
    {$ENDIF}
    property Schema: String read FSchema;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TNewsArticle read GetItem; default;
  end;

function ResolveNewsRelatedRecipes(AArticle: TNewsArticle;
  ARecipes: TRecipeCatalog): TRecipeArray;
function NormalizeNewsSlug(const AValue: String): String;
function IsValidNewsDate(const AValue: String): Boolean;
function FormatNewsDisplayDate(const AIsoDate: String): String;
function FormatNewsRfc822Date(const AIsoDate: String): String;
function ParseNewsInlineTokens(const AText: String): TNewsInlineTokens;
function ParseNewsMarkdownBlocks(const AMarkdown: String): TNewsBlocks;
function ExtractMentionedIngredients(const AMarkdown: String): TNewsStrings;
function EscapeHtmlText(const AText: String): String;
function EscapeXmlText(const AText: String): String;
function RenderNewsInlineToStaticHtml(const AText, ABasePath: String): String;
function RenderNewsMarkdownToStaticHtml(const AMarkdown, ABasePath: String): String;

implementation

uses
  StrUtils, DateUtils {$IFNDEF PAS2JS}, jsonparser, jsonscanner{$ENDIF};

function NormalizeNewlines(const AText: String): String;
begin
  Result := StringReplace(AText, #13#10, #10, [rfReplaceAll]);
  Result := StringReplace(Result, #13, #10, [rfReplaceAll]);
end;

procedure AppendUniqueString(var AList: TNewsStrings; const AValue: String);
var
  LIndex: Integer;
  LLen: Integer;
  LClean: String;
begin
  LClean := Trim(AValue);
  if LClean = '' then
    Exit;
  for LIndex := 0 to High(AList) do
    if AList[LIndex] = LClean then
      Exit;
  LLen := Length(AList);
  SetLength(AList, LLen + 1);
  AList[LLen] := LClean;
end;

procedure AppendString(var AList: TNewsStrings; const AValue: String);
var
  LLen: Integer;
begin
  LLen := Length(AList);
  SetLength(AList, LLen + 1);
  AList[LLen] := AValue;
end;

function CopyStrings(const ASource: TNewsStrings): TNewsStrings;
var
  LIndex: Integer;
begin
  Result := nil;
  SetLength(Result, Length(ASource));
  for LIndex := 0 to High(ASource) do
    Result[LIndex] := ASource[LIndex];
end;

function SplitCommaList(const AText: String): TNewsStrings;
var
  LStart: Integer;
  LIndex: Integer;
  LPart: String;
begin
  Result := nil;
  if Trim(AText) = '' then
    Exit;
  LStart := 1;
  for LIndex := 1 to Length(AText) + 1 do
  begin
    if (LIndex > Length(AText)) or (AText[LIndex] = ',') then
    begin
      LPart := Trim(Copy(AText, LStart, LIndex - LStart));
      if LPart <> '' then
        AppendUniqueString(Result, LPart);
      LStart := LIndex + 1;
    end;
  end;
end;

function NormalizeNewsSlug(const AValue: String): String;
var
  LIndex: Integer;
  LLower: String;
  LChar: Char;
  LPrevDash: Boolean;
begin
  Result := '';
  LPrevDash := True;
  LLower := LowerCase(AValue);
  for LIndex := 1 to Length(LLower) do
  begin
    LChar := LLower[LIndex];
    if ((LChar >= 'a') and (LChar <= 'z')) or ((LChar >= '0') and (LChar <= '9')) then
    begin
      Result := Result + LChar;
      LPrevDash := False;
    end
    else if (LChar = '-') or (LChar = '_') or (LChar = ' ') then
    begin
      if not LPrevDash then
      begin
        Result := Result + '-';
        LPrevDash := True;
      end;
    end;
  end;
  while (Length(Result) > 0) and (Result[Length(Result)] = '-') do
    Delete(Result, Length(Result), 1);
end;

function IsValidNewsDate(const AValue: String): Boolean;
var
  LYear, LMonth, LDay: Integer;
  LDate: TDateTime;
begin
  Result := False;
  if Length(AValue) <> 10 then
    Exit;
  if (AValue[5] <> '-') or (AValue[8] <> '-') then
    Exit;
  if not TryStrToInt(Copy(AValue, 1, 4), LYear) then
    Exit;
  if not TryStrToInt(Copy(AValue, 6, 2), LMonth) then
    Exit;
  if not TryStrToInt(Copy(AValue, 9, 2), LDay) then
    Exit;
  if (LYear < 2000) or (LYear > 2100) then
    Exit;
  Result := TryEncodeDate(Word(LYear), Word(LMonth), Word(LDay), LDate);
end;

function FormatNewsDisplayDate(const AIsoDate: String): String;
const
  CMonths: array[1..12] of String = (
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  );
var
  LYear, LMonth, LDay: Integer;
begin
  if not IsValidNewsDate(AIsoDate) then
    Exit(AIsoDate);
  LYear := StrToInt(Copy(AIsoDate, 1, 4));
  LMonth := StrToInt(Copy(AIsoDate, 6, 2));
  LDay := StrToInt(Copy(AIsoDate, 9, 2));
  Result := CMonths[LMonth] + ' ' + IntToStr(LDay) + ', ' + IntToStr(LYear);
end;

function FormatNewsRfc822Date(const AIsoDate: String): String;
const
  CMonths: array[1..12] of String = (
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  );
  CDays: array[1..7] of String = (
    'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'
  );
var
  LYear, LMonth, LDay: Integer;
  LDate: TDateTime;
  LDayStr: String;
  LDow: Integer;
begin
  if not IsValidNewsDate(AIsoDate) then
    Exit('');
  LYear := StrToInt(Copy(AIsoDate, 1, 4));
  LMonth := StrToInt(Copy(AIsoDate, 6, 2));
  LDay := StrToInt(Copy(AIsoDate, 9, 2));
  LDate := EncodeDate(Word(LYear), Word(LMonth), Word(LDay));
  LDow := DayOfWeek(LDate);
  if LDay < 10 then
    LDayStr := '0' + IntToStr(LDay)
  else
    LDayStr := IntToStr(LDay);
  Result := CDays[LDow] + ', ' + LDayStr + ' ' + CMonths[LMonth] + ' ' +
    IntToStr(LYear) + ' 12:00:00 GMT';
end;

procedure PushInlineToken(var ATokens: TNewsInlineTokens; AKind: TNewsInlineKind;
  const AText: String; const ATarget: String = '');
var
  LLen: Integer;
begin
  if (AKind = nikText) and (AText = '') then
    Exit;
  LLen := Length(ATokens);
  if (AKind = nikText) and (LLen > 0) and (ATokens[LLen - 1].Kind = nikText) then
  begin
    ATokens[LLen - 1].Text := ATokens[LLen - 1].Text + AText;
    Exit;
  end;
  SetLength(ATokens, LLen + 1);
  ATokens[LLen].Kind := AKind;
  ATokens[LLen].Text := AText;
  ATokens[LLen].Target := ATarget;
end;

function ParseIngredientReferenceSpec(const ASpec: String; out ACanonical, ALabel: String): Boolean;
var
  LPipe: Integer;
  LRawKey: String;
  LRawLabel: String;
begin
  Result := False;
  ACanonical := '';
  ALabel := '';
  LPipe := Pos('|', ASpec);
  if LPipe > 0 then
  begin
    LRawKey := Trim(Copy(ASpec, 1, LPipe - 1));
    LRawLabel := Trim(Copy(ASpec, LPipe + 1, MaxInt));
  end
  else
  begin
    LRawKey := Trim(ASpec);
    LRawLabel := '';
  end;
  if StartsText('ingredient:', LRawKey) then
    LRawKey := Trim(Copy(LRawKey, Length('ingredient:') + 1, MaxInt));
  if LRawKey = '' then
    Exit;
  ACanonical := NormalizeRecipeIngredient(LRawKey);
  if ACanonical = '' then
    Exit;
  if LRawLabel <> '' then
    ALabel := LRawLabel
  else
    ALabel := LRawKey;
  Result := True;
end;

function ParseNewsInlineTokens(const AText: String): TNewsInlineTokens;
var
  LPos: Integer;
  LLen: Integer;
  LClose: Integer;
  LCloseUrl: Integer;
  LSpec: String;
  LCanonical: String;
  LLabel: String;
  LUrl: String;
  LInner: String;
  LBuffer: String;

  procedure FlushBuffer;
  begin
    if LBuffer <> '' then
    begin
      PushInlineToken(Result, nikText, LBuffer);
      LBuffer := '';
    end;
  end;

begin
  Result := nil;
  LPos := 1;
  LLen := Length(AText);
  LBuffer := '';
  while LPos <= LLen do
  begin
    // Reusable ingredient reference: [[ingredient]] or [[ingredient|display label]] or [[ingredient:name|label]]
    if (LPos + 1 <= LLen) and (AText[LPos] = '[') and (AText[LPos + 1] = '[') then
    begin
      LClose := PosEx(']]', AText, LPos + 2);
      if LClose > LPos + 2 then
      begin
        LSpec := Copy(AText, LPos + 2, LClose - (LPos + 2));
        if ParseIngredientReferenceSpec(LSpec, LCanonical, LLabel) then
        begin
          FlushBuffer;
          PushInlineToken(Result, nikIngredient, LLabel, LCanonical);
          LPos := LClose + 2;
          Continue;
        end;
      end;
    end;

    // Markdown link: [label](https://...)
    if AText[LPos] = '[' then
    begin
      LClose := PosEx('](', AText, LPos + 1);
      if LClose > LPos + 1 then
      begin
        LCloseUrl := PosEx(')', AText, LClose + 2);
        if LCloseUrl > LClose + 2 then
        begin
          LLabel := Copy(AText, LPos + 1, LClose - (LPos + 1));
          LUrl := Trim(Copy(AText, LClose + 2, LCloseUrl - (LClose + 2)));
          if (StartsText('https://', LUrl) or StartsText('http://', LUrl)) and
            (Pos('[', LLabel) = 0) then
          begin
            FlushBuffer;
            PushInlineToken(Result, nikLink, LLabel, LUrl);
            LPos := LCloseUrl + 1;
            Continue;
          end;
        end;
      end;
    end;

    // Bold: **text**
    if (LPos + 1 <= LLen) and (AText[LPos] = '*') and (AText[LPos + 1] = '*') then
    begin
      LClose := PosEx('**', AText, LPos + 2);
      if LClose > LPos + 2 then
      begin
        LInner := Copy(AText, LPos + 2, LClose - (LPos + 2));
        if Pos('[[', LInner) = 0 then
        begin
          FlushBuffer;
          PushInlineToken(Result, nikBold, LInner);
          LPos := LClose + 2;
          Continue;
        end;
      end;
    end;

    // Italic: *text*
    if (AText[LPos] = '*') and ((LPos + 1 > LLen) or (AText[LPos + 1] <> '*')) then
    begin
      LClose := PosEx('*', AText, LPos + 1);
      if (LClose > LPos + 1) and (AText[LPos + 1] <> ' ') then
      begin
        LInner := Copy(AText, LPos + 1, LClose - (LPos + 1));
        if (Pos('[[', LInner) = 0) and (Pos(#10, LInner) = 0) then
        begin
          FlushBuffer;
          PushInlineToken(Result, nikItalic, LInner);
          LPos := LClose + 1;
          Continue;
        end;
      end;
    end;

    // Inline code: `code`
    if AText[LPos] = '`' then
    begin
      LClose := PosEx('`', AText, LPos + 1);
      if LClose > LPos + 1 then
      begin
        LInner := Copy(AText, LPos + 1, LClose - (LPos + 1));
        FlushBuffer;
        PushInlineToken(Result, nikCode, LInner);
        LPos := LClose + 1;
        Continue;
      end;
    end;

    LBuffer := LBuffer + AText[LPos];
    Inc(LPos);
  end;
  FlushBuffer;
end;

function ExtractMentionedIngredients(const AMarkdown: String): TNewsStrings;
var
  LPos: Integer;
  LClose: Integer;
  LSpec: String;
  LCanonical: String;
  LLabel: String;
begin
  Result := nil;
  LPos := 1;
  while LPos <= Length(AMarkdown) do
  begin
    LPos := PosEx('[[', AMarkdown, LPos);
    if LPos = 0 then
      Break;
    LClose := PosEx(']]', AMarkdown, LPos + 2);
    if LClose = 0 then
      Break;
    LSpec := Copy(AMarkdown, LPos + 2, LClose - (LPos + 2));
    if ParseIngredientReferenceSpec(LSpec, LCanonical, LLabel) then
      AppendUniqueString(Result, LCanonical);
    LPos := LClose + 2;
  end;
end;

function IsNumberedListLine(const ATrimmed: String; out ABody: String): Boolean;
var
  LIndex: Integer;
begin
  Result := False;
  ABody := '';
  LIndex := 1;
  while (LIndex <= Length(ATrimmed)) and (ATrimmed[LIndex] >= '0') and (ATrimmed[LIndex] <= '9') do
    Inc(LIndex);
  if (LIndex > 1) and (LIndex + 1 <= Length(ATrimmed)) and
    (ATrimmed[LIndex] = '.') and (ATrimmed[LIndex + 1] = ' ') then
  begin
    ABody := Trim(Copy(ATrimmed, LIndex + 2, MaxInt));
    Result := ABody <> '';
  end;
end;

function SplitLines(const AText: String): TNewsStrings;
var
  LNormalized: String;
  LStart: Integer;
  LIndex: Integer;
begin
  Result := nil;
  LNormalized := NormalizeNewlines(AText);
  if LNormalized = '' then
    Exit;
  LStart := 1;
  for LIndex := 1 to Length(LNormalized) + 1 do
  begin
    if (LIndex > Length(LNormalized)) or (LNormalized[LIndex] = #10) then
    begin
      AppendString(Result, Copy(LNormalized, LStart, LIndex - LStart));
      LStart := LIndex + 1;
    end;
  end;
end;

procedure PushBlock(var ABlocks: TNewsBlocks; AKind: TNewsBlockKind;
  const AText: String; const AItems: TNewsStrings);
var
  LLen: Integer;
begin
  LLen := Length(ABlocks);
  SetLength(ABlocks, LLen + 1);
  ABlocks[LLen].Kind := AKind;
  ABlocks[LLen].Text := AText;
  ABlocks[LLen].Items := CopyStrings(AItems);
end;

function ParseNewsMarkdownBlocks(const AMarkdown: String): TNewsBlocks;
var
  LLines: TNewsStrings;
  LIndex: Integer;
  LLine: String;
  LPara: String;
  LQuote: String;
  LBullets: TNewsStrings;
  LNumbers: TNewsStrings;
  LNumBody: String;

  procedure FlushParagraph;
  begin
    if Trim(LPara) <> '' then
      PushBlock(Result, nbkParagraph, Trim(LPara), nil);
    LPara := '';
  end;

  procedure FlushQuote;
  begin
    if Trim(LQuote) <> '' then
      PushBlock(Result, nbkQuote, Trim(LQuote), nil);
    LQuote := '';
  end;

  procedure FlushBullets;
  begin
    if Length(LBullets) > 0 then
      PushBlock(Result, nbkBulletList, '', LBullets);
    LBullets := nil;
  end;

  procedure FlushNumbers;
  begin
    if Length(LNumbers) > 0 then
      PushBlock(Result, nbkNumberedList, '', LNumbers);
    LNumbers := nil;
  end;

  procedure FlushAll;
  begin
    FlushParagraph;
    FlushQuote;
    FlushBullets;
    FlushNumbers;
  end;

begin
  Result := nil;
  LPara := '';
  LQuote := '';
  LBullets := nil;
  LNumbers := nil;
  LLines := SplitLines(AMarkdown);
  for LIndex := 0 to High(LLines) do
  begin
    LLine := Trim(LLines[LIndex]);
    if LLine = '' then
    begin
      FlushAll;
      Continue;
    end;
    if StartsStr('### ', LLine) then
    begin
      FlushAll;
      PushBlock(Result, nbkHeading3, Trim(Copy(LLine, 5, MaxInt)), nil);
      Continue;
    end;
    if StartsStr('## ', LLine) then
    begin
      FlushAll;
      PushBlock(Result, nbkHeading2, Trim(Copy(LLine, 4, MaxInt)), nil);
      Continue;
    end;
    if StartsStr('> ', LLine) or (LLine = '>') then
    begin
      FlushParagraph;
      FlushBullets;
      FlushNumbers;
      if LLine = '>' then
        LNumBody := ''
      else
        LNumBody := Trim(Copy(LLine, 3, MaxInt));
      if LNumBody <> '' then
      begin
        if LQuote <> '' then
          LQuote := LQuote + ' ' + LNumBody
        else
          LQuote := LNumBody;
      end;
      Continue;
    end;
    if StartsStr('- ', LLine) or StartsStr('* ', LLine) then
    begin
      FlushParagraph;
      FlushQuote;
      FlushNumbers;
      AppendString(LBullets, Trim(Copy(LLine, 3, MaxInt)));
      Continue;
    end;
    if IsNumberedListLine(LLine, LNumBody) then
    begin
      FlushParagraph;
      FlushQuote;
      FlushBullets;
      AppendString(LNumbers, LNumBody);
      Continue;
    end;
    FlushQuote;
    FlushBullets;
    FlushNumbers;
    if LPara <> '' then
      LPara := LPara + ' ' + LLine
    else
      LPara := LLine;
  end;
  FlushAll;
end;

function EscapeHtmlText(const AText: String): String;
begin
  Result := StringReplace(AText, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, '''', '&#39;', [rfReplaceAll]);
end;

function EscapeXmlText(const AText: String): String;
begin
  Result := StringReplace(AText, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, '''', '&apos;', [rfReplaceAll]);
end;

function UrlEncodeSimple(const AText: String): String;
const
  CHex: array[0..15] of Char = '0123456789ABCDEF';
var
  LIndex: Integer;
  LCode: Integer;
  LChar: Char;
begin
  Result := '';
  for LIndex := 1 to Length(AText) do
  begin
    LChar := AText[LIndex];
    LCode := Ord(LChar);
    if ((LChar >= 'A') and (LChar <= 'Z')) or ((LChar >= 'a') and (LChar <= 'z')) or
      ((LChar >= '0') and (LChar <= '9')) or (LChar = '-') or (LChar = '_') or
      (LChar = '.') or (LChar = '~') then
      Result := Result + LChar
    else
      Result := Result + '%' + CHex[(LCode shr 4) and $F] + CHex[LCode and $F];
  end;
end;

function RenderNewsInlineToStaticHtml(const AText, ABasePath: String): String;
var
  LTokens: TNewsInlineTokens;
  LIndex: Integer;
  LTok: TNewsInlineToken;
begin
  Result := '';
  LTokens := ParseNewsInlineTokens(AText);
  for LIndex := 0 to High(LTokens) do
  begin
    LTok := LTokens[LIndex];
    case LTok.Kind of
      nikText:
        Result := Result + EscapeHtmlText(LTok.Text);
      nikBold:
        Result := Result + '<strong>' + EscapeHtmlText(LTok.Text) + '</strong>';
      nikItalic:
        Result := Result + '<em>' + EscapeHtmlText(LTok.Text) + '</em>';
      nikCode:
        Result := Result + '<code>' + EscapeHtmlText(LTok.Text) + '</code>';
      nikLink:
        Result := Result + '<a href="' + EscapeHtmlText(LTok.Target) +
          '" target="_blank" rel="noopener">' + EscapeHtmlText(LTok.Text) + '</a>';
      nikIngredient:
        Result := Result + '<a class="news-ing-ref" data-ingredient="' +
          EscapeHtmlText(LTok.Target) + '" href="' + EscapeHtmlText(ABasePath) +
          '?ingredient=' + UrlEncodeSimple(LTok.Target) + '">' +
          EscapeHtmlText(LTok.Text) + '</a>';
    end;
  end;
end;

function RenderNewsMarkdownToStaticHtml(const AMarkdown, ABasePath: String): String;
var
  LBlocks: TNewsBlocks;
  LIndex: Integer;
  LItem: Integer;
  LBlock: TNewsBlock;
begin
  Result := '';
  LBlocks := ParseNewsMarkdownBlocks(AMarkdown);
  for LIndex := 0 to High(LBlocks) do
  begin
    LBlock := LBlocks[LIndex];
    case LBlock.Kind of
      nbkHeading2:
        Result := Result + '<h2>' + RenderNewsInlineToStaticHtml(LBlock.Text, ABasePath) + '</h2>' + #10;
      nbkHeading3:
        Result := Result + '<h3>' + RenderNewsInlineToStaticHtml(LBlock.Text, ABasePath) + '</h3>' + #10;
      nbkParagraph:
        Result := Result + '<p>' + RenderNewsInlineToStaticHtml(LBlock.Text, ABasePath) + '</p>' + #10;
      nbkQuote:
        Result := Result + '<blockquote><p>' + RenderNewsInlineToStaticHtml(LBlock.Text, ABasePath) + '</p></blockquote>' + #10;
      nbkBulletList:
        begin
          Result := Result + '<ul>' + #10;
          for LItem := 0 to High(LBlock.Items) do
            Result := Result + '  <li>' + RenderNewsInlineToStaticHtml(LBlock.Items[LItem], ABasePath) + '</li>' + #10;
          Result := Result + '</ul>' + #10;
        end;
      nbkNumberedList:
        begin
          Result := Result + '<ol>' + #10;
          for LItem := 0 to High(LBlock.Items) do
            Result := Result + '  <li>' + RenderNewsInlineToStaticHtml(LBlock.Items[LItem], ABasePath) + '</li>' + #10;
          Result := Result + '</ol>' + #10;
        end;
    end;
  end;
end;

function ReadJsonString(AObj: TJSONObject; const AKey: String; const ADefault: String = ''): String;
var
  LData: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  LData := AObj.Find(AKey);
  if (LData <> nil) and (LData.JSONType = jtString) then
    Result := LData.AsString;
end;

function ReadJsonInt(AObj: TJSONObject; const AKey: String; ADefault: Integer = 0): Integer;
var
  LData: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  LData := AObj.Find(AKey);
  if (LData <> nil) and (LData.JSONType = jtNumber) then
    Result := LData.AsInteger;
end;

function ReadJsonStringArray(AObj: TJSONObject; const AKey: String): TNewsStrings;
var
  LData: TJSONData;
  LArr: TJSONArray;
  LIndex: Integer;
begin
  Result := nil;
  if AObj = nil then
    Exit;
  LData := AObj.Find(AKey);
  if (LData = nil) or (LData.JSONType <> jtArray) then
    Exit;
  LArr := TJSONArray(LData);
  for LIndex := 0 to LArr.Count - 1 do
    if LArr.Items[LIndex].JSONType = jtString then
      AppendString(Result, LArr.Items[LIndex].AsString);
end;

function StringsToJsonArray(const AValues: TNewsStrings): TJSONArray;
var
  LIndex: Integer;
begin
  Result := TJSONArray.Create;
  for LIndex := 0 to High(AValues) do
    Result.Add(AValues[LIndex]);
end;

{ TNewsArticle }

function TNewsArticle.EffectiveUpdated: String;
begin
  if Trim(FUpdated) <> '' then
    Result := Trim(FUpdated)
  else
    Result := Trim(FPublished);
end;

function ResolveNewsRelatedRecipes(AArticle: TNewsArticle;
  ARecipes: TRecipeCatalog): TRecipeArray;
var
  LIndex, LCheck, LLen: Integer;
  LRec: TRecipe;
  LAllIngs: TNewsStrings;
  LMatches: TRecipeArray;
  LDup: Boolean;
begin
  Result := nil;
  if (AArticle = nil) or (ARecipes = nil) then
    Exit;

  // Explicit selections are complete; never pad a curated list.
  if Length(AArticle.RelatedRecipes) > 0 then
  begin
    for LIndex := 0 to High(AArticle.RelatedRecipes) do
    begin
      if Length(Result) >= 4 then
        Break;
      LRec := ARecipes.FindById(AArticle.RelatedRecipes[LIndex]);
      if LRec = nil then
        raise EConvertError.Create('News article "' + AArticle.Slug +
          '" references unknown recipe ID: ' + AArticle.RelatedRecipes[LIndex]);
      LLen := Length(Result);
      SetLength(Result, LLen + 1);
      Result[LLen] := LRec;
    end;
    Exit;
  end;

  // Preserve ingredient matching for articles without an explicit selection.
  LAllIngs := AArticle.AllIngredients;
  for LIndex := 0 to High(LAllIngs) do
  begin
    if Length(Result) >= 4 then
      Break;
    LMatches := ARecipes.QueryByCoreIngredient(LAllIngs[LIndex]);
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

function TNewsArticle.AllIngredients: TNewsStrings;
var
  LIndex: Integer;
begin
  Result := nil;
  for LIndex := 0 to High(FFeaturedIngredients) do
    AppendUniqueString(Result, NormalizeRecipeIngredient(FFeaturedIngredients[LIndex]));
  for LIndex := 0 to High(FMentionedIngredients) do
    AppendUniqueString(Result, NormalizeRecipeIngredient(FMentionedIngredients[LIndex]));
end;

function TNewsArticle.Clone: TNewsArticle;
var
  LIndex: Integer;
begin
  Result := TNewsArticle.Create;
  Result.FSlug := FSlug;
  Result.FTitle := FTitle;
  Result.FSubtitle := FSubtitle;
  Result.FPublished := FPublished;
  Result.FUpdated := FUpdated;
  Result.FAuthor := FAuthor;
  Result.FAuthorUrl := FAuthorUrl;
  Result.FCategory := FCategory;
  Result.FReadingMinutes := FReadingMinutes;
  Result.FSummary := FSummary;
  Result.FTakeaways := CopyStrings(FTakeaways);
  Result.FTags := CopyStrings(FTags);
  Result.FRelatedRecipes := CopyStrings(FRelatedRecipes);
  Result.FFeaturedIngredients := CopyStrings(FFeaturedIngredients);
  Result.FMentionedIngredients := CopyStrings(FMentionedIngredients);
  Result.FBodyMarkdown := FBodyMarkdown;
  SetLength(Result.FReferences, Length(FReferences));
  for LIndex := 0 to High(FReferences) do
    Result.FReferences[LIndex] := FReferences[LIndex];
end;

function TNewsArticle.ToJSON: TJSONObject;
var
  LRefs: TJSONArray;
  LRefObj: TJSONObject;
  LIndex: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('slug', FSlug);
  Result.Add('title', FTitle);
  Result.Add('subtitle', FSubtitle);
  Result.Add('published', FPublished);
  Result.Add('updated', EffectiveUpdated);
  Result.Add('author', FAuthor);
  Result.Add('author_url', FAuthorUrl);
  Result.Add('category', FCategory);
  Result.Add('reading_minutes', FReadingMinutes);
  Result.Add('summary', FSummary);
  Result.Add('takeaways', StringsToJsonArray(FTakeaways));
  Result.Add('tags', StringsToJsonArray(FTags));
  Result.Add('related_recipes', StringsToJsonArray(FRelatedRecipes));
  Result.Add('featured_ingredients', StringsToJsonArray(FFeaturedIngredients));
  Result.Add('mentioned_ingredients', StringsToJsonArray(FMentionedIngredients));
  Result.Add('body_markdown', FBodyMarkdown);
  LRefs := TJSONArray.Create;
  for LIndex := 0 to High(FReferences) do
  begin
    LRefObj := TJSONObject.Create;
    LRefObj.Add('id', FReferences[LIndex].Id);
    LRefObj.Add('citation', FReferences[LIndex].Citation);
    if FReferences[LIndex].Url <> '' then
      LRefObj.Add('url', FReferences[LIndex].Url);
    if FReferences[LIndex].Identifier <> '' then
      LRefObj.Add('identifier', FReferences[LIndex].Identifier);
    if FReferences[LIndex].ArchivePath <> '' then
      LRefObj.Add('archive_path', FReferences[LIndex].ArchivePath);
    LRefs.Add(LRefObj);
  end;
  Result.Add('references', LRefs);
end;

class function TNewsArticle.FromJSON(AObject: TJSONObject): TNewsArticle;
var
  LRefsData: TJSONData;
  LRefsArr: TJSONArray;
  LRefObj: TJSONObject;
  LIndex: Integer;
begin
  if AObject = nil then
    raise EConvertError.Create('News article JSON object is nil.');
  Result := TNewsArticle.Create;
  try
    Result.FSlug := NormalizeNewsSlug(ReadJsonString(AObject, 'slug'));
    Result.FTitle := Trim(ReadJsonString(AObject, 'title'));
    Result.FSubtitle := Trim(ReadJsonString(AObject, 'subtitle'));
    Result.FPublished := Trim(ReadJsonString(AObject, 'published'));
    Result.FUpdated := Trim(ReadJsonString(AObject, 'updated', Result.FPublished));
    Result.FAuthor := Trim(ReadJsonString(AObject, 'author', CDefaultNewsAuthor));
    Result.FAuthorUrl := Trim(ReadJsonString(AObject, 'author_url', CDefaultNewsAuthorUrl));
    Result.FCategory := Trim(ReadJsonString(AObject, 'category', 'Research Digest'));
    Result.FReadingMinutes := ReadJsonInt(AObject, 'reading_minutes', 5);
    if Result.FReadingMinutes < 1 then
      Result.FReadingMinutes := 5;
    Result.FSummary := Trim(ReadJsonString(AObject, 'summary'));
    Result.FTakeaways := ReadJsonStringArray(AObject, 'takeaways');
    Result.FTags := ReadJsonStringArray(AObject, 'tags');
    Result.FRelatedRecipes := ReadJsonStringArray(AObject, 'related_recipes');
    Result.FFeaturedIngredients := ReadJsonStringArray(AObject, 'featured_ingredients');
    Result.FMentionedIngredients := ReadJsonStringArray(AObject, 'mentioned_ingredients');
    Result.FBodyMarkdown := ReadJsonString(AObject, 'body_markdown');
    if Length(Result.FMentionedIngredients) = 0 then
      Result.FMentionedIngredients := ExtractMentionedIngredients(Result.FBodyMarkdown);

    LRefsData := AObject.Find('references');
    if (LRefsData <> nil) and (LRefsData.JSONType = jtArray) then
    begin
      LRefsArr := TJSONArray(LRefsData);
      SetLength(Result.FReferences, LRefsArr.Count);
      for LIndex := 0 to LRefsArr.Count - 1 do
      begin
        if LRefsArr.Items[LIndex].JSONType = jtObject then
        begin
          LRefObj := TJSONObject(LRefsArr.Items[LIndex]);
          Result.FReferences[LIndex].Id := ReadJsonInt(LRefObj, 'id', LIndex + 1);
          Result.FReferences[LIndex].Citation := Trim(ReadJsonString(LRefObj, 'citation'));
          Result.FReferences[LIndex].Url := Trim(ReadJsonString(LRefObj, 'url'));
          Result.FReferences[LIndex].Identifier := Trim(ReadJsonString(LRefObj, 'identifier'));
          Result.FReferences[LIndex].ArchivePath := Trim(ReadJsonString(LRefObj, 'archive_path'));
        end;
      end;
    end;
    if (Result.FSlug = '') or (Result.FTitle = '') then
      raise EConvertError.Create('News article requires non-empty slug and title.');
  except
    Result.Free;
    raise;
  end;
end;

{ TNewsCatalog }

constructor TNewsCatalog.Create;
begin
  inherited Create;
  FSchema := CNewsSchema;
end;

destructor TNewsCatalog.Destroy;
begin
  Clear;
  inherited Destroy;
end;

procedure TNewsCatalog.Clear;
var
  LIndex: Integer;
begin
  for LIndex := 0 to High(FArticles) do
    FArticles[LIndex].Free;
  FArticles := nil;
end;

function TNewsCatalog.GetCount: Integer;
begin
  Result := Length(FArticles);
end;

function TNewsCatalog.GetItem(AIndex: Integer): TNewsArticle;
begin
  Result := FArticles[AIndex];
end;

procedure TNewsCatalog.SortArticles;
var
  I, J: Integer;
  LTemp: TNewsArticle;
  LSwap: Boolean;
begin
  for I := 0 to High(FArticles) do
    for J := I + 1 to High(FArticles) do
    begin
      LSwap := False;
      if FArticles[J].Published > FArticles[I].Published then
        LSwap := True
      else if (FArticles[J].Published = FArticles[I].Published) and
        (FArticles[J].Slug < FArticles[I].Slug) then
        LSwap := True;
      if LSwap then
      begin
        LTemp := FArticles[I];
        FArticles[I] := FArticles[J];
        FArticles[J] := LTemp;
      end;
    end;
end;

procedure TNewsCatalog.Add(AArticle: TNewsArticle);
var
  LLen: Integer;
begin
  if AArticle = nil then
    Exit;
  if FindBySlug(AArticle.Slug) <> nil then
    raise EConvertError.Create('Duplicate news article slug: ' + AArticle.Slug);
  LLen := Length(FArticles);
  SetLength(FArticles, LLen + 1);
  FArticles[LLen] := AArticle;
  SortArticles;
end;

function TNewsCatalog.FindBySlug(const ASlug: String): TNewsArticle;
var
  LTarget: String;
  LIndex: Integer;
begin
  Result := nil;
  LTarget := NormalizeNewsSlug(ASlug);
  if LTarget = '' then
    Exit;
  for LIndex := 0 to High(FArticles) do
    if FArticles[LIndex].Slug = LTarget then
      Exit(FArticles[LIndex]);
end;

function TNewsCatalog.LatestDate: String;
var
  LIndex: Integer;
  LDate: String;
begin
  Result := '';
  for LIndex := 0 to High(FArticles) do
  begin
    LDate := FArticles[LIndex].EffectiveUpdated;
    if LDate > Result then
      Result := LDate;
  end;
end;

function TNewsCatalog.ToJSON: TJSONObject;
var
  LArr: TJSONArray;
  LIndex: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('schema', FSchema);
  LArr := TJSONArray.Create;
  for LIndex := 0 to High(FArticles) do
    LArr.Add(FArticles[LIndex].ToJSON);
  Result.Add('articles', LArr);
end;

function TNewsCatalog.ToJSONString(AFormatted: Boolean): String;
var
  LObj: TJSONObject;
begin
  LObj := ToJSON;
  try
    if AFormatted then
      Result := LObj.FormatJSON([], 2)
    else
      Result := LObj.AsJSON;
  finally
    LObj.Free;
  end;
end;

procedure TNewsCatalog.LoadFromJSON(AData: TJSONObject; AAppend: Boolean);
var
  LSchema: String;
  LArticlesData: TJSONData;
  LArr: TJSONArray;
  LIndex: Integer;
begin
  if AData = nil then
    raise EConvertError.Create('News catalog JSON object is nil.');
  if not AAppend then
    Clear;
  LSchema := ReadJsonString(AData, 'schema');
  if (LSchema <> '') and (LSchema <> CNewsSchema) then
    raise EConvertError.Create('Unsupported news catalog schema: ' + LSchema);
  LArticlesData := AData.Find('articles');
  if (LArticlesData = nil) or (LArticlesData.JSONType <> jtArray) then
    raise EConvertError.Create('News catalog JSON missing articles array.');
  LArr := TJSONArray(LArticlesData);
  for LIndex := 0 to LArr.Count - 1 do
    if LArr.Items[LIndex].JSONType = jtObject then
      Add(TNewsArticle.FromJSON(TJSONObject(LArr.Items[LIndex])));
end;

procedure TNewsCatalog.LoadFromJSONString(const AText: String; AAppend: Boolean);
var
  {$IFDEF PAS2JS}
  LParsed: JSValue;
  {$ELSE}
  LParser: TJSONParser;
  LData: TJSONData;
  {$ENDIF}
begin
  {$IFDEF PAS2JS}
  LParsed := TJSJSON.parse(AText);
  if isNull(LParsed) or (jsTypeOf(LParsed) <> 'object') or TJSArray.isArray(LParsed) then
    raise EConvertError.Create('News catalog JSON root must be an object.');
  LoadFromJSObject(TJSObject(LParsed), AAppend);
  {$ELSE}
  LParser := TJSONParser.Create(UTF8String(AText), [joUTF8, joStrict]);
  try
    LData := LParser.Parse;
    try
      if not (LData is TJSONObject) then
        raise EConvertError.Create('News catalog JSON root must be an object.');
      LoadFromJSON(TJSONObject(LData), AAppend);
    finally
      LData.Free;
    end;
  finally
    LParser.Free;
  end;
  {$ENDIF}
end;

{$IFDEF PAS2JS}
function JSValStr(AVal: JSValue): String; external name 'String';

function ReadJSString(AObj: TJSObject; const AKey: String; const ADefault: String = ''): String;
var
  LVal: JSValue;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  LVal := AObj[AKey];
  if isDefined(LVal) and not isNull(LVal) then
    Result := JSValStr(LVal);
end;

function ReadJSInt(AObj: TJSObject; const AKey: String; ADefault: Integer = 0): Integer;
var
  LVal: JSValue;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  LVal := AObj[AKey];
  if isDefined(LVal) and not isNull(LVal) then
    Result := StrToIntDef(JSValStr(LVal), ADefault);
end;

function ReadJSStringArray(AObj: TJSObject; const AKey: String): TNewsStrings;
var
  LVal: JSValue;
  LArr: TJSArray;
  LIndex: Integer;
begin
  Result := nil;
  if AObj = nil then
    Exit;
  LVal := AObj[AKey];
  if not TJSArray.isArray(LVal) then
    Exit;
  LArr := TJSArray(LVal);
  for LIndex := 0 to LArr.Length - 1 do
    if isDefined(LArr[LIndex]) and not isNull(LArr[LIndex]) then
      AppendString(Result, JSValStr(LArr[LIndex]));
end;

procedure TNewsCatalog.LoadFromJSObject(AData: TJSObject; AAppend: Boolean);
var
  LSchema: String;
  LVal: JSValue;
  LArr: TJSArray;
  LRefsVal: JSValue;
  LRefsArr: TJSArray;
  LItem: TJSObject;
  LRefObj: TJSObject;
  LArticle: TNewsArticle;
  LIndex: Integer;
  LRefIdx: Integer;
begin
  if AData = nil then
    raise EConvertError.Create('News catalog object is nil.');
  if not AAppend then
    Clear;
  LSchema := ReadJSString(AData, 'schema');
  if (LSchema <> '') and (LSchema <> CNewsSchema) then
    raise EConvertError.Create('Unsupported news catalog schema: ' + LSchema);
  LVal := AData['articles'];
  if not TJSArray.isArray(LVal) then
    raise EConvertError.Create('News catalog missing articles array.');
  LArr := TJSArray(LVal);
  for LIndex := 0 to LArr.Length - 1 do
  begin
    LItem := TJSObject(LArr[LIndex]);
    if LItem = nil then
      Continue;
    LArticle := TNewsArticle.Create;
    try
      LArticle.Slug := NormalizeNewsSlug(ReadJSString(LItem, 'slug'));
      LArticle.Title := Trim(ReadJSString(LItem, 'title'));
      LArticle.Subtitle := Trim(ReadJSString(LItem, 'subtitle'));
      LArticle.Published := Trim(ReadJSString(LItem, 'published'));
      LArticle.Updated := Trim(ReadJSString(LItem, 'updated', LArticle.Published));
      LArticle.Author := Trim(ReadJSString(LItem, 'author', CDefaultNewsAuthor));
      LArticle.AuthorUrl := Trim(ReadJSString(LItem, 'author_url', CDefaultNewsAuthorUrl));
      LArticle.Category := Trim(ReadJSString(LItem, 'category', 'Research Digest'));
      LArticle.ReadingMinutes := ReadJSInt(LItem, 'reading_minutes', 5);
      if LArticle.ReadingMinutes < 1 then
        LArticle.ReadingMinutes := 5;
      LArticle.Summary := Trim(ReadJSString(LItem, 'summary'));
      LArticle.Takeaways := ReadJSStringArray(LItem, 'takeaways');
      LArticle.Tags := ReadJSStringArray(LItem, 'tags');
      LArticle.RelatedRecipes := ReadJSStringArray(LItem, 'related_recipes');
      LArticle.FeaturedIngredients := ReadJSStringArray(LItem, 'featured_ingredients');
      LArticle.MentionedIngredients := ReadJSStringArray(LItem, 'mentioned_ingredients');
      LArticle.BodyMarkdown := ReadJSString(LItem, 'body_markdown');
      if Length(LArticle.MentionedIngredients) = 0 then
        LArticle.MentionedIngredients := ExtractMentionedIngredients(LArticle.BodyMarkdown);

      LRefsVal := LItem['references'];
      if TJSArray.isArray(LRefsVal) then
      begin
        LRefsArr := TJSArray(LRefsVal);
        SetLength(LArticle.FReferences, LRefsArr.Length);
        for LRefIdx := 0 to LRefsArr.Length - 1 do
        begin
          LRefObj := TJSObject(LRefsArr[LRefIdx]);
          if LRefObj <> nil then
          begin
            LArticle.FReferences[LRefIdx].Id := ReadJSInt(LRefObj, 'id', LRefIdx + 1);
            LArticle.FReferences[LRefIdx].Citation := Trim(ReadJSString(LRefObj, 'citation'));
            LArticle.FReferences[LRefIdx].Url := Trim(ReadJSString(LRefObj, 'url'));
            LArticle.FReferences[LRefIdx].Identifier := Trim(ReadJSString(LRefObj, 'identifier'));
            LArticle.FReferences[LRefIdx].ArchivePath := Trim(ReadJSString(LRefObj, 'archive_path'));
          end;
        end;
      end;
      Add(LArticle);
    except
      LArticle.Free;
      raise;
    end;
  end;
end;
{$ELSE}

function ParseReferenceLine(const ALine: String; ADefaultId: Integer): TNewsReference;
var
  LParts: TNewsStrings;
  LStart, LIndex: Integer;
  LPart: String;
begin
  Result := Default(TNewsReference);
  Result.Id := ADefaultId;
  LParts := nil;
  LStart := 1;
  for LIndex := 1 to Length(ALine) + 1 do
  begin
    if (LIndex > Length(ALine)) or (ALine[LIndex] = '|') then
    begin
      LPart := Trim(Copy(ALine, LStart, LIndex - LStart));
      AppendString(LParts, LPart);
      LStart := LIndex + 1;
    end;
  end;
  if Length(LParts) >= 1 then
    Result.Citation := LParts[0];
  if Length(LParts) >= 2 then
    Result.Identifier := LParts[1];
  if Length(LParts) >= 3 then
    Result.Url := LParts[2];
  if Length(LParts) >= 4 then
    Result.ArchivePath := LParts[3];
end;

class function TNewsCatalog.ParseMarkdownArticle(const AMarkdown, ASourceName: String): TNewsArticle;
var
  LLines: TNewsStrings;
  LIndex: Integer;
  LLine: String;
  LTrimmed: String;
  LColon: Integer;
  LKey: String;
  LVal: String;
  LInFrontmatter: Boolean;
  LActiveListKey: String;
  LBodyLines: TNewsStrings;
  LRefCount: Integer;
  LInReferencesSection: Boolean;
  LNumBody: String;
  LFeatList: TNewsStrings;
  LFeatIdx: Integer;
  LNormalizedFeat: TNewsStrings;
begin
  LLines := SplitLines(AMarkdown);
  if (Length(LLines) < 3) or (Trim(LLines[0]) <> '---') then
    raise EConvertError.Create('News article must start with YAML-style --- frontmatter: ' + ASourceName);

  Result := TNewsArticle.Create;
  try
    Result.FAuthor := CDefaultNewsAuthor;
    Result.FAuthorUrl := CDefaultNewsAuthorUrl;
    Result.FCategory := 'Research Digest';
    Result.FReadingMinutes := 5;

    LInFrontmatter := True;
    LActiveListKey := '';
    LBodyLines := nil;
    LInReferencesSection := False;

    for LIndex := 1 to High(LLines) do
    begin
      LLine := LLines[LIndex];
      LTrimmed := Trim(LLine);
      if LInFrontmatter then
      begin
        if LTrimmed = '---' then
        begin
          LInFrontmatter := False;
          LActiveListKey := '';
          Continue;
        end;
        if (LTrimmed = '') or StartsStr('#', LTrimmed) then
          Continue;
        if StartsStr('- ', LTrimmed) and (LActiveListKey <> '') then
        begin
          LVal := Trim(Copy(LTrimmed, 3, MaxInt));
          if LActiveListKey = 'takeaways' then
            AppendString(Result.FTakeaways, LVal)
          else if LActiveListKey = 'tags' then
            AppendUniqueString(Result.FTags, LowerCase(LVal))
          else if LActiveListKey = 'related_recipes' then
            AppendUniqueString(Result.FRelatedRecipes, LVal)
          else if LActiveListKey = 'featured_ingredients' then
            AppendUniqueString(Result.FFeaturedIngredients, NormalizeRecipeIngredient(LVal))
          else if LActiveListKey = 'references' then
          begin
            LRefCount := Length(Result.FReferences);
            SetLength(Result.FReferences, LRefCount + 1);
            Result.FReferences[LRefCount] := ParseReferenceLine(LVal, LRefCount + 1);
          end;
          Continue;
        end;
        LColon := Pos(':', LLine);
        if LColon <= 1 then
          raise EConvertError.Create('Malformed frontmatter line in ' + ASourceName + ': ' + LLine);
        LKey := LowerCase(Trim(Copy(LLine, 1, LColon - 1)));
        LVal := Trim(Copy(LLine, LColon + 1, MaxInt));
        // Strip matching outer double quotes if present
        if (Length(LVal) >= 2) and (LVal[1] = '"') and (LVal[Length(LVal)] = '"') then
          LVal := Copy(LVal, 2, Length(LVal) - 2);
        LActiveListKey := '';
        if LVal = '' then
        begin
          LActiveListKey := LKey;
          Continue;
        end;
        if LKey = 'slug' then
          Result.FSlug := NormalizeNewsSlug(LVal)
        else if LKey = 'title' then
          Result.FTitle := LVal
        else if LKey = 'subtitle' then
          Result.FSubtitle := LVal
        else if LKey = 'published' then
          Result.FPublished := LVal
        else if LKey = 'updated' then
          Result.FUpdated := LVal
        else if LKey = 'author' then
          Result.FAuthor := LVal
        else if LKey = 'author_url' then
          Result.FAuthorUrl := LVal
        else if LKey = 'category' then
          Result.FCategory := LVal
        else if LKey = 'reading_minutes' then
          Result.FReadingMinutes := StrToIntDef(LVal, 5)
        else if LKey = 'summary' then
          Result.FSummary := LVal
        else if LKey = 'tags' then
        begin
          LFeatList := SplitCommaList(LowerCase(LVal));
          for LFeatIdx := 0 to High(LFeatList) do
            AppendUniqueString(Result.FTags, LFeatList[LFeatIdx]);
        end
        else if LKey = 'related_recipes' then
          Result.FRelatedRecipes := SplitCommaList(LVal)
        else if LKey = 'featured_ingredients' then
        begin
          LFeatList := SplitCommaList(LVal);
          LNormalizedFeat := nil;
          for LFeatIdx := 0 to High(LFeatList) do
            AppendUniqueString(LNormalizedFeat, NormalizeRecipeIngredient(LFeatList[LFeatIdx]));
          Result.FFeaturedIngredients := LNormalizedFeat;
        end;
      end
      else
      begin
        if SameText(LTrimmed, '## References') then
        begin
          LInReferencesSection := True;
          Continue;
        end;
        if LInReferencesSection then
        begin
          if StartsStr('## ', LTrimmed) then
            LInReferencesSection := False
          else if IsNumberedListLine(LTrimmed, LNumBody) then
          begin
            LRefCount := Length(Result.FReferences);
            SetLength(Result.FReferences, LRefCount + 1);
            Result.FReferences[LRefCount] := ParseReferenceLine(LNumBody, LRefCount + 1);
            Continue;
          end
          else if StartsStr('- ', LTrimmed) then
          begin
            LRefCount := Length(Result.FReferences);
            SetLength(Result.FReferences, LRefCount + 1);
            Result.FReferences[LRefCount] := ParseReferenceLine(Trim(Copy(LTrimmed, 3, MaxInt)), LRefCount + 1);
            Continue;
          end
          else
            Continue;
        end;
        AppendString(LBodyLines, LLine);
      end;
    end;

    if LInFrontmatter then
      raise EConvertError.Create('Unterminated frontmatter in ' + ASourceName);

    Result.FBodyMarkdown := '';
    for LIndex := 0 to High(LBodyLines) do
    begin
      if LIndex > 0 then
        Result.FBodyMarkdown := Result.FBodyMarkdown + #10;
      Result.FBodyMarkdown := Result.FBodyMarkdown + LBodyLines[LIndex];
    end;
    Result.FBodyMarkdown := Trim(Result.FBodyMarkdown);
    if Result.FUpdated = '' then
      Result.FUpdated := Result.FPublished;
    Result.FMentionedIngredients := ExtractMentionedIngredients(Result.FBodyMarkdown);

    // Also include ingredients referenced in takeaways
    for LIndex := 0 to High(Result.FTakeaways) do
    begin
      LFeatList := ExtractMentionedIngredients(Result.FTakeaways[LIndex]);
      for LFeatIdx := 0 to High(LFeatList) do
        AppendUniqueString(Result.FMentionedIngredients, LFeatList[LFeatIdx]);
    end;

    if Result.FSlug = '' then
      raise EConvertError.Create('Missing slug in ' + ASourceName);
    if Result.FTitle = '' then
      raise EConvertError.Create('Missing title in ' + ASourceName);
    if not IsValidNewsDate(Result.FPublished) then
      raise EConvertError.Create('Invalid published date (expected YYYY-MM-DD) in ' + ASourceName);
    if not IsValidNewsDate(Result.FUpdated) then
      raise EConvertError.Create('Invalid updated date (expected YYYY-MM-DD) in ' + ASourceName);
    if Result.FSummary = '' then
      raise EConvertError.Create('Missing summary in ' + ASourceName);
    if Result.FBodyMarkdown = '' then
      raise EConvertError.Create('Missing article body in ' + ASourceName);
  except
    Result.Free;
    raise;
  end;
end;

procedure TNewsCatalog.LoadFromMarkdownFile(const AFilePath: String; AAppend: Boolean);
var
  LStream: TStringStream;
  LArticle: TNewsArticle;
begin
  if not AAppend then
    Clear;
  LStream := TStringStream.Create('');
  try
    LStream.LoadFromFile(AFilePath);
    LArticle := ParseMarkdownArticle(String(UTF8String(LStream.DataString)), AFilePath);
    Add(LArticle);
  finally
    LStream.Free;
  end;
end;

procedure TNewsCatalog.LoadFromDirectory(const ADirectory: String);
var
  LDir: String;
  LSearch: TSearchRec;
  LFiles: TStringList;
  LIndex: Integer;
begin
  Clear;
  LDir := IncludeTrailingPathDelimiter(ADirectory);
  if not DirectoryExists(LDir) then
    Exit;
  LFiles := TStringList.Create;
  try
    LFiles.Sorted := True;
    if FindFirst(LDir + '*.md', faAnyFile, LSearch) = 0 then
    try
      repeat
        if (LSearch.Attr and faDirectory) = 0 then
          LFiles.Add(LDir + LSearch.Name);
      until FindNext(LSearch) <> 0;
    finally
      FindClose(LSearch);
    end;
    for LIndex := 0 to LFiles.Count - 1 do
      LoadFromMarkdownFile(LFiles[LIndex], True);
  finally
    LFiles.Free;
  end;
  SortArticles;
end;

procedure TNewsCatalog.SaveToFile(const AFilePath: String; AFormatted: Boolean);
var
  LStream: TStringStream;
begin
  LStream := TStringStream.Create(UTF8String(ToJSONString(AFormatted)));
  try
    LStream.SaveToFile(AFilePath);
  finally
    LStream.Free;
  end;
end;
{$ENDIF}

end.
