{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: functions of XPath 3.1 whose rules XPath
  4.0 changes (profile xppXPath40 only; F&O 4.0, draft of 16 December
  2026): fn:deep-equal (sections 2.2.4 and 1.9.1), fn:round with a
  rounding mode, fn:replace, fn:tokenize, fn:path with options, the
  options of fn:format-number, and the positions of fn:substring and
  fn:subsequence. The other profiles have the functions of XPath 3.1 in
  LandrixXmlXPathFunctions.inc. }

{ --- fn:deep-equal ----------------------------------------------------------- }

type
  TDeepWhitespace = (dwPreserve, dwStrip, dwNormalize);

  { The pairs of sequences PX and PY in turn (the values of maps, the
    members of arrays, what functions captured); the items of X and Y
    pairwise; the items of X equal to some permutation of those of Y }
  TDeepFrameKind = (dfPairs, dfOrdered, dfPermutation);

  { What is being compared; the frames replace recursion }
  TDeepFrame = record
    Kind: TDeepFrameKind;
    { within a function: see TDeepComparer.FunctionsEqual }
    Plain: Boolean;
    X, Y: TLandrixXmlXPathSequence;
    PX, PY: TLandrixXmlXPathSequences;
    { the next pair or item }
    Index: Integer;
    { dfPermutation: the item of Y tried for the item Index of
      X, the Tried-th one from Near, the last one found, on: lists in the
      same or in the reverse order take no longer than ordered ones;
      Waiting: its comparison has begun; Taken: the items of Y already
      used }
    Other: Integer;
    Near: Integer;
    Tried: Integer;
    Waiting: Boolean;
    Taken: array of Boolean;
    { the two maps or arrays, remembered if they are equal; nil: none }
    MemoX, MemoY: Pointer;
  end;

  { The pairs of maps and arrays found equal (as in containers that share
    their members): a hash table with open addressing }
  TPairMemo = class
  private
    FX, FY: TFindPointers;
    FCount: Integer;
    procedure Put(X, Y: Pointer);
  public
    function Found(X, Y: Pointer): Boolean;
    procedure Add(X, Y: Pointer);
  end;

  { One call of fn:deep-equal }
  TDeepComparer = class
  private
    FE: TLandrixXmlXPathEvaluator;
    { the options }
    FColl: TLandrixXmlXPathCollation;
    FBaseUri, FComments, FInScope, FIgnoreEmpty, FMapOrder, FPrefixes, FInstructions, FTimeZones,
    FAnnotations: Boolean;
    FNormalize: Boolean;
    { the option ordered, also for the values of maps and members of arrays }
    FOrdered: Boolean;
    FForm: TLandrixXmlNormalizationForm;
    FWhitespace: TDeepWhitespace;
    FUnordered: TLandrixXmlXPathSequence;
    FCallback: TLandrixXmlXPathSequence;
    FFrames: array of TDeepFrame;
    FTop: Integer;
    FMemo: array[Boolean] of TPairMemo;
    procedure Push(Kind: TDeepFrameKind; Plain: Boolean);
    procedure PushPairs(const PX, PY: TLandrixXmlXPathSequences; Plain: Boolean; MemoX, MemoY: Pointer);
    procedure PushItems(Kind: TDeepFrameKind; const X, Y: TLandrixXmlXPathSequence; Plain: Boolean);
    procedure Pop;
    function StringsEqual(const X, Y: TLandrixXmlUtf8): Boolean;
    function AtomicItemsEqual(const X, Y: TLandrixXmlXPathItem; Plain: Boolean): Boolean;
    function KeepsWhitespace(Tree: TLandrixXmlXPathTree; Node: Integer): Boolean;
    function Children(Node: Integer): TLandrixXmlXPathSequence;
    function AttributesEqual(TX: TLandrixXmlXPathTree; P, BaseX: Integer; TY: TLandrixXmlXPathTree;
      Q, BaseY: Integer): Boolean;
    function NodesEqual(const X, Y: TLandrixXmlXPathItem): Boolean;
    function MapsEqual(X, Y: TMapValue; Plain: Boolean): Boolean;
    function ArraysEqual(X, Y: TArrayValue; Plain: Boolean): Boolean;
    function CodeEqual(CX: TLandrixXmlXPathCode; X, BaseX: Integer; CY: TLandrixXmlXPathCode;
      Y, BaseY: Integer): Boolean;
    function FunctionsEqual(F, G: TFunctionValue): Boolean;
    function RealItem(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
    function ItemsEqual(const X, Y: TLandrixXmlXPathItem; Plain: Boolean): Boolean;
  public
    constructor Create(E: TLandrixXmlXPathEvaluator);
    destructor Destroy; override;
    { the option map; Ordered: the value of that option }
    procedure ReadOptions(const Options: TLandrixXmlXPathItem; const Name: string; out Ordered: Boolean);
    function Compare(const A, B: TLandrixXmlXPathSequence; Ordered: Boolean): Boolean;
  end;

{ --- TPairMemo ---------------------------------------------------------------- }

function TPairMemo.Found(X, Y: Pointer): Boolean;
var
  J, Mask: Integer;
begin
  Result := False;
  if FCount = 0 then
    Exit;
  Mask := Integer(Length(FX)) - 1;
  J := MatchHash(X, Y, Mask);
  while FX[J] <> nil do
  begin
    if (FX[J] = X) and (FY[J] = Y) then
    begin
      Result := True;
      Exit;
    end;
    J := (J + 1) and Mask;
  end;
end;

procedure TPairMemo.Put(X, Y: Pointer);
var
  J, Mask: Integer;
begin
  Mask := Integer(Length(FX)) - 1;
  J := MatchHash(X, Y, Mask);
  while FX[J] <> nil do
    J := (J + 1) and Mask;
  FX[J] := X;
  FY[J] := Y;
end;

procedure TPairMemo.Add(X, Y: Pointer);
var
  OldX, OldY: TFindPointers;
  J, Size: Integer;
begin
  OldX := nil;
  OldY := nil;
  if Found(X, Y) then
    Exit;
  if Int64(2) * (Int64(FCount) + 1) > Length(FX) then
  begin
    if Length(FX) >= 1 shl 30 then
      MemoTooLarge;
    OldX := FX;
    OldY := FY;
    Size := 2 * Integer(Length(OldX));
    if Size = 0 then
      Size := 64;
    FX := nil;
    FY := nil;
    SetLength(FX, Size);
    SetLength(FY, Size);
    for J := 0 to Integer(Length(OldX)) - 1 do
      if OldX[J] <> nil then
        Put(OldX[J], OldY[J]);
  end;
  Put(X, Y);
  Inc(FCount);
end;

{ --- TDeepComparer ------------------------------------------------------------ }

constructor TDeepComparer.Create(E: TLandrixXmlXPathEvaluator);
begin
  inherited Create;
  FE := E;
  FTop := -1;
  FMemo[False] := TPairMemo.Create;
  FMemo[True] := TPairMemo.Create;
  FColl := E.FExpr.Collation;
end;

destructor TDeepComparer.Destroy;
begin
  FMemo[False].Free;
  FMemo[True].Free;
  inherited Destroy;
end;

procedure TDeepComparer.ReadOptions(const Options: TLandrixXmlXPathItem; const Name: string;
  out Ordered: Boolean);
const
  Names: array[0..20] of string = ('collation', '!base-uri', '!comments', '!debug', '!id-property',
    '!idrefs-property', '!ignore-empty-entries', '!in-scope-namespaces', '!items-equal', '!map-order',
    '!namespace-prefixes', '!nilled-property', '!normalization-form', '!ordered', '!processing-instructions',
    '!timezones', '!type-annotations', '!type-variety', '!typed-values', 'unordered-elements', '!whitespace');
var
  Fields: TLandrixXmlXPathSequences;
  Flags: array[0..20] of Boolean;
  Form: TLandrixXmlUtf8;
  I: Integer;
begin
  FE.ReadRecord40(Options, Names, Name, Fields);
  for I := 0 to High(Names) do
  begin
    { the defaults: ordered, type-variety and typed-values }
    Flags[I] := I in [13, 17, 18];
    if (Fields[I].Count > 0) and not (I in [0, 8, 12, 19, 20]) then
      Flags[I] := ItemBoolean(FE.ConvertTo(Fields[I], FE.ParsedType('xs:boolean'), Name, False).Items[0]);
  end;
  if Fields[0].Count > 0 then
    FColl := FE.CollationOf(FE.ConvertTo(Fields[0], OptionStringType, Name, False).Items[0].Text, Name);
  FBaseUri := Flags[1];
  FComments := Flags[2];
  FIgnoreEmpty := Flags[6];
  FInScope := Flags[7];
  if Fields[8].Count > 0 then
    FCallback := FE.ConvertTo(Fields[8], FE.ParsedType('function(item(), item()) as xs:boolean?'), Name, False);
  FMapOrder := Flags[9];
  FPrefixes := Flags[10];
  if Fields[12].Count > 0 then
  begin
    Form := FE.ConvertTo(Fields[12], OptionStringType, Name, False).Items[0].Text;
    { as normalize-unicode() reads it }
    Form := NormalizeSpace(Form);
    for I := 1 to Length(Form) do
      if Form[I] in ['a'..'z'] then
        Form[I] := AnsiChar(Ord(Form[I]) - 32);
    if Form <> '' then
    begin
      FNormalize := True;
      if Form = 'NFC' then
        FForm := xnfNfc
      else if Form = 'NFD' then
        FForm := xnfNfd
      else if Form = 'NFKC' then
        FForm := xnfNfkc
      else if Form = 'NFKD' then
        FForm := xnfNfkd
      else
        Fail('XPTY0004', Name + ': the normalization form "' + LandrixXmlEscapeForMessage(Form, 60) +
          '" is not supported');
    end;
  end;
  Ordered := Flags[13];
  FInstructions := Flags[14];
  FTimeZones := Flags[15];
  FAnnotations := Flags[16];
  FUnordered := FE.ConvertTo(Fields[19], FE.ParsedType('xs:QName*'), Name, False);
  Form := FE.OptionText40(Fields[20], ['preserve', 'strip', 'normalize'], 'whitespace', Name);
  if Form = 'strip' then
    FWhitespace := dwStrip
  else if Form = 'normalize' then
    FWhitespace := dwNormalize;
end;

procedure TDeepComparer.Push(Kind: TDeepFrameKind; Plain: Boolean);
begin
  Inc(FTop);
  if FTop = Integer(Length(FFrames)) then
    SetLength(FFrames, 2 * FTop + 8);
  FFrames[FTop].Kind := Kind;
  FFrames[FTop].Plain := Plain;
  FFrames[FTop].Index := 0;
  FFrames[FTop].Other := 0;
  FFrames[FTop].Waiting := False;
  FFrames[FTop].Near := 0;
  FFrames[FTop].Tried := 0;
  FFrames[FTop].MemoX := nil;
  FFrames[FTop].MemoY := nil;
end;

procedure TDeepComparer.PushPairs(const PX, PY: TLandrixXmlXPathSequences; Plain: Boolean; MemoX, MemoY: Pointer);
begin
  Push(dfPairs, Plain);
  FFrames[FTop].PX := PX;
  FFrames[FTop].PY := PY;
  FFrames[FTop].MemoX := MemoX;
  FFrames[FTop].MemoY := MemoY;
end;

procedure TDeepComparer.PushItems(Kind: TDeepFrameKind; const X, Y: TLandrixXmlXPathSequence; Plain: Boolean);
begin
  Push(Kind, Plain);
  FFrames[FTop].X := X;
  FFrames[FTop].Y := Y;
  if Kind = dfPermutation then
    SetLength(FFrames[FTop].Taken, Y.Count);
end;

procedure TDeepComparer.Pop;
begin
  FFrames[FTop].X := LandrixXmlXPathEmpty;
  FFrames[FTop].Y := LandrixXmlXPathEmpty;
  FFrames[FTop].PX := nil;
  FFrames[FTop].PY := nil;
  FFrames[FTop].Taken := nil;
  Dec(FTop);
end;

{ the function equal-strings of the draft }
function TDeepComparer.StringsEqual(const X, Y: TLandrixXmlUtf8): Boolean;

  function Form(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
  begin
    Result := S;
    if FWhitespace = dwNormalize then
      Result := NormalizeSpace(Result);
    if FNormalize then
      Result := LandrixXmlNormalizeUtf8(Result, FForm);
    if FColl <> xclCodepoint then
      Result := LandrixXmlXPathFoldCase(Result, FColl);
  end;

begin
  Result := X = Y;
  if not Result and ((FWhitespace = dwNormalize) or FNormalize or (FColl <> xclCodepoint)) then
    Result := Form(X) = Form(Y);
end;

{ Two atomic values; Plain: without the options. The values two functions
  captured are compared without their types, as the test suite expects
  (deep-equal-40-function-items-119, -120 and -122; by F&O 4.0, 1.9.1, the
  integer 1 and the decimal 1.0 are not identical) }
function TDeepComparer.AtomicItemsEqual(const X, Y: TLandrixXmlXPathItem; Plain: Boolean): Boolean;
const
  DateKinds = [xikDate, xikDateTime, xikDateTimeStamp, xikTime] + GregorianKinds;
var
  D, E: TLandrixXmlXsdDateTime;
begin
  if (X.Kind = xikInteger) and (Y.Kind = xikInteger) and (X.Payload = nil) and (Y.Payload = nil) then
    Result := X.Bits = Y.Bits
  else if IsStringLike(X.Kind) and IsStringLike(Y.Kind) then
  begin
    if Plain then
      Result := X.Text = Y.Text
    else
      Result := StringsEqual(X.Text, Y.Text);
  end
  else
    Result := AtomicEqual40(FE.DistinctForm40(X, xclCodepoint), FE.DistinctForm40(Y, xclCodepoint));
  if Plain or not Result then
    Exit;
  if FAnnotations then
    Result := X.Kind = Y.Kind;
  if Result and FPrefixes and (X.Kind = xikQName) and (Y.Kind = xikQName) then
    Result := ItemQName(X).Prefix = ItemQName(Y).Prefix;
  if Result and FTimeZones and (X.Kind in DateKinds) and (Y.Kind in DateKinds) then
  begin
    D := ItemDateTime(X);
    E := ItemDateTime(Y);
    Result := (D.HasTimeZone = E.HasTimeZone) and (not D.HasTimeZone or (D.TimeZone = E.TimeZone));
  end;
end;

{ Whether the children of Node are in the scope of xml:space="preserve" }
function TDeepComparer.KeepsWhitespace(Tree: TLandrixXmlXPathTree; Node: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  while Node >= 0 do
  begin
    for I := Node + 1 to Node + Tree.AttributeCount[Node] do
      if (Tree.LocalNameUtf8(I) = 'space') and (Tree.NamespaceUriUtf8(I) = LandrixXmlNamespaceXml) then
      begin
        Result := Tree.ValueUtf8(I) = 'preserve';
        Exit;
      end;
    Node := Tree.Parent[Node];
  end;
end;

{ The significant children of the element or document Node. Text nodes
  that a comment or processing instruction left out separates are one
  item: the first of them, with Bits 1 and the whole text in Text. }
function TDeepComparer.Children(Node: Integer): TLandrixXmlXPathSequence;
var
  T: TLandrixXmlXPathTree;
  C, Base: Integer;
  Last: ^TLandrixXmlXPathItem;

  { drops the text item at the end if it is white space only }
  procedure EndText;
  var
    S: TLandrixXmlUtf8;
  begin
    if (FWhitespace = dwPreserve) or (Result.Count = 0) then
      Exit;
    if T.Kind[Result.Items[Result.Count - 1].Node - Base] <> xnkText then
      Exit;
    if Result.Items[Result.Count - 1].Bits = 1 then
      S := Result.Items[Result.Count - 1].Text
    else
      S := T.ValueUtf8(Result.Items[Result.Count - 1].Node - Base);
    if (NormalizeSpace(S) = '') and not KeepsWhitespace(T, Node - Base) then
      Dec(Result.Count);
  end;

begin
  Result := LandrixXmlXPathEmpty;
  T := FE.TreeOf(Node, Base);
  C := T.FirstChild(Node - Base);
  while C >= 0 do
  begin
    if (T.Kind[C] = xnkComment) and not FComments or
      (T.Kind[C] = xnkProcessingInstruction) and not FInstructions then
    begin
      C := T.NextSibling[C];
      Continue;
    end;
    if (T.Kind[C] = xnkText) and (Result.Count > 0) and
      (T.Kind[Result.Items[Result.Count - 1].Node - Base] = xnkText) then
    begin
      Last := @Result.Items[Result.Count - 1];
      if Last^.Bits = 0 then
        Last^.Text := T.ValueUtf8(Last^.Node - Base);
      Last^.Bits := 1;
      Last^.Text := Last^.Text + T.ValueUtf8(C);
    end
    else
    begin
      EndText;
      AppendNode(Result, Base + C);
    end;
    C := T.NextSibling[C];
  end;
  EndText;
end;

{ Whether the elements P and Q (in their trees, whose numbers begin at
  BaseX and BaseY) have equal attributes }
function TDeepComparer.AttributesEqual(TX: TLandrixXmlXPathTree; P, BaseX: Integer; TY: TLandrixXmlXPathTree;
  Q, BaseY: Integer): Boolean;
var
  X, Y: TLandrixXmlXPathItem;
  I, J: Integer;
begin
  Result := TX.AttributeCount[P] = TY.AttributeCount[Q];
  I := P + 1;
  while Result and (I <= P + TX.AttributeCount[P]) do
  begin
    Result := False;
    for J := Q + 1 to Q + TY.AttributeCount[Q] do
      if (TX.LocalNameUtf8(I) = TY.LocalNameUtf8(J)) and (TX.NamespaceUriUtf8(I) = TY.NamespaceUriUtf8(J)) then
      begin
        InitItem(X, xikNode);
        X.Node := BaseX + I;
        InitItem(Y, xikNode);
        Y.Node := BaseY + J;
        Result := ItemsEqual(X, Y, False);
        Break;
      end;
    Inc(I);
  end;
end;

{ Two nodes; for elements and documents their children are pushed }
function TDeepComparer.NodesEqual(const X, Y: TLandrixXmlXPathItem): Boolean;
var
  TX, TY: TLandrixXmlXPathTree;
  P, Q, BX, BY, I: Integer;
  S, T: TLandrixXmlUtf8;
  PrefixesX, UrisX, PrefixesY, UrisY: TLandrixXmlUtf8Array;
  ChildrenX, ChildrenY: TLandrixXmlXPathSequence;
  Kind: TDeepFrameKind;

  function ValueOf(const Item: TLandrixXmlXPathItem; Tree: TLandrixXmlXPathTree; Node: Integer): TLandrixXmlUtf8;
  begin
    if Item.Bits = 1 then
      Result := Item.Text
    else
      Result := Tree.ValueUtf8(Node);
  end;

begin
  if FE.IsNamespaceNode(X.Node) or FE.IsNamespaceNode(Y.Node) then
  begin
    Result := FE.IsNamespaceNode(X.Node) and FE.IsNamespaceNode(Y.Node) and
      (FE.NamespacePrefix(X.Node) = FE.NamespacePrefix(Y.Node)) and
      (FE.NamespaceUri(X.Node) = FE.NamespaceUri(Y.Node));
    Exit;
  end;
  TX := FE.TreeOf(X.Node, BX);
  TY := FE.TreeOf(Y.Node, BY);
  P := X.Node - BX;
  Q := Y.Node - BY;
  Result := TX.Kind[P] = TY.Kind[Q];
  if Result and FBaseUri then
  begin
    S := '';
    T := '';
    Result := NodeBaseUri(TX, P, S) = NodeBaseUri(TY, Q, T);
    Result := Result and (S = T);
  end;
  if Result and (TX.Kind[P] in [xnkElement, xnkAttribute, xnkProcessingInstruction]) then
    Result := (TX.LocalNameUtf8(P) = TY.LocalNameUtf8(Q)) and (TX.NamespaceUriUtf8(P) = TY.NamespaceUriUtf8(Q)) and
      (not FPrefixes or (TX.PrefixUtf8(P) = TY.PrefixUtf8(Q)));
  if not Result then
    Exit;
  if not (TX.Kind[P] in [xnkDocument, xnkElement]) then
  begin
    Result := StringsEqual(ValueOf(X, TX, P), ValueOf(Y, TY, Q));
    Exit;
  end;
  Kind := dfOrdered;
  if TX.Kind[P] = xnkElement then
  begin
    if FInScope then
    begin
      SortedNamespaces(TX, P, PrefixesX, UrisX);
      SortedNamespaces(TY, Q, PrefixesY, UrisY);
      Result := Length(PrefixesX) = Length(PrefixesY);
      I := 0;
      while Result and (I < Integer(Length(PrefixesX))) do
      begin
        Result := (PrefixesX[I] = PrefixesY[I]) and (UrisX[I] = UrisY[I]);
        Inc(I);
      end;
    end;
    Result := Result and AttributesEqual(TX, P, BX, TY, Q, BY);
    if not Result then
      Exit;
    for I := 0 to FUnordered.Count - 1 do
      if (ItemQName(FUnordered.Items[I]).LocalName = TX.LocalNameUtf8(P)) and
        (ItemQName(FUnordered.Items[I]).NamespaceUri = TX.NamespaceUriUtf8(P)) then
        Kind := dfPermutation;
  end;
  ChildrenX := Children(X.Node);
  ChildrenY := Children(Y.Node);
  Result := ChildrenX.Count = ChildrenY.Count;
  if Result and (ChildrenX.Count > 0) then
    PushItems(Kind, ChildrenX, ChildrenY, False);
end;

{ Two maps: the same keys; the pairs of values are pushed }
function TDeepComparer.MapsEqual(X, Y: TMapValue; Plain: Boolean): Boolean;
var
  KeysX, KeysY: TLandrixXmlXPathItems;
  ValuesX, ValuesY: TArrayMembers;
  PX, PY: TLandrixXmlXPathSequences;
  I, CountX, CountY: Integer;
  V: TLandrixXmlXPathSequence;
  Skip: Boolean;

  { the entries with a value, if only these count }
  function Significant(var Keys: TLandrixXmlXPathItems; var Values: TArrayMembers): Integer;
  var
    K: Integer;
  begin
    Result := 0;
    for K := 0 to Integer(High(Keys)) do
      if not Skip or (SharedSequence(Values[K]).Count > 0) then
      begin
        if Result < K then
        begin
          Keys[Result] := Keys[K];
          Values[Result] := Values[K];
        end;
        Inc(Result);
      end;
  end;

begin
  Result := False;
  Skip := FIgnoreEmpty and not Plain;
  if not Skip and (X.Count <> Y.Count) then
    Exit;
  X.GetEntries(KeysX, ValuesX);
  CountX := Significant(KeysX, ValuesX);
  if Skip or (FMapOrder and not Plain) then
  begin
    Y.GetEntries(KeysY, ValuesY);
    CountY := Significant(KeysY, ValuesY);
    if CountX <> CountY then
      Exit;
    if FMapOrder and not Plain then
      for I := 0 to CountX - 1 do
        if not AtomicEqual40(KeysX[I], KeysY[I]) then
          Exit;
  end;
  PX := nil;
  PY := nil;
  SetLength(PX, CountX);
  SetLength(PY, CountX);
  for I := 0 to CountX - 1 do
  begin
    if not Y.Get(KeysX[I], V) then
      Exit;
    PX[I] := SharedSequence(ValuesX[I]);
    PY[I] := V;
  end;
  Result := True;
  PushPairs(PX, PY, Plain, Pointer(X), Pointer(Y));
end;

function TDeepComparer.ArraysEqual(X, Y: TArrayValue; Plain: Boolean): Boolean;
var
  PX, PY: TLandrixXmlXPathSequences;
  I: Integer;
begin
  Result := X.Count = Y.Count;
  if not Result then
    Exit;
  PX := nil;
  PY := nil;
  SetLength(PX, X.Count);
  SetLength(PY, X.Count);
  for I := 0 to X.Count - 1 do
  begin
    PX[I] := ArrayMember(X, I);
    PY[I] := ArrayMember(Y, I);
  end;
  PushPairs(PX, PY, Plain, Pointer(X), Pointer(Y));
end;

{ Whether two parts of expressions are the same but for the names of the
  variables: these are slots, counted from BaseX and BaseY }
function TDeepComparer.CodeEqual(CX: TLandrixXmlXPathCode; X, BaseX: Integer; CY: TLandrixXmlXPathCode;
  Y, BaseY: Integer): Boolean;
var
  A, B: ^TLandrixXmlXPathAstNode;
  I: Integer;

  function SameType(const S, T: TLandrixXmlXPathSequenceType): Boolean;
  begin
    Result := (S.Declared = T.Declared) and
      (not S.Declared or ((LandrixXmlXPathSequenceTypeName(S) = LandrixXmlXPathSequenceTypeName(T)) and
      { the names are native strings, which may lack a character }
      SequenceSubtype(S, T) and SequenceSubtype(T, S)));
  end;

begin
  Result := (CX = CY) and (X = Y) and (BaseX = BaseY);
  if Result then
    Exit;
  A := @CX.NodeArray[X];
  B := @CY.NodeArray[Y];
  if (A^.Kind <> B^.Kind) or (Length(A^.Children) <> Length(B^.Children)) or
    (Length(A^.Predicates) <> Length(B^.Predicates)) or (Length(A^.Slots) <> Length(B^.Slots)) or
    (Length(A^.ParamTypes) <> Length(B^.ParamTypes)) or (A^.Arity <> B^.Arity) or (A^.Axis <> B^.Axis) or
    (A^.NodeTest <> B^.NodeTest) or (A^.NamespaceUri <> B^.NamespaceUri) or (A^.LocalName <> B^.LocalName) or
    (A^.RootStart <> B^.RootStart) or (A^.AtomicType <> B^.AtomicType) or (A^.AllowEmpty <> B^.AllowEmpty) then
    Exit;
  case A^.Kind of
    xakInlineFunction:
      if (A^.Op - BaseX <> B^.Op - BaseY) or (A^.Slot - BaseX <> B^.Slot - BaseY) then
        Exit;
    xakVariable:
      if A^.Slot - BaseX <> B^.Slot - BaseY then
        Exit;
    xakString:
      if A^.Text <> B^.Text then
        Exit;
    xakInteger, xakDecimal:
      if LandrixXmlDecimalCompare(A^.Decimal, B^.Decimal) <> 0 then
        Exit;
    xakDouble:
      if A^.DoubleValue.Bits <> B^.DoubleValue.Bits then
        Exit;
    xakStep:
      { a name in no namespace and one without a namespace select other JNodes }
      if (A^.Op <> B^.Op) or (A^.Text <> B^.Text) then
        Exit;
  else
    { the text of the others is for messages and names }
    if A^.Op <> B^.Op then
      Exit;
  end;
  for I := 0 to Integer(High(A^.Slots)) do
    if A^.Slots[I] - BaseX <> B^.Slots[I] - BaseY then
      Exit;
  if not SameType(A^.SequenceType, B^.SequenceType) then
    Exit;
  for I := 0 to Integer(High(A^.ParamTypes)) do
    if not SameType(A^.ParamTypes[I], B^.ParamTypes[I]) then
      Exit;
  for I := 0 to Integer(High(A^.Children)) do
    if not CodeEqual(CX, A^.Children[I], BaseX, CY, B^.Children[I], BaseY) then
      Exit;
  for I := 0 to Integer(High(A^.Predicates)) do
    if not CodeEqual(CX, A^.Predicates[I], BaseX, CY, B^.Predicates[I], BaseY) then
      Exit;
  Result := True;
end;

{ Whether two function items are recognizably equivalent (F&O 4.0 section
  1.9.1): the same built-in function in the same focus, the same user
  function, inline functions that differ only in the names of variables,
  partial applications of such functions, with equal captured values. The
  values are pushed as plain ones: compared without the options, nodes by
  their identity. }
function TDeepComparer.FunctionsEqual(F, G: TFunctionValue): Boolean;
var
  PX, PY: TLandrixXmlXPathSequences;
  A, B: ^TLandrixXmlXPathAstNode;
  I: Integer;

  procedure Add(const X, Y: TLandrixXmlXPathSequence);
  begin
    SetLength(PX, Length(PX) + 1);
    SetLength(PY, Length(PX));
    PX[Integer(High(PX))] := X;
    PY[Integer(High(PY))] := Y;
  end;

  function Focus(V: TFunctionValue): TLandrixXmlXPathSequence;
  begin
    Result := V.FocusItem;
    if (Result.Count = 0) and (V.FocusNode >= 0) then
      FE.NodeItemInto(V.FocusNode, Result);
  end;

  { the parts of the static context an expression may use }
  function SameContext: Boolean;
  begin
    Result := (F.Code = G.Code) or (F.Code <> nil) and (G.Code <> nil) and (F.Code.BaseUri = G.Code.BaseUri) and
      (F.Code.Collation = G.Code.Collation);
  end;

begin
  Result := False;
  if (F.Kind <> G.Kind) or (F.Arity <> G.Arity) or (F.ContextOwner <> G.ContextOwner) then
    Exit;
  PX := nil;
  PY := nil;
  case F.Kind of
    fkBuiltin:
      begin
        if (F.Id <> G.Id) or CollationArgument(F.Id, MaxInt) and not SameContext then
          Exit;
        if (F.Code <> nil) and (G.Code <> nil) and (F.Code.BaseUri <> G.Code.BaseUri) then
          Exit;
        if F.HasFocus then
          if F.Id = xfnLast then
            Result := F.FocusSize = G.FocusSize
          else if F.Id = xfnPosition then
            Result := F.FocusPosition = G.FocusPosition
          else
          begin
            Add(Focus(F), Focus(G));
            Result := True;
          end
        else
          Result := True;
      end;
    fkUser:
      begin
        Result := (F.Owner = G.Owner) and (F.DefSerial = G.DefSerial);
        if Result and F.HasFocus then
        begin
          Result := (F.FocusPosition = G.FocusPosition) and (F.FocusSize = G.FocusSize) and SameContext;
          Add(Focus(F), Focus(G));
        end;
      end;
    fkInline:
      begin
        A := @F.Code.NodeArray[F.Node];
        B := @G.Code.NodeArray[G.Node];
        if (F.Owner <> G.Owner) and ((xffVolatile in A^.FunctionFlags) or (xffVolatile in B^.FunctionFlags)) or
          not SameContext then
          Exit;
        if (Length(F.Captures) <> Length(G.Captures)) or (A^.Slot - A^.Op <> B^.Slot - B^.Op) or
          (A^.SequenceType.Declared <> B^.SequenceType.Declared) or A^.SequenceType.Declared and
          (LandrixXmlXPathSequenceTypeName(A^.SequenceType) <> LandrixXmlXPathSequenceTypeName(B^.SequenceType)) then
          Exit;
        for I := 0 to F.Arity - 1 do
          if (A^.ParamTypes[I].Declared <> B^.ParamTypes[I].Declared) or A^.ParamTypes[I].Declared and
            (LandrixXmlXPathSequenceTypeName(A^.ParamTypes[I]) <> LandrixXmlXPathSequenceTypeName(B^.ParamTypes[I])) then
            Exit;
        for I := 0 to Integer(High(A^.Slots)) do
          if A^.Slots[I] - A^.Op <> B^.Slots[I] - B^.Op then
            Exit;
        Result := CodeEqual(F.Code, A^.Children[Integer(High(A^.Children))], A^.Op,
          G.Code, B^.Children[Integer(High(B^.Children))], B^.Op);
        for I := 0 to Integer(High(F.Captures)) do
          Add(F.Captures[I], G.Captures[I]);
      end;
    fkCoerced:
      begin
        Result := LandrixXmlXPathSequenceTypeName(F.CoercedType) = LandrixXmlXPathSequenceTypeName(G.CoercedType);
        Add(SingleSeq(F.Target), SingleSeq(G.Target));
      end;
    fkPartial:
      begin
        if (Length(F.Captures) <> Length(G.Captures)) or (Length(F.Placeholders) <> Length(G.Placeholders)) then
          Exit;
        for I := 0 to Integer(High(F.Placeholders)) do
          if F.Placeholders[I] <> G.Placeholders[I] then
            Exit;
        Result := True;
        Add(SingleSeq(F.Target), SingleSeq(G.Target));
        for I := 0 to Integer(High(F.Captures)) do
          Add(F.Captures[I], G.Captures[I]);
      end;
    fkCsvGet:
      begin
        Result := True;
        Add(F.Captures[0], G.Captures[0]);
        Add(F.Captures[1], G.Captures[1]);
      end;
  else
    { fkRandom }
    Result := F.Node = G.Node;
    for I := 0 to 3 do
      if F.RandomState[I] <> G.RandomState[I] then
        Result := False;
  end;
  if Result and (Length(PX) > 0) then
    PushPairs(PX, PY, True, nil, nil);
end;

{ The item for the function items-equal: a text node of its own for text
  that was merged }
function TDeepComparer.RealItem(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
var
  T: TLandrixXmlXPathTree;
begin
  Result := Item;
  if (Item.Kind <> xikNode) or (Item.Bits = 0) then
    Exit;
  T := TLandrixXmlXPathTree.Create;
  try
    T.BeginBuild(False);
    T.BuildText(Item.Text);
    T.EndBuild;
  except
    T.Free;
    raise;
  end;
  InitItem(Result, xikNode);
  Result.Node := FE.KeepTree(T);
end;

{ Two items: False if they differ; True if they are equal or what is left
  to compare has been pushed }
function TDeepComparer.ItemsEqual(const X, Y: TLandrixXmlXPathItem; Plain: Boolean): Boolean;
var
  R: TLandrixXmlXPathSequence;
  PX, PY: TLandrixXmlXPathSequences;
  Own: Boolean;
begin
  PX := nil;
  PY := nil;
  Own := not Plain and (FCallback.Count > 0);
  if Own then
  begin
    R := FE.CallFunctionItem(FCallback.Items[0], [SingleSeq(RealItem(X)), SingleSeq(RealItem(Y))]);
    if R.Count > 0 then
    begin
      Result := ItemBoolean(R.Items[0]);
      Exit;
    end;
  end;
  if (X.Kind = xikNode) or (Y.Kind = xikNode) then
  begin
    if X.Kind <> Y.Kind then
      Result := False
    else if (X.Node = Y.Node) and (X.Bits = Y.Bits) and not Own then
      Result := True
    else if Plain then
      Result := False
    else
      Result := NodesEqual(X, Y);
    Exit;
  end;
  if (X.Kind = xikJNode) or (Y.Kind = xikJNode) then
  begin
    { the values only; captured ones are the same JNode }
    Result := X.Kind = Y.Kind;
    if not Result or (Pointer(ItemJNode(X)) = Pointer(ItemJNode(Y))) and not Own then
      Exit;
    Result := not Plain and (ItemJNode(X).Value.Count = ItemJNode(Y).Value.Count);
    if not Result then
      Exit;
    FE.CheckContainer(X);
    FE.CheckContainer(Y);
    SetLength(PX, 1);
    SetLength(PY, 1);
    PX[0] := ItemJNode(X).Value;
    PY[0] := ItemJNode(Y).Value;
    PushPairs(PX, PY, False, nil, nil);
    Exit;
  end;
  if (X.Kind in LandrixXmlXPathFunctionItemKinds) or (Y.Kind in LandrixXmlXPathFunctionItemKinds) then
  begin
    Result := X.Kind = Y.Kind;
    if not Result then
      Exit;
    if X.Kind = xikFunction then
    begin
      Result := (ItemFunction(X) = ItemFunction(Y)) or FunctionsEqual(ItemFunction(X), ItemFunction(Y));
      Exit;
    end;
    FE.CheckContainer(X);
    FE.CheckContainer(Y);
    if X.Kind = xikMap then
    begin
      if not Own and (ItemMap(X) = ItemMap(Y)) or FMemo[Plain].Found(Pointer(ItemMap(X)), Pointer(ItemMap(Y))) then
        Exit;
      Result := MapsEqual(ItemMap(X), ItemMap(Y), Plain);
      Exit;
    end;
    if not Own and (ItemArray(X) = ItemArray(Y)) or
      FMemo[Plain].Found(Pointer(ItemArray(X)), Pointer(ItemArray(Y))) then
      Exit;
    Result := ArraysEqual(ItemArray(X), ItemArray(Y), Plain);
    Exit;
  end;
  Result := AtomicItemsEqual(X, Y, Plain);
end;

{ The first difference ends the comparison, but where the order does not
  count the next item is tried }
function TDeepComparer.Compare(const A, B: TLandrixXmlXPathSequence; Ordered: Boolean): Boolean;
var
  Equal, Plain: Boolean;
  Kind: TDeepFrameKind;
  X, Y: TLandrixXmlXPathSequence;
  I, J, K, N: Integer;
begin
  Result := A.Count = B.Count;
  if not Result then
    Exit;
  FOrdered := Ordered;
  if Ordered then
    PushItems(dfOrdered, A, B, False)
  else
    PushItems(dfPermutation, A, B, False);
  Equal := True;
  while FTop >= 0 do
  begin
    Kind := FFrames[FTop].Kind;
    Plain := FFrames[FTop].Plain;
    if not Equal then
    begin
      if Kind in [dfPairs, dfOrdered] then
      begin
        Pop;
        Continue;
      end;
      FFrames[FTop].Waiting := False;
      Inc(FFrames[FTop].Tried);
    end;
    Equal := True;
    I := FFrames[FTop].Index;
    if Kind = dfPairs then
    begin
      if I = Integer(Length(FFrames[FTop].PX)) then
      begin
        if FFrames[FTop].MemoX <> nil then
          FMemo[Plain].Add(FFrames[FTop].MemoX, FFrames[FTop].MemoY);
        Pop;
        Continue;
      end;
      Inc(FFrames[FTop].Index);
      X := FFrames[FTop].PX[I];
      Y := FFrames[FTop].PY[I];
      Equal := X.Count = Y.Count;
      if Equal and (X.Count = 1) then
        Equal := ItemsEqual(X.Items[0], Y.Items[0], Plain)
      else if Equal and (X.Count > 1) then
        if FOrdered or Plain then
          PushItems(dfOrdered, X, Y, Plain)
        else
          PushItems(dfPermutation, X, Y, Plain);
      Continue;
    end;
    X := FFrames[FTop].X;
    Y := FFrames[FTop].Y;
    if Kind = dfOrdered then
    begin
      if I = X.Count then
        Pop
      else
      begin
        Inc(FFrames[FTop].Index);
        Equal := ItemsEqual(X.Items[I], Y.Items[I], Plain);
      end;
      Continue;
    end;
    if FFrames[FTop].Waiting then
    begin
      { the item tried is equal }
      J := FFrames[FTop].Other;
      FFrames[FTop].Taken[J] := True;
      FFrames[FTop].Waiting := False;
      FFrames[FTop].Near := J;
      FFrames[FTop].Tried := 0;
      Inc(I);
    end;
    FFrames[FTop].Index := I;
    if I = X.Count then
    begin
      Pop;
      Continue;
    end;
    N := Y.Count;
    K := FFrames[FTop].Tried;
    J := -1;
    while J < 0 do
    begin
      if K = N then
        Break;
      J := K;
      { 0, 1, -1, 2, -2 and so on from Near }
      if Odd(J) then
        J := (FFrames[FTop].Near + J div 2 + 1) mod N
      else
        J := (FFrames[FTop].Near + N - J div 2) mod N;
      if FFrames[FTop].Taken[J] then
      begin
        J := -1;
        Inc(K);
      end;
    end;
    FFrames[FTop].Tried := K;
    if J < 0 then
    begin
      { equal to none }
      Equal := False;
      Pop;
      Continue;
    end;
    FFrames[FTop].Other := J;
    FFrames[FTop].Waiting := True;
    Equal := ItemsEqual(X.Items[I], Y.Items[J], Plain);
  end;
  Result := Equal;
end;

{ fn:deep-equal in XPath 4.0; Options: empty, a collation or a map }
function TLandrixXmlXPathEvaluator.DeepEqual40(const A, B, Options: TLandrixXmlXPathSequence): Boolean;
const
  Name = 'deep-equal()';
var
  C: TDeepComparer;
  Ordered: Boolean;
begin
  C := TDeepComparer.Create(Self);
  try
    Ordered := True;
    if Options.Count > 0 then
      if Options.Items[0].Kind = xikMap then
        C.ReadOptions(Options.Items[0], Name, Ordered)
      else
        C.FColl := CollationOf(ConvertTo(Options, OptionStringType, Name, False).Items[0].Text, Name);
    Result := C.Compare(A, B, Ordered);
  finally
    C.Free;
  end;
end;

{ --- fn:round ------------------------------------------------------------------ }

{ The number Item rounded to Precision fraction digits; ModeName: one of
  the rounding modes of fn:round }
function TLandrixXmlXPathEvaluator.RoundItem40(const Item: TLandrixXmlXPathItem; Precision: Integer;
  const ModeName: TLandrixXmlUtf8): TLandrixXmlXPathItem;
var
  Mode: TLandrixXmlDecimalRounding;
  Negative, Mirrored: Boolean;
  Digits: Integer;
  D: TLandrixXmlDecimal;
  V: TLandrixXmlDouble;
begin
  if Item.Kind in [xikDouble, xikFloat] then
    Negative := LandrixXmlDoubleSignBit(ItemDouble(Item))
  else
    Negative := LandrixXmlDecimalSign(ItemDecimal(Item)) < 0;
  { the modes without a constant of their own round the number without its
    sign (Mirrored) }
  Mirrored := False;
  if ModeName = 'floor' then
    Mode := xdrFloor
  else if ModeName = 'ceiling' then
    Mode := xdrCeiling
  else if ModeName = 'toward-zero' then
    Mode := xdrDown
  else if ModeName = 'away-from-zero' then
  begin
    Mode := xdrCeiling;
    if Negative then
      Mode := xdrFloor;
  end
  else if ModeName = 'half-to-floor' then
  begin
    Mode := xdrHalfDown;
    Mirrored := Negative;
    if Negative then
      Mode := xdrHalfCeiling;
  end
  else if ModeName = 'half-toward-zero' then
    Mode := xdrHalfDown
  else if ModeName = 'half-away-from-zero' then
  begin
    Mode := xdrHalfCeiling;
    Mirrored := Negative;
  end
  else if ModeName = 'half-to-even' then
    Mode := xdrHalfEven
  else
    Mode := xdrHalfCeiling;
  { as fn:round: nothing is left of a float or double far before that }
  Digits := Precision;
  if Digits < -100000 then
    Digits := -100000;
  if Item.Kind in [xikDouble, xikFloat] then
  begin
    V := ItemDouble(Item);
    if Mirrored then
      V := LandrixXmlDoubleNegate(V);
    if Item.Kind = xikFloat then
      V := RoundFloat(V, Digits, Mode)
    else
      V := LandrixXmlDoubleRound(V, Digits, Mode);
    if Mirrored then
      V := LandrixXmlDoubleNegate(V);
    if Item.Kind = xikFloat then
      Result := FloatItem(V)
    else
      Result := DoubleItem(V);
    Exit;
  end;
  D := ItemDecimal(Item);
  if Mirrored then
    D := LandrixXmlDecimalNegate(D);
  D := LandrixXmlDecimalRound(D, Precision, Mode);
  if Mirrored then
    D := LandrixXmlDecimalNegate(D);
  if BasicKind(Item.Kind) = xikInteger then
    Result := DecimalKindItem(xikInteger, D)
  else
    Result := DecimalKindItem(xikDecimal, D);
end;

{ --- regular expressions --------------------------------------------------------- }

{ The number of the group of Re whose name stands in S from I, a "<", to
  the next ">"; I is then behind that. 0 if there is none. }
function NamedGroup40(Re: TLandrixXmlRegex; const S: TLandrixXmlUtf8; var I: Integer): Integer;
var
  First: Integer;
  Name: string;
begin
  First := I + 1;
  while (I <= Length(S)) and (S[I] <> '>') do
    Inc(I);
  Name := LandrixXmlUtf8ToString(Copy(S, First, I - First));
  Inc(I);
  Result := Re.GroupCount;
  if (I > Length(S) + 1) or (Name = '') then
    Result := 0;
  while (Result > 0) and (TRegexGroups(Re).GroupName(Result) <> Name) do
    Dec(Result);
end;

{ Whether the replacement string S of fn:replace has no lone "\" or "$" and
  only names of groups of Re }
function ReplacementValid40(const S: TLandrixXmlUtf8; Re: TLandrixXmlRegex): Boolean;
var
  I: Integer;
begin
  Result := False;
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '\' then
    begin
      if (I = Length(S)) or not (S[I + 1] in ['\', '$']) then
        Exit;
      Inc(I);
    end
    else if S[I] = '$' then
    begin
      if (I = Length(S)) or not (S[I + 1] in ['0'..'9', '<']) then
        Exit;
      Inc(I);
      if S[I] = '<' then
      begin
        if NamedGroup40(Re, S, I) = 0 then
          Exit;
        Continue;
      end;
    end;
    Inc(I);
  end;
  Result := True;
end;

{ fn:replace of S: Replacement is a string (Literal: as it is, the flag
  q) or a function. The matches are found before the first call: another
  use of the evaluator may release Re. }
function TLandrixXmlXPathEvaluator.Replace40(const S: TLandrixXmlUtf8; Re: TLandrixXmlRegex;
  const Replacement: TLandrixXmlXPathItem; Literal: Boolean): TLandrixXmlUtf8;
var
  Text, Found: TLandrixXmlCodePoints;
  Buffer: TLandrixXmlBuffer;
  M, Groups, Last: Integer;
  T: TLandrixXmlUtf8;
  Keys: TLandrixXmlXPathItems;

  function Part(At: Integer): TLandrixXmlUtf8;
  begin
    Result := '';
    if Found[At] >= 0 then
      Result := LandrixXmlCodePointsToUtf8(Text, Found[At], Found[At + 1]);
  end;

  function Computed: TLandrixXmlUtf8;
  var
    B: TMapBuilder;
    G: Integer;
    Map: TLandrixXmlXPathItem;
    R: TLandrixXmlXPathSequence;
  begin
    B := TMapBuilder.Create(Self);
    try
      for G := 1 to Groups do
        if Found[M + 2 * G] >= 0 then
          B.Add(Keys[G], SingleSeq(StringItem(xikUntypedAtomic, Part(M + 2 * G))), False);
      Map := B.Freeze;
    finally
      B.Free;
    end;
    R := CallFunctionItem(Replacement, [SingleSeq(StringItem(xikUntypedAtomic, Part(M))), SingleSeq(Map)]);
    Result := '';
    if R.Count > 0 then
      Result := StringOf(R.Items[0]);
  end;

  { T with the groups in the place of the variables }
  procedure AppendExpanded;
  var
    I, Group, Digit, Limit: Integer;
  begin
    Limit := Groups;
    if Limit < 9 then
      Limit := 9;
    I := 1;
    while I <= Length(T) do
    begin
      if T[I] = '\' then
      begin
        Buffer.AppendByte(Ord(T[I + 1]));
        Inc(I, 2);
      end
      else if T[I] = '$' then
      begin
        { a name, or the most digits that give the number of a group, or
          below 10 }
        Inc(I);
        Group := 0;
        if T[I] = '<' then
          Group := NamedGroup40(Re, T, I)
        else
        while (I <= Length(T)) and (T[I] in ['0'..'9']) do
        begin
          Digit := Ord(T[I]) - Ord('0');
          if Int64(Group) * 10 + Digit > Limit then
            Break;
          Group := Group * 10 + Digit;
          Inc(I);
        end;
        if Group <= Groups then
          Buffer.AppendUtf8(Part(M + 2 * Group));
      end
      else
      begin
        Buffer.AppendByte(Ord(T[I]));
        Inc(I);
      end;
    end;
  end;

begin
  T := '';
  if Replacement.Kind <> xikFunction then
  begin
    T := Replacement.Text;
    if not Literal and not ReplacementValid40(T, Re) then
      Fail('FORX0004', 'replace(): the replacement string "' + LandrixXmlEscapeForMessage(T, 60) + '" is not valid');
  end;
  Text := nil;
  Groups := Re.GroupCount;
  Keys := nil;
  if Replacement.Kind = xikFunction then
  begin
    SetLength(Keys, Groups + 1);
    for M := 1 to Groups do
      Keys[M] := GroupKey40(Re, M);
  end;
  Found := Re.Analyze(S, Text);
  Buffer := TLandrixXmlBuffer.Create;
  try
    Last := 0;
    M := 0;
    while M < Length(Found) do
    begin
      Buffer.AppendUtf8(LandrixXmlCodePointsToUtf8(Text, Last, Found[M]));
      if Replacement.Kind = xikFunction then
        Buffer.AppendUtf8(Computed)
      else if Literal then
        Buffer.AppendUtf8(T)
      else
        AppendExpanded;
      Last := Found[M + 1];
      Inc(M, 2 * (Groups + 1));
    end;
    Buffer.AppendUtf8(LandrixXmlCodePointsToUtf8(Text, Last, Integer(Length(Text))));
    Result := Buffer.AsUtf8;
  finally
    Buffer.Free;
  end;
end;

{ fn:tokenize of S, which is not empty: what is between the matches and
  the two ends; a zero-length match at an end is that end }
function TLandrixXmlXPathEvaluator.Tokenize40(const S: TLandrixXmlUtf8; Re: TLandrixXmlRegex): TLandrixXmlXPathSequence;
var
  Text, Found: TLandrixXmlCodePoints;
  M, Last: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  Text := nil;
  Found := Re.Analyze(S, Text);
  Last := 0;
  M := 0;
  while M < Length(Found) do
  begin
    if Found[M + 1] > 0 then
      LandrixXmlXPathAppend(Result, StringItem(xikString, LandrixXmlCodePointsToUtf8(Text, Last, Found[M])));
    Last := Found[M + 1];
    Inc(M, 2 * (Re.GroupCount + 1));
  end;
  M := Integer(Length(Found)) - 2 * (Re.GroupCount + 1);
  if (M < 0) or (Found[M] < Length(Text)) then
    LandrixXmlXPathAppend(Result, StringItem(xikString, LandrixXmlCodePointsToUtf8(Text, Last,
      Integer(Length(Text)))));
end;

{ fn:regex: a compiled-regex-record of the pattern, the flags and the
  functions that use them, each a partial application of a function of
  XPath: its first argument, and that of replace that is replaced with, are
  open }
function TLandrixXmlXPathEvaluator.Regex40(const Pattern: TLandrixXmlUtf8;
  const FlagsArg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
const
  { the first field that is a function }
  First = 2;
var
  I, J, Number, Arity: Integer;
  Node: TLandrixXmlXPathAstNode;
  Bound: TMapBuilder;
  Fields: TLandrixXmlXPathSequences;
  Types, T: TLandrixXmlXPathSequenceType;
  F: TFunctionValue;
  Name: TLandrixXmlUtf8;
  Flags: TLandrixXmlUtf8;
begin
  Flags := '';
  if FlagsArg.Count > 0 then
    Flags := FlagsArg.Items[0].Text;
  { a wrong pattern or flag is an error now }
  Regex(Pattern, Flags);
  Number := RecordNumber('compiled-regex-record');
  Types := RecordFields(Number);
  Fields := nil;
  SetLength(Fields, LandrixXmlXPathTypePartCount(Types) div 2);
  Fields[0] := LandrixXmlXPathStringItem(Pattern);
  Fields[1] := LandrixXmlXPathStringItem(Flags);
  Bound := TMapBuilder.Create(Self);
  try
    for I := First to Integer(High(Fields)) do
    begin
      { a field has the name of the function, which also takes the pattern and
        the flags }
      Name := RecordFieldName(Types, I);
      T := RecordFieldType(Types, I);
      Arity := LandrixXmlXPathTypePartCount(T) + 1;
      if not FExpr.LookupFunction(LandrixXmlXPathFunctionNamespace, Name, 'fn', Arity, Node) then
        Fail('XPST0017', 'unknown function ' + LandrixXmlUtf8ToString(Name) + '#' + IntToStr(Arity));
      Bound.Add(IntegerItemOf(2), LandrixXmlXPathStringItem(Pattern), False);
      Bound.Add(IntegerItemOf(Arity), LandrixXmlXPathStringItem(Flags), False);
      Fields[I] := PartialApply40(FunctionRefItem(Node, -1, 0, 0, LandrixXmlXPathEmpty), Bound.Freeze);
      { its signature is that of the field: one string, never the empty
        sequence }
      F := ItemFunction(Fields[I].Items[0]);
      for J := 0 to F.Arity - 1 do
        F.Signature.Params[J] := LandrixXmlXPathTypePart(T, J);
      F.Signature.ResultType := LandrixXmlXPathTypePart(T, F.Arity);
    end;
    Result := SingleSeq(MakeRecord40(Number, Fields));
  finally
    Bound.Free;
  end;
end;

{ --- fn:path -------------------------------------------------------------------- }

{ fn:path of Node with the map Options }
function TLandrixXmlXPathEvaluator.Path40(Node: Integer; const Options: TLandrixXmlXPathItem): TLandrixXmlUtf8;
const
  Name = 'path()';
  FunctionUri = LandrixXmlXPathFunctionNamespace;
var
  Fields: TLandrixXmlXPathSequences;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  Lexical, Indexes, Found: Boolean;
  Origin, Place, Base, N, Count, I: Integer;
  Steps: array of Integer;
  T: TLandrixXmlXPathTree;

  function BooleanField(K: Integer; Default: Boolean): Boolean;
  begin
    Result := Default;
    if Fields[K].Count > 0 then
      Result := ItemBoolean(ConvertTo(Fields[K], ParsedType('xs:boolean'), Name, False).Items[0]);
  end;

  { the prefix (from the option namespaces) and a colon before Local; Q
    and the URI in braces without one; an attribute has no default
    namespace }
  function QualifiedName(const Uri, Local: TLandrixXmlUtf8; Attribute: Boolean): TLandrixXmlUtf8;
  var
    K: Integer;
    HasDefault, IsDefault: Boolean;
  begin
    Result := Local;
    if Attribute and (Uri = '') then
      Exit;
    HasDefault := False;
    IsDefault := False;
    for K := 0 to Integer(High(Keys)) do
      if StringOf(SharedSequence(Values[K]).Items[0]) = Uri then
      begin
        if Keys[K].Text <> '' then
        begin
          Result := Keys[K].Text + ':' + Local;
          Exit;
        end;
        IsDefault := not Attribute;
      end
      else if Keys[K].Text = '' then
        HasDefault := True;
    if IsDefault then
      Exit;
    if (Uri = '') and not HasDefault and (Fields[2].Count > 0) then
      Exit;
    Result := 'Q' + AnsiChar(123) + Uri + AnsiChar(125) + Local;
  end;

  { the name of a function of the path }
  function FunctionStep(const Local: TLandrixXmlUtf8): TLandrixXmlUtf8;
  begin
    if Lexical then
      Result := 'fn:' + Local
    else if Fields[2].Count > 0 then
      Result := QualifiedName(FunctionUri, Local, False)
    else
      Result := 'Q' + AnsiChar(123) + FunctionUri + AnsiChar(125) + Local;
    Result := Result + '()';
  end;

  function Step(P: Integer): TLandrixXmlUtf8;
  var
    C, Position: Integer;
  begin
    if T.Kind[P] = xnkAttribute then
    begin
      if Lexical then
        Result := '@' + T.NameUtf8(P)
      else
        Result := '@' + QualifiedName(T.NamespaceUriUtf8(P), T.LocalNameUtf8(P), True);
      Exit;
    end;
    case T.Kind[P] of
      xnkElement:
        if Lexical then
          Result := T.NameUtf8(P)
        else
          Result := QualifiedName(T.NamespaceUriUtf8(P), T.LocalNameUtf8(P), False);
      xnkText:
        Result := 'text()';
      xnkComment:
        Result := 'comment()';
    else
      Result := 'processing-instruction(' + T.LocalNameUtf8(P) + ')';
    end;
    if not Indexes then
      Exit;
    Position := 1;
    C := T.FirstChild(T.Parent[P]);
    while C <> P do
    begin
      if (T.Kind[C] = T.Kind[P]) and (T.ExpandedName[C] = T.ExpandedName[P]) then
        Inc(Position);
      C := T.NextSibling[C];
    end;
    Result := Result + '[' + LandrixXmlStringToUtf8(IntToStr(Position)) + ']';
  end;

begin
  ReadRecord40(Options, ['origin', '!lexical', 'namespaces', '!indexes'], Name, Fields);
  Origin := -1;
  if Fields[0].Count > 0 then
  begin
    Fields[0] := ConvertTo(Fields[0], ParsedType('node()'), Name, False);
    if Fields[0].Items[0].Kind = xikJNode then
      Fail('FOPA0001', Name + ': the origin is not an ancestor of the node');
    Origin := Fields[0].Items[0].Node;
  end;
  Lexical := BooleanField(1, False);
  Indexes := BooleanField(3, True);
  Keys := nil;
  Values := nil;
  if Fields[2].Count > 0 then
  begin
    Fields[2] := ConvertTo(Fields[2], ParsedType('map(xs:string, xs:anyURI)'), Name, False);
    ItemMap(Fields[2].Items[0]).GetEntries(Keys, Values);
  end;
  { the steps, from the node up to the origin or the root }
  Steps := nil;
  Count := 0;
  Found := False;
  Place := NodePlace(Node);
  Result := '';
  if IsNamespaceNode(Place) then
  begin
    { without a parent }
    if Origin >= 0 then
      Fail('FOPA0001', Name + ': the origin is not an ancestor of the node');
    Result := FunctionStep('root');
    Exit;
  end;
  T := TreeOf(Place, Base);
  N := Place - Base;
  { the parent of a namespace node counts as an ancestor }
  if (Origin >= 0) and IsNamespaceNode(Node) and (Origin = Place) then
    Found := True;
  while not Found and (T.Parent[N] >= 0) do
  begin
    if Count = Integer(Length(Steps)) then
      SetLength(Steps, 2 * Count + 16);
    Steps[Count] := N;
    Inc(Count);
    N := T.Parent[N];
    Found := Origin = Base + N;
  end;
  if (Origin >= 0) and not Found then
    Fail('FOPA0001', Name + ': the origin is not an ancestor of the node');
  if (Origin < 0) and (T.Kind[N] <> xnkDocument) then
    Result := FunctionStep('root');
  for I := Count - 1 downto 0 do
  begin
    if (Origin < 0) or (I < Count - 1) then
      Result := Result + '/';
    Result := Result + Step(Steps[I]);
  end;
  if IsNamespaceNode(Node) then
  begin
    if (Origin < 0) or (Count > 0) then
      Result := Result + '/';
    if NamespacePrefix(Node) <> '' then
      Result := Result + 'namespace::' + NamespacePrefix(Node)
    else
      Result := Result + 'namespace::*[' + FunctionStep('local-name') + ' = ""]';
  end
  else if Result = '' then
    Result := '/';
end;

{ --- fn:format-number: the options ------------------------------------------ }

{ The options of format-number() in Item set in the decimal format DF (nil:
  none), the result the name of the format they are for (empty: the
  unnamed one) }
function TLandrixXmlXPathEvaluator.NumberFormat40(const Item: TLandrixXmlXPathItem; DF: TObject;
  const Name: string): TLandrixXmlXPathSequence;
const
  Names: array[0..11] of string = ('format-name', '!decimal-separator', '!grouping-separator',
    '!exponent-separator', '!infinity', '!minus-sign', '!NaN', '!percent', '!per-mille', '!zero-digit',
    '!digit', '!pattern-separator');
var
  Fields: TLandrixXmlXPathSequences;
  Text: TLandrixXmlUtf8;
  I: Integer;
begin
  ReadRecord40(Item, Names, Name, Fields);
  Result := Fields[0];
  if DF = nil then
    Exit;
  for I := 1 to Integer(High(Fields)) do
    if Fields[I].Count > 0 then
    begin
      Text := ConvertTo(Fields[I], OptionStringType, Name, False).Items[0].Text;
      if not TXPathDecimalFormat(DF).SetOption(LandrixXmlStringToUtf8(Copy(Names[I], 2, MaxInt)), Text) then
        Fail('FODF1290', Name + ': the option ' + Copy(Names[I], 2, MaxInt) + ' cannot be "' +
          LandrixXmlEscapeForMessage(Text, 60) + '"');
    end;
  if not TXPathDecimalFormat(DF).Distinct then
    Fail('FODF1290', Name + ': the options give one character two meanings in the picture');
end;

{ --- fn:substring and fn:subsequence: the positions -------------------------- }

{ The whole number V (NaN: False) in the Integer range }
function PositionBound(const V: TLandrixXmlXPathItem; out Value: Integer): Boolean;
var
  D: TLandrixXmlDecimal;
  N: Int64;
  Negative: Boolean;
begin
  Result := True;
  D := LandrixXmlDecimalZero;
  if V.Kind in [xikDouble, xikFloat] then
  begin
    Value := 0;
    Result := not LandrixXmlDoubleIsNaN(ItemDouble(V));
    if not Result then
      Exit;
    Negative := LandrixXmlDoubleSignBit(ItemDouble(V));
    if LandrixXmlDoubleIsInfinite(ItemDouble(V)) then
      N := High(Int64)
    else
    begin
      N := 0;
      D := LandrixXmlDoubleToDecimal(ItemDouble(V));
    end;
  end
  else
  begin
    D := ItemDecimal(V);
    Negative := LandrixXmlDecimalSign(D) < 0;
    N := 0;
  end;
  if (N <> 0) or not LandrixXmlDecimalTryToInt64(D, N) or (N > High(Integer)) or (N < -High(Integer)) then
  begin
    if Negative then
      N := -High(Integer)
    else
      N := High(Integer);
  end;
  Value := Integer(N);
end;

{ The positions First to Last from 1 to Count that substring() and
  subsequence() take: from round(Start) on and, with a Length, before
  round(Start) + round(Length), calculated in the types of the numbers;
  False if there is none }
function TLandrixXmlXPathEvaluator.Positions40(const Start, Length: TLandrixXmlXPathItem; HasLength: Boolean;
  Count: Integer; out First, Last: Integer): Boolean;
var
  From: TLandrixXmlXPathItem;
begin
  Last := Count;
  From := RoundItem40(Start, 0, 'half-to-ceiling');
  Result := PositionBound(From, First);
  if Result and HasLength then
  begin
    Result := PositionBound(Arithmetic(From, RoundItem40(Length, 0, 'half-to-ceiling'), xpaAdd, False, 0), Last);
    Dec(Last);
  end;
  if First < 1 then
    First := 1;
  if Last > Count then
    Last := Count;
  Result := Result and (First <= Last);
end;
