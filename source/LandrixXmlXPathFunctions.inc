{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the built-in functions, with the argument
  rules of XPath 2.0, or of XPath 3.1 as Saxon 12 applies them in the
  Saxon profile (string-join takes any atomic values), and the conversion
  of user function arguments.
  Included at the end of the implementation section. }

function TLandrixXmlXPathEvaluator.ConvertTo(const S: TLandrixXmlXPathSequence;
  const T: TLandrixXmlXPathSequenceType; const FunctionName: string; AsXPath20: Boolean): TLandrixXmlXPathSequence;
var
  I: Integer;
  Item: TLandrixXmlXPathItem;
  A: TLandrixXmlXPathSequence;
  Ok: Boolean;
begin
  { no "as": no conversion, any number of items }
  if not T.Declared then
  begin
    Result := S;
    Exit;
  end;
  if Xp40 and not AsXPath20 then
  begin
    Result := CoerceValue(S, T, FunctionName);
    Exit;
  end;
  if T.Kind = xtkAnyItem then
    Result := S
  else if T.Kind = xtkEmpty then
  begin
    if S.Count > 0 then
      Fail('XPTY0004', FunctionName + ': an empty sequence was expected, got ' + IntToStr(S.Count) + ' items');
    Result := S;
  end
  else if T.Kind = xtkNode then
  begin
    for I := 0 to S.Count - 1 do
      if S.Items[I].Kind <> xikNode then
        Fail('XPTY0004', FunctionName + ': a node was expected')
      else if not NodeMatches(S.Items[I].Node, T) then
        Fail('XPTY0004', FunctionName + ': the node does not match ' + LandrixXmlXPathSequenceTypeName(T));
    Result := S;
  end
  else if T.Kind = xtkFunction then
  begin
    { a function item of the arity (function coercion for a typed
      function test); the number of items first, so that a sequence of
      the wrong length is a type error of the declaration, not one of
      function coercion (as Saxon) }
    if (T.Occurrence = xocOne) and (S.Count <> 1) then
      Fail('XPTY0004', FunctionName + ': exactly one item was expected, got ' + IntToStr(S.Count))
    else if (T.Occurrence = xocOptional) and (S.Count > 1) then
      Fail('XPTY0004', FunctionName + ': at most one item was expected, got ' + IntToStr(S.Count));
    Result := S;
    { the items one match (MatchLeave): a map or array that several
      items share is read once }
    if S.Count > 1 then
      Inc(FMatchLevel);
    try
      for I := 0 to S.Count - 1 do
        if not (S.Items[I].Kind in LandrixXmlXPathFunctionItemKinds) then
          Fail('XPTY0004', FunctionName + ': ' + KindName(S.Items[I].Kind) + ' does not match ' +
            LandrixXmlXPathSequenceTypeName(T))
        else if (T.Parts <> nil) and (S.Items[I].Kind <> xikFunction) and
          (LandrixXmlXPathTypePartCount(T) <> 2) then
          raise ELandrixXmlXPathCoercionError.CreateXPath('XPTY0004', FunctionName + ': ' +
            KindName(S.Items[I].Kind) + ' (a function of arity 1) does not match ' +
            LandrixXmlXPathSequenceTypeName(T))
        else if (T.Parts <> nil) and (S.Items[I].Kind = xikFunction) and
          (ItemFunction(S.Items[I]).Arity <> LandrixXmlXPathTypePartCount(T) - 1) then
          raise ELandrixXmlXPathCoercionError.CreateXPath('XPTY0004', FunctionName + ': a function of arity ' +
            IntToStr(ItemFunction(S.Items[I]).Arity) + ' does not match ' + LandrixXmlXPathSequenceTypeName(T))
        else if T.Parts <> nil then
        begin
          Item := CoerceFunction(Self, S.Items[I], T);
          if Item.Payload <> S.Items[I].Payload then
          begin
            if Pointer(Result.Items) = Pointer(S.Items) then
              Result.Items := Copy(S.Items, 0, S.Count);
            Result.Items[I] := Item;
          end;
        end;
    finally
      if S.Count > 1 then
        MatchLeave;
    end;
  end
  else if T.Kind in [xtkMap, xtkArray] then
  begin
    { a map or array that matches, nothing converted: no atomization or
      promotion of keys, values or members (XPath 3.1 section 3.1.5.2);
      the items one match, as above }
    if S.Count > 1 then
      Inc(FMatchLevel);
    try
      for I := 0 to S.Count - 1 do
        if not ContainerMatches(Self, S.Items[I], T) then
          Fail('XPTY0004', FunctionName + ': ' + KindName(S.Items[I].Kind) + ' does not match ' +
            LandrixXmlXPathSequenceTypeName(T));
    finally
      if S.Count > 1 then
        MatchLeave;
    end;
    Result := S;
  end
  else
  begin
    { atomized first, as the arguments of the built-ins (OptAtom,
      CallStrArg): a function item is FOTY0013 (XPath 3.1 section
      3.1.5.2), also as the only item or one too many; Saxon reports
      XPTY0117 for one function item to an atomic parameter (of an
      inline function, or of an XSLT function such as key#2 called
      dynamically), and XPTY0004 when some built-ins' single-item
      argument has more items (string-length, not abs). Saxon
      difference: function-item-argument }
    { a list whose items all have the type (and could not be converted):
      as it is, so that a parameter with a type can take a list that
      grows without a copy (see EvalSequenceExpr) }
    if (S.Count > 1) and (T.Occurrence in [xocMany, xocOneOrMore]) and
      not (T.AtomicType in [xikNone, xikAnyAtomic, xikNumeric, xikNode] + LandrixXmlXPathFunctionItemKinds) then
    begin
      I := 0;
      while (I < S.Count) and (S.Items[I].Kind = T.AtomicType) do
        Inc(I);
      if I = S.Count then
      begin
        Result := S;
        Exit;
      end;
    end;
    A := Atomize(S);
    Result := LandrixXmlXPathEmpty;
    for I := 0 to A.Count - 1 do
    begin
      Item := A.Items[I];
      { no value has the type xs:NOTATION; an untypedAtomic would be cast
        to it (namespace-sensitive): XPTY0117 as for xs:QName below }
      if T.AtomicType = xikNone then
      begin
        if (Item.Kind = xikUntypedAtomic) and not AsXPath20 then
          Fail('XPTY0117', FunctionName + ': xs:untypedAtomic does not convert to xs:NOTATION');
        Fail('XPTY0004', FunctionName + ': ' + KindName(Item.Kind) + ' does not match xs:NOTATION');
      end;
      { an untypedAtomic does not become a QName (namespace-sensitive):
        XPath 3.1 has an error code of its own for it }
      if (Item.Kind = xikUntypedAtomic) and (T.AtomicType = xikQName) and not AsXPath20 then
        Fail('XPTY0117', FunctionName + ': xs:untypedAtomic does not convert to xs:QName');
      { an untypedAtomic to a numeric type is cast to xs:double (XPath 3.1
        section 3.1.5.2), not by the rules of the xs:numeric cast (which
        takes no "+INF"): format-number(xs:untypedAtomic('+INF'), '0'); Saxon
        does so where a static call binds the argument. Saxon difference:
        untyped-numeric-argument }
      if (Item.Kind = xikUntypedAtomic) and (T.AtomicType = xikNumeric) then
        Item := CastTo(Item, xikDouble, AsXPath20)
      else if (Item.Kind = xikUntypedAtomic) and (T.AtomicType <> xikAnyAtomic) and (T.AtomicType <> xikUntypedAtomic) then
        Item := CastTo(Item, T.AtomicType, AsXPath20)
      else
      begin
        { promotions: integer and decimal to float and double, float to
          double, anyURI to string }
        Ok := True;
        case T.AtomicType of
          xikAnyAtomic: ;
          xikString:
            if Item.Kind = xikAnyUri then
              Item := StringItem(xikString, Item.Text)
            else
              Ok := AtomicKindMatches(Item.Kind, xikString);
          xikUntypedAtomic: Ok := Item.Kind = xikUntypedAtomic;
          xikBoolean: Ok := Item.Kind = xikBoolean;
          xikNumeric: Ok := IsNumeric(Item.Kind);
          xikDecimal: Ok := AtomicKindMatches(Item.Kind, xikDecimal);
          xikInteger: Ok := AtomicKindMatches(Item.Kind, xikInteger);
          xikDouble:
            if BasicKind(Item.Kind) in [xikInteger, xikDecimal, xikFloat] then
              Item := DoubleItem(ToDouble(Item))
            else
              Ok := Item.Kind = xikDouble;
          xikFloat:
            if BasicKind(Item.Kind) in [xikInteger, xikDecimal] then
              Item := FloatItem(LandrixXmlDoubleFloatFromDecimal(ItemDecimal(Item)))
            else
              Ok := Item.Kind = xikFloat;
          xikDate: Ok := Item.Kind = xikDate;
          xikDateTime: Ok := AtomicKindMatches(Item.Kind, xikDateTime);
          xikTime: Ok := Item.Kind = xikTime;
          xikAnyUri: Ok := Item.Kind = xikAnyUri;
          xikNonPositiveInteger .. xikPositiveInteger, xikNormalizedString .. xikENTITY,
          xikDuration, xikYearMonthDuration, xikDayTimeDuration, xikGYearMonth .. xikGMonth, xikHexBinary,
          xikBase64Binary, xikQName, xikDateTimeStamp:
            Ok := AtomicKindMatches(Item.Kind, T.AtomicType);
        else
          Ok := False;
        end;
        if not Ok then
          Fail('XPTY0004', FunctionName + ': ' + KindName(Item.Kind) + ' does not match ' +
            LandrixXmlXPathAtomicTypeName(T.AtomicType));
      end;
      LandrixXmlXPathAppend(Result, Item);
    end;
  end;
  case T.Occurrence of
    xocOne:
      if Result.Count <> 1 then
        Fail('XPTY0004', FunctionName + ': exactly one item was expected, got ' + IntToStr(Result.Count));
    xocOptional:
      if Result.Count > 1 then
        Fail('XPTY0004', FunctionName + ': at most one item was expected, got ' + IntToStr(Result.Count));
    xocOneOrMore:
      if Result.Count = 0 then
        Fail('XPTY0004', FunctionName + ': at least one item was expected');
  else
    { any number }
  end;
end;

{ years-from-duration() ... seconds-from-duration(): the component of
  the canonical form, with the duration's sign }
function DurationComponent(const D: TLandrixXmlXPathItem; Id: TLandrixXmlXPathFunctionId): TLandrixXmlXPathItem;
var
  M, Whole, V: Int64;
  Abs: TLandrixXmlDecimal;
  Negative: Boolean;
begin
  M := ItemMonths(D);
  Negative := (M < 0) or (LandrixXmlDecimalSign(ItemSeconds(D)) < 0);
  if M < 0 then
    M := -M;
  Abs := LandrixXmlDecimalAbs(ItemSeconds(D));
  if not LandrixXmlDecimalTryToInt64(LandrixXmlDecimalRound(Abs, 0, xdrDown), Whole) then
    Whole := 0;
  if Id = xfnSecondsFromDuration then
  begin
    Abs := LandrixXmlDecimalSubtract(Abs, LandrixXmlDecimalFromInt64(Whole - Whole mod 60));
    if Negative then
      Abs := LandrixXmlDecimalNegate(Abs);
    Result := DecimalItem(Abs);
    Exit;
  end;
  case Id of
    xfnYearsFromDuration: V := M div 12;
    xfnMonthsFromDuration: V := M mod 12;
    xfnDaysFromDuration: V := Whole div 86400;
    xfnHoursFromDuration: V := Whole mod 86400 div 3600;
  else
    V := Whole mod 3600 div 60;
  end;
  if Negative then
    V := -V;
  Result := IntegerItemOf(V);
end;

{ year-from-dateTime() ... seconds-from-time(): a component of the value
  as it is written (no time zone applied); the seconds with all their
  fraction digits (F&O 3.1 sections 9.5.6 and 9.5.14). Saxon difference:
  seconds-component }
function DateComponent(const V: TLandrixXmlXPathItem; Id: TLandrixXmlXPathFunctionId): TLandrixXmlXPathItem;
var
  D: TLandrixXmlXsdDateTime;
begin
  D := ItemDateTime(V);
  case Id of
    xfnYearFromDateTime, xfnYearFromDate: Result := IntegerItemOf(D.Year);
    xfnMonthFromDateTime, xfnMonthFromDate: Result := IntegerItemOf(D.Month);
    xfnDayFromDateTime, xfnDayFromDate: Result := IntegerItemOf(D.Day);
    xfnHoursFromDateTime, xfnHoursFromTime: Result := IntegerItemOf(D.Hour);
    xfnMinutesFromDateTime, xfnMinutesFromTime: Result := IntegerItemOf(D.Minute);
  else
    Result := DecimalItem(D.Second);
  end;
end;

{ A double argument rounded as fn:round does, for positions. }
function RoundedDouble(const D: TLandrixXmlDouble): TLandrixXmlDouble;
begin
  Result := LandrixXmlDoubleRound(D, 0, xdrHalfCeiling);
end;

{ C or the next sibling after it that fn:deep-equal compares (comments and
  processing instructions are skipped); -1 if none. }
function NextCompared(Tree: TLandrixXmlXPathTree; C: Integer): Integer;
begin
  Result := C;
  while (Result >= 0) and (Tree.Kind[Result] in [xnkComment, xnkProcessingInstruction]) do
    Result := Tree.NextSibling[Result];
end;

{ fn:deep-equal of two nodes without their children: the same kind, the
  same expanded name (elements, attributes, processing instructions),
  for elements the same attributes in any order, for the other nodes
  but documents the same string value (an attribute's typed value is
  untypedAtomic). Coll: the collation of the values. }
function ShallowEqual(TX: TLandrixXmlXPathTree; P: Integer; TY: TLandrixXmlXPathTree; Q: Integer;
  Coll: TLandrixXmlXPathCollation): Boolean;
var
  I, J: Integer;
  Same: Boolean;

  function SameText(const X, Y: TLandrixXmlUtf8): Boolean;
  begin
    if Coll <> xclCodepoint then
      Result := LandrixXmlXPathFoldCase(X, Coll) = LandrixXmlXPathFoldCase(Y, Coll)
    else
      Result := X = Y;
  end;

begin
  Result := False;
  if TX.Kind[P] <> TY.Kind[Q] then
    Exit;
  if TX.Kind[P] in [xnkElement, xnkAttribute, xnkProcessingInstruction] then
    if (TX.LocalNameUtf8(P) <> TY.LocalNameUtf8(Q)) or (TX.NamespaceUriUtf8(P) <> TY.NamespaceUriUtf8(Q)) then
      Exit;
  case TX.Kind[P] of
    xnkDocument:
      Result := True;
    xnkElement:
      begin
        if TX.AttributeCount[P] <> TY.AttributeCount[Q] then
          Exit;
        for I := P + 1 to P + TX.AttributeCount[P] do
        begin
          Same := False;
          for J := Q + 1 to Q + TY.AttributeCount[Q] do
            if (TX.LocalNameUtf8(I) = TY.LocalNameUtf8(J)) and (TX.NamespaceUriUtf8(I) = TY.NamespaceUriUtf8(J)) then
            begin
              Same := SameText(TX.ValueUtf8(I), TY.ValueUtf8(J));
              Break;
            end;
          if not Same then
            Exit;
        end;
        Result := True;
      end;
  else
    Result := SameText(TX.ValueUtf8(P), TY.ValueUtf8(Q));
  end;
end;

{ --- URIs ------------------------------------------------------------------ }

type
  { The parts of a URI reference (RFC 3986 appendix B); Has* tells an
    empty part from a missing one. }
  TUriParts = record
    Scheme, Authority, Path, Query, Fragment: TLandrixXmlUtf8;
    HasScheme, HasAuthority, HasQuery, HasFragment: Boolean;
  end;

const
  HexDigitsUpper: array[0..15] of AnsiChar = '0123456789ABCDEF';

{ S with every byte percent-encoded that is not ASCII or not in Keep
  (the bytes of a character beyond ASCII are always encoded). }
function PercentEncode(const S: TLandrixXmlUtf8; const Keep: TSysCharSet): TLandrixXmlUtf8;
var
  I, N: Integer;
  B: Byte;
begin
  N := 0;
  for I := 1 to Length(S) do
    if (Ord(S[I]) < $80) and (AnsiChar(S[I]) in Keep) then
      Inc(N)
    else
      Inc(N, 3);
  Result := '';
  SetLength(Result, N);
  N := 0;
  for I := 1 to Length(S) do
  begin
    B := Ord(S[I]);
    if (B < $80) and (AnsiChar(S[I]) in Keep) then
    begin
      Inc(N);
      Result[N] := S[I];
    end
    else
    begin
      Result[N + 1] := '%';
      Result[N + 2] := HexDigitsUpper[B shr 4];
      Result[N + 3] := HexDigitsUpper[B and 15];
      Inc(N, 3);
    end;
  end;
end;

function SplitUri(const S: TLandrixXmlUtf8): TUriParts;
var
  I, P: Integer;
begin
  Result.Scheme := '';
  Result.Authority := '';
  Result.Path := '';
  Result.Query := '';
  Result.Fragment := '';
  Result.HasScheme := False;
  Result.HasAuthority := False;
  Result.HasQuery := False;
  Result.HasFragment := False;
  P := 1;
  { a scheme: up to a ":" before any "/", "?" or "#", not empty }
  for I := 1 to Length(S) do
    if S[I] in ['/', '?', '#'] then
      Break
    else if S[I] = ':' then
    begin
      if I > 1 then
      begin
        Result.Scheme := Copy(S, 1, I - 1);
        Result.HasScheme := True;
        P := I + 1;
      end;
      Break;
    end;
  if Copy(S, P, 2) = '//' then
  begin
    I := P + 2;
    while (I <= Length(S)) and not (S[I] in ['/', '?', '#']) do
      Inc(I);
    Result.Authority := Copy(S, P + 2, I - P - 2);
    Result.HasAuthority := True;
    P := I;
  end;
  I := P;
  while (I <= Length(S)) and not (S[I] in ['?', '#']) do
    Inc(I);
  Result.Path := Copy(S, P, I - P);
  if (I <= Length(S)) and (S[I] = '?') then
  begin
    P := I + 1;
    I := P;
    while (I <= Length(S)) and (S[I] <> '#') do
      Inc(I);
    Result.Query := Copy(S, P, I - P);
    Result.HasQuery := True;
  end;
  if I <= Length(S) then
  begin
    Result.Fragment := Copy(S, I + 1, MaxInt);
    Result.HasFragment := True;
  end;
end;

{ Removes the last segment and its "/" from the first W bytes of Output
  (RFC 3986 5.2.4). }
procedure DropLastSegment(const Output: TLandrixXmlUtf8; var W: Integer);
begin
  while (W > 0) and (Output[W] <> '/') do
    Dec(W);
  if W > 0 then
    Dec(W);
end;

{ RFC 3986 5.2.4: "." and ".." segments removed. Works with a read
  position in Path and a write position in Result, so a long path takes
  linear time. }
function RemoveDotSegments(const Path: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  N, P, W, I: Integer;

  { the input from P starts with S }
  function At(const S: TLandrixXmlUtf8): Boolean;
  begin
    Result := (N - P + 1 >= Length(S)) and (Copy(Path, P, Length(S)) = S);
  end;

  { the input from P is exactly S }
  function Rest(const S: TLandrixXmlUtf8): Boolean;
  begin
    Result := (N - P + 1 = Length(S)) and At(S);
  end;

  { a loop, not Move: FPC 3.2.4 on aarch64-darwin notes that it cannot
    inline Move in a nested routine }
  procedure Append(From, Count: Integer);
  var
    K: Integer;
  begin
    for K := 0 to Count - 1 do
      Result[W + 1 + K] := Path[From + K];
    Inc(W, Count);
  end;

begin
  N := Length(Path);
  Result := '';
  if N = 0 then
    Exit;
  SetLength(Result, N);
  P := 1;
  W := 0;
  while P <= N do
    if At('../') then
      Inc(P, 3)
    else if At('./') then
      Inc(P, 2)
    else if At('/./') then
      Inc(P, 2)
    else if Rest('/.') then
    begin
      { the input becomes "/", which is appended next }
      Append(P, 1);
      P := N + 1;
    end
    else if At('/../') then
    begin
      Inc(P, 3);
      DropLastSegment(Result, W);
    end
    else if Rest('/..') then
    begin
      DropLastSegment(Result, W);
      Append(P, 1);
      P := N + 1;
    end
    else if Rest('.') or Rest('..') then
      P := N + 1
    else
    begin
      { the first segment with its leading "/" }
      I := P + 1;
      while (I <= N) and (Path[I] <> '/') do
        Inc(I);
      Append(P, I - P);
      P := I;
    end;
  SetLength(Result, W);
end;

{ An IPv4 address of RFC 3986 3.2.2: four decimal octets 0 to 255
  (leading zeros accepted, as by Saxon). }
function IPv4Valid(const S: TLandrixXmlUtf8): Boolean;
var
  I, Start, Parts, V: Integer;
begin
  Result := False;
  Parts := 0;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = '.') then
    begin
      if (I = Start) or (I - Start > 3) then
        Exit;
      V := 0;
      while Start < I do
      begin
        if not (S[Start] in ['0'..'9']) then
          Exit;
        V := V * 10 + Ord(S[Start]) - Ord('0');
        Inc(Start);
      end;
      if V > 255 then
        Exit;
      Inc(Parts);
      Start := I + 1;
    end;
  Result := Parts = 4;
end;

{ Groups of one to four hex digits separated by ":" (none if S is
  empty); the last may be an IPv4 address if V4Last (two groups). }
function HexGroups(const S: TLandrixXmlUtf8; V4Last: Boolean; out Count: Integer): Boolean;
var
  I, J, Start: Integer;
  G: TLandrixXmlUtf8;
begin
  Count := 0;
  Result := True;
  if S = '' then
    Exit;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = ':') then
    begin
      G := Copy(S, Start, I - Start);
      if (I > Length(S)) and V4Last and ContainsByte(G, '.') then
      begin
        if not IPv4Valid(G) then
          Result := False;
        Inc(Count, 2);
      end
      else
      begin
        if (G = '') or (Length(G) > 4) then
          Result := False;
        for J := 1 to Length(G) do
          if not (G[J] in ['0'..'9', 'A'..'F', 'a'..'f']) then
            Result := False;
        Inc(Count);
      end;
      Start := I + 1;
    end;
end;

{ An IPv6 address of RFC 3986 3.2.2 (eight groups, or fewer around one
  "::"). }
function IPv6Valid(const S: TLandrixXmlUtf8): Boolean;
var
  I, P, L, R: Integer;
begin
  P := 0;
  for I := 1 to Length(S) - 1 do
    if (S[I] = ':') and (S[I + 1] = ':') then
    begin
      P := I;
      Break;
    end;
  if P = 0 then
    Result := HexGroups(S, True, L) and (L = 8)
  else
    Result := HexGroups(Copy(S, 1, P - 1), False, L) and HexGroups(Copy(S, P + 2, MaxInt), True, R) and
      (L + R <= 7);
end;

{ An authority: no "[" or "]" in the user information (up to the last
  "@"); in the host "[" only to start an IPv6 literal (as Saxon: no
  IPvFuture), then an optional ":" port of digits. }
function AuthorityValid(const A: TLandrixXmlUtf8): Boolean;
var
  I, Start: Integer;
  Host: TLandrixXmlUtf8;
begin
  Start := 1;
  for I := 1 to Length(A) do
    if A[I] = '@' then
      Start := I + 1;
  if ContainsByte(Copy(A, 1, Start - 1), '[') or ContainsByte(Copy(A, 1, Start - 1), ']') then
  begin
    Result := False;
    Exit;
  end;
  Host := Copy(A, Start, MaxInt);
  if (Host <> '') and (Host[1] = '[') then
  begin
    { a server authority: no "@" in its user information (Saxon accepts
      a@b@c only as a registry name) }
    if ContainsByte(Copy(A, 1, Start - 2), '@') then
    begin
      Result := False;
      Exit;
    end;
    I := 2;
    while (I <= Length(Host)) and (Host[I] <> ']') do
      Inc(I);
    Result := (I <= Length(Host)) and IPv6Valid(Copy(Host, 2, I - 2));
    if not Result then
      Exit;
    Inc(I);
    if I <= Length(Host) then
    begin
      Result := Host[I] = ':';
      for I := I + 1 to Length(Host) do
        if not (Host[I] in ['0'..'9']) then
          Result := False;
    end;
  end
  else
    Result := not ContainsByte(Host, '[') and not ContainsByte(Host, ']');
end;

{ True if S holds a C1 control character (U+0080..U+009F) or a Unicode
  space separator (U+00A0, U+1680, U+2000..U+200A, U+2028, U+2029,
  U+202F, U+205F, U+3000), which Saxon does not resolve. }
function HasUnicodeSpaceOrControl(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(S) - 1 do
    if LandrixXmlUnicodeSpaceAt(S, I) > 0 then
      Exit;
  Result := False;
end;

{ True if S can be resolved (beyond the xs:anyURI rules, as Saxon):
  at most one "#", no character RFC 3986 has no place for (a space is
  accepted, as by Saxon) nor C1 controls or Unicode spaces, no "[" or
  "]" in a hierarchical path, a valid host. }
function UriResolvable(const S: TLandrixXmlUtf8): Boolean;
var
  I, Hashes: Integer;
  U: TUriParts;
begin
  Result := False;
  Hashes := 0;
  for I := 1 to Length(S) do
    if S[I] = '#' then
      Inc(Hashes)
    else if (Ord(S[I]) < 32) or (Ord(S[I]) = 127) or (S[I] in ['<', '>', '"', '{', '}', '|', '\', '^', '`']) then
      Exit;
  if (Hashes > 1) or HasUnicodeSpaceOrControl(S) then
    Exit;
  U := SplitUri(S);
  { the opaque part of an absolute URI such as x:[a] may hold them }
  if U.HasScheme and not U.HasAuthority and (Copy(U.Path, 1, 1) <> '/') then
    Result := True
  else
    Result := not ContainsByte(U.Path, '[') and not ContainsByte(U.Path, ']') and
      (not U.HasAuthority or AuthorityValid(U.Authority));
end;

{ True if S names a collection Saxon would look for (fn:collection),
  False for FODC0004: Saxon percent-encodes spaces, Unicode spaces and the
  characters RFC 3986 has no place for first, so only the structure
  counts: valid escapes, no other C0 control character than TAB, LF and
  CR, at most one "#", a scheme that is not empty and is followed by more
  than a fragment, an authority that is not empty or has something after
  it, a valid host (a port after an IPv6 literal below 2^31), no "[" or
  "]" in a hierarchical path. }
function CollectionUriValid(const S: TLandrixXmlUtf8): Boolean;
var
  I, Hashes: Integer;
  U: TUriParts;
  Port: TLandrixXmlUtf8;
begin
  Result := False;
  if not AnyUriValid(S) or (Copy(S, 1, 1) = ':') then
    Exit;
  Hashes := 0;
  for I := 1 to Length(S) do
    if S[I] = '#' then
      Inc(Hashes)
    else if (Ord(S[I]) < 32) and not (S[I] in [#9, #10, #13]) then
      Exit;
  if Hashes > 1 then
    Exit;
  U := SplitUri(S);
  if U.HasScheme and not U.HasAuthority and (U.Path = '') and not U.HasQuery then
    Exit;
  if U.HasAuthority and (U.Authority = '') and (U.Path = '') and not U.HasQuery and not U.HasFragment then
    Exit;
  if U.HasScheme and not U.HasAuthority and (Copy(U.Path, 1, 1) <> '/') then
    Result := True
  else
    Result := not ContainsByte(U.Path, '[') and not ContainsByte(U.Path, ']') and
      (not U.HasAuthority or (U.Authority = '') or AuthorityValid(U.Authority));
  { the port after an IPv6 literal must fit into 32 bits (Java's server
    authority; other hosts fall back to a registry authority) }
  if Result and U.HasAuthority then
  begin
    I := Length(U.Authority);
    while (I > 0) and (U.Authority[I] <> ']') do
      Dec(I);
    if (I > 0) and (Copy(U.Authority, I + 1, 1) = ':') then
    begin
      Port := Copy(U.Authority, I + 2, MaxInt);
      while (Length(Port) > 1) and (Port[1] = '0') do
        Delete(Port, 1, 1);
      Result := (Length(Port) < 10) or ((Length(Port) = 10) and (Port <= '2147483647'));
    end;
  end;
end;

{ RFC 3986 5.2.2 (strict) and 5.3: Relative resolved against Base. }
function ResolveUriReference(const Relative, Base: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  R, B, T: TUriParts;
  I: Integer;
begin
  R := SplitUri(Relative);
  B := SplitUri(Base);
  T := R;
  if R.HasScheme then
    T.Path := RemoveDotSegments(R.Path)
  else
  begin
    T.Scheme := B.Scheme;
    T.HasScheme := B.HasScheme;
    if R.HasAuthority then
      T.Path := RemoveDotSegments(R.Path)
    else
    begin
      T.Authority := B.Authority;
      T.HasAuthority := B.HasAuthority;
      if R.Path = '' then
      begin
        T.Path := B.Path;
        if not R.HasQuery then
        begin
          T.Query := B.Query;
          T.HasQuery := B.HasQuery;
        end;
      end
      else if R.Path[1] = '/' then
        T.Path := RemoveDotSegments(R.Path)
      else if B.HasAuthority and (B.Path = '') then
        { 5.2.3: the merge with an empty base path }
        T.Path := RemoveDotSegments('/' + R.Path)
      else
      begin
        I := Length(B.Path);
        while (I > 0) and (B.Path[I] <> '/') do
          Dec(I);
        T.Path := RemoveDotSegments(Copy(B.Path, 1, I) + R.Path);
      end;
    end;
  end;
  Result := '';
  if T.HasScheme then
    Result := T.Scheme + ':';
  if T.HasAuthority then
    Result := Result + '//' + T.Authority;
  Result := Result + T.Path;
  if T.HasQuery then
    Result := Result + '?' + T.Query;
  if T.HasFragment then
    Result := Result + '#' + T.Fragment;
end;

{ The URI doc() and the text functions look for: a relative Href against
  the static base URI Base if that is absolute and hierarchical (F&O 3.1
  14.6 and 14.8), else, and an invalid Href, as written }
function HrefAgainst(const Href, Base: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  B: TUriParts;
begin
  Result := Href;
  if (Base = '') or SplitUri(Href).HasScheme or not UriResolvable(Href) or not UriResolvable(Base) then
    Exit;
  B := SplitUri(Base);
  if B.HasScheme and (B.HasAuthority or (Copy(B.Path, 1, 1) = '/')) then
    Result := ResolveUriReference(Href, Base);
end;

{ Relative resolved against Base when both are relative paths (no
  scheme, no authority, not from the root), as java.net.URI does: the
  base path up to its last "/" and Relative's path, "." and empty
  segments dropped, ".." dropping the segment before it while there is
  one (a leading ".." stays, the path never starts at the root), "./"
  before a first segment with ":", then Relative's query and fragment. }
function ResolveRelativePath(const Relative, Base: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  R: TUriParts;
  Path, Seg: TLandrixXmlUtf8;
  Segs: TLandrixXmlUtf8Array;
  I, Start, N: Integer;
  Dir: Boolean;
begin
  Segs := nil;
  R := SplitUri(Relative);
  Path := SplitUri(Base).Path;
  I := Length(Path);
  while (I > 0) and (Path[I] <> '/') do
    Dec(I);
  Path := Copy(Path, 1, I) + R.Path;
  { the segments; Dir: the path ends with "/" (also after "." or "..") }
  N := 0;
  Dir := False;
  Start := 1;
  for I := 1 to Length(Path) + 1 do
    if (I > Length(Path)) or (Path[I] = '/') then
    begin
      Seg := Copy(Path, Start, I - Start);
      Start := I + 1;
      if (Seg = '.') or ((Seg = '') and (I > Length(Path))) then
        Dir := True
      else if Seg = '' then
        { an empty segment is dropped }
      else if (Seg = '..') and (N > 0) and (Segs[N - 1] <> '..') then
      begin
        Dec(N);
        Dir := True;
      end
      else
      begin
        if N >= Integer(Length(Segs)) then
          SetLength(Segs, 2 * N + 4);
        Segs[N] := Seg;
        Inc(N);
        Dir := False;
      end;
    end;
  Result := '';
  for I := 0 to N - 1 do
  begin
    if I > 0 then
      Result := Result + '/';
    Result := Result + Segs[I];
  end;
  if Dir and (N > 0) then
    Result := Result + '/';
  { a first segment with ":" would read as a scheme }
  if (N > 0) and ContainsByte(Segs[0], ':') then
    Result := './' + Result;
  if R.HasQuery then
    Result := Result + '?' + R.Query;
  if R.HasFragment then
    Result := Result + '#' + R.Fragment;
end;

{ The base URI of node Node of Tree (fn:base-uri), False for none, as
  Saxon computes it: from the document's BaseUri inwards, each xml:base
  resolved (RFC 3986, as resolve-uri; a relative path against a relative
  path as java.net.URI, ResolveRelativePath, as Saxon does for a
  document without a system ID) against the base URI of its parent; an
  empty one keeps the parent's. A value that is no valid URI reference (white space, a bad
  escape, two "#") is taken with its white space collapsed and stays an
  invalid base for the elements below it; an absolute one, and a
  relative one whose parent base is invalid or absolute but not
  hierarchical, are taken as they are. Other nodes than elements and the
  document node take their parent's. }
function NodeBaseUri(Tree: TLandrixXmlXPathTree; Node: Integer; out Uri: TLandrixXmlUtf8): Boolean;
var
  Bases: TLandrixXmlUtf8Array;
  N, I, J: Integer;
  V: TLandrixXmlUtf8;
  Valid: Boolean;
  U: TUriParts;

  { as java.net.URI: also not an empty authority with nothing after it
    ("//", "http://") nor a scheme with nothing but a fragment after it
    ("http:", "http:#f") }
  function UriValid(const S: TLandrixXmlUtf8): Boolean;
  var
    P: TUriParts;
  begin
    P := SplitUri(S);
    Result := AnyUriValid(S) and UriResolvable(S) and not ContainsByte(S, ' ') and
      not (P.HasAuthority and (P.Authority = '') and (P.Path = '') and not P.HasQuery and not P.HasFragment) and
      not (P.HasScheme and not P.HasAuthority and (P.Path = '') and not P.HasQuery);
  end;

begin
  Bases := nil;
  N := Node;
  if Tree.Kind[N] in [xnkAttribute, xnkText, xnkComment, xnkProcessingInstruction] then
    N := Tree.Parent[N];
  { the xml:base values from the node outwards }
  while N >= 0 do
  begin
    for I := N + 1 to N + Tree.AttributeCount[N] do
      if (Tree.LocalNameUtf8(I) = 'base') and (Tree.NamespaceUriUtf8(I) = LandrixXmlNamespaceXml) then
      begin
        J := Integer(Length(Bases));
        SetLength(Bases, J + 1);
        Bases[J] := Tree.ValueUtf8(I);
        Break;
      end;
    N := Tree.Parent[N];
  end;
  Uri := Tree.BaseUri;
  Result := Uri <> '';
  Valid := UriValid(Uri);
  for J := Integer(High(Bases)) downto 0 do
  begin
    V := Bases[J];
    { an empty value keeps a valid parent base; under an invalid one it
      is '', as in Saxon }
    if Result and Valid and (V = '') then
      Continue;
    U := SplitUri(Uri);
    if not UriValid(V) then
    begin
      Uri := NormalizeSpace(V);
      Valid := False;
    end
    else
    begin
      if not Result and not SplitUri(V).HasScheme and not SplitUri(V).HasAuthority and
        (Copy(V, 1, 1) <> '/') and (SplitUri(V).Path <> '') then
        { the outermost value without a document base: normalised as
          against an empty base, as Saxon does }
        Uri := ResolveRelativePath(V, '')
      else if SplitUri(V).HasScheme or not Result or not Valid or
        (U.HasScheme and not U.HasAuthority and (Copy(U.Path, 1, 1) <> '/')) then
        Uri := V
      else if not U.HasScheme and not U.HasAuthority and (Copy(U.Path, 1, 1) <> '/') and
        not SplitUri(V).HasAuthority and (Copy(V, 1, 1) <> '/') and (SplitUri(V).Path <> '') then
        Uri := ResolveRelativePath(V, Uri)
      else
        Uri := ResolveUriReference(V, Uri);
      Valid := True;
    end;
    Result := True;
  end;
end;

{ fn:lang: Lang equals Test or starts with Test and "-", ignoring case.
  XPath 2.0: the caseless default match of Unicode, approximated per
  character by lower(upper(...)) with the full mappings, applied twice
  (ss for the sharp s and for the capital sharp s); the dotless i stays,
  as in case folding. Saxon: Java's equalsIgnoreCase, character by character with
  the simple mappings: the same upper case, or the same lower case of the
  upper case (a full mapping of several characters keeps the character,
  U+0130 lowers to i). The case tables are Saxon's upper-case and
  lower-case, which leave Cherokee and Georgian Mtavruli unchanged: those
  pairs do not match in either profile. }
function LangMatches(const Lang, Test: TLandrixXmlUtf8; Xp20: Boolean): Boolean;
var
  L, T, One: TLandrixXmlCodePoints;
  I: Integer;

  function Simple(C: Integer; Upper: Boolean): Integer;
  var
    M: TLandrixXmlCodePoints;
  begin
    M := nil;
    Result := C;
    if (C = $130) and not Upper then
      Result := Ord('i')
    else
    begin
      SetLength(One, 1);
      One[0] := C;
      M := LandrixXmlUtf8ToCodePoints(MapCase(LandrixXmlCodePointsToUtf8(One, 0, 1), Upper));
      if Integer(Length(M)) = 1 then
        Result := M[0];
    end;
  end;

  function Folded(const S: TLandrixXmlUtf8): TLandrixXmlCodePoints;
  var
    C: TLandrixXmlCodePoints;
    K: Integer;
    R: TLandrixXmlUtf8;
  begin
    C := LandrixXmlUtf8ToCodePoints(S);
    R := '';
    for K := 0 to Integer(Length(C)) - 1 do
      if C[K] = $131 then
        R := R + LandrixXmlCodePointsToUtf8(C, K, K + 1)
      else
        R := R + MapCase(MapCase(MapCase(MapCase(LandrixXmlCodePointsToUtf8(C, K, K + 1), True), False), True),
          False);
    Result := LandrixXmlUtf8ToCodePoints(R);
  end;

begin
  One := nil;
  if Xp20 then
  begin
    L := Folded(Lang);
    T := Folded(Test);
  end
  else
  begin
    L := LandrixXmlUtf8ToCodePoints(Lang);
    T := LandrixXmlUtf8ToCodePoints(Test);
  end;
  Result := False;
  if (Integer(Length(L)) < Integer(Length(T))) or
    ((Integer(Length(L)) > Integer(Length(T))) and (L[Integer(Length(T))] <> Ord('-'))) then
    Exit;
  for I := 0 to Integer(Length(T)) - 1 do
    if (L[I] <> T[I]) and (Xp20 or ((Simple(L[I], True) <> Simple(T[I], True)) and
      (Simple(Simple(L[I], True), False) <> Simple(Simple(T[I], True), False)))) then
      Exit;
  Result := True;
end;

{ True if position P (an integer) is >= Start and < Stop (doubles; NaN never). }
function InRange(P: Integer; const Start, Stop: TLandrixXmlDouble; HasStop: Boolean): Boolean;
var
  DP: TLandrixXmlDouble;
  C: Integer;
begin
  DP := LandrixXmlDoubleFromInt64(P);
  C := LandrixXmlDoubleCompare(DP, Start);
  Result := (C <> LandrixXmlDoubleUnordered) and (C >= 0);
  if Result and HasStop then
  begin
    C := LandrixXmlDoubleCompare(DP, Stop);
    Result := (C <> LandrixXmlDoubleUnordered) and (C < 0);
  end;
end;

{ XPath 4.0: the calendar S with its prefix, if it has one, resolved by the
  static namespaces of Expr, as a URI-qualified name }
function CalendarName40(const S: TLandrixXmlUtf8; Expr: TLandrixXmlXPathCode): TLandrixXmlUtf8;
var
  Prefix, Local, Uri: TLandrixXmlUtf8;
begin
  Result := Trimmed(S);
  if (Copy(Result, 1, 2) = 'Q{') or not ContainsByte(Result, ':') then
    Exit;
  Uri := '';
  if not SplitQName(Result, Prefix, Local) or not Expr.LookupNamespace(Prefix, Uri) then
    Fail('FOFD1340', 'the calendar "' + LandrixXmlEscapeForMessage(S, 60) + '" is not a valid name');
  Result := 'Q{' + Uri + '}' + Local;
end;

{ format-number(), format-dateTime(), format-date() and format-time() of
  XPath 3.0 (profile xppXPath31), as Saxon HE formats them: format-number()
  knows the default decimal format only (a name is FODF1280); XSLT
  replaces all four with its own (xsl:decimal-format). A separate method
  keeps the locals out of the frame of CallFunction. }
function TLandrixXmlXPathEvaluator.CallFormat(Index: Integer; Context, Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
const
  DateKinds: array[xfnFormatDateTime..xfnFormatTime] of TXPathDateKind = (xdkDateTime, xdkDate, xdkTime);
  DateTypes: array[xfnFormatDateTime..xfnFormatTime] of TLandrixXmlXPathItemKind = (xikDateTime, xikDate,
    xikTime);
var
  Id: TLandrixXmlXPathFunctionId;
  Name: string;
  Item: TLandrixXmlXPathItem;
  HasValue, HasName, HasLanguage, HasCalendar, Present, Scaled: Boolean;
  Value, Picture, FormatName, Language, Calendar: TLandrixXmlUtf8;
  Scale: Integer;
  DF: TXPathDecimalFormat;
  Options: TLandrixXmlXPathSequence;
  HasOptions: Boolean;

  { argument K atomized: at most one item (XPath 1.0 compatibility mode:
    the first) }
  function OptAtom(K: Integer; out Value: TLandrixXmlXPathItem): Boolean;
  var
    S: TLandrixXmlXPathSequence;
  begin
    S := Eval(FNodes[Index].Children[K], Context, Position, Size, ContextItem);
    if Xp10 then
      S := FirstOnly(S);
    S := Atomize(S);
    if S.Count > 1 then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' has more than one item');
    Result := S.Count = 1;
    if Result then
      Value := S.Items[0];
  end;

  { argument K is the literal () }
  function LiteralEmpty(K: Integer): Boolean;
  begin
    Result := FNodes[FNodes[Index].Children[K]].Kind = xakEmpty;
  end;

  { argument K as xs:string? (One: xs:string); Present: not empty. XPath
    1.0 compatibility mode: fn:string of the first item, also '' for an
    empty sequence; Saxon keeps only a literal () empty }
  function Str(K: Integer; One: Boolean; out Present: Boolean): TLandrixXmlUtf8;
  var
    S: TLandrixXmlXPathItem;
  begin
    Result := '';
    if Xp10 and not LiteralEmpty(K) then
    begin
      Present := True;
      Result := String10(Eval(FNodes[Index].Children[K], Context, Position, Size, ContextItem));
      Exit;
    end;
    Present := OptAtom(K, S);
    if not Present then
    begin
      if One then
        Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' must not be empty');
      Exit;
    end;
    if not IsStringLike(S.Kind) then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' is ' + KindName(S.Kind) + ', not xs:string');
    Result := S.Text;
  end;

begin
  Id := TLandrixXmlXPathFunctionId(FNodes[Index].Op);
  Name := LandrixXmlXPathFunctionName(Id) + '()';
  Result := LandrixXmlXPathEmpty;
  HasValue := OptAtom(0, Item);
  if Id = xfnFormatInteger then
  begin
    { the value as xs:integer? (an untyped value cast), the picture, the
      language as xs:string? (Saxon HE formats in English whatever it
      says) }
    if HasValue then
    begin
      if Item.Kind = xikUntypedAtomic then
        Item := CastTo(Item, xikInteger, False)
      else if BasicKind(Item.Kind) <> xikInteger then
        Fail('XPTY0004', Name + ': the value is ' + KindName(Item.Kind) + ', not xs:integer');
      Value := ItemString(Item);
    end
    else
      Value := '0';
    Picture := Str(1, True, Present);
    if Length(FNodes[Index].Children) > 2 then
      Str(2, False, Present);
    { an empty value: '', the picture checked only when it is a literal
      (Saxon checks that when compiling) }
    if HasValue then
      Value := XPathFormatInteger(Value, Picture, Xp40)
    else
    begin
      if FNodes[FNodes[Index].Children[1]].Kind = xakString then
        try
          XPathFormatInteger(Value, Picture, Xp40);
        except
          { an unsupported format token is no error of the picture }
          on E: ELandrixXmlError do
            if E.Code <> xecUnsupported then
              raise;
        end;
      Value := '';
    end;
    Result := LandrixXmlXPathStringItem(Value);
    Exit;
  end;
  if Id = xfnFormatNumber then
  begin
    { the value as xs:numeric?: an untyped value as xs:double, a float
      widened; the empty sequence is NaN. XPath 1.0 compatibility mode:
      another value converted as by fn:number (as Saxon) }
    if HasValue then
    begin
      if Xp10 and not IsNumeric(Item.Kind) then
        Item := Number10(SingleSeq(Item));
      if Item.Kind = xikUntypedAtomic then
        Item := CastTo(Item, xikDouble, False)
      else if not IsNumeric(Item.Kind) then
        Fail('XPTY0004', Name + ': the value is ' + KindName(Item.Kind) + ', not a number');
      if Item.Kind = xikFloat then
        Value := ItemString(CastTo(Item, xikDouble, False))
      else
        Value := ItemString(Item);
    end
    else
      Value := 'NaN';
    Picture := Str(1, True, Present);
    HasName := False;
    HasOptions := False;
    if Length(FNodes[Index].Children) > 2 then
      if Xp40 then
      begin
        Options := Eval(FNodes[Index].Children[2], Context, Position, Size, ContextItem);
        HasOptions := (Options.Count = 1) and (Options.Items[0].Kind = xikMap);
        if not HasOptions then
        begin
          Options := Atomize(Options);
          HasName := Options.Count > 0;
          if HasName then
            FormatName := ConvertTo(Options, OptionStringType, Name, False).Items[0].Text;
        end;
      end
      else
        FormatName := Str(2, False, HasName);
    if HasName then
      Fail('FODF1280', Name + ': there is no decimal format ' + LandrixXmlUtf8ToString(FormatName));
    DF := TXPathDecimalFormat.Create;
    try
      if HasOptions then
        if NumberFormat40(Options.Items[0], DF, Name).Count > 0 then
          { the static context has the unnamed format only }
          Fail('FODF1280', Name + ': there is no decimal format of the name in the option format-name');
      { a double in a picture with percent or per mille: multiplied as a
        double (Saxon: 0.545 is 55%), a float as a float (0.165 is 16%) }
      Scaled := False;
      if HasValue and (Item.Kind in [xikDouble, xikFloat]) then
      begin
        Scale := XPathPictureScale(Picture, DF, (Value <> '') and (Value[1] = '-'));
        if Scale > 1 then
        begin
          Item.Bits := LandrixXmlDoubleMultiply(ItemDouble(Item), LandrixXmlDoubleFromNative(Scale)).Bits;
          if Item.Kind = xikFloat then
            Item := FloatItem(ItemDouble(Item));
          Value := ItemString(DoubleItem(ItemDouble(Item)));
          Scaled := True;
        end;
      end;
      Result := SingleSeq(StringItem(xikString, XPathFormatNumber(Value, Picture, DF, Scaled)));
    finally
      DF.Free;
    end;
    Exit;
  end;
  { format-dateTime(), format-date(), format-time(): the value of the type
    (an untyped value cast), the picture, then language, calendar and
    place as xs:string? }
  if HasValue then
  begin
    Item := PlainDateTime(Item);
    if Item.Kind = xikUntypedAtomic then
      Item := CastTo(Item, DateTypes[Id], False)
    else if Item.Kind <> DateTypes[Id] then
      Fail('XPTY0004', Name + ': the value is ' + KindName(Item.Kind) + ', not ' + KindName(DateTypes[Id]));
  end;
  Picture := Str(1, True, Present);
  HasLanguage := False;
  HasCalendar := False;
  Language := '';
  Calendar := '';
  if Length(FNodes[Index].Children) > 2 then
  begin
    Language := Str(2, False, HasLanguage);
    Calendar := Str(3, False, HasCalendar);
    Str(4, False, Present);
  end;
  if Xp40 and HasCalendar then
    Calendar := CalendarName40(Calendar, FExpr);
  if HasValue then
    Result := SingleSeq(StringItem(xikString, XPathFormatDateTime(ItemString(Item), DateKinds[Id], Picture,
      Language, Calendar, HasLanguage, HasCalendar, Xp40)));
end;

type
  { XPath 4.0: the names of the groups and which of them are written in a
    lookahead }
  TRegexGroups = class(TLandrixXmlRegex);

{ fn:analyze-string: a new tree, owned by the evaluator, with the element
  fn:analyze-string-result; returns the element's node number. The groups
  of a match are nested by their positions, as Saxon does: at one
  position the groups start in the order of their numbers (an enclosing
  group before the groups written in it); a group that ends there is
  closed before a group starts that is not written in it, and a group
  that would reach beyond the open one is left out (a capture of an
  earlier repetition). XPath 4.0: the groups in lookaheads follow. }
function TLandrixXmlXPathEvaluator.AnalyzeString(const S: TLandrixXmlUtf8; Re: TLandrixXmlRegex): Integer;
var
  Tree: TLandrixXmlXPathTree;
  Text, Found: TLandrixXmlCodePoints;
  Stack: array of Integer;
  Done: array of Boolean;
  Depth, Slots, M, P, G, Last, Run, Next, Best, BestLevel, Level: Integer;

  procedure Flush(Upto: Integer);
  begin
    if Upto > Run then
      Tree.BuildText(LandrixXmlCodePointsToUtf8(Text, Run, Upto));
    Run := Upto;
  end;

  procedure Element(const Name: TLandrixXmlUtf8);
  begin
    Tree.BuildStartElement(LandrixXmlXPathFunctionNamespace, '', Name);
  end;

  { the end of group G of the current match }
  function GroupEnd(G: Integer): Integer;
  begin
    Result := Found[M + 2 * G + 1];
  end;

  { G is written inside group T }
  function Inside(G, T: Integer): Boolean;
  begin
    G := Re.GroupParent(G);
    while (G > 0) and (G <> T) do
      G := Re.GroupParent(G);
    Result := G = T;
  end;

  { G is written in an open group that ends at At }
  { the deepest level of the open groups that end at At and have G
  written in them; -1 if none }
  function EndingLevel(G, At: Integer): Integer;
  var
    K: Integer;
  begin
    Result := -1;
    for K := 0 to Depth - 1 do
      if (GroupEnd(Stack[K]) = At) and Inside(G, Stack[K]) then
        Result := K;
  end;

  procedure CloseEnded(At: Integer; Before: Integer);
  begin
    while (Depth > 0) and (GroupEnd(Stack[Depth - 1]) = At) and
      ((Before = 0) or not Inside(Before, Stack[Depth - 1])) do
    begin
      Flush(At);
      Tree.BuildEndElement;
      Dec(Depth);
    end;
  end;

  procedure Attributes(G: Integer);
  begin
    Tree.BuildAttribute('', '', 'nr', LandrixXmlStringToUtf8(IntToStr(G)));
    if TRegexGroups(Re).GroupName(G) <> '' then
      Tree.BuildAttribute('', '', 'name', LandrixXmlStringToUtf8(TRegexGroups(Re).GroupName(G)));
  end;

  procedure OpenGroup(G: Integer);
  begin
    Done[G] := True;
    CloseEnded(P, G);
    if (Depth > 0) and (GroupEnd(G) > GroupEnd(Stack[Depth - 1])) then
      Exit;
    Flush(P);
    Element('group');
    Attributes(G);
    Stack[Depth] := G;
    Inc(Depth);
  end;

  { the groups in lookaheads that took part, in their order }
  procedure LookaheadGroups;
  var
    G: Integer;
  begin
    for G := 1 to Re.GroupCount do
      if TRegexGroups(Re).GroupInLookahead(G) and (Found[M + 2 * G] >= 0) then
      begin
        Element('lookahead-group');
        Attributes(G);
        Tree.BuildAttribute('', '', 'value', LandrixXmlCodePointsToUtf8(Text, Found[M + 2 * G], GroupEnd(G)));
        Tree.BuildAttribute('', '', 'position', LandrixXmlStringToUtf8(IntToStr(Found[M + 2 * G] + 1)));
        Tree.BuildEndElement;
      end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.BeginBuild(False);
    Element('analyze-string-result');
    Tree.BuildNamespace('', LandrixXmlXPathFunctionNamespace);
    Text := nil;
    Found := nil;
    if (S <> '') or Re.MatchesEmptyString then
      Found := Re.Analyze(S, Text);
    Slots := 2 * (Re.GroupCount + 1);
    Stack := nil;
    Done := nil;
    SetLength(Done, Re.GroupCount + 1);
    SetLength(Stack, Re.GroupCount + 1);
    Last := 0;
    M := 0;
    while M < Length(Found) do
    begin
      if Found[M] > Last then
      begin
        Element('non-match');
        Run := Last;
        Flush(Found[M]);
        Tree.BuildEndElement;
      end;
      Element('match');
      Run := Found[M];
      Depth := 0;
      for G := 1 to Re.GroupCount do
        Done[G] := TRegexGroups(Re).GroupInLookahead(G);
      { only the positions where a group starts or ends }
      P := Found[M];
      while True do
      begin
        { first the empty groups written in a group that ends here (an
          earlier repetition's, before a later one starts), those in the
          innermost such group first; then the rest in their order }
        repeat
          Best := 0;
          BestLevel := -1;
          for G := 1 to Re.GroupCount do
            if not Done[G] and (Found[M + 2 * G] = P) and (GroupEnd(G) = P) then
            begin
              Level := EndingLevel(G, P);
              if Level > BestLevel then
              begin
                Best := G;
                BestLevel := Level;
              end;
            end;
          if Best > 0 then
            OpenGroup(Best);
        until Best = 0;
        for G := 1 to Re.GroupCount do
          if not Done[G] and (Found[M + 2 * G] = P) and (GroupEnd(G) >= P) then
            OpenGroup(G);
        CloseEnded(P, 0);
        if P >= Found[M + 1] then
          Break;
        Next := Found[M + 1];
        for G := 1 to Re.GroupCount do
          if Found[M + 2 * G] >= 0 then
          begin
            if (Found[M + 2 * G] > P) and (Found[M + 2 * G] < Next) then
              Next := Found[M + 2 * G];
            if (GroupEnd(G) > P) and (GroupEnd(G) < Next) then
              Next := GroupEnd(G);
          end;
        P := Next;
      end;
      Flush(Found[M + 1]);
      LookaheadGroups;
      Tree.BuildEndElement;
      Last := Found[M + 1];
      Inc(M, Slots);
    end;
    if Last < Length(Text) then
    begin
      Element('non-match');
      Run := Last;
      Flush(Integer(Length(Text)));
      Tree.BuildEndElement;
    end;
    Tree.BuildEndElement;
    Tree.EndBuild;
  except
    Tree.Free;
    raise;
  end;
  Result := KeepTree(Tree);
end;

{ Numbers a tree the evaluator made and keeps it until the evaluator is
  freed; returns the number of its node 0. Takes Tree over in any case
  (freed if it cannot be numbered). }
function TLandrixXmlXPathEvaluator.KeepTree(Tree: TLandrixXmlXPathTree): Integer;
begin
  try
    if FOwnTrees = nil then
      FOwnTrees := TObjectList.Create(True);
    FOwnTrees.Add(Tree);
  except
    Tree.Free;
    raise;
  end;
  try
    Result := AddTree(Tree);
  except
    { not numbered (too many nodes): not kept either (freed here); the
      limit stays xecLimit through the evaluation }
    on E: Exception do
    begin
      FOwnTrees.Delete(FOwnTrees.Count - 1);
      if (E is ELandrixXmlError) and not (E is ELandrixXmlXPathError) and
        (ELandrixXmlError(E).Code = xecLimit) then
        raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', E.Message, 0, 0);
      raise;
    end;
  end;
end;

{ The text of fn:parse-xml-fragment without a byte order mark and its
  text declaration (XML 1.0 4.3.1: '<?xml', an optional version, the
  encoding, '?>', at the very start; the encoding is not used: the string
  is characters, and its value is not checked, as Saxon). An invalid
  text declaration gives False. }
function FragmentBody(const S: TLandrixXmlUtf8; out Body: TLandrixXmlUtf8): Boolean;
var
  P, N, From: Integer;

  procedure Spaces;
  begin
    while (P <= N) and (S[P] in [' ', #9, #13, #10]) do
      Inc(P);
  end;

  { Name = "value" (or 'value'); a version must be 1.0 (as Saxon: 1.1
    and other 1.x are refused) }
  function Pseudo(const Name: TLandrixXmlUtf8; Version: Boolean): Boolean;
  var
    Quote: AnsiChar;
    Start: Integer;
  begin
    Result := False;
    if Copy(S, P, Length(Name)) <> Name then
      Exit;
    Inc(P, Length(Name));
    Spaces;
    if (P > N) or (S[P] <> '=') then
      Exit;
    Inc(P);
    Spaces;
    if (P > N) or not (S[P] in ['"', '''']) then
      Exit;
    Quote := S[P];
    Inc(P);
    Start := P;
    while (P <= N) and (S[P] <> Quote) do
    begin
      if Version and (((P = Start) and (S[P] <> '1')) or ((P = Start + 1) and (S[P] <> '.')) or
        ((P = Start + 2) and (S[P] <> '0')) or (P > Start + 2)) then
        Exit;
      Inc(P);
    end;
    if (P > N) or (Version and (P - Start <> 3)) then
      Exit;
    Inc(P);
    Result := True;
  end;

begin
  Result := True;
  N := Length(S);
  { a byte order mark (U+FEFF as UTF-8) }
  From := 1;
  if (N >= 3) and (S[1] = AnsiChar(#$EF)) and (S[2] = AnsiChar(#$BB)) and (S[3] = AnsiChar(#$BF)) then
    From := 4;
  Body := Copy(S, From, MaxInt);
  if (N < From + 5) or (Copy(S, From, 5) <> '<?xml') or not (S[From + 5] in [' ', #9, #13, #10]) then
    Exit;
  Result := False;
  P := From + 5;
  Spaces;
  if Copy(S, P, 7) = 'version' then
  begin
    if not Pseudo('version', True) then
      Exit;
    if (P > N) or not (S[P] in [' ', #9, #13, #10]) then
      Exit;
    Spaces;
  end;
  if not Pseudo('encoding', False) then
    Exit;
  Spaces;
  if (P >= N) or (S[P] <> '?') or (S[P + 1] <> '>') then
    Exit;
  Body := Copy(S, P + 2, MaxInt);
  Result := True;
end;

{ Loads Parsed for fn:parse-xml (Fragment False) and
  fn:parse-xml-fragment. A fragment is parsed inside an element of its
  own (a fragment that closes it leaves the closing tag added after it
  unmatched, so it is rejected); the wrapper does not count towards the
  nesting limit. Text that is not well-formed gives FODC0006, a limit of
  the reader FOER0000 with xecLimit (as the evaluator's other run-time
  limits). }
procedure LoadParsed(Parsed: TLandrixXmlXPathTree; const S: TLandrixXmlUtf8; Fragment: Boolean);
var
  Reader: TLandrixXmlReader;
  Body: TLandrixXmlUtf8;
begin
  if Fragment and not FragmentBody(S, Body) then
    raise ELandrixXmlXPathError.CreateXPath('FODC0006', 'parse-xml-fragment(): invalid text declaration');
  try
    if Fragment then
    begin
      Reader := TLandrixXmlReader.Create;
      try
        Reader.MaxDepth := LandrixXmlDefaultMaxDepth + 1;
        Reader.LoadFromUtf8('<w>' + Body + '</w>');
        Parsed.LoadFromReader(Reader);
      finally
        Reader.Free;
      end;
    end
    else
      Parsed.LoadFromUtf8(S);
  except
    on E: ELandrixXmlError do
    begin
      if E is ELandrixXmlXPathError then
        raise;
      if E.Code = xecLimit then
        raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', E.Message, 0, 0);
      if Fragment then
        raise ELandrixXmlXPathError.CreateXPath('FODC0006', 'parse-xml-fragment(): ' + E.Message)
      else
        raise ELandrixXmlXPathError.CreateXPath('FODC0006', 'parse-xml(): ' + E.Message);
    end;
  end;
end;

{ Copies the nodes First to Last of Source into Target (being built):
  siblings in document order, each with its whole subtree (an element's
  attributes are copied with it). InScope: an element at the top gets
  every namespace in scope (but xml), not only its own declarations, and
  with Undeclare xmlns="" too; a declaration below the top that its parent has in scope already is left
  out (as Saxon writes a copy). Iterative; Ends holds the last node of
  each open element. }
procedure CopyNodes(Source: TLandrixXmlXPathTree; First, Last: Integer; Target: TLandrixXmlXPathTree;
  InScope: Boolean; Undeclare: Boolean = False);
var
  Prefixes, Uris: TLandrixXmlUtf8Array;
  Ends: array of Integer;
  I, K, Depth: Integer;

  { whether element Parent has Prefix bound to Uri already (for Uri '':
    no default namespace) }
  function Redundant(Parent: Integer; const Prefix, Uri: TLandrixXmlUtf8): Boolean;
  var
    U: TLandrixXmlUtf8;
  begin
    if Source.LookupNamespace(Parent, Prefix, U) then
      Result := U = Uri
    else
      Result := Uri = '';
  end;

begin
  Ends := nil;
  Depth := 0;
  I := First;
  while I <= Last do
  begin
    while (Depth > 0) and (I > Ends[Depth - 1]) do
    begin
      Target.BuildEndElement;
      Dec(Depth);
    end;
    case Source.Kind[I] of
      xnkElement:
        begin
          Target.BuildStartElement(Source.NamespaceUriUtf8(I), Source.PrefixUtf8(I), Source.LocalNameUtf8(I));
          if InScope and (Depth = 0) then
          begin
            if Undeclare then
              Target.BuildNamespace('', '');
            Source.InScopeNamespacesUtf8(I, Prefixes, Uris);
            for K := 0 to Integer(Length(Prefixes)) - 1 do
              if (Prefixes[K] <> 'xml') and (Uris[K] <> '') then
                Target.BuildNamespace(Prefixes[K], Uris[K]);
          end
          else
          begin
            Source.GetDeclarations(I, Prefixes, Uris);
            for K := 0 to Integer(Length(Prefixes)) - 1 do
              if (Depth = 0) and ((Prefixes[K] <> '') or (Uris[K] <> '')) or
                (Depth > 0) and not Redundant(Source.Parent[I], Prefixes[K], Uris[K]) then
                Target.BuildNamespace(Prefixes[K], Uris[K]);
          end;
          for K := I + 1 to I + Source.AttributeCount[I] do
            Target.BuildAttribute(Source.NamespaceUriUtf8(K), Source.PrefixUtf8(K), Source.LocalNameUtf8(K),
              Source.ValueUtf8(K));
          if Depth = Length(Ends) then
            SetLength(Ends, 2 * Depth + 8);
          Ends[Depth] := Source.SubtreeEnd[I];
          Inc(Depth);
          Inc(I, Source.AttributeCount[I]);
        end;
      xnkText:
        Target.BuildText(Source.ValueUtf8(I));
      xnkComment:
        Target.BuildComment(Source.ValueUtf8(I));
      xnkProcessingInstruction:
        Target.BuildProcessingInstruction(Source.LocalNameUtf8(I), Source.ValueUtf8(I));
    end;
    Inc(I);
  end;
  while Depth > 0 do
  begin
    Target.BuildEndElement;
    Dec(Depth);
  end;
end;

{ A new tree with a document node holding the content of the document
  element of Parsed (the wrapper of a fragment) }
function FragmentTree(Parsed: TLandrixXmlXPathTree): TLandrixXmlXPathTree;
var
  Wrapper: Integer;
begin
  Result := TLandrixXmlXPathTree.Create;
  try
    Result.BeginBuild(True);
    Wrapper := Parsed.DocumentElement;
    CopyNodes(Parsed, Wrapper + 1 + Parsed.AttributeCount[Wrapper], Parsed.SubtreeEnd[Wrapper], Result, False);
    Result.EndBuild;
  except
    Result.Free;
    raise;
  end;
end;

{ fn:parse-xml (Fragment False) and fn:parse-xml-fragment: a new
  document, owned by the evaluator, with the static base URI of the
  expression as its base URI; returns its document node }
function TLandrixXmlXPathEvaluator.ParseXml(const S: TLandrixXmlUtf8; Fragment: Boolean): Integer;
var
  Parsed, Tree: TLandrixXmlXPathTree;
begin
  Parsed := TLandrixXmlXPathTree.Create;
  try
    LoadParsed(Parsed, S, Fragment);
    if Fragment then
      Tree := FragmentTree(Parsed)
    else
    begin
      Tree := Parsed;
      Parsed := nil;
    end;
  finally
    Parsed.Free;
  end;
  Tree.BaseUri := FExpr.BaseUri;
  Result := KeepTree(Tree);
end;

const
  SerializationNamespace = 'http://www.w3.org/2010/xslt-xquery-serialization';

procedure FailParams(const Code, Msg: string);
begin
  raise ELandrixXmlXPathError.CreateXPath(Code, 'serialize(): ' + Msg);
end;

{ whether S holds a "{" }
function HasOpenBrace(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(S) do
    if S[I] = '{' then
      Result := True;
end;

{ Fails with SEPM0017 if the element P of Source has an attribute in the
  serialization namespace (the schema of Serialization 3.1 appendix B
  allows only attributes of other namespaces, ##other) }
procedure CheckForeignAttributes(Source: TLandrixXmlXPathTree; P: Integer);
var
  K: Integer;
begin
  for K := P + 1 to P + Source.AttributeCount[P] do
    if Source.NamespaceUriUtf8(K) = SerializationNamespace then
      FailParams('SEPM0017', LandrixXmlUtf8ToString(Source.LocalNameUtf8(P)) + ' has an attribute ' +
        LandrixXmlUtf8ToString(Source.LocalNameUtf8(K)) + ' in the serialization namespace');
end;

{ The value attribute of the serialization parameter P (an element of
  Source): no other attribute without a namespace or in the
  serialization namespace (SEPM0017) }
function ParamValue(Source: TLandrixXmlXPathTree; P: Integer): TLandrixXmlUtf8;
var
  K: Integer;
  Found: Boolean;
begin
  Result := '';
  Found := False;
  CheckForeignAttributes(Source, P);
  for K := P + 1 to P + Source.AttributeCount[P] do
    if Source.NamespaceUriUtf8(K) = '' then
    begin
      if Source.LocalNameUtf8(K) <> 'value' then
        FailParams('SEPM0017', 'the parameter ' + LandrixXmlUtf8ToString(Source.LocalNameUtf8(P)) +
          ' has an attribute ' + LandrixXmlUtf8ToString(Source.LocalNameUtf8(K)));
      Result := Source.ValueUtf8(K);
      Found := True;
    end;
  if not Found then
    FailParams('SEPM0017', 'the parameter ' + LandrixXmlUtf8ToString(Source.LocalNameUtf8(P)) +
      ' has no value attribute');
end;

{ output:use-character-maps: output:character-map children with one
  character and its map-string each (SEPM0017; a character mapped twice
  SEPM0018) }
procedure ReadCharacterMaps(Source: TLandrixXmlXPathTree; P: Integer; Props: TXPathOutputProperties);
var
  C, K, J: Integer;
  Ch, Str: TLandrixXmlUtf8;
  HasCh, HasStr: Boolean;
  CPs: TLandrixXmlCodePoints;
begin
  CPs := nil;
  CheckForeignAttributes(Source, P);
  for K := P + 1 to P + Source.AttributeCount[P] do
    if Source.NamespaceUriUtf8(K) = '' then
      FailParams('SEPM0017', 'use-character-maps has an attribute ' + LandrixXmlUtf8ToString(Source.LocalNameUtf8(K)));
  C := Source.FirstChild(P);
  while C >= 0 do
  begin
    { element content in the schema: text only as white space (Saxon
      difference: serialize-params-schema, Saxon ignores text) }
    if (Source.Kind[C] = xnkText) and (Trimmed(Source.ValueUtf8(C)) <> '') then
      FailParams('SEPM0017', 'use-character-maps holds text');
    if Source.Kind[C] = xnkElement then
    begin
      if (Source.NamespaceUriUtf8(C) <> SerializationNamespace) or (Source.LocalNameUtf8(C) <> 'character-map') then
        FailParams('SEPM0017', 'use-character-maps holds an element ' + LandrixXmlUtf8ToString(Source.LocalNameUtf8(C)));
      { a character-map is empty (no element, no text) }
      K := Source.FirstChild(C);
      while K >= 0 do
      begin
        if (Source.Kind[K] = xnkElement) or (Source.Kind[K] = xnkText) then
          FailParams('SEPM0017', 'a character-map is not empty');
        K := Source.NextSibling[K];
      end;
      HasCh := False;
      HasStr := False;
      CheckForeignAttributes(Source, C);
      for K := C + 1 to C + Source.AttributeCount[C] do
        if Source.NamespaceUriUtf8(K) = '' then
        begin
          if Source.LocalNameUtf8(K) = 'character' then
          begin
            Ch := Source.ValueUtf8(K);
            HasCh := True;
          end
          else if Source.LocalNameUtf8(K) = 'map-string' then
          begin
            Str := Source.ValueUtf8(K);
            HasStr := True;
          end
          else
            FailParams('SEPM0017', 'character-map has an attribute ' + LandrixXmlUtf8ToString(Source.LocalNameUtf8(K)));
        end;
      if not HasCh or not HasStr then
        FailParams('SEPM0017', 'character-map needs character and map-string');
      CPs := LandrixXmlUtf8ToCodePoints(Ch);
      if Length(CPs) <> 1 then
        FailParams('SEPM0017', 'the character of a character-map is not one character');
      for J := 0 to Integer(Length(Props.MapChars)) - 1 do
        if Props.MapChars[J] = Cardinal(CPs[0]) then
          FailParams('SEPM0018', 'a character is mapped twice');
      Props.AddMapping(Cardinal(CPs[0]), Str);
    end;
    C := Source.NextSibling[C];
  end;
end;

{ The Clark names of a cdata-section-elements or suppress-indentation
  value (Param; QNames resolved with the namespaces in scope of P, an
  unprefixed one in the default namespace, or EQNames); SEPM0017 for one
  that is neither or whose prefix is not declared }
function CDataNames(Source: TLandrixXmlXPathTree; P: Integer; const Value: TLandrixXmlUtf8;
  const Param: string): TLandrixXmlUtf8;
var
  I, Start, B: Integer;
  T, Prefix, Local, Uri: TLandrixXmlUtf8;
begin
  Result := '';
  I := 1;
  while I <= Length(Value) do
  begin
    while (I <= Length(Value)) and (Value[I] in [#9, #10, #13, ' ']) do
      Inc(I);
    Start := I;
    while (I <= Length(Value)) and not (Value[I] in [#9, #10, #13, ' ']) do
      Inc(I);
    if I = Start then
      Continue;
    T := Copy(Value, Start, I - Start);
    if Copy(T, 1, 2) = 'Q{' then
    begin
      B := 3;
      while (B <= Length(T)) and (T[B] <> '}') do
        Inc(B);
      Uri := Copy(T, 3, B - 3);
      if (B > Length(T)) or HasOpenBrace(Uri) or not SplitQName(Copy(T, B + 1, MaxInt), Prefix, Local) or
        (Prefix <> '') then
        FailParams('SEPM0017', Param + ': "' + LandrixXmlUtf8ToString(T) + '" is no EQName');
    end
    else
    begin
      if not SplitQName(T, Prefix, Local) then
        FailParams('SEPM0017', Param + ': "' + LandrixXmlUtf8ToString(T) + '" is no QName');
      if not Source.LookupNamespace(P, Prefix, Uri) then
      begin
        if Prefix <> '' then
          FailParams('SEPM0017', Param + ': the prefix "' + LandrixXmlUtf8ToString(Prefix) +
            '" is not declared');
        Uri := '';
      end;
    end;
    if Result <> '' then
      Result := Result + ' ';
    if Uri = '' then
      Result := Result + Local
    else
      Result := Result + '{' + Uri + '}' + Local;
  end;
end;

{ whether S is a lexical encoding name (Serialization 3.1 section 3:
  only the printable ASCII characters #x21 to #x7E) }
function IsEncodingName(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(S) do
    if (Ord(S[I]) < $21) or (Ord(S[I]) > $7E) then
      Exit;
  Result := True;
end;

{ whether S matches the encoding-string-type of the schema of
  Serialization 3.1 appendix B: a letter, then letters, digits, ".",
  "_" and "-" }
function IsSchemaEncodingName(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := (S <> '') and (S[1] in ['A' .. 'Z', 'a' .. 'z']);
  for I := 2 to Length(S) do
    if not (S[I] in ['A' .. 'Z', 'a' .. 'z', '0' .. '9', '.', '_', '-']) then
      Result := False;
end;

{ S with the white space of xs:token collapsed: tab, line feed and
  carriage return as spaces, runs of spaces as one, none at the ends }
function CollapsedToken(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, N: Integer;
  Space: Boolean;
begin
  Result := '';
  SetLength(Result, Length(S));
  N := 0;
  Space := False;
  for I := 1 to Length(S) do
    if S[I] in [#9, #10, #13, ' '] then
      Space := N > 0
    else
    begin
      if Space then
      begin
        Inc(N);
        Result[N] := ' ';
        Space := False;
      end;
      Inc(N);
      Result[N] := S[I];
    end;
  SetLength(Result, N);
end;

{ whether S (trimmed, any case) names UTF-16, which Serialization 3.1
  requires and the xml, xhtml, html and text methods here do not write }
function IsUtf16Name(const S: TLandrixXmlUtf8): Boolean;
var
  T: TLandrixXmlUtf8;
  I: Integer;
begin
  T := Trimmed(S);
  for I := 1 to Length(T) do
    if T[I] in ['A' .. 'Z'] then
      T[I] := AnsiChar(Ord(T[I]) + 32);
  Result := (T = 'utf-16') or (T = 'utf-16be') or (T = 'utf-16le') or (T = 'utf16');
end;

{ The media type S without its comments: a comment is "(" to the
  matching ")" outside a quoted string, may be nested, and "\" escapes
  the next character in both (RFC 2045 section 5.1 with the structured
  fields of RFC 822 section 3.4.3); each comment becomes a space. Valid:
  every comment and quoted string closed, no "\" without a following
  character in them, no ")" and no "\" outside them (tspecials of RFC
  2045 section 5.1) }
function MimeWithoutComments(const S: TLandrixXmlUtf8; out Valid: Boolean): TLandrixXmlUtf8;
var
  I, N, Depth: Integer;
  Quoted, Keep: Boolean;
  C: AnsiChar;
begin
  Result := '';
  Valid := True;
  SetLength(Result, Length(S));
  N := 0;
  Depth := 0;
  Quoted := False;
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    Keep := False;
    if Depth > 0 then
    begin
      if C = '\' then
      begin
        if I = Length(S) then
        begin
          { nothing to escape: stop before I passes Length(S) }
          Valid := False;
          Break;
        end;
        Inc(I);
      end
      else if C = '(' then
        Inc(Depth)
      else if C = ')' then
      begin
        Dec(Depth);
        if Depth = 0 then
        begin
          C := ' ';
          Keep := True;
        end;
      end;
    end
    else if not Quoted and (C = '(') then
      Depth := 1
    else
    begin
      Keep := True;
      if not Quoted and ((C = ')') or (C = '\')) then
        Valid := False
      else if Quoted and (C = '\') and (I = Length(S)) then
        Valid := False
      else if Quoted and (C = '\') then
      begin
        Inc(N);
        Result[N] := C;
        Inc(I);
        C := S[I];
      end
      else if C = '"' then
        Quoted := not Quoted;
    end;
    if Keep then
    begin
      Inc(N);
      Result[N] := C;
    end;
    Inc(I);
  end;
  if (Depth > 0) or Quoted then
    Valid := False;
  SetLength(Result, N);
end;

{ whether the media type M is not allowed: malformed (see
  MimeWithoutComments) or with a charset parameter, which Serialization
  3.1 section 3 forbids in media-type ("the charset parameter of the
  media type MUST NOT be specified explicitly"); comments do not count }
function BadMediaType(const M: TLandrixXmlUtf8): Boolean;
var
  I, Start: Integer;
  S, T: TLandrixXmlUtf8;
  Valid: Boolean;
begin
  S := MimeWithoutComments(M, Valid);
  Result := not Valid;
  if Result then
    Exit;
  I := 1;
  while (I <= Length(S)) and (S[I] <> ';') do
    Inc(I);
  while I <= Length(S) do
  begin
    { S[I] is ";": the name of the next parameter up to "=" or ";" }
    Inc(I);
    Start := I;
    while (I <= Length(S)) and (S[I] <> '=') and (S[I] <> ';') do
      Inc(I);
    T := Trimmed(Copy(S, Start, I - Start));
    for Start := 1 to Length(T) do
      if T[Start] in ['A' .. 'Z'] then
        T[Start] := AnsiChar(Ord(T[Start]) + 32);
    if T = 'charset' then
    begin
      Result := True;
      Exit;
    end;
    { the value up to the next ";" outside a quoted string (RFC 2045
      section 5.1: a quoted string may hold ";", and "\" escapes the
      next character in it) }
    while (I <= Length(S)) and (S[I] <> ';') do
    begin
      if S[I] = '"' then
      begin
        Inc(I);
        while (I <= Length(S)) and (S[I] <> '"') do
        begin
          if S[I] = '\' then
            Inc(I);
          Inc(I);
        end;
      end;
      Inc(I);
    end;
  end;
end;

{ whether S is an NMTOKEN (name characters only, at least one) }
function IsNmToken(const S: TLandrixXmlUtf8): Boolean;
var
  CPs: TLandrixXmlCodePoints;
  I: Integer;
begin
  CPs := LandrixXmlUtf8ToCodePoints(S);
  Result := Length(CPs) > 0;
  for I := 0 to Integer(Length(CPs)) - 1 do
    if not LandrixXmlIsNameChar(Cardinal(CPs[I])) then
      Result := False;
end;

{ whether S matches VersionNum of XML 1.0 ("1." and at least one
  digit) }
function IsVersionNum(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := (Length(S) >= 3) and (S[1] = '1') and (S[2] = '.');
  for I := 3 to Length(S) do
    if not (S[I] in ['0' .. '9']) then
      Result := False;
end;

{ whether S is a lexical xs:decimal (an optional sign, digits with an
  optional fraction, at least one digit) }
function IsDecimalLexical(const S: TLandrixXmlUtf8): Boolean;
var
  I, Digits: Integer;
  Dot: Boolean;
begin
  Result := False;
  I := 1;
  if (I <= Length(S)) and (S[I] in ['+', '-']) then
    Inc(I);
  Digits := 0;
  Dot := False;
  while I <= Length(S) do
  begin
    if S[I] in ['0' .. '9'] then
      Inc(Digits)
    else if (S[I] = '.') and not Dot then
      Dot := True
    else
      Exit;
    Inc(I);
  end;
  Result := Digits > 0;
end;

{ The method of the parameter P (V trimmed): a QName resolved with the
  namespaces in scope of P (an unbound prefix SEPM0017) or an EQName; a
  name in no namespace as its local name, a namespaced one as an EQName
  (a vendor method: not supported) }
function MethodName(Source: TLandrixXmlXPathTree; P: Integer; const V: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  B: Integer;
  Prefix, Local, Uri: TLandrixXmlUtf8;
begin
  Result := V;
  if Copy(V, 1, 2) = 'Q{' then
  begin
    B := 3;
    while (B <= Length(V)) and (V[B] <> '}') do
      Inc(B);
    { a braced URI holds no "{" (BracedURILiteral of XPath 3.1) }
    if (B > Length(V)) or HasOpenBrace(Copy(V, 3, B - 3)) or not SplitQName(Copy(V, B + 1, MaxInt), Prefix, Local) or
      (Prefix <> '') then
      FailParams('SEPM0017', 'method="' + LandrixXmlUtf8ToString(V) + '" is not a valid value');
    { only white space between the braces is no namespace (the method
      types of the schema of Serialization 3.1 appendix B; Saxon
      difference: serialize-params-schema, Saxon takes it as a namespace) }
    if Trimmed(Copy(V, 3, B - 3)) = '' then
      Result := Local;
    Exit;
  end;
  if not SplitQName(V, Prefix, Local) or (Prefix = '') then
    Exit;
  if not Source.LookupNamespace(P, Prefix, Uri) then
    FailParams('SEPM0017', 'method="' + LandrixXmlUtf8ToString(V) + '": the prefix is not declared');
  Result := 'Q{' + Uri + '}' + Local;
end;

function ReadParameter40(const L, V: TLandrixXmlUtf8; Props: TXPathOutputProperties): Boolean; forward;
procedure DefaultParameters40(Props: TXPathOutputProperties); forward;
function LineEndings40(const S: TLandrixXmlUtf8; Props: TXPathOutputProperties): TLandrixXmlUtf8; forward;

{ One serialization parameter P (an element in the serialization
  namespace, local name L) into Props }
procedure ReadParam(Source: TLandrixXmlXPathTree; P: Integer; const L: TLandrixXmlUtf8;
  Props: TXPathOutputProperties);
var
  V: TLandrixXmlUtf8;
  C: Integer;
  D: TLandrixXmlDecimal;
begin
  if L = 'use-character-maps' then
  begin
    ReadCharacterMaps(Source, P, Props);
    Props.MapGiven := True;
    Exit;
  end;
  { the other parameters have empty content in the schema of
    Serialization 3.1 appendix B: no element and no text (Saxon
    difference: serialize-params-schema, Saxon ignores the content) }
  C := Source.FirstChild(P);
  while C >= 0 do
  begin
    if (Source.Kind[C] = xnkElement) or (Source.Kind[C] = xnkText) then
      FailParams('SEPM0017', 'the parameter ' + LandrixXmlUtf8ToString(L) + ' is not empty');
    C := Source.NextSibling[C];
  end;
  V := ParamValue(Source, P);
  if L = 'item-separator' then
  begin
    { "#absent" (exactly) is no separator, as in Saxon }
    if V <> '#absent' then
      Props.SetValue(L, V);
    Exit;
  end;
  if (L = 'cdata-section-elements') or (L = 'suppress-indentation') then
  begin
    Props.AddElementNames(L, CDataNames(Source, P, V, LandrixXmlUtf8ToString(L)));
    Exit;
  end;
  if Props.Rules40 and ReadParameter40(L, V, Props) then
    Exit;
  V := Trimmed(V);
  { xs:token in the schema: inner white space collapsed too (Saxon
    difference: serialize-params-schema, Saxon keeps a tab and runs of
    spaces) }
  if (L = 'doctype-public') or (L = 'media-type') then
    V := CollapsedToken(V);
  if L = 'html-version' then
  begin
    { an xs:decimal (SEPM0017 otherwise), checked against the method in
      SerializeItems }
    if not IsDecimalLexical(V) or not LandrixXmlTryParseDecimal(V, D) then
      FailParams('SEPM0017', 'html-version="' + LandrixXmlEscapeForMessage(V, 40) + '" is not a valid value');
    { as written: the html method takes 4.0 and 4.01 (as Saxon) }
    Props.SetValue(L, V);
    Exit;
  end;
  if L = 'encoding' then
  begin
    { the encoding-string-type of the schema (SEPM0017; Saxon difference:
      serialize-params-schema, Saxon raises SESU0007); whether it is
      supported depends on the method (SerializeItems) }
    if not IsSchemaEncodingName(V) then
      FailParams('SEPM0017', 'encoding="' + LandrixXmlUtf8ToString(V) + '" is not a valid value');
    Props.SetValue(L, V);
    Exit;
  end;
  { a valid xs:token, but a value the parameter does not allow
    (Serialization 3.1 section 3): SEPM0016, as in the map form }
  if (L = 'media-type') and BadMediaType(V) then
    FailParams('SEPM0016', 'media-type="' + LandrixXmlUtf8ToString(V) + '" is malformed or has a charset parameter');
  if L = 'name' then
    FailParams('SEPM0017', 'unknown serialization parameter name');
  if L = 'allow-duplicate-names' then
  begin
    { yes, no, true, false, 1 or 0 (of the json method) }
    if (V = 'yes') or (V = 'true') or (V = '1') then
      V := 'yes'
    else if (V = 'no') or (V = 'false') or (V = '0') then
      V := 'no'
    else
      FailParams('SEPM0017', 'allow-duplicate-names="' + LandrixXmlUtf8ToString(V) + '" is not a valid value');
    Props.SetValue(L, V);
    Exit;
  end;
  if L = 'json-node-output-method' then
  begin
    { xml, xhtml, html or text; a namespaced name: a vendor method, not
      supported }
    V := MethodName(Source, P, V);
    if Copy(V, 1, 2) = 'Q{' then
      raise ELandrixXmlXPathError.CreateXPathAt(xecUnsupported, 'FOER0000', 'serialize(): ' +
        'json-node-output-method="' + LandrixXmlUtf8ToString(V) + '" is not supported', 0, 0);
    if (V <> 'xml') and (V <> 'xhtml') and (V <> 'html') and (V <> 'text') then
      FailParams('SEPM0017', 'json-node-output-method="' + LandrixXmlUtf8ToString(V) + '" is not a valid value');
    Props.SetValue(L, V);
    Exit;
  end;
  if L = 'method' then
  begin
    V := MethodName(Source, P, V);
    if (V = 'json') or (V = 'adaptive') then
    begin
      Props.SetValue(L, V);
      Exit;
    end;
  end;
  { normalization-form is an NMTOKEN (SEPM0017; an unknown form is
    SESU0011 when serializing) }
  if (L = 'normalization-form') and not IsNmToken(V) then
    FailParams('SEPM0017', 'normalization-form="' + LandrixXmlUtf8ToString(V) + '" is not a valid value');
  case XPathOutputPropertyStatus(L, V) of
    xosUnknown:
      FailParams('SEPM0017', 'unknown serialization parameter ' + LandrixXmlUtf8ToString(L));
    xosInvalid:
      FailParams('SEPM0017', LandrixXmlUtf8ToString(L) + '="' + LandrixXmlUtf8ToString(V) + '" is not a valid value');
    xosUnsupported:
      begin
        { an unprefixed method other than these is an error (a
          namespaced one names a vendor method) }
        if (L = 'method') and (Copy(V, 1, 2) <> 'Q{') then
          FailParams('SEPM0017', 'method="' + LandrixXmlUtf8ToString(V) + '" is not a valid value');
        raise ELandrixXmlXPathError.CreateXPathAt(xecUnsupported, 'FOER0000', 'serialize(): ' +
          LandrixXmlUtf8ToString(L) + '="' + LandrixXmlUtf8ToString(V) + '" is not supported', 0, 0);
      end;
  else
    { supported }
  end;
  Props.SetValue(L, V);
end;

{ The serialization parameters of fn:serialize: an
  output:serialization-parameters element (XPTY0004 for another item);
  its children in the serialization namespace are the parameters (an
  unknown one or one without a namespace SEPM0017, any element twice
  SEPM0019), those in other namespaces are ignored. Element content in
  the schema of Serialization 3.1 appendix B: text other than white
  space and an attribute in the serialization namespace are SEPM0017
  (Saxon difference: serialize-params-schema, Saxon accepts both) }
procedure ReadSerializationParams(Source: TLandrixXmlXPathTree; E: Integer; Props: TXPathOutputProperties);
var
  C, K: Integer;
  Seen: TLandrixXmlUtf8Array;
  Key: TLandrixXmlUtf8;
begin
  if (Source.Kind[E] <> xnkElement) or (Source.NamespaceUriUtf8(E) <> SerializationNamespace) or
    (Source.LocalNameUtf8(E) <> 'serialization-parameters') then
    FailParams('XPTY0004', 'argument 2 is no output:serialization-parameters element');
  for K := E + 1 to E + Source.AttributeCount[E] do
    if Source.NamespaceUriUtf8(K) = '' then
      FailParams('SEPM0017', 'serialization-parameters has an attribute ' +
        LandrixXmlUtf8ToString(Source.LocalNameUtf8(K)));
  CheckForeignAttributes(Source, E);
  Seen := nil;
  C := Source.FirstChild(E);
  while C >= 0 do
  begin
    if (Source.Kind[C] = xnkText) and (Trimmed(Source.ValueUtf8(C)) <> '') then
      FailParams('SEPM0017', 'serialization-parameters holds text');
    if Source.Kind[C] = xnkElement then
    begin
      if Source.NamespaceUriUtf8(C) = '' then
        FailParams('SEPM0017', 'the parameter ' + LandrixXmlUtf8ToString(Source.LocalNameUtf8(C)) +
          ' has no namespace');
      Key := '{' + Source.NamespaceUriUtf8(C) + '}' + Source.LocalNameUtf8(C);
      for K := 0 to Integer(Length(Seen)) - 1 do
        if Seen[K] = Key then
          FailParams('SEPM0019', 'the parameter ' + LandrixXmlUtf8ToString(Source.LocalNameUtf8(C)) +
            ' is given twice');
      K := Integer(Length(Seen));
      SetLength(Seen, K + 1);
      Seen[K] := Key;
      if Source.NamespaceUriUtf8(C) = SerializationNamespace then
        ReadParam(Source, C, Source.LocalNameUtf8(C), Props);
    end;
    C := Source.NextSibling[C];
  end;
end;

{ The serialization parameters of fn:serialize given as a map (F&O 3.1
  section 14.7.3, the option parameter conventions): the entries whose
  keys are the parameter names as strings (op:same-key: also
  xs:untypedAtomic and xs:anyURI); other keys, also xs:QName ones, are
  ignored. Each value is converted to the type of its parameter by the
  function conversion rules (XPTY0004); the empty sequence gives the
  default (Saxon difference: serialize-map-empty, Saxon raises XPTY0004
  for indent, use-character-maps, item-separator and the doctype
  parameters). A value of the right type that the
  parameter does not allow is SEPM0016 (Saxon difference:
  serialize-map-codes, Saxon reports SXCH0004 for an unknown method name
  and XPTY0004 for a method name in no namespace given as an xs:QName,
  and accepts json and adaptive as json-node-output-method, any value
  of it unless the method is json, and an
  xs:untypedAtomic key of use-character-maps).
  The boolean parameters are read first, then the others in the order
  of the table of F&O (so the first error of a map with several bad
  entries is the one of that order); the defaults are those of the
  table (method xml, indent no, omit-xml-declaration yes, html-version
  5; Saxon difference: serialize-map-indent, Saxon indents html and
  xhtml by default). Also SEPM0016 (serialize-map-codes): an encoding
  with other characters than printable ASCII, a media-type with a
  charset parameter, a doctype-public with a character that is no
  PubidChar (Saxon accepts these). }
procedure TLandrixXmlXPathEvaluator.ReadSerializationMap(const Params: TLandrixXmlXPathItem; AProps: TObject);
const
  Booleans: array[0..6] of string = ('allow-duplicate-names', 'byte-order-mark', 'escape-uri-attributes',
    'include-content-type', 'indent', 'omit-xml-declaration', 'undeclare-prefixes');
var
  Props: TXPathOutputProperties;
  M: TMapValue;
  V: TLandrixXmlXPathSequence;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  I: Integer;
  S: TLandrixXmlUtf8;
  CPs: TLandrixXmlCodePoints;
  Q: TQNameValue;

  { the value of the parameter Name converted to TypeText; False for none
    or the empty sequence }
  function Option(const Name, TypeText: string): Boolean;
  begin
    Result := M.Get(StringItem(xikString, LandrixXmlStringToUtf8(Name)), V);
    if Result then
    begin
      V := ConvertTo(V, ParsedType(TypeText), 'serialize()', False);
      Result := V.Count > 0;
    end;
  end;

  procedure Invalid(const Name: string; const Value: TLandrixXmlUtf8);
  begin
    FailParams('SEPM0016', Name + ' "' + LandrixXmlEscapeForMessage(Value, 60) + '" is not a valid value');
  end;

  { a string value that XPathOutputPropertyStatus checks: SEPM0016 for an
    invalid one, not supported (FOER0000) for one this serializer does
    not do }
  procedure Checked(const Name: string; const Value: TLandrixXmlUtf8);
  begin
    case XPathOutputPropertyStatus(LandrixXmlStringToUtf8(Name), Value) of
      xosInvalid:
        Invalid(Name, Value);
      xosUnsupported:
        raise ELandrixXmlXPathError.CreateXPathAt(xecUnsupported, 'FOER0000', 'serialize(): ' + Name + ' "' +
          LandrixXmlEscapeForMessage(Value, 60) + '" is not supported', 0, 0);
    else
      { supported }
    end;
    Props.SetValue(LandrixXmlStringToUtf8(Name), Value);
  end;

  { method and json-node-output-method: union(xs:string, xs:QName); a
    name in no namespace must be one of Allowed (separated by "|"), a
    namespaced one names a vendor method (not supported) }
  procedure MethodOption(const Name, Allowed: string);
  var
    A: TLandrixXmlUtf8;
    J, K: Integer;
    Found: Boolean;
  begin
    if not Option(Name, 'xs:anyAtomicType?') then
      Exit;
    if V.Items[0].Kind = xikQName then
    begin
      Q := ItemQName(V.Items[0]);
      if Q.NamespaceUri = '' then
        Invalid(Name, 'Q{}' + Q.LocalName);
      raise ELandrixXmlXPathError.CreateXPathAt(xecUnsupported, 'FOER0000', 'serialize(): ' + Name + ' Q{' +
        LandrixXmlUtf8ToString(Q.NamespaceUri) + '}' + LandrixXmlUtf8ToString(Q.LocalName) +
        ' is not supported', 0, 0);
    end;
    if not IsStringLike(V.Items[0].Kind) then
      Fail('XPTY0004', 'serialize(): the value of ' + Name + ' is ' + KindName(V.Items[0].Kind) +
        ', not xs:string or xs:QName');
    { compared as UTF-8 bytes with each allowed name (a conversion to
      string could map other characters to ASCII letters) }
    S := V.Items[0].Text;
    A := LandrixXmlStringToUtf8(Allowed + '|');
    Found := False;
    K := 1;
    for J := 1 to Length(A) do
      if A[J] = '|' then
      begin
        if Copy(A, K, J - K) = S then
          Found := True;
        K := J + 1;
      end;
    if not Found then
      Invalid(Name, S);
    Props.SetValue(LandrixXmlStringToUtf8(Name), S);
  end;

  { the Clark names of xs:QName values, separated by spaces }
  function ClarkNames: TLandrixXmlUtf8;
  var
    K: Integer;
  begin
    Result := '';
    for K := 0 to V.Count - 1 do
    begin
      Q := ItemQName(V.Items[K]);
      if Result <> '' then
        Result := Result + ' ';
      if Q.NamespaceUri = '' then
        Result := Result + Q.LocalName
      else
        Result := Result + '{' + Q.NamespaceUri + '}' + Q.LocalName;
    end;
  end;

begin
  Props := TXPathOutputProperties(AProps);
  CPs := nil;
  CheckContainer(Params);
  M := ItemMap(Params);
  for I := Low(Booleans) to High(Booleans) do
    if Option(Booleans[I], 'xs:boolean?') then
    begin
      if ItemBoolean(V.Items[0]) then
        Props.SetValue(LandrixXmlStringToUtf8(Booleans[I]), 'yes')
      else
        Props.SetValue(LandrixXmlStringToUtf8(Booleans[I]), 'no');
    end;
  if Option('cdata-section-elements', 'xs:QName*') then
    Props.AddCDataElements(ClarkNames);
  { a zero-length string is absent, as the empty sequence }
  if Option('doctype-public', 'xs:string?') and (V.Items[0].Text <> '') then
  begin
    { PubidChar of XML 1.0 only (Serialization 3.1 section 3): no tab, as
      the element form allows (its schema collapses white space) }
    S := V.Items[0].Text;
    for I := 1 to Length(S) do
      if not (S[I] in [#10, #13, ' ', 'a' .. 'z', 'A' .. 'Z', '0' .. '9', '-', '''', '(', ')', '+', ',', '.', '/',
        ':', '=', '?', ';', '!', '*', '#', '@', '$', '_', '%']) then
        Invalid('doctype-public', S);
    Props.SetValue('doctype-public', S);
  end;
  if Option('doctype-system', 'xs:string?') and (V.Items[0].Text <> '') then
    Checked('doctype-system', V.Items[0].Text);
  if Option('encoding', 'xs:string?') then
  begin
    { printable ASCII (SEPM0016); whether it is supported depends on the
      method (SerializeItems) }
    if not IsEncodingName(V.Items[0].Text) then
      Invalid('encoding', V.Items[0].Text);
    Props.SetValue('encoding', V.Items[0].Text);
  end;
  { the default 5 is set by SerializeItems; checked against the method
    there }
  if Option('html-version', 'xs:decimal?') then
    Props.SetValue('html-version', LandrixXmlFormatDecimal(ItemDecimal(V.Items[0])));
  { any string, '#absent' too (F&O 3.1 section 14.7.3 gives it no special
    meaning in the map; Saxon difference: serialize-item-separator-absent,
    Saxon takes '#absent' as no item-separator) }
  if Option('item-separator', 'xs:string?') then
    Props.SetValue('item-separator', V.Items[0].Text);
  MethodOption('json-node-output-method', 'xml|xhtml|html|text');
  if Option('media-type', 'xs:string?') then
  begin
    if BadMediaType(V.Items[0].Text) then
      Invalid('media-type', V.Items[0].Text);
    Props.SetValue('media-type', V.Items[0].Text);
  end;
  if Xp40 then
    MethodOption('method', 'xml|xhtml|html|text|json|adaptive|csv')
  else
    MethodOption('method', 'xml|xhtml|html|text|json|adaptive');
  if Option('normalization-form', 'xs:string?') then
  begin
    { an NMTOKEN (SEPM0016); an unknown form is SESU0011 when serializing }
    if not IsNmToken(V.Items[0].Text) then
      Invalid('normalization-form', V.Items[0].Text);
    Props.SetValue('normalization-form', V.Items[0].Text);
  end;
  if Option('standalone', 'xs:boolean?') then
  begin
    if ItemBoolean(V.Items[0]) then
      Props.SetValue('standalone', 'yes')
    else
      Props.SetValue('standalone', 'no');
  end;
  if Option('suppress-indentation', 'xs:QName*') then
    Props.AddElementNames('suppress-indentation', ClarkNames);
  if Option('use-character-maps', 'map(xs:string, xs:string)?') then
  begin
    { each key one character (SEPM0016), in the order of the map; the
      keys of a map differ, so the entries are taken as they are (the
      properties have no character map yet), in linear time }
    CheckContainer(V.Items[0]);
    ItemMap(V.Items[0]).GetEntries(Keys, Values);
    SetLength(Props.MapChars, Length(Keys));
    SetLength(Props.MapStrings, Length(Keys));
    for I := 0 to Integer(Length(Keys)) - 1 do
    begin
      CPs := LandrixXmlUtf8ToCodePoints(Keys[I].Text);
      if Length(CPs) <> 1 then
        Invalid('the key of use-character-maps', Keys[I].Text);
      Props.MapChars[I] := Cardinal(CPs[0]);
      Props.MapStrings[I] := Values[I].Items[0].Text;
    end;
  end;
  { checked against the method in SerializeItems }
  if Option('version', 'xs:string?') then
    Props.SetValue('version', V.Items[0].Text);
end;

{ The XML version and the encoding of Props for the output method Method
  (xml for a node of the adaptive method). The XML version of the xml and
  xhtml methods: 1.0 only; another one (1.1 too) is SESU0013
  (Serialization 3.1 sections 5.1.1 and 6.1.1); in the map form
  (FromMap) a value that is no VersionNum of XML ("1." and digits, no
  white space) is SEPM0016 first (section 5.1.1: the value MUST match
  VersionNum). The encoding: printable ASCII was checked; one the method
  does not write is SESU0007 (Serialization 3.1 sections 5.1.3 and 9.1.3;
  Saxon difference: json-encoding-check, Saxon accepts any encoding with
  the json method); UTF-16, which every serializer must support, is not
  supported here by the other methods (FOER0000) unless Utf16 (a node of
  the adaptive method, whose output is read back as characters) }
procedure CheckOutputSettings(Props: TXPathOutputProperties; const Method: TLandrixXmlUtf8; FromMap: Boolean;
  Utf16: Boolean = False);
var
  S: TLandrixXmlUtf8;
  Supported: Boolean;
begin
  if ((Method = 'xml') or (Method = 'xhtml')) and Props.Has('version') then
  begin
    S := Props.Value('version', '');
    if FromMap and not IsVersionNum(S) then
      Fail('SEPM0016', 'serialize(): version "' + LandrixXmlEscapeForMessage(S, 40) + '" is no XML version');
    S := Trimmed(S);
    if S <> '1.0' then
      Fail('SESU0013', 'serialize(): XML version ' + LandrixXmlEscapeForMessage(S, 40) + ' is not supported');
  end;
  if Props.Has('encoding') then
  begin
    if (Method = 'json') or (Method = 'csv') then
      Supported := JsonOutputEncoding(Props.Value('encoding', '')) <> xoeNone
    else if Utf16 and IsUtf16Name(Props.Value('encoding', '')) then
      Supported := True
    else
      Supported := XPathOutputPropertyStatus('encoding', Trimmed(Props.Value('encoding', ''))) = xosSupported;
    if not Supported and IsUtf16Name(Props.Value('encoding', '')) then
      raise ELandrixXmlXPathError.CreateXPathAt(xecUnsupported, 'FOER0000', 'serialize(): the encoding ' +
        LandrixXmlUtf8ToString(Props.Value('encoding', '')) + ' is not supported with the method ' +
        LandrixXmlUtf8ToString(Method), 0, 0);
    if not Supported then
      Fail('SESU0007', 'serialize(): the encoding ' + LandrixXmlEscapeForMessage(Props.Value('encoding', ''), 60) +
        ' is not supported');
  end;
end;

{ A limit (of a tree or the serializer) or an unsupported setting stays
  one, raised again as FOER0000 of fn:serialize; any other error is left
  to the caller (which raises it again) }
procedure SerializeError(E: ELandrixXmlError);
begin
  if not (E is ELandrixXmlXPathError) and ((E.Code = xecUnsupported) or (E.Code = xecLimit)) then
    raise ELandrixXmlXPathError.CreateXPathAt(E.Code, 'FOER0000', 'serialize(): ' + E.Message, 0, 0);
end;

{ Tree (a document) serialized with Props: XPathSerializeToString with
  the stack the evaluation has left }
function TLandrixXmlXPathEvaluator.SerializeTreeText(Tree: TLandrixXmlXPathTree; Props, Prepared: TObject):
  TLandrixXmlUtf8;
var
  Budget, Used: Integer;
begin
  { the stack the evaluation has left (0: the serializer's default) }
  Budget := 0;
  if FMaxStackBytes > 0 then
  begin
    Budget := FMaxStackBytes;
    if FEvalStackBase <> nil then
    begin
      Used := LandrixXmlStackUsed(FEvalStackBase, @Budget);
      if Used >= 0 then
        Budget := FMaxStackBytes - Used;
    end;
    if Budget < 1 then
      Budget := 1;
  end;
  Result := XPathSerializeToString(Tree, TXPathOutputProperties(Props), Budget, TXPathOutputPrepared(Prepared));
end;

{ The node Node copied into Tree (being built): a document node by its
  children, an attribute or namespace node SENR0001 }
procedure TLandrixXmlXPathEvaluator.CopyNodeInto(Tree: TLandrixXmlXPathTree; Node: Integer);
var
  Source: TLandrixXmlXPathTree;
  Base: Integer;
begin
  if IsNamespaceNode(Node) then
    FailParams('SENR0001', 'an attribute or namespace node cannot be serialized');
  Source := TreeOf(Node, Base);
  Node := Node - Base;
  case Source.Kind[Node] of
    xnkDocument:
      CopyNodes(Source, Node + 1, Source.SubtreeEnd[Node], Tree, False);
    xnkElement:
      CopyNodes(Source, Node, Source.SubtreeEnd[Node], Tree, True);
    xnkText, xnkComment, xnkProcessingInstruction:
      CopyNodes(Source, Node, Node, Tree, False);
  else
    FailParams('SENR0001', 'an attribute or namespace node cannot be serialized');
  end;
end;

{ The node Node serialized alone with the method Method (xml, xhtml, html
  or text), omit-xml-declaration yes and indent no, no other parameter
  (a node in the json method) }
function TLandrixXmlXPathEvaluator.SerializeNodeText(Node: Integer; const Method: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Props: TXPathOutputProperties;
  Tree: TLandrixXmlXPathTree;
begin
  Tree := nil;
  Props := TXPathOutputProperties.Create;
  try
    Props.SetValue('method', Method);
    Props.SetValue('omit-xml-declaration', 'yes');
    Props.SetValue('indent', 'no');
    try
      Tree := TLandrixXmlXPathTree.Create;
      Tree.BeginBuild(True);
      CopyNodeInto(Tree, Node);
      Tree.EndBuild;
      Result := SerializeTreeText(Tree, Props, nil);
    except
      on E: ELandrixXmlError do
      begin
        SerializeError(E);
        raise;
      end;
    end;
  finally
    Tree.Free;
    Props.Free;
  end;
end;

{ An xs:double as the adaptive method writes it (Serialization 3.1
  section 10: format-number with the picture
  '0.0##########################e0'): the fewest significant digits, at
  least two, of a decimal that reads back as D (of two such the one
  nearer to D, on a tie the even one; MinDigits: at least this many, 1 for
  canonical JSON), one digit before the point, the
  others after it without trailing zeros (at least one), "e" and the
  exponent ("1.0e0", "1.5e-7", "-0.0e0", "1.0e23"); NaN, INF and -INF as
  they are. Found from the exact decimal value of D by rounding it down
  and up to 2, 3, ... digits (17 always suffice). }
function AdaptiveDouble(const D: TLandrixXmlDouble; MinDigits: Integer = 2): TLandrixXmlUtf8;
var
  S, Digits, Sign, Lower, Upper, Best, Rest: TLandrixXmlUtf8;
  I, K, Exp, IntLen, Lead, UpperExp, BestExp: Integer;
  LowOk, UpOk, TakeUpper: Boolean;

  { Sign, the digits Ds (the first before the point) and the exponent X
    as a double lexical form }
  function Lexical(const Ds: TLandrixXmlUtf8; X: Integer): TLandrixXmlUtf8;
  begin
    Result := Sign + Copy(Ds, 1, 1) + '.' + Copy(Ds, 2, MaxInt) + 'e' + LandrixXmlStringToUtf8(IntToStr(X));
  end;

  function ReadsBack(const Ds: TLandrixXmlUtf8; X: Integer): Boolean;
  begin
    Result := LandrixXmlDoubleCompare(LandrixXmlDoubleParse(Lexical(Ds, X)), D) = 0;
  end;

begin
  if LandrixXmlDoubleIsNaN(D) then
  begin
    Result := 'NaN';
    Exit;
  end;
  if LandrixXmlDoubleIsInfinite(D) then
  begin
    if LandrixXmlDoubleSignBit(D) then
      Result := '-INF'
    else
      Result := 'INF';
    Exit;
  end;
  Sign := '';
  if LandrixXmlDoubleSignBit(D) then
    Sign := '-';
  if LandrixXmlDoubleIsZero(D) then
  begin
    Result := Sign + '0.0e0';
    Exit;
  end;
  { the exact value ("-0.00123", "99999999999999991611392") as its
    significant digits and the exponent of the first one }
  S := LandrixXmlFormatDecimal(LandrixXmlDoubleToDecimal(D));
  I := 1;
  if (S <> '') and (S[1] = '-') then
    I := 2;
  IntLen := 0;
  while (I + IntLen <= Length(S)) and (S[I + IntLen] <> '.') do
    Inc(IntLen);
  Digits := Copy(S, I, IntLen) + Copy(S, I + IntLen + 1, MaxInt);
  Lead := 1;
  while (Lead < Length(Digits)) and (Digits[Lead] = '0') do
    Inc(Lead);
  Exp := IntLen - Lead;
  Digits := Copy(Digits, Lead, MaxInt);
  while (Length(Digits) > 1) and (Digits[Length(Digits)] = '0') do
    SetLength(Digits, Length(Digits) - 1);
  Best := Digits;
  BestExp := Exp;
  K := MinDigits;
  while K < Length(Digits) do
  begin
    { rounded down: the first K digits; up: one unit more in the last
      (a carry over all nines gives one digit more and a higher exponent) }
    Lower := Copy(Digits, 1, K);
    Upper := Lower;
    UpperExp := Exp;
    I := K;
    while (I >= 1) and (Upper[I] = '9') do
    begin
      Upper[I] := '0';
      Dec(I);
    end;
    if I >= 1 then
      Upper[I] := AnsiChar(Ord(Upper[I]) + 1)
    else
    begin
      Upper := '1' + Upper;
      Inc(UpperExp);
    end;
    LowOk := ReadsBack(Lower, Exp);
    UpOk := ReadsBack(Upper, UpperExp);
    if LowOk or UpOk then
    begin
      { both: the nearer one (the rest of the digits against one half of
        the last unit; Digits has no trailing zero), on a tie the even one }
      TakeUpper := UpOk;
      if LowOk and UpOk then
      begin
        Rest := Copy(Digits, K + 1, MaxInt);
        if Rest[1] <> '5' then
          TakeUpper := Rest[1] > '5'
        else if Length(Rest) > 1 then
          TakeUpper := True
        else
          TakeUpper := (Ord(Lower[K]) - Ord('0')) mod 2 = 1;
      end;
      if TakeUpper then
      begin
        Best := Upper;
        BestExp := UpperExp;
      end
      else
      begin
        Best := Lower;
        BestExp := Exp;
      end;
      Break;
    end;
    Inc(K);
  end;
  while (Length(Best) > 1) and (Best[Length(Best)] = '0') do
    SetLength(Best, Length(Best) - 1);
  if Length(Best) = 1 then
    Best := Best + '0';
  Result := Lexical(Best, BestExp);
end;

{ the name of the primitive type of an atomic value of kind Kind that the
  adaptive method writes as a constructor call (xs:float, the dates and
  times, durations, binary types) }
function AdaptivePrimitive(Kind: TLandrixXmlXPathItemKind): TLandrixXmlUtf8;
begin
  case Kind of
    xikDuration, xikYearMonthDuration, xikDayTimeDuration:
      Result := 'xs:duration';
    xikDateTimeStamp:
      Result := 'xs:dateTime';
  else
    Result := LandrixXmlStringToUtf8(LandrixXmlXPathAtomicTypeName(Kind));
  end;
end;

type
  { an open map or array of the adaptive method: its members (Arr, or the
    entries Keys and Values of a map), the next one (Index), and the
    member being written (Seq, its next item SeqIndex; InSeq while it is
    written, Paren: in parentheses) }
  TAdaptiveFrame = record
    IsMap: Boolean;
    Holder: TLandrixXmlXPathItem;
    Arr: TArrayValue;
    Keys: TLandrixXmlXPathItems;
    Values: TArrayMembers;
    Index: Integer;
    Count: Integer;
    Seq: TLandrixXmlXPathSequence;
    SeqIndex: Integer;
    InSeq: Boolean;
    Paren: Boolean;
  end;

{ fn:serialize with the method adaptive (Serialization 3.1 section 10):
  each item of Values (no sequence normalization), separated by
  item-separator (a line feed if absent): a document, element, text,
  comment or processing instruction node by the xml method (a tree of
  its own, the parameters of Props but byte-order-mark; CheckOutputSettings
  checks the version and the encoding then), an attribute name="value"
  as the xml method writes it in a start tag (XPathSerializeAttribute:
  escaped, normalized, the character map applied; Saxon difference:
  adaptive-attribute, Saxon writes the value without the character map
  and the normalization and characters the encoding lacks as they are),
  xs:string, xs:untypedAtomic and xs:anyURI (also their subtypes) in
  quotation marks, a quotation mark doubled, with the character map
  applied inside the quotation marks (to the doubled ones too) and
  normalized (normalization-form; Saxon difference:
  adaptive-normalization, Saxon does not normalize them), characters the
  encoding does not have as they are (the text method would raise
  SERE0008; the section leaves such cases implementation-defined),
  xs:boolean true() or false(), xs:integer and xs:decimal (also their
  subtypes) by fn:string, xs:double by AdaptiveDouble, xs:QName as an
  EQName (Q, the namespace URI in braces, the local name), any other
  atomic value as xs:TYPE("VALUE") (TYPE the primitive type), an array as
  [member,...] and a map as "map", then key:value,... in braces (in the
  order of the map), a member or value that is not one item in
  parentheses ("()", "(1,2)"), a function item as name#arity (the prefix
  fn, math, map, array or xs for the namespaces of these functions, an
  EQName for others) or (anonymous-function)#arity.
  XPath 4.0 (Rules40): a map without "map" before its brace, xs:QName as
  "#" and the name: the local one in no namespace, with the prefix of
  these functions for theirs, else as an EQName.
  byte-order-mark yes with UTF-8: one byte order mark at the start (Saxon
  difference: adaptive-byte-order-mark, Saxon writes one before each
  node and none before other items). indent applies to the nodes only.
  The maps and arrays are visited with an explicit stack, without
  recursion; the output grows by doubling (1 GB at most). }
function TLandrixXmlXPathEvaluator.SerializeAdaptive(const Values: TLandrixXmlXPathSequence; AProps: TObject;
  FromMap: Boolean): TLandrixXmlUtf8;
var
  Props, NodeProps: TXPathOutputProperties;
  { the character map and suppress-indentation, prepared once for all
    nodes }
  NodePrep: TXPathOutputPrepared;
  Output: TTextBuffer;
  Frames: array of TAdaptiveFrame;
  Top, I: Integer;
  Normalize, Checked: Boolean;
  Form: TLandrixXmlNormalizationForm;
  NF, Separator, Enc: TLandrixXmlUtf8;
  CharMap: TSortedCharacterMap;

  procedure Put(const S: TLandrixXmlUtf8);
  begin
    BufAdd(Output, PAnsiChar(S), TextLen(S));
  end;

  { S[Start + 1 .. Stop] (no mapped character) normalized }
  procedure PutRun(const S: TLandrixXmlUtf8; Start, Stop: Integer);
  var
    T: TLandrixXmlUtf8;
  begin
    if Stop <= Start then
      Exit;
    if Normalize then
    begin
      T := LandrixXmlNormalizeUtf8(Copy(S, Start + 1, Stop - Start), Form);
      Put(T);
    end
    else
      BufAdd(Output, PAnsiChar(S) + Start, Stop - Start);
  end;

  { S in quotation marks, a quotation mark doubled; inside them the
    characters of the character map replaced, the others normalized }
  procedure PutQuoted(const S: TLandrixXmlUtf8);
  var
    J, N, Len, Start, M: Integer;
    C: Cardinal;
    Q: TLandrixXmlUtf8;
  begin
    BufChar(Output, '"');
    Len := TextLen(S);
    Start := 0;
    J := 0;
    while J < Len do
    begin
      if S[J + 1] < #$80 then
      begin
        N := 1;
        C := Ord(S[J + 1]);
      end
      else
      begin
        N := LandrixXmlDecodeUtf8(PAnsiChar(S) + J, Len - J, C);
        if N = 0 then
        begin
          N := 1;
          C := $FFFD;
        end;
      end;
      M := -1;
      if CharMap.HasMap then
        M := CharacterMapIndex(CharMap, C);
      if (M >= 0) or (C = Ord('"')) then
      begin
        PutRun(S, Start, J);
        Start := J + N;
        if M >= 0 then
          Q := CharMap.Strings[M]
        else
          Q := '"';
        { a quotation mark doubled: written twice, mapped or not }
        if C = Ord('"') then
          Put(Q);
        Put(Q);
      end;
      Inc(J, N);
    end;
    PutRun(S, Start, Len);
    BufChar(Output, '"');
  end;

  { the checks of the xml method, once, before the first node }
  procedure CheckNodes;
  begin
    if Checked then
      Exit;
    CheckOutputSettings(Props, 'xml', FromMap, True);
    Checked := True;
  end;

  { a node by the xml method, so a character the encoding lacks in a
    comment or processing instruction is SERE0008 as there (Saxon
    difference: adaptive-comment-encoding, Saxon writes _NNN_ for it in a
    comment) }
  procedure PutNode(Node: Integer);
  var
    Source, Tree: TLandrixXmlXPathTree;
    Base: Integer;
  begin
    CheckNodes;
    if IsNamespaceNode(Node) then
    begin
      { as the declaration }
      if NamespacePrefix(Node) = '' then
        Put(XPathSerializeAttribute('xmlns', NamespaceUri(Node), NodeProps, NodePrep))
      else
        Put(XPathSerializeAttribute('xmlns:' + NamespacePrefix(Node), NamespaceUri(Node), NodeProps, NodePrep));
      Exit;
    end;
    Source := TreeOf(Node, Base);
    if Source.Kind[Node - Base] = xnkAttribute then
    begin
      Put(XPathSerializeAttribute(Source.NameUtf8(Node - Base), Source.ValueUtf8(Node - Base), NodeProps,
        NodePrep));
      Exit;
    end;
    Tree := TLandrixXmlXPathTree.Create;
    try
      Tree.BeginBuild(True);
      CopyNodeInto(Tree, Node);
      Tree.EndBuild;
      Put(SerializeTreeText(Tree, NodeProps, NodePrep));
    finally
      Tree.Free;
    end;
  end;

  { a name in a namespace, with its conventional prefix if it has one }
  procedure PutName(const Uri, Local: TLandrixXmlUtf8);
  begin
    if Uri = LandrixXmlXPathFunctionNamespace then
      Put('fn:' + Local)
    else if Uri = 'http://www.w3.org/2005/xpath-functions/math' then
      Put('math:' + Local)
    else if Uri = 'http://www.w3.org/2005/xpath-functions/map' then
      Put('map:' + Local)
    else if Uri = 'http://www.w3.org/2005/xpath-functions/array' then
      Put('array:' + Local)
    else if Uri = LandrixXmlXPathSchemaNamespace then
      Put('xs:' + Local)
    else
      Put('Q{' + Uri + '}' + Local);
  end;

  procedure PutFunction(const Item: TLandrixXmlXPathItem);
  var
    F: TFunctionValue;
  begin
    F := ItemFunction(Item);
    if F.LocalName = '' then
      Put('(anonymous-function)')
    else
      PutName(F.NamespaceUri, F.LocalName);
    Put('#' + LandrixXmlStringToUtf8(IntToStr(F.Arity)));
  end;

  procedure PutAtomic(const Item: TLandrixXmlXPathItem);
  var
    Q: TQNameValue;
  begin
    if IsStringLike(Item.Kind) then
      PutQuoted(Item.Text)
    else if Item.Kind = xikBoolean then
    begin
      if ItemBoolean(Item) then
        Put('true()')
      else
        Put('false()');
    end
    else if Item.Kind = xikDouble then
      Put(AdaptiveDouble(ItemDouble(Item)))
    else if IsNumeric(Item.Kind) and (Item.Kind <> xikFloat) then
      Put(ItemString(Item))
    else if Item.Kind = xikQName then
    begin
      Q := ItemQName(Item);
      if not Props.Rules40 then
        Put('Q{' + Q.NamespaceUri + '}' + Q.LocalName)
      else
      begin
        BufChar(Output, '#');
        if Q.NamespaceUri = '' then
          Put(Q.LocalName)
        else
          PutName(Q.NamespaceUri, Q.LocalName);
      end;
    end
    else
      Put(AdaptivePrimitive(Item.Kind) + '("' + ItemString(Item) + '")');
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
    Frames[Top].InSeq := False;
    Frames[Top].Arr := nil;
    Frames[Top].Keys := nil;
    Frames[Top].Values := nil;
    Frames[Top].Seq := LandrixXmlXPathEmpty;
    if Frames[Top].IsMap then
    begin
      ItemMap(Item).GetEntries(Frames[Top].Keys, Frames[Top].Values);
      Frames[Top].Count := Integer(Length(Frames[Top].Keys));
      if not Props.Rules40 then
        Put('map');
      BufChar(Output, '{');
    end
    else if Item.Kind = xikJNode then
    begin
      { jtree(V), or jnode(K:V) with the key K: a frame whose one value is
        being read }
      Frames[Top].Seq := ItemJNode(Item).Value;
      Frames[Top].Count := 0;
      if ItemJNode(Item).FKey.Kind = xikNone then
        Put('jtree(')
      else
      begin
        Put('jnode(');
        PutAtomic(ItemJNode(Item).FKey);
        BufChar(Output, ':');
      end;
      Frames[Top].SeqIndex := 0;
      Frames[Top].InSeq := True;
      Frames[Top].Paren := Frames[Top].Seq.Count <> 1;
      if Frames[Top].Paren then
        BufChar(Output, '(');
    end
    else
    begin
      Frames[Top].Arr := ItemArray(Item);
      Frames[Top].Count := Frames[Top].Arr.Count;
      BufChar(Output, '[');
    end;
  end;

  { one item; a map, array or JNode is opened (its content follows) }
  procedure PutItem(const Item: TLandrixXmlXPathItem);
  begin
    if Item.Kind in [xikMap, xikArray, xikJNode] then
      Open(Item)
    else if Item.Kind = xikFunction then
      PutFunction(Item)
    else if Item.Kind = xikNode then
      PutNode(Item.Node)
    else
      PutAtomic(Item);
  end;

  { the maps and arrays opened by PutItem, written to their ends }
  procedure Drain;
  var
    J: Integer;
    Item: TLandrixXmlXPathItem;
  begin
    while Top >= 0 do
    begin
      if Frames[Top].InSeq then
      begin
        J := Frames[Top].SeqIndex;
        if J < Frames[Top].Seq.Count then
        begin
          if J > 0 then
            BufChar(Output, ',');
          Frames[Top].SeqIndex := J + 1;
          { a copy: opening a map or array may move Frames }
          Item := Frames[Top].Seq.Items[J];
          PutItem(Item);
          Continue;
        end;
        if Frames[Top].Paren then
          BufChar(Output, ')');
        Frames[Top].InSeq := False;
        Frames[Top].Seq := LandrixXmlXPathEmpty;
        Continue;
      end;
      J := Frames[Top].Index;
      if J >= Frames[Top].Count then
      begin
        { the end of the innermost map or array }
        if Frames[Top].IsMap then
          BufChar(Output, '}')
        else if Frames[Top].Holder.Kind = xikJNode then
          BufChar(Output, ')')
        else
          BufChar(Output, ']');
        Frames[Top].Keys := nil;
        Frames[Top].Values := nil;
        Frames[Top].Arr := nil;
        InitItem(Frames[Top].Holder, xikNone);
        Dec(Top);
        Continue;
      end;
      if J > 0 then
        BufChar(Output, ',');
      Frames[Top].Index := J + 1;
      if Frames[Top].IsMap then
      begin
        PutAtomic(Frames[Top].Keys[J]);
        BufChar(Output, ':');
        Frames[Top].Seq := Frames[Top].Values[J];
      end
      else
        Frames[Top].Seq := ArrayMember(Frames[Top].Arr, J);
      Frames[Top].SeqIndex := 0;
      Frames[Top].InSeq := True;
      Frames[Top].Paren := Frames[Top].Seq.Count <> 1;
      if Frames[Top].Paren then
        BufChar(Output, '(');
    end;
  end;

begin
  Props := TXPathOutputProperties(AProps);
  Frames := nil;
  Checked := False;
  BufInit(Output, MaxBufOutput);
  Top := -1;
  { normalization-form: as the other methods (SESU0011 for an unknown
    form, also without a node) }
  NF := Trimmed(Props.Value('normalization-form', 'none'));
  Normalize := NF <> 'none';
  Form := xnfNfc;
  if NF = 'NFD' then
    Form := xnfNfd
  else if NF = 'NFKC' then
    Form := xnfNfkc
  else if NF = 'NFKD' then
    Form := xnfNfkd
  else if Normalize and (NF <> 'NFC') then
    Fail('SESU0011', 'serialize(): unknown normalization form ' + LandrixXmlUtf8ToString(NF));
  if Props.Has('item-separator') then
    Separator := Props.Value('item-separator', '')
  else
    Separator := #10;
  { the byte order mark once, of UTF-8 only (as the other methods) }
  Enc := Trimmed(Props.Value('encoding', 'UTF-8'));
  for I := 1 to Length(Enc) do
    if Enc[I] in ['A' .. 'Z'] then
      Enc[I] := AnsiChar(Ord(Enc[I]) + 32);
  if (Props.Value('byte-order-mark', 'no') = 'yes') and ((Enc = 'utf-8') or (Enc = 'utf8')) then
  begin
    BufChar(Output, AnsiChar($EF));
    BufChar(Output, AnsiChar($BB));
    BufChar(Output, AnsiChar($BF));
  end;
  NodePrep := nil;
  NodeProps := Props.Clone;
  try
    NodeProps.SetValue('method', 'xml');
    NodeProps.SetValue('byte-order-mark', 'no');
    NodePrep := TXPathOutputPrepared.Create(NodeProps);
    CharacterMapOf(NodePrep, CharMap);
    for I := 0 to Values.Count - 1 do
    begin
      if I > 0 then
        Put(Separator);
      PutItem(Values.Items[I]);
      Drain;
    end;
  finally
    NodePrep.Free;
    NodeProps.Free;
  end;
  Result := BufText(Output);
end;

{ fn:serialize: Params is empty, an output:serialization-parameters
  element or a map (ReadSerializationMap), over the defaults method xml
  and omit-xml-declaration yes. The method json: SerializeJson. Else the
  items normalized into a document (Serialization 3.1 section 2: arrays
  replaced by their members, flattened; atomic values as text, adjacent
  ones separated by a space, or every two items by item-separator; a
  document node by its children; an attribute or namespace node, a map or
  a function item SENR0001), serialized with the parameters. XPath 4.0:
  the parameters of Serialization 4.0 besides, see
  LandrixXmlXPathFunctions40d.inc. }
function TLandrixXmlXPathEvaluator.SerializeItems(const Values, Params: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
var
  Props: TXPathOutputProperties;
  Tree, Source: TLandrixXmlXPathTree;
  Separator: TLandrixXmlUtf8;
  Method, S: TLandrixXmlUtf8;
  HasSeparator, PrevAtomic: Boolean;
  I, Base, Version: Integer;
  Items: TLandrixXmlXPathSequence;
  D: TLandrixXmlDecimal;
  FromMap: Boolean;
begin
  Tree := nil;
  FromMap := False;
  Props := TXPathOutputProperties.Create;
  try
    Props.SetValue('method', 'xml');
    Props.SetValue('omit-xml-declaration', 'yes');
    Props.Rules40 := Xp40;
    if Params.Count > 0 then
    begin
      if Params.Items[0].Kind = xikMap then
      begin
        Props.SetValue('indent', 'no');
        Props.SetValue('html-version', '5');
        if Xp40 then
          ReadSerializationMap40(Params.Items[0], Props);
        ReadSerializationMap(Params.Items[0], Props);
        FromMap := True;
      end
      else
      begin
        if IsNamespaceNode(Params.Items[0].Node) then
          Fail('XPTY0004', 'serialize(): the parameters are a namespace node, not an element or a map');
        Source := TreeOf(Params.Items[0].Node, Base);
        ReadSerializationParams(Source, Params.Items[0].Node - Base, Props);
      end;
    end;
    if Xp40 then
      DefaultParameters40(Props);
    Method := Props.Value('method', '');
    if Props.Has('html-version') then
    begin
      Version := LandrixXmlDecimalCompare(LandrixXmlParseDecimal(Props.Value('html-version', '')),
        LandrixXmlDecimalFromInt64(5));
      { the html method writes HTML5, and HTML 4 for 4.0 and 4.01
        (written so, as Saxon; the 4.0 of the map form is the decimal
        4): another requested version is SESU0013 (Serialization 3.1
        section 7.4.1); the xhtml method
        writes XHTML5 for html-version 5 (also the default of the map
        form: Saxon difference: serialize-map-html-version, Saxon writes
        XHTML 1 then), XHTML 1 for another version }
      S := Props.Value('html-version', '');
      if (Method = 'html') and (Version <> 0) and (S <> '4.0') and (S <> '4.01') then
        Fail('SESU0013', 'serialize(): HTML version ' + LandrixXmlUtf8ToString(S) +
          ' is not supported (5, 4.0 and 4.01 only)');
    end
    else if (Method = 'html') and Props.Has('version') then
    begin
      { no html-version (the element form): the requested version is
        version, 4.0 or 4.01 (HTML 4) or compared as a number ("5.00"
        is 5) and passed on as "5" }
      S := Trimmed(Props.Value('version', ''));
      if (S <> '4.0') and (S <> '4.01') then
      begin
        if not IsDecimalLexical(S) or not LandrixXmlTryParseDecimal(S, D) or
          (LandrixXmlDecimalCompare(D, LandrixXmlDecimalFromInt64(5)) <> 0) then
          Fail('SESU0013', 'serialize(): HTML version ' + LandrixXmlEscapeForMessage(S, 40) +
            ' is not supported (5, 4.0 and 4.01 only)');
        S := '5';
      end;
      Props.SetValue('version', S);
    end;
    { the version and the encoding; of the adaptive method only when it
      writes a node with the xml method (SerializeAdaptive); canonical
      output (XPath 4.0) ignores both }
    if (Method <> 'adaptive') and not (Props.Canonical and ((Method = 'xml') or (Method = 'xhtml') or
      (Method = 'json'))) then
      CheckOutputSettings(Props, Method, FromMap);
    if Method = 'adaptive' then
    begin
      try
        Result := SerializeAdaptive(Values, Props, FromMap);
      except
        on E: ELandrixXmlError do
        begin
          SerializeError(E);
          raise;
        end;
        { a backstop as with the json method }
        on EOutOfMemory do
          raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000',
            'serialize(): the adaptive output does not fit into memory', 0, 0);
      end;
      if Xp40 then
        Result := LineEndings40(Result, Props);
      Exit;
    end;
    if (Method = 'json') or (Method = 'csv') then
    begin
      try
        if Method = 'csv' then
        begin
          Result := SerializeCsv40(JValues(Values), Props);
          Exit;
        end;
        if Xp40 and (Props.Value('json-lines', 'no') = 'yes') then
          Result := SerializeJsonLines40(Values, Props)
        else
          Result := SerializeJson(Values, Props);
        if Xp40 then
          Result := LineEndings40(Result, Props);
      except
        on E: ELandrixXmlError do
        begin
          SerializeError(E);
          raise;
        end;
        { a best-effort backstop only: the output buffer stops at 1 GB
          with a limit error (BufReserve) before it allocates, but a
          32-bit process may still run out of memory below that (indented
          output of a deep nesting grows with the square of the depth) }
        on EOutOfMemory do
          raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000',
            'serialize(): the ' + LandrixXmlUtf8ToString(Method) + ' output does not fit into memory', 0, 0);
      end;
      Exit;
    end;
    HasSeparator := Props.Has('item-separator');
    Separator := Props.Value('item-separator', '');
    Items := LandrixXmlXPathFlattenArrays(Self, Values);
    try
      Tree := TLandrixXmlXPathTree.Create;
      Tree.BeginBuild(True);
      PrevAtomic := False;
      for I := 0 to Items.Count - 1 do
      begin
        if HasSeparator and (I > 0) then
          Tree.BuildText(Separator);
        if Items.Items[I].Kind = xikNode then
        begin
          CopyNodeInto(Tree, Items.Items[I].Node);
          PrevAtomic := False;
        end
        else if Items.Items[I].Kind = xikMap then
          FailParams('SENR0001', 'a map cannot be serialized')
        else if Items.Items[I].Kind in LandrixXmlXPathFunctionItemKinds then
          FailParams('SENR0001', 'a function item cannot be serialized')
        else
        begin
          if PrevAtomic and not HasSeparator then
            Tree.BuildText(' ');
          Tree.BuildText(ItemString(Items.Items[I]));
          PrevAtomic := True;
        end;
      end;
      Tree.EndBuild;
      Result := SerializeTreeText(Tree, Props, nil);
      if Xp40 then
        Result := LineEndings40(Result, Props);
    except
      on E: ELandrixXmlError do
      begin
        SerializeError(E);
        raise;
      end;
    end;
  finally
    Tree.Free;
    Props.Free;
  end;
end;
{ the json, csv or adaptive method of XSLT output (Props: method json, csv
  or adaptive; LandrixXmlXPathSerializeSequence): Values serialized as
  SerializeItems does it with these methods }
function TLandrixXmlXPathEvaluator.SerializeRaw(const Values: TLandrixXmlXPathSequence;
  AProps: TObject): TLandrixXmlUtf8;
var
  Props: TXPathOutputProperties;
  Method: TLandrixXmlUtf8;
begin
  Props := TXPathOutputProperties(AProps);
  Method := Props.Value('method', '');
  if (Method <> 'adaptive') and not (Props.Canonical and (Method = 'json')) then
    CheckOutputSettings(Props, Method, False);
  try
    if Method = 'adaptive' then
      Result := SerializeAdaptive(Values, Props, False)
    else if Method = 'csv' then
    begin
      Result := SerializeCsv40(JValues(Values), Props);
      Exit;
    end
    else if Props.Rules40 and (Props.Value('json-lines', 'no') = 'yes') then
      Result := SerializeJsonLines40(Values, Props)
    else
      Result := SerializeJson(Values, Props);
    if Props.Rules40 then
      Result := LineEndings40(Result, Props);
  except
    on E: ELandrixXmlError do
    begin
      SerializeError(E);
      raise;
    end;
    { a backstop as in SerializeItems }
    on EOutOfMemory do
      raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', 'serialization: the ' +
        LandrixXmlUtf8ToString(Method) + ' output does not fit into memory', 0, 0);
  end;
end;

{ fn:for-each, fn:filter (Second unused), fn:fold-left, fn:fold-right and
  fn:for-each-pair: the arguments converted to their declared types, the
  callback F coerced to its function type (in XPath 4.0 for-each, filter
  and for-each-pair pass it the position too). Each callback call goes
  through CallFunctionItem (MaxDepth, the stack budget, the evaluator
  checks); the items are visited in a loop, so a long input needs no
  stack (fold-right from the end). }
function TLandrixXmlXPathEvaluator.CallHigherOrder(Id: TLandrixXmlXPathFunctionId;
  const Input, Second, F: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  CallArgs: array of TLandrixXmlXPathSequence;
  R: TLandrixXmlXPathSequence;
  I, Count: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  CallArgs := nil;
  case Id of
    xfnForEach, xfnFilter:
      begin
        SetLength(CallArgs, 1);
        if Xp40 then
          SetLength(CallArgs, 2);
        for I := 0 to Input.Count - 1 do
        begin
          CallArgs[0] := SingleSeq(Input.Items[I]);
          if Length(CallArgs) > 1 then
            CallArgs[1] := SingleSeq(IntegerItemOf(Int64(I) + 1));
          R := CallFunctionItem(F.Items[0], CallArgs);
          if Id = xfnForEach then
            AppendAll(Result, R)
          else
          begin
            { the callback's result type is xs:boolean (coerced), in XPath
              4.0 xs:boolean? }
            if (R.Count = 0) and Xp40 then
              Continue;
            if (R.Count <> 1) or (R.Items[0].Kind <> xikBoolean) then
              Fail('XPTY0004', 'filter(): the function must return one xs:boolean');
            if ItemBoolean(R.Items[0]) then
              LandrixXmlXPathAppend(Result, Input.Items[I]);
          end;
        end;
      end;
    xfnFoldLeft:
      begin
        SetLength(CallArgs, 2);
        Result := Second;
        for I := 0 to Input.Count - 1 do
        begin
          CallArgs[0] := Result;
          CallArgs[1] := SingleSeq(Input.Items[I]);
          Result := CallFunctionItem(F.Items[0], CallArgs);
        end;
      end;
    xfnFoldRight:
      begin
        SetLength(CallArgs, 2);
        Result := Second;
        for I := Input.Count - 1 downto 0 do
        begin
          CallArgs[0] := SingleSeq(Input.Items[I]);
          CallArgs[1] := Result;
          Result := CallFunctionItem(F.Items[0], CallArgs);
        end;
      end;
  else
    { for-each-pair: up to the end of the shorter input }
    SetLength(CallArgs, 2);
    if Xp40 then
      SetLength(CallArgs, 3);
    Count := Input.Count;
    if Second.Count < Count then
      Count := Second.Count;
    for I := 0 to Count - 1 do
    begin
      CallArgs[0] := SingleSeq(Input.Items[I]);
      CallArgs[1] := SingleSeq(Second.Items[I]);
      if Length(CallArgs) > 2 then
        CallArgs[2] := SingleSeq(IntegerItemOf(Int64(I) + 1));
      AppendAll(Result, CallFunctionItem(F.Items[0], CallArgs));
    end;
  end;
end;

{ Argument K of the static call at node Index, converted to its declared
  type (a callback through function coercion) }
procedure TLandrixXmlXPathEvaluator.CallSigArg(Index, K: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Id: TLandrixXmlXPathFunctionId;
  T: TLandrixXmlXPathSequenceType;
begin
  Id := TLandrixXmlXPathFunctionId(FNodes[Index].Op);
  T := BuiltinSignature(Self, Id, Integer(Length(FNodes[Index].Children)), FExpr.Profile).Params[K];
  Output := Eval(FNodes[Index].Children[K], Context, Position, Size, ContextItem);
  { XPath 1.0 compatibility mode (a static call): the first item for a
    parameter of one item (the empty sequence stays for an optional
    one: the default collation of sort) }
  if Xp10 and ((Output.Count > 0) or (T.Occurrence <> xocOptional)) then
    Output := Argument10(Output, T);
  Output := ConvertTo(Output, T, LandrixXmlXPathFunctionName(Id) + '()', False);
end;

{ The functions that call a function item (for-each, filter, the folds,
  for-each-pair, sort, apply) and those of maps and arrays: apart from
  CallFunction, whose frame a recursion through them would need once per
  level. }
procedure TLandrixXmlXPathEvaluator.CallCallbackFunction(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Id: TLandrixXmlXPathFunctionId;
  Args: array of TLandrixXmlXPathSequence;
  I: Integer;
begin
  Id := TLandrixXmlXPathFunctionId(FNodes[Index].Op);
  Args := nil;
  SetLength(Args, Length(FNodes[Index].Children));
  for I := 0 to Integer(Length(Args)) - 1 do
    if (Id = xfnSort) and (I = 0) then
      Args[I] := Eval(FNodes[Index].Children[I], Context, Position, Size, ContextItem)
    else
      CallSigArg(Index, I, Context, Position, Size, ContextItem, Args[I]);
  case Id of
    xfnForEach, xfnFilter:
      Output := CallHigherOrder(Id, Args[0], LandrixXmlXPathEmpty, Args[1]);
    xfnFoldLeft, xfnFoldRight, xfnForEachPair:
      Output := CallHigherOrder(Id, Args[0], Args[1], Args[2]);
    xfnSort:
      CallSort(Args, Output);
    xfnApply:
      CallApply(Args[0], Args[1], Output);
    xfnMapMerge .. xfnMapForEach:
      Output := CallMapFunction(Id, Args);
  else
    Output := CallArrayFunction(Id, Args);
  end;
end;

{ fn:sort with the converted arguments Args }
procedure TLandrixXmlXPathEvaluator.CallSort(const Args: array of TLandrixXmlXPathSequence;
  var Output: TLandrixXmlXPathSequence);
var
  Coll: TLandrixXmlXPathCollation;
begin
  Coll := FExpr.Collation;
  if High(Args) > 0 then
    Coll := SortCollation(Args[1], 'sort()');
  if High(Args) > 1 then
    Output := SortSequence(Args[0], Args[2], Coll)
  else
    Output := SortSequence(Args[0], LandrixXmlXPathEmpty, Coll);
end;

{ fn:apply: the members of the array are the arguments (converted as in
  a dynamic call); in XPath 4.0 those the function has no parameter for
  are ignored }
procedure TLandrixXmlXPathEvaluator.CallApply(const F, Members: TLandrixXmlXPathSequence;
  var Output: TLandrixXmlXPathSequence);
var
  CallArgs: array of TLandrixXmlXPathSequence;
  I, Len: Integer;
begin
  CheckContainer(Members.Items[0]);
  Len := ItemArray(Members.Items[0]).Count;
  if Xp40 and (Len > ItemArity(F.Items[0])) then
    Len := ItemArity(F.Items[0]);
  if Len <> ItemArity(F.Items[0]) then
    Fail('FOAP0001', 'apply(): the array has ' + IntToStr(Len) + ' members, the function ' +
      ItemFunctionName(F.Items[0]) + ' takes ' + IntToStr(ItemArity(F.Items[0])) + ' arguments');
  CallArgs := nil;
  SetLength(CallArgs, Len);
  for I := 0 to Len - 1 do
    CallArgs[I] := ArrayMember(ItemArray(Members.Items[0]), I);
  Output := CallFunctionItem(F.Items[0], CallArgs);
end;

{ fn:min and fn:max (Max) of XPath 4.0 for the values V, at least one:
  one of them as it is (an xs:untypedAtomic as an xs:double), by the
  order of fn:compare; the first NaN decides, the values after it are not
  looked at. Coll: the collation of strings. Name: for messages }
function TLandrixXmlXPathEvaluator.Extreme40(const V: TLandrixXmlXPathSequence; Max: Boolean;
  Coll: TLandrixXmlXPathCollation;
  const Name: string): TLandrixXmlXPathSequence;
var
  I, Order: Integer;
  Best, Item, X, Y: TLandrixXmlXPathItem;
begin
  Best := V.Items[0];
  for I := 0 to V.Count - 1 do
  begin
    Item := V.Items[I];
    if Item.Kind = xikUntypedAtomic then
      Item := DoubleItem(ParseDouble(Item.Text, False));
    Order := 0;
    if I = 0 then
      Best := Item
    else
    begin
      X := Item;
      Y := Best;
      if Coll <> xclCodepoint then
        FoldPair(X, Y, Coll);
      try
        Order := CompareOrder40(X, Y, FImplicitTimeZone);
      except
        on E: ELandrixXmlXPathError do
        begin
          if E.XPathCode <> 'XPTY0004' then
            raise;
          Fail('FORG0006', Name + ': ' + KindName(X.Kind) + ' and ' + KindName(Y.Kind) + ' cannot be compared');
        end;
      end;
      if Max and (Order > 0) and (Order <> 2) or not Max and (Order < 0) then
        Best := Item;
    end;
    if (Item.Kind in [xikDouble, xikFloat]) and LandrixXmlDoubleIsNaN(ItemDouble(Item)) then
    begin
      Best := Item;
      Break;
    end;
  end;
  Result := SingleSeq(Best);
end;

{ The order of two sort keys of fn:sort (F&O 3.1 section 18.2.4): item
  by item; two NaN are equal, NaN comes before any other value (with no
  check of the other's type), otherwise "lt" both ways (XPTY0004 for
  values that cannot be compared, also equal ones such as two equal
  xs:QName); a key that ends first comes first. XPath 4.0: the order of
  fn:compare, which every type has. }
function TLandrixXmlXPathEvaluator.CompareSortKeys(const X, Y: TLandrixXmlXPathSequence): Integer;
var
  I: Integer;
  XNaN, YNaN: Boolean;
begin
  I := 0;
  if Xp40 then
    while (I < X.Count) and (I < Y.Count) do
    begin
      Result := CompareTotal40(X.Items[I], Y.Items[I], FImplicitTimeZone);
      if Result <> 0 then
        Exit;
      Inc(I);
    end;
  while (I < X.Count) and (I < Y.Count) do
  begin
    XNaN := (X.Items[I].Kind in [xikDouble, xikFloat]) and LandrixXmlDoubleIsNaN(ItemDouble(X.Items[I]));
    YNaN := (Y.Items[I].Kind in [xikDouble, xikFloat]) and LandrixXmlDoubleIsNaN(ItemDouble(Y.Items[I]));
    if XNaN <> YNaN then
    begin
      if XNaN then
        Result := -1
      else
        Result := 1;
      Exit;
    end;
    if not XNaN then
    begin
      if CompareAtomic(X.Items[I], Y.Items[I], xpcLt, False, FImplicitTimeZone) then
      begin
        Result := -1;
        Exit;
      end;
      if CompareAtomic(Y.Items[I], X.Items[I], xpcLt, False, FImplicitTimeZone) then
      begin
        Result := 1;
        Exit;
      end;
    end;
    Inc(I);
  end;
  if X.Count < Y.Count then
    Result := -1
  else if X.Count > Y.Count then
    Result := 1
  else
    Result := 0;
end;

{ The sort key of an item (fn:sort) or a member (array:sort) Value: Value
  atomized, or the result of the coerced key function Key; each
  xs:untypedAtomic as an xs:string. Coll: the strings as the
  collation compares them. }
function TLandrixXmlXPathEvaluator.SortKey(const Value, Key: TLandrixXmlXPathSequence;
  Coll: TLandrixXmlXPathCollation): TLandrixXmlXPathSequence;
var
  CallArgs: array of TLandrixXmlXPathSequence;
  J: Integer;
  Copied: Boolean;
begin
  if Key.Count > 0 then
  begin
    CallArgs := nil;
    SetLength(CallArgs, 1);
    CallArgs[0] := Value;
    { the coerced key function atomizes its result (F&O 3.1 section
      2.1): an array to its members, a map or another function item is
      FOTY0013, where Saxon reports XPTY0117 for a key of one such item.
      Saxon difference: sort-key-function }
    Result := CallFunctionItem(Key.Items[0], CallArgs);
  end
  else
    Result := Atomize(Value);
  Copied := False;
  for J := 0 to Result.Count - 1 do
    if (Result.Items[J].Kind = xikUntypedAtomic) or (Coll <> xclCodepoint) and IsStringLike(Result.Items[J].Kind) then
    begin
      { a copy first: the array may be shared }
      if not Copied then
        Result.Items := Copy(Result.Items, 0, Result.Count);
      Copied := True;
      Result.Items[J].Kind := xikString;
      if Coll <> xclCodepoint then
        Result.Items[J].Text := LandrixXmlXPathFoldCase(Result.Items[J].Text, Coll);
    end;
end;

{ The stable order of the sort keys Keys (CompareSortKeys): the
  positions, a merge sort from the bottom up (without recursion) }
function TLandrixXmlXPathEvaluator.SortOrder(const Keys: TLandrixXmlXPathSequences): TLandrixXmlXPathIntArray;
var
  Work, Swap: TLandrixXmlXPathIntArray;
  I, Count, Width, Lo, Mid, Hi, L, R, K: Integer;
begin
  Count := Integer(Length(Keys));
  Result := nil;
  Work := nil;
  Swap := nil;
  SetLength(Result, Count);
  SetLength(Work, Count);
  for I := 0 to Count - 1 do
    Result[I] := I;
  Width := 1;
  while Width < Count do
  begin
    Lo := 0;
    while Lo < Count do
    begin
      { clamped before the sum could pass MaxInt }
      if Width >= Count - Lo then
        Mid := Count
      else
        Mid := Lo + Width;
      if Width >= Count - Mid then
        Hi := Count
      else
        Hi := Mid + Width;
      L := Lo;
      R := Mid;
      K := Lo;
      while (L < Mid) and (R < Hi) do
      begin
        { the left one first unless the right one is less: stable }
        if CompareSortKeys(Keys[Result[R]], Keys[Result[L]]) < 0 then
        begin
          Work[K] := Result[R];
          Inc(R);
        end
        else
        begin
          Work[K] := Result[L];
          Inc(L);
        end;
        Inc(K);
      end;
      while L < Mid do
      begin
        Work[K] := Result[L];
        Inc(L);
        Inc(K);
      end;
      while R < Hi do
      begin
        Work[K] := Result[R];
        Inc(R);
        Inc(K);
      end;
      Lo := Hi;
    end;
    Swap := Result;
    Result := Work;
    Work := Swap;
    if Width > Count div 2 then
      Width := Count
    else
      Width := Width * 2;
  end;
end;

{ fn:sort: the keys of the items (SortKey), then their stable order }
function TLandrixXmlXPathEvaluator.SortSequence(const Input, Key: TLandrixXmlXPathSequence;
  Coll: TLandrixXmlXPathCollation): TLandrixXmlXPathSequence;
var
  Keys: TLandrixXmlXPathSequences;
  Order: TLandrixXmlXPathIntArray;
  I: Integer;
begin
  Keys := nil;
  SetLength(Keys, Input.Count);
  for I := 0 to Input.Count - 1 do
    Keys[I] := SortKey(SingleSeq(Input.Items[I]), Key, Coll);
  Order := SortOrder(Keys);
  Result.Items := nil;
  SetLength(Result.Items, Input.Count);
  Result.Count := Input.Count;
  for I := 0 to Input.Count - 1 do
    Result.Items[I] := Input.Items[Order[I]];
end;

{ The collation with the URI Collation, resolved against the static base
  URI; FOCH0002 for one that is not supported }
function TLandrixXmlXPathEvaluator.CollationOf(const Collation: TLandrixXmlUtf8;
  const FunctionName: string): TLandrixXmlXPathCollation;
var
  Uri: TLandrixXmlUtf8;
begin
  if LandrixXmlXPathCollationKnown(Collation, FExpr.Profile, Result) then
    Exit;
  Uri := ResolveUriReference(Collation, FExpr.BaseUri);
  if not LandrixXmlXPathCollationKnown(Uri, FExpr.Profile, Result) then
    Fail('FOCH0002', FunctionName + ': the collation ' + LandrixXmlUtf8ToString(Uri) + ' is not supported');
end;

{ The collation argument of fn:sort and array:sort: the default collation
  for the empty sequence }
function TLandrixXmlXPathEvaluator.SortCollation(const Collation: TLandrixXmlXPathSequence;
  const FunctionName: string): TLandrixXmlXPathCollation;
begin
  if Collation.Count > 0 then
    Result := CollationOf(Collation.Items[0].Text, FunctionName)
  else
    Result := FExpr.Collation;
end;

{ fn:function-lookup: the function Name#Arity of the static context of
  the expression (a user function, then a built-in of its profile) as a
  named function reference made in the focus of the call; the empty
  sequence if there is none }
function TLandrixXmlXPathEvaluator.LookupFunctionItem(const Name, Arity: TLandrixXmlXPathItem; Context: Integer;
  Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Node: TLandrixXmlXPathAstNode;
  V64: Int64;
begin
  Result := LandrixXmlXPathEmpty;
  { no function has a negative arity: the empty sequence, where Saxon
    gives a function item for -1. Saxon difference: function-lookup-arity }
  if not LandrixXmlDecimalTryToInt64(ItemDecimal(Arity), V64) or (V64 < 0) or (V64 > MaxInt) then
    Exit;
  if FExpr.LookupFunction(ItemQName(Name).NamespaceUri, ItemQName(Name).LocalName, ItemQName(Name).Prefix,
    Integer(V64), Node) then
    Result := SingleSeq(FunctionRefItem(Node, Context, Position, Size, ContextItem));
end;

{ fn:collation-key of S as the collation compares it: the octets of the UTF-8
  form as xs:base64Binary. Two keys are equal exactly for equal strings
  and compare as the code points of the strings do. }
function CodepointCollationKey(const S: TLandrixXmlUtf8): TLandrixXmlXPathItem;
const
  HexDigits: array[0..15] of AnsiChar = '0123456789ABCDEF';
var
  Hex: TLandrixXmlUtf8;
  I: Integer;
begin
  Hex := '';
  SetLength(Hex, 2 * Length(S));
  for I := 1 to Length(S) do
  begin
    Hex[2 * I - 1] := HexDigits[Ord(S[I]) shr 4];
    Hex[2 * I] := HexDigits[Ord(S[I]) and 15];
  end;
  Result := StringItem(xikBase64Binary, HexToBase64(Hex));
end;

{ fn:parse-ietf-date (F&O 3.1 section 9.9.1): the formats of RFC 822,
  RFC 850, RFC 1123 and of asctime() as one grammar,

    input    ::= S? (dayname ","? S)? ((datespec S time) | asctime) S?
    datespec ::= daynum dsep monthname dsep year
    asctime  ::= monthname dsep daynum S time S year
    dsep     ::= S | (S? "-" S?)
    time     ::= hours ":" minutes (":" seconds ("." digit+)?)? (S? timezone)?
    timezone ::= tzname | tzoffset (S? "(" S? tzname S? ")")?
    tzoffset ::= ("+" | "-") digit digit? ":"? (digit digit)?

  with names in any case; the day name is not compared with the date, a
  year of two digits is one of 1900 to 1999, no time zone means UTC.
  FORG0010 for anything else. Seconds with a fraction may end the input
  (the production "seconds"; Saxon raises FORG0010 for them at the end
  of the datespec form. Saxon difference: ietf-date-fraction). The year
  0000 is "treated as given" (Saxon gives the year -0001. Saxon
  difference: ietf-date-year-zero). }
function ParseIetfDate(const S: TLandrixXmlUtf8): TLandrixXmlXPathItem;
const
  DayNames: array[0..13] of string = ('mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun', 'monday', 'tuesday',
    'wednesday', 'thursday', 'friday', 'saturday', 'sunday');
  MonthNames: array[1..12] of string = ('jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct',
    'nov', 'dec');
  ZoneNames: array[0..10] of string = ('ut', 'utc', 'gmt', 'est', 'edt', 'cst', 'cdt', 'mst', 'mdt', 'pst', 'pdt');
  ZoneHours: array[0..10] of Integer = (0, 0, 0, -5, -4, -6, -5, -7, -6, -8, -7);
var
  P, L, I, N, Day, Month, Year, Hour, Minute, Second, Zone, ZoneMinutes: Integer;
  First, Fraction, Text: TLandrixXmlUtf8;
  HasZone, Asctime: Boolean;

  procedure Invalid;
  begin
    Fail('FORG0010', 'parse-ietf-date(): ''' + LandrixXmlEscapeForMessage(S, 60) + ''' is no date and time');
  end;

  { white space is skipped; True if there was some }
  function Space: Boolean;
  begin
    Result := False;
    while (P <= L) and (S[P] in [#9, #10, #13, ' ']) do
    begin
      Inc(P);
      Result := True;
    end;
  end;

  function Next: AnsiChar;
  begin
    if P <= L then
      Result := S[P]
    else
      Result := #0;
  end;

  procedure Expect(C: AnsiChar);
  begin
    if Next <> C then
      Invalid;
    Inc(P);
  end;

  { the letters from P on in lower case }
  function Letters: TLandrixXmlUtf8;
  var
    Start, J: Integer;
  begin
    Start := P;
    while (P <= L) and (S[P] in ['A'..'Z', 'a'..'z']) do
      Inc(P);
    Result := Copy(S, Start, P - Start);
    for J := 1 to Length(Result) do
      if Result[J] in ['A'..'Z'] then
        Result[J] := AnsiChar(Ord(Result[J]) + 32);
  end;

  { the number of Min to Max digits from P on (every digit there counts) }
  function Number(Min, Max: Integer; out Count: Integer): Integer;
  begin
    Result := 0;
    Count := 0;
    while (P <= L) and (S[P] in ['0'..'9']) do
    begin
      Inc(Count);
      if Count > Max then
        Invalid;
      Result := Result * 10 + Ord(S[P]) - Ord('0');
      Inc(P);
    end;
    if Count < Min then
      Invalid;
  end;

  procedure Separator;
  var
    Some: Boolean;
  begin
    Some := Space;
    if Next = '-' then
    begin
      Inc(P);
      Space;
    end
    else if not Some then
      Invalid;
  end;

  procedure MonthName(const Name: TLandrixXmlUtf8);
  var
    J: Integer;
  begin
    Month := 0;
    for J := 1 to 12 do
      if LandrixXmlStringToUtf8(MonthNames[J]) = Name then
        Month := J;
    if Month = 0 then
      Invalid;
  end;

  procedure YearNumber;
  begin
    Year := Number(2, 4, N);
    if N = 3 then
      Invalid;
    if N = 2 then
      Inc(Year, 1900);
  end;

  function ZoneName(const Name: TLandrixXmlUtf8): Integer;
  var
    J: Integer;
  begin
    Result := -1;
    for J := 0 to High(ZoneNames) do
      if LandrixXmlStringToUtf8(ZoneNames[J]) = Name then
        Result := J;
    if Result < 0 then
      Invalid;
  end;

  { the time zone at P, if there is one }
  procedure TimeZone;
  var
    Negative: Boolean;
    Saved, H, M: Integer;
  begin
    if Next in ['A'..'Z', 'a'..'z'] then
    begin
      Zone := 60 * ZoneHours[ZoneName(Letters)];
      HasZone := True;
    end
    else if Next in ['+', '-'] then
    begin
      Negative := Next = '-';
      Inc(P);
      H := Number(1, 4, N);
      M := 0;
      if N > 2 then
      begin
        M := H mod 100;
        H := H div 100;
      end
      else if Next = ':' then
      begin
        Inc(P);
        if Next in ['0'..'9'] then
          M := Number(2, 2, N);
      end;
      if (M > 59) or (H * 60 + M > 14 * 60) then
        Invalid;
      Zone := H * 60 + M;
      if Negative then
        Zone := -Zone;
      HasZone := True;
      { the name in parentheses says nothing more }
      Saved := P;
      Space;
      if Next = '(' then
      begin
        Inc(P);
        Space;
        ZoneName(Letters);
        Space;
        Expect(')');
      end
      else
        P := Saved;
    end;
  end;

  procedure ClockTime;
  var
    Saved: Integer;
  begin
    Hour := Number(1, 2, N);
    Expect(':');
    Minute := Number(2, 2, N);
    Second := 0;
    Fraction := '';
    if Next = ':' then
    begin
      Inc(P);
      Second := Number(2, 2, N);
      if Next = '.' then
      begin
        Inc(P);
        Saved := P;
        while (P <= L) and (S[P] in ['0'..'9']) do
          Inc(P);
        if P = Saved then
          Invalid;
        Fraction := Copy(S, Saved, P - Saved);
      end;
    end;
    HasZone := False;
    Zone := 0;
    Saved := P;
    Space;
    TimeZone;
    if not HasZone then
      P := Saved;
  end;

  function Digits(Value, Width: Integer): TLandrixXmlUtf8;
  begin
    Result := LandrixXmlStringToUtf8(IntToStr(Value));
    while Length(Result) < Width do
      Result := '0' + Result;
  end;

begin
  P := 1;
  L := Length(S);
  Space;
  Asctime := False;
  if Next in ['A'..'Z', 'a'..'z'] then
  begin
    First := Letters;
    N := -1;
    for I := 0 to High(DayNames) do
      if LandrixXmlStringToUtf8(DayNames[I]) = First then
        N := I;
    if N >= 0 then
    begin
      if Next = ',' then
        Inc(P);
      if not Space then
        Invalid;
      if Next in ['A'..'Z', 'a'..'z'] then
      begin
        Asctime := True;
        First := Letters;
      end;
    end
    else
      Asctime := True;
  end;
  if Asctime then
  begin
    MonthName(First);
    Separator;
    Day := Number(1, 2, N);
    if not Space then
      Invalid;
    ClockTime;
    if not Space then
      Invalid;
    YearNumber;
  end
  else
  begin
    Day := Number(1, 2, N);
    Separator;
    MonthName(Letters);
    Separator;
    YearNumber;
    if not Space then
      Invalid;
    ClockTime;
  end;
  Space;
  if P <= L then
    Invalid;
  if (Day < 1) or (Day > DaysInMonth(Year, Month)) or (Minute > 59) or (Second > 59) then
    Invalid;
  { 24:00:00 is the start of the next day }
  if Hour = 24 then
  begin
    if (Minute <> 0) or (Second <> 0) then
      Invalid;
    for I := 1 to Length(Fraction) do
      if Fraction[I] <> '0' then
        Invalid;
    Fraction := '';
  end
  else if Hour > 23 then
    Invalid;
  Text := Digits(Year, 4) + '-' + Digits(Month, 2) + '-' + Digits(Day, 2) + 'T' + Digits(Hour, 2) + ':' +
    Digits(Minute, 2) + ':' + Digits(Second, 2);
  if Fraction <> '' then
    Text := Text + '.' + Fraction;
  if Zone = 0 then
    Text := Text + 'Z'
  else
  begin
    ZoneMinutes := Abs(Zone);
    if Zone < 0 then
      Text := Text + '-'
    else
      Text := Text + '+';
    Text := Text + Digits(ZoneMinutes div 60, 2) + ':' + Digits(ZoneMinutes mod 60, 2);
  end;
  Result := ParseDateKind(Text, xikDateTime, False);
end;

procedure FailOption40(const Code, Name: string); forward;
function HasXInclude(Tree: TLandrixXmlXPathTree): Boolean; forward;

function TLandrixXmlXPathEvaluator.CallFunction(Index: Integer; Context, Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  N: ^TLandrixXmlXPathAstNode;
  Id: TLandrixXmlXPathFunctionId;
  ArgCount, K: Integer;
  { the value the procedures for XPath 4.0 give }
  Value40: TLandrixXmlXPathSequence;
  S: TLandrixXmlUtf8;
  Item, Acc: TLandrixXmlXPathItem;
  Re: TLandrixXmlRegex;
  { the collation of the call }
  Coll: TLandrixXmlXPathCollation;
  Name: string;
  OwnTree: TLandrixXmlXPathTree;

  function Arg(K: Integer): TLandrixXmlXPathSequence;
  begin
    Result := Eval(FNodes[Index].Children[K], Context, Position, Size, ContextItem);
  end;

  { argument K converted to its declared type (a callback through
    function coercion) }
  function SigArg(K: Integer): TLandrixXmlXPathSequence;
  begin
    Result := LandrixXmlXPathEmpty;
    CallSigArg(Index, K, Context, Position, Size, ContextItem, Result);
  end;

  { argument K is the literal () }
  function LiteralEmpty(K: Integer): Boolean;
  begin
    Result := FNodes[FNodes[Index].Children[K]].Kind = xakEmpty;
  end;

  function ContextSeq: TLandrixXmlXPathSequence;
  begin
    if ContextItem.Count > 0 then
      Result := ContextItem
    else if Context >= 0 then
      Result := LandrixXmlXPathNodeItem(Context)
    else
    begin
      if ContextItem.Items = nil then
        Fail('XPDY0002', Name + ': the context item is absent');
      Result := LandrixXmlXPathEmpty;
    end;
  end;

  { an optional single atomic argument }
  function OptAtom(K: Integer; out Value: TLandrixXmlXPathItem): Boolean;
  var
    V: TLandrixXmlXPathSequence;
  begin
    if Xp10 then
      V := Atomize(FirstOnly(Arg(K)))
    else
      V := Atomize(Arg(K));
    if V.Count > 1 then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' has more than one item');
    Result := V.Count = 1;
    if Result then
      Value := V.Items[0];
  end;

  { an optional single atomic argument of type xs:string?: in XPath 1.0
    compatibility mode fn:string of the first item, '' for the empty
    sequence (as Saxon for an empty node selection); a literal () stays
    empty (Saxon decides that when compiling) }
  function OptStr(K: Integer; out Value: TLandrixXmlXPathItem): Boolean;
  begin
    if not Xp10 or LiteralEmpty(K) then
    begin
      Result := OptAtom(K, Value);
      Exit;
    end;
    Value := StringItem(xikString, String10(Arg(K)));
    Result := True;
  end;

  { the argument of a constructor function (a cast): at most one atomic
    value, also in XPath 1.0 compatibility mode (as Saxon) }
  function CastArg(K: Integer; out Value: TLandrixXmlXPathItem): Boolean;
  var
    V: TLandrixXmlXPathSequence;
  begin
    V := Atomize(Arg(K));
    if V.Count > 1 then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' has more than one item');
    Result := V.Count = 1;
    if Result then
      Value := V.Items[0];
  end;

  { an xs:string? argument: '' for the empty sequence }
  function StrArg(K: Integer): TLandrixXmlUtf8;
  var
    V: TLandrixXmlXPathItem;
  begin
    if Xp10 then
    begin
      Result := String10(Arg(K));
      Exit;
    end;
    Result := '';
    if not OptAtom(K, V) then
      Exit;
    if not IsStringLike(V.Kind) then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' is ' + KindName(V.Kind) + ', not xs:string');
    Result := V.Text;
  end;

  { an xs:string argument that must not be empty; in XPath 1.0
    compatibility mode fn:string of the first item, but a literal () is a
    type error (as Saxon, which checks it when compiling) }
  function ReqStrArg(K: Integer): TLandrixXmlUtf8;
  var
    V: TLandrixXmlXPathItem;
  begin
    if Xp10 and not LiteralEmpty(K) then
    begin
      Result := String10(Arg(K));
      Exit;
    end;
    if not OptAtom(K, V) then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' must not be empty');
    if not IsStringLike(V.Kind) then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' is ' + KindName(V.Kind) + ', not xs:string');
    Result := V.Text;
  end;

  { an xs:double argument (untypedAtomic and other numbers converted) }
  function DoubleArg(K: Integer): TLandrixXmlDouble;
  var
    V: TLandrixXmlXPathItem;
  begin
    if Xp10 then
    begin
      Result := ToDouble(Number10(Arg(K)));
      Exit;
    end;
    if not OptAtom(K, V) then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' is empty');
    V := NumericOperand(V, Xp20);
    Result := ToDouble(V);
  end;

  { XPath 4.0: the positions First to Last from 1 to Count that the
    arguments 2 and 3 of substring() and subsequence() take; False if
    there is none }
  function Bounds40(Count: Integer; out First, Last: Integer): Boolean;
  var
    V, L: TLandrixXmlXPathItem;
    HasLength: Boolean;
  begin
    if not OptAtom(1, V) then
      Fail('XPTY0004', Name + ': argument 2 is empty');
    V := NumericOperand(V, False);
    HasLength := (ArgCount > 2) and OptAtom(2, L);
    if HasLength then
      L := NumericOperand(L, False);
    Result := Positions40(V, L, HasLength, Count, First, Last);
  end;

  { the precision of round() and round-half-to-even(): beyond the Integer
    range the nearest Integer, which keeps every digit or none just as well }
  function PrecisionArg(K: Integer): Integer;
  var
    V: TLandrixXmlXPathItem;
    I64: Int64;
  begin
    if not OptAtom(K, V) then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' is empty');
    if V.Kind = xikUntypedAtomic then
      V := CastTo(V, xikInteger, Xp20);
    if BasicKind(V.Kind) <> xikInteger then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' must be an integer');
    if not LandrixXmlDecimalTryToInt64(ItemDecimal(V), I64) then
      if LandrixXmlDecimalSign(ItemDecimal(V)) > 0 then
        I64 := High(Int64)
      else
        I64 := Low(Int64);
    if I64 > High(Integer) then
      Result := High(Integer)
    else if I64 < Low(Integer) then
      Result := Low(Integer)
    else
      Result := Integer(I64);
  end;

  { an xs:integer position (remove, insert-before): beyond Int64 the
    nearest Int64, which is outside every sequence just as well }
  function PositionArg(K: Integer): Int64;
  var
    V: TLandrixXmlXPathItem;
  begin
    if not OptAtom(K, V) then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' is empty');
    if V.Kind = xikUntypedAtomic then
      V := CastTo(V, xikInteger, Xp20);
    if BasicKind(V.Kind) <> xikInteger then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' must be an integer');
    if not LandrixXmlDecimalTryToInt64(ItemDecimal(V), Result) then
      if LandrixXmlDecimalSign(ItemDecimal(V)) > 0 then
        Result := High(Int64)
      else
        Result := -High(Int64);
  end;

  { the document node with this URI (doc(), doc-available(), document()):
    a document added with AddDocument, else the evaluator's own document
    if the URI is its base URI (LoadFromFile: the file URI), as Saxon
    finds a loaded document by its URI; -1 for none }
  function DocumentNode(const Uri: TLandrixXmlUtf8): Integer;
  var
    D: Integer;
  begin
    for D := 0 to FDocCount - 1 do
      if FDocNamed[D] and (FDocUris[D] = Uri) then
      begin
        Result := FDocBases[D];
        Exit;
      end;
    if (FTree.Kind[0] = xnkDocument) and (FTree.BaseUri <> '') and (FTree.BaseUri = Uri) then
      Result := 0
    else
      Result := -1;
  end;

  { the node argument of name(), local-name(), ...: -1 for the empty sequence }
  function NodeArg: Integer;
  var
    V: TLandrixXmlXPathSequence;
  begin
    if ArgCount = 0 then
      V := ContextSeq
    else
      V := Arg(0);
    if Xp10 then
      V := FirstOnly(V);
    Result := -1;
    if V.Count = 0 then
      Exit;
    if (V.Count > 1) or (V.Items[0].Kind <> xikNode) then
      Fail('XPTY0004', Name + ': a single node was expected');
    Result := V.Items[0].Node;
  end;

  { NodeArg for a function that takes JNodes too: -2 for one, which V then
    holds }
  function GNodeArg(var V: TLandrixXmlXPathSequence): Integer;
  begin
    if ArgCount = 0 then
      V := ContextSeq
    else
      V := Arg(0);
    if Xp10 then
      V := FirstOnly(V);
    Result := -1;
    if V.Count = 0 then
      Exit;
    if (V.Count > 1) or (V.Items[0].Kind <> xikNode) and ((V.Items[0].Kind <> xikJNode) or not Xp40) then
      Fail('XPTY0004', Name + ': a single node was expected');
    if V.Items[0].Kind = xikNode then
      Result := V.Items[0].Node
    else
    begin
      CheckContainer(V.Items[0]);
      Result := -2;
    end;
  end;

  { an element() argument (one element node); OwnTree and K (the tree's
    first node) are set for it }
  function ElementArg(Arg0: Integer): Integer;
  var
    V: TLandrixXmlXPathSequence;
  begin
    V := Arg(Arg0);
    if Xp10 then
      V := FirstOnly(V);
    Result := -1;
    if (V.Count = 1) and (V.Items[0].Kind = xikNode) and not IsNamespaceNode(V.Items[0].Node) then
    begin
      Result := V.Items[0].Node;
      OwnTree := TreeOf(Result, K);
      if OwnTree.Kind[Result - K] <> xnkElement then
        Result := -1;
    end;
    if Result < 0 then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(Arg0 + 1) + ' must be a single element');
  end;

  { a collation argument K, if given: sets Coll }
  procedure CheckCollation(K: Integer);
  begin
    if K < ArgCount then
      Coll := CollationOf(ReqStrArg(K), Name);
  end;

  { S as the collation of the call compares it }
  function Folded(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
  begin
    Result := LandrixXmlXPathFoldCase(S, Coll);
  end;

  { fn:deep-equal of two nodes (numbers across all trees): both subtrees
    walked in step, without recursion (documents may be deep); Ps and Qs
    hold the current child on each level, -1 after the last }
  function NodesDeepEqual(X, Y: Integer): Boolean;
  var
    TX, TY: TLandrixXmlXPathTree;
    Ps, Qs: TLandrixXmlXPathIntArray;
    BX, BY, P, Q, Depth: Integer;
  begin
    if IsNamespaceNode(X) or IsNamespaceNode(Y) then
    begin
      { the same prefix and an equal URI }
      Result := IsNamespaceNode(X) and IsNamespaceNode(Y) and (NamespacePrefix(X) = NamespacePrefix(Y)) and
        (Folded(NamespaceUri(X)) = Folded(NamespaceUri(Y)));
      Exit;
    end;
    TX := TreeOf(X, BX);
    TY := TreeOf(Y, BY);
    P := X - BX;
    Q := Y - BY;
    Result := ShallowEqual(TX, P, TY, Q, Coll);
    if not Result or not (TX.Kind[P] in [xnkDocument, xnkElement]) then
      Exit;
    Result := False;
    Ps := nil;
    Qs := nil;
    SetLength(Ps, 16);
    SetLength(Qs, 16);
    { the children, without comments and processing instructions }
    Ps[0] := NextCompared(TX, TX.FirstChild(P));
    Qs[0] := NextCompared(TY, TY.FirstChild(Q));
    Depth := 1;
    while Depth > 0 do
    begin
      P := Ps[Depth - 1];
      Q := Qs[Depth - 1];
      if (P < 0) or (Q < 0) then
      begin
        { one has more children than the other }
        if P <> Q then
          Exit;
        Dec(Depth);
        if Depth > 0 then
        begin
          Ps[Depth - 1] := NextCompared(TX, TX.NextSibling[Ps[Depth - 1]]);
          Qs[Depth - 1] := NextCompared(TY, TY.NextSibling[Qs[Depth - 1]]);
        end;
      end
      else if not ShallowEqual(TX, P, TY, Q, Coll) then
        Exit
      else if TX.Kind[P] = xnkElement then
      begin
        if Depth = Length(Ps) then
        begin
          SetLength(Ps, 2 * Depth);
          SetLength(Qs, 2 * Depth);
        end;
        Ps[Depth] := NextCompared(TX, TX.FirstChild(P));
        Qs[Depth] := NextCompared(TY, TY.FirstChild(Q));
        Inc(Depth);
      end
      else
      begin
        Ps[Depth - 1] := NextCompared(TX, TX.NextSibling[P]);
        Qs[Depth - 1] := NextCompared(TY, TY.NextSibling[Q]);
      end;
    end;
    Result := True;
  end;

  { XPath 4.0: argument K, an xs:string? that has a meaning of its own if
    it is empty (evaluated once, converted by CoerceArguments) }
  function GivenText(K: Integer; out Value: TLandrixXmlUtf8): Boolean;
  var
    V: TLandrixXmlXPathSequence;
  begin
    V := Arg(K);
    Result := V.Count > 0;
    Value := '';
    if Result and Xp10 then
      Value := String10(V)
    else if Result then
      Value := V.Items[0].Text;
  end;

  function Compile(PatternArg, FlagArg: Integer): TLandrixXmlRegex;
  var
    Flags: TLandrixXmlUtf8;
  begin
    Flags := '';
    if (FlagArg >= 0) and (FlagArg < ArgCount) then
      Flags := ReqStrArg(FlagArg);
    Result := Regex(ReqStrArg(PatternArg), Flags);
  end;

  function NumericKind(const V: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
  begin
    if not IsNumeric(V.Kind) and (V.Kind <> xikUntypedAtomic) then
      Fail('XPTY0004', Name + ': ' + KindName(V.Kind) + ' is not a number');
    Result := NumericOperand(V, Xp20);
  end;

  { an xs:double? argument (untypedAtomic and other numbers converted);
    in XPath 1.0 compatibility mode fn:number of the argument }
  function OptDouble(K: Integer; out D: TLandrixXmlDouble): Boolean;
  var
    V: TLandrixXmlXPathItem;
  begin
    if Xp10 and not LiteralEmpty(K) then
    begin
      D := ToDouble(Number10(Arg(K)));
      Result := True;
      Exit;
    end;
    Result := OptAtom(K, V);
    if Result then
      D := ToDouble(NumericKind(V));
  end;

  function ReqDouble(K: Integer): TLandrixXmlDouble;
  begin
    if not OptDouble(K, Result) then
      Fail('XPTY0004', Name + ': argument ' + IntToStr(K + 1) + ' must not be empty');
  end;

  { equality as fn:distinct-values, fn:index-of and fn:deep-equal see it;
    XPath 4.0: exact between types of numbers, NaN equal to NaN for
    fn:index-of too, and between both binary types }
  function SameValue(const X, Y: TLandrixXmlXPathItem; NaNEqual: Boolean): Boolean;
  var
    P, Q: TLandrixXmlXPathItem;
  begin
    P := X;
    Q := Y;
    if P.Kind = xikDateTimeStamp then
      P.Kind := xikDateTime;
    if Q.Kind = xikDateTimeStamp then
      Q.Kind := xikDateTime;
    if P.Kind = xikUntypedAtomic then
      P.Kind := xikString;
    if Q.Kind = xikUntypedAtomic then
      Q.Kind := xikString;
    if IsNumeric(P.Kind) and IsNumeric(Q.Kind) then
    begin
      if (P.Kind in [xikDouble, xikFloat]) and (Q.Kind in [xikDouble, xikFloat]) and
        LandrixXmlDoubleIsNaN(ItemDouble(P)) and LandrixXmlDoubleIsNaN(ItemDouble(Q)) then
      begin
        Result := NaNEqual or Xp40;
        Exit;
      end;
      if Xp40 then
        Result := CompareNumbersExact(P, Q) = 0
      else
        Result := CompareNumbers(P, Q) = 0;
    end
    else if IsStringLike(P.Kind) and IsStringLike(Q.Kind) then
      Result := Folded(P.Text) = Folded(Q.Text)
    else if (P.Kind = xikBoolean) and (Q.Kind = xikBoolean) then
      Result := ItemBoolean(P) = ItemBoolean(Q)
    else if (P.Kind in [xikDate, xikDateTime, xikTime]) and (P.Kind = Q.Kind) then
      Result := CompareDates(P, Q, FImplicitTimeZone, Xp20) = 0
    else if (P.Kind in DurationKinds) and (Q.Kind in DurationKinds) then
      Result := CompareDurations(P, Q, xpcEq) = 0
    else if (P.Kind in GregorianKinds) and (P.Kind = Q.Kind) then
      Result := CompareGregorian(P, Q, xpcEq, FImplicitTimeZone, Xp20) = 0
    else if (P.Kind in BinaryKinds) and (P.Kind = Q.Kind) then
      Result := P.Text = Q.Text
    else if (P.Kind in BinaryKinds) and (Q.Kind in BinaryKinds) and Xp40 then
      Result := BinaryHex(P) = BinaryHex(Q)
    else if (P.Kind = xikQName) and (Q.Kind = xikQName) then
      Result := CompareQNames(P, Q, xpcEq) = 0
    else
      Result := False;
  end;

  { fn:deep-equal of two sequences, item by item: atomic values by
    SameValue (NaN equal to NaN), nodes by NodesDeepEqual; two maps with
    the same keys (op:same-key) whose values are deep-equal, two arrays
    whose members are, at any depth without recursion. A function item
    (no map or array) against a function item, map or array raises
    FOTY0015; a map or array against a function item, and items of
    other kinds, differ. The pairs are compared in order: the first
    difference decides. The asymmetry (a function item first raises
    FOTY0015, a map or array first against a function item is false) is
    deliberate: it is what the reference processor of the test data gave
    in the oracle runs for this (tests/data/xpath/maps). The values of
    two maps are compared with the value of the second map first, at
    each level (so two levels down the first map's again), as in the
    same oracle runs. A sequence without maps and arrays is compared
    without the frame stack. Two maps or two arrays found equal are
    remembered (their pair of payloads): met again, as in containers
    that share their members, they are not compared again. }
  function DeepEqual(const A, B: TLandrixXmlXPathSequence): Boolean;
  var
    Stack: array of TDeepEqualFrame;
    { the payloads of the two maps or arrays of each frame (nil for a
      sequence) }
    FrameX, FrameY: array of Pointer;
    { the pairs found equal: a hash table (open addressing) }
    MemoX, MemoY: TFindPointers;
    MemoCount: Integer;
    Top, I: Integer;
    P, Q: TLandrixXmlXPathItem;
    V: TLandrixXmlXPathSequence;
    Nested: Boolean;

    function PairFound(X, Y: Pointer): Boolean;
    var
      J, Mask: Integer;
    begin
      Result := False;
      if MemoCount = 0 then
        Exit;
      Mask := Integer(Length(MemoX)) - 1;
      J := MatchHash(X, Y, Mask);
      while MemoX[J] <> nil do
      begin
        if (MemoX[J] = X) and (MemoY[J] = Y) then
        begin
          Result := True;
          Exit;
        end;
        J := (J + 1) and Mask;
      end;
    end;

    procedure PairPut(X, Y: Pointer);
    var
      J, Mask: Integer;
    begin
      J := MatchHash(X, Y, Integer(Length(MemoX)) - 1);
      Mask := Integer(Length(MemoX)) - 1;
      while MemoX[J] <> nil do
        J := (J + 1) and Mask;
      MemoX[J] := X;
      MemoY[J] := Y;
    end;

    procedure PairAdd(X, Y: Pointer);
    var
      OldX, OldY: TFindPointers;
      J: Integer;
    begin
      OldX := nil;
      OldY := nil;
      if PairFound(X, Y) then
        Exit;
      if Int64(2) * (Int64(MemoCount) + 1) > Length(MemoX) then
      begin
        if Length(MemoX) >= 1 shl 30 then
          MemoTooLarge;
        { grown to twice the size, the pairs put in again }
        OldX := MemoX;
        OldY := MemoY;
        MemoX := nil;
        MemoY := nil;
        if Length(OldX) = 0 then
        begin
          SetLength(MemoX, 64);
          SetLength(MemoY, 64);
        end
        else
        begin
          SetLength(MemoX, 2 * Length(OldX));
          SetLength(MemoY, 2 * Length(OldX));
        end;
        for J := 0 to Integer(Length(OldX)) - 1 do
          if OldX[J] <> nil then
            PairPut(OldX[J], OldY[J]);
      end;
      PairPut(X, Y);
      Inc(MemoCount);
    end;

    { the frame on top is done: its two maps or arrays are equal }
    procedure Pop;
    begin
      if FrameX[Top] <> nil then
        PairAdd(FrameX[Top], FrameY[Top]);
      Dec(Top);
    end;

    { a pair that is no two maps and no two arrays }
    function LeafEqual(const X, Y: TLandrixXmlXPathItem): Boolean;
    begin
      if (X.Kind = xikFunction) and (Y.Kind in LandrixXmlXPathFunctionItemKinds) then
        Fail('FOTY0015', Name + ': two function items cannot be compared');
      if (X.Kind in LandrixXmlXPathFunctionItemKinds) or (Y.Kind in LandrixXmlXPathFunctionItemKinds) then
        Result := False
      else if (X.Kind = xikNode) and (Y.Kind = xikNode) then
        Result := NodesDeepEqual(X.Node, Y.Node)
      else if (X.Kind = xikNode) or (Y.Kind = xikNode) then
        Result := False
      else
        Result := SameValue(X, Y, True);
    end;

    procedure Push;
    begin
      Inc(Top);
      if Top = Length(Stack) then
      begin
        SetLength(Stack, 2 * Top + 4);
        SetLength(FrameX, Length(Stack));
        SetLength(FrameY, Length(Stack));
      end;
      FrameX[Top] := nil;
      FrameY[Top] := nil;
      Stack[Top].X := LandrixXmlXPathEmpty;
      Stack[Top].Y := LandrixXmlXPathEmpty;
      Stack[Top].MapY := nil;
      Stack[Top].Keys := nil;
      Stack[Top].Values := nil;
      Stack[Top].ArrX := nil;
      Stack[Top].ArrY := nil;
      Stack[Top].Index := 0;
    end;

    procedure PushSequences(const SX, SY: TLandrixXmlXPathSequence);
    begin
      Push;
      Stack[Top].X := SX;
      Stack[Top].Y := SY;
    end;

  begin
    Result := A.Count = B.Count;
    if not Result then
      Exit;
    { no two maps or two arrays to descend into: item by item }
    Nested := False;
    for I := 0 to A.Count - 1 do
      if (A.Items[I].Kind in [xikMap, xikArray]) and (B.Items[I].Kind = A.Items[I].Kind) then
      begin
        Nested := True;
        Break;
      end;
    if not Nested then
    begin
      for I := 0 to A.Count - 1 do
        if not LeafEqual(A.Items[I], B.Items[I]) then
        begin
          Result := False;
          Exit;
        end;
      Exit;
    end;
    Stack := nil;
    FrameX := nil;
    FrameY := nil;
    MemoX := nil;
    MemoY := nil;
    MemoCount := 0;
    Top := -1;
    PushSequences(A, B);
    while Top >= 0 do
    begin
      if Stack[Top].MapY <> nil then
      begin
        { a map: the next key of X in Y }
        if Stack[Top].Index >= Length(Stack[Top].Keys) then
        begin
          Pop;
          Continue;
        end;
        Inc(Stack[Top].Index);
        if not Stack[Top].MapY.Get(Stack[Top].Keys[Stack[Top].Index - 1], V) or
          (V.Count <> Stack[Top].Values[Stack[Top].Index - 1].Count) then
        begin
          Result := False;
          Exit;
        end;
        { the value of the second map first (see above) }
        PushSequences(V, Stack[Top].Values[Stack[Top].Index - 1]);
        Continue;
      end;
      if Stack[Top].ArrX <> nil then
      begin
        { an array: the next members }
        if Stack[Top].Index >= Stack[Top].ArrX.Count then
        begin
          Pop;
          Continue;
        end;
        Inc(Stack[Top].Index);
        if ArrayMember(Stack[Top].ArrX, Stack[Top].Index - 1).Count <>
          ArrayMember(Stack[Top].ArrY, Stack[Top].Index - 1).Count then
        begin
          Result := False;
          Exit;
        end;
        PushSequences(ArrayMember(Stack[Top].ArrX, Stack[Top].Index - 1),
          ArrayMember(Stack[Top].ArrY, Stack[Top].Index - 1));
        Continue;
      end;
      { a sequence: the next pair of items }
      if Stack[Top].Index >= Stack[Top].X.Count then
      begin
        Dec(Top);
        Continue;
      end;
      P := Stack[Top].X.Items[Stack[Top].Index];
      Q := Stack[Top].Y.Items[Stack[Top].Index];
      Inc(Stack[Top].Index);
      if (P.Kind = xikMap) and (Q.Kind = xikMap) then
      begin
        CheckContainer(P);
        CheckContainer(Q);
        if ItemMap(P).Count <> ItemMap(Q).Count then
        begin
          Result := False;
          Exit;
        end;
        if PairFound(Pointer(ItemMap(P)), Pointer(ItemMap(Q))) then
          Continue;
        Push;
        FrameX[Top] := Pointer(ItemMap(P));
        FrameY[Top] := Pointer(ItemMap(Q));
        Stack[Top].MapY := ItemMap(Q);
        ItemMap(P).GetEntries(Stack[Top].Keys, Stack[Top].Values);
      end
      else if (P.Kind = xikArray) and (Q.Kind = xikArray) then
      begin
        CheckContainer(P);
        CheckContainer(Q);
        if ItemArray(P).Count <> ItemArray(Q).Count then
        begin
          Result := False;
          Exit;
        end;
        if PairFound(Pointer(ItemArray(P)), Pointer(ItemArray(Q))) then
          Continue;
        Push;
        FrameX[Top] := Pointer(ItemArray(P));
        FrameY[Top] := Pointer(ItemArray(Q));
        Stack[Top].ArrX := ItemArray(P);
        Stack[Top].ArrY := ItemArray(Q);
      end
      else
        Result := LeafEqual(P, Q);
      if not Result then
        Exit;
    end;
  end;

  { distinct-values(): a hash table of the values kept. The hash is the
    same for values that are equal (SameValue): the text of a string-like
    or binary value, the point in time of a date, the months and seconds
    of a duration, and for numbers what all comparisons among those of V
    keep: the exact value if there is neither an xs:double nor an
    xs:float, the xs:double value if there is no xs:float, else the
    xs:float value of the xs:double value. That one may differ by one
    unit in the last place from the xs:float value two numbers are
    compared by (rounded twice), so its neighbours are looked at too
    (not for subnormal xs:float values, below 1.2e-38).
    SameValue decides between the values with one hash, so the result is
    that of comparing each value with all kept before it, also where eq
    is not transitive (an integer equal to an xs:float equal to another
    integer). }
  function DistinctValues(const V: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
  var
    { the slots: index in Result + 1, 0 = free; the hash per item of
      Result }
    Slots: array of Integer;
    Hashes: array of Cardinal;
    Size, Mask, X, Step, Slot: Integer;
    H: Cardinal;
    Dup, HasFloat, HasDouble: Boolean;

    function HashText(Tag: AnsiChar; const Text: TLandrixXmlUtf8): Cardinal;
    begin
      Result := LandrixXmlHashBytes(@Tag, 1, LandrixXmlHashSalt);
      if Text <> '' then
        Result := LandrixXmlHashBytes(PAnsiChar(Text), Length(Text), Result);
      Result := LandrixXmlHashFinish(Result);
    end;

    { Neighbour: 0, or -1 and 1 for the xs:float before and after }
    function HashOf(const Item: TLandrixXmlXPathItem; Neighbour: Integer): Cardinal;
    var
      D: TLandrixXmlDouble;
      Bits: Int64;
      Form: TLandrixXmlUtf8;
    begin
      if IsStringLike(Item.Kind) then
        Result := HashText('s', Item.Text)
      else if IsNumeric(Item.Kind) then
      begin
        if HasFloat or HasDouble then
        begin
          D := ToDouble(Item);
          if HasFloat then
            D := LandrixXmlDoubleRoundToFloat(D);
          Bits := D.Bits;
          if LandrixXmlDoubleIsNaN(D) then
            Bits := -1
          else if LandrixXmlDoubleIsZero(D) then
            Bits := 0;
          if HasFloat then
            Bits := Bits div (Int64(1) shl 29) + Neighbour;
          Form := '';
          SetLength(Form, 8);
          Move(Pointer(@Bits)^, PAnsiChar(Form)^, 8);
          Result := HashText('n', Form);
        end
        else
          Result := HashText('n', LandrixXmlFormatDecimal(ItemDecimal(Item)));
      end
      else if Item.Kind in [xikDate, xikDateTime, xikTime] then
        Result := HashText('t', LandrixXmlFormatDecimal(UtcSeconds(ItemDateTime(Item), Item.Kind,
          FImplicitTimeZone, Xp20)))
      else if Item.Kind = xikDateTimeStamp then
        { equal to the xs:dateTime of the same instant }
        Result := HashText('t', LandrixXmlFormatDecimal(UtcSeconds(ItemDateTime(Item), xikDateTime,
          FImplicitTimeZone, Xp20)))
      else if Item.Kind in GregorianKinds then
        Result := HashText('g', LandrixXmlFormatDecimal(GregorianInstant(Item, FImplicitTimeZone, Xp20)))
      else if Item.Kind in DurationKinds then
        Result := HashText('d', LandrixXmlStringToUtf8(IntToStr(ItemMonths(Item))) + ' ' +
          LandrixXmlFormatDecimal(ItemSeconds(Item)))
      else if Item.Kind in BinaryKinds then
      begin
        { one hash for the same octets of both types (equal in XPath 4.0) }
        if Xp40 then
          Result := HashText('b', BinaryHex(Item))
        else
          Result := HashText('b', Item.Text);
      end
      else if Item.Kind = xikQName then
        Result := HashText('q', ItemQName(Item).LocalName)
      else
        Result := 0;
    end;

  begin
    Result := LandrixXmlXPathEmpty;
    HasFloat := False;
    HasDouble := False;
    for X := 0 to V.Count - 1 do
      if V.Items[X].Kind = xikFloat then
        HasFloat := True
      else if V.Items[X].Kind = xikDouble then
        HasDouble := True;
    { XPath 4.0: numbers of the same exact value have the same nearest
      xs:double, a float is not rounded to }
    if Xp40 then
    begin
      HasDouble := HasDouble or HasFloat;
      HasFloat := False;
    end;
    Size := 16;
    while Size < 2 * V.Count do
      Size := Size * 2;
    Mask := Size - 1;
    Slots := nil;
    Hashes := nil;
    SetLength(Slots, Size);
    for X := 0 to Size - 1 do
      Slots[X] := 0;
    SetLength(Hashes, V.Count);
    for X := 0 to V.Count - 1 do
    begin
      Dup := False;
      Slot := 0;
      H := 0;
      { the value's own hash last: H and the free slot are used below }
      for Step := -1 to 1 do
      begin
        if (Step <> 1) and not (HasFloat and IsNumeric(V.Items[X].Kind)) then
          Continue;
        if Step = 1 then
          H := HashOf(V.Items[X], 0)
        else
          H := HashOf(V.Items[X], 2 * Step + 1);
        Slot := Integer(H and Cardinal(Mask));
        while Slots[Slot] <> 0 do
        begin
          if (Hashes[Slots[Slot] - 1] = H) and SameValue(V.Items[X], Result.Items[Slots[Slot] - 1], True) then
          begin
            Dup := True;
            Break;
          end;
          Slot := (Slot + 1) and Mask;
        end;
        if Dup then
          Break;
      end;
      if not Dup then
      begin
        Hashes[Result.Count] := H;
        LandrixXmlXPathAppend(Result, V.Items[X]);
        Slots[Slot] := Result.Count;
      end;
    end;
  end;

  { distinct-values() by Coll: the values of the folded strings, each
    given as its first string was }
  function DistinctFolded(const V: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
  var
    Forms: TLandrixXmlXPathSequence;
    X, Y: Integer;
  begin
    Forms := V;
    Forms.Items := Copy(V.Items, 0, V.Count);
    for X := 0 to V.Count - 1 do
      if IsStringLike(Forms.Items[X].Kind) then
        Forms.Items[X].Text := LandrixXmlXPathFoldCase(Forms.Items[X].Text, Coll);
    Result := DistinctValues(Forms);
    Y := 0;
    for X := 0 to Result.Count - 1 do
      if IsStringLike(Result.Items[X].Kind) then
      begin
        while not IsStringLike(Forms.Items[Y].Kind) or (Forms.Items[Y].Text <> Result.Items[X].Text) do
          Inc(Y);
        Result.Items[X].Text := V.Items[Y].Text;
      end;
  end;

  { fn:doc and fn:doc-available with options: what an option asks for and
    the library does not have is an error, for fn:doc-available no
    document }
  function Document40: TLandrixXmlXPathSequence;
  var
    V: TLandrixXmlXPathSequence;
    Uri, Base: TLandrixXmlUtf8;
    Strip: TLandrixXmlXPathStripSpace;
    Trust, XInclude: Boolean;
    Code: string;
    D, K0: Integer;
  begin
    Result := LandrixXmlXPathEmpty;
    V := SigArg(0);
    ReadParseOptions40(SigArg(1), Id, Name, Base, Strip, Trust, XInclude, Code);
    D := -1;
    if V.Count > 0 then
    begin
      Uri := V.Items[0].Text;
      if (Code <> '') and (Id = xfnDoc) then
        FailOption40(Code, Name);
      if AnyUriValid(Uri) then
      begin
        if Sandboxed then
        begin
          if Id = xfnDoc then
            Fail('FODC0016', Name + ': no document is available to an expression that is not trusted');
        end
        else if Assigned(FOnHostDocument) then
        begin
          if Code = '' then
            D := FOnHostDocument(Uri, FExpr.BaseUri, Strip, Id = xfnDocAvailable);
        end
        else
        begin
          Uri := HrefAgainst(Uri, FExpr.BaseUri);
          D := DocumentNode(Uri);
        end;
      end
      else if Id = xfnDoc then
        Fail('FODC0005', Name + ': ''' + LandrixXmlEscapeForMessage(Uri, 60) + ''' is no valid URI');
      if (D < 0) and (Id = xfnDoc) then
        Fail('FODC0002', Name + ': the document ' + LandrixXmlUtf8ToString(Uri) + ' is not available');
      if (D >= 0) and XInclude and HasXInclude(TreeOf(D, K0)) then
      begin
        if Id = xfnDoc then
          Fail('FODC0013', Name + ': there is no XInclude processing');
        D := -1;
      end;
    end;
    if Id = xfnDocAvailable then
      Result := BooleanSeq((D >= 0) and (Code = ''))
    else if D >= 0 then
    begin
      { the host has stripped its document }
      if (Strip = xspAll) and not Assigned(FOnHostDocument) then
        D := StrippedDocument40(D, Uri);
      Result := LandrixXmlXPathNodeItem(D);
    end;
  end;

  { The functions of XPath 3.1 whose rules XPath 4.0 changes as a whole:
    False for another function or form, left to the case statement (which
    has the smaller changes, as those of avg, tokenize and round). They and the
    procedures below stand apart from the case statement of CallFunction,
    where the temporary values of each branch cost time in every call. }
  function Changed40: Boolean;
  var
    A, B, C: TLandrixXmlXPathSequence;
    S, T: TLandrixXmlUtf8;
    Item: TLandrixXmlXPathItem;
    I, J, K: Integer;
    Found: Boolean;
  begin
    Result := True;
    A := LandrixXmlXPathEmpty;
    case Id of
      xfnDeepEqual:
        begin
          C := LandrixXmlXPathEmpty;
          if ArgCount > 2 then
            C := Arg(2);
          B := Arg(0);
          A := BooleanSeq(DeepEqual40(B, Arg(1), C));
        end;
      xfnSubstring:
        begin
          S := StrArg(0);
          T := '';
          if Bounds40(Integer(Length(LandrixXmlUtf8ToCodePoints(S))), J, K) then
            T := Copy(S, BytePosition(S, J), BytePosition(S, K + 1) - BytePosition(S, J));
          A := LandrixXmlXPathStringItem(T);
        end;
      xfnReplace:
        begin
          S := StrArg(0);
          { a string or a function item (CoerceArguments) }
          B := Arg(2);
          T := '';
          if ArgCount > 3 then
            T := ReqStrArg(3);
          A := LandrixXmlXPathStringItem(Replace40(S, Regex(ReqStrArg(1), T), B.Items[0], ContainsByte(T, 'q')));
        end;
      xfnPath:
        begin
          Result := ArgCount > 1;
          if Result then
            I := GNodeArg(A)
          else
            I := -1;
          if I <> -1 then
          begin
            B := Arg(1);
            if I = -2 then
              A := LandrixXmlXPathStringItem(JNodePath(A.Items[0], B.Items[0], True))
            else
              A := LandrixXmlXPathStringItem(Path40(I, B.Items[0]));
          end;
        end;
      xfnSubsequence:
        begin
          B := Arg(0);
          if Bounds40(B.Count, J, K) then
            for I := J - 1 to K - 1 do
              LandrixXmlXPathAppend(A, B.Items[I]);
        end;
      xfnYearFromDateTime .. xfnTimezoneFromDateTime:
        { any type of dates and times; a component it does not have: () }
        if OptAtom(0, Item) then
        begin
          Item := PlainDateTime(Item);
          case Id of
            xfnYearFromDateTime: Found := Item.Kind in [xikDateTime, xikDate, xikGYear, xikGYearMonth];
            xfnMonthFromDateTime:
              Found := Item.Kind in [xikDateTime, xikDate, xikGYearMonth, xikGMonth, xikGMonthDay];
            xfnDayFromDateTime: Found := Item.Kind in [xikDateTime, xikDate, xikGMonthDay, xikGDay];
            xfnTimezoneFromDateTime: Found := False;
          else
            Found := Item.Kind in [xikDateTime, xikTime];
          end;
          if Found then
            A := SingleSeq(DateComponent(Item, Id))
          else if (Id = xfnTimezoneFromDateTime) and ItemDateTime(Item).HasTimeZone then
            A := SingleSeq(DurationItem(xikDayTimeDuration, LandrixXmlDecimalZero,
              LandrixXmlDecimalFromInt64(Int64(ItemDateTime(Item).TimeZone) * 60)));
        end;
      xfnDoc, xfnDocAvailable:
        begin
          Result := ArgCount > 1;
          if Result then
            A := Document40;
        end;
      xfnParseXml, xfnParseXmlFragment:
        begin
          B := Arg(0);
          C := LandrixXmlXPathEmpty;
          if ArgCount > 1 then
            C := SigArg(1);
          if B.Count > 0 then
            A := LandrixXmlXPathNodeItem(ParseXml40(B.Items[0], C, Id, Name));
        end;
      xfnUnparsedText, xfnUnparsedTextLines, xfnUnparsedTextAvailable:
        begin
          C := LandrixXmlXPathEmpty;
          if ArgCount > 1 then
            C := SigArg(1);
          B := SigArg(0);
          A := CallText40(Id, B, C, Name);
        end;
    else
      Result := False;
    end;
    if Result then
      Value40 := A;
  end;

  { Acc, a sum of Count durations, divided by Count }
  procedure Average40(Count: Integer);
  begin
    Acc := ScaleDuration40(Acc, IntegerItemOf(Count), True);
  end;

  { fn:tokenize: S at the matches of Re }
  procedure Tokens40;
  begin
    Value40 := Tokenize40(S, Re);
  end;

  { fn:round with a rounding mode: Item with the precision K }
  procedure Rounded40;
  begin
    Value40 := SingleSeq(RoundItem40(Item, K, ReqStrArg(2)));
  end;

  { The functions of the case below. Value40, S, Item, Acc, Re, Coll,
    OwnTree and K are shared with the routines above. }

  { sum and avg }
  procedure Totals;
  var
    I, First: Integer;
    A: TLandrixXmlXPathSequence;
    Sum: TLandrixXmlDouble;
    HasDouble, HasFloat: Boolean;
  begin
    A := Atomize(Arg(0));
    { the zero value is checked also when the input is not empty }
    if ArgCount > 1 then
    begin
      if Xp10 then
        Result := Atomize(FirstOnly(Arg(1)))
      else
        Result := Atomize(Arg(1));
      if Result.Count > 1 then
        Fail('XPTY0004', Name + ': the zero value must be a single item');
    end;
    if A.Count = 0 then
    begin
      { avg has one argument: its result stays empty }
      if (Id = xfnSum) and (ArgCount = 1) then
        Result := SingleSeq(IntegerItemOf(0));
      Exit;
    end;
    { numbers, or durations of one subtype }
    if A.Items[0].Kind in [xikYearMonthDuration, xikDayTimeDuration] then
    begin
      Acc := A.Items[0];
      for I := 1 to A.Count - 1 do
      begin
        { Saxon reports the missing addition of two durations }
        if (A.Items[I].Kind <> Acc.Kind) and (A.Items[I].Kind in DurationKinds) and not Xp20 and
          (Id = xfnSum) then
          Fail('XPTY0004', Name + ': ' + KindName(A.Items[I].Kind) + ' and ' + KindName(Acc.Kind) +
            ' cannot be added')
        else if A.Items[I].Kind <> Acc.Kind then
          Fail('FORG0006', Name + ': ' + KindName(A.Items[I].Kind) + ' and ' + KindName(Acc.Kind) +
            ' cannot be added');
        Acc := Arithmetic(Acc, A.Items[I], xpaAdd, Xp20, FImplicitTimeZone);
      end;
    end
    else
    begin
      if not IsNumeric(A.Items[0].Kind) and (A.Items[0].Kind <> xikUntypedAtomic) then
        Fail('FORG0006', Name + ': ' + KindName(A.Items[0].Kind) + ' is not a number');
      { XPath 2.0: all values are promoted to the common type before
        the first addition (Saxon adds from left to right) }
      if Xp20 then
      begin
        HasDouble := False;
        HasFloat := False;
        for I := 0 to A.Count - 1 do
          if A.Items[I].Kind in [xikDouble, xikUntypedAtomic] then
            HasDouble := True
          else if A.Items[I].Kind = xikFloat then
            HasFloat := True;
        if HasDouble or HasFloat then
        begin
          { a copy: A may be the storage of a variable }
          A.Items := Copy(A.Items, 0, A.Count);
          for I := 0 to A.Count - 1 do
            if A.Items[I].Kind = xikUntypedAtomic then
              A.Items[I] := DoubleItem(ParseDouble(A.Items[I].Text, Xp20))
            else if HasDouble and IsNumeric(A.Items[I].Kind) and (A.Items[I].Kind <> xikDouble) then
              A.Items[I] := DoubleItem(ToDouble(A.Items[I]))
            else if not HasDouble and IsNumeric(A.Items[I].Kind) and (A.Items[I].Kind <> xikFloat) then
              A.Items[I] := FloatItem(ToFloat(A.Items[I]));
        end;
      end;
      Acc := NumericOperand(A.Items[0], Xp20);
      First := 1;
      { an xs:double plus the next xs:double or untypedAtomic values
        (the attributes and elements of a document): added as
        Arithmetic adds them, without an item for every sum }
      if Acc.Kind = xikDouble then
      begin
        Sum := ItemDouble(Acc);
        while (First < A.Count) and (A.Items[First].Kind in [xikDouble, xikUntypedAtomic]) do
        begin
          if A.Items[First].Kind = xikDouble then
            Sum := LandrixXmlDoubleAdd(Sum, ItemDouble(A.Items[First]))
          else
            Sum := LandrixXmlDoubleAdd(Sum, ParseDouble(A.Items[First].Text, Xp20));
          Inc(First);
        end;
        if First > 1 then
          Acc := DoubleItem(Sum);
      end;
      for I := First to A.Count - 1 do
      begin
        Item := A.Items[I];
        if not IsNumeric(Item.Kind) and (Item.Kind <> xikUntypedAtomic) then
          Fail('FORG0006', Name + ': ' + KindName(Item.Kind) + ' is not a number');
        Acc := Arithmetic(Acc, Item, xpaAdd, Xp20, FImplicitTimeZone);
      end;
    end;
    { a single number is the sum as it is (no addition, so no promotion
      to the type xs:integer for its derived types) }
    if (Id = xfnSum) and (A.Count = 1) and IsNumeric(A.Items[0].Kind) then
      Acc := A.Items[0];
    { the average of durations is the exact quotient (Saxon too), cut off
      or in XPath 4.0 rounded to nanoseconds }
    if (Id = xfnAvg) and (Acc.Kind in DurationKinds) and Xp40 then
      Average40(A.Count)
    else if (Id = xfnAvg) and (Acc.Kind in DurationKinds) then
      Acc := ScaleDuration(Acc, IntegerItemOf(A.Count), True, True)
    else if Id = xfnAvg then
      Acc := Arithmetic(Acc, IntegerItemOf(A.Count), xpaDivide, Xp20, FImplicitTimeZone);
    Result := SingleSeq(Acc);
  end;

  { min and max }
  procedure Extremes;
  var
    I, K, NaNAt: Integer;
    A: TLandrixXmlXPathSequence;
    Found, HasDouble, HasFloat: Boolean;
  begin
    A := Atomize(Arg(0));
    if A.Count = 0 then
      Exit;
    if Xp40 then
    begin
      Result := Extreme40(A, Id = xfnMax, Coll, Name);
      Exit;
    end;
    { a copy: A may be the storage of a variable }
    A.Items := Copy(A.Items, 0, A.Count);
    HasDouble := False;
    HasFloat := False;
    NaNAt := -1;
    for I := 0 to A.Count - 1 do
    begin
      if A.Items[I].Kind = xikUntypedAtomic then
        A.Items[I] := DoubleItem(ParseDouble(A.Items[I].Text, Xp20));
      if A.Items[I].Kind in [xikDouble, xikFloat] then
      begin
        if A.Items[I].Kind = xikDouble then
          HasDouble := True
        else
          HasFloat := True;
        if LandrixXmlDoubleIsNaN(ItemDouble(A.Items[I])) and (NaNAt < 0) then
          NaNAt := I;
      end
    end;
    { xs:duration, xs:QName and the Gregorian types have no order, not
      even with themselves; nor have the binary types in XPath 2.0
      (Saxon orders them) }
    for I := 0 to A.Count - 1 do
      if (A.Items[I].Kind in [xikDuration, xikQName] + GregorianKinds) or Xp20 and (A.Items[I].Kind in BinaryKinds) then
        Fail('FORG0006', Name + ': ' + KindName(A.Items[I].Kind) + ' values have no order');
    { xs:anyURI among strings compares and returns as xs:string }
    Found := False;
    for I := 0 to A.Count - 1 do
      if BasicKind(A.Items[I].Kind) = xikString then
        Found := True;
    if Found then
      for I := 0 to A.Count - 1 do
        if A.Items[I].Kind = xikAnyUri then
          A.Items[I].Kind := xikString;
    { numbers are compared in their common type: xs:double if a double
      is there, else xs:float if a float is there (xs:integer stays, it
      is a decimal) }
    for I := 0 to A.Count - 1 do
      if IsNumeric(A.Items[I].Kind) then
      begin
        if HasDouble and (A.Items[I].Kind <> xikDouble) then
          A.Items[I] := DoubleItem(ToDouble(A.Items[I]))
        else if HasFloat and not HasDouble and (A.Items[I].Kind <> xikFloat) then
          A.Items[I] := FloatItem(ToFloat(A.Items[I]));
      end;
    K := 0;
    for I := 1 to A.Count - 1 do
    begin
      Item := A.Items[I];
      Acc := A.Items[K];
      if Coll <> xclCodepoint then
        FoldPair(Item, Acc, Coll);
      try
        if (Id = xfnMin) and CompareAtomic(Item, Acc, xpcLt, Xp20, FImplicitTimeZone) or
          (Id = xfnMax) and CompareAtomic(Item, Acc, xpcGt, Xp20, FImplicitTimeZone) then
          K := I;
      except
        on E: ELandrixXmlXPathError do
        begin
          if E.XPathCode <> 'XPTY0004' then
            raise;
          Fail('FORG0006', Name + ': ' + KindName(Item.Kind) + ' and ' + KindName(Acc.Kind) +
            ' cannot be compared');
        end;
      end;
    end;
    { a NaN is the result, once every value has been converted and
      compared (type errors first) }
    if NaNAt >= 0 then
      K := NaNAt;
    Item := A.Items[K];
    if Item.Kind = xikUntypedAtomic then
      Item.Kind := xikString;
    Result := SingleSeq(Item);
  end;

  { concat and string-join }
  procedure Joins;
  var
    I, J: Integer;
    A: TLandrixXmlXPathSequence;
    T, S: TLandrixXmlUtf8;
  begin
    case Id of
      xfnConcat:
        begin
          S := '';
          if Xp40 then
            { each argument any number of values, the first one only in XPath
              1.0 compatibility mode }
            for I := 0 to ArgCount - 1 do
            begin
              A := Atomize(Arg(I));
              if Xp10 and (A.Count > 1) then
                A.Count := 1;
              for J := 0 to A.Count - 1 do
                S := S + AtomicString(A.Items[J]);
            end
          else
            for I := 0 to ArgCount - 1 do
              if OptAtom(I, Item) then
                S := S + AtomicString(Item);
          Result := LandrixXmlXPathStringItem(S);
        end;
      xfnStringJoin:
        begin
          A := Atomize(Arg(0));
          { XPath 2.0: xs:string* (untypedAtomic and anyURI become strings);
            Saxon joins any atomic values }
          if Xp20 then
            for I := 0 to A.Count - 1 do
              if not IsStringLike(A.Items[I].Kind) then
                Fail('XPTY0004', Name + ': ' + KindName(A.Items[I].Kind) + ' is not an xs:string');
          T := '';
          if ArgCount > 1 then
            T := ReqStrArg(1);
          S := '';
          for I := 0 to A.Count - 1 do
          begin
            if I > 0 then
              S := S + T;
            S := S + AtomicString(A.Items[I]);
          end;
          Result := LandrixXmlXPathStringItem(S);
        end;
    end;
  end;

  { substring, -before and -after }
  procedure Substrings;
  var
    I, J, K: Integer;
    T, R, S: TLandrixXmlUtf8;
    CPs: TLandrixXmlCodePoints;
    Start, Stop: TLandrixXmlDouble;
  begin
    CPs := nil;
    K := 0;
    case Id of
      xfnSubstring:
        begin
          S := StrArg(0);
          Start := RoundedDouble(DoubleArg(1));
          if ArgCount > 2 then
            Stop := LandrixXmlDoubleAdd(Start, RoundedDouble(DoubleArg(2)))
          else
            Stop := Start;
          CPs := LandrixXmlUtf8ToCodePoints(S);
          J := 0;
          T := '';
          for I := 1 to Integer(Length(CPs)) do
            if InRange(I, Start, Stop, ArgCount > 2) then
            begin
              if J = 0 then
                J := I;
              K := I;
            end;
          if J > 0 then
            T := Copy(S, BytePosition(S, J), BytePosition(S, K + 1) - BytePosition(S, J));
          Result := LandrixXmlXPathStringItem(T);
        end;
      xfnSubstringBefore, xfnSubstringAfter:
        begin
          S := StrArg(0);
          T := StrArg(1);
          R := '';
          if T = '' then
          begin
            if Id = xfnSubstringAfter then
              R := S;
          end
          else
          begin
            T := Folded(T);
            I := Pos(T, Folded(S));
            if I > 0 then
            begin
              J := I + Length(T);
              UnfoldRange(S, Coll, I, J);
              if Id = xfnSubstringBefore then
                R := Copy(S, 1, I - 1)
              else
                R := Copy(S, J, MaxInt);
            end;
          end;
          Result := LandrixXmlXPathStringItem(R);
        end;
    end;
  end;

  { contains, starts-with, ends-with and translate }
  procedure Searches;
  var
    I, J, K, Len: Integer;
    T, S: TLandrixXmlUtf8;
    CPs, Map, Trans: TLandrixXmlCodePoints;
  begin
    CPs := nil;
    Map := nil;
    Trans := nil;
    case Id of
      xfnContains:
        begin
          S := Folded(StrArg(0));
          T := Folded(StrArg(1));
          Result := BooleanSeq((T = '') or (Pos(T, S) > 0));
        end;
      xfnStartsWith:
        begin
          S := Folded(StrArg(0));
          T := Folded(StrArg(1));
          Result := BooleanSeq(Copy(S, 1, Length(T)) = T);
        end;
      xfnEndsWith:
        begin
          S := Folded(StrArg(0));
          T := Folded(StrArg(1));
          Result := BooleanSeq((Length(T) <= Length(S)) and (Copy(S, Length(S) - Length(T) + 1, Length(T)) = T));
        end;
      xfnTranslate:
        begin
          CPs := LandrixXmlUtf8ToCodePoints(StrArg(0));
          Map := LandrixXmlUtf8ToCodePoints(ReqStrArg(1));
          Trans := LandrixXmlUtf8ToCodePoints(ReqStrArg(2));
          Len := 0;
          for I := 0 to Integer(Length(CPs)) - 1 do
          begin
            K := -1;
            for J := 0 to Integer(Length(Map)) - 1 do
              if Map[J] = CPs[I] then
              begin
                K := J;
                Break;
              end;
            if K < 0 then
            begin
              CPs[Len] := CPs[I];
              Inc(Len);
            end
            else if K < Length(Trans) then
            begin
              CPs[Len] := Trans[K];
              Inc(Len);
            end;
          end;
          SetLength(CPs, Len);
          Result := LandrixXmlXPathStringItem(LandrixXmlCodePointsToUtf8(CPs, 0, Integer(Length(CPs))));
        end;
    end;
  end;

  { matches and replace }
  procedure Patterns;
  var
    T, S: TLandrixXmlUtf8;
  begin
    case Id of
      xfnMatches:
        begin
          S := StrArg(0);
          Re := Compile(1, 2);
          Result := BooleanSeq(Re.Matches(S));
        end;
      xfnReplace:
        begin
          S := StrArg(0);
          { the replacement first: an expression in it may use the regex
            cache, and the compiled regex is valid until the next call }
          T := ReqStrArg(2);
          Re := Compile(1, 3);
          if Re.MatchesEmptyString then
            Fail('FORX0003', Name + ': the pattern matches the empty string');
          try
            Result := LandrixXmlXPathStringItem(Re.Replace(S, T));
          except
            on E: ELandrixXmlError do
            begin
              { a limit of the regular expression engine (backtracking
                steps) is no error in the replacement string }
              if (E is ELandrixXmlXPathError) or (E.Code = xecLimit) then
                raise;
              Fail('FORX0004', Name + ': ' + E.Message);
            end;
          end;
        end;
    end;
  end;

  { parse-xml, serialize and analyze-string }
  procedure Markup;
  var
    A, B: TLandrixXmlXPathSequence;
    S: TLandrixXmlUtf8;
  begin
    case Id of
      xfnParseXml, xfnParseXmlFragment:
        if OptStr(0, Item) then
        begin
          if not IsStringLike(Item.Kind) then
            Fail('XPTY0004', Name + ': argument 1 is ' + KindName(Item.Kind) + ', not xs:string');
          Result := LandrixXmlXPathNodeItem(ParseXml(Item.Text, Id = xfnParseXmlFragment));
        end;
      xfnSerialize:
        begin
          A := Arg(0);
          B := LandrixXmlXPathEmpty;
          if ArgCount > 1 then
          begin
            B := Arg(1);
            { XPath 1.0 compatibility mode: the first item for the parameter
              of type item()? }
            if Xp10 then
              B := FirstOnly(B);
            if B.Count > 1 then
              Fail('XPTY0004', Name + ': argument 2 has more than one item');
            if (B.Count = 1) and (B.Items[0].Kind <> xikNode) and (B.Items[0].Kind <> xikMap) then
              Fail('XPTY0004', Name + ': argument 2 is ' + KindName(B.Items[0].Kind) +
                ', not an output:serialization-parameters element or a map');
          end;
          Result := LandrixXmlXPathStringItem(SerializeItems(A, B));
        end;
      xfnAnalyzeString:
        begin
          S := StrArg(0);
          Re := Compile(1, 2);
          if Re.MatchesEmptyString and not Xp40 then
            Fail('FORX0003', Name + ': the pattern matches the empty string');
          Result := LandrixXmlXPathNodeItem(AnalyzeString(S, Re));
        end;
    end;
  end;

  { tokenize }
  procedure Tokens;
  var
    I, Tok: Integer;
    T: TLandrixXmlUtf8;
    Parts: TLandrixXmlUtf8Array;
  begin
    Parts := nil;
    case Id of
      xfnTokenize:
        if (ArgCount = 1) or Xp40 and not GivenText(1, T) then
        begin
          { XPath 3.1: the words of the normalized string }
          S := NormalizeSpace(StrArg(0));
          if S = '' then
            Exit;
          Tok := 1;
          for I := 1 to Length(S) + 1 do
            if (I > Length(S)) or (S[I] = ' ') then
            begin
              LandrixXmlXPathAppend(Result, StringItem(xikString, Copy(S, Tok, I - Tok)));
              Tok := I + 1;
            end;
        end
        else
        begin
          S := StrArg(0);
          if not Xp40 then
            Re := Compile(1, 2)
          else if ArgCount > 2 then
            Re := Regex(T, ReqStrArg(2))
          else
            Re := Regex(T, '');
          if S = '' then
            Exit;
          if Xp40 then
          begin
            Tokens40;
            Result := Value40;
            Exit;
          end;
          if Re.MatchesEmptyString then
            Fail('FORX0003', Name + ': the pattern matches the empty string');
          Parts := Re.Tokenize(S);
          for I := 0 to Integer(Length(Parts)) - 1 do
            LandrixXmlXPathAppend(Result, StringItem(xikString, Parts[I]));
        end;
    end;
  end;

  { strings and their code points }
  procedure Codepoints;
  var
    I: Integer;
    A: TLandrixXmlXPathSequence;
    CPs: TLandrixXmlCodePoints;
    V64: Int64;
  begin
    CPs := nil;
    case Id of
      xfnStringToCodepoints:
        begin
          CPs := LandrixXmlUtf8ToCodePoints(StrArg(0));
          for I := 0 to Integer(Length(CPs)) - 1 do
            LandrixXmlXPathAppend(Result, IntegerItemOf(CPs[I]));
        end;
      xfnCodepointsToString:
        begin
          A := Atomize(Arg(0));
          CPs := nil;
          SetLength(CPs, A.Count);
          for I := 0 to A.Count - 1 do
          begin
            Item := A.Items[I];
            if Item.Kind = xikUntypedAtomic then
              Item := CastTo(Item, xikInteger, Xp20);
            if BasicKind(Item.Kind) <> xikInteger then
              Fail('XPTY0004', Name + ': ' + KindName(Item.Kind) + ' is not an integer');
            if not LandrixXmlDecimalTryToInt64(ItemDecimal(Item), V64) or (V64 < 1) or (V64 > $10FFFF) or
              not LandrixXmlIsXmlChar(Cardinal(V64)) then
              Fail('FOCH0001', Name + ': ' + LandrixXmlUtf8ToString(LandrixXmlFormatDecimal(ItemDecimal(Item))) +
                ' is not an XML character');
            CPs[I] := Integer(V64);
          end;
          Result := LandrixXmlXPathStringItem(LandrixXmlCodePointsToUtf8(CPs, 0, Integer(Length(CPs))));
        end;
    end;
  end;

  { number }
  procedure Numbers;
  var
    A: TLandrixXmlXPathSequence;
  begin
    if ArgCount = 0 then
      A := ContextSeq
    else
      A := Arg(0);
    if Xp10 then
      A := FirstOnly(A);
    A := Atomize(A);
    if A.Count > 1 then
      Fail('XPTY0004', Name + ': more than one item');
    if A.Count = 0 then
      Result := SingleSeq(DoubleItem(LandrixXmlDoubleNaN))
    else
      Result := SingleSeq(NumberItem(A.Items[0], Xp20));
  end;

  { abs, floor, ceiling and the round functions }
  procedure Roundings;
  var
    DecimalPrecision: Integer;
    V64: Int64;
    Found: Boolean;
  begin
    { XPath 1.0 compatibility mode: fn:number of the argument (NaN
      for the empty sequence), as Saxon also for a decimal }
    { a literal () as precision is a type error also for an empty
      number (Saxon reports it when compiling; a precision that is
      empty only at run time is not looked at then, as in Saxon) }
    if (Id in [xfnRound, xfnRoundHalfToEven]) and (ArgCount > 1) and LiteralEmpty(1) then
      Fail('XPTY0004', Name + ': the precision must not be empty');
    if Xp10 then
      Item := Number10(Arg(0))
    else if not OptAtom(0, Item) then
    begin
      { the XPath 2.0 profile keeps to the specification: exactly one
        precision }
      if (FExpr.Profile = xppXPath20) and (Id = xfnRoundHalfToEven) and (ArgCount > 1) then
        PrecisionArg(1);
      Exit;
    end;
    { the argument as it was }
    Acc := Item;
    Item := NumericKind(Item);
    K := 0;
    if (Id in [xfnRound, xfnRoundHalfToEven]) and (ArgCount > 1) then
      K := PrecisionArg(1);
    { far below the value's digits the result is 0 either way (a float
      or double has far fewer than 100000 digits; a decimal is rounded
      at any precision) }
    { XPath 4.0: a rounding mode }
    if (Id = xfnRound) and (ArgCount > 2) then
    begin
      Rounded40;
      Result := Value40;
      Exit;
    end;
    DecimalPrecision := K;
    if K < -100000 then
      K := -100000;
    if Item.Kind = xikFloat then
      case Id of
        xfnAbs: Item := FloatItem(LandrixXmlDoubleAbs(ItemDouble(Item)));
        xfnRound: Item := FloatItem(RoundFloat(ItemDouble(Item), K, xdrHalfCeiling));
        xfnRoundHalfToEven: Item := FloatItem(RoundFloat(ItemDouble(Item), K, xdrHalfEven));
        xfnFloor: Item := FloatItem(RoundFloat(ItemDouble(Item), 0, xdrFloor));
      else
        Item := FloatItem(RoundFloat(ItemDouble(Item), 0, xdrCeiling));
      end
    else if Item.Kind = xikDouble then
      case Id of
        xfnAbs: Item := DoubleItem(LandrixXmlDoubleAbs(ItemDouble(Item)));
        xfnRound: Item := DoubleItem(LandrixXmlDoubleRound(ItemDouble(Item), K, xdrHalfCeiling));
        xfnRoundHalfToEven: Item := DoubleItem(LandrixXmlDoubleRound(ItemDouble(Item), K, xdrHalfEven));
        xfnFloor: Item := DoubleItem(LandrixXmlDoubleRound(ItemDouble(Item), 0, xdrFloor));
      else
        Item := DoubleItem(LandrixXmlDoubleRound(ItemDouble(Item), 0, xdrCeiling));
      end
    else
      case Id of
        xfnAbs: Item := DecimalKindItem(Item.Kind, LandrixXmlDecimalAbs(ItemDecimal(Item)));
        xfnRound:
          if (Item.Kind = xikDecimal) or (K < 0) then
            Item := DecimalKindItem(Item.Kind, LandrixXmlDecimalRound(ItemDecimal(Item), DecimalPrecision,
              xdrHalfCeiling));
        xfnRoundHalfToEven:
          if (Item.Kind = xikDecimal) or (K < 0) then
            Item := DecimalKindItem(Item.Kind, LandrixXmlDecimalRound(ItemDecimal(Item), DecimalPrecision,
              xdrHalfEven));
        xfnFloor: Item := DecimalKindItem(Item.Kind, LandrixXmlDecimalRound(ItemDecimal(Item), 0, xdrFloor));
      else
        Item := DecimalKindItem(Item.Kind, LandrixXmlDecimalRound(ItemDecimal(Item), 0, xdrCeiling));
      end;
    { an argument of a type derived from xs:integer: XPath 2.0 returns an
      xs:integer, Saxon (checked with values from documents) the argument
      itself: floor and ceiling always, round with a precision of at least
      0, for 0 or, beyond Int64, if the value stays, round-half-to-even if
      the value stays (in Int64 and not 0: with a precision from -15 on),
      abs if it is positive }
    if not Xp20 and (Acc.Kind in IntegerKinds) then
    begin
      case Id of
        xfnFloor, xfnCeiling: Found := True;
        xfnRound:
          Found := (K >= 0) or (LandrixXmlDecimalSign(ItemDecimal(Acc)) = 0) or
            (not LandrixXmlDecimalTryToInt64(ItemDecimal(Acc), V64) and
            (LandrixXmlDecimalCompare(ItemDecimal(Acc), ItemDecimal(Item)) = 0));
        xfnRoundHalfToEven:
          Found := (LandrixXmlDecimalCompare(ItemDecimal(Acc), ItemDecimal(Item)) = 0) and
            ((K >= -15) or (LandrixXmlDecimalSign(ItemDecimal(Acc)) = 0) or
            not LandrixXmlDecimalTryToInt64(ItemDecimal(Acc), V64));
      else
        Found := LandrixXmlDecimalSign(ItemDecimal(Acc)) > 0;
      end;
      if Found then
        Item := Acc;
    end;
    Result := SingleSeq(Item);
  end;

  { node-name, QName and comparisons }
  procedure Compares;
  var
    I, K: Integer;
    S: TLandrixXmlUtf8;
    Found, Second: Boolean;
  begin
    K := 0;
    case Id of
      xfnNodeName:
        begin
          I := NodeArg;
          if (I >= 0) and IsNamespaceNode(I) then
          begin
            { the prefix; the node of the default namespace has no name }
            if NamespacePrefix(I) <> '' then
              Result := SingleSeq(QNameItem('', '', NamespacePrefix(I)));
          end
          else if I >= 0 then
          begin
            OwnTree := TreeOf(I, K);
            { elements, attributes and processing instructions have names }
            S := OwnTree.LocalNameUtf8(I - K);
            if S <> '' then
              Result := SingleSeq(QNameItem(OwnTree.NamespaceUriUtf8(I - K), OwnTree.PrefixUtf8(I - K), S));
          end;
        end;
      xfnQName:
        Result := SingleSeq(MakeQName(StrArg(0), ReqStrArg(1), Xp20));
      xfnDeepEqual:
        Result := BooleanSeq(DeepEqual(Arg(0), Arg(1)));
      xfnCompare, xfnCodepointEqual:
        if (Id = xfnCompare) and Xp40 then
        begin
          Found := OptAtom(0, Item);
          Second := OptAtom(1, Acc);
          if not Found or not Second then
            Exit;
          if Coll <> xclCodepoint then
            FoldPair(Item, Acc, Coll);
          Result := SingleSeq(IntegerItemOf(CompareTotal40(Item, Acc, FImplicitTimeZone)));
        end
        else
        begin
          { both arguments are checked, also when one is empty }
          Found := OptStr(0, Item);
          Second := OptStr(1, Acc);
          if (Found and not IsStringLike(Item.Kind)) or (Second and not IsStringLike(Acc.Kind)) then
            Fail('XPTY0004', Name + ': the arguments must be strings');
          if not Found or not Second then
            Exit;
          if Id = xfnCompare then
            Result := SingleSeq(IntegerItemOf(CompareStrings(Folded(Item.Text), Folded(Acc.Text))))
          else
            Result := BooleanSeq(CompareStrings(Item.Text, Acc.Text) = 0);
        end;
      xfnDefaultCollation:
        Result := SingleSeq(StringItem(xikString,
          LandrixXmlStringToUtf8(LandrixXmlXPathCollationUris[FExpr.Collation])));
    end;
  end;

  { remove, insert-before and unordered }
  procedure Changes;
  var
    I, J: Integer;
    A, B: TLandrixXmlXPathSequence;
    V64: Int64;
    Removed: array of Boolean;
    Positions: TLandrixXmlXPathSequenceType;
  begin
    case Id of
      xfnRemove:
        if Xp40 then
        begin
          { any number of positions, marked in a list; converted here too:
            CoerceArguments leaves them in XPath 1.0 compatibility mode }
          A := Arg(0);
          Positions := SingleAtomicType(xikInteger);
          Positions.Occurrence := xocMany;
          B := CoerceValue(Arg(1), Positions, 'remove()');
          Removed := nil;
          SetLength(Removed, A.Count);
          for I := 0 to B.Count - 1 do
            if LandrixXmlDecimalTryToInt64(ItemDecimal(B.Items[I]), V64) and (V64 >= 1) and (V64 <= A.Count) then
              Removed[Integer(V64) - 1] := True;
          for I := 0 to A.Count - 1 do
            if not Removed[I] then
              LandrixXmlXPathAppend(Result, A.Items[I]);
        end
        else
        begin
          A := Arg(0);
          V64 := PositionArg(1);
          for I := 0 to A.Count - 1 do
            if Int64(I) + 1 <> V64 then
              LandrixXmlXPathAppend(Result, A.Items[I]);
        end;
      xfnInsertBefore:
        begin
          A := Arg(0);
          V64 := PositionArg(1);
          B := Arg(2);
          { before the first item from position 1 down, after the last
            beyond the end }
          if V64 < 1 then
            V64 := 1;
          if V64 > Int64(A.Count) + 1 then
            V64 := Int64(A.Count) + 1;
          for I := 0 to A.Count do
          begin
            if Int64(I) + 1 = V64 then
              for J := 0 to B.Count - 1 do
                LandrixXmlXPathAppend(Result, B.Items[J]);
            if I < A.Count then
              LandrixXmlXPathAppend(Result, A.Items[I]);
          end;
        end;
      xfnUnordered:
        { the order stays: any order is allowed }
        Result := Arg(0);
    end;
  end;

  { the escape functions for URIs }
  procedure Escapes;
  begin
    case Id of
      xfnEncodeForUri:
        { the unreserved characters of RFC 3986 stay }
        Result := SingleSeq(StringItem(xikString, PercentEncode(StrArg(0), ['A'..'Z', 'a'..'z', '0'..'9', '-', '_',
          '.', '~'])));
      xfnIriToUri:
        { F&O 2.0 7.4.11: what is allowed in a URI stays, "%" too }
        Result := SingleSeq(StringItem(xikString, PercentEncode(StrArg(0), ['A'..'Z', 'a'..'z', '0'..'9', '-', '_',
          '.', '!', '~', '*', '''', '(', ')', ';', '/', '?', ':', '@', '&', '=', '+', '$', ',', '#', '[', ']', '%'])));
      xfnEscapeHtmlUri:
        { the printable ASCII characters stay }
        Result := SingleSeq(StringItem(xikString, PercentEncode(StrArg(0), [#32..#126])));
    end;
  end;

  { lang, trace, doc, document-uri and nilled }
  procedure Documents;
  var
    I, J, K: Integer;
    A: TLandrixXmlXPathSequence;
    T, S: TLandrixXmlUtf8;
    Found: Boolean;
  begin
    K := 0;
    case Id of
      xfnLang:
        begin
          T := StrArg(0);
          if ArgCount > 1 then
            A := Arg(1)
          else
            A := ContextSeq;
          if Xp10 then
            A := FirstOnly(A);
          if (A.Count <> 1) or (A.Items[0].Kind <> xikNode) then
            Fail('XPTY0004', Name + ': a single node was expected');
          { the nearest xml:lang of the node or an ancestor }
          I := NodePlace(A.Items[0].Node);
          if IsNamespaceNode(I) then
          begin
            { no parent }
            Result := BooleanSeq(False);
            Exit;
          end;
          OwnTree := TreeOf(I, K);
          I := I - K;
          if OwnTree.Kind[I] <> xnkElement then
            I := OwnTree.Parent[I];
          Found := False;
          while (I >= 0) and not Found do
          begin
            for J := I + 1 to I + OwnTree.AttributeCount[I] do
              if (OwnTree.LocalNameUtf8(J) = 'lang') and (OwnTree.NamespaceUriUtf8(J) = LandrixXmlNamespaceXml) then
              begin
                Found := True;
                S := OwnTree.ValueUtf8(J);
                Break;
              end;
            if not Found then
              I := OwnTree.Parent[I];
          end;
          Result := BooleanSeq(Found and LangMatches(S, T, Xp20));
        end;
      xfnTrace:
        begin
          { the value itself; the label is checked, nothing is written }
          Result := Arg(0);
          if ArgCount > 1 then
            ReqStrArg(1);
        end;
      xfnDoc, xfnDocAvailable:
        begin
          { a URI AddDocument knows, a relative one resolved against the
            static base URI if there is one }
          Found := OptStr(0, Item);
          if Found then
          begin
            if not IsStringLike(Item.Kind) then
              Fail('XPTY0004', Name + ': argument 1 is ' + KindName(Item.Kind) + ', not xs:string');
            S := Item.Text;
            Found := AnyUriValid(S);
            { F&O 2.0: doc-available too raises FODC0005; Saxon returns false }
            if not Found and ((Id = xfnDoc) or Xp20) then
              Fail('FODC0005', Name + ': ''' + LandrixXmlEscapeForMessage(S, 60) + ''' is no valid URI');
          end;
          I := -1;
          if Found then
          begin
            S := HrefAgainst(S, FExpr.BaseUri);
            I := DocumentNode(S);
          end;
          if Id = xfnDocAvailable then
            Result := BooleanSeq(I >= 0)
          else if Found then
          begin
            if I < 0 then
              Fail('FODC0002', Name + ': the document ' + LandrixXmlUtf8ToString(S) + ' is not available');
            Result := LandrixXmlXPathNodeItem(I);
          end;
        end;
      xfnDocumentUri:
        begin
          { the URI of a document added with AddDocument, or given to
            AddTree; the evaluator's own document has its base URI
            (LoadFromFile: the file URI) }
          if ArgCount = 0 then
            A := ContextSeq
          else
            A := Arg(0);
          if Xp10 then
            A := FirstOnly(A);
          if (A.Count > 1) or ((A.Count = 1) and (A.Items[0].Kind <> xikNode)) then
            Fail('XPTY0004', Name + ': a single node was expected');
          if A.Count = 1 then
          begin
            for I := 0 to FDocCount - 1 do
              if (FDocNamed[I] or (FDocUris[I] <> '')) and (FDocBases[I] = A.Items[0].Node) then
                Result := SingleSeq(StringItem(xikAnyUri, FDocUris[I]));
            if (A.Items[0].Node = 0) and (FTree.Kind[0] = xnkDocument) and (FTree.BaseUri <> '') then
              Result := SingleSeq(StringItem(xikAnyUri, FTree.BaseUri));
          end;
        end;
      xfnNilled:
        begin
          { the tree has no type annotations: an element is never nilled
            (also with xsi:nil="true", as untyped in Saxon); () for the
            other nodes }
          if ArgCount = 0 then
            A := ContextSeq
          else
            A := Arg(0);
          if Xp10 then
            A := FirstOnly(A);
          if (A.Count > 1) or ((A.Count = 1) and (A.Items[0].Kind <> xikNode)) then
            Fail('XPTY0004', Name + ': a single node was expected');
          if (A.Count = 1) and not IsNamespaceNode(A.Items[0].Node) then
          begin
            OwnTree := TreeOf(A.Items[0].Node, K);
            if OwnTree.Kind[A.Items[0].Node - K] = xnkElement then
              Result := BooleanSeq(False);
          end;
        end;
    end;
  end;

  { id, idref and element-with-id }
  procedure Ids;
  var
    I, J, K, Len, Tok: Integer;
    A, B: TLandrixXmlXPathSequence;
    T, S: TLandrixXmlUtf8;
    Parts: TLandrixXmlUtf8Array;
    Found: Boolean;
  begin
    Parts := nil;
    K := 0;
    { the tree has no DTD or schema types: the IDs are the xml:id
      attributes (their values with white space collapsed), there
      are no IDREF attributes, so idref() is always empty, and no
      element has a child of type xs:ID, so element-with-id() is id() }
    if ArgCount > 1 then
      A := Arg(1)
    else
      A := ContextSeq;
    if Xp10 then
      A := FirstOnly(A);
    if (A.Count <> 1) or (A.Items[0].Kind <> xikNode) then
      Fail('XPTY0004', Name + ': a single node was expected');
    OwnTree := nil;
    I := NodePlace(A.Items[0].Node);
    if not IsNamespaceNode(I) then
      OwnTree := TreeOf(I, K);
    if (OwnTree = nil) or (OwnTree.Kind[0] <> xnkDocument) then
      Fail('FODC0001', Name + ': the root of the node is not a document node');
    B := Atomize(Arg(0));
    for I := 0 to B.Count - 1 do
      if not IsStringLike(B.Items[I].Kind) then
        Fail('XPTY0004', Name + ': argument 1 holds ' + KindName(B.Items[I].Kind) + ', not xs:string');
    if Id = xfnIdref then
      Exit;
    { the tokens that are NCNames }
    Parts := nil;
    Len := 0;
    for I := 0 to B.Count - 1 do
    begin
      S := NormalizeSpace(B.Items[I].Text) + ' ';
      J := 1;
      while J <= Length(S) do
      begin
        Tok := J;
        while S[J] <> ' ' do
          Inc(J);
        T := Copy(S, Tok, J - Tok);
        Inc(J);
        if (T <> '') and NameCharacters(T, True) and not ContainsByte(T, ':') then
        begin
          if Len >= Integer(Length(Parts)) then
            SetLength(Parts, 2 * Len + 4);
          Parts[Len] := T;
          Inc(Len);
        end;
      end;
    end;
    { the first element in document order per ID }
    for I := 1 to OwnTree.Count - 1 do
      if (Len > 0) and (OwnTree.Kind[I] = xnkElement) then
        for J := I + 1 to I + OwnTree.AttributeCount[I] do
          if (OwnTree.LocalNameUtf8(J) = 'id') and (OwnTree.NamespaceUriUtf8(J) = LandrixXmlNamespaceXml) then
          begin
            S := NormalizeSpace(OwnTree.ValueUtf8(J));
            Found := False;
            Tok := 0;
            while Tok < Len do
              if Parts[Tok] = S then
              begin
                Found := True;
                Parts[Tok] := Parts[Len - 1];
                Dec(Len);
              end
              else
                Inc(Tok);
            if Found then
            begin
              InitItem(Item, xikNode);
              Item.Node := I + K;
              LandrixXmlXPathAppend(Result, Item);
            end;
          end;
  end;

  { collections, base URIs, normalize-unicode and resolve-uri }
  procedure Bases;
  var
    I: Integer;
    T, S: TLandrixXmlUtf8;
    Found, Second: Boolean;
  begin
    case Id of
      xfnCollection, xfnUriCollection:
        begin
          { no collections are available (no default collection either):
            FODC0004 for an invalid URI, else FODC0002 }
          if (ArgCount > 0) and OptStr(0, Item) then
          begin
            if not IsStringLike(Item.Kind) then
              Fail('XPTY0004', Name + ': argument 1 is ' + KindName(Item.Kind) + ', not xs:string');
            S := Item.Text;
            if not CollectionUriValid(S) then
              Fail('FODC0004', Name + ': ''' + LandrixXmlEscapeForMessage(S, 60) + ''' is no valid URI');
            Fail('FODC0002', Name + ': the collection ' + LandrixXmlUtf8ToString(S) + ' is not available');
          end;
          Fail('FODC0002', Name + ': there is no default collection');
        end;
      xfnStaticBaseUri:
        { the static context's (BaseUri); without one () (Saxon gives the
          base URI of the stylesheet or query, not imitated) }
        if FExpr.BaseUri <> '' then
          Result := SingleSeq(StringItem(xikAnyUri, FExpr.BaseUri));
      xfnBaseUri:
        begin
          I := NodeArg;
          { a namespace node has none }
          if (I >= 0) and not IsNamespaceNode(I) then
          begin
            OwnTree := TreeOf(I, K);
            if NodeBaseUri(OwnTree, I - K, S) then
              Result := SingleSeq(StringItem(xikAnyUri, S));
          end;
        end;
      xfnNormalizeUnicode:
        begin
          { the form: XML white space trimmed, ASCII case ignored (Saxon's
            equalsIgnoreCase also takes the Kelvin sign for K: not
            imitated); '' returns the argument; () gives '' unchecked }
          T := 'NFC';
          if ArgCount > 1 then
          begin
            T := Trimmed(ReqStrArg(1));
            for I := 1 to Length(T) do
              if T[I] in ['a'..'z'] then
                T[I] := AnsiChar(Ord(T[I]) - 32);
          end;
          Found := OptStr(0, Item);
          if Found and not IsStringLike(Item.Kind) then
            Fail('XPTY0004', Name + ': argument 1 is ' + KindName(Item.Kind) + ', not xs:string');
          S := '';
          if Found then
            S := Item.Text;
          if Found and (T <> '') then
          begin
            if T = 'NFC' then
              S := LandrixXmlNormalizeUtf8(S, xnfNfc)
            else if T = 'NFD' then
              S := LandrixXmlNormalizeUtf8(S, xnfNfd)
            else if T = 'NFKC' then
              S := LandrixXmlNormalizeUtf8(S, xnfNfkc)
            else if T = 'NFKD' then
              S := LandrixXmlNormalizeUtf8(S, xnfNfkd)
            else
              Fail('FOCH0003', Name + ': the normalization form ''' + LandrixXmlEscapeForMessage(T, 60) +
                ''' is not supported');
          end;
          Result := LandrixXmlXPathStringItem(S);
        end;
      xfnResolveUri:
        begin
          { RFC 3986 resolution (F&O 2.0 allows RFC 2396 or 3986); an
            absolute reference is returned unchanged; FORG0002 for an
            invalid reference or a base that is no absolute hierarchical URI
            or has a fragment; without a base: the static base URI, FONS0005
            if there is none }
          { without a base, also () in XPath 4.0: the static base URI }
          Second := ArgCount > 1;
          if Second and Xp40 then
            Second := GivenText(1, T)
          else if Second then
            T := ReqStrArg(1);
          if not OptStr(0, Item) then
            Exit;
          if not IsStringLike(Item.Kind) then
            Fail('XPTY0004', Name + ': argument 1 is ' + KindName(Item.Kind) + ', not xs:string');
          S := Item.Text;
          if not AnyUriValid(S) or not UriResolvable(S) then
            Fail('FORG0002', Name + ': ''' + LandrixXmlEscapeForMessage(S, 60) + ''' is no valid URI');
          { an absolute reference unchanged (F&O 2.0), a resolved one with
            its white space collapsed (as Saxon) }
          if SplitUri(S).HasScheme then
          begin
            Result := SingleSeq(StringItem(xikAnyUri, S));
            Exit;
          end;
          if not Second then
          begin
            if FExpr.BaseUri = '' then
              Fail('FONS0005', Name + ': there is no static base URI');
            T := FExpr.BaseUri;
          end;
          { XPath 4.0: a fragment of the base is ignored, and a base such as
            "urn:x:y" resolved as RFC 3986 says }
          Found := AnyUriValid(T) and UriResolvable(T) and SplitUri(T).HasScheme and (Xp40 or
            not SplitUri(T).HasFragment and (SplitUri(T).HasAuthority or (Copy(SplitUri(T).Path, 1, 1) = '/')));
          if not Found then
            Fail('FORG0002', Name + ': the base ''' + LandrixXmlEscapeForMessage(T, 60) +
              ''' is no absolute hierarchical URI');
          Result := SingleSeq(StringItem(xikAnyUri, NormalizeSpace(ResolveUriReference(S, T))));
        end;
    end;
  end;

  { error }
  procedure Errors;
  var
    T: TLandrixXmlUtf8;
    Found: Boolean;
    Raised: ELandrixXmlXPathError;
  begin
    { the error code is the QName (LandrixXmlXPathErrorCodeName: the
      local name in the W3C error namespace), FOER0000 without one;
      the description must be a string; the third argument is
      evaluated (its errors come first, as in Saxon) and kept with
      the message of the error (RaisedValue, err:value of
      xsl:catch). XPath 2.0 has no error(()), Saxon (XPath 3.1) does. }
    Found := (ArgCount > 0) and OptAtom(0, Item);
    if (ArgCount = 1) and not Found and Xp20 then
      Fail('XPTY0004', Name + ': the error code must not be empty');
    if Found then
    begin
      if (Item.Kind = xikUntypedAtomic) and not Xp20 then
        Fail('XPTY0117', Name + ': xs:untypedAtomic does not convert to xs:QName');
      if Item.Kind <> xikQName then
        Fail('XPTY0004', Name + ': ' + KindName(Item.Kind) + ' is not an xs:QName');
    end;
    T := 'error() was called';
    if ArgCount > 1 then
      T := ReqStrArg(1);
    FRaisedValue := LandrixXmlXPathEmpty;
    if ArgCount > 2 then
    begin
        FRaisedValue := Arg(2);
      NoteHeld(FRaisedValue);
    end;
    if Found then
    begin
      FRaisedCodeUri := ItemQName(Item).NamespaceUri;
      FRaisedCodePrefix := ItemQName(Item).Prefix;
      FRaisedCodeLocal := ItemQName(Item).LocalName;
    end
    else
    begin
      FRaisedCodeUri := LandrixXmlXPathErrorNamespace;
      FRaisedCodePrefix := 'err';
      FRaisedCodeLocal := 'FOER0000';
    end;
    Raised := ELandrixXmlXPathRaised.CreateXPath(LandrixXmlXPathErrorCodeName(
      LandrixXmlUtf8ToString(FRaisedCodeUri), LandrixXmlUtf8ToString(FRaisedCodeLocal)),
      LandrixXmlUtf8ToString(T));
    FRaisedMessage := Raised.Message;
    FRaisedDescription := T;
    raise Raised;
  end;

  { QNames and prefixes }
  procedure QNames;
  var
    I, J: Integer;
    T, R, S: TLandrixXmlUtf8;
    Parts, Uris: TLandrixXmlUtf8Array;
    T2: TLandrixXmlXPathItemKind;
  begin
    Parts := nil;
    case Id of
      xfnResolveQName:
        begin
          { the element is checked also for an empty name, as Saxon does }
          I := ElementArg(1);
          if not OptStr(0, Item) then
            Exit;
          if not IsStringLike(Item.Kind) then
            Fail('XPTY0004', Name + ': argument 1 is ' + KindName(Item.Kind) + ', not xs:string');
          S := Trimmed(Item.Text);
          if not SplitQName(S, T, R) then
            Fail('FOCA0002', '''' + LandrixXmlEscapeForMessage(Item.Text, 60) + ''' is no lexical xs:QName');
          { without a prefix: the default namespace, if any }
          if not OwnTree.LookupNamespace(I - K, T, S) and (T <> '') then
            Fail('FONS0004', 'the prefix "' + LandrixXmlUtf8ToString(T) + '" is not bound');
          Result := SingleSeq(QNameItem(S, T, R));
        end;
      xfnNamespaceUriForPrefix:
        begin
          T := StrArg(0);
          I := ElementArg(1);
          if OwnTree.LookupNamespace(I - K, T, S) then
            Result := SingleSeq(StringItem(xikAnyUri, S));
        end;
      xfnInScopePrefixes:
        begin
          I := ElementArg(0);
          SortedNamespaces(OwnTree, I - K, Parts, Uris);
          { F&O 2.0 returns a prefix as an xs:NCName, Saxon as an xs:string }
          T2 := xikString;
          if Xp20 then
            T2 := xikNCName;
          for J := 0 to Integer(High(Parts)) do
            if Parts[J] = '' then
              LandrixXmlXPathAppend(Result, StringItem(xikString, ''))
            else
              LandrixXmlXPathAppend(Result, StringItem(T2, Parts[J]));
        end;
      xfnPrefixFromQName, xfnLocalNameFromQName, xfnNamespaceUriFromQName:
        begin
          if not OptAtom(0, Item) then
            Exit;
          if (Item.Kind = xikUntypedAtomic) and not Xp20 then
            Fail('XPTY0117', Name + ': xs:untypedAtomic does not convert to xs:QName');
          if Item.Kind <> xikQName then
            Fail('XPTY0004', Name + ': ' + KindName(Item.Kind) + ' is not an xs:QName');
          case Id of
            xfnPrefixFromQName:
              if ItemQName(Item).Prefix <> '' then
                Result := SingleSeq(StringItem(xikNCName, ItemQName(Item).Prefix));
            xfnLocalNameFromQName:
              Result := SingleSeq(StringItem(xikNCName, ItemQName(Item).LocalName));
          else
            Result := SingleSeq(StringItem(xikAnyUri, ItemQName(Item).NamespaceUri));
          end;
        end;
    end;
  end;

  { the environment, text resources and function-lookup }
  procedure Resources;
  var
    I: Integer;
    A, B: TLandrixXmlXPathSequence;
    S: TLandrixXmlUtf8;
    MapArgs: array of TLandrixXmlXPathSequence;
  begin
    case Id of
      xfnDefaultLanguage:
        { no locale is read: always English }
        Result := SingleSeq(StringItem(xikLanguage, 'en'));
      xfnEnvironmentVariable:
        { the environment of the process is not shown: no variable exists }
        ReqStrArg(0);
      xfnAvailableEnvironmentVariables:
        { none }
        ;
      xfnCollationKey:
        begin
          S := ReqStrArg(0);
          CheckCollation(1);
          Result := SingleSeq(CodepointCollationKey(Folded(S)));
        end;
      xfnParseIetfDate:
        if OptStr(0, Item) then
        begin
          if not IsStringLike(Item.Kind) then
            Fail('XPTY0004', Name + ': argument 1 is ' + KindName(Item.Kind) + ', not xs:string');
          Result := SingleSeq(ParseIetfDate(Item.Text));
        end;
      xfnFunctionLookup:
        begin
          { called through the item function-lookup#2 the focus is the one
            the reference took (F&O 3.1 section 1.7.4, as lang#1); Saxon's
            result does not follow that focus (position() gives 1 on every
            item). Saxon difference: function-lookup-focus }
          A := SigArg(0);
          B := SigArg(1);
          Result := LookupFunctionItem(A.Items[0], B.Items[0], Context, Position, Size, ContextItem);
        end;
      xfnUnparsedText, xfnUnparsedTextLines, xfnUnparsedTextAvailable, xfnJsonDoc:
        begin
          MapArgs := nil;
          SetLength(MapArgs, ArgCount);
          for I := 0 to ArgCount - 1 do
            MapArgs[I] := SigArg(I);
          Result := CallTextFunction(Id, MapArgs);
        end;
    end;
  end;

  { JSON }
  procedure Json;
  var
    A, B: TLandrixXmlXPathSequence;
    Found: Boolean;
  begin
    case Id of
      xfnParseJson, xfnJsonToXml:
        begin
          { json-to-xml in XPath 1.0 compatibility mode: '' for an empty
            node selection, as parse-xml }
          if (Id = xfnJsonToXml) and Xp10 then
          begin
            Found := OptStr(0, Item);
            if Found and not IsStringLike(Item.Kind) then
              Fail('XPTY0004', Name + ': argument 1 is ' + KindName(Item.Kind) + ', not xs:string');
          end
          else
          begin
            A := SigArg(0);
            Found := A.Count > 0;
            if Found then
              Item := A.Items[0];
          end;
          if ArgCount > 1 then
            B := SigArg(1)
          else
            B := LandrixXmlXPathEmpty;
          if Found then
            Result := ParseJson(Item.Text, B, Name, Id = xfnJsonToXml);
        end;
      xfnXmlToJson:
        begin
          A := SigArg(0);
          if ArgCount > 1 then
            B := SigArg(1)
          else
            B := LandrixXmlXPathEmpty;
          if A.Count > 0 then
            Result := XmlToJson(A.Items[0].Node, B, Name);
        end;
    end;
  end;

  { random numbers, names of functions, xs:QName }
  procedure Functions;
  var
    A: TLandrixXmlXPathSequence;
    Found: Boolean;
  begin
    case Id of
      xfnRandomNumberGenerator:
        begin
          { without a seed (no argument, the empty sequence): the seed is
            the instant of current-dateTime(), the same for the evaluator
            until CurrentDateTime is set or cleared, or ImplicitTimeZone is
            set while the clock has no time zone (F&O 3.1 section 4.9.1:
            the same result within an execution scope, likely another one
            in the next); a seed of any atomic type is taken by its type
            and its value (see RandomSeed). Both forms read the dynamic
            context: references and inline functions with a call are bound
            to the evaluator (the parser marks them) }
          Found := False;
          if ArgCount > 0 then
          begin
            A := SigArg(0);
            Found := A.Count > 0;
            if Found then
              Item := A.Items[0];
          end;
          if not Found then
            Item := ClockItem(xikDateTime);
          Result := SingleSeq(RandomGenerator(Self, RandomSeed(Item, FImplicitTimeZone)));
        end;
      xfnFunctionName, xfnFunctionArity:
        begin
          { XPath 1.0 compatibility mode: the first item (a static call) }
          if Xp10 then
            A := FirstOnly(Arg(0))
          else
            A := Arg(0);
          if (A.Count <> 1) or not (A.Items[0].Kind in LandrixXmlXPathFunctionItemKinds) then
            Fail('XPTY0004', Name + ': the argument is not one function item');
          { a map or array: arity 1, no name }
          if Id = xfnFunctionArity then
            Result := SingleSeq(IntegerItemOf(ItemArity(A.Items[0])))
          else if A.Items[0].Kind <> xikFunction then
            { no name }
          else if ItemFunction(A.Items[0]).LocalName <> '' then
            Result := SingleSeq(QNameItem(ItemFunction(A.Items[0]).NamespaceUri, ItemFunction(A.Items[0]).Prefix,
              ItemFunction(A.Items[0]).LocalName));
        end;
      xfnXsQName:
        if CastArg(0, Item) then
          Result := SingleSeq(CastToQName(Item, FExpr, Xp20, FNodes[FNodes[Index].Children[0]].Kind = xakString));
    end;
  end;

  { name, local-name and namespace-uri }
  procedure Names;
  var
    I, K: Integer;
    S: TLandrixXmlUtf8;
  begin
    K := 0;
    I := NodeArg;
    S := '';
    if (I >= 0) and IsNamespaceNode(I) then
    begin
      { the prefix, in no namespace }
      if Id <> xfnNamespaceUri then
        S := NamespacePrefix(I);
    end
    else if I >= 0 then
    begin
      OwnTree := TreeOf(I, K);
      case Id of
        xfnName: S := OwnTree.NameUtf8(I - K);
        xfnLocalName: S := OwnTree.LocalNameUtf8(I - K);
      else
        S := OwnTree.NamespaceUriUtf8(I - K);
      end;
    end;
    if Id = xfnNamespaceUri then
      Result := SingleSeq(StringItem(xikAnyUri, S))
    else
      Result := LandrixXmlXPathStringItem(S);
  end;

  { root, position, last, reverse, head and tail }
  procedure Places;
  var
    I: Integer;
    A: TLandrixXmlXPathSequence;
  begin
    A := LandrixXmlXPathEmpty;
    case Id of
      xfnRoot:
        begin
          I := GNodeArg(A);
          if I >= 0 then
            Result := LandrixXmlXPathNodeItem(RootOf(I))
          else if I = -2 then
            Result := SingleSeq(JRoot(A.Items[0]));
        end;
      xfnPosition, xfnLast:
        begin
          if Position <= 0 then
            Fail('XPDY0002', Name + ': no context');
          if Id = xfnPosition then
            Result := SingleSeq(IntegerItemOf(Position))
          else
            Result := SingleSeq(IntegerItemOf(Size));
        end;
      xfnReverse:
        begin
          A := Arg(0);
          for I := A.Count - 1 downto 0 do
            LandrixXmlXPathAppend(Result, A.Items[I]);
        end;
      xfnHead:
        begin
          A := Arg(0);
          if A.Count > 0 then
            Result := SingleSeq(A.Items[0]);
        end;
      xfnTail:
        begin
          A := Arg(0);
          for I := 1 to A.Count - 1 do
            LandrixXmlXPathAppend(Result, A.Items[I]);
        end;
    end;
  end;

  { contains-token }
  procedure TokenSearch;
  var
    I, J, K, Len: Integer;
    A: TLandrixXmlXPathSequence;
    T, S: TLandrixXmlUtf8;
    Found: Boolean;
  begin
    A := Atomize(Arg(0));
    for I := 0 to A.Count - 1 do
      if not IsStringLike(A.Items[I].Kind) then
        Fail('XPTY0004', Name + ': ' + KindName(A.Items[I].Kind) + ' is not an xs:string');
    { the token without white space at its ends; an empty one is in no
      string }
    T := ReqStrArg(1);
    J := 1;
    Len := Length(T);
    while (J <= Len) and (AnsiChar(T[J]) in [' ', #9, #10, #13]) do
      Inc(J);
    while (Len >= J) and (AnsiChar(T[Len]) in [' ', #9, #10, #13]) do
      Dec(Len);
    T := Folded(Copy(T, J, Len - J + 1));
    Found := False;
    if T <> '' then
      for I := 0 to A.Count - 1 do
      begin
        S := Folded(A.Items[I].Text);
        { each token of S: from J up to the white space at K }
        J := 1;
        while not Found and (J <= Length(S)) do
        begin
          while (J <= Length(S)) and (AnsiChar(S[J]) in [' ', #9, #10, #13]) do
            Inc(J);
          K := J;
          while (K <= Length(S)) and not (AnsiChar(S[K]) in [' ', #9, #10, #13]) do
            Inc(K);
          if (K > J) and (K - J = Length(T)) and (Copy(S, J, K - J) = T) then
            Found := True;
          J := K;
        end;
        if Found then
          Break;
      end;
    Result := BooleanSeq(Found);
  end;

  { has-children and path }
  procedure Paths;
  var
    I, J, K: Integer;
    A: TLandrixXmlXPathSequence;
    T, S: TLandrixXmlUtf8;
    Found: Boolean;
  begin
    A := LandrixXmlXPathEmpty;
    case Id of
      xfnHasChildren:
        begin
          I := GNodeArg(A);
          Found := False;
          if (I >= 0) and not IsNamespaceNode(I) then
          begin
            OwnTree := TreeOf(I, K);
            Found := OwnTree.FirstChild(I - K) >= 0;
          end
          else if I = -2 then
            Found := JHasChildren(A.Items[0]);
          Result := BooleanSeq(Found);
        end;
      xfnPath:
        begin
          I := GNodeArg(A);
          if I = -2 then
            Result := LandrixXmlXPathStringItem(JNodePath(A.Items[0], A.Items[0], False))
          else if I >= 0 then
          begin
            J := NodePlace(I);
            S := '';
            if not IsNamespaceNode(J) then
            begin
              OwnTree := TreeOf(J, K);
              S := OwnTree.PathUtf8(J - K);
            end;
            if IsNamespaceNode(J) then
              { without a parent: the root of its tree }
              S := 'Q{' + LandrixXmlXPathFunctionNamespace + '}root()'
            else if IsNamespaceNode(I) then
            begin
              T := NamespacePrefix(I);
              if T = '' then
                T := '*[Q{' + LandrixXmlXPathFunctionNamespace + '}local-name()=""]';
              S := S + '/namespace::' + T;
            end;
            Result := LandrixXmlXPathStringItem(S);
          end;
        end;
    end;
  end;

  { innermost and outermost }
  procedure Nested;
  var
    I, J, K: Integer;
    A, B: TLandrixXmlXPathSequence;
    AnyJNode: Boolean;
  begin
    K := 0;
    { a copy in document order (the argument may be a variable's
      storage) }
    A := Arg(0);
    B := LandrixXmlXPathEmpty;
    AnyJNode := False;
    for I := 0 to A.Count - 1 do
      if A.Items[I].Kind = xikNode then
        LandrixXmlXPathAppend(B, A.Items[I])
      else if Xp40 and (A.Items[I].Kind = xikJNode) then
      begin
        CheckContainer(A.Items[I]);
        AnyJNode := True;
      end
      else
        Fail('XPTY0004', Name + ': ' + KindName(A.Items[I].Kind) + ' is not a node');
    SortNodes(B);
    { an ancestor comes before its descendants and its attributes,
      which follow it up to the end of its subtree: outermost keeps a
      node unless it is in the subtree of the last node kept (an
      ancestor of it in B is, or is in the subtree of, the last node
      kept); innermost keeps a node unless the next one is in its
      subtree }
    J := -1;
    for I := 0 to B.Count - 1 do
    begin
      if IsNamespaceNode(B.Items[I].Node) then
      begin
        { in the subtree of its parent, the ancestor of no node }
        if (Id = xfnOutermost) and (J >= 0) and (NodePlace(B.Items[I].Node) <= J) then
          Continue;
      end
      else if Id = xfnOutermost then
      begin
        if (J >= 0) and (B.Items[I].Node <= J) then
          Continue;
        OwnTree := TreeOf(B.Items[I].Node, K);
        J := OwnTree.SubtreeEnd[B.Items[I].Node - K] + K;
      end
      else if I + 1 < B.Count then
      begin
        OwnTree := TreeOf(B.Items[I].Node, K);
        if NodePlace(B.Items[I + 1].Node) <= OwnTree.SubtreeEnd[B.Items[I].Node - K] + K then
          Continue;
      end;
      LandrixXmlXPathAppend(Result, B.Items[I]);
    end;
    if AnyJNode then
      JNested(A, Id = xfnOutermost, Result);
  end;

  { distinct-values to document }
  procedure Sequences;
  var
    I: Integer;
    A, B: TLandrixXmlXPathSequence;
    S: TLandrixXmlUtf8;
    Start, Stop: TLandrixXmlDouble;
  begin
    case Id of
      xfnDistinctValues:
        if Coll <> xclCodepoint then
          Result := DistinctFolded(Atomize(Arg(0)))
        else
          Result := DistinctValues(Atomize(Arg(0)));
      xfnSubsequence:
        begin
          A := Arg(0);
          Start := RoundedDouble(DoubleArg(1));
          if ArgCount > 2 then
            Stop := LandrixXmlDoubleAdd(Start, RoundedDouble(DoubleArg(2)))
          else
            Stop := Start;
          for I := 1 to A.Count do
            if InRange(I, Start, Stop, ArgCount > 2) then
              LandrixXmlXPathAppend(Result, A.Items[I - 1]);
        end;
      xfnIndexOf:
        begin
          A := Atomize(Arg(0));
          if Xp10 then
            B := Atomize(FirstOnly(Arg(1)))
          else
            B := Atomize(Arg(1));
          if B.Count <> 1 then
            Fail('XPTY0004', Name + ': the search value must be a single item');
          for I := 0 to A.Count - 1 do
            if SameValue(A.Items[I], B.Items[0], False) then
              LandrixXmlXPathAppend(Result, IntegerItemOf(Int64(I) + 1));
        end;
      xfnData:
        if ArgCount = 0 then
          Result := Atomize(ContextSeq)
        else
          Result := Atomize(Arg(0));
      xfnExactlyOne, xfnZeroOrOne, xfnOneOrMore:
        begin
          A := Arg(0);
          if (Id = xfnExactlyOne) and (A.Count <> 1) then
            Fail('FORG0005', Name + ': not exactly one item');
          if (Id = xfnZeroOrOne) and (A.Count > 1) then
            Fail('FORG0003', Name + ': more than one item');
          if (Id = xfnOneOrMore) and (A.Count = 0) then
            Fail('FORG0004', Name + ': no item');
          Result := A;
        end;
      xfnCurrent:
        begin
          { none in the body of an inline function (as current() of XSLT
            in Saxon) }
          if FInlineBody then
            Fail('XTDE1360', Name + ': no current node in the body of an inline function');
          if FCurrentNode < 0 then
            Fail('XPDY0002', Name + ': no current node');
          Result := LandrixXmlXPathNodeItem(FCurrentNode);
        end;
      xfnDocument:
        { the XSLT function with one argument: a URI AddDocument knows }
        if OptAtom(0, Item) then
        begin
          S := StringOf(Item);
          I := DocumentNode(S);
          if I < 0 then
            Fail('FODC0002', Name + ': the document ' + LandrixXmlUtf8ToString(S) + ' is not available');
          Result := LandrixXmlXPathNodeItem(I);
        end;
    end;
  end;

  { the parts of dates and durations }
  procedure DateParts;
  var
    T2: TLandrixXmlXPathItemKind;
  begin
    case Id of
      xfnYearsFromDuration .. xfnSecondsFromDuration:
        if OptAtom(0, Item) then
        begin
          if Item.Kind = xikUntypedAtomic then
            Item := CastTo(Item, xikDuration, Xp20);
          if not (Item.Kind in DurationKinds) then
            Fail('XPTY0004', Name + ': ' + KindName(Item.Kind) + ' is not a duration');
          Result := SingleSeq(DurationComponent(Item, Id));
        end;
      xfnYearFromDateTime .. xfnTimezoneFromTime:
        if OptAtom(0, Item) then
        begin
          case Id of
            xfnYearFromDateTime .. xfnTimezoneFromDateTime: T2 := xikDateTime;
            xfnYearFromDate .. xfnTimezoneFromDate: T2 := xikDate;
          else
            T2 := xikTime;
          end;
          Item := PlainDateTime(Item);
          if Item.Kind = xikUntypedAtomic then
            Item := CastTo(Item, T2, Xp20);
          if Item.Kind <> T2 then
            Fail('XPTY0004', Name + ': ' + KindName(Item.Kind) + ' is not ' + KindName(T2));
          if Id in [xfnTimezoneFromDateTime, xfnTimezoneFromDate, xfnTimezoneFromTime] then
          begin
            if ItemDateTime(Item).HasTimeZone then
              Result := SingleSeq(DurationItem(xikDayTimeDuration, LandrixXmlDecimalZero,
                LandrixXmlDecimalFromInt64(Int64(ItemDateTime(Item).TimeZone) * 60)));
          end
          else
            Result := SingleSeq(DateComponent(Item, Id));
        end;
    end;
  end;

  { time zones, the current date, formatting }
  procedure Dates;
  var
    V64: Int64;
    Found, Second: Boolean;
    T2: TLandrixXmlXPathItemKind;
  begin
    case Id of
      xfnAdjustDateTimeToTimezone, xfnAdjustDateToTimezone, xfnAdjustTimeToTimezone:
        if OptAtom(0, Item) then
        begin
          case Id of
            xfnAdjustDateTimeToTimezone: T2 := xikDateTime;
            xfnAdjustDateToTimezone: T2 := xikDate;
          else
            T2 := xikTime;
          end;
          Item := PlainDateTime(Item);
          if Item.Kind = xikUntypedAtomic then
            Item := CastTo(Item, T2, Xp20);
          if Item.Kind <> T2 then
            Fail('XPTY0004', Name + ': ' + KindName(Item.Kind) + ' is not ' + KindName(T2));
          if ArgCount = 1 then
            Result := SingleSeq(AdjustToTimeZone(Item, True, FImplicitTimeZone, Xp20))
          else if not OptAtom(1, Acc) then
            Result := SingleSeq(AdjustToTimeZone(Item, False, 0, Xp20))
          else
          begin
            if Acc.Kind = xikUntypedAtomic then
              Acc := CastTo(Acc, xikDayTimeDuration, Xp20);
            { XPath 4.0 (coercion rules): an xs:duration without months }
            if Xp40 and (Acc.Kind = xikDuration) and (ItemMonths(Acc) = 0) then
              Acc := CastTo(Acc, xikDayTimeDuration, False);
            if Acc.Kind <> xikDayTimeDuration then
              Fail('XPTY0004', Name + ': the time zone must be an xs:dayTimeDuration');
            { whole minutes from -PT14H to PT14H }
            if not LandrixXmlDecimalTryToInt64(ItemSeconds(Acc), V64) or (V64 mod 60 <> 0) or (V64 > 50400) or
              (V64 < -50400) or not LandrixXmlDecimalIsInteger(ItemSeconds(Acc)) then
              Fail('FODT0003', Name + ': invalid time zone ' + LandrixXmlUtf8ToString(Acc.Text));
            Result := SingleSeq(AdjustToTimeZone(Item, True, Integer(V64 div 60), Xp20));
          end;
        end;
      xfnDateTime:
        begin
          { the cardinality of both arguments first, then each type, also
            when the other argument is empty }
          Found := OptAtom(0, Item);
          Second := OptAtom(1, Acc);
          if Found and (Item.Kind = xikUntypedAtomic) then
            Item := CastTo(Item, xikDate, Xp20);
          if Found and (Item.Kind <> xikDate) then
            Fail('XPTY0004', Name + ': the first argument must be an xs:date');
          if Second then
          begin
            if Acc.Kind = xikUntypedAtomic then
              Acc := CastTo(Acc, xikTime, Xp20);
            if Acc.Kind <> xikTime then
              Fail('XPTY0004', Name + ': the second argument must be an xs:time');
            if Found then
              Result := SingleSeq(CombineDateTime(Item, Acc));
          end;
        end;
      xfnCurrentDateTime:
        begin
          Item := ClockItem(xikDateTime);
          if not Xp20 then
            Item.Kind := xikDateTimeStamp;
          Result := SingleSeq(Item);
        end;
      xfnCurrentDate:
        Result := SingleSeq(ClockItem(xikDate));
      xfnCurrentTime:
        Result := SingleSeq(ClockItem(xikTime));
      xfnFormatNumber, xfnFormatDateTime, xfnFormatDate, xfnFormatTime, xfnFormatInteger:
        Result := CallFormat(Index, Context, Position, Size, ContextItem);
    end;
  end;

  { math:* and implicit-timezone }
  procedure Maths;
  var
    Start, Stop: TLandrixXmlDouble;
  begin
    case Id of
      xfnMathPi:
        Result := SingleSeq(DoubleItem(MathPiDouble(4)));
      xfnMathExp, xfnMathExp10, xfnMathLog, xfnMathLog10, xfnMathSqrt, xfnMathSin, xfnMathCos, xfnMathTan,
      xfnMathAsin, xfnMathAcos, xfnMathAtan:
        if OptDouble(0, Start) then
        begin
          case Id of
            xfnMathExp: Start := MathExp(Start);
            xfnMathExp10: Start := MathExp10(Start);
            xfnMathLog: Start := MathLog(Start, False);
            xfnMathLog10: Start := MathLog(Start, True);
            xfnMathSqrt: Start := MathSqrtDouble(Start);
            xfnMathSin: Start := MathTrig(Start, 0);
            xfnMathCos: Start := MathTrig(Start, 1);
            xfnMathTan: Start := MathTrig(Start, 2);
            xfnMathAsin: Start := MathArcSinCos(Start, False);
            xfnMathAcos: Start := MathArcSinCos(Start, True);
          else
            Start := MathAtan(Start);
          end;
          Result := SingleSeq(DoubleItem(Start));
        end;
      xfnMathPow:
        begin
          { the exponent is checked also for an empty base (as Saxon) }
          Stop := ReqDouble(1);
          if OptDouble(0, Start) then
            Result := SingleSeq(DoubleItem(MathPow(Start, Stop)));
        end;
      xfnMathAtan2:
        begin
          Start := ReqDouble(0);
          Result := SingleSeq(DoubleItem(MathAtan2(Start, ReqDouble(1))));
        end;
      xfnImplicitTimezone:
        Result := SingleSeq(DurationItem(xikDayTimeDuration, LandrixXmlDecimalZero,
          LandrixXmlDecimalFromInt64(Int64(FImplicitTimeZone) * 60)));
    end;
  end;

  { the constructor functions }
  procedure Constructors;
  var
    A: TLandrixXmlXPathSequence;
  begin
    case Id of
      xfnXsString, xfnXsBoolean, xfnXsDecimal, xfnXsInteger, xfnXsDouble, xfnXsFloat, xfnXsDate,
      xfnXsDateTime, xfnXsTime, xfnXsAnyUri, xfnXsUntypedAtomic, xfnXsNonPositiveInteger .. xfnXsPositiveInteger,
      xfnXsNormalizedString .. xfnXsENTITY, xfnXsDuration .. xfnXsDayTimeDuration,
      xfnXsGYearMonth .. xfnXsBase64Binary, xfnXsNumeric, xfnXsDateTimeStamp .. xfnXsENTITIES:
        begin
          { in XPath 1.0 compatibility mode the union constructor takes the
            first item (the function conversion rules of 1.0), before it is
            atomized (as Saxon: a function item after it is no error) }
          if (Id = xfnXsNumeric) and Xp10 then
          begin
            A := Atomize(FirstOnly(Arg(0)));
            if A.Count = 0 then
              Exit;
            Item := A.Items[0];
          end
          else if not CastArg(0, Item) then
            Exit;
          case Id of
            xfnXsString: Result := SingleSeq(CastTo(Item, xikString, Xp20));
            xfnXsBoolean: Result := SingleSeq(CastTo(Item, xikBoolean, Xp20));
            xfnXsDecimal: Result := SingleSeq(CastTo(Item, xikDecimal, Xp20));
            xfnXsInteger: Result := SingleSeq(CastTo(Item, xikInteger, Xp20));
            xfnXsDouble: Result := SingleSeq(CastTo(Item, xikDouble, Xp20));
            xfnXsFloat: Result := SingleSeq(CastTo(Item, xikFloat, Xp20));
            xfnXsDate: Result := SingleSeq(CastTo(Item, xikDate, Xp20));
            xfnXsDateTime: Result := SingleSeq(CastTo(Item, xikDateTime, Xp20));
            xfnXsTime: Result := SingleSeq(CastTo(Item, xikTime, Xp20));
            xfnXsAnyUri: Result := SingleSeq(CastTo(Item, xikAnyUri, Xp20));
            xfnXsUntypedAtomic: Result := SingleSeq(CastTo(Item, xikUntypedAtomic, Xp20));
            xfnXsNonPositiveInteger .. xfnXsPositiveInteger, xfnXsNormalizedString .. xfnXsENTITY,
            xfnXsDuration .. xfnXsDayTimeDuration, xfnXsGYearMonth .. xfnXsBase64Binary, xfnXsNumeric:
              Result := SingleSeq(CastTo(Item, CastKind(Item, FNodes[Index].AtomicType, Xp40), Xp20));
            xfnXsDateTimeStamp .. xfnXsENTITIES:
              Result := CastToSequence(Item, FNodes[Index].AtomicType, Xp20);
          else
            { every constructor function is listed above }
          end;
        end;
    end;
  end;

begin
  K := 0;
  Coll := FExpr.Collation;
  N := @FNodes[Index];
  ArgCount := Integer(Length(N^.Children));
  Id := TLandrixXmlXPathFunctionId(N^.Op);
  Name := LandrixXmlXPathFunctionName(Id) + '()';
  Result := LandrixXmlXPathEmpty;
  if Xp40 and Changed40 then
  begin
    Result := Value40;
    Exit;
  end;
  case Id of
    xfnContains, xfnStartsWith, xfnEndsWith, xfnSubstringBefore, xfnSubstringAfter, xfnIndexOf,
    xfnCompare:
      CheckCollation(2);
    xfnDeepEqual:
      { the Saxon profile takes an empty collation as the default one (as
        Saxon, whose signature has xs:string? there) }
      if (FExpr.Profile <> xppXPath20) and (ArgCount > 2) and not Xp10 then
      begin
        if OptAtom(2, Item) then
        begin
          if not IsStringLike(Item.Kind) then
            Fail('XPTY0004', Name + ': argument 3 is ' + KindName(Item.Kind) + ', not xs:string');
          Coll := CollationOf(Item.Text, Name);
        end;
      end
      { XPath 1.0 compatibility mode: a literal () is the default
        collation too (as Saxon); another empty sequence becomes '' }
      else if not ((FExpr.Profile <> xppXPath20) and (ArgCount > 2) and LiteralEmpty(2)) then
        CheckCollation(2);
    xfnDistinctValues, xfnMin, xfnMax:
      CheckCollation(1);
    xfnContainsToken:
      CheckCollation(2);
  else
    { no collation argument }
  end;
  { every branch in a routine of its own: the values and temporaries of
    a branch are set up only for the function that is called }
  { not, true, false, boolean, count, exists, empty, string,
    string-length, normalize-space, upper-case, lower-case and the
    functions that call others, of maps and of arrays: see
    CallFunctionInto }
  case Id of
    xfnSum, xfnAvg:
      Totals;
    xfnMin, xfnMax:
      Extremes;
    xfnConcat, xfnStringJoin:
      Joins;
    xfnSubstring, xfnSubstringBefore, xfnSubstringAfter:
      Substrings;
    xfnContains, xfnStartsWith, xfnEndsWith, xfnTranslate:
      Searches;
    xfnMatches, xfnReplace:
      Patterns;
    xfnParseXml, xfnParseXmlFragment, xfnSerialize, xfnAnalyzeString:
      Markup;
    xfnTokenize:
      Tokens;
    xfnStringToCodepoints, xfnCodepointsToString:
      Codepoints;
    xfnNumber:
      Numbers;
    xfnAbs, xfnRound, xfnRoundHalfToEven, xfnFloor, xfnCeiling:
      Roundings;
    xfnNodeName, xfnQName, xfnDeepEqual, xfnCompare, xfnCodepointEqual, xfnDefaultCollation:
      Compares;
    xfnRemove, xfnInsertBefore, xfnUnordered:
      Changes;
    xfnEncodeForUri, xfnIriToUri, xfnEscapeHtmlUri:
      Escapes;
    xfnLang, xfnTrace, xfnDoc, xfnDocAvailable, xfnDocumentUri, xfnNilled:
      Documents;
    xfnId, xfnIdref, xfnElementWithId:
      Ids;
    xfnCollection, xfnUriCollection, xfnStaticBaseUri, xfnBaseUri, xfnNormalizeUnicode, xfnResolveUri:
      Bases;
    xfnError:
      Errors;
    xfnResolveQName, xfnNamespaceUriForPrefix, xfnInScopePrefixes, xfnPrefixFromQName, xfnLocalNameFromQName,
    xfnNamespaceUriFromQName:
      QNames;
    xfnDefaultLanguage, xfnEnvironmentVariable, xfnAvailableEnvironmentVariables, xfnCollationKey,
    xfnParseIetfDate, xfnFunctionLookup, xfnUnparsedText, xfnUnparsedTextLines, xfnUnparsedTextAvailable,
    xfnJsonDoc:
      Resources;
    xfnParseJson, xfnJsonToXml, xfnXmlToJson:
      Json;
    xfnRandomNumberGenerator, xfnFunctionName, xfnFunctionArity, xfnXsQName:
      Functions;
    xfnName, xfnLocalName, xfnNamespaceUri:
      Names;
    xfnRoot, xfnPosition, xfnLast, xfnReverse, xfnHead, xfnTail:
      Places;
    xfnContainsToken:
      TokenSearch;
    xfnHasChildren, xfnPath:
      Paths;
    xfnInnermost, xfnOutermost:
      Nested;
    xfnDistinctValues, xfnSubsequence, xfnIndexOf, xfnData, xfnExactlyOne, xfnZeroOrOne, xfnOneOrMore,
    xfnCurrent, xfnDocument:
      Sequences;
    xfnYearsFromDuration .. xfnSecondsFromDuration, xfnYearFromDateTime .. xfnTimezoneFromTime:
      DateParts;
    xfnAdjustDateTimeToTimezone, xfnAdjustDateToTimezone, xfnAdjustTimeToTimezone, xfnDateTime,
    xfnCurrentDateTime, xfnCurrentDate, xfnCurrentTime, xfnFormatNumber, xfnFormatDateTime, xfnFormatDate,
    xfnFormatTime, xfnFormatInteger:
      Dates;
    xfnMathPi, xfnMathExp, xfnMathExp10, xfnMathLog, xfnMathLog10, xfnMathSqrt, xfnMathSin, xfnMathCos,
    xfnMathTan, xfnMathAsin, xfnMathAcos, xfnMathAtan, xfnMathPow, xfnMathAtan2, xfnImplicitTimezone:
      Maths;
    xfnXsString, xfnXsBoolean, xfnXsDecimal, xfnXsInteger, xfnXsDouble, xfnXsFloat, xfnXsDate, xfnXsDateTime,
    xfnXsTime, xfnXsAnyUri, xfnXsUntypedAtomic, xfnXsNonPositiveInteger .. xfnXsPositiveInteger,
    xfnXsNormalizedString .. xfnXsENTITY, xfnXsDuration .. xfnXsDayTimeDuration,
    xfnXsGYearMonth .. xfnXsBase64Binary, xfnXsNumeric, xfnXsDateTimeStamp .. xfnXsENTITIES:
      Constructors;
  else
    { the functions of CallFunctionInto }
  end;
end;

{$IFDEF LANDRIXXML_CHECK_SIGNATURES}

{ --- the signature check (LANDRIXXML_CHECK_SIGNATURES) ------------------- }

type
  { a failed signature check: no XPath error, so that no try/catch and no
    caller takes it for one }
  ELandrixXmlXPathSignatureCheck = class(Exception);

  { the declared types of a form, parsed }
  TCheckedTypes = class
  public
    Params: array of TLandrixXmlXPathSequenceType;
    ResultType: TLandrixXmlXPathSequenceType;
    HasResult: Boolean;
    Arity: Integer;
  end;

{ the argument number of node Index in the innermost built-in call, or -1 }
function TLandrixXmlXPathEvaluator.CheckArgument(Index: Integer): Integer;
var
  Call, I: Integer;
begin
  Result := -1;
  { the node of another expression (a user function body) }
  if (FCheckCount = 0) or (FCheckCalls[FCheckCount - 1].Busy = Index) or
    (Pointer(FCheckCalls[FCheckCount - 1].Nodes) <> Pointer(FNodes)) then
    Exit;
  Call := FCheckCalls[FCheckCount - 1].Index;
  for I := 0 to Integer(Length(FNodes[Call].Children)) - 1 do
    if FNodes[Call].Children[I] = Index then
    begin
      Result := I;
      Exit;
    end;
end;

{ After a built-in call returned Output: every argument value the
  function evaluated converts to its declared type by the function
  conversion rules (so the function accepted nothing its signature
  refuses; the value it converted the argument to is its own, and shows
  in its result), and the result matches the declared result type. A
  form declared "none" (fn:error) must not return. Function, map and
  array types are not checked (there are no such items). }
procedure TLandrixXmlXPathEvaluator.CheckSignature(const Output: TLandrixXmlXPathSequence);
var
  Call: Integer;
  Id: TLandrixXmlXPathFunctionId;
  Profile: TLandrixXmlXPathProfile;
  Count, I, P: Integer;
  Key, Name: string;
  Sig: TLandrixXmlXPathSignature;
  Types: TCheckedTypes;
begin
  Call := FCheckCount - 1;
  Id := TLandrixXmlXPathFunctionId(FCheckCalls[Call].Nodes[FCheckCalls[Call].Index].Op);
  Count := Integer(Length(FCheckCalls[Call].Nodes[FCheckCalls[Call].Index].Children));
  if Xp20 then
    Profile := xppXPath20
  else if Xp40 then
    Profile := xppXPath40
  else
    Profile := xppXPath31;
  Name := LandrixXmlXPathFunctionName(Id) + '#' + IntToStr(Count);
  Key := IntToStr(Ord(Id)) + '/' + IntToStr(Count) + '/' + IntToStr(Ord(Profile));
  if FCheckTypes = nil then
  begin
    FCheckTypes := TStringList.Create;
    FCheckTypes.Sorted := True;
    FCheckContext := TLandrixXmlXPathStaticContext.Create;
  end;
  FCheckContext.Profile := xppXPath31;
  if Profile = xppXPath40 then
    FCheckContext.Profile := xppXPath40;
  I := FCheckTypes.IndexOf(Key);
  if I >= 0 then
    Types := TCheckedTypes(FCheckTypes.Objects[I])
  else
  begin
    if not LandrixXmlXPathFindSignature(Id, Count, Profile, Sig) then
      raise ELandrixXmlXPathSignatureCheck.Create('signature check: ' + Name + ' has no signature');
    Types := TCheckedTypes.Create;
    try
      Types.Arity := Sig.Arity;
      SetLength(Types.Params, Length(Sig.Params));
      { the parameter types of Saxon in its profile (an argument that
        Saxon takes and F&O does not is accepted there) }
      for P := 0 to Integer(Length(Sig.Params)) - 1 do
        if (Profile <> xppXPath20) and (Profile <> xppXPath40) then
          Types.Params[P] := LandrixXmlXPathParseSequenceType(LandrixXmlStringToUtf8(
            SaxonSignatureType(Id, Count, P, Sig.Params[P].SequenceType)), FCheckContext)
        else
          Types.Params[P] := LandrixXmlXPathParseSequenceType(LandrixXmlStringToUtf8(Sig.Params[P].SequenceType),
            FCheckContext);
      Types.HasResult := Sig.ResultType <> 'none';
      if Types.HasResult then
        Types.ResultType := LandrixXmlXPathParseSequenceType(LandrixXmlStringToUtf8(Sig.ResultType), FCheckContext);
    except
      Types.Free;
      raise;
    end;
    FCheckTypes.AddObject(Key, Types);
  end;
  if not Types.HasResult then
    raise ELandrixXmlXPathSignatureCheck.Create('signature check: ' + Name + ' returned, but is declared none');
  { XPath 1.0 compatibility mode has other argument rules }
  if not Xp10 then
    for I := 0 to Count - 1 do
      if FCheckCalls[Call].Have[I] then
      begin
        { a variadic form: the last parameter type repeats }
        P := I;
        if P >= Integer(Length(Types.Params)) then
          P := Integer(Length(Types.Params)) - 1;
        if Types.Params[P].Kind in [xtkFunction, xtkMap, xtkArray] then
          Continue;
        try
          ConvertTo(FCheckCalls[Call].Args[I], Types.Params[P], Name, Profile = xppXPath20);
        except
          on E: ELandrixXmlXPathError do
            raise ELandrixXmlXPathSignatureCheck.Create('signature check: ' + Name + ' accepted argument ' +
              IntToStr(I + 1) + ', which is not ' + LandrixXmlXPathSequenceTypeName(Types.Params[P]) + ' (' +
              E.Message + ')');
        end;
      end;
  if not (Types.ResultType.Kind in [xtkFunction, xtkMap, xtkArray]) and
    not SequenceMatches(Output, Types.ResultType) then
    raise ELandrixXmlXPathSignatureCheck.Create('signature check: the result of ' + Name + ' (' +
      IntToStr(Output.Count) + ' items) is not ' + LandrixXmlXPathSequenceTypeName(Types.ResultType));
end;

{$ENDIF}
