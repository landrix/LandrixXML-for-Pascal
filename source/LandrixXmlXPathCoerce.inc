{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the coercion rules of XPath 4.0 (section
  3.4 of the draft of 16 December 2026) and the casts to enumerations,
  choices of atomic types, arrays, maps and simple records (section
  4.19.2), for the profile xppXPath40 only.
  Included at the end of the implementation section. }

{ Item is of the choice type T: of one of its alternatives }
function TLandrixXmlXPathEvaluator.ChoiceMatches(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType): Boolean;
var
  I: Integer;
  S: TLandrixXmlXPathSequence;
begin
  S := SingleSeq(Item);
  Result := False;
  I := 0;
  while not Result and (I < LandrixXmlXPathTypePartCount(T)) do
  begin
    Result := SequenceMatches(S, LandrixXmlXPathTypePart(T, I));
    Inc(I);
  end;
end;

{ The name of the field I (from 0) of the record type T, and its type }
function RecordFieldName(const T: TLandrixXmlXPathSequenceType; I: Integer): TLandrixXmlUtf8;
begin
  Result := LandrixXmlXPathTypePart(T, 2 * I).LocalName;
end;

function RecordFieldType(const T: TLandrixXmlXPathSequenceType; I: Integer): TLandrixXmlXPathSequenceType;
begin
  Result := LandrixXmlXPathTypePart(T, 2 * I + 1);
end;

{ Item is of the record type T (section 3.2.10.1): a map with an entry for
  each field and no other one, each key an xs:string, each value of the
  type of the field, in any order. record(*) is the type of the records
  with a label (section 3.2.10.2), which the library does not have: no
  map is one. A nested map is a level of MaxDepth, as in
  ContainerMatches. }
function TLandrixXmlXPathEvaluator.RecordMatches(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType): Boolean;
var
  Name: TLandrixXmlUtf8;
  FieldType: TLandrixXmlXPathSequenceType;
  Entry: PMapEntry;
  I, N: Integer;
  Nested: Boolean;
begin
  N := LandrixXmlXPathTypePartCount(T) div 2;
  Result := (Item.Kind = xikMap) and (T.Parts <> nil) and (ItemMap(Item).Count = N);
  if not Result or (N = 0) then
    Exit;
  CheckContainer(Item);
  if MatchFound(Item, T) then
    Exit;
  Nested := FMatchLevel > 0;
  if FDepth >= FMaxDepth then
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'maps and arrays matched against ' +
      'types nested deeper than ' + IntToStr(FMaxDepth), 0, 0);
  EnterUser(@Name);
  Inc(FDepth);
  Inc(FMatchLevel);
  try
    I := 0;
    while Result and (I < N) do
    begin
      Name := RecordFieldName(T, I);
      { 's': the keys that compare as strings (KeyForm) }
      Entry := ItemMap(Item).FindEntry('s', Name, FormHash('s', Name));
      Result := (Entry <> nil) and (BasicKind(Entry^.Key.Kind) = xikString);
      if Result then
      begin
        FieldType := RecordFieldType(T, I);
        Result := IsAnySequence(FieldType) or SequenceMatches(Entry^.Value, FieldType);
      end;
      Inc(I);
    end;
    if Result and Nested then
      MatchAdd(Item, T);
  finally
    Dec(FDepth);
    MatchLeave;
  end;
end;

{ Item, an instance of the primitive type that T is derived from, as an
  item of the type T, if its value is one of T: 3 or 3.0 as an
  xs:unsignedByte, but not -3, 3.5 or the xs:double 3e0 }
function Relabeled(const Item: TLandrixXmlXPathItem; T: TLandrixXmlXPathItemKind;
  out Output: TLandrixXmlXPathItem): Boolean;
var
  D: TLandrixXmlDecimal;
  S: TLandrixXmlUtf8;
begin
  Result := False;
  Output := Item;
  case T of
    xikInteger, xikNonPositiveInteger .. xikPositiveInteger:
      if BasicKind(Item.Kind) in [xikInteger, xikDecimal] then
      begin
        D := LandrixXmlDecimalRound(ItemDecimal(Item), 0, xdrDown);
        Result := (LandrixXmlDecimalCompare(D, ItemDecimal(Item)) = 0) and
          ((T = xikInteger) or InIntegerRange(D, T));
        if Result then
        begin
          Output := IntegerItem(D);
          Output.Kind := T;
        end;
      end;
    xikNormalizedString .. xikENTITY:
      if BasicKind(Item.Kind) = xikString then
      begin
        S := Item.Text;
        Result := DerivedStringValue(S, T) and (S = Item.Text);
        if Result then
          Output := StringItem(T, S);
      end;
    xikYearMonthDuration, xikDayTimeDuration:
      if Item.Kind in DurationKinds then
      begin
        if T = xikYearMonthDuration then
          Result := LandrixXmlDecimalIsZero(ItemSeconds(Item))
        else
          Result := ItemMonths(Item) = 0;
        if Result then
          Output := CastTo(Item, T, False);
      end;
    xikDateTimeStamp:
      if Item.Kind = xikDateTime then
      begin
        Result := ItemDateTime(Item).HasTimeZone;
        Output.Kind := T;
      end;
  else
    { no derived type }
  end;
end;

{ The atomic value Item converted to the atomic type or enumeration T
  (section 3.4.2): an instance of T stays as it is, an xs:untypedAtomic
  is cast, a number to another primitive numeric type, xs:string and
  xs:anyURI, xs:hexBinary and xs:base64Binary into each other; a value of
  a primitive type that is also one of the derived type T gets that type }
procedure TLandrixXmlXPathEvaluator.CoerceAtomic(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType; const Name: string; out Output: TLandrixXmlXPathItem);
var
  Convert, Ok: Boolean;
begin
  Output := Item;
  if T.Kind = xtkEnum then
  begin
    if (BasicKind(Item.Kind) = xikString) and (Item.Text = T.LocalName) then
      Exit;
    Ok := (Item.Kind in [xikUntypedAtomic, xikAnyUri]) and (Item.Text = T.LocalName);
    if Ok then
      Output := StringItem(xikString, Item.Text);
  end
  else
  begin
    if AtomicKindMatches(Item.Kind, T.AtomicType) then
      Exit;
    if Item.Kind = xikUntypedAtomic then
    begin
      if T.AtomicType in [xikQName, xikNone] then
        Fail('XPTY0117', Name + ': xs:untypedAtomic does not convert to ' + LandrixXmlXPathSequenceTypeName(T));
      if T.AtomicType = xikNumeric then
        Output := CastTo(Item, xikDouble, False)
      else
        Output := CastTo(Item, T.AtomicType, False);
      Exit;
    end;
    case T.AtomicType of
      xikDouble, xikFloat, xikDecimal: Convert := IsNumeric(Item.Kind);
      xikString: Convert := Item.Kind = xikAnyUri;
      xikAnyUri: Convert := BasicKind(Item.Kind) = xikString;
      xikHexBinary, xikBase64Binary: Convert := Item.Kind in BinaryKinds;
    else
      Convert := False;
    end;
    if Convert then
    begin
      Output := CastTo(Item, T.AtomicType, False);
      Exit;
    end;
    Ok := Relabeled(Item, T.AtomicType, Output);
  end;
  if not Ok then
    Fail('XPTY0004', Name + ': ' + KindName(Item.Kind) + ' does not match ' + LandrixXmlXPathSequenceTypeName(T));
end;

{ Item, of no alternative of the choice T, converted to the first one it
  converts to; if there is none, the error of the first }
procedure TLandrixXmlXPathEvaluator.CoerceChoice(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType; const Name: string; var Output: TLandrixXmlXPathSequence);
var
  I, Count: Integer;
  Code, Msg: string;
  Done: Boolean;
begin
  Count := Output.Count;
  Code := '';
  Done := False;
  I := 0;
  while not Done and (I < LandrixXmlXPathTypePartCount(T)) do
  begin
    try
      CoerceItem(Item, LandrixXmlXPathTypePart(T, I), Name, Output);
      Done := True;
    except
      on E: ELandrixXmlXPathError do
      begin
        if IsLimitStop(E) or (E.XPathCode = 'FOER0000') then
          raise;
        { an array may have given some of its members }
        Output.Count := Count;
        if I = 0 then
        begin
          Code := E.XPathCode;
          Msg := Copy(E.Message, Length(E.XPathCode) + 3, MaxInt);
        end;
      end;
    end;
    Inc(I);
  end;
  if not Done then
    Fail(Code, Msg + ' (nor any other type of ' + LandrixXmlXPathSequenceTypeName(T) + ')');
end;

{ The array or map Item converted to the type T (array(X) or map(K, V)):
  a new one, its members or its keys and values converted by the coercion
  rules or, with AsCast, cast. A nested one is a level of MaxDepth, as in
  ContainerMatches. }
function TLandrixXmlXPathEvaluator.CoerceContainer(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType; const Name: string; AsCast: Boolean): TLandrixXmlXPathItem;
var
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  Members: TArrayBuilder;
  Entries: TMapBuilder;
  KeyType, ValueType: TLandrixXmlXPathSequenceType;
  Key: TLandrixXmlXPathItem;
  I: Integer;
  Code: string;

  function Converted(const S: TLandrixXmlXPathSequence; const ToType: TLandrixXmlXPathSequenceType):
    TLandrixXmlXPathSequence;
  begin
    if AsCast then
      Result := CastToSequence40(S, ToType)
    else
      Result := CoerceValue(S, ToType, Name);
  end;

begin
  CheckContainer(Item);
  ValueType := ContainerContentType(T);
  if FDepth >= FMaxDepth then
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'maps and arrays converted to types ' +
      'nested deeper than ' + IntToStr(FMaxDepth), 0, 0);
  EnterUser(@Keys);
  Members := nil;
  Entries := nil;
  Inc(FDepth);
  try
    if Item.Kind = xikArray then
    begin
      Members := TArrayBuilder.Create(Self);
      ArrayMembersOf(ItemArray(Item), Values);
      for I := 0 to Integer(Length(Values)) - 1 do
        Members.Add(Converted(Values[I], ValueType));
      Result := Members.Freeze;
    end
    else
    begin
      Entries := TMapBuilder.Create(Self);
      KeyType := LandrixXmlXPathTypePart(T, 0);
      ItemMap(Item).GetEntries(Keys, Values);
      for I := 0 to Integer(Length(Values)) - 1 do
      begin
        Key := Converted(SingleSeq(Keys[I]), KeyType).Items[0];
        if not Entries.Add(Key, Converted(Values[I], ValueType), False) then
        begin
          Code := 'XPTY0004';
          if AsCast then
            Code := 'XQDY0137';
          Fail(Code, Name + ': two keys of a map are the same as ' + LandrixXmlXPathSequenceTypeName(KeyType));
        end;
      end;
      Result := Entries.Freeze;
    end;
  finally
    Dec(FDepth);
    Members.Free;
    Entries.Free;
  end;
end;

{ The map Item converted to the simple record type T: a new map with an
  xs:string key for each field, the values converted by the coercion rules
  (section 3.4.2) or, with AsCast, cast (section 4.19.2.7); the entries in
  the order they have, then the missing fields, empty, in the order of T.
  An entry that is no field is XPTY0004, a cast leaves it out. A nested map
  is a level of MaxDepth, as in ContainerMatches. }
function TLandrixXmlXPathEvaluator.CoerceRecord(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType; const Name: string; AsCast: Boolean): TLandrixXmlXPathItem;
var
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  Names: array of TLandrixXmlUtf8;
  Seen: array of Boolean;
  Entries: TMapBuilder;
  Value: TLandrixXmlXPathSequence;
  I, F, N, Next, Tried: Integer;
begin
  CheckContainer(Item);
  if FDepth >= FMaxDepth then
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'maps and arrays converted to types ' +
      'nested deeper than ' + IntToStr(FMaxDepth), 0, 0);
  EnterUser(@Keys);
  N := LandrixXmlXPathTypePartCount(T) div 2;
  Names := nil;
  Seen := nil;
  SetLength(Names, N);
  SetLength(Seen, N);
  for F := 0 to N - 1 do
  begin
    Names[F] := RecordFieldName(T, F);
    Seen[F] := False;
  end;
  ItemMap(Item).GetEntries(Keys, Values);
  Next := 0;
  Entries := TMapBuilder.Create(Self);
  Inc(FDepth);
  try
    for I := 0 to Integer(Length(Values)) - 1 do
    begin
      { the field of this name, first the one after the last found }
      F := Next;
      Tried := N;
      if BasicKind(Keys[I].Kind) in [xikString, xikUntypedAtomic, xikAnyUri] then
      begin
        Tried := 0;
        while (Tried < N) and (Names[F] <> Keys[I].Text) do
        begin
          F := (F + 1) mod N;
          Inc(Tried);
        end;
      end;
      if Tried < N then
      begin
        Next := (F + 1) mod N;
        Seen[F] := True;
        if AsCast then
          Value := CastToSequence40(Values[I], RecordFieldType(T, F))
        else
          Value := CoerceValue(Values[I], RecordFieldType(T, F), Name);
        Entries.Add(StringItem(xikString, Names[F]), Value, False);
      end
      else if not AsCast then
        Fail('XPTY0004', Name + ': the key ''' + LandrixXmlEscapeForMessage(AtomicString(Keys[I]), 60) +
          ''' is no field of ' + LandrixXmlXPathSequenceTypeName(T));
    end;
    for F := 0 to N - 1 do
      if not Seen[F] then
      begin
        if not SequenceMatches(LandrixXmlXPathEmpty, RecordFieldType(T, F)) then
          Fail('XPTY0004', Name + ': the field ''' + LandrixXmlEscapeForMessage(Names[F], 60) + ''' of ' +
            LandrixXmlXPathSequenceTypeName(T) + ' is missing');
        Entries.Add(StringItem(xikString, Names[F]), LandrixXmlXPathEmpty, False);
      end;
    Result := Entries.Freeze;
  finally
    Dec(FDepth);
    Entries.Free;
  end;
end;

{ One item converted to the item type of T (section 3.4.2, the item
  coercion rules), what it gives appended to Output }
procedure TLandrixXmlXPathEvaluator.CoerceItem(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType; const Name: string; var Output: TLandrixXmlXPathSequence);
var
  S: TLandrixXmlXPathSequence;
  One: TLandrixXmlXPathItem;
  ItemType: TLandrixXmlXPathSequenceType;
  I: Integer;
begin
  { an atomic item only }
  if (Item.Kind in [xikNode] + LandrixXmlXPathFunctionItemKinds) and LandrixXmlXPathTypeIsAtomic(T) then
  begin
    S := Atomize(SingleSeq(Item));
    for I := 0 to S.Count - 1 do
      CoerceItem(S.Items[I], T, Name, Output);
    Exit;
  end;
  ItemType := T;
  ItemType.Occurrence := xocOne;
  if SequenceMatches(SingleSeq(Item), ItemType) then
  begin
    LandrixXmlXPathAppend(Output, Item);
    Exit;
  end;
  case T.Kind of
    xtkChoice:
      begin
        CoerceChoice(Item, T, Name, Output);
        Exit;
      end;
    xtkAtomic, xtkEnum:
      begin
        CoerceAtomic(Item, T, Name, One);
        LandrixXmlXPathAppend(Output, One);
        Exit;
      end;
    xtkArray, xtkMap:
      if (T.Kind = xtkArray) and (Item.Kind = xikArray) or (T.Kind = xtkMap) and (Item.Kind = xikMap) then
      begin
        LandrixXmlXPathAppend(Output, CoerceContainer(Item, T, Name, False));
        Exit;
      end;
    xtkRecord:
      if (Item.Kind = xikMap) and (T.Parts <> nil) then
      begin
        LandrixXmlXPathAppend(Output, CoerceRecord(Item, T, Name, False));
        Exit;
      end;
    xtkFunction:
      if Item.Kind in LandrixXmlXPathFunctionItemKinds then
      begin
        { one with fewer parameters ignores the arguments after them }
        if ItemArity(Item) > LandrixXmlXPathTypePartCount(T) - 1 then
          raise ELandrixXmlXPathCoercionError.CreateXPath('XPTY0004', Name + ': a function of arity ' +
            IntToStr(ItemArity(Item)) + ' does not match ' + LandrixXmlXPathSequenceTypeName(T));
        LandrixXmlXPathAppend(Output, CoerceFunction(Self, Item, ItemType));
        Exit;
      end;
  else
    { a node of another kind, or no node }
  end;
  Fail('XPTY0004', Name + ': ' + KindName(Item.Kind) + ' does not match ' +
    LandrixXmlXPathSequenceTypeName(ItemType));
end;

{ XPTY0004 if a sequence of Count items has not as many as T allows }
procedure CheckItemCount(Count: Integer; const T: TLandrixXmlXPathSequenceType; const Name: string);
var
  Ok: Boolean;
begin
  case T.Occurrence of
    xocOne: Ok := Count = 1;
    xocOptional: Ok := Count <= 1;
    xocOneOrMore: Ok := Count >= 1;
  else
    Ok := True;
  end;
  if not Ok then
    Fail('XPTY0004', Name + ': ' + IntToStr(Count) + ' items do not match ' + LandrixXmlXPathSequenceTypeName(T));
end;

{ The coercion rules of XPath 4.0 (section 3.4): S converted to the
  sequence type T; a value of the type T stays as it is }
function TLandrixXmlXPathEvaluator.CoerceValue(const S: TLandrixXmlXPathSequence;
  const T: TLandrixXmlXPathSequenceType; const Name: string): TLandrixXmlXPathSequence;
var
  I: Integer;
  Converted: TLandrixXmlXPathSequence;
begin
  if not T.Declared or SequenceMatches(S, T) then
  begin
    Result := S;
    Exit;
  end;
  if T.Kind = xtkEmpty then
    Fail('XPTY0004', Name + ': an empty sequence was expected, got ' + IntToStr(S.Count) + ' items');
  { not in Result, which may be the variable passed as S }
  Converted := LandrixXmlXPathEmpty;
  for I := 0 to S.Count - 1 do
    CoerceItem(S.Items[I], T, Name, Converted);
  CheckItemCount(Converted.Count, T, Name);
  Result := Converted;
end;

{ xakCoerce: the value of let, or the argument of a built-in function,
  converted to its type, or for the empty sequence another expression }
procedure TLandrixXmlXPathEvaluator.EvalCoerce(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
begin
  Output := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  { the function itself has the rules of XPath 1.0 compatibility mode }
  if (FNodes[Index].Op = 0) or not Xp10 then
    Output := CoerceValue(Output, FNodes[Index].SequenceType, LandrixXmlUtf8ToString(FNodes[Index].Text));
  if (Output.Count = 0) and (Length(FNodes[Index].Children) > 1) then
    Output := Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem);
end;

{ The atomic value Item cast to an enumeration or a choice of atomic
  types (section 4.19.2.1; Functions and Operators 4.0, section 23.3.7):
  a string or xs:untypedAtomic to the first alternative that takes it; a
  value of one of the types stays as it is; another one is cast to the
  first type possible. FORG0001 if there is none. }
function TLandrixXmlXPathEvaluator.CastToChoice(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType; Literal: Boolean): TLandrixXmlXPathItem;
var
  Part: TLandrixXmlXPathSequenceType;
  I, Count: Integer;
begin
  Result := Item;
  if not (BasicKind(Item.Kind) in [xikString, xikUntypedAtomic]) and SequenceMatches(SingleSeq(Item), T) then
    Exit;
  Count := 1;
  if T.Kind = xtkChoice then
    Count := LandrixXmlXPathTypePartCount(T);
  for I := 0 to Count - 1 do
  begin
    Part := T;
    if T.Kind = xtkChoice then
      Part := LandrixXmlXPathTypePart(T, I);
    if Part.Kind = xtkEnum then
    begin
      if AtomicString(Item) = Part.LocalName then
      begin
        if BasicKind(Item.Kind) <> xikString then
          Result := StringItem(xikString, Part.LocalName);
        Exit;
      end;
    end
    else if Part.AtomicType = xikQName then
    begin
      if CastableToQName(Item, FExpr, False, Literal) then
      begin
        Result := CastToQName(Item, FExpr, False, Literal);
        Exit;
      end;
    end
    else if (Part.AtomicType <> xikNone) and Castable(Item, CastKind(Item, Part.AtomicType, True), False) then
    begin
      Result := CastTo(Item, CastKind(Item, Part.AtomicType, True), False);
      Exit;
    end;
  end;
  Fail('FORG0001', 'cannot cast ' + KindName(Item.Kind) + ' ''' + LandrixXmlEscapeForMessage(AtomicString(Item), 60) +
    ''' to ' + LandrixXmlXPathSequenceTypeName(T));
end;

{ Item, not of the item type T, cast to it (section 4.19.2.4): XPTY0004
  where T is no type to cast to (a node or function type, a choice that
  has one, xs:anyAtomicType) }
function TLandrixXmlXPathEvaluator.CastItem40(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType): TLandrixXmlXPathItem;
var
  S: TLandrixXmlXPathSequence;
begin
  if (T.Kind = xtkArray) and (Item.Kind = xikArray) or (T.Kind = xtkMap) and (Item.Kind = xikMap) then
  begin
    Result := CoerceContainer(Item, T, 'cast', True);
    Exit;
  end;
  if (T.Kind = xtkRecord) and (Item.Kind = xikMap) and (T.Parts <> nil) then
  begin
    Result := CoerceRecord(Item, T, 'cast', True);
    Exit;
  end;
  if not LandrixXmlXPathTypeIsAtomic(T) or (T.Kind = xtkAtomic) and (T.AtomicType in [xikNone, xikAnyAtomic]) then
    Fail('XPTY0004', 'cannot cast ' + KindName(Item.Kind) + ' to ' + LandrixXmlXPathSequenceTypeName(T));
  S := Atomize(SingleSeq(Item));
  if S.Count <> 1 then
    Fail('XPTY0004', 'a sequence of ' + IntToStr(S.Count) + ' items cannot be cast to ' +
      LandrixXmlXPathSequenceTypeName(T));
  if T.Kind <> xtkAtomic then
    Result := CastToChoice(S.Items[0], T, False)
  else if T.AtomicType = xikQName then
    Result := CastToQName(S.Items[0], FExpr, False, False)
  else
    Result := CastTo(S.Items[0], CastKind(S.Items[0], T.AtomicType, True), False);
end;

{ S, a member of an array or a key or value of a map, cast to the sequence
  type T (section 4.19.2.4): each item that is not of its item type }
function TLandrixXmlXPathEvaluator.CastToSequence40(const S: TLandrixXmlXPathSequence;
  const T: TLandrixXmlXPathSequenceType): TLandrixXmlXPathSequence;
var
  ItemType: TLandrixXmlXPathSequenceType;
  Converted: TLandrixXmlXPathSequence;
  I: Integer;
begin
  if SequenceMatches(S, T) then
  begin
    Result := S;
    Exit;
  end;
  if T.Kind = xtkEmpty then
    Fail('XPTY0004', 'cast: an empty sequence was expected, got items: ' + IntToStr(S.Count));
  ItemType := T;
  ItemType.Occurrence := xocOne;
  Converted := LandrixXmlXPathEmpty;
  for I := 0 to S.Count - 1 do
    if SequenceMatches(SingleSeq(S.Items[I]), ItemType) then
      LandrixXmlXPathAppend(Converted, S.Items[I])
    else
      LandrixXmlXPathAppend(Converted, CastItem40(S.Items[I], ItemType));
  CheckItemCount(Converted.Count, T, 'cast');
  Result := Converted;
end;

{ What XPath 4.0 has of its own for the node xakCast or xakCastable at
  Index with the operand S: the types that are not one atomic type, and
  "castable" of a value that cannot be atomized, which is false. False if
  the rules of XPath 3.1 apply; S may be atomized then. }
function TLandrixXmlXPathEvaluator.CastValue40(Index: Integer; var S, Output: TLandrixXmlXPathSequence): Boolean;
var
  T: TLandrixXmlXPathSequenceType;
  Value: TLandrixXmlXPathSequence;
  OnlyTest: Boolean;
  I: Integer;
begin
  OnlyTest := FNodes[Index].Kind = xakCastable;
  Result := FNodes[Index].AtomicType = xikNone;
  if not Result then
  begin
    { nodes and atomic values can always be atomized }
    I := 0;
    while (I < S.Count) and not (S.Items[I].Kind in LandrixXmlXPathFunctionItemKinds) do
      Inc(I);
    if not OnlyTest or (I = S.Count) then
      Exit;
  end;
  T := FNodes[Index].SequenceType;
  try
    if not (T.Kind in [xtkArray, xtkMap, xtkRecord]) then
      S := Atomize(S);
    if not Result then
      Exit;
    Value := LandrixXmlXPathEmpty;
    if S.Count > 1 then
      Fail('XPTY0004', 'a sequence of several items cannot be cast')
    else if (S.Count = 0) and not FNodes[Index].AllowEmpty then
      Fail('XPTY0004', 'an empty sequence cannot be cast to ' + LandrixXmlXPathSequenceTypeName(T))
    else if (S.Count = 1) and (T.Kind in [xtkArray, xtkMap, xtkRecord]) then
      Value := CastToSequence40(S, T)
    else if S.Count = 1 then
      Value := SingleSeq(CastToChoice(S.Items[0], T, FNodes[FNodes[Index].Children[0]].Kind = xakString));
    if OnlyTest then
      Value := BooleanSeq(True);
    Output := Value;
  except
    on E: ELandrixXmlXPathError do
    begin
      if not OnlyTest or IsLimitStop(E) or (E.XPathCode = 'FOER0000') then
        raise;
      Output := BooleanSeq(False);
      Result := True;
    end;
  end;
end;
