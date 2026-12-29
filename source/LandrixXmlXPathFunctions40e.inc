{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: fn:decode-from-uri, fn:parse-uri,
  fn:build-uri and fn:hash of XPath 4.0 (profile xppXPath40 only; F&O 4.0,
  draft of 16 December 2026, sections 5.3.18, 7.1 and 7.6). They take
  strings apart and put them together; nothing is opened. }

{ --- fn:decode-from-uri ------------------------------------------------------ }

const
  { U+FFFD in UTF-8 }
  ReplacementUtf8: array[0..2] of AnsiChar = (AnsiChar($EF), AnsiChar($BF), AnsiChar($BD));

{ The octets S read as UTF-8: each sequence that is incomplete, not the
  shortest form or no character of XML 1.0 becomes one U+FFFD, the octet
  after it starts the next one }
function OctetsToText40(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
const
  { the lowest code point of a sequence of 1 to 4 octets }
  Lowest: array[1..4] of Cardinal = (0, $80, $800, $10000);
var
  B: TTextBuffer;
  I, K, Need: Integer;
  C: Cardinal;
begin
  BufInit(B, MaxInt);
  I := 1;
  while I <= TextLen(S) do
  begin
    C := Ord(S[I]);
    { 0: no first octet }
    Need := 0;
    case C of
      0..$7F: Need := 1;
      $C0..$DF:
        begin
          Need := 2;
          C := C and $1F;
        end;
      $E0..$EF:
        begin
          Need := 3;
          C := C and $0F;
        end;
      $F0..$F7:
        begin
          Need := 4;
          C := C and 7;
        end;
    end;
    K := 1;
    while (K < Need) and (I + K <= Length(S)) and (Ord(S[I + K]) and $C0 = $80) do
    begin
      C := (C shl 6) or (Cardinal(Ord(S[I + K])) and $3F);
      Inc(K);
    end;
    if (K = Need) and (C >= Lowest[Need]) and LandrixXmlIsXmlChar(C) then
      BufAdd(B, PAnsiChar(S) + I - 1, K)
    else
      BufAdd(B, @ReplacementUtf8[0], 3);
    Inc(I, K);
  end;
  Result := BufText(B);
end;

{ fn:decode-from-uri; with Form also "+" as a space (the decoding of query
  parameters). A "%" without two hex digits is one U+FFFD together with
  the two octets after it, or the characters that these belong to. }
function DecodeFromUri40(const S: TLandrixXmlUtf8; Form: Boolean): TLandrixXmlUtf8;
var
  B: TTextBuffer;
  I, K, Len: Integer;
  Changed: Boolean;
begin
  Changed := False;
  Len := TextLen(S);
  BufInit(B, MaxInt);
  I := 1;
  while I <= Len do
  begin
    if S[I] = '%' then
    begin
      Changed := True;
      if (I + 2 <= Len) and (S[I + 1] in ['0'..'9', 'A'..'F', 'a'..'f']) and
        (S[I + 2] in ['0'..'9', 'A'..'F', 'a'..'f']) then
      begin
        BufChar(B, AnsiChar(HexDigitValue(AnsiChar(S[I + 1])) shl 4 or HexDigitValue(AnsiChar(S[I + 2]))));
        Inc(I, 3);
      end
      else
      begin
        BufAdd(B, @ReplacementUtf8[0], 3);
        K := 0;
        Inc(I);
        while (I <= Len) and ((K < 2) or (Ord(S[I]) and $C0 = $80)) do
        begin
          Inc(I);
          Inc(K);
        end;
      end;
    end
    else
    begin
      if Form and (S[I] = '+') then
      begin
        Changed := True;
        BufChar(B, ' ');
      end
      else
        BufChar(B, AnsiChar(S[I]));
      Inc(I);
    end;
  end;
  if Changed then
    Result := OctetsToText40(BufText(B))
  else
    Result := S;
end;

{ --- the parts of a URI ------------------------------------------------------ }

const
  { the fields of fn:uri-structure-record }
  UriFields: array[0..13] of string = ('uri', 'scheme', 'absolute', 'hierarchical', 'authority', 'userinfo',
    'host', 'port', 'path', 'query', 'fragment', 'path-segments', 'query-parameters', 'filepath');
  ufUri = 0;
  ufScheme = 1;
  ufAbsolute = 2;
  ufHierarchical = 3;
  ufAuthority = 4;
  ufUserInfo = 5;
  ufHost = 6;
  ufPort = 7;
  ufPath = 8;
  ufQuery = 9;
  ufFragment = 10;
  ufSegments = 11;
  ufParameters = 12;
  ufFilePath = 13;

{ the place of the first C in S from From on, 0 for none }
function PlaceOf(C: AnsiChar; const S: TLandrixXmlUtf8; From: Integer): Integer;
begin
  Result := From;
  while (Result <= Length(S)) and (S[Result] <> C) do
    Inc(Result);
  if Result > Length(S) then
    Result := 0;
end;

{ the schemes that the draft calls non-hierarchical }
function OpaqueScheme(const Scheme: TLandrixXmlUtf8): Boolean;
var
  S: TLandrixXmlUtf8;
begin
  S := MapCase(Scheme, False);
  Result := (S = 'jar') or (S = 'mailto') or (S = 'news') or (S = 'tag') or (S = 'tel') or (S = 'urn');
end;

{ the default port of the schemes that the draft names, 0 for others }
function DefaultPort(const Scheme: TLandrixXmlUtf8): Integer;
var
  S: TLandrixXmlUtf8;
begin
  S := MapCase(Scheme, False);
  Result := 0;
  if S = 'http' then
    Result := 80
  else if S = 'https' then
    Result := 443
  else if S = 'ftp' then
    Result := 21
  else if S = 'ssh' then
    Result := 22;
end;

function IsDefaultPort(const Port: TLandrixXmlXPathItem; const Scheme: TLandrixXmlUtf8): Boolean;
begin
  Result := (DefaultPort(Scheme) > 0) and
    (LandrixXmlDecimalCompare(ItemDecimal(Port), LandrixXmlDecimalFromInt64(DefaultPort(Scheme))) = 0);
end;

{ "user:password" with a password that is not empty }
function HasPassword(const UserInfo: TLandrixXmlUtf8): Boolean;
var
  P: Integer;
begin
  P := PlaceOf(':', UserInfo, 1);
  Result := (P > 0) and (P < Length(UserInfo));
end;

{ S, an authority without its user information, as host or host:port; in
  brackets (Bracket) or without a colon in the host }
function SplitHost(const S: TLandrixXmlUtf8; Bracket: Boolean; out Host, Port: TLandrixXmlUtf8): Boolean;
var
  P: Integer;
begin
  Host := '';
  Port := '';
  if Bracket then
  begin
    Result := Copy(S, 1, 1) = '[';
    if Result then
    begin
      P := PlaceOf(']', S, 1) + 1;
      Result := (P > 1) and ((P > Length(S)) or (S[P] = ':'));
    end
    else
      P := 0;
  end
  else
  begin
    P := PlaceOf(':', S, 1);
    if P = 0 then
      P := Length(S) + 1;
    Result := P > 1;
  end;
  if not Result then
    Exit;
  Host := Copy(S, 1, P - 1);
  Port := Copy(S, P + 1, MaxInt);
  Result := PlaceOf(':', Port, 1) = 0;
end;

function IsDigits(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9']) then
      Result := False;
end;

{ --- fn:parse-uri ------------------------------------------------------------ }

{ The parts of an authority (Authority, not empty) set in Fields; a port
  that is no number is left out }
procedure ParseAuthority40(const Authority, Scheme: TLandrixXmlUtf8; Deprecated, OmitPorts: Boolean;
  var Fields: array of TLandrixXmlXPathSequence);
var
  Rest, Host, Port: TLandrixXmlUtf8;
  D: TLandrixXmlDecimal;
  At: Integer;
begin
  Fields[ufAuthority] := LandrixXmlXPathStringItem(Authority);
  At := PlaceOf('@', Authority, 1);
  Rest := Copy(Authority, At + 1, MaxInt);
  if (At > 0) and (Deprecated or not HasPassword(Copy(Authority, 1, At - 1))) then
    Fields[ufUserInfo] := LandrixXmlXPathStringItem(Copy(Authority, 1, At - 1));
  { the expressions of the draft make the user information optional: with
    an "@" the whole authority is the second choice }
  if not SplitHost(Rest, True, Host, Port) and not SplitHost(Authority, True, Host, Port) then
  begin
    if (Copy(Rest, 1, 1) = '[') or (Copy(Authority, 1, 1) = '[') then
      Fail('FOUR0001', 'parse-uri(): the "[" in the authority ''' + LandrixXmlEscapeForMessage(Authority, 60) +
        ''' has no "]" at the end of the host');
    if not SplitHost(Rest, False, Host, Port) and not SplitHost(Authority, False, Host, Port) then
      Exit;
  end;
  Fields[ufHost] := LandrixXmlXPathStringItem(Host);
  if IsDigits(Port) and LandrixXmlTryParseDecimalInteger(Port, D) then
  begin
    Fields[ufPort] := SingleSeq(IntegerItem(D));
    if OmitPorts and IsDefaultPort(Fields[ufPort].Items[0], Scheme) then
      Fields[ufPort] := LandrixXmlXPathEmpty;
  end;
end;

{ the map of the parameters in the query S }
function TLandrixXmlXPathEvaluator.QueryParameters40(const S: TLandrixXmlUtf8): TLandrixXmlXPathItem;
var
  Entries: TMapBuilder;
  Token, Key: TLandrixXmlUtf8;
  Start, Stop, P: Integer;
begin
  Entries := TMapBuilder.Create(Self);
  try
    Start := 1;
    repeat
      Stop := PlaceOf('&', S, Start);
      if Stop = 0 then
        Stop := Length(S) + 1;
      Token := Copy(S, Start, Stop - Start);
      P := PlaceOf('=', Token, 1);
      Key := '';
      if P > 0 then
        Key := DecodeFromUri40(Copy(Token, 1, P - 1), True);
      Entries.Combine(StringItem(xikString, Key),
        LandrixXmlXPathStringItem(DecodeFromUri40(Copy(Token, P + 1, MaxInt), True)));
      Start := Stop + 1;
    until Stop > Length(S);
    Result := Entries.Freeze;
  finally
    Entries.Free;
  end;
end;

{ fn:parse-uri: the steps of the draft in their order. hierarchical is
  known to be true for the schemes with a default port and for file; the
  slashes of a file path stay as they are on every system. }
function TLandrixXmlXPathEvaluator.ParseUri40(const Value: TLandrixXmlUtf8;
  const Options: TLandrixXmlXPathSequence; const Name: string): TLandrixXmlXPathItem;
var
  Given: TLandrixXmlXPathSequences;
  Fields: array[0..13] of TLandrixXmlXPathSequence;
  S, Scheme, Fragment, Query, Authority, FilePath: TLandrixXmlUtf8;
  Deprecated, OmitPorts, Unc, Absolute, Hierarchical, IsFile: Boolean;
  I, P, Slashes: Integer;

  { the number of slashes that S begins with }
  function LeadingSlashes: Integer;
  begin
    Result := 0;
    while (Result < Length(S)) and (S[Result + 1] = '/') do
      Inc(Result);
  end;

begin
  Deprecated := False;
  OmitPorts := False;
  Unc := False;
  if Options.Count > 0 then
  begin
    ReadRecord40(Options.Items[0], ['!allow-deprecated-features', '!omit-default-ports', '!unc-path'], True, Name,
      Given);
    Deprecated := OptionFlag40(Given[0], Name);
    OmitPorts := OptionFlag40(Given[1], Name);
    Unc := OptionFlag40(Given[2], Name);
  end;
  for I := 0 to High(Fields) do
    Fields[I] := LandrixXmlXPathEmpty;
  Fields[ufUri] := LandrixXmlXPathStringItem(Value);
  { a copy: Value may be a string that others hold }
  S := Copy(Value, 1, TextLen(Value));
  for I := 1 to Length(S) do
    if S[I] = '\' then
      S[I] := '/';
  Fragment := '';
  P := PlaceOf('#', S, 1);
  if P > 0 then
  begin
    Fragment := DecodeFromUri40(Copy(S, P + 1, MaxInt), False);
    S := Copy(S, 1, P - 1);
  end;
  Query := '';
  P := PlaceOf('?', S, 1);
  if P > 0 then
  begin
    Query := Copy(S, P + 1, MaxInt);
    S := Copy(S, 1, P - 1);
  end;
  { a scheme has two characters or more: "c:" is a drive }
  Scheme := '';
  if (S <> '') and (S[1] in ['A'..'Z', 'a'..'z']) then
  begin
    P := 2;
    while (P <= Length(S)) and (S[P] in ['A'..'Z', 'a'..'z', '0'..'9', '+', '-', '.']) do
      Inc(P);
    if (P > 2) and (P <= Length(S)) and (S[P] = ':') then
    begin
      Scheme := Copy(S, 1, P - 1);
      S := Copy(S, P + 1, MaxInt);
    end;
  end;
  Absolute := (Scheme <> '') and (Fragment = '');
  IsFile := MapCase(Scheme, False) = 'file';
  Slashes := LeadingSlashes;
  if IsFile or (Scheme = '') then
  begin
    if (Slashes + 2 <= Length(S)) and (S[Slashes + 1] in ['A'..'Z', 'a'..'z']) and
      (S[Slashes + 2] in [':', '|']) then
    begin
      Scheme := 'file';
      S := '/' + Copy(S, Slashes + 1, 1) + ':' + Copy(S, Slashes + 3, MaxInt);
    end
    else if Unc then
      Scheme := 'file';
    IsFile := Scheme <> '';
    Slashes := LeadingSlashes;
  end;
  Hierarchical := IsFile or (DefaultPort(Scheme) > 0) or not OpaqueScheme(Scheme) and (Slashes > 0);
  if Hierarchical or OpaqueScheme(Scheme) or (S <> '') then
  begin
    Fields[ufHierarchical] := BooleanSeq(Hierarchical);
    Absolute := Absolute and Hierarchical;
  end;
  FilePath := '';
  if IsFile then
  begin
    FilePath := Copy(S, Slashes + 1, MaxInt);
    if Unc and (Slashes > 1) and (FilePath <> '') then
    begin
      S := '//' + FilePath;
      FilePath := S;
    end
    else if Slashes > 0 then
    begin
      S := '/' + FilePath;
      if not ((Length(FilePath) > 2) and (FilePath[1] in ['A'..'Z', 'a'..'z']) and (FilePath[2] = ':') and
        (FilePath[3] = '/')) then
        FilePath := S;
    end;
  end
  else if Hierarchical and (Slashes > 1) and (Length(S) > 2) then
  begin
    P := PlaceOf('/', S, 3);
    if P = 0 then
      P := Length(S) + 1;
    Authority := Copy(S, 3, P - 3);
    S := Copy(S, P, MaxInt);
    if Authority <> '' then
      ParseAuthority40(Authority, Scheme, Deprecated, OmitPorts, Fields);
  end;
  if Scheme = '' then
    FilePath := S
  else
    Fields[ufScheme] := LandrixXmlXPathStringItem(Scheme);
  if Absolute then
    Fields[ufAbsolute] := BooleanSeq(True);
  if S <> '' then
  begin
    Fields[ufPath] := LandrixXmlXPathStringItem(S);
    I := 1;
    repeat
      P := PlaceOf('/', S, I);
      if P = 0 then
        P := Length(S) + 1;
      LandrixXmlXPathAppend(Fields[ufSegments], StringItem(xikString, DecodeFromUri40(Copy(S, I, P - I), False)));
      I := P + 1;
    until P > Length(S);
  end;
  if Query <> '' then
  begin
    Fields[ufQuery] := LandrixXmlXPathStringItem(Query);
    Fields[ufParameters] := SingleSeq(QueryParameters40(Query));
  end;
  if Fragment <> '' then
    Fields[ufFragment] := LandrixXmlXPathStringItem(Fragment);
  if FilePath <> '' then
    Fields[ufFilePath] := LandrixXmlXPathStringItem(DecodeFromUri40(FilePath, False));
  Result := MakeRecord40(UriFields, Fields);
end;

{ --- fn:build-uri ------------------------------------------------------------ }

{ S added to B, the characters up to the space, "%", "#", "[", "]" and those in
  Special as %HH }
procedure AddUriPart(var B: TTextBuffer; const S: TLandrixXmlUtf8; const Special: TSysCharSet);
var
  I: Integer;
begin
  for I := 1 to TextLen(S) do
    if (S[I] in [#0..' ', '%', '#', '[', ']']) or (Ord(S[I]) < $80) and (AnsiChar(S[I]) in Special) then
    begin
      BufChar(B, '%');
      BufChar(B, HexDigitsUpper[Ord(S[I]) shr 4]);
      BufChar(B, HexDigitsUpper[Ord(S[I]) and 15]);
    end
    else
      BufChar(B, AnsiChar(S[I]));
end;

{ fn:build-uri of the map Parts. The draft has dropped the option unc-path,
  but its test suite still gives it: it is taken and has no effect. }
function TLandrixXmlXPathEvaluator.BuildUri40(const Parts: TLandrixXmlXPathItem;
  const Options: TLandrixXmlXPathSequence; const Name: string): TLandrixXmlUtf8;
const
  Types: array[0..13] of string = ('xs:string?', 'xs:string?', 'xs:boolean?', 'xs:boolean?', 'xs:string?',
    'xs:string?', 'xs:string?', 'xs:integer?', 'xs:string?', 'xs:string?', 'xs:string?', 'xs:string*',
    'map(xs:string, xs:string*)?', 'xs:string?');
var
  Given, Fields: TLandrixXmlXPathSequences;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  B: TTextBuffer;
  Scheme: TLandrixXmlUtf8;
  Deprecated, OmitPorts, Opaque, First: Boolean;
  I, J: Integer;

  procedure Add(const S: TLandrixXmlUtf8);
  begin
    BufAdd(B, PAnsiChar(S), TextLen(S));
  end;

  function Present(Field: Integer): Boolean;
  begin
    Result := Fields[Field].Count > 0;
  end;

  function TextOf(Field: Integer): TLandrixXmlUtf8;
  begin
    Result := '';
    if Present(Field) then
      Result := AtomicString(Fields[Field].Items[0]);
  end;

begin
  Deprecated := False;
  OmitPorts := False;
  if Options.Count > 0 then
  begin
    ReadRecord40(Options.Items[0], ['!allow-deprecated-features', '!omit-default-ports', '!unc-path'], True, Name,
      Given);
    Deprecated := OptionFlag40(Given[0], Name);
    OmitPorts := OptionFlag40(Given[1], Name);
    OptionFlag40(Given[2], Name);
  end;
  ReadRecord40(Parts, UriFields, False, Name, Fields);
  for I := 0 to High(Types) do
    Fields[I] := ConvertTo(Fields[I], ParsedType(Types[I]), Name + ', ' + UriFields[I], False);
  BufInit(B, MaxInt);
  Scheme := TextOf(ufScheme);
  Opaque := OpaqueScheme(Scheme) or Present(ufHierarchical) and not ItemBoolean(Fields[ufHierarchical].Items[0]);
  if Present(ufScheme) then
  begin
    Add(Scheme);
    if Opaque then
      Add(':')
    else
      Add('://');
  end;
  if Present(ufUserInfo) and not Deprecated and HasPassword(TextOf(ufUserInfo)) then
    Fields[ufUserInfo] := LandrixXmlXPathEmpty;
  if Present(ufPort) and OmitPorts and IsDefaultPort(Fields[ufPort].Items[0], Scheme) then
    Fields[ufPort] := LandrixXmlXPathEmpty;
  if Present(ufUserInfo) or Present(ufHost) or Present(ufPort) then
  begin
    if Present(ufUserInfo) then
      Add(TextOf(ufUserInfo) + '@');
    Add(TextOf(ufHost));
    if Present(ufPort) then
      Add(':' + TextOf(ufPort));
  end
  else
    Add(TextOf(ufAuthority));
  if Present(ufSegments) then
    for I := 0 to Fields[ufSegments].Count - 1 do
    begin
      if I > 0 then
        BufChar(B, '/');
      if Opaque then
        Add(Fields[ufSegments].Items[I].Text)
      else
        AddUriPart(B, Fields[ufSegments].Items[I].Text, ['/', '?']);
    end
  else
    Add(TextOf(ufPath));
  if Present(ufParameters) then
  begin
    CheckContainer(Fields[ufParameters].Items[0]);
    ItemMap(Fields[ufParameters].Items[0]).GetEntries(Keys, Values);
    First := True;
    for I := 0 to Integer(High(Keys)) do
      for J := 0 to Values[I].Count - 1 do
      begin
        if First then
          BufChar(B, '?')
        else
          BufChar(B, '&');
        First := False;
        if Keys[I].Text <> '' then
        begin
          AddUriPart(B, Keys[I].Text, ['=', '&', '+']);
          BufChar(B, '=');
        end;
        AddUriPart(B, Values[I].Items[J].Text, ['=', '&', '+']);
      end;
  end
  else if Present(ufQuery) then
    Add('?' + TextOf(ufQuery));
  if Present(ufFragment) then
  begin
    BufChar(B, '#');
    AddUriPart(B, TextOf(ufFragment), []);
  end;
  Result := BufText(B);
end;

{ --- fn:hash ----------------------------------------------------------------- }

{ The hash of a string (its UTF-8) or binary value; the draft has no
  options for it }
function TLandrixXmlXPathEvaluator.Hash40(const Value: TLandrixXmlXPathItem;
  const Algorithm, Options: TLandrixXmlXPathSequence; const Name: string): TLandrixXmlXPathItem;
type
  THashFunction = function(const Data; Size: Integer): string;
var
  Given: TLandrixXmlXPathSequences;
  A, S: TLandrixXmlUtf8;
  Hash: THashFunction;
begin
  if Options.Count > 0 then
    { no key is allowed: a string never is U+0000 }
    ReadRecord40(Options.Items[0], [#0], True, Name, Given);
  A := 'MD5';
  if Algorithm.Count > 0 then
    A := MapCase(NormalizeSpace(Algorithm.Items[0].Text), True);
  Hash := nil;
  if A = 'MD5' then
    Hash := LandrixXmlMd5Hex
  else if A = 'SHA-1' then
    Hash := LandrixXmlSha1Hex
  else if A = 'SHA-256' then
    Hash := LandrixXmlSha256Hex
  else if A = 'BLAKE3' then
    Hash := LandrixXmlBlake3Hex
  else if A = 'CRC-32' then
    Hash := LandrixXmlCrc32Hex
  else
    Fail('FOHA0001', Name + ': there is no algorithm "' + LandrixXmlEscapeForMessage(A, 60) + '"');
  if Value.Kind in BinaryKinds then
    S := HexOctets(BinaryHex(Value))
  else
    S := Value.Text;
  { also of an empty string: PAnsiChar gives a pointer to its end }
  Result := StringItem(xikHexBinary, LandrixXmlStringToUtf8(UpperCase(Hash(PAnsiChar(S)^, TextLen(S)))));
end;

{ the functions of this file }
function TLandrixXmlXPathEvaluator.CallUriFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  Name: string;
begin
  Result := LandrixXmlXPathEmpty;
  if Id = xfnDecodeFromUri then
  begin
    if Args[0].Count = 0 then
      Result := LandrixXmlXPathStringItem('')
    else
      Result := LandrixXmlXPathStringItem(DecodeFromUri40(Args[0].Items[0].Text, False));
    Exit;
  end;
  if Args[0].Count = 0 then
    Exit;
  Name := LandrixXmlXPathFunctionName(Id) + '()';
  case Id of
    xfnParseUri: Result := SingleSeq(ParseUri40(Args[0].Items[0].Text, Args[1], Name));
    xfnBuildUri: Result := LandrixXmlXPathStringItem(BuildUri40(Args[0].Items[0], Args[1], Name));
  else
    Result := SingleSeq(Hash40(Args[0].Items[0], Args[1], Args[2], Name));
  end;
end;
