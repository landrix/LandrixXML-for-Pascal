{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: text resources (the catalog of
  AddTextResource, fn:unparsed-text, fn:unparsed-text-lines,
  fn:unparsed-text-available and the decoding they share with the XSLT
  units), JSON input (fn:parse-json, fn:json-doc: one tokenizer and
  parser without recursion) and the XML representation of JSON
  (fn:json-to-xml through the same parser, fn:xml-to-json: one walk
  without recursion). Included in the implementation section after
  LandrixXmlXPathMaps.inc. }

type
  { the encodings of text resources }
  TTextEncoding = (teUnknown, teUtf8, teUtf16, teUtf16LE, teUtf16BE, teLatin1, teUtf32, teUtf32LE, teUtf32BE,
    teCp1252, teLatin9, teAscii);

  { UTF-8 text that grows by doubling: Data[1 .. Len], at most Limit
    bytes (set by BufInit) }
  TTextBuffer = record
    Data: TLandrixXmlUtf8;
    Len: Integer;
    Limit: Integer;
  end;

  { the option duplicates of parse-json and json-doc (jdRetain: of
    json-to-xml only, jdUseLast: of the others only) }
  TJsonDuplicates = (jdReject, jdUseFirst, jdUseLast, jdRetain);

  { the option number-format of XPath 4.0 }
  TJsonNumbers = (jnDouble, jnDecimal, jnAdaptive);

  TJsonOptions = record
    Liberal: Boolean;
    Escape: Boolean;
    Duplicates: TJsonDuplicates;
    HasFallback: Boolean;
    Fallback: TLandrixXmlXPathItem;
    Numbers: TJsonNumbers;
    { the value of null }
    Null: TLandrixXmlXPathSequence;
  end;

const
  HexUpper: array[0..15] of AnsiChar = '0123456789ABCDEF';
  { the most bytes of serialized output (1 GB, the limit of the
    serializer of LandrixXmlXPathSerialize) }
  MaxBufOutput = MaxInt div 2;

procedure TextTooLarge;
begin
  raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'a text of 2 GB or more', 0, 0);
end;

{ the length of S, which must stay below MaxInt bytes (a limit error
  otherwise), so that byte indexes plus one do not overflow }
function TextLen(const S: TLandrixXmlUtf8): Integer;
var
  L: Int64;
begin
  L := Length(S);
  if L >= MaxInt then
    TextTooLarge;
  Result := Integer(L);
end;

{ an empty buffer of at most Limit bytes: MaxInt for decoded and parsed
  text, MaxBufOutput for serialized output }
procedure BufInit(out B: TTextBuffer; Limit: Integer);
begin
  B.Data := '';
  B.Len := 0;
  B.Limit := Limit;
end;

{ room for N more bytes (twice the size, at most B.Limit), checked before
  any allocation: a limit error, not a request the memory manager may
  fail }
procedure BufReserve(var B: TTextBuffer; N: Integer);
var
  Need, Size: Int64;
begin
  Need := Int64(B.Len) + N;
  { a text (Limit MaxInt) stays below MaxInt bytes, as TextLen wants:
    checked before the room there is, which may be MaxInt bytes }
  if (Need > B.Limit) or (Need >= MaxInt) then
  begin
    if B.Limit = MaxInt then
      TextTooLarge;
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'an output of 1 GB or more', 0, 0);
  end;
  if Need <= Length(B.Data) then
    Exit;
  Size := Int64(2) * Length(B.Data) + 64;
  if Size < Need then
    Size := Need;
  if Size > B.Limit then
    Size := B.Limit;
  SetLength(B.Data, Integer(Size));
end;

procedure BufAdd(var B: TTextBuffer; P: PAnsiChar; N: Integer);
begin
  if N <= 0 then
    Exit;
  BufReserve(B, N);
  Move(P^, PAnsiChar(B.Data)[B.Len], N);
  Inc(B.Len, N);
end;

procedure BufCodePoint(var B: TTextBuffer; C: Cardinal);
var
  Bytes: array[0..3] of AnsiChar;
begin
  BufAdd(B, @Bytes[0], LandrixXmlEncodeUtf8(C, @Bytes[0]));
end;

{ \uXXXX with upper case digits }
procedure BufEscapeU(var B: TTextBuffer; C: Cardinal);
var
  E: array[0..5] of AnsiChar;
begin
  E[0] := '\';
  E[1] := 'u';
  E[2] := HexUpper[(C shr 12) and 15];
  E[3] := HexUpper[(C shr 8) and 15];
  E[4] := HexUpper[(C shr 4) and 15];
  E[5] := HexUpper[C and 15];
  BufAdd(B, @E[0], 6);
end;

procedure BufChar(var B: TTextBuffer; C: AnsiChar);
begin
  BufAdd(B, @C, 1);
end;

function BufText(const B: TTextBuffer): TLandrixXmlUtf8;
begin
  Result := Copy(B.Data, 1, B.Len);
end;

{ --- text resources ------------------------------------------------------- }

{ True if S is one of the names in Names (separated by "|") }
function NameIn(const S, Names: string): Boolean;
begin
  Result := Pos('|' + S + '|', '|' + Names + '|') > 0;
end;

{ The encodings by their names and aliases (those Saxon takes, see
  tests/data/xpath/json/c.txt), case ignored, not trimmed; teUnknown for
  any other name. }
function TextEncodingByName(const Name: TLandrixXmlUtf8): TTextEncoding;
var
  S: string;
  I: Integer;
begin
  { ASCII only (no conversion may map another character to one of the
    names), case folded on ASCII }
  S := '';
  SetLength(S, Length(Name));
  for I := 1 to Length(Name) do
    if Ord(Name[I]) >= $80 then
    begin
      Result := teUnknown;
      Exit;
    end
    else if (Name[I] >= 'A') and (Name[I] <= 'Z') then
      S[I] := Chr(Ord(Name[I]) + 32)
    else
      S[I] := Chr(Ord(Name[I]));
  if (S = '') or (Pos('|', S) > 0) then
    Result := teUnknown
  else if NameIn(S, 'utf-8|utf8|unicode-1-1-utf-8') then
    Result := teUtf8
  else if NameIn(S, 'utf-16|utf16|utf_16|unicode|unicodebig') then
    Result := teUtf16
  else if NameIn(S, 'utf-16le|utf_16le|x-utf-16le|unicodelittleunmarked') then
    Result := teUtf16LE
  else if NameIn(S, 'utf-16be|utf_16be|x-utf-16be|unicodebigunmarked|iso-10646-ucs-2') then
    Result := teUtf16BE
  else if NameIn(S, 'iso-8859-1|iso8859-1|iso_8859-1|iso_8859_1|iso8859_1|8859_1|iso_8859-1:1987|' +
    'iso-ir-100|latin1|l1|ibm819|ibm-819|cp819|819|csisolatin1') then
    Result := teLatin1
  else if NameIn(S, 'windows-1252|cp1252|cp5348|ibm-1252|ibm1252') then
    Result := teCp1252
  else if NameIn(S, 'iso-8859-15|iso8859-15|iso_8859-15|iso8859_15|iso8859_15_fdis|8859_15|latin9|latin-9|' +
    'l9|latin0|csisolatin0|csisolatin9|csiso885915|ibm923|ibm-923|cp923|923') then
    Result := teLatin9
  else if NameIn(S, 'us-ascii|ascii|iso646-us|iso-ir-6|ansi_x3.4-1968|ansi_x3.4-1986|iso_646.irv:1991|' +
    'iso_646.irv:1983|us|ibm367|cp367|csascii|646|ascii7') then
    Result := teAscii
  else if NameIn(S, 'utf-32|utf32|utf_32') then
    Result := teUtf32
  else if NameIn(S, 'utf-32le|utf_32le|x-utf-32le') then
    Result := teUtf32LE
  else if NameIn(S, 'utf-32be|utf_32be|x-utf-32be') then
    Result := teUtf32BE
  else
    Result := teUnknown;
end;

{ Bytes decoded (see the interface). The UTF-8 of XML characters only is
  taken as it is; otherwise the text is built once, byte by byte.
  Fallback (an option of XPath 4.0): what is not in the encoding or no
  XML character is U+FFFD instead of an error. }
function DecodeText(const Bytes, Encoding: TLandrixXmlUtf8; Given, Json, Fallback: Boolean;
  out Text: TLandrixXmlUtf8; CheckOnly: Boolean): string;
var
  Enc: TTextEncoding;
  P: PAnsiChar;
  I, J, Len, N: Integer;
  C, W: Cardinal;
  Bad, NonXml: Boolean;
  Counted: Int64;
  B: TTextBuffer;

  function Unit16(K: Integer): Cardinal;
  begin
    if Enc = teUtf16LE then
      Result := Cardinal(Ord(P[K])) or (Cardinal(Ord(P[K + 1])) shl 8)
    else
      Result := (Cardinal(Ord(P[K])) shl 8) or Cardinal(Ord(P[K + 1]));
  end;

  function Unit32(K: Integer): Cardinal;
  begin
    if Enc = teUtf32LE then
      Result := Cardinal(Ord(P[K])) or (Cardinal(Ord(P[K + 1])) shl 8) or (Cardinal(Ord(P[K + 2])) shl 16) or
        (Cardinal(Ord(P[K + 3])) shl 24)
    else
      Result := (Cardinal(Ord(P[K])) shl 24) or (Cardinal(Ord(P[K + 1])) shl 16) or
        (Cardinal(Ord(P[K + 2])) shl 8) or Cardinal(Ord(P[K + 3]));
  end;

  procedure Emit(Code: Cardinal); forward;

  { bytes that are not in the encoding: U+FFFD with Fallback, else Bad stays }
  procedure Mend;
  begin
    if Bad and Fallback then
    begin
      Bad := False;
      Emit($FFFD);
    end;
  end;

  { a decoded code point into the text; one that is no XML character is
    noted (Json: it goes in as well, for the JSON parser to reject or
    to handle as it handles its escape) }
  procedure Emit(Code: Cardinal);
  begin
    if not LandrixXmlIsXmlChar(Code) then
      if Fallback then
        Code := $FFFD
      else
        NonXml := True;
    { after a character that is no XML character the text is not used
      (unless Json); the input is still checked }
    if Json or not NonXml then
    begin
      if CheckOnly then
      begin
        { the length of the text, under the bound of BufReserve }
        if Code < $80 then
          Inc(Counted)
        else if Code < $800 then
          Inc(Counted, 2)
        else if Code < $10000 then
          Inc(Counted, 3)
        else
          Inc(Counted, 4);
        if Counted >= MaxInt then
          TextTooLarge;
      end
      else
        BufCodePoint(B, Code);
    end;
  end;

begin
  Text := '';
  Result := '';
  BufInit(B, MaxInt);
  Counted := 0;
  Len := TextLen(Bytes);
  P := PAnsiChar(Bytes);
  I := 0;
  if Given then
  begin
    Enc := TextEncodingByName(Encoding);
    if Enc = teUnknown then
    begin
      Result := 'FOUT1190';
      Exit;
    end;
    { UTF-16 and UTF-32 without an order: a byte order mark gives it,
      else big endian }
    if Enc = teUtf16 then
    begin
      Enc := teUtf16BE;
      if (Len >= 2) and (P[0] = #$FF) and (P[1] = #$FE) then
      begin
        Enc := teUtf16LE;
        I := 2;
      end
      else if (Len >= 2) and (P[0] = #$FE) and (P[1] = #$FF) then
        I := 2;
    end
    else if Enc = teUtf32 then
    begin
      Enc := teUtf32BE;
      if (Len >= 4) and (P[0] = #$FF) and (P[1] = #$FE) and (P[2] = #0) and (P[3] = #0) then
      begin
        Enc := teUtf32LE;
        I := 4;
      end
      else if (Len >= 4) and (P[0] = #0) and (P[1] = #0) and (P[2] = #$FE) and (P[3] = #$FF) then
        I := 4;
    end;
  end
  else
  begin
    { a byte order mark (json-doc: of UTF-32 too), else UTF-8; json-doc
      tells UTF-32 and then UTF-16 without one by the zero bytes of the
      first characters (RFC 4627 section 3: 00 00 00 xx, xx 00 00 00, then
      00 xx and xx 00). Saxon difference: json-doc-encoding.
      unparsed-text does not guess from zero bytes: they are no XML
      characters in UTF-8. Saxon difference: unparsed-text-zero-bytes }
    Enc := teUtf8;
    if Json and (Len >= 4) and (P[0] = #0) and (P[1] = #0) and (P[2] = #$FE) and (P[3] = #$FF) then
    begin
      Enc := teUtf32BE;
      I := 4;
    end
    else if Json and (Len >= 4) and (P[0] = #$FF) and (P[1] = #$FE) and (P[2] = #0) and (P[3] = #0) then
    begin
      Enc := teUtf32LE;
      I := 4;
    end
    else if (Len >= 3) and (P[0] = #$EF) and (P[1] = #$BB) and (P[2] = #$BF) then
      I := 3
    else if (Len >= 2) and (P[0] = #$FF) and (P[1] = #$FE) then
    begin
      Enc := teUtf16LE;
      I := 2;
    end
    else if (Len >= 2) and (P[0] = #$FE) and (P[1] = #$FF) then
    begin
      Enc := teUtf16BE;
      I := 2;
    end
    else if Json and (Len >= 4) and (P[0] = #0) and (P[1] = #0) and (P[2] = #0) and (P[3] <> #0) then
      Enc := teUtf32BE
    else if Json and (Len >= 4) and (P[0] <> #0) and (P[1] = #0) and (P[2] = #0) and (P[3] = #0) then
      Enc := teUtf32LE
    else if Json and (Len >= 2) and (P[0] = #0) and (P[1] <> #0) then
      Enc := teUtf16BE
    else if Json and (Len >= 2) and (P[0] <> #0) and (P[1] = #0) then
      Enc := teUtf16LE;
  end;
  Bad := False;
  NonXml := False;
  case Enc of
    teUtf8:
      begin
        { checked first: valid UTF-8 of XML characters is the text }
        J := I;
        while J < Len do
        begin
          N := LandrixXmlDecodeUtf8(P + J, Len - J, C);
          if N = 0 then
          begin
            Bad := True;
            Break;
          end;
          if not LandrixXmlIsXmlChar(C) then
            NonXml := True;
          Inc(J, N);
        end;
        if Fallback and (Bad or NonXml) then
        begin
          Bad := False;
          NonXml := False;
          J := I;
          while J < Len do
          begin
            N := LandrixXmlDecodeUtf8(P + J, Len - J, C);
            if N = 0 then
            begin
              N := 1;
              C := $FFFD;
            end;
            Emit(C);
            Inc(J, N);
          end;
          Text := BufText(B);
        end
        { Json: characters that are no XML characters stay as they are }
        else if not Bad and (Json or not NonXml) and not CheckOnly then
          Text := Copy(Bytes, I + 1, MaxInt);
      end;
    teUtf16LE, teUtf16BE:
      begin
        while not Bad and (Len - I >= 2) do
        begin
          W := Unit16(I);
          Inc(I, 2);
          if (W >= $D800) and (W <= $DBFF) then
          begin
            if Len - I < 2 then
              Bad := True
            else
            begin
              C := Unit16(I);
              if (C < $DC00) or (C > $DFFF) then
                { the unit after it is a character of its own }
                Bad := True
              else
              begin
                Inc(I, 2);
                W := $10000 + ((W - $D800) shl 10) + (C - $DC00);
              end;
            end;
          end
          else if (W >= $DC00) and (W <= $DFFF) then
            Bad := True;
          if not Bad then
            Emit(W);
          if Bad then
            Mend;
        end;
        if I < Len then
          Bad := True;
        if Bad then
          Mend;
        Text := BufText(B);
      end;
    teUtf32LE, teUtf32BE:
      begin
        while not Bad and (Len - I >= 4) do
        begin
          W := Unit32(I);
          Inc(I, 4);
          if (W > $10FFFF) or ((W >= $D800) and (W <= $DFFF)) then
            Bad := True
          else
            Emit(W);
          if Bad then
            Mend;
        end;
        if I < Len then
          Bad := True;
        if Bad then
          Mend;
        Text := BufText(B);
      end;
    teCp1252, teLatin9, teAscii:
      begin
        { a byte the encoding does not define is an error (as Saxon) }
        while not Bad and (I < Len) do
        begin
          W := Ord(P[I]);
          if W >= $80 then
            if Enc = teAscii then
              Bad := True
            else if Enc = teLatin9 then
              W := LandrixXmlSingleByteCodePoint(xenIso885915, Byte(W))
            else
            begin
              { the undefined bytes map to themselves }
              C := LandrixXmlSingleByteCodePoint(xenWindows1252, Byte(W));
              Bad := (C = W) and (W < $A0);
              W := C;
            end;
          if not Bad then
            Emit(W);
          if Bad then
            Mend;
          Inc(I);
        end;
        Text := BufText(B);
      end;
  else
    { ISO-8859-1: each byte is its code point }
    while I < Len do
    begin
      Emit(Cardinal(Ord(P[I])));
      Inc(I);
    end;
    Text := BufText(B);
  end;
  B.Data := '';
  { bytes that are not in the encoding: FOUT1190 for an encoding given
    (as Saxon), FOUT1200 for one found (F&O 3.1 section 14.6.1); then
    characters that are not XML characters (FOUT1190; json-doc leaves
    them to the JSON parser) }
  if Bad then
  begin
    Text := '';
    if Given then
      Result := 'FOUT1190'
    else
      Result := 'FOUT1200';
    Exit;
  end;
  if NonXml and not Json then
  begin
    Text := '';
    Result := 'FOUT1190';
    Exit;
  end;
  { an encoding given: a leading U+FEFF is dropped (Saxon) }
  if Given and (Length(Text) >= 3) and (Text[1] = #$EF) and (Text[2] = #$BB) and (Text[3] = #$BF) then
    Delete(Text, 1, 3);
end;

function LandrixXmlXPathDecodeText(const Bytes, Encoding: TLandrixXmlUtf8; Given, Json: Boolean;
  out Text: TLandrixXmlUtf8; CheckOnly: Boolean): string;
begin
  Result := DecodeText(Bytes, Encoding, Given, Json, False, Text, CheckOnly);
end;

function UriResolvable(const S: TLandrixXmlUtf8): Boolean; forward;
function HrefAgainst(const Href, Base: TLandrixXmlUtf8): TLandrixXmlUtf8; forward;
function CanonicalNumber(const D: TLandrixXmlDouble): TLandrixXmlUtf8; forward;
procedure SortEntries40(const Names: TLandrixXmlUtf8Array; var Keys: TLandrixXmlXPathItems;
  var Values: TArrayMembers); forward;

function LandrixXmlXPathTextUriOk(const Href: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(Href) do
    if (Href[I] <= ' ') or (Href[I] = '#') then
      Exit;
  Result := AnyUriValid(Href) and UriResolvable(Href);
end;

{ the salted hash of a URI }
function TextUriHash(const Uri: TLandrixXmlUtf8): Cardinal;
begin
  Result := LandrixXmlHashSalt;
  if Uri <> '' then
    Result := LandrixXmlHashBytes(PAnsiChar(Uri), Length(Uri), Result);
  Result := LandrixXmlHashFinish(Result);
end;

{ the entry of the catalog with this URI, -1 for none }
function TLandrixXmlXPathEvaluator.TextResource(const Uri: TLandrixXmlUtf8): Integer;
var
  Mask, Slot: Integer;
begin
  Result := -1;
  if FTextCount = 0 then
    Exit;
  Mask := Integer(Length(FTextSlots) - 1);
  Slot := Integer(TextUriHash(Uri) and Cardinal(Mask));
  while FTextSlots[Slot] <> 0 do
  begin
    if FTextUris[FTextSlots[Slot] - 1] = Uri then
    begin
      Result := FTextSlots[Slot] - 1;
      Exit;
    end;
    Slot := (Slot + 1) and Mask;
  end;
end;

procedure TLandrixXmlXPathEvaluator.AddTextResource(const Uri, Bytes: TLandrixXmlUtf8;
  const Encoding: TLandrixXmlUtf8 = '');
var
  I, K, Size, Mask, Slot: Integer;
begin
  I := TextResource(Uri);
  if I < 0 then
  begin
    if FTextCount = Length(FTextUris) then
    begin
      if FTextCount >= MaxInt div 4 then
        raise ELandrixXmlError.CreateCode(xecLimit, 'AddTextResource: too many resources');
      SetLength(FTextUris, 2 * FTextCount + 4);
      SetLength(FTextBytes, Length(FTextUris));
      SetLength(FTextEncodings, Length(FTextUris));
    end;
    I := FTextCount;
    FTextUris[I] := Uri;
    Inc(FTextCount);
    { the slots: at most half full, made again when they grow }
    if 2 * FTextCount > Length(FTextSlots) then
    begin
      Size := 16;
      while Size < 4 * FTextCount do
        Size := Size * 2;
      FTextSlots := nil;
      SetLength(FTextSlots, Size);
      Mask := Size - 1;
      for K := 0 to FTextCount - 1 do
      begin
        Slot := Integer(TextUriHash(FTextUris[K]) and Cardinal(Mask));
        while FTextSlots[Slot] <> 0 do
          Slot := (Slot + 1) and Mask;
        FTextSlots[Slot] := K + 1;
      end;
    end
    else
    begin
      Mask := Integer(Length(FTextSlots) - 1);
      Slot := Integer(TextUriHash(Uri) and Cardinal(Mask));
      while FTextSlots[Slot] <> 0 do
        Slot := (Slot + 1) and Mask;
      FTextSlots[Slot] := FTextCount;
    end;
  end;
  { the last resource given for a URI }
  FTextBytes[I] := Bytes;
  FTextEncodings[I] := Encoding;
  { the available text resources are part of the dynamic context (XPath
    3.1 section 2.1.2): kept values and evaluated variables may have read
    the resource, and a function item that took the context (json-doc#1,
    unparsed-text#1) now fails with FOER0000, as after AddDocument }
  ResetDynamicContext;
end;

function TLandrixXmlXPathEvaluator.Sandboxed: Boolean;
var
  S: TLandrixXmlUtf8;
begin
  Result := (FExpr <> nil) and (FExpr.Profile = xppXPath40) and FExpr.LookupNamespace(LandrixXmlXPathSandbox, S);
end;

{ The bytes of the resource Source, relative to the static base URI, and
  its own encoding if it is known; False if there is none }
function TLandrixXmlXPathEvaluator.ResourceBytes(const Source: TLandrixXmlUtf8;
  out Bytes, Encoding: TLandrixXmlUtf8): Boolean;
var
  Href: TLandrixXmlUtf8;
  I: Integer;
begin
  Result := False;
  Bytes := '';
  Encoding := '';
  if Sandboxed then
    Exit;
  if Assigned(FOnHostText) then
  begin
    if LandrixXmlXPathTextUriOk(Source) then
      Result := FOnHostText(Source, FExpr.BaseUri, Bytes);
    Exit;
  end;
  Href := HrefAgainst(Source, FExpr.BaseUri);
  if not LandrixXmlXPathTextUriOk(Href) then
    Exit;
  I := TextResource(Href);
  if I < 0 then
    Exit;
  Bytes := FTextBytes[I];
  Encoding := FTextEncodings[I];
  Result := True;
end;

{ The text of the resource Source (unparsed-text, json-doc): '' or the
  error code (FOUT1170 for an invalid URI or one the catalog does not
  have, else that of LandrixXmlXPathDecodeText). The encoding: the
  resource's own, else Encoding if HasEncoding, else found. CheckOnly:
  the text is not made (unparsed-text-available). Fallback: see DecodeText. }
function TLandrixXmlXPathEvaluator.ReadText(const Source, Encoding: TLandrixXmlUtf8; HasEncoding, Json,
  CheckOnly: Boolean; out Text: TLandrixXmlUtf8; Fallback: Boolean): string;
var
  Bytes, Own: TLandrixXmlUtf8;
begin
  Text := '';
  if not ResourceBytes(Source, Bytes, Own) then
    Result := 'FOUT1170'
  else if HasEncoding and (TextEncodingByName(Encoding) = teUnknown) then
    { the encoding argument is checked also when the resource has one }
    Result := 'FOUT1190'
  else if Own <> '' then
    Result := DecodeText(Bytes, Own, True, Json, Fallback, Text, CheckOnly)
  else
    Result := DecodeText(Bytes, Encoding, HasEncoding, Json, Fallback, Text, CheckOnly);
end;

procedure FailText(const Code, Name: string; const Href: TLandrixXmlUtf8);
begin
  if Code = 'FOUT1170' then
    Fail(Code, Name + ': the text resource ''' + LandrixXmlEscapeForMessage(Href, 60) + ''' is not available')
  else if Code = 'FOUT1200' then
    Fail(Code, Name + ': the text resource ''' + LandrixXmlEscapeForMessage(Href, 60) +
      ''' is not text in the encoding found')
  else
    Fail(Code, Name + ': the text resource ''' + LandrixXmlEscapeForMessage(Href, 60) +
      ''' is not text of XML characters in its encoding');
end;

{ the lines of Text (separated by CR LF, CR or LF; a separator at the
  end ends the last line) }
function TextLines(const Text: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
var
  I, Start, Len: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  Len := TextLen(Text);
  I := 1;
  Start := 1;
  while I <= Len do
    if (Text[I] = #13) or (Text[I] = #10) then
    begin
      LandrixXmlXPathAppend(Result, StringItem(xikString, Copy(Text, Start, I - Start)));
      if (Text[I] = #13) and (I < Len) and (Text[I + 1] = #10) then
        Inc(I);
      Inc(I);
      Start := I;
    end
    else
      Inc(I);
  if Start <= Len then
    LandrixXmlXPathAppend(Result, StringItem(xikString, Copy(Text, Start, Len - Start + 1)));
end;

{ unparsed-text#1/#2, unparsed-text-lines#1/#2, unparsed-text-available#1/#2
  and json-doc#1/#2 (F&O 3.1 sections 14.6 and 17.5.2), the arguments
  converted to their declared types: the resources of AddTextResource by
  the URI, a relative one resolved against the static base URI if there
  is one (else as written); nothing else is read. json-doc reads
  the resource before its options. }
function TLandrixXmlXPathEvaluator.CallTextFunction(Id: TLandrixXmlXPathFunctionId;
  const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Name, Code: string;
  Text, Encoding: TLandrixXmlUtf8;
begin
  Result := LandrixXmlXPathEmpty;
  Name := LandrixXmlXPathFunctionName(Id) + '()';
  if Args[0].Count = 0 then
  begin
    if Id = xfnUnparsedTextAvailable then
      Result := BooleanSeq(False);
    Exit;
  end;
  if Id = xfnJsonDoc then
  begin
    Code := ReadText(Args[0].Items[0].Text, '', False, True, False, Text);
    if Code <> '' then
      FailText(Code, Name, HrefAgainst(Args[0].Items[0].Text, FExpr.BaseUri));
    if High(Args) >= 1 then
      Result := ParseJson(Text, Args[1], Name, False)
    else
      Result := ParseJson(Text, LandrixXmlXPathEmpty, Name, False);
    Exit;
  end;
  Encoding := '';
  if High(Args) >= 1 then
    Encoding := Args[1].Items[0].Text;
  Code := ReadText(Args[0].Items[0].Text, Encoding, High(Args) >= 1, False, Id = xfnUnparsedTextAvailable, Text);
  if Id = xfnUnparsedTextAvailable then
    Result := BooleanSeq(Code = '')
  else if Code <> '' then
    FailText(Code, Name, HrefAgainst(Args[0].Items[0].Text, FExpr.BaseUri))
  else if Id = xfnUnparsedTextLines then
    Result := TextLines(Text)
  else
    Result := LandrixXmlXPathStringItem(Text);
end;

{ --- JSON ------------------------------------------------------------------- }

{ xs:boolean, exactly one: the type of the options liberal and escape }
function OptionBooleanType: TLandrixXmlXPathSequenceType;
begin
  Result := OptionStringType;
  Result.AtomicType := xikBoolean;
end;

{ The JSON text Text as XDM values (F&O 3.1 section 17.5.1; Name for
  messages): objects as maps (keys xs:string), arrays as arrays, strings
  xs:string, numbers xs:double (cast from the token), true and false
  xs:boolean, null the empty sequence. One byte order mark at the start
  is ignored; white space is space, tab, LF and CR. A syntax error is
  FOJS0001 with the character position. Containers are built by builders
  on an explicit stack, so nesting costs no recursion.
  Strings: a character that is no XML character (from \uXXXX, also an
  unpaired surrogate) becomes the result of the fallback function, called
  with its escape \uXXXX (upper case digits), or U+FFFD; so does one
  that comes as it is (json-doc: U+FFFE and U+FFFF; the control
  characters U+0000 to U+001F are errors, also after a backslash); with escape
  true() the special characters (U+0000 to U+001F, U+007F to U+009F, the
  backslash and the characters that are no XML characters) are written
  as escapes (\b \f \n \r \t \\, else \uXXXX). Duplicate keys are
  compared as the strings come out; with use-first the value of a later
  duplicate is read for its syntax only (the fallback function is not
  called for it).
  liberal true() accepts what Saxon accepts beyond RFC 7159: a comma
  before the closing bracket or brace, numbers with a sign "+", leading
  zeros and an empty integer or fraction part ("01", "+1", ".5", "1.",
  not "."), an escape of any other character as the character itself,
  and unquoted keys (a letter, "_" or a non-ASCII character of an XML
  name below U+10000, then also digits, "-" and "."; not true, false and
  null).
  ToXml (fn:json-to-xml, F&O 3.1 section 17.5.3): the same text as a new
  document in the XML representation of JSON (section 17.4.2; elements
  map, array, string, number, boolean and null in the namespace
  http://www.w3.org/2005/xpath-functions, declared as the default
  namespace of the outermost one; numbers as written in the text;
  attributes escaped-key, key and escaped in this order, escaped-key and
  escaped "true" where escape true() leaves a backslash in the key or
  the string; the base URI of the document is the static base URI of
  the expression). The
  elements are built while the text is read; a duplicate key is found
  when the key is read: reject raises FOJS0003, use-first skips the
  entry, retain (the default) keeps it.
  XPath 4.0 (F&O 4.0 sections 17.4.5 and 17.4.7): the fallback function may
  return any atomic value, the options number-format and null, and an
  option of another name is XPTY0004. }
function TLandrixXmlXPathEvaluator.ParseJson(const Text: TLandrixXmlUtf8; const Options: TLandrixXmlXPathSequence;
  const Name: string; ToXml: Boolean): TLandrixXmlXPathSequence;
var
  O: TJsonOptions;
  S: PAnsiChar;
  Len, P, Depth, I: Integer;
  Kinds: array of Byte;
  Builders: array of TObject;
  Keys: TLandrixXmlXPathItems;
  Buf: TTextBuffer;
  Value: TLandrixXmlXPathSequence;
  Have, Done: Boolean;
  C: AnsiChar;
  { ToXml: the document built; Skip > 0 while the value of a duplicate
    key is skipped (use-first): the depth of its map; such a value is
    read for its syntax only (no element, no fallback call) }
  Tree: TLandrixXmlXPathTree;
  Skip: Integer;

  procedure SyntaxError(const What: string);
  var
    K, Chars: Integer;
  begin
    { the position in characters (P is a byte index from 0) }
    Chars := 1;
    for K := 0 to P - 1 do
      if (Ord(S[K]) and $C0) <> $80 then
        Inc(Chars);
    Fail('FOJS0001', Name + ': ' + What + ' at character ' + IntToStr(Chars) + ' of the JSON text');
  end;

  procedure SkipSpace;
  begin
    while (P < Len) and ((S[P] = ' ') or (S[P] = #9) or (S[P] = #10) or (S[P] = #13)) do
      Inc(P);
  end;

  function IsDigit(K: Integer): Boolean;
  begin
    Result := (K < Len) and (S[K] >= '0') and (S[K] <= '9');
  end;

  function HexAt(K: Integer; out Code: Cardinal): Boolean;
  var
    J: Integer;
    D: AnsiChar;
  begin
    Result := False;
    Code := 0;
    if Len - K < 4 then
      Exit;
    for J := K to K + 3 do
    begin
      D := S[J];
      if (D >= '0') and (D <= '9') then
        Code := Code * 16 + Cardinal(Ord(D) - Ord('0'))
      else if (D >= 'a') and (D <= 'f') then
        Code := Code * 16 + Cardinal(Ord(D) - Ord('a') + 10)
      else if (D >= 'A') and (D <= 'F') then
        Code := Code * 16 + Cardinal(Ord(D) - Ord('A') + 10)
      else
        Exit;
    end;
    Result := True;
  end;

  { a character of a string, given by an escape (or, in escape mode, a
    raw special character) }
  procedure EmitCode(Code: Cardinal);
  var
    Args: array of TLandrixXmlXPathSequence;
    R: TLandrixXmlXPathSequence;
    E: TTextBuffer;
  begin
    { escape: the special characters only, none above U+FFFF (Saxon
      difference: json-escape-supplementary) }
    if O.Escape then
    begin
      if (Code > $1F) and ((Code < $7F) or (Code > $9F)) and (Code <> $5C) and LandrixXmlIsXmlChar(Code) then
        BufCodePoint(Buf, Code)
      else
        case Code of
          8: BufAdd(Buf, '\b', 2);
          $C: BufAdd(Buf, '\f', 2);
          $A: BufAdd(Buf, '\n', 2);
          $D: BufAdd(Buf, '\r', 2);
          9: BufAdd(Buf, '\t', 2);
          $5C: BufAdd(Buf, '\\', 2);
        else
          BufEscapeU(Buf, Code);
        end;
    end
    else if LandrixXmlIsXmlChar(Code) then
      BufCodePoint(Buf, Code)
    else if O.HasFallback and (Skip = 0) then
    begin
      BufInit(E, MaxInt);
      BufEscapeU(E, Code);
      Args := nil;
      SetLength(Args, 1);
      Args[0] := LandrixXmlXPathStringItem(BufText(E));
      R := CallFunctionItem(O.Fallback, Args);
      { the coerced function returns one xs:string, in XPath 4.0 one
        atomic value }
      if Xp40 then
        R.Items[0].Text := StringOf(R.Items[0]);
      BufAdd(Buf, PAnsiChar(R.Items[0].Text), TextLen(R.Items[0].Text));
    end
    else
      BufCodePoint(Buf, $FFFD);
  end;

  { the string at P (a quote), its content as the options say }
  function ReadString: TLandrixXmlUtf8;
  var
    Start, N: Integer;
    Code, Low: Cardinal;
  begin
    Buf.Len := 0;
    Inc(P);
    Start := P;
    while True do
    begin
      if P >= Len then
        SyntaxError('a string without its closing quote');
      C := S[P];
      if C = '"' then
        Break;
      if C < ' ' then
        SyntaxError('a control character in a string');
      if C = '\' then
      begin
        BufAdd(Buf, S + Start, P - Start);
        Inc(P);
        if P >= Len then
          SyntaxError('a string without its closing quote');
        C := S[P];
        Inc(P);
        case C of
          '"': EmitCode($22);
          '\': EmitCode($5C);
          '/': EmitCode($2F);
          'b': EmitCode(8);
          'f': EmitCode($C);
          'n': EmitCode($A);
          'r': EmitCode($D);
          't': EmitCode(9);
          'u':
            begin
              if not HexAt(P, Code) then
              begin
                Dec(P);
                SyntaxError('an escape \u without four hexadecimal digits');
              end;
              Inc(P, 4);
              { a pair of surrogates is one character }
              if (Code >= $D800) and (Code <= $DBFF) and (Len - P >= 6) and (S[P] = '\') and (S[P + 1] = 'u') and
                HexAt(P + 2, Low) and (Low >= $DC00) and (Low <= $DFFF) then
              begin
                Code := $10000 + ((Code - $D800) shl 10) + (Low - $DC00);
                Inc(P, 6);
              end;
              EmitCode(Code);
            end;
        else
          { liberal: any other character as itself }
          Dec(P);
          N := 0;
          if O.Liberal and (C >= ' ') then
            N := LandrixXmlDecodeUtf8(S + P, Len - P, Code);
          if N = 0 then
          begin
            Dec(P);
            SyntaxError('an invalid escape');
          end;
          Inc(P, N);
          EmitCode(Code);
        end;
        Start := P;
      end
      { U+FFFE and U+FFFF as they are (json-doc): as their escapes }
      else if (C = #$EF) and (Len - P >= 3) and (S[P + 1] = #$BF) and ((S[P + 2] = #$BE) or (S[P + 2] = #$BF)) then
      begin
        BufAdd(Buf, S + Start, P - Start);
        EmitCode($FFC0 + Cardinal(Ord(S[P + 2]) and $3F));
        Inc(P, 3);
        Start := P;
      end
      { escape mode: the special characters that come as they are }
      else if O.Escape and ((C = #$7F) or ((C = #$C2) and (Len - P >= 2) and (Ord(S[P + 1]) >= $80) and
        (Ord(S[P + 1]) <= $9F))) then
      begin
        BufAdd(Buf, S + Start, P - Start);
        if C = #$7F then
        begin
          BufEscapeU(Buf, $7F);
          Inc(P);
        end
        else
        begin
          BufEscapeU(Buf, Cardinal(Ord(S[P + 1])));
          Inc(P, 2);
        end;
        Start := P;
      end
      else
        Inc(P);
    end;
    BufAdd(Buf, S + Start, P - Start);
    Inc(P);
    Result := BufText(Buf);
  end;

  { an unquoted key (liberal): ASCII letters, "_", then also digits, "-"
    and "."; any character of an XML name below U+10000 (none of them a
    special character of escape true()) }
  function ReadWord: TLandrixXmlUtf8;
  var
    Start, N: Integer;
    Code: Cardinal;
  begin
    Start := P;
    while P < Len do
      if ((S[P] >= 'a') and (S[P] <= 'z')) or ((S[P] >= 'A') and (S[P] <= 'Z')) or (S[P] = '_') or
        ((P > Start) and (((S[P] >= '0') and (S[P] <= '9')) or (S[P] = '-') or (S[P] = '.'))) then
        Inc(P)
      else if Ord(S[P]) >= $80 then
      begin
        N := LandrixXmlDecodeUtf8(S + P, Len - P, Code);
        if (N = 0) or (Code >= $10000) or not LandrixXmlIsNameChar(Code) then
          Break;
        Inc(P, N);
      end
      else
        Break;
    Result := Copy(Text, Start + 1, P - Start);
    if (Result = '') or (Result = 'true') or (Result = 'false') or (Result = 'null') then
    begin
      P := Start;
      SyntaxError('a key expected');
    end;
  end;

  procedure DuplicateKey;
  begin
    Fail('FOJS0003', Name + ': the key "' + LandrixXmlEscapeForMessage(Keys[Depth - 1].Text, 60) +
      '" occurs twice in an object');
  end;

  { the key of the next entry of the innermost object, and its colon; a
    duplicate is rejected before its value is read (as Saxon) }
  procedure ReadKey;
  var
    K: TLandrixXmlUtf8;
    Old: TLandrixXmlXPathSequence;
  begin
    SkipSpace;
    if (P < Len) and (S[P] = '"') then
      K := ReadString
    else if O.Liberal then
      K := ReadWord
    else
    begin
      SyntaxError('a key expected');
      K := '';
    end;
    Keys[Depth - 1] := StringItem(xikString, K);
    SkipSpace;
    if (P >= Len) or (S[P] <> ':') then
      SyntaxError('":" expected');
    Inc(P);
    if ToXml then
    begin
      { the keys of the map so far (none kept for retain) }
      if (Builders[Depth - 1] <> nil) and
        not TMapBuilder(Builders[Depth - 1]).Add(Keys[Depth - 1], LandrixXmlXPathEmpty, False) then
        if O.Duplicates = jdReject then
          DuplicateKey
        else if Skip = 0 then
          Skip := Depth;
    end
    else if (O.Duplicates <> jdUseLast) and TMapBuilder(Builders[Depth - 1]).Get(Keys[Depth - 1], Old) then
      if O.Duplicates = jdReject then
        DuplicateKey
      { use-first: the value is read for its syntax only; the object
        keeps its own key (Saxon difference: json-use-first-nested) }
      else if (O.Duplicates = jdUseFirst) and (Skip = 0) then
        Skip := Depth;
  end;

  { ToXml: the start of the element of the next value, with the key it
    has in the innermost map (nothing while a value is skipped) }
  procedure StartElement(const Local: TLandrixXmlUtf8);
  var
    K: TLandrixXmlUtf8;
  begin
    if Skip > 0 then
      Exit;
    Tree.BuildStartElement(LandrixXmlXPathFunctionNamespace, '', Local);
    if Depth = 0 then
      Tree.BuildNamespace('', LandrixXmlXPathFunctionNamespace)
    else if Kinds[Depth - 1] = 2 then
    begin
      K := Keys[Depth - 1].Text;
      if O.Escape and ContainsByte(K, '\') then
        Tree.BuildAttribute('', '', 'escaped-key', 'true');
      Tree.BuildAttribute('', '', 'key', K);
    end;
  end;

  { ToXml: the element of a string, number, boolean or null }
  procedure ScalarElement(const Local, Content: TLandrixXmlUtf8);
  begin
    if Skip > 0 then
      Exit;
    StartElement(Local);
    if O.Escape and (Local = 'string') and ContainsByte(Content, '\') then
      Tree.BuildAttribute('', '', 'escaped', 'true');
    Tree.BuildText(Content);
    Tree.BuildEndElement;
  end;

  procedure Push(Kind: Byte);
  var
    Size: Int64;
  begin
    if Depth = Length(Kinds) then
    begin
      Size := Int64(2) * Depth + 16;
      if Size > MaxInt then
        Size := MaxInt;
      SetLength(Kinds, Integer(Size));
      SetLength(Builders, Integer(Size));
      SetLength(Keys, Integer(Size));
    end;
    Kinds[Depth] := Kind;
    if ToXml then
    begin
      { the keys of a map, for reject and use-first }
      if (Kind = 2) and (O.Duplicates <> jdRetain) then
        Builders[Depth] := TMapBuilder.Create(Self)
      else
        Builders[Depth] := nil;
    end
    else if Kind = 1 then
      Builders[Depth] := TArrayBuilder.Create(Self)
    else
      Builders[Depth] := TMapBuilder.Create(Self);
    Inc(Depth);
  end;

  { the innermost container closed: its value (ToXml: its end tag, the
    value is not used) }
  function Pop: TLandrixXmlXPathSequence;
  var
    Item: TLandrixXmlXPathItem;
  begin
    if ToXml then
    begin
      Builders[Depth - 1].Free;
      Builders[Depth - 1] := nil;
      Keys[Depth - 1].Text := '';
      Dec(Depth);
      if Skip = 0 then
        Tree.BuildEndElement;
      Result := LandrixXmlXPathEmpty;
      Exit;
    end;
    if Kinds[Depth - 1] = 1 then
      Item := TArrayBuilder(Builders[Depth - 1]).Freeze
    else
      Item := TMapBuilder(Builders[Depth - 1]).Freeze;
    Builders[Depth - 1].Free;
    Builders[Depth - 1] := nil;
    Keys[Depth - 1].Text := '';
    Dec(Depth);
    Result := SingleSeq(Item);
  end;

  { Value into the innermost container }
  procedure AddValue;
  begin
    { the value of a skipped entry ends (not added); ToXml: the element
      is there }
    if Skip = Depth then
    begin
      Skip := 0;
      Exit;
    end;
    if ToXml then
      Exit;
    if Kinds[Depth - 1] = 1 then
      TArrayBuilder(Builders[Depth - 1]).Add(Value)
    else if Xp40 and (O.Duplicates = jdUseLast) then
      { the entries before the last one of a key are ignored }
      TMapBuilder(Builders[Depth - 1]).AddLast(Keys[Depth - 1], Value)
    else if not TMapBuilder(Builders[Depth - 1]).Add(Keys[Depth - 1], Value, O.Duplicates = jdUseLast) and
      (O.Duplicates = jdReject) then
      DuplicateKey;
  end;

  function CloseOf(Kind: Byte): AnsiChar;
  begin
    if Kind = 1 then
      Result := ']'
    else
      Result := '}';
  end;

  procedure ExpectClose;
  begin
    if Kinds[Depth - 1] = 1 then
      SyntaxError('"," or "]" expected')
    else
      SyntaxError('"," or "}" expected');
  end;

  procedure Keyword(const Word: TLandrixXmlUtf8);
  var
    K: Integer;
  begin
    for K := 1 to Length(Word) do
      if (Int64(P) + K - 1 >= Len) or (S[P + K - 1] <> Word[K]) then
        SyntaxError('an invalid token');
    Inc(P, Length(Word));
  end;

  { a number for the option number-format decimal or adaptive: without an
    exponent an xs:integer or an xs:decimal, with one an xs:double
    (adaptive) or that as xs:decimal }
  function DecimalNumber(const NumberText: TLandrixXmlUtf8; const D: TLandrixXmlDouble): TLandrixXmlXPathItem;
  begin
    if ContainsByte(NumberText, 'e') or ContainsByte(NumberText, 'E') then
    begin
      Result := DoubleItem(D);
      if O.Numbers = jnDecimal then
        Result := CastTo(Result, xikDecimal, False);
      Exit;
    end;
    Result := CastTo(StringItem(xikString, NumberText), xikDecimal, False);
    if LandrixXmlDecimalCompare(ItemDecimal(Result), LandrixXmlDecimalRound(ItemDecimal(Result), 0, xdrDown)) = 0 then
      Result := IntegerItem(ItemDecimal(Result));
  end;

  procedure ReadNumber;
  var
    Start, IntStart, IntDigits, FracDigits, ExpStart: Integer;
    D: TLandrixXmlDouble;
    NumberText: TLandrixXmlUtf8;
  begin
    Start := P;
    if (S[P] = '-') or (O.Liberal and (S[P] = '+')) then
      Inc(P);
    IntStart := P;
    while IsDigit(P) do
      Inc(P);
    IntDigits := P - IntStart;
    if not O.Liberal and (IntDigits = 0) then
      SyntaxError('an invalid number');
    if not O.Liberal and (IntDigits > 1) and (S[IntStart] = '0') then
    begin
      { at the digit after the leading zero }
      P := IntStart + 1;
      SyntaxError('an invalid number');
    end;
    FracDigits := -1;
    if (P < Len) and (S[P] = '.') then
    begin
      Inc(P);
      FracDigits := 0;
      while IsDigit(P) do
      begin
        Inc(P);
        Inc(FracDigits);
      end;
      if (FracDigits = 0) and not O.Liberal then
        SyntaxError('an invalid number');
    end;
    if (IntDigits = 0) and (FracDigits <= 0) then
      SyntaxError('an invalid number');
    if (P < Len) and ((S[P] = 'e') or (S[P] = 'E')) then
    begin
      Inc(P);
      if (P < Len) and ((S[P] = '+') or (S[P] = '-')) then
        Inc(P);
      ExpStart := P;
      while IsDigit(P) do
        Inc(P);
      if P = ExpStart then
        SyntaxError('an invalid number');
    end;
    { the value as a cast from xs:string gives it (ToXml: the number as
      written) }
    NumberText := Copy(Text, Start + 1, P - Start);
    if not LandrixXmlDoubleTryParse(NumberText, D) then
      SyntaxError('an invalid number');
    if ToXml then
      ScalarElement('number', NumberText)
    else if O.Numbers = jnDouble then
      Value := SingleSeq(DoubleItem(D))
    else
      Value := SingleSeq(DecimalNumber(NumberText, D));
  end;

  { The options of parse-json and json-doc (F&O 3.1 section 17.5.1): a
    value converted to its type by the function conversion rules
    (XPTY0004), duplicates first (FOJS0005 for a value it does not know),
    then liberal, escape and fallback; fallback with escape true() is
    FOJS0005. Other keys are ignored. ToXml (json-to-xml, section
    17.5.3): duplicates retain by default, retain instead of use-last,
    then validate: true() is FOJS0004 (no schema-aware processing; also
    with duplicates retain, as Saxon). }
  procedure ReadJsonOptions;
  var
    M: TMapValue;
    V: TLandrixXmlXPathSequence;
    Value: TLandrixXmlUtf8;
    Fields: TLandrixXmlXPathSequences;
  begin
    O.Numbers := jnDouble;
    O.Null := LandrixXmlXPathEmpty;
    O.Liberal := False;
    O.Escape := False;
    if ToXml then
      O.Duplicates := jdRetain
    else
      O.Duplicates := jdUseFirst;
    O.HasFallback := False;
    InitItem(O.Fallback, xikFunction);
    if Options.Count = 0 then
      Exit;
    CheckContainer(Options.Items[0]);
    if Xp40 and ToXml then
      ReadRecord40(Options.Items[0], ['!liberal', '!duplicates', '!escape', 'fallback', '!validate'], Name,
        Fields)
    else if Xp40 then
    begin
      ReadRecord40(Options.Items[0], ['!liberal', '!duplicates', '!escape', 'fallback', '!number-format', 'null'],
        Name, Fields);
      Value := OptionText40(Fields[4], ['double', 'decimal', 'adaptive'], 'number-format', Name);
      if Value = 'decimal' then
        O.Numbers := jnDecimal
      else if Value = 'adaptive' then
        O.Numbers := jnAdaptive;
      O.Null := Fields[5];
      if O.Null.Count > 1 then
        Fail('XPTY0004', Name + ': the option null has more than one item');
    end;
    M := ItemMap(Options.Items[0]);
    if M.Get(StringItem(xikString, 'duplicates'), V) then
    begin
      V := ConvertTo(V, OptionStringType, Name, False);
      Value := V.Items[0].Text;
      if Value = 'reject' then
        O.Duplicates := jdReject
      else if Value = 'use-first' then
        O.Duplicates := jdUseFirst
      else if (Value = 'use-last') and not ToXml then
        O.Duplicates := jdUseLast
      else if (Value = 'retain') and ToXml then
        O.Duplicates := jdRetain
      else
        Fail('FOJS0005', Name + ': the option duplicates cannot be "' +
          LandrixXmlEscapeForMessage(Value, 60) + '"');
    end;
    if M.Get(StringItem(xikString, 'liberal'), V) then
      O.Liberal := ItemBoolean(ConvertTo(V, OptionBooleanType, Name, False).Items[0]);
    if M.Get(StringItem(xikString, 'escape'), V) then
      O.Escape := ItemBoolean(ConvertTo(V, OptionBooleanType, Name, False).Items[0]);
    if M.Get(StringItem(xikString, 'fallback'), V) and ((V.Count > 0) or not Xp40) then
    begin
      if Xp40 then
        V := ConvertTo(V, ParsedType('function(xs:string) as xs:anyAtomicType'), Name, False)
      else
        V := ConvertTo(V, ParsedType('function(xs:string) as xs:string'), Name, False);
      O.Fallback := V.Items[0];
      O.HasFallback := True;
    end;
    if O.Escape and O.HasFallback then
      Fail('FOJS0005', Name + ': the option fallback cannot be given with escape true()');
    if ToXml and M.Get(StringItem(xikString, 'validate'), V) and
      ItemBoolean(ConvertTo(V, OptionBooleanType, Name, False).Items[0]) then
      Fail('FOJS0004', Name + ': the option validate true() needs schema-aware processing, which this ' +
        'processor does not have');
  end;

begin
  ReadJsonOptions;
  Result := LandrixXmlXPathEmpty;
  S := PAnsiChar(Text);
  Len := TextLen(Text);
  P := 0;
  { a byte order mark at the start is ignored }
  if (Len >= 3) and (S[0] = #$EF) and (S[1] = #$BB) and (S[2] = #$BF) then
    P := 3;
  Depth := 0;
  Kinds := nil;
  Builders := nil;
  Keys := nil;
  BufInit(Buf, MaxInt);
  Done := False;
  Skip := 0;
  Tree := nil;
  try
    try
      if ToXml then
      begin
        Tree := TLandrixXmlXPathTree.Create;
        Tree.BeginBuild(True);
      end;
      repeat
        { a value }
        SkipSpace;
        if P >= Len then
          SyntaxError('a value expected');
        C := S[P];
        Have := True;
        case C of
          '{':
            begin
              if ToXml then
                StartElement('map');
              Push(2);
              Inc(P);
              SkipSpace;
              if (P < Len) and (S[P] = '}') then
              begin
                Inc(P);
                Value := Pop;
              end
              else
              begin
                ReadKey;
                Have := False;
              end;
            end;
          '[':
            begin
              if ToXml then
                StartElement('array');
              Push(1);
              Inc(P);
              SkipSpace;
              if (P < Len) and (S[P] = ']') then
              begin
                Inc(P);
                Value := Pop;
              end
              else
                Have := False;
            end;
          '"':
            if ToXml then
              ScalarElement('string', ReadString)
            else
              Value := SingleSeq(StringItem(xikString, ReadString));
          't':
            begin
              Keyword('true');
              if ToXml then
                ScalarElement('boolean', 'true')
              else
                Value := BooleanSeq(True);
            end;
          'f':
            begin
              Keyword('false');
              if ToXml then
                ScalarElement('boolean', 'false')
              else
                Value := BooleanSeq(False);
            end;
          'n':
            begin
              Keyword('null');
              if ToXml then
                ScalarElement('null', '');
              Value := O.Null;
            end;
          '-', '0' .. '9':
            ReadNumber;
          '+', '.':
            if O.Liberal then
              ReadNumber
            else
              SyntaxError('a value expected');
        else
          SyntaxError('a value expected');
        end;
        { the value into its container, as long as containers close }
        while Have do
        begin
          if Depth = 0 then
          begin
            Result := Value;
            Done := True;
            Break;
          end;
          AddValue;
          SkipSpace;
          if P >= Len then
            ExpectClose;
          C := S[P];
          if C = ',' then
          begin
            Inc(P);
            SkipSpace;
            { liberal: a comma before the end }
            if O.Liberal and (P < Len) and (S[P] = CloseOf(Kinds[Depth - 1])) then
            begin
              Inc(P);
              Value := Pop;
            end
            else
            begin
              if Kinds[Depth - 1] = 2 then
                ReadKey;
              Have := False;
            end;
          end
          else if C = CloseOf(Kinds[Depth - 1]) then
          begin
            Inc(P);
            Value := Pop;
          end
          else
            ExpectClose;
        end;
      until Done;
      SkipSpace;
      if P < Len then
        SyntaxError('more after the JSON value');
      if ToXml then
        Tree.EndBuild;
    finally
      for I := 0 to Depth - 1 do
        Builders[I].Free;
    end;
  except
    on EOutOfMemory do
    begin
      { a backstop as with the json output method: the work is linear in
        the text, but a deep nesting needs a builder per level, which a
        32-bit process may not have the memory for }
      Tree.Free;
      raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', Name + ': the JSON value does not fit into ' +
        'memory', 0, 0);
    end
    else
    begin
      Tree.Free;
      raise;
    end;
  end;
  { the new document, kept by the evaluator, with the static base URI of
    the expression; a document-node()? as the signature of F&O 3.1
    declares it (Saxon difference: json-to-xml-signature) }
  if ToXml then
  begin
    Tree.BaseUri := FExpr.BaseUri;
    Result := LandrixXmlXPathNodeItem(KeepTree(Tree));
  end;
end;

{ --- xml-to-json ------------------------------------------------------------ }

{ The value of an attribute escaped or escaped-key: an xs:boolean, XML
  white space around it ignored; False if it is none }
function JsonFlag(const S: TLandrixXmlUtf8; out Value: Boolean): Boolean;
var
  First, Last: Integer;
  T: TLandrixXmlUtf8;
begin
  First := 1;
  Last := TextLen(S);
  while (First <= Last) and (S[First] in [' ', #9, #10, #13]) do
    Inc(First);
  while (Last >= First) and (S[Last] in [' ', #9, #10, #13]) do
    Dec(Last);
  T := Copy(S, First, Last - First + 1);
  Result := True;
  Value := (T = 'true') or (T = '1');
  if not Value and (T <> 'false') and (T <> '0') then
    Result := False;
end;

{ True if S holds XML white space only }
function JsonSpaceOnly(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to TextLen(S) do
    if not (S[I] in [' ', #9, #10, #13]) then
      Exit;
  Result := True;
end;

{ The length of a valid escape at S[P] (a backslash, P from 0, Len
  bytes): 2, 6 for \uXXXX, 0 if it is none (F&O 3.1 section 17.5.4) }
function JsonEscapeLength(S: PAnsiChar; P, Len: Integer): Integer;
var
  K: Integer;
begin
  Result := 0;
  if Len - P < 2 then
    Exit;
  case S[P + 1] of
    '"', '\', '/', 'b', 'f', 'n', 'r', 't':
      Result := 2;
    'u':
      begin
        if Len - P < 6 then
          Exit;
        for K := P + 2 to P + 5 do
          if not (S[K] in ['0' .. '9', 'a' .. 'f', 'A' .. 'F']) then
            Exit;
        Result := 6;
      end;
  end;
end;

{ The four hexadecimal digits at S[P] }
function JsonHex4(S: PAnsiChar; P: Integer): Cardinal;
var
  K: Integer;
begin
  Result := 0;
  for K := P to P + 3 do
    case S[K] of
      '0' .. '9':
        Result := Result * 16 + Cardinal(Ord(S[K]) - Ord('0'));
      'a' .. 'f':
        Result := Result * 16 + Cardinal(Ord(S[K]) - Ord('a') + 10);
    else
      Result := Result * 16 + Cardinal(Ord(S[K]) - Ord('A') + 10);
    end;
end;

{ Text as a JSON string with its quotes (F&O 3.1 section 17.5.4):
  Escaped (escaped="true", escaped-key="true"): the escapes in it are
  kept as they are, a backslash that starts none is FOJS0007; otherwise
  a backslash is written as \\. Quotation mark, backspace, form feed,
  newline, carriage return and tab are written as \" \b \f \n \r \t, the
  other characters U+0001 to U+001F and U+007F to U+009F as \uXXXX, the
  solidus with Solidus as \/ (as Saxon and the test suite; F&O 3.1 names it for
  escaped strings only); every other character as it is. }
procedure JsonString(var B: TTextBuffer; const Text: TLandrixXmlUtf8; Escaped, Solidus: Boolean;
  const Name: string);
var
  S: PAnsiChar;
  Len, P, Start, N: Integer;
  C: AnsiChar;

  procedure Two(Second: AnsiChar);
  var
    E: array[0..1] of AnsiChar;
  begin
    BufAdd(B, S + Start, P - Start);
    E[0] := '\';
    E[1] := Second;
    BufAdd(B, @E[0], 2);
  end;

begin
  S := PAnsiChar(Text);
  Len := TextLen(Text);
  BufChar(B, '"');
  P := 0;
  Start := 0;
  while P < Len do
  begin
    C := S[P];
    case C of
      '\':
        if Escaped then
        begin
          N := JsonEscapeLength(S, P, Len);
          if N = 0 then
            Fail('FOJS0007', Name + ': "' + LandrixXmlEscapeForMessage(Text, 60) +
              '" has a backslash that starts no JSON escape');
          Inc(P, N);
          Continue;
        end
        else
          Two('\');
      '"':
        Two('"');
      '/':
        if Solidus then
          Two('/')
        else
        begin
          Inc(P);
          Continue;
        end;
      #8:
        Two('b');
      #12:
        Two('f');
      #10:
        Two('n');
      #13:
        Two('r');
      #9:
        Two('t');
      #1 .. #7, #11, #14 .. #31, #$7F:
        begin
          BufAdd(B, S + Start, P - Start);
          BufEscapeU(B, Cardinal(Ord(C)));
        end;
      #$C2:
        if (P + 1 < Len) and (Ord(S[P + 1]) >= $80) and (Ord(S[P + 1]) <= $9F) then
        begin
          BufAdd(B, S + Start, P - Start);
          BufEscapeU(B, Cardinal(Ord(S[P + 1])));
          Inc(P, 2);
          Start := P;
          Continue;
        end
        else
        begin
          Inc(P);
          Continue;
        end;
    else
      begin
        Inc(P);
        Continue;
      end;
    end;
    Inc(P);
    Start := P;
  end;
  BufAdd(B, S + Start, P - Start);
  BufChar(B, '"');
end;

{ The key Text with its escapes replaced by their characters (an unpaired
  surrogate as its three bytes, which no XML text holds); FOJS0007 for a
  backslash that starts no escape }
function JsonUnescape(const Text: TLandrixXmlUtf8; const Name: string): TLandrixXmlUtf8;
var
  B: TTextBuffer;
  S: PAnsiChar;
  Len, P, Start, N: Integer;
  Code, Low: Cardinal;
  E: array[0..2] of AnsiChar;
begin
  BufInit(B, MaxInt);
  S := PAnsiChar(Text);
  Len := TextLen(Text);
  P := 0;
  Start := 0;
  while P < Len do
  begin
    if S[P] <> '\' then
    begin
      Inc(P);
      Continue;
    end;
    BufAdd(B, S + Start, P - Start);
    N := JsonEscapeLength(S, P, Len);
    if N = 0 then
      Fail('FOJS0007', Name + ': the key "' + LandrixXmlEscapeForMessage(Text, 60) +
        '" has a backslash that starts no JSON escape');
    if N = 2 then
    begin
      case S[P + 1] of
        'b': Code := 8;
        'f': Code := 12;
        'n': Code := 10;
        'r': Code := 13;
        't': Code := 9;
      else
        Code := Cardinal(Ord(S[P + 1]));
      end;
      BufCodePoint(B, Code);
    end
    else
    begin
      Code := JsonHex4(S, P + 2);
      if (Code >= $D800) and (Code <= $DBFF) and (S[P + 6] = '\') and
        (JsonEscapeLength(S, P + 6, Len) = 6) and (S[P + 7] = 'u') then
      begin
        Low := JsonHex4(S, P + 8);
        if (Low >= $DC00) and (Low <= $DFFF) then
        begin
          Code := $10000 + ((Code - $D800) shl 10) + (Low - $DC00);
          Inc(P, 6);
        end;
      end;
      if (Code >= $D800) and (Code <= $DFFF) then
      begin
        E[0] := AnsiChar($E0 or (Code shr 12));
        E[1] := AnsiChar($80 or ((Code shr 6) and $3F));
        E[2] := AnsiChar($80 or (Code and $3F));
        BufAdd(B, @E[0], 3);
      end
      else
        BufCodePoint(B, Code);
    end;
    Inc(P, N);
    Start := P;
  end;
  BufAdd(B, S + Start, P - Start);
  Result := BufText(B);
end;

{ XPath 4.0: the xs:double S (finite, white space around it allowed) as a
  JSON number: without "+" and leading zeros, with a digit on both sides
  of the decimal point }
function JsonNumberKept(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  First, Last, Dot: Integer;
  Sign: TLandrixXmlUtf8;
begin
  First := 1;
  Last := Length(S);
  while (First < Last) and (S[First] <= ' ') do
    Inc(First);
  while (Last > First) and (S[Last] <= ' ') do
    Dec(Last);
  Sign := '';
  if (S[First] = '-') or (S[First] = '+') then
  begin
    if S[First] = '-' then
      Sign := '-';
    Inc(First);
  end;
  while (First < Last) and (S[First] = '0') and (S[First + 1] in ['0'..'9']) do
    Inc(First);
  Result := Copy(S, First, Last - First + 1);
  if Result[1] = '.' then
    Result := '0' + Result;
  Dot := 1;
  while (Dot <= Length(Result)) and (Result[Dot] <> '.') do
    Inc(Dot);
  if (Dot <= Length(Result)) and ((Dot = Length(Result)) or not (Result[Dot + 1] in ['0'..'9'])) then
    Insert('0', Result, Dot + 1);
  Result := Sign + Result;
end;

{ fn:xml-to-json (F&O 3.1 section 17.5.4): Node (a document node with
  one element child and no text child, or an element) in the XML
  representation of JSON as JSON text. The nodes are read once in
  document order, without recursion; the first rule broken raises its
  error (FOJS0006, FOJS0007 for an escape): elements in the namespace
  http://www.w3.org/2005/xpath-functions only, as the schema of section
  C.2 allows them (attributes in other namespaces are ignored; key and
  escaped-key on the outermost element too, their values unchecked;
  escaped on string only; white space, comments and processing
  instructions between the children of map and array; no text in null);
  numbers as xs:double gives them back (INF and NaN are FOJS0006); two
  children of a map with the same key (escaped-key="true": with its
  escapes replaced) are FOJS0006, and so are two children of a map in a
  map with the same key attribute (the constraint unique-key-2 of the
  schema). indent true() writes white space as
  Saxon does: each map and array on a new line indented by its depth,
  members after the first on new lines, " : " after keys.
  XPath 4.0: a number as it is written, but for what JSON does not have
  (JsonNumberKept), the option escape-solidus, and an option of another
  name is XPTY0004. }
function TLandrixXmlXPathEvaluator.XmlToJson(Node: Integer; const Options: TLandrixXmlXPathSequence;
  const Name: string): TLandrixXmlXPathSequence;
var
  Indent, Solidus: Boolean;
  Tree: TLandrixXmlXPathTree;
  Base, Root, E, I, Depth, K: Integer;
  Output, Value: TTextBuffer;
  M: TMapValue;
  V: TLandrixXmlXPathSequence;
  Fields: TLandrixXmlXPathSequences;
  { per open map or array: the last node of its subtree, 1 for an array
    or 2 for a map, whether a member was written, the normalized keys of
    a map, the key attributes of a map in a map (nil for others) }
  Ends: array of Integer;
  Kinds: array of Byte;
  Started: array of Boolean;
  KeySets: array of TObject;
  RawSets: array of TObject;

  procedure Invalid(const What: string);
  begin
    Fail('FOJS0006', Name + ': ' + What + ' (not the XML representation of JSON)');
  end;

  function NodeName(N: Integer): string;
  begin
    Result := LandrixXmlUtf8ToString(Tree.NameUtf8(N));
  end;

  procedure Spaces(N: Integer);
  begin
    BufReserve(Output, N);
    FillChar(PAnsiChar(Output.Data)[Output.Len], N, ' ');
    Inc(Output.Len, N);
  end;

  { the end of the innermost map or array }
  procedure Close;
  begin
    if Indent then
      BufChar(Output, ' ');
    if Kinds[Depth - 1] = 1 then
      BufChar(Output, ']')
    else
      BufChar(Output, '}');
    KeySets[Depth - 1].Free;
    KeySets[Depth - 1] := nil;
    RawSets[Depth - 1].Free;
    RawSets[Depth - 1] := nil;
    Dec(Depth);
  end;

  { N a map (Kind 2) or an array (1); InMap: N is a child of a map }
  procedure Open(N: Integer; Kind: Byte; InMap: Boolean);
  var
    Size: Int64;
  begin
    if Depth = Length(Kinds) then
    begin
      Size := Int64(2) * Depth + 16;
      if Size > MaxInt then
        Size := MaxInt;
      SetLength(Ends, Integer(Size));
      SetLength(Kinds, Integer(Size));
      SetLength(Started, Integer(Size));
      SetLength(KeySets, Integer(Size));
      SetLength(RawSets, Integer(Size));
    end;
    Ends[Depth] := Tree.SubtreeEnd[N];
    Kinds[Depth] := Kind;
    Started[Depth] := False;
    KeySets[Depth] := nil;
    RawSets[Depth] := nil;
    { counted before the sets are made: the finally part frees them }
    Inc(Depth);
    if Kind = 2 then
      KeySets[Depth - 1] := TMapBuilder.Create(Self);
    if (Kind = 2) and InMap then
      RawSets[Depth - 1] := TMapBuilder.Create(Self);
    if Indent then
    begin
      BufChar(Output, #10);
      Spaces(Depth);
    end;
    if Kind = 1 then
      BufChar(Output, '[')
    else
      BufChar(Output, '{');
    if Indent then
      BufChar(Output, ' ');
  end;

  { the element N: its name and attributes checked, the separator and
    key written; its value written, or its map or array opened; returns
    the next node to read }
  function Element(N: Integer): Integer;
  var
    A, C, Parent: Integer;
    Local, Key, KeyForm: TLandrixXmlUtf8;
    HasKey, HasEscapedKey, EscapedKey, Escaped, Flag: Boolean;
    D: TLandrixXmlDouble;
  begin
    if Depth = 0 then
      Parent := 0
    else
      Parent := Kinds[Depth - 1];
    Local := Tree.LocalNameUtf8(N);
    if (Tree.NamespaceUriUtf8(N) <> LandrixXmlXPathFunctionNamespace) or ((Local <> 'map') and
      (Local <> 'array') and (Local <> 'string') and (Local <> 'number') and (Local <> 'boolean') and
      (Local <> 'null')) then
      Invalid('the element ' + NodeName(N));
    { the attributes in no namespace and in that of the elements }
    HasKey := False;
    HasEscapedKey := False;
    EscapedKey := False;
    Escaped := False;
    Key := '';
    for A := N + 1 to N + Tree.AttributeCount[N] do
      if (Tree.NamespaceUriUtf8(A) = '') and (Tree.LocalNameUtf8(A) = 'key') then
      begin
        HasKey := True;
        Key := Tree.ValueUtf8(A);
      end
      else if (Tree.NamespaceUriUtf8(A) = '') and (Tree.LocalNameUtf8(A) = 'escaped-key') then
      begin
        HasEscapedKey := True;
        Flag := JsonFlag(Tree.ValueUtf8(A), EscapedKey);
        if not Flag and (Parent = 2) then
          Invalid('the attribute escaped-key of ' + NodeName(N) + ' is no xs:boolean');
      end
      { escaped on string only, also on the outermost element (Saxon
        difference: xml-to-json-schema) }
      else if (Tree.NamespaceUriUtf8(A) = '') and (Tree.LocalNameUtf8(A) = 'escaped') and (Local = 'string') then
      begin
        if not JsonFlag(Tree.ValueUtf8(A), Escaped) then
          Invalid('the attribute escaped of ' + NodeName(N) + ' is no xs:boolean');
      end
      else if (Tree.NamespaceUriUtf8(A) = '') or (Tree.NamespaceUriUtf8(A) = LandrixXmlXPathFunctionNamespace) then
        Invalid('the attribute ' + NodeName(A) + ' of ' + NodeName(N));
    if (Parent = 2) and not HasKey then
      Invalid('the element ' + NodeName(N) + ' in a map has no key');
    if (Parent = 1) and (HasKey or HasEscapedKey) then
      Invalid('the element ' + NodeName(N) + ' in an array has a key');
    { the separator, and the key (unique in its map) }
    if Parent <> 0 then
    begin
      if Started[Depth - 1] then
      begin
        BufChar(Output, ',');
        if Indent then
        begin
          BufChar(Output, #10);
          Spaces(Depth + 1);
        end;
      end;
      Started[Depth - 1] := True;
    end;
    { the normalized key: also an escaped key against one that is not
      (Saxon difference: xml-to-json-key-escapes) }
    if Parent = 2 then
    begin
      { below 2 GB before it is unescaped or hashed }
      TextLen(Key);
      if EscapedKey then
        KeyForm := JsonUnescape(Key, Name)
      else
        KeyForm := Key;
      if not TMapBuilder(KeySets[Depth - 1]).Add(StringItem(xikString, KeyForm), LandrixXmlXPathEmpty, False) then
        Invalid('the key "' + LandrixXmlEscapeForMessage(Key, 60) + '" occurs twice in a map');
      { a map in a map: the key attributes as they are, too (Saxon
        difference: xml-to-json-schema) }
      if (RawSets[Depth - 1] <> nil) and
        not TMapBuilder(RawSets[Depth - 1]).Add(StringItem(xikString, Key), LandrixXmlXPathEmpty, False) then
        Invalid('the key attribute "' + LandrixXmlEscapeForMessage(Key, 60) + '" occurs twice in a map in a map');
      JsonString(Output, Key, EscapedKey, Solidus, Name);
      if Indent then
        BufAdd(Output, ' : ', 3)
      else
        BufChar(Output, ':');
    end;
    Result := N + Tree.AttributeCount[N] + 1;
    if Local = 'map' then
      Open(N, 2, Parent = 2)
    else if Local = 'array' then
      Open(N, 1, Parent = 2)
    else
    begin
      { the text of a string, number, boolean or null: no element in it,
        no text in null, not even white space (Saxon difference:
        xml-to-json-schema) }
      Value.Len := 0;
      C := Result;
      while C <= Tree.SubtreeEnd[N] do
      begin
        case Tree.Kind[C] of
          xnkElement:
            Invalid('the element ' + NodeName(N) + ' has an element ' + NodeName(C));
          xnkText:
            if Local = 'null' then
              Invalid('the element ' + NodeName(N) + ' has text')
            else
              BufAdd(Value, PAnsiChar(Tree.ValueUtf8(C)), TextLen(Tree.ValueUtf8(C)));
        end;
        Inc(C);
      end;
      Result := C;
      { the text of one element below 2 GB (LandrixXmlDouble indexes it
        with an Integer) }
      if Value.Len >= MaxInt then
        TextTooLarge;
      if Local = 'string' then
        JsonString(Output, BufText(Value), Escaped, Solidus, Name)
      else if Local = 'number' then
      begin
        if not LandrixXmlDoubleTryParse(BufText(Value), D) or LandrixXmlDoubleIsNaN(D) or
          LandrixXmlDoubleIsInfinite(D) then
          Invalid('the number "' + LandrixXmlEscapeForMessage(BufText(Value), 60) + '" is no finite xs:double');
        if Xp40 then
          Key := JsonNumberKept(BufText(Value))
        else
          Key := LandrixXmlDoubleFormat(D);
        BufAdd(Output, PAnsiChar(Key), Integer(Length(Key)));
      end
      else if Local = 'boolean' then
      begin
        if not JsonFlag(BufText(Value), Flag) then
          Invalid('the boolean "' + LandrixXmlEscapeForMessage(BufText(Value), 60) + '" is no xs:boolean');
        if Flag then
          BufAdd(Output, 'true', 4)
        else
          BufAdd(Output, 'false', 5);
      end
      else
        BufAdd(Output, 'null', 4);
    end;
  end;

begin
  Result := LandrixXmlXPathEmpty;
  Indent := False;
  Solidus := True;
  if Options.Count > 0 then
  begin
    CheckContainer(Options.Items[0]);
    if Xp40 then
    begin
      ReadRecord40(Options.Items[0], ['!indent', '!escape-solidus'], Name, Fields);
      if Fields[1].Count > 0 then
        Solidus := ItemBoolean(ConvertTo(Fields[1], OptionBooleanType, Name, False).Items[0]);
    end;
    M := ItemMap(Options.Items[0]);
    if M.Get(StringItem(xikString, 'indent'), V) then
      Indent := ItemBoolean(ConvertTo(V, OptionBooleanType, Name, False).Items[0]);
  end;
  if IsNamespaceNode(Node) then
    Fail('FOJS0006', Name + ': the node is no document node and no element');
  Tree := TreeOf(Node, Base);
  Root := Node - Base;
  { a document node with one element child and no text (Saxon
    difference: xml-to-json-schema), or an element; no other node
    (Saxon difference: xml-to-json-node-kind) }
  E := -1;
  if Tree.Kind[Root] = xnkDocument then
  begin
    I := Tree.FirstChild(Root);
    while I >= 0 do
    begin
      if Tree.Kind[I] = xnkText then
        Invalid('the document node has text');
      if Tree.Kind[I] = xnkElement then
      begin
        if E >= 0 then
          Invalid('the document node has more than one element');
        E := I;
      end;
      I := Tree.NextSibling[I];
    end;
    if E < 0 then
      Invalid('the document node has no element');
  end
  else if Tree.Kind[Root] = xnkElement then
    E := Root
  else
    Fail('FOJS0006', Name + ': the node is no document node and no element');
  BufInit(Output, MaxInt);
  BufInit(Value, MaxInt);
  Depth := 0;
  Ends := nil;
  Kinds := nil;
  Started := nil;
  KeySets := nil;
  RawSets := nil;
  try
    I := E;
    while I <= Tree.SubtreeEnd[E] do
    begin
      while (Depth > 0) and (I > Ends[Depth - 1]) do
        Close;
      case Tree.Kind[I] of
        xnkElement:
          I := Element(I);
        xnkText:
          begin
            { in a map or an array (the text of the others is read with
              them) }
            if not JsonSpaceOnly(Tree.ValueUtf8(I)) then
              Invalid('the element ' + NodeName(Tree.Parent[I]) + ' has text');
            Inc(I);
          end;
      else
        Inc(I);
      end;
    end;
    while Depth > 0 do
      Close;
  finally
    for K := 0 to Depth - 1 do
    begin
      KeySets[K].Free;
      RawSets[K].Free;
    end;
  end;
  Result := LandrixXmlXPathStringItem(BufText(Output));
end;

{ --- the json output method ------------------------------------------------ }

type
  { an open map or array of the json output method: its members (Arr,
    or the entries Keys and Values of a map), the next one (Index) and
    whether it is written on one line }
  TJsonFrame = record
    IsMap: Boolean;
    OneLiner: Boolean;
    { the map or array (holds it while it is written) }
    Holder: TLandrixXmlXPathItem;
    Arr: TArrayValue;
    Keys: TLandrixXmlXPathItems;
    Values: TArrayMembers;
    Index: Integer;
    Count: Integer;
  end;

const
  { indent yes: a map or array with at least two members is written on one
    line when every member is one atomic value and the string values (of
    the keys and values) are this long at most, counted as Saxon does
    (see tests/data/xpath/serializejson) }
  JsonOneLinerWidth = 80;

{ N zeros }
function JsonZeros(N: Integer): TLandrixXmlUtf8;
begin
  Result := '';
  SetLength(Result, N);
  if N > 0 then
    FillChar(PAnsiChar(Result)^, N, '0');
end;

{ The output encoding Name of the json method: those of the other methods
  and UTF-16, which fn:serialize can take here because it skips the
  encoding stage (every character can be written, so xoeUtf8); xoeNone
  for another one }
function JsonOutputEncoding(const Name: TLandrixXmlUtf8): TLandrixXmlOutputEncoding;
var
  S: TLandrixXmlUtf8;
  I: Integer;
begin
  S := Trimmed(Name);
  for I := 1 to Length(S) do
    if S[I] in ['A' .. 'Z'] then
      S[I] := AnsiChar(Ord(S[I]) + 32);
  if (S = 'utf-16') or (S = 'utf-16be') or (S = 'utf-16le') or (S = 'utf16') then
    Result := xoeUtf8
  else
    Result := LandrixXmlOutputEncodingByName(S);
end;

{ A finite xs:double (or xs:float) as a JSON number, as Saxon writes it:
  the digits of the XPath string value (LandrixXmlDoubleFormat), in plain
  notation for 1E-18 <= |D| < 1E18 ("100000000000000000",
  "0.00000015"), else as the string value ("1.0E18", "1.5E-19"); zero
  "0.0E0", negative zero "-0" }
function JsonDouble(const D: TLandrixXmlDouble): TLandrixXmlUtf8;
var
  S, Digits, Sign: TLandrixXmlUtf8;
  E, I, Exp, Point: Integer;
  NegExp: Boolean;
begin
  if LandrixXmlDoubleIsZero(D) and not LandrixXmlDoubleSignBit(D) then
  begin
    Result := '0.0E0';
    Exit;
  end;
  S := LandrixXmlDoubleFormat(D);
  E := 0;
  for I := 1 to Length(S) do
    if S[I] = 'E' then
      E := I;
  if E = 0 then
  begin
    { plain already: 1E-6 <= |D| < 1E6, or zero }
    Result := S;
    Exit;
  end;
  I := E + 1;
  NegExp := S[I] = '-';
  if NegExp then
    Inc(I);
  Exp := 0;
  while I <= Length(S) do
  begin
    Exp := Exp * 10 + (Ord(S[I]) - Ord('0'));
    Inc(I);
  end;
  if NegExp then
    Exp := -Exp;
  if (Exp >= 18) or (Exp <= -19) then
  begin
    Result := S;
    Exit;
  end;
  { the mantissa D.DDD without the point and trailing zeros }
  Sign := '';
  I := 1;
  if S[1] = '-' then
  begin
    Sign := '-';
    I := 2;
  end;
  Digits := Copy(S, I, 1) + Copy(S, I + 2, E - I - 2);
  while (Length(Digits) > 1) and (Digits[Length(Digits)] = '0') do
    SetLength(Digits, Length(Digits) - 1);
  { the digits before the point }
  Point := Exp + 1;
  if Point <= 0 then
    Result := Sign + '0.' + JsonZeros(-Point) + Digits
  else if Point >= Length(Digits) then
    Result := Sign + Digits + JsonZeros(Point - Length(Digits))
  else
    Result := Sign + Copy(Digits, 1, Point) + '.' + Copy(Digits, Point + 1, MaxInt);
end;

type
  { a character map (use-character-maps) sorted by code point
    (SortCharacterMap): the characters and their strings, those below 128
    also by index in Ascii (-1 for none) }
  TSortedCharacterMap = record
    Chars: TXPathCardinalArray;
    Strings: TLandrixXmlUtf8Array;
    Ascii: array[0..127] of Integer;
    HasMap: Boolean;
  end;

{ the character map of Prep }
procedure CharacterMapOf(Prep: TXPathOutputPrepared; out Map: TSortedCharacterMap);
var
  J: Integer;
begin
  Map.Chars := Prep.MapChars;
  Map.Strings := Prep.MapStrings;
  for J := 0 to 127 do
    Map.Ascii[J] := Prep.MapAscii[J];
  Map.HasMap := Prep.HasMap;
end;

{ The character map of Props sorted by code point (TXPathOutputPrepared) }
procedure SortCharacterMap(Props: TXPathOutputProperties; out Map: TSortedCharacterMap);
var
  Prep: TXPathOutputPrepared;
begin
  Prep := TXPathOutputPrepared.Create(Props);
  try
    CharacterMapOf(Prep, Map);
  finally
    Prep.Free;
  end;
end;

{ the index of C in Map, -1 for none (a binary search) }
function CharacterMapIndex(const Map: TSortedCharacterMap; C: Cardinal): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  if C < 128 then
  begin
    Result := Map.Ascii[C];
    Exit;
  end;
  Lo := 0;
  Hi := Integer(Length(Map.Chars)) - 1;
  while Lo <= Hi do
  begin
    Mid := Lo + (Hi - Lo) div 2;
    if Map.Chars[Mid] = C then
    begin
      Result := Mid;
      Exit;
    end;
    if Map.Chars[Mid] < C then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Result := -1;
end;

{ The normalization-form of Props: NFC, NFD, NFKC or NFKD, False for none
  (SESU0011 for another one, as the other methods) }
function NormalizationOf(Props: TXPathOutputProperties; out Form: TLandrixXmlNormalizationForm): Boolean;
var
  NF: TLandrixXmlUtf8;
begin
  NF := Trimmed(Props.Value('normalization-form', 'none'));
  Result := NF <> 'none';
  Form := xnfNfc;
  if NF = 'NFD' then
    Form := xnfNfd
  else if NF = 'NFKC' then
    Form := xnfNfkc
  else if NF = 'NFKD' then
    Form := xnfNfkd
  else if Result and (NF <> 'NFC') then
    Fail('SESU0011', 'serialize(): unknown normalization form ' + LandrixXmlUtf8ToString(NF));
end;

{ S with each byte that is no UTF-8 (a string the host bound) as U+FFFD;
  S itself if it is UTF-8 }
function JsonUtf8Repaired(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  B: TTextBuffer;
  J, Start, Len, N, Bad: Integer;
  C: Cardinal;
begin
  if LandrixXmlValidateUtf8(S, Bad) then
  begin
    Result := S;
    Exit;
  end;
  Len := TextLen(S);
  BufInit(B, MaxInt);
  J := 0;
  Start := 0;
  while J < Len do
  begin
    if PAnsiChar(S)[J] < #$80 then
    begin
      Inc(J);
      Continue;
    end;
    N := LandrixXmlDecodeUtf8(PAnsiChar(S) + J, Len - J, C);
    if N = 0 then
    begin
      BufAdd(B, PAnsiChar(S) + Start, J - Start);
      BufCodePoint(B, $FFFD);
      N := 1;
      Start := J + N;
    end;
    Inc(J, N);
  end;
  BufAdd(B, PAnsiChar(S) + Start, Len - Start);
  Result := BufText(B);
end;

{ fn:serialize with the method json (Serialization 3.1 section 9): Values
  (no sequence normalization) as one JSON value: the empty sequence null,
  more than one item SERE0023; a map an object (its keys as the strings
  of their string values, in the order of the map; two with the same
  string SERE0022 unless allow-duplicate-names), an array an array, a
  node a string (the node serialized with json-node-output-method,
  omit-xml-declaration yes and indent no), xs:boolean true or false,
  numbers as numbers (xs:double and xs:float through JsonDouble, NaN and
  infinity SERE0020), other atomic values the string of fn:string, a
  function item SERE0021. Strings: a character of the character map
  becomes its string as it is (SERE0008 for a character of it the
  encoding does not have; Saxon difference: json-mapped-encoding, Saxon
  writes it); the others normalized (normalization-form) and escaped:
  \" \\ \/ \b \f \n \r \t, U+0001 to U+001F and U+007F to U+009F as \uXXXX
  (upper case), a character the encoding does not have too (two escapes
  for one above U+FFFF); a byte that is no UTF-8 (a string the host
  bound) as U+FFFD, also before the normalization and in a string of the
  character map. indent yes writes white space as Saxon does: a
  map or array on one line ("[ 1, 2 ]", a map likewise with "key":value,
  an empty one "[  ]") if it has at most one member or JsonOneLinerWidth allows it,
  else each member on a line of its own, indented by two spaces per
  level ("key": value). No byte order mark (the encoding stage is skipped,
  as Saxon). The containers are visited with an explicit stack, without
  recursion; the output grows by doubling.
  XPath 4.0 (Rules40, Serialization 4.0 section 9): NaN is null, infinity
  1e9999 or -1e9999; escape-solidus no leaves "/" as it is; indent-unit is
  the string of a level; json-lines keeps an indented value on one line.
  canonical: the form of RFC 8785: the keys in the order of their UTF-16
  code units (two alike SERE0022 always), numbers as xs:double by
  CanonicalNumber (NaN and infinity SERE0020), of strings only ", \ and
  U+0001 to U+001F escaped (\u in lower case); encoding, indent,
  escape-solidus and the character map have no effect. }
function TLandrixXmlXPathEvaluator.SerializeJson(const Values: TLandrixXmlXPathSequence;
  AProps: TObject): TLandrixXmlUtf8;
var
  Props: TXPathOutputProperties;
  Output: TTextBuffer;
  Frames: array of TJsonFrame;
  Top, I: Integer;
  V: TLandrixXmlXPathSequence;
  Indent, AllowDuplicates, Normalize: Boolean;
  { the parameters of Serialization 4.0 }
  Rules40, Canonical, Solidus, Lines: Boolean;
  Form: TLandrixXmlNormalizationForm;
  Encoding: TLandrixXmlOutputEncoding;
  NodeMethod: TLandrixXmlUtf8;
  { the character map }
  CharMap: TSortedCharacterMap;

  procedure Spaces(N: Integer);
  begin
    BufReserve(Output, N);
    FillChar(PAnsiChar(Output.Data)[Output.Len], N, ' ');
    Inc(Output.Len, N);
  end;

  { the indentation of Level }
  procedure Units(Level: Integer);
  var
    J: Integer;
  begin
    if not Props.HasUnit then
      Spaces(2 * Level)
    else
      for J := 1 to Level do
        BufAdd(Output, PAnsiChar(Props.IndentUnit), Integer(Length(Props.IndentUnit)));
  end;

  procedure Put(const S: TLandrixXmlUtf8);
  begin
    BufAdd(Output, PAnsiChar(S), TextLen(S));
  end;

  { \uXXXX for C (below U+10000) }
  procedure EscapeUnit(C: Cardinal);
  begin
    BufEscapeU(Output, C);
  end;

  { P[0 .. Len - 1] (UTF-8, no mapped character) escaped }
  procedure EscapeRun(P: PAnsiChar; Len: Integer);
  var
    J, Start, N: Integer;
    C: Cardinal;
    B: AnsiChar;
    Code: Byte;
  begin
    J := 0;
    Start := 0;
    while J < Len do
    begin
      B := P[J];
      if B < #$80 then
      begin
        if (B >= ' ') and (B <> '"') and (B <> '\') and (B <> '/') and (B <> #$7F) then
        begin
          Inc(J);
          Continue;
        end;
        BufAdd(Output, P + Start, J - Start);
        case B of
          '"': BufAdd(Output, '\"', 2);
          '\': BufAdd(Output, '\\', 2);
          '/':
            if Solidus then
              BufAdd(Output, '\/', 2)
            else
              BufChar(Output, '/');
          #8: BufAdd(Output, '\b', 2);
          #9: BufAdd(Output, '\t', 2);
          #10: BufAdd(Output, '\n', 2);
          #12: BufAdd(Output, '\f', 2);
          #13: BufAdd(Output, '\r', 2);
        else
          EscapeUnit(Ord(B));
        end;
        Inc(J);
        Start := J;
        Continue;
      end;
      N := LandrixXmlDecodeUtf8(P + J, Len - J, C);
      if N = 0 then
      begin
        { a byte that is no UTF-8 (a string the host bound): U+FFFD }
        BufAdd(Output, P + Start, J - Start);
        if Encoding <> xoeUtf8 then
          EscapeUnit($FFFD)
        else
          BufCodePoint(Output, $FFFD);
        N := 1;
        Start := J + N;
      end
      else if (C <= $9F) or not LandrixXmlOutputEncodingHas(Encoding, C, Code) then
      begin
        BufAdd(Output, P + Start, J - Start);
        if C > $FFFF then
        begin
          EscapeUnit($D800 + ((C - $10000) shr 10));
          EscapeUnit($DC00 + ((C - $10000) and $3FF));
        end
        else
          EscapeUnit(C);
        Start := J + N;
      end;
      Inc(J, N);
    end;
    BufAdd(Output, P + Start, Len - Start);
  end;

  { P[0 .. Len - 1] (UTF-8) escaped as canonical JSON has it }
  procedure CanonicalRun(P: PAnsiChar; Len: Integer);
  const
    Hex: array[0..15] of AnsiChar = ('0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd',
      'e', 'f');
  var
    J, Start: Integer;
  begin
    Start := 0;
    for J := 0 to Len - 1 do
      if (P[J] < ' ') or (P[J] = '"') or (P[J] = '\') then
      begin
        BufAdd(Output, P + Start, J - Start);
        Start := J + 1;
        case P[J] of
          '"': BufAdd(Output, '\"', 2);
          '\': BufAdd(Output, '\\', 2);
          #8: BufAdd(Output, '\b', 2);
          #9: BufAdd(Output, '\t', 2);
          #10: BufAdd(Output, '\n', 2);
          #12: BufAdd(Output, '\f', 2);
          #13: BufAdd(Output, '\r', 2);
        else
          BufAdd(Output, '\u00', 4);
          BufChar(Output, Hex[Ord(P[J]) shr 4]);
          BufChar(Output, Hex[Ord(P[J]) and 15]);
        end;
      end;
    BufAdd(Output, P + Start, Len - Start);
  end;

  { S[Start + 1 .. Stop] (no mapped character) normalized and escaped }
  procedure PutRun(const S: TLandrixXmlUtf8; Start, Stop: Integer);
  var
    T: TLandrixXmlUtf8;
  begin
    if Stop <= Start then
      Exit;
    if Normalize then
    begin
      T := LandrixXmlNormalizeUtf8(JsonUtf8Repaired(Copy(S, Start + 1, Stop - Start)), Form);
      if Canonical then
        CanonicalRun(PAnsiChar(T), TextLen(T))
      else
        EscapeRun(PAnsiChar(T), TextLen(T));
    end
    else if Canonical then
      CanonicalRun(PAnsiChar(S) + Start, Stop - Start)
    else
      EscapeRun(PAnsiChar(S) + Start, Stop - Start);
  end;

  { the string of the mapped character with index M as it is }
  procedure PutMappedString(M: Integer);
  var
    J, N: Integer;
    C: Cardinal;
    Code: Byte;
    T: TLandrixXmlUtf8;
  begin
    T := JsonUtf8Repaired(CharMap.Strings[M]);
    if Encoding <> xoeUtf8 then
    begin
      J := 0;
      while J < Length(T) do
      begin
        N := LandrixXmlDecodeUtf8(PAnsiChar(T) + J, Length(T) - J, C);
        if N = 0 then
          N := 1
        else if not LandrixXmlOutputEncodingHas(Encoding, C, Code) then
          Fail('SERE0008', 'serialize(): the character map writes a character the encoding does not have (x' +
            IntToHex(C, 4) + ')');
        Inc(J, N);
      end;
    end;
    Put(T);
  end;

  { S as a JSON string }
  procedure PutString(const S: TLandrixXmlUtf8);
  var
    J, N, Len, Start, M: Integer;
    C: Cardinal;
  begin
    BufChar(Output, '"');
    Len := TextLen(S);
    if not CharMap.HasMap then
      PutRun(S, 0, Len)
    else
    begin
      J := 0;
      Start := 0;
      while J < Len do
      begin
        N := LandrixXmlDecodeUtf8(PAnsiChar(S) + J, Len - J, C);
        if N = 0 then
        begin
          N := 1;
          C := $FFFD;
        end;
        M := CharacterMapIndex(CharMap, C);
        if M >= 0 then
        begin
          PutRun(S, Start, J);
          PutMappedString(M);
          Start := J + N;
        end;
        Inc(J, N);
      end;
      PutRun(S, Start, Len);
    end;
    BufChar(Output, '"');
  end;

  { whether the members of the container in Frames[Top] go on one line }
  function OneLiner: Boolean;
  var
    J: Integer;
    Width: Int64;
    M: TLandrixXmlXPathSequence;
  begin
    Result := True;
    if not Indent or Lines or (Frames[Top].Count < 2) then
      Exit;
    Width := 0;
    for J := 0 to Frames[Top].Count - 1 do
    begin
      if Frames[Top].IsMap then
        M := Frames[Top].Values[J]
      else
        M := ArrayMember(Frames[Top].Arr, J);
      { the empty value of a map entry (null) keeps the map on one line,
        counted as 2 characters; an empty member does not (as Saxon) }
      if Frames[Top].IsMap and (M.Count = 0) then
        Width := Width + Int64(CodePointLength(ItemString(Frames[Top].Keys[J]))) + 6
      else if (M.Count <> 1) or (M.Items[0].Kind in LandrixXmlXPathNonAtomicKinds) then
      begin
        Result := False;
        Exit;
      end
      else if Frames[Top].IsMap then
        Width := Width + Int64(CodePointLength(ItemString(Frames[Top].Keys[J]))) +
          Int64(CodePointLength(ItemString(M.Items[0]))) + 4
      else
        Width := Width + Int64(CodePointLength(ItemString(M.Items[0]))) + 1;
      if Width > JsonOneLinerWidth then
      begin
        Result := False;
        Exit;
      end;
    end;
  end;

  { a key as SortKeys and the output compare it: its string value, in
    canonical JSON normalized }
  function KeyName(const Key: TLandrixXmlXPathItem): TLandrixXmlUtf8;
  begin
    Result := ItemString(Key);
    if Canonical and Normalize then
      Result := LandrixXmlNormalizeUtf8(JsonUtf8Repaired(Result), Form);
  end;

  { the keys of the map in Frames[Top]: SERE0022 for two with the same
    string value (only keys of different types can have one, or keys that
    are normalized) }
  procedure CheckKeys;
  var
    J: Integer;
    Mixed: Boolean;
    B: TMapBuilder;
  begin
    if AllowDuplicates or (Frames[Top].Count < 2) then
      Exit;
    Mixed := Canonical and Normalize;
    for J := 0 to Frames[Top].Count - 1 do
      if not IsStringLike(Frames[Top].Keys[J].Kind) then
        Mixed := True;
    if not Mixed then
      Exit;
    B := TMapBuilder.Create(Self);
    try
      for J := 0 to Frames[Top].Count - 1 do
        if not B.Add(StringItem(xikString, KeyName(Frames[Top].Keys[J])), LandrixXmlXPathEmpty, False) then
          Fail('SERE0022', 'serialize(): two keys of a map have the string value "' +
            LandrixXmlEscapeForMessage(ItemString(Frames[Top].Keys[J]), 60) + '"');
    finally
      B.Free;
    end;
  end;

  { the entries of the map in Frames[Top] in the order of canonical JSON, by
    the keys as they are written }
  procedure SortKeys;
  var
    Names: TLandrixXmlUtf8Array;
    J: Integer;
  begin
    Names := nil;
    SetLength(Names, Frames[Top].Count);
    for J := 0 to Frames[Top].Count - 1 do
      Names[J] := KeyName(Frames[Top].Keys[J]);
    SortEntries40(Names, Frames[Top].Keys, Frames[Top].Values);
  end;

  { the entries of the labeled record in Frames[Top] without its empty
    fields (Serialization 4.0 section 9.1; any other map has them as null) }
  procedure DropEmptyFields;
  var
    J, N: Integer;
  begin
    N := 0;
    for J := 0 to Integer(Length(Frames[Top].Keys)) - 1 do
      if Frames[Top].Values[J].Count > 0 then
      begin
        if N < J then
        begin
          Frames[Top].Keys[N] := Frames[Top].Keys[J];
          Frames[Top].Values[N] := Frames[Top].Values[J];
        end;
        Inc(N);
      end;
    SetLength(Frames[Top].Keys, N);
    SetLength(Frames[Top].Values, N);
  end;

  { a new frame for the map or array Item, its opening bracket written }
  procedure Open(const Item: TLandrixXmlXPathItem);
  var
    Size: Int64;
  begin
    CheckContainer(Item);
    if Top + 1 = Length(Frames) then
    begin
      Size := Int64(2) * Length(Frames) + 16;
      if Size > MaxInt then
        Size := MaxInt;
      SetLength(Frames, Integer(Size));
    end;
    Inc(Top);
    Frames[Top].IsMap := Item.Kind = xikMap;
    Frames[Top].Holder := Item;
    Frames[Top].Index := 0;
    Frames[Top].Arr := nil;
    Frames[Top].Keys := nil;
    Frames[Top].Values := nil;
    if Frames[Top].IsMap then
    begin
      ItemMap(Item).GetEntries(Frames[Top].Keys, Frames[Top].Values);
      if Rules40 and (ItemMap(Item).FLabel > 0) then
        DropEmptyFields;
      Frames[Top].Count := Integer(Length(Frames[Top].Keys));
      CheckKeys;
      if Canonical then
        SortKeys;
      BufChar(Output, '{');
    end
    else
    begin
      Frames[Top].Arr := ItemArray(Item);
      Frames[Top].Count := Frames[Top].Arr.Count;
      BufChar(Output, '[');
    end;
    Frames[Top].OneLiner := OneLiner;
    if Indent and Frames[Top].OneLiner then
      BufChar(Output, ' ');
  end;

  { a node as a string }
  procedure PutNode(Node: Integer);
  begin
    if Rules40 then
      PutString(SerializeNodeText40(Node, NodeMethod, Props))
    else
      PutString(SerializeNodeText(Node, NodeMethod));
  end;

  { NaN, infinity }
  procedure PutSpecial(const Item: TLandrixXmlXPathItem);
  begin
    if not Rules40 or Canonical then
      Fail('SERE0020', 'serialize(): the json method cannot write ' + LandrixXmlUtf8ToString(ItemString(Item)));
    if LandrixXmlDoubleIsNaN(ItemDouble(Item)) then
      Put('null')
    else if LandrixXmlDoubleSignBit(ItemDouble(Item)) then
      Put('-1e9999')
    else
      Put('1e9999');
  end;

  { a number of canonical JSON }
  procedure PutCanonical(const Item: TLandrixXmlXPathItem);
  var
    D: TLandrixXmlDouble;
  begin
    if (Item.Kind = xikDouble) or (Item.Kind = xikFloat) then
      D := ItemDouble(Item)
    else
      D := LandrixXmlDoubleFromDecimal(ItemDecimal(Item));
    { an integer or decimal beyond the range of xs:double }
    if LandrixXmlDoubleIsInfinite(D) then
      Fail('SERE0020', 'serialize(): the json method cannot write a number outside of the range of xs:double ' +
        'in canonical form');
    Put(CanonicalNumber(D));
  end;

  { a value: null, an atomic value, a node or a map or array opened }
  procedure PutValue(const Written: TLandrixXmlXPathSequence);
  var
    Item: TLandrixXmlXPathItem;
    V: TLandrixXmlXPathSequence;
  begin
    V := Written;
    { XPath 4.0: the value of a JNode, null if that is empty }
    while (V.Count = 1) and (V.Items[0].Kind = xikJNode) do
    begin
      Item := V.Items[0];
      CheckContainer(Item);
      V := ItemJNode(Item).Value;
    end;
    if V.Count = 0 then
    begin
      Put('null');
      Exit;
    end;
    if V.Count > 1 then
      Fail('SERE0023', 'serialize(): the json method cannot write a sequence of ' + IntToStr(V.Count) + ' items');
    Item := V.Items[0];
    if (Item.Kind = xikMap) or (Item.Kind = xikArray) then
      Open(Item)
    else if Item.Kind in LandrixXmlXPathFunctionItemKinds then
      Fail('SERE0021', 'serialize(): the json method cannot write a function item')
    else if Item.Kind = xikNode then
      PutNode(Item.Node)
    else if Item.Kind = xikBoolean then
    begin
      if ItemBoolean(Item) then
        Put('true')
      else
        Put('false');
    end
    else if (Item.Kind = xikDouble) or (Item.Kind = xikFloat) then
    begin
      if LandrixXmlDoubleIsNaN(ItemDouble(Item)) or LandrixXmlDoubleIsInfinite(ItemDouble(Item)) then
        PutSpecial(Item)
      else if Canonical then
        PutCanonical(Item)
      else
        Put(JsonDouble(ItemDouble(Item)));
    end
    else if IsNumeric(Item.Kind) then
    begin
      if Canonical then
        PutCanonical(Item)
      else
        Put(ItemString(Item));
    end
    { XPath 4.0: the xs:QName fn:null stands for null }
    else if Rules40 and (Item.Kind = xikQName) and (ItemQName(Item).LocalName = 'null') and
      (ItemQName(Item).NamespaceUri = LandrixXmlXPathFunctionNamespace) then
      Put('null')
    else
      PutString(ItemString(Item));
  end;

  { the parameters the method uses }
  procedure Setup;
  begin
    Indent := Props.Value('indent', 'no') = 'yes';
    AllowDuplicates := Props.Value('allow-duplicate-names', 'no') = 'yes';
    Rules40 := Props.Rules40;
    Canonical := Props.Canonical;
    Solidus := not Rules40 or (Props.Value('escape-solidus', 'yes') = 'yes');
    Lines := Rules40 and (Props.Value('json-lines', 'no') = 'yes');
    if Canonical then
    begin
      Indent := False;
      AllowDuplicates := False;
    end;
    NodeMethod := Props.Value('json-node-output-method', 'xml');
    { an encoding the method does not write was rejected by SerializeItems }
    Encoding := JsonOutputEncoding(Props.Value('encoding', 'UTF-8'));
    Normalize := NormalizationOf(Props, Form);
    SortCharacterMap(Props, CharMap);
    if Canonical then
      CharMap.HasMap := False;
  end;

begin
  Props := TXPathOutputProperties(AProps);
  Frames := nil;
  BufInit(Output, MaxBufOutput);
  Top := -1;
  Setup;
  PutValue(Values);
  while Top >= 0 do
  begin
    I := Frames[Top].Index;
    if I >= Frames[Top].Count then
    begin
      { the end of the innermost map or array }
      if Indent then
      begin
        if Frames[Top].OneLiner then
          BufChar(Output, ' ')
        else
        begin
          BufChar(Output, #10);
          Units(Top);
        end;
      end;
      if Frames[Top].IsMap then
        BufChar(Output, '}')
      else
        BufChar(Output, ']');
      Frames[Top].Keys := nil;
      Frames[Top].Values := nil;
      Frames[Top].Arr := nil;
      InitItem(Frames[Top].Holder, xikNone);
      Dec(Top);
      Continue;
    end;
    if I > 0 then
      BufChar(Output, ',');
    if Indent then
    begin
      if not Frames[Top].OneLiner then
      begin
        BufChar(Output, #10);
        Units(Top + 1);
      end
      else if I > 0 then
        BufChar(Output, ' ');
    end;
    Frames[Top].Index := I + 1;
    if Frames[Top].IsMap then
    begin
      PutString(ItemString(Frames[Top].Keys[I]));
      BufChar(Output, ':');
      if Indent and not Frames[Top].OneLiner then
        BufChar(Output, ' ');
      { a copy: opening a map or array may move Frames }
      V := Frames[Top].Values[I];
    end
    else
      V := ArrayMember(Frames[Top].Arr, I);
    PutValue(V);
  end;
  Result := BufText(Output);
end;
