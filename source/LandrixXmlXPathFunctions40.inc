{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the built-in functions that XPath 4.0 adds
  (profile xppXPath40 only; F&O 4.0, draft of 16 December 2026). The
  arguments come converted to their declared types; the empty sequence for
  a parameter with a default stands for that default. Callbacks are called
  in loops, so a long input needs no stack. }

{ the function item F called as a predicate: its xs:boolean, the empty
  sequence as false }
function TLandrixXmlXPathEvaluator.CallPredicate40(const F: TLandrixXmlXPathSequence;
  const CallArgs: array of TLandrixXmlXPathSequence; Id: TLandrixXmlXPathFunctionId): Boolean;
var
  R: TLandrixXmlXPathSequence;
begin
  R := CallFunctionItem(F.Items[0], CallArgs);
  Result := False;
  if R.Count = 0 then
    Exit;
  if (R.Count <> 1) or (R.Items[0].Kind <> xikBoolean) then
    Fail('XPTY0004', LandrixXmlXPathFunctionName(Id) + '(): the function must return at most one xs:boolean');
  Result := ItemBoolean(R.Items[0]);
end;

{ CallPredicate40 for the item Item at the position I (from 0) of a
  sequence; without a function (the default of fn:some and fn:every) its
  effective boolean value }
function TLandrixXmlXPathEvaluator.ItemSatisfies40(const F: TLandrixXmlXPathSequence;
  const Item: TLandrixXmlXPathItem; I: Integer; Id: TLandrixXmlXPathFunctionId): Boolean;
begin
  if F.Count = 0 then
    Result := EffectiveBoolean(SingleSeq(Item))
  else
    Result := CallPredicate40(F, [SingleSeq(Item), SingleSeq(IntegerItemOf(Int64(I) + 1))], Id);
end;

{ --- selecting items ------------------------------------------------------- }

{ the xs:integer in S, 0 for none; one outside Int64 as the largest
  one of its sign }
function SliceArgument(const S: TLandrixXmlXPathSequence): Int64;
const
  Far = Int64($7FFFFFFFFFFFFFFF);
begin
  Result := 0;
  if S.Count = 0 then
    Exit;
  if not LandrixXmlDecimalTryToInt64(ItemDecimal(S.Items[0]), Result) then
  begin
    Result := Far;
    if LandrixXmlDecimalSign(ItemDecimal(S.Items[0])) < 0 then
      Result := -Far;
  end;
end;

{ What fn:slice and array:slice take of Count items with the arguments
  Start, Stop and Step: Number of them, from the position First (from 0)
  on, each By after the last }
procedure SliceRange(Count: Integer; const Start, Stop, Step: TLandrixXmlXPathSequence;
  out First, By, Number: Integer);
var
  S, E, D, P: Int64;
  Turned: Boolean;

  { a start or end as given: zero for the first or last item, a negative
    one counted from the end }
  function Resolved(V, Zero: Int64): Int64;
  begin
    if V = 0 then
      Result := Zero
    else if V < 0 then
      Result := Count + V + 1
    else
      Result := V;
  end;

begin
  First := 0;
  By := 1;
  Number := 0;
  if Count = 0 then
    Exit;
  D := SliceArgument(Step);
  if D < -Int64($7FFFFFFFFFFFFFFF) then
    Inc(D);
  if D < 0 then
  begin
    S := Resolved(SliceArgument(Start), Count);
    E := Resolved(SliceArgument(Stop), 1);
  end
  else
  begin
    S := Resolved(SliceArgument(Start), 1);
    E := Resolved(SliceArgument(Stop), Count);
  end;
  if D = 0 then
    if E >= S then
      D := 1
    else
      D := -1;
  Turned := D < 0;
  if Turned then
  begin
    { a negative step: the slice from -S to -E with the step -D of the
      input turned round }
    S := Resolved(-S, 1);
    E := Resolved(-E, Count);
    D := -D;
  end;
  { the first position from 1 on that lies steps of D after S }
  P := S;
  if P < 1 then
  begin
    P := (S - 1) mod D;
    if P < 0 then
      Inc(P, D);
    Inc(P);
  end;
  if E > Count then
    E := Count;
  if P > E then
    Exit;
  Number := Integer((E - P) div D) + 1;
  { a step beyond the input only if there is no second item }
  if D <= Count then
    By := Integer(D);
  First := Integer(P) - 1;
  if Turned then
  begin
    First := Count - Integer(P);
    By := -By;
  end;
end;

{ fn:replicate: Input Times times }
function Replicated(const Input: TLandrixXmlXPathSequence; const Times: TLandrixXmlXPathItem):
  TLandrixXmlXPathSequence;
const
  { as the operator "to" }
  MaxItems = 10000000;
var
  N: Int64;
  I, J: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  if Input.Count = 0 then
    Exit;
  if not LandrixXmlDecimalTryToInt64(ItemDecimal(Times), N) or (N > MaxItems div Input.Count) then
    Fail('FOAR0002', 'replicate(): a sequence of more than ' + IntToStr(MaxItems) + ' items is not supported');
  SetLength(Result.Items, Integer(N) * Input.Count);
  for I := 0 to Integer(N) - 1 do
    for J := 0 to Input.Count - 1 do
      Result.Items[I * Input.Count + J] := Input.Items[J];
  Result.Count := Integer(N) * Input.Count;
end;

{ identity, void, foot, trunk, items-at, slice, replicate and
  insert-separator }
function CallSequenceFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  I, First, By, Number: Integer;
  V: Int64;
begin
  Result := LandrixXmlXPathEmpty;
  case Id of
    xfnIdentity:
      Result := Args[0];
    xfnVoid:
      { nothing };
    xfnFoot:
      if Args[0].Count > 0 then
        Result := SingleSeq(Args[0].Items[Args[0].Count - 1]);
    xfnTrunk:
      if Args[0].Count > 1 then
      begin
        Result.Items := Copy(Args[0].Items, 0, Args[0].Count - 1);
        Result.Count := Args[0].Count - 1;
      end;
    xfnItemsAt:
      for I := 0 to Args[1].Count - 1 do
        if LandrixXmlDecimalTryToInt64(ItemDecimal(Args[1].Items[I]), V) and (V >= 1) and (V <= Args[0].Count) then
          LandrixXmlXPathAppend(Result, Args[0].Items[Integer(V) - 1]);
    xfnSlice:
      begin
        SliceRange(Args[0].Count, Args[1], Args[2], Args[3], First, By, Number);
        for I := 0 to Number - 1 do
          LandrixXmlXPathAppend(Result, Args[0].Items[First + I * By]);
      end;
    xfnReplicate:
      Result := Replicated(Args[0], Args[1].Items[0]);
  else
    { insert-separator }
    for I := 0 to Args[0].Count - 1 do
    begin
      if I > 0 then
        AppendAll(Result, Args[1]);
      LandrixXmlXPathAppend(Result, Args[0].Items[I]);
    end;
  end;
end;

{ --- equality of atomic values ---------------------------------------------- }

{ Item so that KeyForm of two such values is the same exactly if
  fn:distinct-values takes them for equal: a date or time without a time
  zone in the implicit one, a string as Coll compares it }
function TLandrixXmlXPathEvaluator.DistinctForm40(const Item: TLandrixXmlXPathItem; Coll: TLandrixXmlXPathCollation):
  TLandrixXmlXPathItem;
var
  D: TLandrixXmlXsdDateTime;
begin
  Result := Item;
  if Result.Kind in [xikDate, xikDateTime, xikTime] + GregorianKinds then
  begin
    D := ItemDateTime(Result);
    if not D.HasTimeZone then
    begin
      D.HasTimeZone := True;
      D.TimeZone := FImplicitTimeZone;
      Result := DateItem(Result.Kind, D, DateText(D, Result.Kind));
    end;
  end
  else if (Coll <> xclCodepoint) and IsStringLike(Result.Kind) then
    Result.Text := LandrixXmlXPathFoldCase(Result.Text, Coll);
end;

{ fn:atomic-equal }
function AtomicEqual40(const A, B: TLandrixXmlXPathItem): Boolean;
var
  ClassA, ClassB: AnsiChar;
  FormA, FormB: TLandrixXmlUtf8;
begin
  KeyForm(A, True, ClassA, FormA);
  KeyForm(B, True, ClassB, FormB);
  Result := (ClassA = ClassB) and (FormA = FormB);
end;

{ all-equal, all-different and duplicate-values (for each value that
  occurs more than once its second occurrence) of the atomic values V }
function TLandrixXmlXPathEvaluator.CallDistinctFunction40(Id: TLandrixXmlXPathFunctionId;
  const V: TLandrixXmlXPathSequence; Coll: TLandrixXmlXPathCollation): TLandrixXmlXPathSequence;
var
  Seen, Twice: TMapBuilder;
  Form, First: TLandrixXmlXPathItem;
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  if Id = xfnAllEqual then
  begin
    Result := BooleanSeq(True);
    if V.Count > 1 then
      First := DistinctForm40(V.Items[0], Coll);
    for I := 1 to V.Count - 1 do
      if not AtomicEqual40(First, DistinctForm40(V.Items[I], Coll)) then
      begin
        Result := BooleanSeq(False);
        Exit;
      end;
    Exit;
  end;
  Twice := nil;
  Seen := TMapBuilder.Create(Self);
  try
    Twice := TMapBuilder.Create(Self);
    for I := 0 to V.Count - 1 do
    begin
      Form := DistinctForm40(V.Items[I], Coll);
      if not Seen.Add(Form, LandrixXmlXPathEmpty, False) then
      begin
        if Id = xfnAllDifferent then
        begin
          Result := BooleanSeq(False);
          Exit;
        end;
        if Twice.Add(Form, LandrixXmlXPathEmpty, False) then
          LandrixXmlXPathAppend(Result, V.Items[I]);
      end;
    end;
    if Id = xfnAllDifferent then
      Result := BooleanSeq(True);
  finally
    Twice.Free;
    Seen.Free;
  end;
end;

{ fn:deep-equal of A and B in the collation Coll: atomic values by DistinctForm40,
  others by fn:deep-equal#3, whose item DeepEqual is made on first use
  (its kind xikNone before) }
function TLandrixXmlXPathEvaluator.SequencesEqual40(const A, B: TLandrixXmlXPathSequence;
  Coll: TLandrixXmlXPathCollation;
  var DeepEqual: TLandrixXmlXPathItem): Boolean;
const
  Others = LandrixXmlXPathNonAtomicKinds;
var
  I: Integer;
  Atomic: Boolean;
  Node: TLandrixXmlXPathAstNode;
  Collation: TLandrixXmlUtf8;
begin
  Result := A.Count = B.Count;
  if not Result then
    Exit;
  Atomic := True;
  for I := 0 to A.Count - 1 do
    if (A.Items[I].Kind in Others) or (B.Items[I].Kind in Others) then
    begin
      Atomic := False;
      Break;
    end;
  if Atomic then
  begin
    I := 0;
    while Result and (I < A.Count) do
    begin
      Result := AtomicEqual40(DistinctForm40(A.Items[I], Coll), DistinctForm40(B.Items[I], Coll));
      Inc(I);
    end;
    Exit;
  end;
  if DeepEqual.Kind = xikNone then
  begin
    if not FExpr.LookupFunction(LandrixXmlXPathFunctionNamespace, 'deep-equal', 'fn', 3, Node) then
      Fail('XPST0017', 'unknown function deep-equal#3');
    DeepEqual := FunctionRefItem(Node, -1, 0, 0, LandrixXmlXPathEmpty);
  end;
  Collation := LandrixXmlStringToUtf8(LandrixXmlXPathCollationUris[Coll]);
  Result := ItemBoolean(CallFunctionItem(DeepEqual, [A, B, LandrixXmlXPathStringItem(Collation)]).Items[0]);
end;

{ --- strings ------------------------------------------------------------------ }

{ The places (bytes, from 1) where Pattern, not empty, occurs in Text,
  overlapping ones too, ascending; LastOnly: only the last of them. Linear
  in both lengths (Knuth, Morris and Pratt). }
procedure FindOccurrences(const Text, Pattern: TLandrixXmlUtf8; LastOnly: Boolean;
  out Places: TLandrixXmlXPathIntArray; out Count: Integer);
var
  Border: TLandrixXmlXPathIntArray;
  I, K, M: Integer;
begin
  Places := nil;
  Count := 0;
  M := Length(Pattern);
  if M > Length(Text) then
    Exit;
  { Border[I]: the length of the longest proper prefix of the first I
    bytes of Pattern that is a suffix of them too }
  Border := nil;
  SetLength(Border, M + 1);
  Border[0] := 0;
  Border[1] := 0;
  K := 0;
  for I := 2 to M do
  begin
    while (K > 0) and (Pattern[K + 1] <> Pattern[I]) do
      K := Border[K];
    if Pattern[K + 1] = Pattern[I] then
      Inc(K);
    Border[I] := K;
  end;
  K := 0;
  for I := 1 to Length(Text) do
  begin
    while (K > 0) and ((K = M) or (Pattern[K + 1] <> Text[I])) do
      K := Border[K];
    if Pattern[K + 1] = Text[I] then
      Inc(K);
    if K = M then
    begin
      if LastOnly then
        Count := 0;
      if Count = Length(Places) then
        SetLength(Places, 2 * Count + 4);
      Places[Count] := I - M + 1;
      Inc(Count);
    end;
  end;
end;

{ fn:substring-before-last (Before) and fn:substring-after-last }
function SubstringAtLast(const S, T: TLandrixXmlUtf8; Before: Boolean; Coll: TLandrixXmlXPathCollation): TLandrixXmlUtf8;
var
  Places: TLandrixXmlXPathIntArray;
  Count, First, Next: Integer;
  Pattern: TLandrixXmlUtf8;
begin
  Result := '';
  if T = '' then
  begin
    if Before then
      Result := S;
    Exit;
  end;
  Pattern := LandrixXmlXPathFoldCase(T, Coll);
  FindOccurrences(LandrixXmlXPathFoldCase(S, Coll), Pattern, True, Places, Count);
  if Count = 0 then
    Exit;
  First := Places[0];
  Next := First + Length(Pattern);
  UnfoldRange(S, Coll, First, Next);
  if Before then
    Result := Copy(S, 1, First - 1)
  else
    Result := Copy(S, Next, MaxInt);
end;

{ fn:index-of-substring: positions in characters, by code points; every
  one, also that after the end, for an empty substring }
function IndexesOfSubstring(const S, T: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
var
  Places: TLandrixXmlXPathIntArray;
  I, N, Count, Position: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  Count := 0;
  if T <> '' then
  begin
    FindOccurrences(S, T, False, Places, Count);
    if Count = 0 then
      Exit;
  end;
  Position := 0;
  N := 0;
  for I := 1 to Length(S) do
  begin
    { the first byte of a character }
    if Ord(S[I]) and $C0 <> $80 then
      Inc(Position)
    else
      Continue;
    if T = '' then
      LandrixXmlXPathAppend(Result, IntegerItemOf(Position))
    else if Places[N] = I then
    begin
      LandrixXmlXPathAppend(Result, IntegerItemOf(Position));
      Inc(N);
      if N = Count then
        Exit;
    end;
  end;
  if T = '' then
    LandrixXmlXPathAppend(Result, IntegerItemOf(Int64(Position) + 1));
end;

{ fn:characters }
function CharactersOf(const S: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
var
  First, Next: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  First := 1;
  while First <= Length(S) do
  begin
    Next := First + 1;
    while (Next <= Length(S)) and (Ord(S[Next]) and $C0 = $80) do
      Inc(Next);
    LandrixXmlXPathAppend(Result, StringItem(xikString, Copy(S, First, Next - First)));
    First := Next;
  end;
end;

type
  { The class of a character for the rules of the extended grapheme
    clusters: Extend also extends an Indic conjunct (InCB=Extend),
    ExtendOnly does not }
  TGraphemeClass = (gcOther, gcCR, gcLF, gcControl, gcExtend, gcExtendOnly, gcLinker, gcZWJ, gcRegional,
    gcPrepend, gcSpacingMark, gcL, gcV, gcT, gcPictographic, gcConsonant, gcLV, gcLVT);

function GraphemeClass(CodePoint: Integer): TGraphemeClass;
var
  I: Integer;
begin
  { the syllables of Hangul: every 28th has no trailing consonant }
  if (CodePoint >= $AC00) and (CodePoint <= $D7A3) then
  begin
    Result := gcLVT;
    if (CodePoint - $AC00) mod 28 = 0 then
      Result := gcLV;
  end
  else if InRanges(CodePoint, GraphemeLo, GraphemeHi, I) then
    Result := TGraphemeClass(GraphemeClasses[I])
  else
    Result := gcOther;
end;

{ fn:graphemes: the extended grapheme clusters of S (UAX #29 of Unicode
  17.0; the rules GB3 to GB999) }
function GraphemesOf(const S: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
var
  CPs: TLandrixXmlCodePoints;
  I, Start: Integer;
  Before, C: TGraphemeClass;
  { an odd number of regional indicators, a pictograph with what extends
    it, a consonant and a consonant with a linker are before C }
  Regional, Pictograph, Consonant, Linked, Joined: Boolean;
begin
  Result := LandrixXmlXPathEmpty;
  CPs := LandrixXmlUtf8ToCodePoints(S);
  Start := 0;
  Before := gcOther;
  Regional := False;
  Pictograph := False;
  Consonant := False;
  Linked := False;
  for I := 0 to Integer(Length(CPs)) - 1 do
  begin
    C := GraphemeClass(CPs[I]);
    if I > 0 then
    begin
      if Before in [gcCR, gcLF, gcControl] then
        Joined := (Before = gcCR) and (C = gcLF)
      else
        case C of
          gcCR, gcLF, gcControl: Joined := False;
          gcExtend, gcExtendOnly, gcLinker, gcZWJ, gcSpacingMark: Joined := True;
          gcL, gcLV, gcLVT: Joined := Before in [gcL, gcPrepend];
          gcV: Joined := Before in [gcL, gcLV, gcV, gcPrepend];
          gcT: Joined := Before in [gcLV, gcV, gcLVT, gcT, gcPrepend];
          gcConsonant: Joined := Linked or (Before = gcPrepend);
          gcPictographic: Joined := Pictograph and (Before = gcZWJ) or (Before = gcPrepend);
          gcRegional: Joined := Regional or (Before = gcPrepend);
        else
          Joined := Before = gcPrepend;
        end;
      if not Joined then
      begin
        LandrixXmlXPathAppend(Result, StringItem(xikString, LandrixXmlCodePointsToUtf8(CPs, Start, I)));
        Start := I;
      end;
    end;
    Regional := (C = gcRegional) and not Regional;
    { one joiner at most, the last one before the next pictograph }
    Pictograph := (C = gcPictographic) or Pictograph and (Before <> gcZWJ) and
      (C in [gcExtend, gcExtendOnly, gcLinker, gcZWJ]);
    Linked := Consonant and (C = gcLinker) or Linked and (C in [gcExtend, gcZWJ]);
    Consonant := (C = gcConsonant) or Consonant and (C in [gcExtend, gcLinker, gcZWJ]);
    Before := C;
  end;
  if S <> '' then
    LandrixXmlXPathAppend(Result, StringItem(xikString, LandrixXmlCodePointsToUtf8(CPs, Start,
      Integer(Length(CPs)))));
end;

{ --- values, strings and numbers ---------------------------------------------- }

{ characters, graphemes, is-NaN, atomic-equal, all-equal, all-different,
  duplicate-values, the substring functions and those of the math
  namespace }
function TLandrixXmlXPathEvaluator.CallValueFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;

  function Text(K: Integer): TLandrixXmlUtf8;
  begin
    Result := '';
    if Args[K].Count > 0 then
      Result := Args[K].Items[0].Text;
  end;

begin
  Result := LandrixXmlXPathEmpty;
  case Id of
    xfnCharacters:
      Result := CharactersOf(Text(0));
    xfnGraphemes:
      Result := GraphemesOf(Text(0));
    xfnIsNaN:
      Result := BooleanSeq((Args[0].Items[0].Kind in [xikDouble, xikFloat]) and
        LandrixXmlDoubleIsNaN(ItemDouble(Args[0].Items[0])));
    xfnAtomicEqual:
      Result := BooleanSeq(AtomicEqual40(Args[0].Items[0], Args[1].Items[0]));
    xfnAllEqual, xfnAllDifferent, xfnDuplicateValues:
      Result := CallDistinctFunction40(Id, Args[0], SortCollation(Args[1], LandrixXmlXPathFunctionName(Id) + '()'));
    xfnSubstringBeforeLast, xfnSubstringAfterLast:
      Result := LandrixXmlXPathStringItem(SubstringAtLast(Text(0), Text(1), Id = xfnSubstringBeforeLast,
        SortCollation(Args[2], LandrixXmlXPathFunctionName(Id) + '()')));
    xfnIndexOfSubstring:
      Result := IndexesOfSubstring(Text(0), Text(1));
    xfnMathE:
      Result := SingleSeq(DoubleItem(MathEDouble));
  else
    { math:cosh, math:sinh, math:tanh }
    if Args[0].Count > 0 then
      Result := SingleSeq(DoubleItem(MathHyperbolic(ItemDouble(Args[0].Items[0]), Ord(Id) - Ord(xfnMathCosh))));
  end;
end;

{ --- functions with callbacks ---------------------------------------------------- }

{ fn:highest and fn:lowest: the items whose key is the greatest or least
  one, by the order of fn:sort (an untyped value of a key as an
  xs:double). The keys are sorted as the draft says, so that keys without
  an order are an error wherever they stand }
function TLandrixXmlXPathEvaluator.HighestItems(const Input, Key: TLandrixXmlXPathSequence;
  Highest: Boolean; Coll: TLandrixXmlXPathCollation): TLandrixXmlXPathSequence;
var
  K, Best: TLandrixXmlXPathSequence;
  Keys: TLandrixXmlXPathSequences;
  Order: TLandrixXmlXPathIntArray;
  I, J: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  Keys := nil;
  Order := nil;
  if Input.Count = 0 then
    Exit;
  SetLength(Keys, Input.Count);
  for I := 0 to Input.Count - 1 do
  begin
    if Key.Count > 0 then
      K := CallFunctionItem(Key.Items[0], [SingleSeq(Input.Items[I])])
    else
      K := Atomize(SingleSeq(Input.Items[I]));
    { a copy: the array may be shared }
    K.Items := Copy(K.Items, 0, K.Count);
    for J := 0 to K.Count - 1 do
      if K.Items[J].Kind = xikUntypedAtomic then
        K.Items[J] := DoubleItem(ParseDouble(K.Items[J].Text, False))
      else if (Coll <> xclCodepoint) and IsStringLike(K.Items[J].Kind) then
        K.Items[J].Text := LandrixXmlXPathFoldCase(K.Items[J].Text, Coll);
    Keys[I] := K;
  end;
  Order := SortOrder(Keys);
  if Highest then
    Best := Keys[Order[Input.Count - 1]]
  else
    Best := Keys[Order[0]];
  for I := 0 to Input.Count - 1 do
    if CompareSortKeys(Keys[I], Best) = 0 then
      LandrixXmlXPathAppend(Result, Input.Items[I]);
end;

{ fn:partition: the items of Input as the members of arrays, a new one
  where SplitWhen says so }
function TLandrixXmlXPathEvaluator.PartitionItems(const Input, SplitWhen: TLandrixXmlXPathSequence):
  TLandrixXmlXPathSequence;
var
  Current: TLandrixXmlXPathSequence;
  Builder: TArrayBuilder;
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  Current := LandrixXmlXPathEmpty;
  Builder := TArrayBuilder.Create(Self);
  try
    for I := 0 to Input.Count - 1 do
    begin
      { the items so far without a copy, which would take quadratic time:
        the callback reads them as the value of a variable, and what is
        appended here lies behind their number }
      if (I > 0) and CallPredicate40(SplitWhen, [Current, SingleSeq(Input.Items[I]),
        SingleSeq(IntegerItemOf(Int64(I) + 1))], xfnPartition) then
      begin
        LandrixXmlXPathAppend(Result, Builder.Freeze);
        Current := LandrixXmlXPathEmpty;
      end;
      LandrixXmlXPathAppend(Current, Input.Items[I]);
      Builder.Add(SingleSeq(Input.Items[I]));
    end;
    if Input.Count > 0 then
      LandrixXmlXPathAppend(Result, Builder.Freeze);
  finally
    Builder.Free;
  end;
end;

{ fn:scan: the values of a fold from the left, the initial one first, each
  in an array }
function TLandrixXmlXPathEvaluator.ScanItems(const Input, Init, Action: TLandrixXmlXPathSequence):
  TLandrixXmlXPathSequence;
var
  Value: TLandrixXmlXPathSequence;
  Builder: TArrayBuilder;
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  Value := Init;
  Builder := TArrayBuilder.Create(Self);
  try
    Builder.Add(Value);
    LandrixXmlXPathAppend(Result, Builder.Freeze);
    for I := 0 to Input.Count - 1 do
    begin
      Value := CallFunctionItem(Action.Items[0], [Value, SingleSeq(Input.Items[I]),
        SingleSeq(IntegerItemOf(Int64(I) + 1))]);
      Builder.Add(Value);
      LandrixXmlXPathAppend(Result, Builder.Freeze);
    end;
  finally
    Builder.Free;
  end;
end;

{ fn:while-do (Args: input, predicate, action) and fn:do-until (input,
  action, predicate) }
function TLandrixXmlXPathEvaluator.RepeatAction(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  Position: Int64;
  Place: TLandrixXmlXPathSequence;
begin
  Result := Args[0];
  Position := 1;
  while True do
  begin
    Place := SingleSeq(IntegerItemOf(Position));
    if Id = xfnWhileDo then
    begin
      if not CallPredicate40(Args[1], [Result, Place], Id) then
        Break;
      Result := CallFunctionItem(Args[2].Items[0], [Result, Place]);
    end
    else
    begin
      Result := CallFunctionItem(Args[1].Items[0], [Result, Place]);
      if CallPredicate40(Args[2], [Result, Place], Id) then
        Break;
    end;
    Inc(Position);
  end;
end;

{ fn:starts-with-subsequence, fn:ends-with-subsequence and
  fn:contains-subsequence: whether Part is found at the start, at the end
  or anywhere in Input, the items compared with Compare (none: with
  fn:deep-equal in the default collation) }
function TLandrixXmlXPathEvaluator.HasSubsequence(Id: TLandrixXmlXPathFunctionId;
  const Input, Part, Compare: TLandrixXmlXPathSequence): Boolean;
var
  I, First, Last: Integer;
  DeepEqual: TLandrixXmlXPathItem;
  Same: Boolean;
begin
  Result := False;
  if Part.Count > Input.Count then
    Exit;
  InitItem(DeepEqual, xikNone);
  First := 0;
  Last := 0;
  if Id <> xfnStartsWithSubsequence then
    Last := Input.Count - Part.Count;
  if Id = xfnEndsWithSubsequence then
    First := Last;
  while not Result and (First <= Last) do
  begin
    Same := True;
    I := 0;
    while Same and (I < Part.Count) do
    begin
      if Compare.Count = 0 then
        Same := SequencesEqual40(SingleSeq(Input.Items[First + I]), SingleSeq(Part.Items[I]), FExpr.Collation,
          DeepEqual)
      else
        Same := CallPredicate40(Compare, [SingleSeq(Input.Items[First + I]), SingleSeq(Part.Items[I])], Id);
      Inc(I);
    end;
    Result := Same;
    Inc(First);
  end;
end;

{ the functions that call a function item }
function TLandrixXmlXPathEvaluator.CallCallbackFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  I := 0;
  case Id of
    xfnIndexWhere:
      for I := 0 to Args[0].Count - 1 do
        if ItemSatisfies40(Args[1], Args[0].Items[I], I, Id) then
          LandrixXmlXPathAppend(Result, IntegerItemOf(Int64(I) + 1));
    xfnTakeWhile:
      while (I < Args[0].Count) and ItemSatisfies40(Args[1], Args[0].Items[I], I, Id) do
      begin
        LandrixXmlXPathAppend(Result, Args[0].Items[I]);
        Inc(I);
      end;
    xfnDropWhile:
      begin
        while (I < Args[0].Count) and ItemSatisfies40(Args[1], Args[0].Items[I], I, Id) do
          Inc(I);
        Result.Items := Copy(Args[0].Items, I, Args[0].Count - I);
        Result.Count := Args[0].Count - I;
      end;
    xfnSome, xfnEvery:
      begin
        { up to the first item that decides }
        while (I < Args[0].Count) and (ItemSatisfies40(Args[1], Args[0].Items[I], I, Id) = (Id = xfnEvery)) do
          Inc(I);
        Result := BooleanSeq((I < Args[0].Count) = (Id = xfnSome));
      end;
    xfnHighest, xfnLowest:
      Result := HighestItems(Args[0], Args[2], Id = xfnHighest,
        SortCollation(Args[1], LandrixXmlXPathFunctionName(Id) + '()'));
    xfnPartition:
      Result := PartitionItems(Args[0], Args[1]);
    xfnScan:
      Result := ScanItems(Args[0], Args[1], Args[2]);
    xfnWhileDo, xfnDoUntil:
      Result := RepeatAction(Id, Args);
  else
    Result := BooleanSeq(HasSubsequence(Id, Args[0], Args[1], Args[2]));
  end;
end;

{ --- functions that make a function -------------------------------------------- }

{ fn:partial-apply: Callee with the arguments in the map Bound fixed, as a
  partial function application }
function TLandrixXmlXPathEvaluator.PartialApply40(const Callee, Bound: TLandrixXmlXPathItem):
  TLandrixXmlXPathSequence;
var
  F: TFunctionValue;
  Sig: TFunctionSignature;
  V: TLandrixXmlXPathSequence;
  I, Open: Integer;
  Item: TLandrixXmlXPathItem;
  Owner, ContextOwner: IInterface;
  Name: string;
begin
  CheckContainer(Bound);
  CalleeSignature(Self, Callee, Sig, Owner, ContextOwner, Name);
  { the others are ignored }
  Open := 0;
  for I := 1 to Integer(Length(Sig.Params)) do
    if not ItemMap(Bound).Contains(IntegerItemOf(I)) then
      Inc(Open);
  if Open = Integer(Length(Sig.Params)) then
  begin
    Result := SingleSeq(Callee);
    Exit;
  end;
  F := TFunctionValue.Create;
  InitItem(Item, xikFunction);
  Item.Payload := F;
  F.Kind := fkPartial;
  F.Arity := Open;
  F.Target := Callee;
  F.FocusNode := -1;
  F.FocusItem := LandrixXmlXPathEmpty;
  SetLength(F.Captures, Length(Sig.Params));
  SetLength(F.Placeholders, Open);
  SetLength(F.Signature.Params, Open);
  F.Signature.ResultType := Sig.ResultType;
  Open := 0;
  for I := 0 to Integer(Length(Sig.Params)) - 1 do
    if ItemMap(Bound).Get(IntegerItemOf(Int64(I) + 1), V) then
    begin
      { a copy, and what it is bound to: as in ApplyPartially }
      F.Captures[I] := OwnSequence(ConvertTo(V, Sig.Params[I], Name, False));
      MergeOwners(F.Captures[I], Self, Owner, ContextOwner);
    end
    else
    begin
      F.Captures[I] := LandrixXmlXPathEmpty;
      F.Placeholders[Open] := I;
      F.Signature.Params[Open] := Sig.Params[I];
      Inc(Open);
    end;
  F.Owner := Owner;
  F.ContextOwner := ContextOwner;
  Result := SingleSeq(Item);
end;

const
  { The operators of fn:op }
  Operators40: array[0..36] of string = (',', 'and', 'or', '+', '-', '*', 'div', 'idiv', 'mod', '=', '<', '<=',
    '>', '>=', '!=', 'eq', 'lt', 'le', 'gt', 'ge', 'ne', '<<', '>>', 'precedes', 'follows', 'precedes-or-is',
    'follows-or-is', 'is', 'is-not', '||', '|', 'union', 'except', 'intersect', 'to', 'otherwise',
    'but with');

{ The function item of the inline function Text, in a static context with
  the default collation Coll }
function TLandrixXmlXPathEvaluator.CompiledFunction40(const Text: TLandrixXmlUtf8; Coll: TLandrixXmlXPathCollation):
  TLandrixXmlXPathItem;
var
  Context: TLandrixXmlXPathStaticContext;
  X: TLandrixXmlXPathExpression;
  F: TFunctionValue;
begin
  X := nil;
  Context := TLandrixXmlXPathStaticContext.Create;
  try
    Context.Profile := xppXPath40;
    Context.DefaultCollation := LandrixXmlStringToUtf8(LandrixXmlXPathCollationUris[Coll]);
    X := TLandrixXmlXPathExpression.Create(Text, Context);
    F := TFunctionValue.Create;
    InitItem(Result, xikFunction);
    Result.Payload := F;
    F.Kind := fkInline;
    F.Code := X.Code;
    F.CodeRef := X.Code;
    F.Node := X.Root;
    F.Arity := X.Code.Nodes[X.Root].Arity;
    F.FocusNode := -1;
    F.FocusItem := LandrixXmlXPathEmpty;
  finally
    X.Free;
    Context.Free;
  end;
end;

{ fn:op: the item of an inline function that applies the operator Symbol to its
  two arguments, compiled once per evaluator and default collation }
function TLandrixXmlXPathEvaluator.OperatorFunction40(const Symbol: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
var
  K: Integer;
begin
  K := Integer(High(Operators40));
  while (K >= 0) and (LandrixXmlStringToUtf8(Operators40[K]) <> Symbol) do
    Dec(K);
  if K < 0 then
    Fail('XPTY0004', 'op(): "' + LandrixXmlEscapeForMessage(Symbol, 60) + '" is not a supported operator');
  Inc(K, Ord(FExpr.Collation) * Length(Operators40));
  if FOperators.Count = 0 then
  begin
    FOperators.Count := (Ord(High(TLandrixXmlXPathCollation)) + 1) * Length(Operators40);
    SetLength(FOperators.Items, FOperators.Count);
  end;
  if FOperators.Items[K].Payload = nil then
    FOperators.Items[K] := CompiledFunction40('function($x as item()*, $y as item()*) as item()* { $x ' + Symbol +
      ' $y }', FExpr.Collation);
  Result := SingleSeq(FOperators.Items[K]);
end;

{ --- nodes ------------------------------------------------------------------------ }

{ fn:siblings: the children of the parent of the child Node (Node among
  them), else Node }
function TLandrixXmlXPathEvaluator.SiblingsOf(Node: Integer): TLandrixXmlXPathSequence;
var
  T: TLandrixXmlXPathTree;
  Base, Child: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  Child := -1;
  Base := 0;
  T := nil;
  if Node < LandrixXmlXPathNamespaceBase then
  begin
    T := TreeOf(Node, Base);
    if (T.Kind[Node - Base] <> xnkAttribute) and (T.Parent[Node - Base] >= 0) then
      Child := T.FirstChild(T.Parent[Node - Base]);
  end;
  if Child < 0 then
    AppendNode(Result, Node);
  while Child >= 0 do
  begin
    AppendNode(Result, Child + Base);
    Child := T.NextSibling[Child];
  end;
end;

{ fn:transitive-closure: the nodes reached from Start by calling Step once
  or more often, each once, in document order }
function TLandrixXmlXPathEvaluator.ReachableNodes(const Start, Step: TLandrixXmlXPathSequence):
  TLandrixXmlXPathSequence;
var
  { a hash table with open addressing: the place in Reached + 1, 0 = free }
  Table: TLandrixXmlXPathIntArray;
  Found, Reached: TLandrixXmlXPathSequence;
  I, J, K: Integer;

  function SameNode(Index: Integer; const Item: TLandrixXmlXPathItem): Boolean;
  begin
    Result := CompareGNodes(Reached.Items[Index], Item) = 0;
  end;

  function SlotOf(const Item: TLandrixXmlXPathItem): Integer;
  var
    Mask, H: Integer;
  begin
    Mask := Integer(Length(Table)) - 1;
    if Item.Kind = xikNode then
      H := Item.Node
    else
      H := JNodeHash(ItemJNode(Item));
    Result := (H xor (H shr 15)) and Mask;
    while (Table[Result] <> 0) and not SameNode(Table[Result] - 1, Item) do
      Result := (Result + 1) and Mask;
  end;

  procedure Grow;
  var
    K, Size: Integer;
  begin
    Size := 2 * Integer(Length(Table));
    Table := nil;
    SetLength(Table, Size);
    for K := 0 to Reached.Count - 1 do
      Table[SlotOf(Reached.Items[K])] := K + 1;
  end;

begin
  Reached := LandrixXmlXPathEmpty;
  Table := nil;
  SetLength(Table, 64);
  Found := Start;
  { the nodes in Reached from I on are still to be looked at }
  I := 0;
  while True do
  begin
    if Found.Count > 0 then
      Found := CallFunctionItem(Step.Items[0], [Found]);
    for J := 0 to Found.Count - 1 do
    begin
      if Found.Items[J].Kind = xikJNode then
        CheckContainer(Found.Items[J]);
      K := SlotOf(Found.Items[J]);
      if Table[K] = 0 then
      begin
        LandrixXmlXPathAppend(Reached, Found.Items[J]);
        Table[K] := Reached.Count;
        if 2 * Reached.Count > Length(Table) then
          Grow;
      end;
    end;
    if I >= Reached.Count then
      Break;
    Found := SingleSeq(Reached.Items[I]);
    Inc(I);
  end;
  SortGNodes(Reached);
  Result := Reached;
end;

{ --- maps and arrays ---------------------------------------------------------------- }

{ The option duplicates in the map Options of map:build: Policy, or the
  function in Merge; both unchanged without it. Another option is an
  error, unless its name is an xs:QName in a namespace }
procedure ReadDuplicates40(E: TLandrixXmlXPathEvaluator; const Options: TLandrixXmlXPathItem;
  var Policy: TMergeDuplicates; var Merge: TLandrixXmlXPathSequence);
var
  V: TLandrixXmlXPathSequence;
  Text: TLandrixXmlUtf8;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  I: Integer;
begin
  E.CheckContainer(Options);
  ItemMap(Options).GetEntries(Keys, Values);
  for I := 0 to Integer(Length(Keys)) - 1 do
    if not (IsStringLike(Keys[I].Kind) and (Keys[I].Text = 'duplicates')) and
      not ((Keys[I].Kind = xikQName) and (ItemQName(Keys[I]).NamespaceUri <> '')) then
      Fail('XPTY0004', 'map:build(): there is no option "' +
        LandrixXmlEscapeForMessage(E.StringOf(Keys[I]), 60) + '"');
  if not ItemMap(Options).Get(StringItem(xikString, 'duplicates'), V) or (V.Count = 0) then
    Exit;
  if (V.Count = 1) and (V.Items[0].Kind in LandrixXmlXPathFunctionItemKinds - [xikArray]) then
  begin
    Merge := E.ConvertTo(V, E.ParsedType('function(item()*, item()*) as item()*'), 'map:build()', False);
    Exit;
  end;
  V := E.ConvertTo(V, OptionStringType, 'map:build()', False);
  Text := V.Items[0].Text;
  if Text = 'reject' then
    Policy := mdReject
  else if (Text = 'use-first') or (Text = 'use-any') then
    Policy := mdUseFirst
  else if Text = 'use-last' then
    Policy := mdUseLast
  else if Text = 'combine' then
    Policy := mdCombine
  else
    Fail('FOJS0005', 'map:build(): the option duplicates cannot be "' + LandrixXmlEscapeForMessage(Text, 60) + '"');
end;

{ map:build: an entry for each key that Args[1] gives for an item of
  Args[0], with the value of Args[2]; values of one key as the option
  duplicates of Args[3] says }
function TLandrixXmlXPathEvaluator.BuildMap(const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathItem;
var
  Policy: TMergeDuplicates;
  Merge, Keys, Value, Old: TLandrixXmlXPathSequence;
  B: TMapBuilder;
  I, J: Integer;
  Place: TLandrixXmlXPathSequence;
begin
  Merge := LandrixXmlXPathEmpty;
  Policy := mdCombine;
  if Args[3].Count > 0 then
    ReadDuplicates40(Self, Args[3].Items[0], Policy, Merge);
  B := TMapBuilder.Create(Self);
  try
    for I := 0 to Args[0].Count - 1 do
    begin
      Place := SingleSeq(IntegerItemOf(Int64(I) + 1));
      if Args[1].Count > 0 then
        Keys := CallFunctionItem(Args[1].Items[0], [SingleSeq(Args[0].Items[I]), Place])
      else
        Keys := Atomize(SingleSeq(Args[0].Items[I]));
      if Args[2].Count > 0 then
        Value := CallFunctionItem(Args[2].Items[0], [SingleSeq(Args[0].Items[I]), Place])
      else
        Value := SingleSeq(Args[0].Items[I]);
      for J := 0 to Keys.Count - 1 do
        if Merge.Count > 0 then
        begin
          if B.Get(Keys.Items[J], Old) then
            B.Add(Keys.Items[J], CallFunctionItem(Merge.Items[0], [OwnSequence(Old), Value]), True)
          else
            B.Add(Keys.Items[J], Value, False);
        end
        else if Policy = mdCombine then
          B.Combine(Keys.Items[J], Value)
        else if not B.Add(Keys.Items[J], Value, Policy = mdUseLast) and (Policy = mdReject) then
          Fail('FOJS0003', 'map:build(): the key "' + LandrixXmlEscapeForMessage(StringOf(Keys.Items[J]), 60) +
            '" occurs more than once');
    end;
    Result := B.Freeze;
  finally
    B.Free;
  end;
end;

{ map:empty, map:entries, map:items and map:filter }
function TLandrixXmlXPathEvaluator.CallMapFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  B: TMapBuilder;
  Item: TLandrixXmlXPathItem;
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  CheckContainer(Args[0].Items[0]);
  if Id = xfnMapEmpty then
  begin
    Result := BooleanSeq(ItemMap(Args[0].Items[0]).Count = 0);
    Exit;
  end;
  ItemMap(Args[0].Items[0]).GetEntries(Keys, Values);
  if Id = xfnMapFilter then
  begin
    B := TMapBuilder.Create(Self);
    try
      for I := 0 to Integer(Length(Keys)) - 1 do
        if CallPredicate40(Args[1], [SingleSeq(Keys[I]), OwnSequence(Values[I]),
          SingleSeq(IntegerItemOf(Int64(I) + 1))], Id) then
          B.Add(Keys[I], Values[I], False);
      Result := SingleSeq(B.Freeze);
    finally
      B.Free;
    end;
    Exit;
  end;
  for I := 0 to Integer(Length(Keys)) - 1 do
    if Id = xfnMapItems then
      AppendValue(Result, Values[I])
    else
    begin
      Item := TMapValue.Empty;
      LandrixXmlXPathAppend(Result, ItemMap(Item).Put(Keys[I], Values[I], Self));
    end;
end;

{ array:slice, array:build, array:index-where and array:index-of }
function TLandrixXmlXPathEvaluator.CallArrayMembers40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  A: TArrayValue;
  M: TArrayMembers;
  Bindings: TMemberBindings;
  Builder: TArrayBuilder;
  DeepEqual: TLandrixXmlXPathItem;
  I, First, By, Number: Integer;
  Found: Boolean;
  Coll: TLandrixXmlXPathCollation;
begin
  Result := LandrixXmlXPathEmpty;
  if Id = xfnArrayBuild then
  begin
    Builder := TArrayBuilder.Create(Self);
    try
      for I := 0 to Args[0].Count - 1 do
        if Args[1].Count > 0 then
          Builder.Add(CallFunctionItem(Args[1].Items[0], [SingleSeq(Args[0].Items[I]),
            SingleSeq(IntegerItemOf(Int64(I) + 1))]))
        else
          Builder.Add(SingleSeq(Args[0].Items[I]));
      Result := SingleSeq(Builder.Freeze);
    finally
      Builder.Free;
    end;
    Exit;
  end;
  A := ItemArray(Args[0].Items[0]);
  if Id = xfnArraySlice then
  begin
    SliceRange(A.Count, Args[1], Args[2], Args[3], First, By, Number);
    if (By = 1) or (Number = 0) then
    begin
      Result := SingleSeq(A.SubArray(First, Number));
      Exit;
    end;
    ArrayMembersAndBindings(A, M, Bindings);
    Builder := TArrayBuilder.Create(Self);
    try
      for I := 0 to Number - 1 do
        Builder.AddMember(M[First + I * By], BindingAt(Bindings, First + I * By), A.Owner, A.ContextOwner);
      Result := SingleSeq(Builder.Freeze);
    finally
      Builder.Free;
    end;
    Exit;
  end;
  ArrayMembersOf(A, M);
  InitItem(DeepEqual, xikNone);
  Coll := xclCodepoint;
  if Id = xfnArrayIndexOf then
    Coll := SortCollation(Args[2], 'array:index-of()');
  for I := 0 to A.Count - 1 do
  begin
    if Id = xfnArrayIndexOf then
      Found := SequencesEqual40(M[I], Args[1], Coll, DeepEqual)
    else
      Found := CallPredicate40(Args[1], [OwnSequence(M[I]), SingleSeq(IntegerItemOf(Int64(I) + 1))], Id);
    if Found then
      LandrixXmlXPathAppend(Result, IntegerItemOf(Int64(I) + 1));
  end;
end;

{ the functions of the array namespace }
function TLandrixXmlXPathEvaluator.CallArrayFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  A: TArrayValue;
  M: TArrayMembers;
  I: Integer;
begin
  A := nil;
  if Id <> xfnArrayBuild then
  begin
    CheckContainer(Args[0].Items[0]);
    A := ItemArray(Args[0].Items[0]);
  end;
  Result := LandrixXmlXPathEmpty;
  case Id of
    xfnArrayEmpty:
      Result := BooleanSeq(A.Count = 0);
    xfnArrayFoot, xfnArrayTrunk:
      begin
        if A.Count = 0 then
          Fail('FOAY0001', LandrixXmlXPathFunctionName(Id) + '(): the array is empty');
        if Id = xfnArrayFoot then
          Result := A.Get(A.Count - 1)
        else
          Result := SingleSeq(A.SubArray(0, A.Count - 1));
      end;
    xfnArrayItems:
      begin
        ArrayMembersOf(A, M);
        for I := 0 to A.Count - 1 do
          AppendValue(Result, M[I]);
      end;
    xfnArraySplit:
      for I := 0 to A.Count - 1 do
        LandrixXmlXPathAppend(Result, A.SubArray(I, 1));
  else
    Result := CallArrayMembers40(Id, Args);
  end;
end;

{ --- the call ------------------------------------------------------------------------- }

{ The call at node Index of a function that XPath 4.0 adds }
procedure TLandrixXmlXPathEvaluator.CallFunction40(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Id: TLandrixXmlXPathFunctionId;
  Args: TLandrixXmlXPathSequences;
  I: Integer;
begin
  Id := TLandrixXmlXPathFunctionId(FNodes[Index].Op);
  { these evaluate the call of fn:generate as far as it is needed }
  if Id = xfnGenerate then
  begin
    CallGenerate(Index, Context, Position, Size, ContextItem, Output);
    Exit;
  end;
  if (Id = xfnTakeWhile) and (FNodes[Index].Slot >= 0) then
  begin
    TakeGenerated(Index, Context, Position, Size, ContextItem, Output);
    Exit;
  end;
  Args := nil;
  SetLength(Args, Length(FNodes[Index].Children));
  { fn:starts-with-subsequence of what fn:generate gives: the first
    argument last, no more of it than the other sequence has items (at
    least one item) }
  for I := Ord((Id = xfnStartsWithSubsequence) and (FNodes[Index].Slot >= 0)) to Integer(Length(Args)) - 1 do
    CallSigArg(Index, I, Context, Position, Size, ContextItem, Args[I]);
  if (Id = xfnStartsWithSubsequence) and (FNodes[Index].Slot >= 0) then
    EvalStart(FNodes[Index].Slot, Args[1].Count + Ord(Args[1].Count = 0), Args[1].Count, FNodes[Index].Children[0],
      Context, Position, Size, ContextItem, Args[0]);
  case Id of
    xfnIdentity .. xfnInsertSeparator:
      Output := CallSequenceFunction40(Id, Args);
    xfnIndexWhere .. xfnContainsSubsequence:
      Output := CallCallbackFunction40(Id, Args);
    xfnPartialApply:
      Output := PartialApply40(Args[0].Items[0], Args[1].Items[0]);
    xfnOp:
      Output := OperatorFunction40(Args[0].Items[0].Text);
    xfnDistinctOrderedNodes:
      begin
        { a copy: the array may be shared }
        Args[0].Items := Copy(Args[0].Items, 0, Args[0].Count);
        SortGNodes(Args[0]);
        Output := Args[0];
      end;
    xfnSiblings:
      begin
        if Args[0].Count = 0 then
          Output := LandrixXmlXPathEmpty
        else if Args[0].Items[0].Kind = xikJNode then
        begin
          CheckContainer(Args[0].Items[0]);
          Output := JSiblings(Args[0].Items[0]);
        end
        else
          Output := SiblingsOf(Args[0].Items[0].Node);
      end;
    xfnTransitiveClosure:
      Output := ReachableNodes(Args[0], Args[1]);
    xfnMapEmpty .. xfnMapFilter:
      Output := CallMapFunction40(Id, Args);
    xfnMapBuild:
      Output := SingleSeq(BuildMap(Args));
    xfnArrayEmpty .. xfnArrayIndexOf:
      Output := CallArrayFunction40(Id, Args);
    xfnSortBy, xfnSortWith, xfnArraySortBy, xfnArraySortWith:
      Output := CallSort40(Id, Args);
    xfnChar .. xfnMatchingSegments:
      Output := CallStringFunction40(Id, Args);
    xfnParseInteger .. xfnDurationToSeconds:
      Output := CallDateFunction40(Id, Args);
    xfnTypeOf .. xfnFunctionAnnotations:
      Output := CallTypeFunction40(Id, Args);
    xfnGenerateId:
      Output := LandrixXmlXPathStringItem(GenerateId40(Args[0]));
    xfnUnparsedBinary:
      Output := UnparsedBinary40(Args[0], LandrixXmlXPathFunctionName(Id) + '()');
    xfnDecodeFromUri .. xfnHash:
      Output := CallUriFunction40(Id, Args);
    xfnRegex:
      Output := Regex40(Args[0].Items[0].Text, Args[1]);
    xfnParseCsv .. xfnCsvToXml:
      Output := CallCsvFunction40(Id, Args);
    xfnElementToMapPlan .. xfnElementFromMap:
      Output := CallElementMapFunction40(Id, Args);
    xfnUpdate:
      Output := CallUpdate40(Args);
    xfnJTree .. xfnArrayOfMembers:
      Output := CallJNodeFunction40(Id, Args);
  else
    Output := CallValueFunction40(Id, Args);
  end;
end;
