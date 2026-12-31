{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Internal: the documents in memory that TLandrixXmlXsdResolver and
  TLandrixXmlSchematronCompiler find under a name.

  A name is written like a file path ("common/types.xsd"). It is compared
  as LandrixXmlMemoryFileName writes it: "/" as the separator, "." and ".."
  resolved in the text alone (neither the disk nor the current directory
  matters), and without regard to case where file names usually are (ASCII
  case folding on Windows and macOS). }

unit LandrixXmlMemoryFiles;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  Classes,
  Contnrs,
  LandrixXmlBase;

type
  TLandrixXmlMemoryFile = class
  private
    FName: string;
    FIdentity: string;
    FBytes: TLandrixXmlUtf8;
    FIsUtf8: Boolean;
  public
    { as LandrixXmlMemoryFileName writes it }
    property Name: string read FName;
    { the content as it was added }
    property Bytes: TLandrixXmlUtf8 read FBytes;
    { True: UTF-8 text, whatever its XML declaration says; False: the bytes
      of a document, whose byte order mark and declaration count }
    property IsUtf8: Boolean read FIsUtf8;
  end;

  TLandrixXmlMemoryFiles = class
  private
    FItems: TObjectList;
  public
    constructor Create;
    destructor Destroy; override;
    { A document of the same name is replaced. An empty name raises
      xecInvalidArgument. The result is the name as it is kept. }
    function Add(const Name: string; const Bytes: TLandrixXmlUtf8; IsUtf8: Boolean): string;
    { The bytes from the stream's position to its end are copied; a read
      error raises xecGeneral, as when a document is read. }
    function AddStream(const Name: string; Stream: TStream): string;
    { nil if there is none }
    function Find(const Name: string): TLandrixXmlMemoryFile;
  end;

{ The name with "/" as the separator and without "." and ".." (a ".." that
  leads out of a relative name stays). }
function LandrixXmlMemoryFileName(const Name: string): string;

{ The name Path has in a document named Base: relative to the folder of
  Base unless it starts with a separator or a drive. }
function LandrixXmlMemoryFileCombine(const Base, Path: string): string;

{ What identifies a file name: it is case-insensitive where the file
  system usually is (ASCII case folding). }
function LandrixXmlFileIdentity(const FileName: string): string;

implementation

{ Name with "/" for "\", but for one that is the second byte of a character
  (a Japanese code page) }
function WithSlashes(const Name: string): string;
var
  I: Integer;
begin
  Result := Name;
  for I := 1 to Length(Result) do
    if (Result[I] = '\') and (ByteType(Name, I) <> mbTrailByte) then
      Result[I] := '/';
end;

{ the length of the root of S (slashes only): "/", "//", "C:/", "C:" }
function RootLength(const S: string): Integer;
begin
  Result := 0;
  if Copy(S, 1, 2) = '//' then
    Result := 2
  else if Copy(S, 1, 1) = '/' then
    Result := 1
  else if Copy(S, 2, 2) = ':/' then
    Result := 3
  else if Copy(S, 2, 1) = ':' then
    Result := 2;
end;

{ the position of the last "/" of S, 0 if there is none }
function LastSlash(const S: string): Integer;
begin
  Result := Length(S);
  while (Result > 0) and (S[Result] <> '/') do
    Dec(Result);
end;

function LandrixXmlMemoryFileName(const Name: string): string;
var
  S, Root, Part: string;
  I, Start, Slash: Integer;
begin
  S := WithSlashes(Name);
  I := RootLength(S);
  Root := Copy(S, 1, I);
  Result := '';
  Start := I + 1;
  while Start <= Length(S) do
  begin
    I := Start;
    while (I <= Length(S)) and (S[I] <> '/') do
      Inc(I);
    Part := Copy(S, Start, I - Start);
    Start := I + 1;
    if (Part = '') or (Part = '.') then
      Continue;
    Slash := LastSlash(Result);
    if Part <> '..' then
    begin
      if Result <> '' then
        Result := Result + '/';
      Result := Result + Part;
    end
    else if (Result <> '') and (Copy(Result, Slash + 1, MaxInt) <> '..') then
    begin
      { without the last part and the separator before it }
      if Slash = 0 then
        Result := ''
      else
        Result := Copy(Result, 1, Slash - 1);
    end
    else if Root = '' then
    begin
      if Result <> '' then
        Result := Result + '/';
      Result := Result + '..';
    end;
  end;
  Result := Root + Result;
end;

function LandrixXmlMemoryFileCombine(const Base, Path: string): string;
var
  S: string;
begin
  S := WithSlashes(Path);
  if RootLength(S) = 0 then
  begin
    Result := WithSlashes(Base);
    S := Copy(Result, 1, LastSlash(Result)) + S;
  end;
  Result := LandrixXmlMemoryFileName(S);
end;

function LandrixXmlFileIdentity(const FileName: string): string;
begin
  {$IFDEF MSWINDOWS}
  Result := LowerCase(FileName);
  {$ELSE}
  {$IFDEF DARWIN}
  Result := LowerCase(FileName);
  {$ELSE}
  {$IFDEF MACOS}
  Result := LowerCase(FileName);
  {$ELSE}
  Result := FileName;
  {$ENDIF}
  {$ENDIF}
  {$ENDIF}
end;

{ --- TLandrixXmlMemoryFiles --------------------------------------------- }

constructor TLandrixXmlMemoryFiles.Create;
begin
  inherited Create;
  FItems := TObjectList.Create(True);
end;

destructor TLandrixXmlMemoryFiles.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

function TLandrixXmlMemoryFiles.Add(const Name: string; const Bytes: TLandrixXmlUtf8; IsUtf8: Boolean): string;
var
  Item: TLandrixXmlMemoryFile;
begin
  Result := LandrixXmlMemoryFileName(Name);
  if Result = '' then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'A document in memory needs a name');
  Item := Find(Result);
  if Item = nil then
  begin
    Item := TLandrixXmlMemoryFile.Create;
    FItems.Add(Item);
  end;
  Item.FName := Result;
  Item.FIdentity := LandrixXmlFileIdentity(Result);
  Item.FBytes := Bytes;
  Item.FIsUtf8 := IsUtf8;
end;

function TLandrixXmlMemoryFiles.AddStream(const Name: string; Stream: TStream): string;
const
  FirstSize = 65536;
var
  Bytes: TLandrixXmlUtf8;
  Size: Integer;
  Count: Longint;
begin
  if Stream = nil then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'A document in memory needs a stream');
  Bytes := '';
  Size := 0;
  repeat
    if Size = Length(Bytes) then
    begin
      if Size > MaxInt div 2 then
        raise ELandrixXmlError.CreateCode(xecLimit, 'Input too large: ' + Name);
      SetLength(Bytes, 2 * Size + FirstSize);
    end;
    Count := Stream.Read(Bytes[Size + 1], Length(Bytes) - Size);
    if Count < 0 then
      raise ELandrixXmlError.CreateCode(xecGeneral, 'The stream reported a read error: ' + Name);
    Inc(Size, Integer(Count));
  until Count = 0;
  SetLength(Bytes, Size);
  Result := Add(Name, Bytes, False);
end;

function TLandrixXmlMemoryFiles.Find(const Name: string): TLandrixXmlMemoryFile;
var
  I: Integer;
  Identity: string;
begin
  Result := nil;
  if FItems.Count = 0 then
    Exit;
  Identity := LandrixXmlFileIdentity(LandrixXmlMemoryFileName(Name));
  for I := 0 to Integer(FItems.Count) - 1 do
    if TLandrixXmlMemoryFile(FItems[I]).FIdentity = Identity then
    begin
      Result := TLandrixXmlMemoryFile(FItems[I]);
      Exit;
    end;
end;

end.
