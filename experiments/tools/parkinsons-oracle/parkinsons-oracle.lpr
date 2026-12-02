{ Copyright (c) 2026 beat-parkinsons contributors. All rights reserved. }
program ParkinsonsOracle;

{$mode delphi}
{$H+}
{$codepage utf8}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Classes, SysUtils, StrUtils, SyncObjs, fpjson, jsonparser, parkinsonsoracle.claims,
  parkinsonsoracle.catalog, parkinsonsoracle.http;

const
  CProtocol = '2025-11-25';
  DefaultAssessmentPageSize = 8;
  MaximumAssessmentPageSize = 100;
  CToolsJSON =
    '{"tools":[' +
    '{"name":"oracle_query","description":"Find frozen local claims with the requested symptom, ' +
      'ingredient, preparation, hypothesis direction, evidence trend, and scope. Default scope returns ' +
      'only directional verdicts with assessments. Maybe remains provisional.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},"inputSchema":{"type":"object",' +
      '"additionalProperties":false,"properties":{"symptom":{"type":"string"},' +
      '"ingredient":{"type":"string"},"preparation":{"type":"string"},' +
      '"direction":{"enum":["reduces","worsens"]},"trend":{"enum":["eases","worsens",""]},' +
      '"scope":{"enum":["directional","assessed","frozen"]},' +
      '"verdict":{"enum":["True","False","Maybe True","Maybe False","Unknown","Unknown (Researched)","Unreviewed"]},' +
      '"scorecard_status":{"enum":["recorded","no_scorecard","historical_scorecard","verdict_mismatch"]},' +
      '"research_status":{"enum":["researched","partial","unreviewed"]},' +
      '"include_culture":{"type":"boolean"},' +
      '"round":{"type":"integer","minimum":1,"maximum":7},"offset":{"type":"integer","minimum":0},' +
      '"limit":{"type":"integer","minimum":1,"maximum":100}}}},' +
    '{"name":"oracle_ingredient_effects","description":"Compare ingredients across one or more ' +
      'selected symptoms. Returns may_ease, may_worsen and mixed ingredient groups, each with ' +
      'preparation, symptom, verdict, claim identity and a local reference. Unresolved symptoms ' +
      'have no directional claim in this view. The unresolved array lists ingredients with no ' +
      'directional finding for the selected symptoms. Use oracle_claim for supporting and conflicting ' +
      'assessments. These are qualified research findings.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},"inputSchema":{"type":"object",' +
      '"additionalProperties":false,"required":["symptoms"],"properties":{"symptoms":{' +
      '"type":"array","minItems":1,"items":{"type":"string","minLength":1}}}}},' +
    '{"name":"oracle_claim","description":"Read one frozen claim with its rationale, study ' +
      'assessments, citations, queue counts and matching cultural source summaries. Use assessment_limit for a smaller first reply ' +
      'and next_assessment_offset to continue. Use assessment_study in place of pagination ' +
      'to select one exact case-sensitive ledger key. With neither, all assessments are returned.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},"inputSchema":{"type":"object",' +
      '"additionalProperties":false,"required":["round","id"],"properties":{' +
      '"round":{"type":"integer","minimum":1,"maximum":7},' +
      '"id":{"type":"string","pattern":"^[0-9]{4}$"},' +
      '"assessment_offset":{"type":"integer","minimum":0},' +
      '"assessment_limit":{"type":"integer","minimum":1,"maximum":100},' +
      '"assessment_study":{"type":"string","minLength":1},' +
      '"include_culture":{"type":"boolean"}},' +
      '"not":{"anyOf":[{"required":["assessment_study","assessment_offset"]},' +
      '{"required":["assessment_study","assessment_limit"]}]}}},' +
    '{"name":"oracle_evidence_rubric","description":"Use the versioned evidence scorecard before ' +
      'rating efficacy in any food experiment round. Call without arguments for the rules. ' +
      'Pass round and id for the applied tier, independent source families and review status. ' +
      'General lookups include exact tier anchors, ledger fields and accepted values. Use include_rules to ' +
      'override whether the full rules are returned.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},"inputSchema":{"type":"object",' +
      '"additionalProperties":false,"properties":{"round":{"type":"integer","minimum":1,"maximum":7},' +
      '"id":{"type":"string","pattern":"^[0-9]{4}$"},"include_rules":{"type":"boolean"}},' +
      '"dependentRequired":{"round":["id"],"id":["round"]}}},' +
    '{"name":"oracle_check_scorecard","description":"Check a draft against the current rubric ' +
      'and frozen claim before handoff or publication. Supply the revision from oracle_evidence_rubric ' +
      'and the exact tab-separated decision and source-family tables for one claim, each with ' +
      'its header. Returns the rubric-derived verdict and anchor without writing to the repository.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},"inputSchema":{"type":"object",' +
      '"additionalProperties":false,"required":["round","id","revision","decision_tsv","sources_tsv"],' +
      '"properties":{"round":{"type":"integer","minimum":1,"maximum":7},' +
      '"id":{"type":"string","pattern":"^[0-9]{4}$"},"revision":{"type":"string","minLength":1},' +
      '"decision_tsv":{"type":"string","minLength":1},"sources_tsv":{"type":"string","minLength":1}}}},' +
    '{"name":"oracle_search_catalog","description":"Search the local research text index with ' +
      'literal terms. Use source_kind to find dated cultural records, public forum conversations, ' +
      'or archived study and registry texts. Cultural hits include source metadata and a summary.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},"inputSchema":{"type":"object",' +
      '"additionalProperties":false,"required":["terms"],"properties":{"terms":{"type":"string"},' +
      '"period":{"type":"string","pattern":"^[0-9]{4}-[0-9]{4}$"},' +
      '"source_kind":{"enum":' + CatalogSourceKinds + '},' +
      '"offset":{"type":"integer","minimum":0},"limit":{"type":"integer","minimum":1,"maximum":100}}}},' +
    '{"name":"oracle_find_sources","description":"Find archived source documents by PMID, PMCID, ' +
      'DOI, NCT, ACTRN, ISRCTN, IRCT, DRKS, TCTR or UMIN ID. Matches come from source metadata. ' +
      'Use oracle_search_catalog for citation ' +
      'mentions and other catalog notes.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},"inputSchema":{"type":"object",' +
      '"additionalProperties":false,"required":["identifiers"],"properties":{"identifiers":{' +
      '"type":"array","minItems":1,"maxItems":100,"items":{"type":"string","minLength":1}}}}},' +
    '{"name":"oracle_read_source","description":"Read a page of UTF-8 text from an exact indexed ' +
      'research path returned by the catalog. Pass next_offset as offset to continue.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},"inputSchema":{"type":"object",' +
      '"additionalProperties":false,"required":["path"],"properties":{' +
      '"path":{"type":"string","minLength":1},"offset":{"type":"integer","minimum":0}}}},' +
    '{"name":"oracle_status","description":"Check the pinned claim revision, evidence counts and ' +
      'the local research text index coverage and freshness.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},' +
      '"inputSchema":{"type":"object","additionalProperties":false}},' +
    '{"name":"oracle_filter_options","description":"List frozen symptom, ingredient and preparation ' +
      'choices and their unambiguous aliases.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},' +
      '"inputSchema":{"type":"object","additionalProperties":false}},' +
    '{"name":"oracle_backlog","description":"Summarize research review backlog across all rounds: ' +
      'directional verdicts awaiting v1 scorecards, any scorecard mismatches, per-round progress, ' +
      'and symptoms with zero directional verdicts.",' +
      '"annotations":{"readOnlyHint":true,"openWorldHint":false},' +
      '"inputSchema":{"type":"object","additionalProperties":false}}]}';

type
  TOracleTool = (otQuery, otClaim, otSearchCatalog, otStatus, otFilterOptions,
    otFindSources, otReadSource, otEvidenceRubric, otCheckScorecard, otIngredientEffects,
    otBacklog);

const
  COracleToolNames: array[TOracleTool] of String = ('oracle_query', 'oracle_claim',
    'oracle_search_catalog', 'oracle_status', 'oracle_filter_options', 'oracle_find_sources',
    'oracle_read_source', 'oracle_evidence_rubric', 'oracle_check_scorecard',
    'oracle_ingredient_effects', 'oracle_backlog');

type
  TOracle = class
  private
    FRepoRoot: String;
    FClaims: TClaimIndex;
    FCatalog: TResearchCatalog;
    FClaimsLock: TCriticalSection;
    FCatalogLock: TCriticalSection;
    function RunTool(ATool: TOracleTool; AArguments: TJSONObject): TJSONObject;
    function Index: TClaimIndex;
    function Catalog: TResearchCatalog;
    function Status: TJSONObject;
    function ReadSource(AArguments: TJSONObject): TJSONObject;
    function EvidenceRubric(AArguments: TJSONObject): TJSONObject;
    function CheckScorecard(AArguments: TJSONObject): TJSONObject;
  public
    constructor Create(const ARepoRoot: String);
    destructor Destroy; override;
    procedure RefreshCatalog;
    function Invoke(const AName: String; AArguments: TJSONObject): TJSONObject;
  end;

function ReadString(AArguments: TJSONObject; const AName, ADefault: String): String;
var
  LData: TJSONData;
begin
  LData := AArguments.Find(AName);
  if LData = nil then
    Exit(ADefault);
  if LData.JSONType <> jtString then
    raise EConvertError.Create('Expected a string for ' + AName + '.');
  Result := LData.AsString;
end;

procedure RequireClaimId(const AId: String);
var
  LDigit: Char;
begin
  if Length(AId) <> 4 then
  begin
    raise EConvertError.Create('Provide a four-digit claim ID.');
  end;
  for LDigit in AId do
  begin
    if not (LDigit in ['0'..'9']) then
    begin
      raise EConvertError.Create('Provide a four-digit claim ID.');
    end;
  end;
end;

function ReadInteger(AArguments: TJSONObject; const AName: String;
  ADefault, AMinimum, AMaximum: Integer): Integer;
var
  LData: TJSONData;
begin
  LData := AArguments.Find(AName);
  if LData = nil then
    Exit(ADefault);
  if (LData.JSONType <> jtNumber) or not TryStrToInt(LData.AsJSON, Result) or
    (Result < AMinimum) or (Result > AMaximum) then
    raise EConvertError.Create('Invalid integer for ' + AName + '.');
end;

function ReadBoolean(AArguments: TJSONObject; const AName: String;
  ADefault: Boolean): Boolean;
var
  LData: TJSONData;
begin
  LData := AArguments.Find(AName);
  if LData = nil then
  begin
    Exit(ADefault);
  end;
  if LData.JSONType <> jtBoolean then
  begin
    raise EConvertError.Create('Expected a boolean for ' + AName + '.');
  end;
  Result := LData.AsBoolean;
end;

procedure RequireFields(AArguments: TJSONObject; const AAllowed: array of String);
var
  LIndex: Integer;
  LName: String;
  LExpected: String;
  LFound: Boolean;
begin
  for LIndex := 0 to AArguments.Count - 1 do
  begin
    LName := AArguments.Names[LIndex];
    LFound := False;
    for LExpected in AAllowed do
      if LName = LExpected then
      begin
        LFound := True;
        Break;
      end;
    if not LFound then
      raise EConvertError.Create('Unknown argument: ' + LName);
  end;
end;

constructor TOracle.Create(const ARepoRoot: String);
begin
  inherited Create;
  FRepoRoot := String(CatalogRepositoryRoot(ARepoRoot));
  if not DirectoryExists(FRepoRoot + 'research') or not DirectoryExists(FRepoRoot + 'experiments') then
    raise EInOutError.Create('Pass the beat-parkinsons repository root.');
  FClaimsLock := TCriticalSection.Create;
  FCatalogLock := TCriticalSection.Create;
end;

destructor TOracle.Destroy;
begin
  FCatalog.Free;
  FClaims.Free;
  FCatalogLock.Free;
  FClaimsLock.Free;
  inherited Destroy;
end;

function TOracle.Index: TClaimIndex;
begin
  if (FClaims <> nil) and not FClaims.IsCurrent then
    FreeAndNil(FClaims);
  if FClaims = nil then
    FClaims := TClaimIndex.Create(FRepoRoot);
  Result := FClaims;
end;

function TOracle.Catalog: TResearchCatalog;
var
  LDirectory: String;
begin
  if FCatalog = nil then
  begin
    LDirectory := FRepoRoot + 'build' + PathDelim + 'parkinsons-oracle';
    if not ForceDirectories(LDirectory) then
      raise EInOutError.Create('Unable to open the local oracle build directory.');
    FCatalog := TResearchCatalog.Create(FRepoRoot, LDirectory + PathDelim + 'catalog.sqlite3');
  end;
  Result := FCatalog;
end;

function TOracle.Status: TJSONObject;
var
  LCatalogState: TJSONObject;
begin
  Result := TJSONObject.Create;
  try
    // Release the claims snapshot before opening or reading the text catalog.
    FClaimsLock.Acquire;
    try
      Result.Add('claims', Index.Status);
    finally
      FClaimsLock.Release;
    end;
    FCatalogLock.Acquire;
    try
      try
        LCatalogState := Catalog.Status;
      except
        on LException: Exception do
          LCatalogState := TJSONObject.Create(['ready', False, 'error', LException.Message]);
      end;
    finally
      FCatalogLock.Release;
    end;
    Result.Add('catalog', LCatalogState);
  except
    Result.Free;
    raise;
  end;
end;

procedure TOracle.RefreshCatalog;
begin
  Catalog.Refresh;
end;

function TOracle.Invoke(const AName: String; AArguments: TJSONObject): TJSONObject;
var
  LIndex: Integer;
  LTool: TOracleTool;
  LLock: TCriticalSection;
begin
  LIndex := IndexStr(AName, COracleToolNames);
  if LIndex < 0 then
    raise EConvertError.Create('Unknown tool: ' + AName);
  LTool := TOracleTool(LIndex);
  if LTool = otStatus then
    Exit(RunTool(LTool, AArguments));

  if LTool in [otSearchCatalog, otFindSources, otReadSource] then
    LLock := FCatalogLock
  else
    LLock := FClaimsLock;
  LLock.Acquire;
  try
    Result := RunTool(LTool, AArguments);
  finally
    LLock.Release;
  end;
end;

function TOracle.RunTool(ATool: TOracleTool; AArguments: TJSONObject): TJSONObject;
var
  LQuery: TClaimQuery;
  LId: String;
  LPeriod: String;
  LIndex: Integer;
  LTerms: String;
  LAssessmentOffset: Integer;
  LAssessmentLimit: Integer;
  LAssessmentStudy: String;
  LIdentifiers: TJSONData;
  LSymptoms: TJSONData;
begin
  case ATool of
    otQuery:
      begin
        RequireFields(AArguments, ['symptom', 'ingredient', 'preparation', 'direction',
          'trend', 'scope', 'verdict', 'scorecard_status', 'research_status', 'include_culture',
          'round', 'offset', 'limit']);
        LQuery := Default(TClaimQuery);
        LQuery.Symptom := ReadString(AArguments, 'symptom', '');
        LQuery.Ingredient := ReadString(AArguments, 'ingredient', '');
        LQuery.Preparation := ReadString(AArguments, 'preparation', '');
        LQuery.Direction := ReadString(AArguments, 'direction', '');
        LQuery.Trend := ReadString(AArguments, 'trend', '');
        LQuery.Scope := ReadString(AArguments, 'scope', 'directional');
        LQuery.Verdict := ReadString(AArguments, 'verdict', '');
        LQuery.ScorecardStatus := ReadString(AArguments, 'scorecard_status', '');
        LQuery.ResearchStatus := ReadString(AArguments, 'research_status', '');
        LQuery.OmitCulture := not ReadBoolean(AArguments, 'include_culture', True);
        LQuery.Round := ReadInteger(AArguments, 'round', 0, 1, 7);
        LQuery.Offset := ReadInteger(AArguments, 'offset', 0, 0, MaxInt);
        LQuery.Limit := ReadInteger(AArguments, 'limit', 12, 1, 100);
        Result := Index.Query(LQuery);
      end;
    otClaim:
      begin
        RequireFields(AArguments, ['round', 'id', 'assessment_offset', 'assessment_limit',
          'assessment_study', 'include_culture']);
        LId := ReadString(AArguments, 'id', '');
        LIndex := ReadInteger(AArguments, 'round', 0, 1, 7);
        if LIndex = 0 then
        begin
          raise EConvertError.Create('Provide the claim round.');
        end;
        RequireClaimId(LId);
        LAssessmentStudy := ReadString(AArguments, 'assessment_study', '');
        if AArguments.Find('assessment_study') <> nil then
        begin
          if (Trim(LAssessmentStudy) = '') or (Pos(#0, LAssessmentStudy) <> 0) then
          begin
            raise EConvertError.Create('Provide a nonempty assessment study key.');
          end;
          if (AArguments.Find('assessment_offset') <> nil) or
            (AArguments.Find('assessment_limit') <> nil) then
          begin
            raise EConvertError.Create('Use assessment_study without assessment paging.');
          end;
        end;
        LAssessmentOffset := ReadInteger(AArguments, 'assessment_offset', 0, 0, MaxInt);
        LAssessmentLimit := ReadInteger(AArguments, 'assessment_limit', -1, 1,
          MaximumAssessmentPageSize);
        if (LAssessmentLimit = -1) and (AArguments.Find('assessment_offset') <> nil) then
        begin
          LAssessmentLimit := DefaultAssessmentPageSize;
        end;
        Result := Index.Claim(LIndex, LId, LAssessmentOffset, LAssessmentLimit,
          LAssessmentStudy, ReadBoolean(AArguments, 'include_culture', True));
      end;
    otSearchCatalog:
      begin
        RequireFields(AArguments, ['terms', 'period', 'source_kind', 'offset', 'limit']);
        LTerms := ReadString(AArguments, 'terms', '');
        LPeriod := ReadString(AArguments, 'period', '');
        LIndex := ReadInteger(AArguments, 'offset', 0, 0, MaxInt);
        if (Trim(LTerms) = '') or (Length(LTerms) > 512) then
          raise EConvertError.Create('Provide nonempty search terms of at most 512 bytes.');
        Result := Catalog.Search(LTerms, LPeriod, LIndex,
          ReadInteger(AArguments, 'limit', 12, 1, 100),
          ReadString(AArguments, 'source_kind', 'all'));
      end;
    otStatus:
      begin
        RequireFields(AArguments, []);
        Result := Status;
      end;
    otFilterOptions:
      begin
        RequireFields(AArguments, []);
        Result := Index.FilterOptions;
      end;
    otFindSources:
      begin
        RequireFields(AArguments, ['identifiers']);
        LIdentifiers := AArguments.Find('identifiers');
        if not (LIdentifiers is TJSONArray) then
        begin
          raise EConvertError.Create('Provide an array of source identifiers.');
        end;
        Result := Catalog.FindSources(TJSONArray(LIdentifiers));
      end;
    otReadSource:
      begin
        Result := ReadSource(AArguments);
      end;
    otEvidenceRubric:
      begin
        Result := EvidenceRubric(AArguments);
      end;
    otCheckScorecard:
      begin
        Result := CheckScorecard(AArguments);
      end;
    otIngredientEffects:
      begin
        RequireFields(AArguments, ['symptoms']);
        LSymptoms := AArguments.Find('symptoms');
        if not (LSymptoms is TJSONArray) then
        begin
          raise EConvertError.Create('Provide an array of symptoms.');
        end;
        Result := Index.Ingredients(TJSONArray(LSymptoms));
      end;
    otBacklog:
      begin
        RequireFields(AArguments, []);
        Result := Index.Backlog;
      end;

  end;
end;

function TOracle.EvidenceRubric(AArguments: TJSONObject): TJSONObject;
var
  LRound: Integer;
  LId: String;
  LRules: TJSONData;
  LIncludeRules: Boolean;
begin
  RequireFields(AArguments, ['round', 'id', 'include_rules']);
  LRound := ReadInteger(AArguments, 'round', 0, 1, 7);
  LId := ReadString(AArguments, 'id', '');
  if (LRound <> 0) or (AArguments.Find('id') <> nil) then
  begin
    if LRound = 0 then
    begin
      raise EConvertError.Create('Provide the claim round.');
    end;
    RequireClaimId(LId);
  end;
  LIncludeRules := LId = '';
  LRules := AArguments.Find('include_rules');
  if LRules <> nil then
  begin
    if LRules.JSONType <> jtBoolean then
      raise EConvertError.Create('Expected a boolean for include_rules.');
    LIncludeRules := LRules.AsBoolean;
  end;
  Result := Index.EvidenceRubric(LRound, LId, LIncludeRules);
end;

function TOracle.CheckScorecard(AArguments: TJSONObject): TJSONObject;
var
  LRound: Integer;
  LId: String;
begin
  RequireFields(AArguments, ['round', 'id', 'revision', 'decision_tsv', 'sources_tsv']);
  LRound := ReadInteger(AArguments, 'round', 0, 1, 7);
  if LRound = 0 then
  begin
    raise EConvertError.Create('Provide the claim round.');
  end;
  LId := ReadString(AArguments, 'id', '');
  RequireClaimId(LId);
  Result := Index.CheckScorecard(LRound, LId, ReadString(AArguments, 'revision', ''),
    ReadString(AArguments, 'decision_tsv', ''), ReadString(AArguments, 'sources_tsv', ''));
end;

function TOracle.ReadSource(AArguments: TJSONObject): TJSONObject;
var
  LPath: String;
  LOffset: Integer;
begin
  RequireFields(AArguments, ['path', 'offset']);
  LPath := ReadString(AArguments, 'path', '');
  LOffset := ReadInteger(AArguments, 'offset', 0, 0, MaxInt);
  try
    Result := Catalog.ReadSource(LPath, LOffset);
  except
    on ESourceReadError do
    begin
      raise;
    end;
    on Exception do
    begin
      raise EConvertError.Create('Cannot read the currently indexed source.');
    end;
  end;
end;

function RpcError(AId: TJSONData; ACode: Integer; const AMessage: String): TJSONObject;
var
  LId: TJSONData;
begin
  if AId = nil then
    LId := TJSONNull.Create
  else
    LId := AId.Clone;
  Result := TJSONObject.Create(['jsonrpc', '2.0', 'id', LId, 'error',
    TJSONObject.Create(['code', ACode, 'message', AMessage])]);
end;

function ToolContent(const AText: String; AFailed: Boolean): TJSONObject;
begin
  Result := TJSONObject.Create(['content',
    TJSONArray.Create([TJSONObject.Create(['type', 'text', 'text', AText])])]);
  if AFailed then
    Result.Add('isError', True);
end;

function CallTool(AOracle: TOracle; AParams: TJSONObject): TJSONObject;
var
  LName: String;
  LArguments: TJSONData;
  LArgumentsOwned: TJSONObject;
  LData: TJSONObject;
begin
  LArgumentsOwned := nil;
  try
    try
      LName := ReadString(AParams, 'name', '');
      LArguments := AParams.Find('arguments');
      if LArguments = nil then
      begin
        LArgumentsOwned := TJSONObject.Create;
        LArguments := LArgumentsOwned;
      end;
      if LArguments.JSONType <> jtObject then
        raise EConvertError.Create('Tool arguments must be an object.');
      LData := AOracle.Invoke(LName, TJSONObject(LArguments));
      try
        Result := ToolContent(LData.AsJSON, False);
      finally
        LData.Free;
      end;
    except
      on LException: Exception do
        Result := ToolContent(LException.Message, True);
    end;
  finally
    LArgumentsOwned.Free;
  end;
end;

function HandleRequest(AOracle: TOracle; AData: TJSONData): TJSONObject;
var
  LRequest: TJSONObject;
  LMethod: TJSONData;
  LRpVersion: TJSONData;
  LId: TJSONData;
  LParams: TJSONData;
  LOwnedParams: TJSONObject;
  LResult: TJSONData;
  LVersion: String;
begin
  if AData.JSONType <> jtObject then
    Exit(RpcError(nil, -32600, 'Invalid Request'));
  LRequest := TJSONObject(AData);
  LMethod := LRequest.Find('method');
  LRpVersion := LRequest.Find('jsonrpc');
  LId := LRequest.Find('id');
  if (LRpVersion = nil) or (LRpVersion.JSONType <> jtString) or
    (LRpVersion.AsString <> '2.0') or (LMethod = nil) or (LMethod.JSONType <> jtString) then
    Exit(RpcError(nil, -32600, 'Invalid Request'));
  if LId = nil then
    Exit(nil);
  if not (LId.JSONType in [jtString, jtNumber]) then
    Exit(RpcError(nil, -32600, 'Invalid request ID'));
  LParams := LRequest.Find('params');
  LOwnedParams := nil;
  if LParams = nil then
  begin
    LOwnedParams := TJSONObject.Create;
    LParams := LOwnedParams;
  end;
  try
    if LParams.JSONType <> jtObject then
      Exit(RpcError(LId, -32602, 'Invalid params'));
    case IndexStr(LMethod.AsString, ['initialize', 'ping', 'tools/list', 'tools/call']) of
      0:
        begin
          LVersion := TJSONObject(LParams).Get('protocolVersion', CProtocol);
          if (LVersion <> '2025-06-18') and (LVersion <> '2025-03-26') and
            (LVersion <> '2024-11-05') then
            LVersion := CProtocol;
          LResult := TJSONObject.Create(['protocolVersion', LVersion,
            'capabilities', TJSONObject.Create(['tools', TJSONObject.Create]),
            'serverInfo', TJSONObject.Create(['name', 'parkinsons-oracle', 'version', '0.1.0']),
            'instructions', 'Start each evidence question with the Oracle before broader searches. ' +
              'Use assessed claims, exact source locators and catalog source_kind filters as needed. ' +
              'Read oracle_evidence_rubric before assigning or revisiting an efficacy rating. ' +
              'Run oracle_check_scorecard before publishing or handing off a proposed verdict. ' +
              'Hypothesis direction is the frozen wording. An Unknown is an open question.']);
        end;
      1: LResult := TJSONObject.Create;
      2: LResult := GetJSON(CToolsJSON, True);
      3: LResult := CallTool(AOracle, TJSONObject(LParams));
    else
      Exit(RpcError(LId, -32601, 'Method not found'));
    end;
    Result := TJSONObject.Create(['jsonrpc', '2.0', 'id', LId.Clone, 'result', LResult]);
  finally
    LOwnedParams.Free;
  end;
end;

procedure Serve(AOracle: TOracle);
var
  LLine: String;
  LData: TJSONData;
  LResponse: TJSONObject;
begin
  while not Eof(Input) do
  begin
    ReadLn(Input, LLine);
    LData := nil;
    LResponse := nil;
    try
      try
        LData := GetJSON(LLine, True);
        if LData = nil then
          LResponse := RpcError(nil, -32700, 'Parse error');
      except
        on EParserError do
          LResponse := RpcError(nil, -32700, 'Parse error');
        on EJSON do
          LResponse := RpcError(nil, -32700, 'Parse error');
      end;
      if LData <> nil then
      begin
        try
          LResponse := HandleRequest(AOracle, LData);
        except
          on LException: Exception do
          begin
            WriteLn(StdErr, LException.Message);
            LResponse := RpcError(nil, -32603, 'Internal error');
          end;
        end;
      end;
      if LResponse <> nil then
      begin
        WriteLn(LResponse.AsJSON);
        Flush(Output);
      end;
    finally
      LResponse.Free;
      LData.Free;
    end;
  end;
end;

procedure Run;
var
  LOracle: TOracle;
  LResult: TJSONObject;
  LCommand: String;
  LPort: Integer;
  LWebRoot: String;
  LLanBinding: String;
  LOutputDirectory: String;
  LRepository: String;
  LFile: TStringStream;
begin
  if ParamCount < 2 then
    raise EConvertError.Create('Use serve, index, status, backlog, web or model, followed by the repository path.');
  LCommand := ParamStr(1);
  LOracle := TOracle.Create(ParamStr(2));
  try
    case IndexStr(LCommand, ['serve', 'index', 'status', 'web', 'model', 'backlog']) of
      0: Serve(LOracle);
      1:
        begin
          LOracle.RefreshCatalog;
          LResult := LOracle.Catalog.Status;
          try
            WriteLn(LResult.AsJSON);
          finally
            LResult.Free;
          end;
        end;
      2:
        begin
          LResult := LOracle.Status;
          try
            WriteLn(LResult.AsJSON);
          finally
            LResult.Free;
          end;
        end;
      3:
        begin
          LPort := 8795;
          if ParamCount >= 3 then
            LPort := StrToInt(ParamStr(3));
          if (LPort < 1) or (LPort > 65535) then
            raise EConvertError.Create('The web port must be between 1 and 65535.');
          LWebRoot := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'web');
          if not DirectoryExists(LWebRoot) then
            LWebRoot := LOracle.FRepoRoot + 'build' + PathDelim + 'parkinsons-oracle' +
              PathDelim + 'web';
          LLanBinding := '';
          if ParamCount >= 4 then
            LLanBinding := ParamStr(4);
          if ParamCount > 4 then
            raise EArgumentException.Create('Use web <repo> [port] [private-ipv4/prefix].');
          // Pre-warm the claim index and catalog before listening so initial browser requests never stall.
          LOracle.Index;
          try
            LResult := LOracle.Catalog.Status;
            LResult.Free;
          except
          end;
          ServeOracleWeb(LWebRoot, LPort, LOracle.Invoke, LLanBinding);
        end;
      4:
        begin
          if (ParamCount < 3) or (ParamCount > 4) then
            raise EArgumentException.Create('Use model <repo> <output-dir> [repository-url].');
          LOutputDirectory := CatalogExportDirectory(LOracle.FRepoRoot, ParamStr(3));
          if DirectoryExists(LOutputDirectory) or
            FileExists(ExcludeTrailingPathDelimiter(LOutputDirectory)) then
            raise EInOutError.Create('The public model requires a new output directory.');
          LRepository := '';
          if ParamCount = 4 then
            LRepository := ParamStr(4);
          if (LRepository <> '') and not StartsStr('https://github.com/', LRepository) then
            raise EArgumentException.Create('Use an HTTPS GitHub repository URL for citations.');
          if not ForceDirectories(LOutputDirectory) then
            raise EInOutError.Create('Unable to create the public model directory.');
          LOracle.RefreshCatalog;
          LResult := LOracle.Index.StaticModel(LRepository);
          try
            LResult.Add('catalog', LOracle.Catalog.Status(False));
            LFile := TStringStream.Create(LResult.AsJSON);
            try
              LFile.SaveToFile(LOutputDirectory + 'claims.json');
            finally
              LFile.Free;
            end;
          finally
            LResult.Free;
          end;
          LOracle.Catalog.ExportSearch(LOutputDirectory + 'search');
        end;
      5:
        begin
          LResult := LOracle.Index.Backlog;
          try
            WriteLn(LResult.AsJSON);
          finally
            LResult.Free;
          end;
        end;
    else
      raise EConvertError.Create('Unknown command: ' + LCommand);
    end;
  finally
    LOracle.Free;
  end;
end;

begin
  {$IFDEF LINUX}
  // FPC also accepts backslashes as separators by default on Unix.
  AllowDirectorySeparators := [DirectorySeparator];
  SetMultiByteFileSystemCodePage(CP_UTF8);
  SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  {$ENDIF}
  SetMultiByteConversionCodePage(CP_UTF8);
  SetTextCodePage(Input, CP_UTF8);
  SetTextCodePage(Output, CP_UTF8);
  SetTextCodePage(StdErr, CP_UTF8);
  try
    Run;
  except
    on LException: Exception do
    begin
      WriteLn(StdErr, LException.Message);
      ExitCode := 1;
    end;
  end;
end.
