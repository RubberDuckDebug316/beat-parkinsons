{ Copyright (c) 2026 beat-parkinsons contributors. All rights reserved. }
program TestCatalogSourceKinds;

{$mode delphi}{$H+}{$codepage utf8}

uses
  {$IFDEF LINUX}BaseUnix,{$ENDIF}
  Classes, SysUtils, fpjson, jsonparser, parkinsonsoracle.catalog;

const
  CCulture = 'research/2020-2024/Cultural-and-Experiential/';
  {$IFDEF LINUX}
  CForum = CCulture + 'Conversations/a discussion: phase 2.txt';
  {$ELSE}
  CForum = CCulture + 'Conversations/a.txt';
  {$ENDIF}
  CSecondForum = CCulture + 'Conversations/b.txt';
  COlderForum = 'research/2015-2019/Cultural-and-Experiential/Conversations/c.txt';
  CHistorical = 'research/1595-1599/Cultural-and-Experiential/Traditional-Practices/d.txt';
  CCeremony = CCulture + 'Ceremonial-Accounts/e.txt';
  CPersonal = CCulture + 'Personal-Reports/f.txt';
  CLocal = CCulture + 'Local-Knowledge/g.txt';
  CArchive = 'research/2020-2024/Source-Text/article.txt';
  CPageTail: UTF8String = 'étude';
  CText = 'coffee tremor conversation cultural experiential';
  CForumText = 'Title: Discussion citing a paper'#10 +
    'Source: https://example.org/pmc.ncbi.nlm.nih.gov/articles/PMC85000001/'#10 +
    'PMID: 85000001'#10'PMCID: PMC85000001'#10#10 + CText;

var
  GRoot: String;
  GChecks: Integer;

procedure Put(const ARelative: String; const AText: UTF8String = CText);
var
  LPath: String;
  LStream: TFileStream;
begin
  LPath := GRoot + ARelative;
  if not ForceDirectories(ExtractFileDir(LPath)) then
  begin
    raise EInOutError.Create('Cannot create the source fixture directory.');
  end;
  LStream := TFileStream.Create(LPath, fmCreate);
  try
    LStream.WriteBuffer(AText[1], Length(AText));
  finally
    LStream.Free;
  end;
end;

{$IFDEF LINUX}
function utimes(APath: PChar; ATimes: PTimeVal): cint; cdecl; external 'c';
{$ENDIF}

procedure SetArchiveStamp(ARevision: Integer);
{$IFDEF LINUX}
var
  LTimes: array[0..1] of TTimeVal;
  LInfo: Stat;
{$ENDIF}
begin
  {$IFDEF LINUX}
  // Two writes in the same second must still be distinguishable.
  LTimes[0].tv_sec := 1700000000;
  LTimes[0].tv_usec := ARevision * 100000;
  LTimes[1] := LTimes[0];
  if (utimes(PChar(GRoot + CArchive), @LTimes[0]) <> 0) or
    (fpStat(GRoot + CArchive, LInfo) <> 0) then
    raise EInOutError.Create('Cannot set the archive fixture timestamp.');
  if LInfo.st_mtime_nsec = LTimes[0].tv_usec * 1000 then
    Exit;
  // Some mounted filesystems only retain whole seconds.
  {$ENDIF}
  if FileSetDate(GRoot + CArchive, DateTimeToFileDate(EncodeDate(2023, 11, ARevision))) <> 0 then
    raise EInOutError.Create('Cannot set the archive fixture timestamp.');
end;

procedure CheckPage(ACatalog: TResearchCatalog; const AKind, APeriod: String;
  AOffset, ALimit, ATotal, ANext: Integer; const APaths: array of String;
  const ATerms: String = 'coffee tremor');
var
  LPage: TJSONObject;
  LMatches: TJSONArray;
  LIndex: Integer;
  LNext: TJSONData;
begin
  LPage := ACatalog.Search(ATerms, APeriod, AOffset, ALimit, AKind);
  try
    LMatches := LPage.Arrays['matches'];
    LNext := LPage.Find('next_offset');
    if (LPage.Integers['total'] <> ATotal) or (LMatches.Count <> Length(APaths)) or
      ((ANext < 0) and not LNext.IsNull) or ((ANext >= 0) and (LNext.AsInteger <> ANext)) then
    begin
      raise Exception.Create('Incorrect catalog scope or page for ' + AKind);
    end;
    for LIndex := 0 to LMatches.Count - 1 do
    begin
      if LMatches.Objects[LIndex].Strings['path'] <> APaths[LIndex] then
      begin
        raise Exception.Create('Unexpected source path for ' + AKind);
      end;
    end;
    Inc(GChecks);
  finally
    LPage.Free;
  end;
end;

procedure CheckCulturalMetadata(ACatalog: TResearchCatalog);
var
  LPage: TJSONObject;
  LSource: TJSONObject;
  LRecord: TJSONObject;
begin
  LPage := ACatalog.Search('coffee tremor', '2020-2024', 0, 2, 'conversations');
  try
    LRecord := LPage.Arrays['matches'].Objects[0].Objects['cultural'];
    if (LRecord.Strings['title'] <> 'Discussion citing a paper') or
      (LRecord.Strings['collection'] <> 'conversations') or
      (LRecord.Strings['source_url'] <>
        'https://example.org/pmc.ncbi.nlm.nih.gov/articles/PMC85000001/') or
      (LRecord.Strings['summary'] <> CText) or
      (LRecord.Strings['evidence_role'] <> 'cultural_context') then
      raise Exception.Create('The catalog response must include the cultural record summary.');
    LSource := ACatalog.ReadSource(LPage.Arrays['matches'].Objects[0].Strings['path'], 0);
    try
      if (LSource.Strings['text'] <> CForumText) or
        (LSource.Objects['cultural'].AsJSON <> LRecord.AsJSON) then
        raise Exception.Create('Direct source reads must expose the same cultural metadata.');
    finally
      LSource.Free;
    end;
    Inc(GChecks);
  finally
    LPage.Free;
  end;
end;

procedure CheckIdentifier(ACatalog: TResearchCatalog; const AIdentifier, APath: String);
var
  LIds: TJSONArray;
  LResult: TJSONObject;
  LMatches: TJSONArray;
begin
  LIds := TJSONArray.Create([AIdentifier]);
  try
    LResult := ACatalog.FindSources(LIds);
    try
      LMatches := LResult.Arrays['results'].Objects[0].Arrays['matches'];
      if APath = '' then
      begin
        if LMatches.Count <> 0 then
        begin
          raise Exception.Create('Unexpected exact source for ' + AIdentifier);
        end;
      end
      else if (LMatches.Count <> 1) or (LMatches.Objects[0].Strings['path'] <> APath) then
      begin
        raise Exception.Create('Missing exact source for ' + AIdentifier);
      end;
      Inc(GChecks);
    finally
      LResult.Free;
    end;
  finally
    LIds.Free;
  end;
end;

procedure CheckSourcePages(ACatalog: TResearchCatalog; const APrefix: UTF8String);
var
  LPage: TJSONObject;
  LNext: Int64;
begin
  LPage := ACatalog.ReadSource(CArchive, 0);
  try
    LNext := LPage.Int64s['next_offset'];
    if (LPage.Strings['text'] <> APrefix) or (LNext <> Length(APrefix)) then
      raise Exception.Create('The first source page must end before the split UTF-8 character.');
  finally
    LPage.Free;
  end;
  LPage := ACatalog.ReadSource(CArchive, LNext);
  try
    if (LPage.Int64s['offset'] <> LNext) or (LPage.Strings['text'] <> CPageTail) or
      (LPage.Find('next_offset') <> nil) then
      raise Exception.Create('The final source page must contain the complete UTF-8 suffix.');
    Inc(GChecks);
  finally
    LPage.Free;
  end;
end;

procedure CheckStaleSource(ACatalog: TResearchCatalog);
begin
  try
    ACatalog.ReadSource(CArchive, 0).Free;
  except
    on ESourceReadError do
    begin
      Inc(GChecks);
      Exit;
    end;
  end;
  raise Exception.Create('Reading a same-size source edit must require an index refresh.');
end;

procedure CheckRepositoryIdentity(const AFixtureRoot, ADatabase: String);
var
  LOtherRoot: String;
begin
  LOtherRoot := AFixtureRoot + 'repo';
  if DirectoryExists(LOtherRoot) then
    LOtherRoot := AFixtureRoot + 'Other';
  if not ForceDirectories(LOtherRoot + PathDelim + 'research') then
    raise EInOutError.Create('Cannot create the second repository fixture.');
  try
    TResearchCatalog.Create(LOtherRoot, ADatabase).Free;
  except
    on E: Exception do
    begin
      if Pos('bound to a different repository', E.Message) = 0 then
        raise;
      Inc(GChecks);
      Exit;
    end;
  end;
  raise Exception.Create('Separate repository directories must retain separate catalog identities.');
end;

function CatalogRevision(ACatalog: TResearchCatalog): Int64;
var
  LStatus: TJSONObject;
begin
  LStatus := ACatalog.Status(False);
  try
    Result := LStatus.Int64s['revision'];
  finally
    LStatus.Free;
  end;
end;

function ReadExportFile(const APath: String): RawByteString;
var
  LFile: TFileStream;
begin
  LFile := TFileStream.Create(APath, fmOpenRead);
  try
    SetLength(Result, LFile.Size);
    if Result <> '' then
      LFile.ReadBuffer(Result[1], Length(Result));
  finally
    LFile.Free;
  end;
end;

procedure CheckExport;
const
  CShortTerms = 64;
var
  LCatalog: TResearchCatalog;
  LOutput, LBody, LSuffix, LTerm: String;
  LIndex: Integer;
  LManifest: TJSONObject;
  {$IFDEF LINUX}
  LSaved, LBudget: TRLimit;
  {$ENDIF}

  procedure CheckShard(const AFirstTerm, ARecords: RawByteString);
  var
    LByte: AnsiChar;
    LHash, LKeyIndex: Integer;
    LKey: String;
  begin
    LHash := 0;
    for LByte in AFirstTerm do
      LHash := (LHash * 31 + Ord(LByte)) and 4095;
    LKey := LowerCase(IntToHex(LHash, 3));
    if ReadExportFile(LOutput + 'postings/' + LKey + '.bin') <> 'POC1' + ARecords then
      raise Exception.Create('Incomplete exported postings in shard ' + LKey);
    for LKeyIndex := 0 to LManifest.Arrays['shards'].Count - 1 do
      if LManifest.Arrays['shards'].Strings[LKeyIndex] = LKey then
        Exit;
    raise Exception.Create('Missing shard in the export manifest: ' + LKey);
  end;

begin
  LBody := '';
  for LIndex := 100 to 100 + CShortTerms - 1 do
    LBody := LBody + 'cacao' + IntToStr(LIndex) + ' ';
  // cacao and melon have the same polynomial hash. Their common suffix makes
  // each record large enough to flush the shard before its next write.
  LSuffix := StringOfChar('x', 8192 - Length('cacao'));
  Put('research/terms.txt', LBody + 'cacao' + LSuffix + ' melon' + LSuffix);
  LOutput := GRoot + 'search' + PathDelim;
  LCatalog := TResearchCatalog.Create(GRoot, GRoot + 'catalog.sqlite3');
  try
    LCatalog.Refresh;
    {$IFDEF LINUX}
    if fpGetRLimit(RLIMIT_NOFILE, @LSaved) <> 0 then
      raise EInOutError.Create('Cannot read the descriptor limit.');
    LBudget := LSaved;
    if LBudget.rlim_cur > 32 then
      LBudget.rlim_cur := 32;
    if fpSetRLimit(RLIMIT_NOFILE, @LBudget) <> 0 then
      raise EInOutError.Create('Cannot limit export descriptors.');
    try
    {$ENDIF}
      LCatalog.ExportSearch(LOutput);
    {$IFDEF LINUX}
    finally
      if fpSetRLimit(RLIMIT_NOFILE, @LSaved) <> 0 then
        raise EInOutError.Create('Cannot restore the descriptor limit.');
    end;
    {$ENDIF}
  finally
    LCatalog.Free;
  end;
  LManifest := GetJSON(ReadExportFile(LOutput + 'manifest.json')) as TJSONObject;
  try
    if (LManifest.Arrays['shards'].Count <> CShortTerms + 1) or
      (LManifest.Integers['term_count'] <> CShortTerms + 2) then
      raise Exception.Create('The manifest must include every exported shard and term.');
    // Every term belongs only to document 1. Its posting count and delta are both 1.
    for LIndex := 100 to 100 + CShortTerms - 1 do
    begin
      LTerm := 'cacao' + IntToStr(LIndex);
      CheckShard(LTerm, #8 + LTerm + #1#1);
    end;
    // 8192 encoded as an unsigned varint is $80 $40.
    CheckShard('cacao' + LSuffix, #$80#$40'cacao' + LSuffix + #1#1#$80#$40'melon' + LSuffix + #1#1);
    Inc(GChecks);
  finally
    LManifest.Free;
  end;
end;

procedure Run;
var
  LCatalog: TResearchCatalog;
  LFixtureRoot, LFirstRoot, LDatabase: String;
  LPrefix: UTF8String;
  LRevision: Int64;

  procedure CheckReopen(const ARoot: String);
  var
    LReopened: TResearchCatalog;
  begin
    LReopened := TResearchCatalog.Create(ARoot, IncludeTrailingPathDelimiter(ARoot) + 'catalog.sqlite3');
    try
      if CatalogRevision(LReopened) <> LRevision then
        raise Exception.Create('Reopening the indexed checkout must preserve its catalog revision.');
      Inc(GChecks);
      CheckPage(LReopened, 'source_text', '2020-2024', 0, 2, 0, -1, []);
      CheckPage(LReopened, 'source_text', '2020-2024', 0, 2, 1, -1, [CArchive], 'summer tremor');
      CheckIdentifier(LReopened, 'PMID:85000002', CLocal);
      CheckSourcePages(LReopened, LPrefix);
    finally
      LReopened.Free;
    end;
  end;

begin
  if (ParamCount <> 1) or (ParamStr(1) = '') or DirectoryExists(ParamStr(1)) or
    FileExists(ParamStr(1)) then
  begin
    raise EArgumentException.Create('Pass a fresh fixture directory under the build output.');
  end;
  LFixtureRoot := IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(1)));
  GRoot := LFixtureRoot + 'Repo' + PathDelim;
  Put(CForum, CForumText);
  Put(COlderForum);
  Put(CHistorical);
  Put(CCeremony);
  Put(CPersonal);
  Put(CLocal, 'Title: Published food use in local knowledge'#10 +
    'Source: https://pmc.ncbi.nlm.nih.gov/articles/PMC85000001/'#10 +
    'PMID: 85000001'#10'PMCID: PMC85000001'#10'DOI: 10.1234/food-use'#10#10 + CText);
  // The 2-byte é starts in the last byte of the 16 KiB page window.
  LPrefix := CText + StringOfChar(' ', 16383 - Length(CText));
  Put(CArchive, LPrefix + CPageTail);
  SetArchiveStamp(1);
  Put(CCulture + 'README.md');
  Put('research/Cultural-and-Experiential.md');
  Put('research/2020-2024/Observations/Cultural-and-Experiential/Conversations/note.txt');

  {$IFDEF LINUX}
  LFirstRoot := LFixtureRoot + 'Checkout';
  if fpSymlink('Repo', PChar(LFirstRoot)) <> 0 then
    raise EInOutError.Create('Cannot create the checkout alias.');
  {$ELSE}
  LFirstRoot := GRoot;
  {$ENDIF}
  LDatabase := IncludeTrailingPathDelimiter(LFirstRoot) + 'catalog.sqlite3';
  LCatalog := TResearchCatalog.Create(LFirstRoot, LDatabase);
  try
    LCatalog.Refresh;
    CheckPage(LCatalog, 'all', '', 0, 1, 10, 1, [CHistorical]);
    CheckPage(LCatalog, 'conversations', '', 0, 1, 2, 1, [COlderForum]);
    CheckPage(LCatalog, 'cultural', '', 0, 2, 6, 2, [CHistorical, COlderForum]);
    CheckPage(LCatalog, 'conversations', '', 1, 1, 2, -1, [CForum]);
    CheckPage(LCatalog, 'conversations', '2020-2024', 0, 2, 1, -1, [CForum]);
    CheckPage(LCatalog, 'conversations', '1595-1599', 0, 2, 0, -1, []);
    CheckPage(LCatalog, 'traditional_practices', '1595-1599', 0, 2, 1, -1, [CHistorical]);
    CheckPage(LCatalog, 'ceremonial_accounts', '', 0, 2, 1, -1, [CCeremony]);
    CheckPage(LCatalog, 'personal_reports', '', 0, 2, 1, -1, [CPersonal]);
    CheckPage(LCatalog, 'local_knowledge', '', 0, 2, 1, -1, [CLocal]);
    CheckPage(LCatalog, 'source_text', '2020-2024', 0, 2, 1, -1, [CArchive]);
    CheckSourcePages(LCatalog, LPrefix);
    CheckCulturalMetadata(LCatalog);
    CheckIdentifier(LCatalog, 'PMID:85000001', CLocal);
    CheckIdentifier(LCatalog, 'PMCID:PMC85000001', CLocal);
    CheckIdentifier(LCatalog, 'DOI:10.1234/food-use', CLocal);

    CheckPage(LCatalog, 'conversations', '2020-2024', 0, 2, 1, -1, [CForum]);
    Put(CSecondForum, CForumText);
    Put(CLocal, 'Title: Revised published source'#10 +
      'Source: https://pubmed.ncbi.nlm.nih.gov/85000002/'#10'PMID: 85000002'#10#10 + CText);
    LPrefix := StringReplace(LPrefix, 'coffee', 'summer', []);
    Put(CArchive, LPrefix + CPageTail);
    SetArchiveStamp(2);
    CheckStaleSource(LCatalog);
    LCatalog.Refresh;
    CheckPage(LCatalog, 'conversations', '2020-2024', 0, 2, 2, -1, [CForum, CSecondForum]);
    CheckIdentifier(LCatalog, 'PMID:85000002', CLocal);
    CheckIdentifier(LCatalog, 'PMID:85000001', '');
    CheckIdentifier(LCatalog, 'PMCID:PMC85000001', '');
    CheckIdentifier(LCatalog, 'DOI:10.1234/food-use', '');
    LRevision := CatalogRevision(LCatalog);
  finally
    LCatalog.Free;
  end;
  {$IFDEF WINDOWS}
  if DirectoryExists(LFixtureRoot + 'rEpO') then
    GRoot := LFixtureRoot + 'rEpO' + PathDelim;
  {$ENDIF}
  CheckReopen(GRoot);
  {$IFDEF LINUX}
  CheckReopen(LFirstRoot);
  {$ENDIF}
  CheckRepositoryIdentity(LFixtureRoot, LDatabase);
  GRoot := LFixtureRoot + 'ExportRepo' + PathDelim;
  CheckExport;
  WriteLn(GChecks, ' catalog category, identity, refresh, reopen, paging and export checks passed.');
end;

begin
  {$IFDEF LINUX}
  AllowDirectorySeparators := [DirectorySeparator];
  SetMultiByteFileSystemCodePage(CP_UTF8);
  SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  {$ENDIF}
  SetMultiByteConversionCodePage(CP_UTF8);
  Run;
end.
