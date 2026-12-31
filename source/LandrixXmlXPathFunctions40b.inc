{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the second group of the built-in functions
  that XPath 4.0 adds (profile xppXPath40 only; F&O 4.0, draft of 16
  December 2026), called by CallFunction40. An argument of a labeled record
  type is a record when it gets here; MakeRecord40 makes those given. }

{ --- records and options ------------------------------------------------------ }

{ The values in the map of options Item of the entries with the keys Names,
  the empty sequence for one that is not there; an entry whose name has a
  "!" before it here must not be empty. Another key is an error, but an
  xs:QName in a namespace is ignored. Name: for messages }
procedure TLandrixXmlXPathEvaluator.ReadRecord40(const Item: TLandrixXmlXPathItem; const Names: array of string;
  const Name: string; out Fields: TLandrixXmlXPathSequences);
var
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  I, K: Integer;
begin
  Fields := nil;
  SetLength(Fields, Integer(High(Names)) + 1);
  for K := 0 to Integer(High(Fields)) do
    Fields[K] := LandrixXmlXPathEmpty;
  CheckContainer(Item);
  ItemMap(Item).GetEntries(Keys, Values);
  for I := 0 to Integer(High(Keys)) do
  begin
    K := -1;
    if IsStringLike(Keys[I].Kind) then
    begin
      K := Integer(High(Names));
      while (K >= 0) and (LandrixXmlStringToUtf8(Names[K]) <> Keys[I].Text) and
        (LandrixXmlStringToUtf8(Names[K]) <> '!' + Keys[I].Text) do
        Dec(K);
    end;
    if K >= 0 then
    begin
      Fields[K] := OwnSequence(Values[I]);
      if (Fields[K].Count = 0) and (Names[K][1] = '!') then
        Fail('XPTY0004', Name + ': the option ' + LandrixXmlUtf8ToString(Keys[I].Text) + ' has no value');
    end
    else if ((Keys[I].Kind <> xikQName) or (ItemQName(Keys[I]).NamespaceUri = '')) then
      Fail('XPTY0004', Name + ': the map has an entry "' + LandrixXmlEscapeForMessage(StringOf(Keys[I]), 60) +
        '", which has no meaning here');
  end;
end;

{ The values of the fields of the record Item, an argument converted to its
  type, in the order of that }
procedure TLandrixXmlXPathEvaluator.RecordValues40(const Item: TLandrixXmlXPathItem;
  out Fields: TLandrixXmlXPathSequences);
var
  Keys: TLandrixXmlXPathItems;
begin
  CheckContainer(Item);
  ItemMap(Item).GetEntries(Keys, Fields);
end;

{ The value of an option of an enumeration type: Allowed[0] is the default }
function TLandrixXmlXPathEvaluator.OptionText40(const Field: TLandrixXmlXPathSequence;
  const Allowed: array of string; const Option, Name: string): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := LandrixXmlStringToUtf8(Allowed[0]);
  if Field.Count = 0 then
    Exit;
  Result := ConvertTo(Field, OptionStringType, Name, False).Items[0].Text;
  for I := 0 to Integer(High(Allowed)) do
    if LandrixXmlStringToUtf8(Allowed[I]) = Result then
      Exit;
  Fail('XPTY0004', Name + ': ' + Option + ' cannot be "' + LandrixXmlEscapeForMessage(Result, 60) + '"');
end;

{ --- fn:generate ----------------------------------------------------------------- }

{ The items of the call of fn:generate at node Index: the first one is
  $init, each next one the result of $step, until that is empty. The
  sequence is made at once: up to Limit items, and with a Predicate
  (fn:take-while) up to the first item it does not take; one of more than
  MaxGenerated items is an error }
procedure TLandrixXmlXPathEvaluator.GenerateItems(Index, Limit: Integer; const Predicate: TLandrixXmlXPathSequence;
  Context: Integer; Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence;
  var Output: TLandrixXmlXPathSequence);
const
  MaxGenerated = 1000000;
var
  Items, Step, Next: TLandrixXmlXPathSequence;
begin
  Next := LandrixXmlXPathEmpty;
  Step := LandrixXmlXPathEmpty;
  CallSigArg(Index, 0, Context, Position, Size, ContextItem, Next);
  CallSigArg(Index, 1, Context, Position, Size, ContextItem, Step);
  Items := LandrixXmlXPathEmpty;
  while Next.Count > 0 do
  begin
    if (Predicate.Count > 0) and not ItemSatisfies40(Predicate, Next.Items[0], Items.Count, xfnTakeWhile) then
      Break;
    if Items.Count = MaxGenerated then
      Fail('FOAR0002', 'generate(): a sequence of more than ' + IntToStr(MaxGenerated) + ' items is not supported');
    LandrixXmlXPathAppend(Items, Next.Items[0]);
    if Items.Count >= Limit then
    begin
      FDemandCut := True;
      Break;
    end;
    Next := CallFunctionItem(Step.Items[0], [Next, SingleSeq(IntegerItemOf(Items.Count))]);
  end;
  Output := Items;
end;

{ fn:generate: up to the item EvalGenerated asked for, else to its end }
procedure TLandrixXmlXPathEvaluator.CallGenerate(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Limit: Integer;
begin
  Limit := MaxInt;
  if (FDemandNode = Index) and (FDemandCode = FExpr) then
    Limit := FDemandLimit;
  { not for another call inside }
  FDemandNode := -1;
  GenerateItems(Index, Limit, LandrixXmlXPathEmpty, Context, Position, Size, ContextItem, Output);
end;

{ The value of node Index, the call Generate in it stopped after Limit
  items; FDemandCut tells afterwards whether it was }
procedure TLandrixXmlXPathEvaluator.EvalGenerated(Generate, Limit, Index: Integer; Context: Integer;
  Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
begin
  FDemandCut := False;
  FDemandCode := FExpr;
  FDemandNode := Generate;
  FDemandLimit := Limit;
  try
    Output := Eval(Index, Context, Position, Size, ContextItem);
  finally
    FDemandNode := -1;
  end;
end;

{ The value of node Index, or its first items, at least Enough: with more
  and more items of the call Generate in it, first Limit (a lookup in
  between may give none for an item) }
procedure TLandrixXmlXPathEvaluator.EvalStart(Generate, Limit, Enough, Index: Integer; Context: Integer;
  Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Cut, Done: Boolean;
begin
  Cut := FDemandCut;
  repeat
    EvalGenerated(Generate, Limit, Index, Context, Position, Size, ContextItem, Output);
    Done := not FDemandCut or (Output.Count >= Enough);
    if Limit > MaxInt div 2 then
      Limit := MaxInt
    else
      Limit := 2 * Limit;
  until Done;
  { one inside another: that of the outer one }
  FDemandCut := Cut;
end;

{ An xakDemand: its value has at most as many items as its Arity }
procedure TLandrixXmlXPathEvaluator.EvalDemand(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
begin
  EvalStart(FNodes[Index].Slot, FNodes[Index].Op, FNodes[Index].Arity, FNodes[Index].Children[0], Context, Position,
    Size, ContextItem, Output);
end;

{ fn:take-while of what fn:generate gives. With a lookup in between: with
  more and more items until one is not taken }
procedure TLandrixXmlXPathEvaluator.TakeGenerated(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Limit, Taken: Integer;
  Cut, Done: Boolean;
  Items, Predicate: TLandrixXmlXPathSequence;
begin
  Predicate := LandrixXmlXPathEmpty;
  CallSigArg(Index, 1, Context, Position, Size, ContextItem, Predicate);
  if FNodes[Index].Children[0] = FNodes[Index].Slot then
  begin
    GenerateItems(FNodes[Index].Slot, MaxInt, Predicate, Context, Position, Size, ContextItem, Output);
    Exit;
  end;
  Cut := FDemandCut;
  Items := LandrixXmlXPathEmpty;
  Limit := 1;
  Taken := 0;
  repeat
    EvalGenerated(FNodes[Index].Slot, Limit, FNodes[Index].Children[0], Context, Position, Size, ContextItem, Items);
    Done := not FDemandCut;
    { the first ones are those of the round before }
    while (Taken < Items.Count) and ItemSatisfies40(Predicate, Items.Items[Taken], Taken, xfnTakeWhile) do
      Inc(Taken);
    Done := Done or (Taken < Items.Count);
    if Limit > MaxInt div 2 then
      Limit := MaxInt
    else
      Limit := 2 * Limit;
  until Done;
  FDemandCut := Cut;
  Output := LandrixXmlXPathEmpty;
  Output.Items := Copy(Items.Items, 0, Taken);
  Output.Count := Taken;
end;

{ --- sorting ------------------------------------------------------------------------ }

type
  { The order of values by several keys (fn:sort-by) or by the results of
    functions (fn:sort-with) }
  TSorter40 = class
  private
    FEvaluator: TLandrixXmlXPathEvaluator;
    { for each sort key definition the keys of the values; Down: descending }
    FKeys: array of TLandrixXmlXPathSequences;
    FDown: array of Boolean;
    FValues: TLandrixXmlXPathSequences;
    FComparators: TLandrixXmlXPathSequence;
    function Compare(L, R: Integer): Integer;
    function Order: TLandrixXmlXPathIntArray;
  end;

{ the order of the values L and R: negative, zero or positive }
function TSorter40.Compare(L, R: Integer): Integer;
var
  K: Integer;
begin
  Result := 0;
  K := 0;
  while (Result = 0) and (K < Length(FKeys)) do
  begin
    Result := FEvaluator.CompareSortKeys(FKeys[K][L], FKeys[K][R]);
    if FDown[K] then
      Result := -Result;
    Inc(K);
  end;
  K := 0;
  while (Result = 0) and (K < FComparators.Count) do
  begin
    Result := LandrixXmlDecimalSign(ItemDecimal(FEvaluator.CallFunctionItem(FComparators.Items[K],
      [FValues[L], FValues[R]]).Items[0]));
    Inc(K);
  end;
end;

{ The stable order of FValues: a merge sort from the bottom up, without
  recursion. It ends after about N log N comparisons whatever they give:
  the functions of fn:sort-with may contradict each other }
function TSorter40.Order: TLandrixXmlXPathIntArray;
var
  Work, Swap: TLandrixXmlXPathIntArray;
  I, Count, Width, Lo, Mid, Hi, L, R, K: Integer;
begin
  Count := Integer(Length(FValues));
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
      { the runs Lo .. Mid - 1 and Mid .. Hi - 1, without a sum beyond
        MaxInt }
      Mid := Count;
      if Width < Count - Lo then
        Mid := Lo + Width;
      Hi := Count;
      if Width < Count - Mid then
        Hi := Mid + Width;
      L := Lo;
      R := Mid;
      for K := Lo to Hi - 1 do
        { the left one unless the right one is less: stable }
        if (R = Hi) or (L < Mid) and (Compare(Result[R], Result[L]) >= 0) then
        begin
          Work[K] := Result[L];
          Inc(L);
        end
        else
        begin
          Work[K] := Result[R];
          Inc(R);
        end;
      Lo := Hi;
    end;
    Swap := Result;
    Result := Work;
    Work := Swap;
    if Width > Count div 2 then
      Width := Count
    else
      Width := 2 * Width;
  end;
end;

{ fn:sort-by, fn:sort-with, array:sort-by and array:sort-with }
function TLandrixXmlXPathEvaluator.CallSort40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  Name: string;
  OfArray: Boolean;
  Coll: TLandrixXmlXPathCollation;
  A: TArrayValue;
  M: TArrayMembers;
  Bindings: TMemberBindings;
  Builder: TArrayBuilder;
  Sorter: TSorter40;
  Fields: TLandrixXmlXPathSequences;
  Key: TLandrixXmlXPathSequence;
  Order: TLandrixXmlXPathIntArray;
  I, K, Count: Integer;
begin
  Name := LandrixXmlXPathFunctionName(Id) + '()';
  OfArray := (Id = xfnArraySortBy) or (Id = xfnArraySortWith);
  A := nil;
  Count := Args[0].Count;
  if OfArray then
  begin
    CheckContainer(Args[0].Items[0]);
    A := ItemArray(Args[0].Items[0]);
    Count := A.Count;
    ArrayMembersAndBindings(A, M, Bindings);
  end;
  Builder := nil;
  Sorter := TSorter40.Create;
  try
    Sorter.FEvaluator := Self;
    SetLength(Sorter.FValues, Count);
    for I := 0 to Count - 1 do
      if OfArray then
        Sorter.FValues[I] := OwnSequence(M[I])
      else
        Sorter.FValues[I] := SingleSeq(Args[0].Items[I]);
    if (Id = xfnSortWith) or (Id = xfnArraySortWith) then
      Sorter.FComparators := Args[1]
    else
    begin
      Sorter.FComparators := LandrixXmlXPathEmpty;
      { no sort key definition: one with the defaults }
      K := Args[1].Count;
      if K = 0 then
        K := 1;
      SetLength(Sorter.FKeys, K);
      SetLength(Sorter.FDown, K);
      for K := 0 to Integer(High(Sorter.FKeys)) do
      begin
        { a sort-key-record or array-sort-key-record: key, collation, order }
        Fields := nil;
        SetLength(Fields, 3);
        if Args[1].Count > 0 then
          RecordValues40(Args[1].Items[K], Fields);
        Key := Fields[0];
        Coll := SortCollation(Fields[1], Name);
        Sorter.FDown[K] := (Fields[2].Count > 0) and (Fields[2].Items[0].Text = 'descending');
        SetLength(Sorter.FKeys[K], Count);
        for I := 0 to Count - 1 do
          Sorter.FKeys[K][I] := SortKey(Sorter.FValues[I], Key, Coll);
      end;
    end;
    Order := Sorter.Order;
    if OfArray then
    begin
      Builder := TArrayBuilder.Create(Self);
      for I := 0 to Count - 1 do
        Builder.AddMember(M[Order[I]], BindingAt(Bindings, Order[I]), A.Owner, A.ContextOwner);
      Result := SingleSeq(Builder.Freeze);
    end
    else
    begin
      Result := LandrixXmlXPathEmpty;
      SetLength(Result.Items, Count);
      Result.Count := Count;
      for I := 0 to Count - 1 do
        Result.Items[I] := Args[0].Items[Order[I]];
    end;
  finally
    Builder.Free;
    Sorter.Free;
  end;
end;

{ --- strings -------------------------------------------------------------------------- }

{$I LandrixXmlHtmlEntityData.inc}

{ The name at Entry, up to "=", compared with Name: negative, zero or
  positive }
function CompareEntityName(Entry: PAnsiChar; const Name: TLandrixXmlUtf8): Integer;
var
  I: Integer;
begin
  I := 1;
  while (Entry^ <> '=') and (I <= Length(Name)) and (Entry^ = Name[I]) do
  begin
    Inc(Entry);
    Inc(I);
  end;
  if Entry^ = '=' then
    Result := -Ord(I <= Length(Name))
  else if I > Length(Name) then
    Result := 1
  else
    Result := Ord(Entry^) - Ord(Name[I]);
end;

{ The characters that the character reference Name of HTML stands for; False
  if there is none of this name }
function HtmlEntity(const Name: TLandrixXmlUtf8; out CodePoints: TLandrixXmlCodePoints): Boolean;
var
  Lo, Hi, Mid, V: Integer;
  P: PAnsiChar;
begin
  Result := False;
  CodePoints := nil;
  { the last string that starts with a name not after Name }
  Lo := 0;
  Hi := HtmlEntityChunkCount - 1;
  while Lo < Hi do
  begin
    Mid := Lo + (Hi - Lo + 1) div 2;
    if CompareEntityName(HtmlEntityChunks[Mid], Name) <= 0 then
      Lo := Mid
    else
      Hi := Mid - 1;
  end;
  P := HtmlEntityChunks[Lo];
  while P^ <> #0 do
  begin
    Result := CompareEntityName(P, Name) = 0;
    if Result then
      Break;
    while P^ <> ';' do
      Inc(P);
    Inc(P);
  end;
  if not Result then
    Exit;
  Inc(P, Length(Name));
  repeat
    { "=" or "," }
    Inc(P);
    V := 0;
    while P^ in ['0'..'9', 'A'..'F'] do
    begin
      if P^ <= '9' then
        V := 16 * V + Ord(P^) - Ord('0')
      else
        V := 16 * V + Ord(P^) - Ord('A') + 10;
      Inc(P);
    end;
    SetLength(CodePoints, Length(CodePoints) + 1);
    CodePoints[High(CodePoints)] := V;
  until P^ = ';';
end;

{ fn:char: the character with the code point Value, or the characters of
  its name in HTML or of one of the escapes \n, \r and \t (the characters
  of \b and \f are none of XML 1.0, as all strings here have) }
function CharOf(const Value: TLandrixXmlXPathItem): TLandrixXmlUtf8;
var
  CodePoints: TLandrixXmlCodePoints;
  V: Int64;
  Name: TLandrixXmlUtf8;
begin
  CodePoints := nil;
  if IsStringLike(Value.Kind) then
  begin
    Name := Value.Text;
    V := 0;
    if (Length(Name) = 2) and (Ord(Name[1]) = 92) then
      case Name[2] of
        'n': V := 10;
        'r': V := 13;
        't': V := 9;
        'b': V := 8;
        'f': V := 12;
      end
    else if HtmlEntity(Name, CodePoints) then
    begin
      Result := LandrixXmlCodePointsToUtf8(CodePoints, 0, Integer(Length(CodePoints)));
      Exit;
    end;
    if V = 0 then
      Fail('FOCH0001', 'char(): there is no character of the name "' + LandrixXmlEscapeForMessage(Name, 60) + '"');
  end
  else
  begin
    Name := AtomicString(Value);
    if not LandrixXmlDecimalTryToInt64(ItemDecimal(Value), V) then
      V := 0;
  end;
  if (V < 1) or (V > $10FFFF) or not LandrixXmlIsXmlChar(Cardinal(V)) then
    Fail('FOCH0001', 'char(): ' + LandrixXmlEscapeForMessage(Name, 60) + ' is not an XML character');
  SetLength(CodePoints, 1);
  CodePoints[0] := Integer(V);
  Result := LandrixXmlCodePointsToUtf8(CodePoints, 0, 1);
end;

{ Count characters of Padding, repeated and cut at the end }
function PaddingRun(const Padding: TLandrixXmlUtf8; Count: Integer): TLandrixXmlUtf8;
var
  CodePoints, Run: TLandrixXmlCodePoints;
  I: Integer;
begin
  CodePoints := LandrixXmlUtf8ToCodePoints(Padding);
  Run := nil;
  SetLength(Run, Count);
  for I := 0 to Count - 1 do
    Run[I] := CodePoints[I mod Length(CodePoints)];
  Result := LandrixXmlCodePointsToUtf8(Run, 0, Count);
end;

{ fn:pad-string: Value with Padding at Side up to Length characters }
function PaddedString(const Value: TLandrixXmlUtf8; const Length: TLandrixXmlDecimal;
  const Padding, Side: TLandrixXmlUtf8): TLandrixXmlUtf8;
const
  MaxLength = 10000000;
var
  N: Int64;
  Count, Before: Integer;
begin
  Result := Value;
  Count := CodePointLength(Value);
  if LandrixXmlDecimalCompare(Length, LandrixXmlDecimalFromInt64(Count)) <= 0 then
    Exit;
  if not LandrixXmlDecimalTryToInt64(Length, N) or (N > MaxLength) then
    Fail('FOAR0002', 'pad-string(): a string of more than ' + IntToStr(MaxLength) + ' characters is not supported');
  Count := Integer(N) - Count;
  Before := 0;
  if Side = 'start' then
    Before := Count
  else if Side = 'both' then
    Before := Count div 2;
  Result := PaddingRun(Padding, Before) + Value + PaddingRun(Padding, Count - Before);
end;

{ fn:collation: the URI of a collation of the Unicode Collation Algorithm
  with the parameters in the map Options (whether the library has such a
  collation is another question: it has none) }
function TLandrixXmlXPathEvaluator.CollationUri40(const Options: TLandrixXmlXPathItem): TLandrixXmlUtf8;
var
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  V: TLandrixXmlXPathSequence;
  Text: TLandrixXmlUtf8;
  I: Integer;
begin
  Result := 'http://www.w3.org/2013/collation/UCA';
  CheckContainer(Options);
  ItemMap(Options).GetEntries(Keys, Values);
  Text := '?';
  for I := 0 to Integer(High(Keys)) do
  begin
    if not IsStringLike(Keys[I].Kind) then
      Fail('XPTY0004', 'collation(): the key of an option is ' + KindName(Keys[I].Kind) + ', not a string');
    V := Atomize(OwnSequence(Values[I]));
    { an untyped value for an option of the type xs:boolean; a string goes
      into the URI as it is, which the test suite expects }
    if (V.Count = 1) and (V.Items[0].Kind = xikUntypedAtomic) and ((Keys[I].Text = 'fallback') or
      (Keys[I].Text = 'backwards') or (Keys[I].Text = 'normalization') or (Keys[I].Text = 'caseLevel') or
      (Keys[I].Text = 'numeric')) then
      V := ConvertTo(V, ParsedType('xs:boolean'), 'collation()', False);
    if V.Count = 0 then
      Continue;
    if V.Count > 1 then
      Fail('XPTY0004', 'collation(): the option "' + LandrixXmlEscapeForMessage(Keys[I].Text, 60) +
        '" has more than one value');
    Result := Result + Text + Keys[I].Text + '=';
    if V.Items[0].Kind <> xikBoolean then
      Result := Result + AtomicString(V.Items[0])
    else if ItemBoolean(V.Items[0]) then
      Result := Result + 'yes'
    else
      Result := Result + 'no';
    Text := ';';
  end;
end;

{ The key of group G of Re in a map of groups: its name, or its number }
function GroupKey40(Re: TLandrixXmlRegex; G: Integer): TLandrixXmlXPathItem;
var
  Name: string;
begin
  Name := TRegexGroups(Re).GroupName(G);
  if Name = '' then
    Result := IntegerItemOf(G)
  else
    Result := StringItem(xikString, LandrixXmlStringToUtf8(Name));
end;

{ the names of the groups of Re from group 0 on, '' for one without a
  name; nil if none has one }
function LandrixXmlXPathGroupNames(Re: TLandrixXmlRegex): TLandrixXmlUtf8Array;
var
  G: Integer;
  Any: Boolean;
begin
  Result := nil;
  Any := False;
  SetLength(Result, Re.GroupCount + 1);
  Result[0] := '';
  for G := 1 to Re.GroupCount do
  begin
    Result[G] := LandrixXmlStringToUtf8(TRegexGroups(Re).GroupName(G));
    if Result[G] <> '' then
      Any := True;
  end;
  if not Any then
    Result := nil;
end;

function TLandrixXmlXPathEvaluator.CapturedGroup40(const Value: TLandrixXmlUtf8; Position, Number: Integer;
  const Name: TLandrixXmlUtf8): TLandrixXmlXPathItem;
var
  Names: TLandrixXmlXPathSequence;
begin
  Names := LandrixXmlXPathEmpty;
  if Name <> '' then
    Names := LandrixXmlXPathStringItem(Name);
  Result := MakeRecord40(RecordNumber('captured-group-record'), [LandrixXmlXPathStringItem(Value),
    SingleSeq(IntegerItemOf(Position)), SingleSeq(IntegerItemOf(Number)), Names]);
end;

function TLandrixXmlXPathEvaluator.ErrorDetails40(const Values: array of TLandrixXmlXPathSequence):
  TLandrixXmlXPathItem;
begin
  Result := MakeRecord40(RecordNumber('error-details-record'), Values);
end;

procedure TLandrixXmlXPathEvaluator.RegexRecord40(const S: TLandrixXmlXPathSequence;
  out Pattern, Flags: TLandrixXmlUtf8);
var
  Fields: TLandrixXmlXPathSequences;
begin
  if (S.Count <> 1) or (S.Items[0].Kind <> xikMap) then
    Fail('XPTY0004', 'compiled-regex must give one fn:compiled-regex-record');
  Fields := nil;
  SetLength(Fields, 7);
  ReadRecord40(S.Items[0], ['pattern', 'flags', 'matches', 'tokenize', 'replace', 'analyze-string',
    'matching-segments'], 'compiled-regex', Fields);
  Pattern := StringOf(ConvertTo(Fields[0], OptionStringType, 'compiled-regex', False).Items[0]);
  Flags := StringOf(ConvertTo(Fields[1], OptionStringType, 'compiled-regex', False).Items[0]);
end;

{ fn:matching-segments: for each match of Re in S a record with its text and
  place and the groups that took part }
function TLandrixXmlXPathEvaluator.MatchingSegments40(const S: TLandrixXmlUtf8; Re: TLandrixXmlRegex):
  TLandrixXmlXPathSequence;
var
  Text, Found: TLandrixXmlCodePoints;
  M, G, SegmentType, GroupType: Integer;
  Key: TLandrixXmlXPathItem;
  Name: TLandrixXmlXPathSequence;
  Groups: TMapBuilder;

  function Part(At: Integer): TLandrixXmlXPathSequence;
  begin
    Result := LandrixXmlXPathStringItem(LandrixXmlCodePointsToUtf8(Text, Found[At], Found[At + 1]));
  end;

  function Place(At: Integer): TLandrixXmlXPathSequence;
  begin
    Result := SingleSeq(IntegerItemOf(Int64(Found[At]) + 1));
  end;

begin
  Result := LandrixXmlXPathEmpty;
  { an empty string is searched too }
  Found := Re.Analyze(S, Text);
  SegmentType := RecordNumber('matching-segment-record');
  GroupType := RecordNumber('captured-group-record');
  Groups := TMapBuilder.Create(Self);
  try
    M := 0;
    while M < Length(Found) do
    begin
      for G := 1 to Re.GroupCount do
        if Found[M + 2 * G] >= 0 then
        begin
          Key := GroupKey40(Re, G);
          Name := LandrixXmlXPathEmpty;
          if Key.Kind = xikString then
            Name := SingleSeq(Key);
          { value, position, nr, name }
          Groups.Add(Key, SingleSeq(MakeRecord40(GroupType,
            [Part(M + 2 * G), Place(M + 2 * G), SingleSeq(IntegerItemOf(G)), Name])), False);
        end;
      { substring, position, groups }
      LandrixXmlXPathAppend(Result, MakeRecord40(SegmentType, [Part(M), Place(M), SingleSeq(Groups.Freeze)]));
      Inc(M, 2 * (Re.GroupCount + 1));
    end;
  finally
    Groups.Free;
  end;
end;

{ char, trim-space, pad-string, collation, collation-available and
  matching-segments }
function TLandrixXmlXPathEvaluator.CallStringFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  Name: string;
  S, Side, Flags: TLandrixXmlUtf8;
  Fields: TLandrixXmlXPathSequences;
  First, Last: Integer;
  Coll: TLandrixXmlXPathCollation;
begin
  Name := LandrixXmlXPathFunctionName(Id) + '()';
  Result := LandrixXmlXPathEmpty;
  S := '';
  if (Args[0].Count > 0) and (Id <> xfnCollation) then
    S := StringOf(Args[0].Items[0]);
  case Id of
    xfnChar:
      Result := LandrixXmlXPathStringItem(CharOf(Args[0].Items[0]));
    xfnTrimSpace:
      begin
        Fields := nil;
        SetLength(Fields, 1);
        if Args[1].Count > 0 then
          ReadRecord40(Args[1].Items[0], ['!side'], Name, Fields);
        Side := OptionText40(Fields[0], ['both', 'start', 'end'], 'side', Name);
        First := 1;
        Last := Integer(Length(S));
        if Side <> 'end' then
          while (First <= Last) and (S[First] in [' ', #9, #10, #13]) do
            Inc(First);
        if Side <> 'start' then
          while (First <= Last) and (S[Last] in [' ', #9, #10, #13]) do
            Dec(Last);
        Result := LandrixXmlXPathStringItem(Copy(S, First, Last - First + 1));
      end;
    xfnPadString:
      begin
        Fields := nil;
        SetLength(Fields, 2);
        if Args[2].Count > 0 then
          ReadRecord40(Args[2].Items[0], ['!padding', '!side'], Name, Fields);
        Side := OptionText40(Fields[1], ['end', 'start', 'both'], 'side', Name);
        Flags := ' ';
        if Fields[0].Count > 0 then
          Flags := ConvertTo(Fields[0], OptionStringType, Name, False).Items[0].Text;
        if Flags = '' then
          Fail('FORG0001', Name + ': padding must not be empty');
        Result := LandrixXmlXPathStringItem(PaddedString(S, ItemDecimal(Args[1].Items[0]), Flags, Side));
      end;
    xfnCollation:
      Result := LandrixXmlXPathStringItem(CollationUri40(Args[0].Items[0]));
    xfnCollationAvailable:
      Result := BooleanSeq(LandrixXmlXPathCollationKnown(S, FExpr.Profile, Coll) or
        LandrixXmlXPathCollationKnown(ResolveUriReference(S, FExpr.BaseUri), FExpr.Profile, Coll));
  else
    { matching-segments }
    Flags := '';
    if Args[2].Count > 0 then
      Flags := Args[2].Items[0].Text;
    Result := MatchingSegments40(S, Regex(Args[1].Items[0].Text, Flags));
  end;
end;

{ --- numbers, dates and durations -------------------------------------------------------- }

{ fn:parse-integer: S without white space and underscores as a number in
  the base Radix }
function ParsedInteger(const S: TLandrixXmlUtf8; const Radix: TLandrixXmlDecimal): TLandrixXmlXPathItem;
const
  { digits of one part: 36^10 fits Int64 }
  PartDigits = 10;
var
  Base, V: Int64;
  Digits: TLandrixXmlUtf8;
  Parts: array of TLandrixXmlDecimal;
  Weight: TLandrixXmlDecimal;
  I, D, N, Count, First: Integer;
  Negative: Boolean;
begin
  if not LandrixXmlDecimalTryToInt64(Radix, Base) or (Base < 2) or (Base > 36) then
    Fail('FORG0011', 'parse-integer(): the radix must be from 2 to 36');
  Digits := '';
  SetLength(Digits, Length(S));
  N := 0;
  for I := 1 to Length(S) do
    if not (S[I] in [' ', #9, #10, #13, '_']) then
    begin
      Inc(N);
      Digits[N] := S[I];
    end;
  SetLength(Digits, N);
  Negative := Copy(Digits, 1, 1) = '-';
  First := 1;
  if Negative or (Copy(Digits, 1, 1) = '+') then
    First := 2;
  if First > N then
    Fail('FORG0012', 'parse-integer(): there is no digit');
  { the value of each PartDigits digits, the last ones first }
  Parts := nil;
  SetLength(Parts, (N - First) div PartDigits + 1);
  Count := 0;
  V := 0;
  for I := First to N do
  begin
    case Digits[I] of
      '0'..'9': D := Ord(Digits[I]) - Ord('0');
      'a'..'z': D := Ord(Digits[I]) - Ord('a') + 10;
      'A'..'Z': D := Ord(Digits[I]) - Ord('A') + 10;
    else
      D := MaxInt;
    end;
    if D >= Base then
      Fail('FORG0012', 'parse-integer(): "' + LandrixXmlEscapeForMessage(S, 60) + '" is no integer in base ' +
        IntToStr(Integer(Base)));
    V := V * Base + D;
    if (N - I) mod PartDigits = 0 then
    begin
      Parts[Integer(High(Parts)) - Count] := LandrixXmlDecimalFromInt64(V);
      Inc(Count);
      V := 0;
    end;
  end;
  V := 1;
  for I := 1 to PartDigits do
    V := V * Base;
  Weight := LandrixXmlDecimalFromInt64(V);
  { always two neighbours together: few multiplications of long numbers }
  while Count > 1 do
  begin
    for I := 0 to (Count - 1) div 2 do
      if 2 * I + 1 < Count then
        Parts[I] := LandrixXmlDecimalAdd(LandrixXmlDecimalMultiply(Parts[2 * I + 1], Weight), Parts[2 * I])
      else
        Parts[I] := Parts[2 * I];
    Count := (Count + 1) div 2;
    if Count > 1 then
      Weight := LandrixXmlDecimalMultiply(Weight, Weight);
  end;
  if Negative then
    Parts[0] := LandrixXmlDecimalNegate(Parts[0]);
  Result := IntegerItem(Parts[0]);
end;

{ fn:build-dateTime: the value of the type that the fields of the record
  Item are those of }
function TLandrixXmlXPathEvaluator.BuildDateTime40(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
const
  Names: array[0..4] of string = ('year', 'month', 'day', 'hours', 'minutes');
  Lowest: array[0..4] of Integer = (-High(Integer), 1, 1, 0, 0);
  Highest: array[0..4] of Integer = (High(Integer), 12, 31, 23, 59);
  { the fields of each type: bit N stands for the field N }
  Kinds: array[0..7] of TLandrixXmlXPathItemKind = (xikDateTime, xikDate, xikGYear, xikGYearMonth, xikGMonth,
    xikGMonthDay, xikGDay, xikTime);
  Masks: array[0..7] of Integer = (63, 7, 1, 3, 2, 6, 4, 56);
var
  Fields: TLandrixXmlXPathSequences;
  Values: array[0..4] of Integer;
  D: TLandrixXmlXsdDateTime;
  V: Int64;
  Zone: TLandrixXmlDecimal;
  I, Mask, Kind: Integer;
begin
  { year, month, day, hours, minutes, seconds, timezone }
  RecordValues40(Item, Fields);
  Mask := 0;
  for I := 0 to 5 do
    if Fields[I].Count > 0 then
      Mask := Mask or (1 shl I);
  Kind := High(Masks);
  while (Kind >= 0) and (Masks[Kind] <> Mask) do
    Dec(Kind);
  if Kind < 0 then
    Fail('FODT0005', 'build-dateTime(): the fields are not those of a date or time type');
  for I := 0 to 4 do
  begin
    { a leap year }
    Values[I] := 2000 * Ord(I = 0) + Ord(I in [1, 2]);
    if Fields[I].Count = 0 then
      Continue;
    if not LandrixXmlDecimalTryToInt64(ItemDecimal(Fields[I].Items[0]), V) or (V < Lowest[I]) or
      (V > Highest[I]) then
    begin
      if I = 0 then
        Fail('FODT0001', 'build-dateTime(): the year is out of range');
      Fail('FORG0001', 'build-dateTime(): ' + Names[I] + ' is out of range');
    end;
    Values[I] := Integer(V);
  end;
  D.Year := Values[0];
  D.Month := Values[1];
  D.Day := Values[2];
  if (Fields[1].Count > 0) and (D.Day > DaysInMonth(D.Year, D.Month)) then
    Fail('FORG0001', 'build-dateTime(): the month has no day ' + IntToStr(D.Day));
  D.Hour := Values[3];
  D.Minute := Values[4];
  D.Second := LandrixXmlDecimalZero;
  if Fields[5].Count > 0 then
  begin
    D.Second := ItemDecimal(Fields[5].Items[0]);
    if (LandrixXmlDecimalSign(D.Second) < 0) or
      (LandrixXmlDecimalCompare(D.Second, LandrixXmlDecimalFromInt64(60)) >= 0) then
      Fail('FORG0001', 'build-dateTime(): seconds is out of range');
  end;
  D.HasTimeZone := Fields[6].Count > 0;
  D.TimeZone := 0;
  if D.HasTimeZone then
  begin
    Zone := ItemSeconds(Fields[6].Items[0]);
    if not LandrixXmlDecimalTryToInt64(Zone, V) or (V mod 60 <> 0) or (V < -840 * 60) or (V > 840 * 60) then
      Fail('FODT0003', 'build-dateTime(): the time zone must be a number of minutes from -PT14H to PT14H');
    D.TimeZone := Integer(V div 60);
  end;
  { read from its text, which sets the fields the type does not have }
  Result := ParseDateKind(DateText(D, Kinds[Kind]), Kinds[Kind], False);
  if (Kinds[Kind] = xikDateTime) and D.HasTimeZone then
    Result.Kind := xikDateTimeStamp;
end;

{ parse-integer, divide-decimals and the functions on dates, times and
  durations }
function TLandrixXmlXPathEvaluator.CallDateFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
const
  { the most digits of a quotient after the decimal point, or zeros before
    it: "adjusted to the nearest value supported" }
  MaxPrecision = 100000;
var
  D: TLandrixXmlXsdDateTime;
  Kind: TLandrixXmlXPathItemKind;
  A, B, Q: TLandrixXmlDecimal;
  V: Int64;
  Parts: array[0..6] of TLandrixXmlXPathSequence;
  I: Integer;

  function Number(Value: Integer; Present: Boolean): TLandrixXmlXPathSequence;
  begin
    Result := LandrixXmlXPathEmpty;
    if Present then
      Result := SingleSeq(IntegerItemOf(Value));
  end;

begin
  Result := LandrixXmlXPathEmpty;
  { fn:unix-dateTime of the empty sequence is that of 0 }
  if (Args[0].Count = 0) and (Id <> xfnUnixDateTime) then
    Exit;
  case Id of
    xfnParseInteger:
      begin
        A := LandrixXmlDecimalFromInt64(10);
        if Args[1].Count > 0 then
          A := ItemDecimal(Args[1].Items[0]);
        Result := SingleSeq(ParsedInteger(Args[0].Items[0].Text, A));
      end;
    xfnDivideDecimals:
      begin
        A := ItemDecimal(Args[0].Items[0]);
        B := ItemDecimal(Args[1].Items[0]);
        if LandrixXmlDecimalIsZero(B) then
          Fail('FOAR0001', 'divide-decimals(): division by zero');
        V := 0;
        if (Args[2].Count > 0) and not LandrixXmlDecimalTryToInt64(ItemDecimal(Args[2].Items[0]), V) then
          V := MaxInt * Int64(LandrixXmlDecimalSign(ItemDecimal(Args[2].Items[0])));
        if V > MaxPrecision then
          V := MaxPrecision
        else if V < -MaxPrecision then
          V := -MaxPrecision;
        Q := DivideRounded(A, B, Integer(V), xdrDown);
        { quotient, remainder }
        Result := SingleSeq(MakeRecord40(RecordNumber('division-record'), [SingleSeq(DecimalItem(Q)),
          SingleSeq(DecimalItem(LandrixXmlDecimalSubtract(A, LandrixXmlDecimalMultiply(Q, B))))]));
      end;
    xfnBuildDateTime:
      Result := SingleSeq(BuildDateTime40(Args[0].Items[0]));
    xfnPartsOfDateTime:
      begin
        Kind := BasicKind(Args[0].Items[0].Kind);
        D := ItemDateTime(Args[0].Items[0]);
        Parts[0] := Number(D.Year, Kind in [xikDateTime, xikDate, xikGYear, xikGYearMonth]);
        Parts[1] := Number(D.Month, Kind in [xikDateTime, xikDate, xikGYearMonth, xikGMonth, xikGMonthDay]);
        Parts[2] := Number(D.Day, Kind in [xikDateTime, xikDate, xikGMonthDay, xikGDay]);
        for I := 3 to 6 do
          Parts[I] := LandrixXmlXPathEmpty;
        if Kind in [xikDateTime, xikTime] then
        begin
          Parts[3] := Number(D.Hour, True);
          Parts[4] := Number(D.Minute, True);
          Parts[5] := SingleSeq(DecimalItem(D.Second));
        end;
        if D.HasTimeZone then
          Parts[6] := SingleSeq(DurationItem(xikDayTimeDuration, LandrixXmlDecimalZero,
            LandrixXmlDecimalFromInt64(Int64(D.TimeZone) * 60)));
        { year, month, day, hours, minutes, seconds, timezone }
        Result := SingleSeq(MakeRecord40(RecordNumber('dateTime-record'), Parts));
      end;
    xfnUnixDateTime:
      begin
        A := LandrixXmlDecimalZero;
        if Args[0].Count > 0 then
          A := ItemDecimal(Args[0].Items[0]);
        Result := SingleSeq(DateFromSeconds(LandrixXmlDecimalMultiplyPow10(A, -3), xikDateTime, True, 0, False));
        Result.Items[0].Kind := xikDateTimeStamp;
      end;
    xfnDaysInMonth:
      begin
        D := ItemDateTime(Args[0].Items[0]);
        Result := Number(DaysInMonth(D.Year, D.Month), True);
      end;
    xfnSeconds:
      { rounded to the nanoseconds a duration holds, not cut off (F&O 4.0, 8.1.2) }
      Result := SingleSeq(DurationItem(xikDayTimeDuration, LandrixXmlDecimalZero,
        LandrixXmlDecimalRound(ItemDecimal(Args[0].Items[0]), 9, xdrHalfEven)));
  else
    { duration-to-seconds }
    Result := SingleSeq(DecimalItem(ItemSeconds(Args[0].Items[0])));
  end;
end;

{ --- types and names ------------------------------------------------------------------------ }

{ fn:type-of: the item types in S, each one once }
function TLandrixXmlXPathEvaluator.TypeOf40(const S: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
const
  { by TLandrixXmlXPathNodeKind }
  NodeNames: array[TLandrixXmlXPathNodeKind] of string = ('document-node()', 'element()', 'attribute()', 'text()',
    'comment()', 'processing-instruction()');
var
  Names: array of TLandrixXmlUtf8;
  Name: TLandrixXmlUtf8;
  Kind: string;
  Labeled: TLandrixXmlXPathSequenceType;
  T: TLandrixXmlXPathTree;
  I, J, Base, Count: Integer;
begin
  Result := 'empty-sequence()';
  if S.Count = 0 then
    Exit;
  Names := nil;
  Count := 0;
  for I := 0 to S.Count - 1 do
  begin
    Kind := '';
    if S.Items[I].Kind = xikFunction then
      Kind := 'fn(*)'
    else if (S.Items[I].Kind = xikMap) and (LabelOf(S.Items[I]) <> 0) then
    begin
      Labeled := LabeledType(LabelOf(S.Items[I]));
      Name := 'Q{' + Labeled.NamespaceUri + '}' + Labeled.LocalName;
    end
    else if S.Items[I].Kind <> xikNode then
      { map(*) and array(*) too }
      Kind := KindName(S.Items[I].Kind)
    else if S.Items[I].Node >= LandrixXmlXPathNamespaceBase then
      Kind := 'namespace-node()'
    else
    begin
      T := TreeOf(S.Items[I].Node, Base);
      Kind := NodeNames[T.Kind[S.Items[I].Node - Base]];
    end;
    if Kind <> '' then
      Name := LandrixXmlStringToUtf8(Kind);
    J := 0;
    while (J < Count) and (Names[J] <> Name) do
      Inc(J);
    if J < Count then
      Continue;
    if Count > Integer(High(Names)) then
      SetLength(Names, Count * 2 + 4);
    Names[Count] := Name;
    Inc(Count);
  end;
  Result := Names[0];
  for I := 1 to Count - 1 do
    Result := Result + '|' + Names[I];
  if Count > 1 then
    Result := '(' + Result + ')';
  if S.Count > 1 then
    Result := Result + '+';
end;

{ the type that the atomic type T is derived from (XML Schema 1.1 part 2,
  section 3) }
function BaseAtomicType(T: TLandrixXmlXPathItemKind): TLandrixXmlXPathItemKind;
begin
  case T of
    xikInteger: Result := xikDecimal;
    xikNonPositiveInteger, xikLong, xikNonNegativeInteger: Result := xikInteger;
    xikNegativeInteger: Result := xikNonPositiveInteger;
    xikInt: Result := xikLong;
    xikShort: Result := xikInt;
    xikByte: Result := xikShort;
    xikUnsignedLong, xikPositiveInteger: Result := xikNonNegativeInteger;
    xikUnsignedInt: Result := xikUnsignedLong;
    xikUnsignedShort: Result := xikUnsignedInt;
    xikUnsignedByte: Result := xikUnsignedShort;
    xikNormalizedString: Result := xikString;
    xikToken: Result := xikNormalizedString;
    xikLanguage, xikNMTOKEN, xikName: Result := xikToken;
    xikNCName: Result := xikName;
    xikID, xikIDREF, xikENTITY: Result := xikNCName;
    xikYearMonthDuration, xikDayTimeDuration: Result := xikDuration;
    xikDateTimeStamp: Result := xikDateTime;
  else
    Result := xikAnyAtomic;
  end;
end;

{ The expression of the record that fn:schema-type gives for the type
  xs:LocalName; '' if the static context has no such type. These are the
  built-in types only: no schema can be imported }
function SchemaTypeText(const LocalName: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  T, Primitive: TLandrixXmlXPathItemKind;
  Base, Variety, Members, Matches: TLandrixXmlUtf8;

  function Name(const Local: TLandrixXmlUtf8): TLandrixXmlUtf8;
  begin
    Result := 'QName("' + LandrixXmlXPathSchemaNamespace + '", "xs:' + Local + '")';
  end;

  function Local(Kind: TLandrixXmlXPathItemKind): TLandrixXmlUtf8;
  begin
    { without "xs:" }
    Result := LandrixXmlStringToUtf8(Copy(LandrixXmlXPathAtomicTypeName(Kind), 4, MaxInt));
  end;

  { an entry whose value is a function that gives the types Content, as
    many as Occurrence says }
  function Types(const Key, Content, Occurrence: TLandrixXmlUtf8): TLandrixXmlUtf8;
  begin
    Result := ', "' + Key + '": function() as fn:schema-type-record' + Occurrence + ' { ' + Content + ' }';
  end;

  function OneType(const Local: TLandrixXmlUtf8): TLandrixXmlUtf8;
  begin
    Result := 'schema-type(' + Name(Local) + ')';
  end;

begin
  Result := '';
  Primitive := xikNone;
  Base := 'anySimpleType';
  Variety := '';
  Members := '';
  Matches := '$v instance of xs:' + LocalName;
  T := LandrixXmlXPathAtomicTypeByName(LocalName);
  if LocalName = 'anyType' then
  begin
    Base := '';
    Variety := 'mixed';
    Matches := '';
  end
  else if LocalName = 'untyped' then
  begin
    Base := 'anyType';
    Variety := 'mixed';
    Matches := '';
  end
  else if LocalName = 'anySimpleType' then
  begin
    Base := 'anyType';
    Matches := '';
  end
  else if LocalName = 'NOTATION' then
  begin
    { no value has it }
    Base := 'anyAtomicType';
    Variety := 'atomic';
    Matches := 'false()';
  end
  else
    case T of
      xikNone:
        Exit;
      xikNumeric:
        begin
          Variety := 'union';
          Members := OneType('double') + ', ' + OneType('float') + ', ' + OneType('decimal');
        end;
      xikError:
        begin
          Variety := 'union';
          Matches := 'false()';
        end;
      xikNMTOKENS, xikIDREFS, xikENTITIES:
        begin
          Variety := 'list';
          { NMTOKEN and so on }
          Members := OneType(Copy(LocalName, 1, Length(LocalName) - 1));
          if T = xikENTITIES then
            Members := OneType('ENTITY');
          Matches := '';
        end;
      xikAnyAtomic:
        Variety := 'atomic';
    else
      Variety := 'atomic';
      Base := Local(BaseAtomicType(T));
      Primitive := T;
      while BaseAtomicType(Primitive) <> xikAnyAtomic do
        Primitive := BaseAtomicType(Primitive);
    end;
  { the coercion of the result makes the record and adds the other fields }
  Result := 'function() as fn:schema-type-record { map { "name": ' + Name(LocalName) + ', "is-simple": ';
  if Variety = 'mixed' then
    Result := Result + 'false()'
  else
    Result := Result + 'true()';
  if Base = '' then
    Result := Result + Types('base-type', '()', '?')
  else
    Result := Result + Types('base-type', OneType(Base), '?');
  if Primitive <> xikNone then
    Result := Result + Types('primitive-type', OneType(Local(Primitive)), '')
  else if LocalName = 'NOTATION' then
    Result := Result + Types('primitive-type', OneType(LocalName), '');
  if Variety <> '' then
    Result := Result + ', "variety": "' + Variety + '"';
  if (Variety = 'union') or (Variety = 'list') then
    Result := Result + Types('members', Members, '*');
  if Matches <> '' then
    Result := Result + ', "matches": function($v as xs:anyAtomicType) as xs:boolean { ' + Matches + ' }';
  { none for the abstract types and those that need the namespaces }
  if not (T in [xikNone, xikAnyAtomic, xikQName]) then
    Result := Result + ', "constructor": xs:' + LocalName + '#1';
  Result := Result + ' } }';
end;

{ fn:schema-type for the type xs:LocalName, made once per evaluator; empty
  if there is none }
function TLandrixXmlXPathEvaluator.SchemaType40(const LocalName: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
var
  I: Integer;
  Text: TLandrixXmlUtf8;
begin
  { the records made, each after the xs:string item of its name }
  I := 0;
  while I < FSchemaTypes.Count do
  begin
    if FSchemaTypes.Items[I].Text = LocalName then
    begin
      Result := SingleSeq(FSchemaTypes.Items[I + 1]);
      Exit;
    end;
    Inc(I, 2);
  end;
  Result := LandrixXmlXPathEmpty;
  Text := SchemaTypeText(LocalName);
  if Text = '' then
    Exit;
  Result := CallFunctionItem(CompiledFunction40(Text, xclCodepoint), []);
  LandrixXmlXPathAppend(FSchemaTypes, StringItem(xikString, LocalName));
  LandrixXmlXPathAppend(FSchemaTypes, Result.Items[0]);
end;

{ fn:system-properties: about the library only, nothing of the machine or
  the user }
function TLandrixXmlXPathEvaluator.SystemProperties40: TLandrixXmlXPathItem;
const
  { the features the library does not have }
  Missing: array[0..10] of string = ('schema-aware', 'accepts-typed-data', 'supports-xinclude',
    'supports-dtd-validation', 'supports-dtd-attribute-typing', 'supports-invisible-xml', 'supports-dynamic-xquery',
    'supports-dynamic-xslt', 'supports-binary-library', 'supports-file-library', 'supports-arithmetic-mode-decimal');
var
  B: TMapBuilder;
  I: Integer;

  procedure Add(const Name: string; const Value: TLandrixXmlXPathItem);
  begin
    B.Add(QNameItem('', '', LandrixXmlStringToUtf8(Name)), SingleSeq(Value), False);
  end;

begin
  B := TMapBuilder.Create(Self);
  try
    Add('xpath-version', DecimalItem(LandrixXmlParseDecimal('4.0')));
    { as system-property('xsl:xsd-version'): the types here are those of
      XML Schema 1.1, with xs:dateTimeStamp and xs:error }
    Add('xsd-version', DecimalItem(LandrixXmlParseDecimal('1.1')));
    Add('product-name', StringItem(xikString, 'LandrixXML'));
    Add('product-version', StringItem(xikString, LandrixXmlVersion));
    for I := 0 to High(Missing) do
      Add(Missing[I], BooleanItem(False));
    for I := 0 to FHostProperties.Count div 2 - 1 do
      B.Add(FHostProperties.Items[2 * I], SingleSeq(FHostProperties.Items[2 * I + 1]), False);
    Result := B.Freeze;
  finally
    B.Free;
  end;
end;

{ fn:in-scope-namespaces: the namespace URIs of the element Node by their
  prefixes }
function TLandrixXmlXPathEvaluator.InScopeNamespaces40(Node: Integer): TLandrixXmlXPathItem;
var
  T: TLandrixXmlXPathTree;
  Prefixes, Uris: TLandrixXmlUtf8Array;
  B: TMapBuilder;
  I, Base: Integer;
begin
  T := TreeOf(Node, Base);
  SortedNamespaces(T, Node - Base, Prefixes, Uris);
  B := TMapBuilder.Create(Self);
  try
    for I := 0 to Integer(High(Prefixes)) do
      if Prefixes[I] = '' then
        B.Add(StringItem(xikString, ''), SingleSeq(StringItem(xikAnyUri, Uris[I])), False)
      else
        B.Add(StringItem(xikNCName, Prefixes[I]), SingleSeq(StringItem(xikAnyUri, Uris[I])), False);
    Result := B.Freeze;
  finally
    B.Free;
  end;
end;

{ fn:parse-QName: name, prefix:name, or a name after its namespace URI in
  braces after Q; prefixes are those of Expr, a name alone is in no
  namespace }
function ParsedQName(const S: TLandrixXmlUtf8; Expr: TLandrixXmlXPathCode): TLandrixXmlXPathItem;
var
  T, Uri, Prefix, Local: TLandrixXmlUtf8;
  I: Integer;
begin
  T := Trimmed(S);
  if Copy(T, 1, 2) = 'Q' + AnsiChar(123) then
  begin
    I := 3;
    while (I <= Length(T)) and not (Ord(T[I]) in [123, 125]) do
      Inc(I);
    { at the closing brace }
    if (I <= Length(T)) and (Ord(T[I]) = 125) then
    begin
      Uri := Copy(T, 3, I - 3);
      Result := MakeQName(Uri, Copy(T, I + 1, MaxInt), False);
      Exit;
    end;
  end
  else if SplitQName(T, Prefix, Local) then
  begin
    if Prefix = '' then
      Result := QNameItem('', '', Local)
    else
      Result := StringToQName(T, Expr);
    Exit;
  end;
  Fail('FOCA0002', 'parse-QName(): "' + LandrixXmlEscapeForMessage(S, 60) + '" is no name');
end;

{ type-of, the functions on types and names, message, in-scope-namespaces,
  location, system-properties and function-annotations }
function TLandrixXmlXPathEvaluator.CallTypeFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  T: TLandrixXmlXPathTree;
  Base: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  case Id of
    xfnTypeOf:
      Result := LandrixXmlXPathStringItem(TypeOf40(Args[0]));
    xfnSchemaType:
      if ItemQName(Args[0].Items[0]).NamespaceUri = LandrixXmlXPathSchemaNamespace then
        Result := SchemaType40(ItemQName(Args[0].Items[0]).LocalName);
    xfnAtomicTypeAnnotation:
      { without "xs:" }
      Result := SchemaType40(LandrixXmlStringToUtf8(Copy(KindName(Args[0].Items[0].Kind), 4, MaxInt)));
    xfnNodeTypeAnnotation:
      begin
        T := TreeOf(Args[0].Items[0].Node, Base);
        if T.Kind[Args[0].Items[0].Node - Base] = xnkElement then
          Result := SchemaType40('untyped')
        else
          Result := SchemaType40('untypedAtomic');
      end;
    xfnParseQName:
      if Args[0].Count > 0 then
        Result := SingleSeq(ParsedQName(Args[0].Items[0].Text, FExpr));
    xfnExpandedQName:
      if Args[0].Count > 0 then
        Result := LandrixXmlXPathStringItem('Q' + AnsiChar(123) + ItemQName(Args[0].Items[0]).NamespaceUri +
          AnsiChar(125) + ItemQName(Args[0].Items[0]).LocalName);
    xfnInScopeNamespaces:
      Result := SingleSeq(InScopeNamespaces40(Args[0].Items[0].Node));
    xfnSystemProperties:
      Result := SingleSeq(SystemProperties40);
  else
    { message: as fn:trace, the arguments are evaluated and nothing is
      written; location: no node keeps where it was read; function-
      annotations: no function has any }
  end;
end;
