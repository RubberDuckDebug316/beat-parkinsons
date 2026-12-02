{ Copyright (c) 2026 beat-parkinsons contributors. All rights reserved. }

type
  TSourceFileInfo = Stat;

const
  // FPC 3.2.2 uses asm-generic values for these flags even on ARM and PowerPC.
  {$IF defined(CPUARM) or defined(CPUAARCH64) or defined(CPUPOWERPC) or defined(CPUPOWERPC64) or defined(CPUM68K)}
  LinuxDirectory = 1 shl 14;
  LinuxNoFollow = 1 shl 15;
  {$ELSE}
  LinuxDirectory = O_DIRECTORY;
  LinuxNoFollow = O_NOFOLLOW;
  {$ENDIF}
  {$IF defined(CPUSPARC) or defined(CPUSPARC64)}
  LinuxPathOnly = 1 shl 24; // O_PATH
  LinuxCloseOnExec = 1 shl 22;
  {$ELSE}
  LinuxPathOnly = 1 shl 21; // O_PATH
  LinuxCloseOnExec = O_CLOEXEC;
  {$ENDIF}

function FileStamp(const AInfo: Stat): Int64;
begin
  Result := Int64(AInfo.st_mtime) * 1000000000 + Int64(AInfo.st_mtime_nsec);
end;

function CatalogStampMatches(const AInfo: Stat; ABytes, AMTime: Int64): Boolean;
begin
  Result := (AInfo.st_size = ABytes) and (FileStamp(AInfo) = AMTime);
end;

function DescriptorPath(AHandle: THandle): UTF8String;
begin
  Result := '/proc/self/fd/' + UTF8String(IntToStr(AHandle));
end;

function SourceHandlePathMatches(AHandle: THandle; const APath: UnicodeString): Boolean;
var
  LExpected, LActual: UTF8String;
  LSize: ssize_t;
begin
  LExpected := UTF8Encode(APath);
  // One extra byte distinguishes an exact pathname from a truncated longer one.
  SetLength(LActual, Length(LExpected) + 1);
  LSize := fpReadLink(PAnsiChar(DescriptorPath(AHandle)), PAnsiChar(LActual), Length(LActual));
  if LSize <> Length(LExpected) then
    Exit(False);
  SetLength(LActual, LSize);
  Result := LActual = LExpected;
end;

function OpenSourceRoot(const ARoot: UnicodeString): THandle;
begin
  Result := fpOpen(PAnsiChar(UTF8Encode(ARoot)), O_RDONLY or LinuxDirectory or
    LinuxNoFollow or LinuxCloseOnExec);
end;

function OpenLinuxRegularFile(const APath: UTF8String): THandle;
var
  LPathHandle: THandle;
  LInfo: Stat;
begin
  // O_PATH pins the entry without opening a device or waiting on a FIFO.
  // Only the verified, singly linked regular file is reopened for reading.
  LPathHandle := fpOpen(PAnsiChar(APath), LinuxPathOnly or LinuxNoFollow or LinuxCloseOnExec);
  if LPathHandle < 0 then
    RaiseLastOSError(fpGetErrno);
  try
    if fpFStat(LPathHandle, LInfo) <> 0 then
      RaiseLastOSError(fpGetErrno);
    if not fpS_ISREG(LInfo.st_mode) or (LInfo.st_nlink <> 1) then
      raise ECatalogReadError.Create('Path does not name a singly linked regular file');
    Result := fpOpen(PAnsiChar(DescriptorPath(LPathHandle)), O_RDONLY or LinuxCloseOnExec);
    if Result < 0 then
      RaiseLastOSError(fpGetErrno);
  finally
    FileClose(LPathHandle);
  end;
end;

function OpenSourceChild(AParent: THandle; const AName: UnicodeString;
  ADirectory: Boolean): THandle;
var
  LPath: UTF8String;
begin
  LPath := DescriptorPath(AParent) + '/' + UTF8Encode(AName);
  if ADirectory then
  begin
    Result := fpOpen(PAnsiChar(LPath), O_RDONLY or LinuxDirectory or LinuxNoFollow or LinuxCloseOnExec);
    if Result >= 0 then
      Exit;
  end
  else
  begin
    try
      Exit(OpenLinuxRegularFile(LPath));
    except
      on EOSError do ;
      on ECatalogReadError do ;
    end;
  end;
  raise ESourceReadError.Create('The indexed source is missing, linked, or unavailable.');
end;

procedure SourceHandleInfo(AHandle: THandle; ADirectory: Boolean; out AInfo: Stat);
begin
  if fpFStat(AHandle, AInfo) <> 0 then
    raise ESourceReadError.Create('Cannot verify the indexed source.');
  if (ADirectory and not fpS_ISDIR(AInfo.st_mode)) or
    (not ADirectory and (not fpS_ISREG(AInfo.st_mode) or (AInfo.st_nlink <> 1))) then
    raise ESourceReadError.Create('The indexed source uses an unsupported filesystem link.');
end;

procedure InventoryHandleInfo(AHandle: THandle; const AExpectedPath: UnicodeString;
  out AInfo: Stat);
begin
  if fpFStat(AHandle, AInfo) <> 0 then
    RaiseLastOSError(fpGetErrno);
  if not fpS_ISREG(AInfo.st_mode) or (AInfo.st_nlink <> 1) or
    not SourceHandlePathMatches(AHandle, AExpectedPath) then
    raise ECatalogReadError.Create('Path ceased to name the regular file during refresh');
end;
