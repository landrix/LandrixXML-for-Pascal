{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: text resources (the catalog of
  AddTextResource, fn:unparsed-text, fn:unparsed-text-lines,
  fn:unparsed-text-available and the decoding they share with the XSLT
  units) and JSON input (fn:parse-json, fn:json-doc: one tokenizer and
  parser without recursion). Included in the implementation section
  after LandrixXmlXPathMaps.inc. }

type
  { the encodings of text resources }
  TTextEncoding = (teUnknown, teUtf8, teUtf16, teUtf16LE, teUtf16BE, teLatin1, teUtf32, teUtf32LE, teUtf32BE);

  { UTF-8 text that grows by doubling: Data[1 .. Len] }
  TTextBuffer = record
    Data: TLandrixXmlUtf8;
    Len: Integer;
  end;

  { the option duplicates of parse-json and json-doc }
  TJsonDuplicates = (jdReject, jdUseFirst, jdUseLast);

  TJsonOptions = record
    Liberal: Boolean;
    Escape: Boolean;
    Duplicates: TJsonDuplicates;
    HasFallback: Boolean;
    Fallback: TLandrixXmlXPathItem;
  end;

const
  HexUpper: array[0..15] of AnsiChar = '0123456789ABCDEF';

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

{ room for N more bytes (twice the size, at most MaxInt bytes) }
procedure BufReserve(var B: TTextBuffer; N: Integer);
var
  Need, Size: Int64;
begin
  Need := Int64(B.Len) + N;
  if Need <= Length(B.Data) then
    Exit;
  if Need > MaxInt then
    TextTooLarge;
  Size := Int64(2) * Length(B.Data) + 64;
  if Size < Need then
    Size := Need;
  if Size > MaxInt then
    Size := MaxInt;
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
  taken as it is; otherwise the text is built once, byte by byte. }
function LandrixXmlXPathDecodeText(const Bytes, Encoding: TLandrixXmlUtf8; Given, Json: Boolean;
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

  { a decoded code point into the text; one that is no XML character is
    noted (Json: it goes in as well, for the JSON parser to reject or
    to handle as it handles its escape) }
  procedure Emit(Code: Cardinal);
  begin
    if not LandrixXmlIsXmlChar(Code) then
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
        if Counted > MaxInt then
          TextTooLarge;
      end
      else
        BufCodePoint(B, Code);
    end;
  end;

begin
  Text := '';
  Result := '';
  B.Data := '';
  B.Len := 0;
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
        { Json: characters that are no XML characters stay as they are }
        if not Bad and (Json or not NonXml) and not CheckOnly then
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
              Inc(I, 2);
              if (C < $DC00) or (C > $DFFF) then
                Bad := True
              else
                W := $10000 + ((W - $D800) shl 10) + (C - $DC00);
            end;
          end
          else if (W >= $DC00) and (W <= $DFFF) then
            Bad := True;
          if not Bad then
            Emit(W);
        end;
        if I < Len then
          Bad := True;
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
        end;
        if I < Len then
          Bad := True;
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

function UriResolvable(const S: TLandrixXmlUtf8): Boolean; forward;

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
  { kept values and evaluated variables may have read the resource; the
    node numbers stay, so the dynamic context does not change }
  ForgetValues;
end;

{ The text of the resource Href (unparsed-text, json-doc): '' or the
  error code (FOUT1170 for an invalid URI or one the catalog does not
  have, else that of LandrixXmlXPathDecodeText). The encoding: the
  resource's own, else Encoding if HasEncoding, else found. CheckOnly:
  the text is not made (unparsed-text-available). }
function TLandrixXmlXPathEvaluator.ReadText(const Href, Encoding: TLandrixXmlUtf8; HasEncoding, Json,
  CheckOnly: Boolean; out Text: TLandrixXmlUtf8): string;
var
  I: Integer;
begin
  Text := '';
  I := -1;
  if LandrixXmlXPathTextUriOk(Href) then
    I := TextResource(Href);
  if I < 0 then
    Result := 'FOUT1170'
  else if HasEncoding and (TextEncodingByName(Encoding) = teUnknown) then
    { the encoding argument is checked also when the resource has one }
    Result := 'FOUT1190'
  else if FTextEncodings[I] <> '' then
    Result := LandrixXmlXPathDecodeText(FTextBytes[I], FTextEncodings[I], True, Json, Text, CheckOnly)
  else
    Result := LandrixXmlXPathDecodeText(FTextBytes[I], Encoding, HasEncoding, Json, Text, CheckOnly);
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
  the URI as written (no base URI; nothing else is read). json-doc reads
  the resource before its options. }
function TLandrixXmlXPathEvaluator.CallTextFunction(Id: TLandrixXmlXPathFunctionId;
  const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Name, Code: string;
  Href, Text, Encoding: TLandrixXmlUtf8;
begin
  Result := LandrixXmlXPathEmpty;
  Name := LandrixXmlXPathFunctionName(Id) + '()';
  if Args[0].Count = 0 then
  begin
    if Id = xfnUnparsedTextAvailable then
      Result := BooleanSeq(False);
    Exit;
  end;
  Href := Args[0].Items[0].Text;
  if Id = xfnJsonDoc then
  begin
    Code := ReadText(Href, '', False, True, False, Text);
    if Code <> '' then
      FailText(Code, Name, Href);
    if High(Args) >= 1 then
      Result := ParseJson(Text, Args[1], Name)
    else
      Result := ParseJson(Text, LandrixXmlXPathEmpty, Name);
    Exit;
  end;
  Encoding := '';
  if High(Args) >= 1 then
    Encoding := Args[1].Items[0].Text;
  Code := ReadText(Href, Encoding, High(Args) >= 1, False, Id = xfnUnparsedTextAvailable, Text);
  if Id = xfnUnparsedTextAvailable then
    Result := BooleanSeq(Code = '')
  else if Code <> '' then
    FailText(Code, Name, Href)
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
  compared as the strings come out.
  liberal true() accepts what Saxon accepts beyond RFC 7159: a comma
  before the closing bracket or brace, numbers with a sign "+", leading
  zeros and an empty integer or fraction part ("01", "+1", ".5", "1.",
  not "."), an escape of any other character as the character itself,
  and unquoted keys (a letter, "_" or a non-ASCII character of an XML
  name below U+10000, then also digits, "-" and "."; not true, false and
  null). }
function TLandrixXmlXPathEvaluator.ParseJson(const Text: TLandrixXmlUtf8; const Options: TLandrixXmlXPathSequence;
  const Name: string): TLandrixXmlXPathSequence;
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
    else if O.HasFallback then
    begin
      E.Data := '';
      E.Len := 0;
      BufEscapeU(E, Code);
      Args := nil;
      SetLength(Args, 1);
      Args[0] := LandrixXmlXPathStringItem(BufText(E));
      R := CallFunctionItem(O.Fallback, Args);
      { the coerced function returns one xs:string }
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
    if (O.Duplicates = jdReject) and TMapBuilder(Builders[Depth - 1]).Get(Keys[Depth - 1], Old) then
      DuplicateKey;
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
    if Kind = 1 then
      Builders[Depth] := TArrayBuilder.Create(Self)
    else
      Builders[Depth] := TMapBuilder.Create(Self);
    Inc(Depth);
  end;

  { the innermost container closed: its value }
  function Pop: TLandrixXmlXPathSequence;
  var
    Item: TLandrixXmlXPathItem;
  begin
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
    if Kinds[Depth - 1] = 1 then
      TArrayBuilder(Builders[Depth - 1]).Add(Value)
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

  procedure ReadNumber;
  var
    Start, IntStart, IntDigits, FracDigits, ExpStart: Integer;
    D: TLandrixXmlDouble;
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
    { the value as a cast from xs:string gives it }
    if not LandrixXmlDoubleTryParse(Copy(Text, Start + 1, P - Start), D) then
      SyntaxError('an invalid number');
    Value := SingleSeq(DoubleItem(D));
  end;

  { The options of parse-json and json-doc (F&O 3.1 section 17.5.1): a
    value converted to its type by the function conversion rules
    (XPTY0004), duplicates first (FOJS0005 for a value it does not know),
    then liberal, escape and fallback; fallback with escape true() is
    FOJS0005. Other keys are ignored. }
  procedure ReadJsonOptions;
  var
    M: TMapValue;
    V: TLandrixXmlXPathSequence;
    Value: TLandrixXmlUtf8;
  begin
    O.Liberal := False;
    O.Escape := False;
    O.Duplicates := jdUseFirst;
    O.HasFallback := False;
    InitItem(O.Fallback, xikFunction);
    if Options.Count = 0 then
      Exit;
    CheckContainer(Options.Items[0]);
    M := ItemMap(Options.Items[0]);
    if M.Get(StringItem(xikString, 'duplicates'), V) then
    begin
      V := ConvertTo(V, OptionStringType, Name, False);
      Value := V.Items[0].Text;
      if Value = 'reject' then
        O.Duplicates := jdReject
      else if Value = 'use-first' then
        O.Duplicates := jdUseFirst
      else if Value = 'use-last' then
        O.Duplicates := jdUseLast
      else
        Fail('FOJS0005', Name + ': the option duplicates cannot be "' +
          LandrixXmlEscapeForMessage(Value, 60) + '"');
    end;
    if M.Get(StringItem(xikString, 'liberal'), V) then
      O.Liberal := ItemBoolean(ConvertTo(V, OptionBooleanType, Name, False).Items[0]);
    if M.Get(StringItem(xikString, 'escape'), V) then
      O.Escape := ItemBoolean(ConvertTo(V, OptionBooleanType, Name, False).Items[0]);
    if M.Get(StringItem(xikString, 'fallback'), V) then
    begin
      V := ConvertTo(V, ParsedType('function(xs:string) as xs:string'), Name, False);
      O.Fallback := V.Items[0];
      O.HasFallback := True;
    end;
    if O.Escape and O.HasFallback then
      Fail('FOJS0005', Name + ': the option fallback cannot be given with escape true()');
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
  Buf.Data := '';
  Buf.Len := 0;
  Done := False;
  try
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
          Value := SingleSeq(StringItem(xikString, ReadString));
        't':
          begin
            Keyword('true');
            Value := BooleanSeq(True);
          end;
        'f':
          begin
            Keyword('false');
            Value := BooleanSeq(False);
          end;
        'n':
          begin
            Keyword('null');
            Value := LandrixXmlXPathEmpty;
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
  finally
    for I := 0 to Depth - 1 do
      Builders[I].Free;
  end;
end;
