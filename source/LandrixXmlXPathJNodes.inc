{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the JNodes of XPath 4.0, the nodes of the
  tree that a map or an array is, their order and axes. Included in the implementation section. }

{ fn:jtree: the root of a new tree for Value }
function TLandrixXmlXPathEvaluator.JTree(const Value: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
var
  J: TJNodeValue;
begin
  J := TJNodeValue.Create;
  InitItem(Result, xikJNode);
  Result.Payload := J;
  InitItem(J.FKey, xikNone);
  J.FValue := SharedSequence(Value);
  J.FOwner := FIdentity;
  MergeOwners(J.FValue, Self, J.FOwner, J.FContextOwner);
  Inc(FJTreeCount);
  J.FTreeNumber := FJTreeCount;
end;

{ S with every JNode replaced by its value, also JNodes in that (not those
  in maps and arrays); S itself if it has none. Without recursion. }
function TLandrixXmlXPathEvaluator.JValues(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Stack: TLandrixXmlXPathSequences;
  Next: array of Integer;
  Top, I: Integer;
  Collected: TLandrixXmlXPathSequence;
begin
  if not HasJNode(S) then
  begin
    Result := S;
    Exit;
  end;
  Collected := LandrixXmlXPathEmpty;
  Stack := nil;
  Next := nil;
  SetLength(Stack, 8);
  SetLength(Next, 8);
  Stack[0] := S;
  Next[0] := 0;
  Top := 0;
  while Top >= 0 do
  begin
    I := Next[Top];
    if I >= Stack[Top].Count then
    begin
      Stack[Top] := LandrixXmlXPathEmpty;
      Dec(Top);
      Continue;
    end;
    Next[Top] := I + 1;
    if Stack[Top].Items[I].Kind <> xikJNode then
    begin
      LandrixXmlXPathAppend(Collected, Stack[Top].Items[I]);
      Continue;
    end;
    CheckContainer(Stack[Top].Items[I]);
    if Top = Integer(High(Stack)) then
    begin
      SetLength(Stack, 2 * Length(Stack));
      SetLength(Next, Length(Stack));
    end;
    Stack[Top + 1] := ItemJNode(Stack[Top].Items[I]).Value;
    Next[Top + 1] := 0;
    Inc(Top);
  end;
  Result := Collected;
end;

{ The JNode Item matches the type T, jnode(...) (section 3.2.12) }
function TLandrixXmlXPathEvaluator.JNodeMatches(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType): Boolean;
var
  J: TJNodeValue;
  Test: TLandrixXmlXPathSequenceType;
  KeyClass: AnsiChar;
  Form: TLandrixXmlUtf8;
begin
  Result := True;
  if T.Parts = nil then
    Exit;
  CheckContainer(Item);
  J := ItemJNode(Item);
  Test := LandrixXmlXPathTypePart(T, 0);
  if Test.Kind = xtkEmpty then
    { a JNode without a parent }
    Result := J.FParent = nil
  else if Test.Kind <> xtkAnyItem then
  begin
    Result := J.FKey.Kind <> xikNone;
    if not Result then
      Exit;
    KeyForm(J.FKey, True, KeyClass, Form);
    if Test.Kind = xtkEnum then
      Result := (KeyClass = 's') and (Form = Test.LocalName)
    else if Test.AtomicType = xikDecimal then
      Result := (KeyClass = 'n') and (Form = Test.LocalName)
    else if Test.AtomicType = xikBoolean then
      Result := (KeyClass = 'b') and ((Form = '1') = (Test.LocalName = 'true'))
    else
      Result := (KeyClass = 'q') and (ItemQName(J.FKey).NamespaceUri = Test.NamespaceUri) and
        (ItemQName(J.FKey).LocalName = Test.LocalName);
  end;
  if Result and (LandrixXmlXPathTypePartCount(T) > 1) then
    Result := SequenceMatches(J.Value, LandrixXmlXPathTypePart(T, 1));
end;

{ fn:string of a JNode: that of its value }
function TLandrixXmlXPathEvaluator.JNodeString(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
var
  It: TLandrixXmlXPathItem;
begin
  It := Item;
  CheckContainer(It);
  while (It.Kind = xikJNode) and (ItemJNode(It).Value.Count = 1) do
    It := ItemJNode(It).Value.Items[0];
  Result := '';
  if It.Kind <> xikJNode then
    Result := StringOf(It)
  else if ItemJNode(It).Value.Count > 0 then
    FailJNodeString(ItemJNode(It).Value.Count);
end;

{ The atomized value of a JNode appended to Output. One in an array in the
  value of another one is a level of MaxDepth. }
procedure TLandrixXmlXPathEvaluator.AtomizeJNode(const Item: TLandrixXmlXPathItem;
  var Output: TLandrixXmlXPathSequence);
var
  Values: TLandrixXmlXPathSequence;
  I: Integer;
begin
  CheckContainer(Item);
  Values := ItemJNode(Item).Value;
  { atomic values, as in a list of codes, are ready }
  I := 0;
  while (I < Values.Count) and not (Values.Items[I].Kind in LandrixXmlXPathNonAtomicKinds) do
    Inc(I);
  if I = Values.Count then
  begin
    AppendAll(Output, Values);
    Exit;
  end;
  Values := JValues(Values);
  if FDepth >= FMaxDepth then
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'JNodes atomized that are nested ' +
      'deeper than ' + IntToStr(FMaxDepth), 0, 0);
  EnterUser(@Values);
  Inc(FDepth);
  try
    AppendAll(Output, Atomize(Values));
  finally
    Dec(FDepth);
  end;
end;

{ The coercion rule of a JNode that is not of the type T (section 3.4.2):
  each item of its value is converted }
procedure TLandrixXmlXPathEvaluator.CoerceJNode(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType; const Name: string; var Output: TLandrixXmlXPathSequence);
var
  Values: TLandrixXmlXPathSequence;
  I: Integer;
begin
  CheckContainer(Item);
  Values := ItemJNode(Item).Value;
  if FDepth >= FMaxDepth then
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'JNodes converted that are nested ' +
      'deeper than ' + IntToStr(FMaxDepth), 0, 0);
  EnterUser(@Values);
  Inc(FDepth);
  try
    for I := 0 to Values.Count - 1 do
      CoerceItem(Values.Items[I], T, Name, Output);
  finally
    Dec(FDepth);
  end;
end;

{ --- identity and order of JNodes --------------------------------------- }

function JParent(J: TJNodeValue): TJNodeValue;
begin
  Result := nil;
  if J.FParent <> nil then
    Result := TJNodeValue(J.FParent.Instance);
end;

{ The document order of two JNodes, 0 if they are the same one: two are if
  their trees are and the places on the way to the root (section 6.2 of the
  data model; the JNodes of a tree are made anew each time an axis reaches
  them) }
function CompareJNodes(A, B: TJNodeValue): Integer;
var
  Depth: Integer;
begin
  Result := 0;
  if A = B then
    Exit;
  if A.FTreeNumber <> B.FTreeNumber then
  begin
    if A.FTreeNumber < B.FTreeNumber then
      Result := -1
    else
      Result := 1;
    Exit;
  end;
  Depth := A.FDepth - B.FDepth;
  while A.FDepth > B.FDepth do
    A := JParent(A);
  while B.FDepth > A.FDepth do
    B := JParent(B);
  { the difference nearest to the root counts }
  while (A <> B) and (A.FDepth > 0) do
  begin
    if A.FItemAxis <> B.FItemAxis then
    begin
      { a JNode of the item axis is before the children }
      if A.FItemAxis then
        Result := -1
      else
        Result := 1;
    end
    else if A.FPlace < B.FPlace then
      Result := -1
    else if A.FPlace > B.FPlace then
      Result := 1;
    A := JParent(A);
    B := JParent(B);
  end;
  { one is in the other: the ancestor is first }
  if Result = 0 then
    Result := Depth;
end;

{ the order of two nodes, JNodes after the others; 0 for the same one }
function TLandrixXmlXPathEvaluator.CompareGNodes(const A, B: TLandrixXmlXPathItem): Integer;
begin
  if A.Kind = xikJNode then
  begin
    if B.Kind = xikJNode then
      Result := CompareJNodes(ItemJNode(A), ItemJNode(B))
    else
      Result := 1;
  end
  else if B.Kind = xikJNode then
    Result := -1
  else
    Result := CompareNodes(A.Node, B.Node);
end;

const
  LandrixXmlReverseAxes = [xaxParent, xaxAncestor, xaxAncestorOrSelf, xaxPreceding, xaxPrecedingOrSelf,
    xaxPrecedingSibling, xaxPrecedingSiblingOrSelf];

{ the items of S, which no other sequence shares, in the opposite order }
procedure TurnRound(var S: TLandrixXmlXPathSequence);
var
  I: Integer;
  T: TLandrixXmlXPathItem;
begin
  for I := 0 to S.Count div 2 - 1 do
  begin
    T := S.Items[I];
    S.Items[I] := S.Items[S.Count - 1 - I];
    S.Items[S.Count - 1 - I] := T;
  end;
end;

{ JNodes, a list no other sequence shares, in document order without
  duplicates }
procedure SortJNodes(var S: TLandrixXmlXPathSequence);
var
  From, Into, Swap: TLandrixXmlXPathItems;
  Width, Low1, Low2, High1, High2, K, I, Order: Integer;
  Up, Down: Boolean;
begin
  From := nil;
  Swap := nil;
  Up := True;
  Down := True;
  I := 1;
  while (I < S.Count) and (Up or Down) do
  begin
    Order := CompareJNodes(ItemJNode(S.Items[I - 1]), ItemJNode(S.Items[I]));
    if Order >= 0 then
      Up := False;
    if Order <= 0 then
      Down := False;
    Inc(I);
  end;
  if Up then
    Exit;
  if Down then
  begin
    { a reverse axis, nearest first }
    TurnRound(S);
    Exit;
  end;
  { merge sort }
  From := S.Items;
  Into := nil;
  SetLength(Into, S.Count);
  Width := 1;
  while Width < S.Count do
  begin
    K := 0;
    Low1 := 0;
    while Low1 < S.Count do
    begin
      High1 := S.Count;
      if S.Count - Low1 > Width then
        High1 := Low1 + Width;
      Low2 := High1;
      High2 := S.Count;
      if S.Count - Low2 > Width then
        High2 := Low2 + Width;
      while (Low1 < High1) or (Low2 < High2) do
      begin
        if (Low2 >= High2) or (Low1 < High1) and
          (CompareJNodes(ItemJNode(From[Low1]), ItemJNode(From[Low2])) <= 0) then
        begin
          Into[K] := From[Low1];
          Inc(Low1);
        end
        else
        begin
          Into[K] := From[Low2];
          Inc(Low2);
        end;
        Inc(K);
      end;
      Low1 := High2;
    end;
    Swap := From;
    From := Into;
    Into := Swap;
    if Width > S.Count div 2 then
      Width := S.Count
    else
      Width := 2 * Width;
  end;
  { the duplicates are next to each other }
  K := 1;
  for I := 1 to S.Count - 1 do
    if CompareJNodes(ItemJNode(From[K - 1]), ItemJNode(From[I])) <> 0 then
    begin
      if K < I then
        From[K] := From[I];
      Inc(K);
    end;
  S.Items := From;
  S.Count := K;
end;

{ SortNodes for nodes and JNodes: the JNodes after the nodes }
procedure TLandrixXmlXPathEvaluator.SortGNodes(var S: TLandrixXmlXPathSequence);
var
  Nodes, JNodes: TLandrixXmlXPathSequence;
  I: Integer;
begin
  if not HasJNode(S) then
  begin
    SortNodes(S);
    Exit;
  end;
  Nodes := LandrixXmlXPathEmpty;
  JNodes := LandrixXmlXPathEmpty;
  for I := 0 to S.Count - 1 do
    if S.Items[I].Kind = xikJNode then
      LandrixXmlXPathAppend(JNodes, S.Items[I])
    else
      LandrixXmlXPathAppend(Nodes, S.Items[I]);
  SortNodes(Nodes);
  for I := 0 to JNodes.Count - 1 do
    CheckContainer(JNodes.Items[I]);
  SortJNodes(JNodes);
  if Nodes.Count = 0 then
    S := JNodes
  else
  begin
    AppendAll(Nodes, JNodes);
    S := Nodes;
  end;
end;

{ --- axes --------------------------------------------------------------- }

{ the JNode of the entry, member or item Key of the JNode Parent }
function ChildJNode(const Parent, Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
  Place: Int64): TLandrixXmlXPathItem;
var
  J, P: TJNodeValue;
begin
  P := ItemJNode(Parent);
  J := TJNodeValue.Create;
  InitItem(Result, xikJNode);
  Result.Payload := J;
  J.FParent := Parent.Payload;
  J.FKey := Key;
  J.FValue := Value;
  J.FPlace := Place;
  J.FDepth := P.FDepth + 1;
  J.FTreeNumber := P.FTreeNumber;
  J.FOwner := P.FOwner;
  J.FContextOwner := P.FContextOwner;
end;

type
  { the children of a JNode, made one by one (ChildAt) }
  TJChildren = record
    Parent: TLandrixXmlXPathItem;
    Count: Integer;
    { one of the three: the entries of a map, the members of an array, the
      items of a sequence of several }
    Entries: TMapEntries;
    Members: TArrayValue;
    IsMap: Boolean;
  end;

{ the children of the JNode Item; Keep: the entries of a large map, which
  have to be sorted, stay with it for the next time }
function OpenChildren(const Item: TLandrixXmlXPathItem; Keep: Boolean): TJChildren;
var
  J: TJNodeValue;
begin
  Result.Parent := Item;
  Result.Count := 0;
  Result.Entries := nil;
  Result.Members := nil;
  Result.IsMap := False;
  J := ItemJNode(Item);
  if J.FValue.Count > 1 then
    Result.Count := J.FValue.Count
  else if J.FValue.Count = 0 then
    Exit
  else if J.FValue.Items[0].Kind = xikMap then
  begin
    Result.IsMap := True;
    if J.FEntries <> nil then
      Result.Entries := J.FEntries
    else
      Result.Entries := ItemMap(J.FValue.Items[0]).Ordered;
    if Keep then
      J.FEntries := Result.Entries;
    Result.Count := Integer(Length(Result.Entries));
  end
  else if J.FValue.Items[0].Kind = xikArray then
  begin
    Result.Members := ItemArray(J.FValue.Items[0]);
    Result.Count := Result.Members.Count;
  end;
end;

{ the child Index, from 0 }
function ChildAt(const C: TJChildren; Index: Integer): TLandrixXmlXPathItem;
var
  Place: Int64;
begin
  Place := Index;
  Inc(Place);
  if C.IsMap then
    Result := ChildJNode(C.Parent, C.Entries[Index].Key, C.Entries[Index].Value, C.Entries[Index].Ordinal)
  else if C.Members <> nil then
    Result := ChildJNode(C.Parent, IntegerItemOf(Place), C.Members.Get(Index), Place)
  else
    Result := ChildJNode(C.Parent, IntegerItemOf(Place), SingleSeq(ItemJNode(C.Parent).FValue.Items[Index]), Place);
end;

{ the Index of the child at Place }
function ChildIndex(const C: TJChildren; Place: Int64): Integer;
var
  Low, High, Middle: Integer;
begin
  if not C.IsMap then
  begin
    Result := Integer(Place) - 1;
    Exit;
  end;
  Low := 0;
  High := C.Count - 1;
  while Low < High do
  begin
    Middle := (Low + High) div 2;
    if C.Entries[Middle].Ordinal < Place then
      Low := Middle + 1
    else
      High := Middle;
  end;
  Result := Low;
end;

{ the child of the JNode Item whose key has the class and form (KeyForm)
  given, if there is one }
procedure JChildByKey(const Item: TLandrixXmlXPathItem; KeyClass: AnsiChar; const Form: TLandrixXmlUtf8;
  var Output: TLandrixXmlXPathSequence);
var
  Value, Found: TLandrixXmlXPathSequence;
  Entry: PMapEntry;
  Place: Int64;
  Number: TLandrixXmlDecimal;
begin
  Value := ItemJNode(Item).Value;
  if Value.Count = 0 then
    Exit;
  if (Value.Count = 1) and (Value.Items[0].Kind = xikMap) then
  begin
    Entry := ItemMap(Value.Items[0]).FindEntry(KeyClass, Form, FormHash(KeyClass, Form));
    if Entry <> nil then
      LandrixXmlXPathAppend(Output, ChildJNode(Item, Entry^.Key, Entry^.Value, Entry^.Ordinal));
    Exit;
  end;
  { a position }
  if (KeyClass <> 'n') or not LandrixXmlTryParseDecimal(Form, Number) or not LandrixXmlDecimalIsInteger(Number) or
    not LandrixXmlDecimalTryToInt64(Number, Place) or (Place < 1) then
    Exit;
  if Value.Count > 1 then
  begin
    if Place > Value.Count then
      Exit;
    Found := SingleSeq(Value.Items[Integer(Place) - 1]);
  end
  else
  begin
    if (Value.Items[0].Kind <> xikArray) or (Place > ItemArray(Value.Items[0]).Count) then
      Exit;
    Found := ItemArray(Value.Items[0]).Get(Integer(Place) - 1);
  end;
  LandrixXmlXPathAppend(Output, ChildJNode(Item, IntegerItemOf(Place), Found, Place));
end;

{ the children of the JNode Item with the Keys, atomic values, in the order
  of these }
procedure JChildrenByKeys(const Item: TLandrixXmlXPathItem; const Keys: TLandrixXmlXPathSequence;
  var Output: TLandrixXmlXPathSequence);
var
  I: Integer;
  KeyClass: AnsiChar;
  Form: TLandrixXmlUtf8;
begin
  for I := 0 to Keys.Count - 1 do
  begin
    KeyForm(Keys.Items[I], True, KeyClass, Form);
    JChildByKey(Item, KeyClass, Form, Output);
  end;
end;

{ whether the key of the JNode Item is one of Keys, atomic values }
function JKeyIn(const Item: TLandrixXmlXPathItem; const Keys: TLandrixXmlXPathSequence): Boolean;
var
  KeyClass, C: AnsiChar;
  Form, F: TLandrixXmlUtf8;
  I: Integer;
begin
  Result := False;
  if ItemJNode(Item).FKey.Kind = xikNone then
    Exit;
  KeyForm(ItemJNode(Item).FKey, True, KeyClass, Form);
  I := 0;
  while not Result and (I < Keys.Count) do
  begin
    KeyForm(Keys.Items[I], True, C, F);
    Result := (C = KeyClass) and (F = Form);
    Inc(I);
  end;
end;

{ whether the key of the JNode Item has the name: a string equal to
  Written, an NCName as the expression has it, or if that is empty an
  xs:QName; Local or Uri "*" for any (section 4.7.5.4) }
function JNameMatches(const Item: TLandrixXmlXPathItem; const Written, Uri, Local: TLandrixXmlUtf8): Boolean;
var
  J: TJNodeValue;
  KeyClass: AnsiChar;
  Form: TLandrixXmlUtf8;
begin
  J := ItemJNode(Item);
  Result := J.FKey.Kind <> xikNone;
  if not Result then
    Exit;
  if Written = '' then
    Result := (J.FKey.Kind = xikQName) and ((Uri = '*') or (ItemQName(J.FKey).NamespaceUri = Uri)) and
      ((Local = '*') or (ItemQName(J.FKey).LocalName = Local))
  else
  begin
    KeyForm(J.FKey, True, KeyClass, Form);
    Result := (KeyClass = 's') and (Form = Written);
  end;
end;

{ JTest for a kind test, one or an alternative of a union }
function TLandrixXmlXPathEvaluator.JTypeTest(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType): Boolean;
var
  I: Integer;
begin
  if T.Kind = xtkChoice then
  begin
    Result := False;
    I := 0;
    while not Result and (I < LandrixXmlXPathTypePartCount(T)) do
    begin
      Result := JTypeTest(Item, LandrixXmlXPathTypePart(T, I));
      Inc(I);
    end;
  end
  else if (T.Kind = xtkNode) and (T.AtomicType = xikString) then
    { a name of a union }
    Result := JNameMatches(Item, T.LocalName, '', '')
  else if (T.Kind = xtkNode) and (T.AtomicType = xikQName) then
    Result := (T.LocalName = '') or JNameMatches(Item, '', T.NamespaceUri, T.LocalName)
  else
    Result := SequenceMatches(SingleSeq(Item), T);
end;

{ the values of the node test in braces of the step Index, evaluated without
  a focus (section 4.7.5.4) }
function TLandrixXmlXPathEvaluator.DynamicKeys(Index: Integer): TLandrixXmlXPathSequence;
begin
  Result := Atomize(Eval(FNodes[Index].Children[0], -1, 0, 0, LandrixXmlXPathEmpty));
end;

{ StepAppend for a node test in braces: the nodes of the principal kind
  whose name or local name is one of its values (section 4.7.5.3) }
procedure TLandrixXmlXPathEvaluator.DynamicAppend(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis;
  var Output: TLandrixXmlXPathSequence);
var
  All, Found, Keys: TLandrixXmlXPathSequence;
  I, K, Base, Local: Integer;
  T: TLandrixXmlXPathTree;
  Uri, Name: TLandrixXmlUtf8;
  KeyClass: AnsiChar;
  Form: TLandrixXmlUtf8;
  Match: Boolean;
begin
  Keys := DynamicKeys(Index);
  All := LandrixXmlXPathEmpty;
  FBareStep := True;
  try
    StepAppend(Index, Node, Axis, All);
  finally
    FBareStep := False;
  end;
  SortNodes(All);
  Found := LandrixXmlXPathEmpty;
  for I := 0 to All.Count - 1 do
  begin
    Uri := '';
    if All.Items[I].Node >= LandrixXmlXPathNamespaceBase then
      Name := NamespacePrefix(All.Items[I].Node)
    else
    begin
      T := TreeOf(All.Items[I].Node, Base);
      Local := All.Items[I].Node - Base;
      Uri := T.NamespaceUriUtf8(Local);
      Name := T.LocalNameUtf8(Local);
    end;
    Match := False;
    K := 0;
    while not Match and (K < Keys.Count) do
    begin
      if Keys.Items[K].Kind = xikQName then
        Match := (ItemQName(Keys.Items[K]).LocalName = Name) and (ItemQName(Keys.Items[K]).NamespaceUri = Uri)
      else
      begin
        KeyForm(Keys.Items[K], True, KeyClass, Form);
        Match := (KeyClass = 's') and (Form = Name);
      end;
      Inc(K);
    end;
    if Match then
      LandrixXmlXPathAppend(Found, All.Items[I]);
  end;
  if (Length(FNodes[Index].Predicates) > 0) and (Found.Count > 0) then
  begin
    if Axis in LandrixXmlReverseAxes then
      TurnRound(Found);
    Found := ApplyPredicates(FNodes[Index].Predicates, Found, MaxInt);
    SortNodes(Found);
  end;
  AppendAll(Output, Found);
end;

{ the JNode Item passes the node test of the step Index }
function TLandrixXmlXPathEvaluator.JTest(Index: Integer; const Item: TLandrixXmlXPathItem): Boolean;
var
  N: ^TLandrixXmlXPathAstNode;
begin
  N := @FNodes[Index];
  case N^.NodeTest of
    xptAnyNode, xptAnyName: Result := True;
    xptKindTest: Result := JTypeTest(Item, N^.SequenceType);
    xptName: Result := JNameMatches(Item, N^.Text, N^.NamespaceUri, N^.LocalName);
    xptLocalWildcard: Result := JNameMatches(Item, N^.Text, '*', N^.LocalName);
    xptNamespaceWildcard: Result := JNameMatches(Item, '', N^.NamespaceUri, '*');
    xptDynamic: Result := JKeyIn(Item, DynamicKeys(Index));
  else
    { text(), element() and the like }
    Result := False;
  end;
end;

{ the descendants of the JNode Item that pass the test of the step Index,
  in document order, until Output has Limit items; without recursion }
procedure TLandrixXmlXPathEvaluator.JDescendants(Index: Integer; const Item: TLandrixXmlXPathItem; Limit: Integer;
  var Output: TLandrixXmlXPathSequence);
var
  Stack: array of TJChildren;
  Next: array of Integer;
  Top: Integer;
  Child: TLandrixXmlXPathItem;
begin
  Stack := nil;
  Next := nil;
  SetLength(Stack, 8);
  SetLength(Next, 8);
  Stack[0] := OpenChildren(Item, False);
  Next[0] := 0;
  Top := 0;
  while (Top >= 0) and (Output.Count < Limit) do
  begin
    if Next[Top] >= Stack[Top].Count then
    begin
      Stack[Top].Entries := nil;
      Dec(Top);
      Continue;
    end;
    Child := ChildAt(Stack[Top], Next[Top]);
    Inc(Next[Top]);
    if JTest(Index, Child) then
      LandrixXmlXPathAppend(Output, Child);
    if Top = Integer(High(Stack)) then
    begin
      SetLength(Stack, 2 * Length(Stack));
      SetLength(Next, Length(Stack));
    end;
    Stack[Top + 1] := OpenChildren(Child, False);
    if Stack[Top + 1].Count > 0 then
    begin
      Inc(Top);
      Next[Top] := 0;
    end;
  end;
end;

{ The JNodes After Item, or before it, that pass the test of the step
  Index: its siblings, or without Siblings also those of its ancestors, all
  of them with their descendants (the axes following and preceding). The
  children of the parent are after a JNode of the item axis, but no
  siblings of it. The axis following has only descendants of the root, so
  below a JNode of the item axis nothing under this one. The nearest first, until Output has Limit items. }
procedure TLandrixXmlXPathEvaluator.JFollowing(Index: Integer; const Item: TLandrixXmlXPathItem;
  After, Siblings: Boolean; Limit: Integer; var Output: TLandrixXmlXPathSequence);
var
  Up, Child: TLandrixXmlXPathItem;
  J: TJNodeValue;
  Children: TJChildren;
  Below: TLandrixXmlXPathSequence;
  Next: ILandrixXmlXPathValue;
  I, K: Integer;
begin
  Up := Item;
  if After and not Siblings then
  begin
    Child := Item;
    while Child.Payload <> nil do
    begin
      if ItemJNode(Child).FItemAxis then
        Up.Payload := Child.Payload;
      Next := ItemJNode(Child).FParent;
      Child.Payload := Next;
    end;
  end;
  while (ItemJNode(Up).FParent <> nil) and (Output.Count < Limit) do
  begin
    J := ItemJNode(Up);
    Child := Up;
    Child.Payload := J.FParent;
    if not J.FItemAxis or After and not Siblings then
    begin
      Children := OpenChildren(Child, True);
      if J.FItemAxis then
        I := 0
      else if After then
        I := ChildIndex(Children, J.FPlace) + 1
      else
        I := ChildIndex(Children, J.FPlace) - 1;
      while (I >= 0) and (I < Children.Count) and (Output.Count < Limit) do
      begin
        Child := ChildAt(Children, I);
        if After then
        begin
          if JTest(Index, Child) then
            LandrixXmlXPathAppend(Output, Child);
          if not Siblings then
            JDescendants(Index, Child, Limit, Output);
          Inc(I);
        end
        else
        begin
          if not Siblings then
          begin
            Below := LandrixXmlXPathEmpty;
            JDescendants(Index, Child, MaxInt, Below);
            for K := Below.Count - 1 downto 0 do
              LandrixXmlXPathAppend(Output, Below.Items[K]);
          end;
          if JTest(Index, Child) then
            LandrixXmlXPathAppend(Output, Child);
          Dec(I);
        end;
      end;
    end;
    if Siblings then
      Break;
    { J may go with Up }
    Child := Up;
    Up.Payload := ItemJNode(Child).FParent;
  end;
end;

{ StepAppend for a JNode }
procedure TLandrixXmlXPathEvaluator.JStepAppend(Index: Integer; const Item: TLandrixXmlXPathItem;
  Axis: TLandrixXmlXPathAxis; var Output: TLandrixXmlXPathSequence);
var
  Found: TLandrixXmlXPathSequence;
  Children: TJChildren;
  Up, Child: TLandrixXmlXPathItem;
  Next: ILandrixXmlXPathValue;
  I, Limit: Integer;
  Allowed: Int64;
begin
  Found := LandrixXmlXPathEmpty;
  { [k]: only the first k, the nearest ones of a reverse axis }
  Limit := MaxInt;
  if Length(FNodes[Index].Predicates) > 0 then
  begin
    Allowed := PositionLimit(FNodes, FNodes[Index].Predicates[0]);
    if (Allowed > 0) and (Allowed < MaxInt) then
      Limit := Integer(Allowed);
  end;
  if (Axis in [xaxSelf, xaxDescendantOrSelf, xaxAncestorOrSelf, xaxFollowingOrSelf, xaxFollowingSiblingOrSelf,
    xaxPrecedingOrSelf, xaxPrecedingSiblingOrSelf]) and JTest(Index, Item) then
    LandrixXmlXPathAppend(Found, Item);
  case Axis of
    xaxSelf:
      { above };
    xaxChild:
      if ((FNodes[Index].NodeTest = xptName) or (FNodes[Index].NodeTest = xptLocalWildcard)) and
        (FNodes[Index].Text <> '') then
        JChildByKey(Item, 's', FNodes[Index].Text, Found)
      else if FNodes[Index].NodeTest = xptDynamic then
      begin
        JChildrenByKeys(Item, DynamicKeys(Index), Found);
        SortJNodes(Found);
      end
      else
      begin
        Children := OpenChildren(Item, False);
        I := 0;
        while (I < Children.Count) and (Found.Count < Limit) do
        begin
          Child := ChildAt(Children, I);
          if JTest(Index, Child) then
            LandrixXmlXPathAppend(Found, Child);
          Inc(I);
        end;
      end;
    xaxDescendant, xaxDescendantOrSelf:
      JDescendants(Index, Item, Limit, Found);
    xaxParent, xaxAncestor, xaxAncestorOrSelf:
      begin
        Up := Item;
        while (ItemJNode(Up).FParent <> nil) and (Found.Count < Limit) do
        begin
          Next := ItemJNode(Up).FParent;
          Up.Payload := Next;
          if JTest(Index, Up) then
            LandrixXmlXPathAppend(Found, Up);
          if Axis = xaxParent then
            Break;
        end;
      end;
    xaxAttribute, xaxNamespace:
      Fail('XPTY0004', 'a JNode has no attributes and no namespace nodes');
    xaxFollowingSibling, xaxFollowingSiblingOrSelf:
      JFollowing(Index, Item, True, True, Limit, Found);
    xaxFollowing, xaxFollowingOrSelf:
      JFollowing(Index, Item, True, False, Limit, Found);
    xaxPrecedingSibling, xaxPrecedingSiblingOrSelf:
      JFollowing(Index, Item, False, True, Limit, Found);
    xaxPreceding, xaxPrecedingOrSelf:
      JFollowing(Index, Item, False, False, Limit, Found);
    xaxItem:
      begin
        { the only item of a single one is no child }
        Children := OpenChildren(Item, False);
        if ItemJNode(Item).FValue.Count = 1 then
          Children.Count := 1;
        I := 0;
        while (I < Children.Count) and (Found.Count < Limit) do
        begin
          if ItemJNode(Item).FValue.Count = 1 then
          begin
            Child := ChildJNode(Item, IntegerItemOf(1), ItemJNode(Item).FValue, 1);
            ItemJNode(Child).FItemAxis := True;
          end
          else
            Child := ChildAt(Children, I);
          if JTest(Index, Child) then
            LandrixXmlXPathAppend(Found, Child);
          Inc(I);
        end;
      end;
  end;
  if Found.Count = 0 then
    Exit;
  if Length(FNodes[Index].Predicates) > 0 then
    Found := ApplyPredicates(FNodes[Index].Predicates, Found, MaxInt);
  { a reverse axis: found nearest first }
  if Axis in LandrixXmlReverseAxes then
    TurnRound(Found);
  AppendAll(Output, Found);
end;

{ the JNode Item, or the root of a new tree for a map or an array (as fn:jtree
  makes it); XPTY0004 for another item }
function TLandrixXmlXPathEvaluator.OriginOf(const Item: TLandrixXmlXPathItem;
  const Where: string): TLandrixXmlXPathItem;
begin
  if Item.Kind in [xikMap, xikArray] then
    Result := JTree(SingleSeq(Item))
  else
  begin
    if Item.Kind <> xikJNode then
      Fail('XPTY0004', Where + ' is ' + KindName(Item.Kind) + ', not a node, a map or an array');
    CheckContainer(Item);
    Result := Item;
  end;
end;

{ Whether what the step Step, without predicates on a sibling axis,
  following or preceding, gives for the item Index of the left side Current
  of a path is part of what it gives for the item next to it: a sibling
  that comes first, or last }
function TLandrixXmlXPathEvaluator.JCovered(Step: Integer; Axis: TLandrixXmlXPathAxis;
  const Current: TLandrixXmlXPathSequence; Index: Integer): Boolean;
var
  Other: Integer;
  J, K: TJNodeValue;
begin
  Result := False;
  if Length(FNodes[Step].Predicates) > 0 then
    Exit;
  if Axis in [xaxFollowing, xaxFollowingSibling] then
    Other := Index - 1
  else if Axis in [xaxPreceding, xaxPrecedingSibling] then
    Other := Index + 1
  else
    Exit;
  if (Other < 0) or (Other >= Current.Count) or (Current.Items[Index].Kind <> xikJNode) or
    (Current.Items[Other].Kind <> xikJNode) then
    Exit;
  J := ItemJNode(Current.Items[Index]);
  K := ItemJNode(Current.Items[Other]);
  Result := (J.FParent <> nil) and (K.FParent <> nil) and (JParent(J) = JParent(K)) and
    not J.FItemAxis and not K.FItemAxis;
  if Result then
    if Other < Index then
      Result := K.FPlace < J.FPlace
    else
      Result := K.FPlace > J.FPlace;
end;

{ The step Step of a path (evaluated on the axis Axis) for the item Index
  of its left side Current, which is no XNode. A step that is not
  navigational (section 4.7.3) gives the keys of the children to take; Keys
  keeps them once they are evaluated (HaveKeys). }
procedure TLandrixXmlXPathEvaluator.JPathStep(Step: Integer; Axis: TLandrixXmlXPathAxis;
  const Current: TLandrixXmlXPathSequence; Index: Integer; var HaveKeys: Boolean;
  var Keys, Output: TLandrixXmlXPathSequence);
var
  Origin: TLandrixXmlXPathItem;
begin
  if (FNodes[Step].Kind = xakStep) and JCovered(Step, Axis, Current, Index) then
    Exit;
  Origin := OriginOf(Current.Items[Index], 'an item on the left side of "/"');
  if FNodes[Step].Kind = xakStep then
    JStepAppend(Step, Origin, Axis, Output)
  else if not FNodes[Step].Selector then
    AppendAll(Output, Eval(Step, -1, Index + 1, Current.Count, SingleSeq(Origin)))
  else
  begin
    if not HaveKeys then
      Keys := Atomize(Eval(Step, -1, 0, 0, LandrixXmlXPathEmpty));
    HaveKeys := True;
    JChildrenByKeys(Origin, Keys, Output);
  end;
end;

{ --- functions on nodes ------------------------------------------------- }

{ whether the JNode A is B or an ancestor of it }
function JContains(A, B: TJNodeValue): Boolean;
begin
  while B.FDepth > A.FDepth do
    B := JParent(B);
  Result := CompareJNodes(A, B) = 0;
end;

{ the root of the tree of the JNode Item }
function JRoot(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
var
  Next: ILandrixXmlXPathValue;
begin
  Result := Item;
  while ItemJNode(Result).FParent <> nil do
  begin
    Next := ItemJNode(Result).FParent;
    Result.Payload := Next;
  end;
end;

{ fn:has-children of the JNode Item }
function JHasChildren(const Item: TLandrixXmlXPathItem): Boolean;
var
  Value: TLandrixXmlXPathSequence;
begin
  Value := ItemJNode(Item).Value;
  Result := Value.Count > 1;
  if Value.Count = 1 then
    if Value.Items[0].Kind = xikMap then
      Result := ItemMap(Value.Items[0]).Count > 0
    else if Value.Items[0].Kind = xikArray then
      Result := ItemArray(Value.Items[0]).Count > 0;
end;

{ fn:siblings of the JNode Item: itself if it is no child }
function JSiblings(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
var
  Up: TLandrixXmlXPathItem;
  Children: TJChildren;
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  if (ItemJNode(Item).FParent = nil) or ItemJNode(Item).FItemAxis then
  begin
    LandrixXmlXPathAppend(Result, Item);
    Exit;
  end;
  Up := Item;
  Up.Payload := ItemJNode(Item).FParent;
  Children := OpenChildren(Up, True);
  for I := 0 to Children.Count - 1 do
    LandrixXmlXPathAppend(Result, ChildAt(Children, I));
end;

{ fn:innermost, or fn:outermost, of the JNodes in Nodes: added to Output.
  In document order a JNode comes before all that is in it. }
procedure JNested(const Nodes: TLandrixXmlXPathSequence; Outermost: Boolean;
  var Output: TLandrixXmlXPathSequence);
var
  S: TLandrixXmlXPathSequence;
  I, Last: Integer;
  Keep: Boolean;
begin
  S := LandrixXmlXPathEmpty;
  for I := 0 to Nodes.Count - 1 do
    if Nodes.Items[I].Kind = xikJNode then
      LandrixXmlXPathAppend(S, Nodes.Items[I]);
  SortJNodes(S);
  Last := -1;
  for I := 0 to S.Count - 1 do
  begin
    if Outermost then
      Keep := (Last < 0) or not JContains(ItemJNode(S.Items[Last]), ItemJNode(S.Items[I]))
    else
      Keep := (I + 1 = S.Count) or not JContains(ItemJNode(S.Items[I]), ItemJNode(S.Items[I + 1]));
    if Keep then
    begin
      LandrixXmlXPathAppend(Output, S.Items[I]);
      Last := I;
    end;
  end;
end;

{ a hash of what CompareJNodes compares }
function JNodeHash(J: TJNodeValue): Integer;
var
  H: Cardinal;
begin
  H := Cardinal(J.FTreeNumber and $FFFFFF);
  while J.FDepth > 0 do
  begin
    H := ((H and $3FFFFFF) shl 5) xor (H shr 27) xor Cardinal(J.FPlace and $FFFFFFF) xor Cardinal(Ord(J.FItemAxis));
    J := JParent(J);
  end;
  Result := Integer(H and $7FFFFFFF);
end;

function IsNCName40(const S: TLandrixXmlUtf8): Boolean;
begin
  Result := (Pos(TLandrixXmlUtf8(':'), S) = 0) and (LandrixXmlCheckName(PAnsiChar(S), TextLen(S)) < 0);
end;

{ --- JNodes for XSLT 4.0 ------------------------------------------------ }

function TLandrixXmlXPathEvaluator.NewJNode(const Value: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
begin
  Result := JTree(Value);
end;

{ whether J stands for an entry of a map: the child of a map, or one
  without a parent that has a key, but not that of a member or item }
function IsEntryJNode(J: TJNodeValue): Boolean;
var
  Up: TJNodeValue;
begin
  Up := JParent(J);
  if J.FKey.Kind = xikNone then
    Result := False
  else if Up = nil then
    Result := not J.FNoEntry
  else
    Result := not J.FItemAxis and (Up.Value.Count = 1) and (Up.Value.Items[0].Kind = xikMap);
end;

function TLandrixXmlXPathEvaluator.CopyJNode(const Origin: TLandrixXmlXPathItem;
  const Value: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
begin
  CheckContainer(Origin);
  Result := JTree(Value);
  ItemJNode(Result).FKey := ItemJNode(Origin).FKey;
  ItemJNode(Result).FNoEntry := not IsEntryJNode(ItemJNode(Origin));
end;

function TLandrixXmlXPathEvaluator.JNodeValue(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
begin
  CheckContainer(Item);
  Result := ItemJNode(Item).Value;
end;

function TLandrixXmlXPathEvaluator.JNodeChildren(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
var
  Children: TJChildren;
  I: Integer;
begin
  CheckContainer(Item);
  Result := LandrixXmlXPathEmpty;
  Children := OpenChildren(Item, False);
  for I := 0 to Children.Count - 1 do
    LandrixXmlXPathAppend(Result, ChildAt(Children, I));
end;

function TLandrixXmlXPathEvaluator.JNodeIsRoot(const Item: TLandrixXmlXPathItem): Boolean;
begin
  CheckContainer(Item);
  Result := ItemJNode(Item).FParent = nil;
end;

function TLandrixXmlXPathEvaluator.WithoutJNodes(const Items: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
begin
  Result := JValues(Items);
end;

function TLandrixXmlXPathEvaluator.JNodeEntries(const Items: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  J: TJNodeValue;
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  for I := 0 to Items.Count - 1 do
  begin
    if Items.Items[I].Kind <> xikJNode then
    begin
      LandrixXmlXPathAppend(Result, Items.Items[I]);
      Continue;
    end;
    CheckContainer(Items.Items[I]);
    J := ItemJNode(Items.Items[I]);
    if IsEntryJNode(J) then
      LandrixXmlXPathAppend(Result, LandrixXmlXPathMakeMap([J.FKey], [J.Value], Self))
    else
      AppendAll(Result, JValues(J.Value));
  end;
end;

{ fn:generate-id of the JNode Item: "j" and the number of its tree, then
  for each step on the way up "c" and the place among the children ("m" and
  its absolute value for a negative one, of an entry map:merge put in
  front), or "i" for the item axis }
function TLandrixXmlXPathEvaluator.JNodeId(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
var
  J: TJNodeValue;
  Buffer: TLandrixXmlBuffer;
begin
  CheckContainer(Item);
  J := ItemJNode(Item);
  Buffer := TLandrixXmlBuffer.Create;
  try
    Buffer.AppendUtf8('j' + LandrixXmlStringToUtf8(IntToStr(J.FTreeNumber)));
    while J.FParent <> nil do
    begin
      if J.FItemAxis then
        Buffer.AppendUtf8('i')
      else if J.FPlace < 0 then
        Buffer.AppendUtf8('m' + LandrixXmlStringToUtf8(IntToStr(-J.FPlace)))
      else
        Buffer.AppendUtf8('c' + LandrixXmlStringToUtf8(IntToStr(J.FPlace)));
      J := JParent(J);
    end;
    Result := Buffer.AsUtf8;
  finally
    Buffer.Free;
  end;
end;

{ fn:path of the JNode Item, HasOptions: with the map Options }
function TLandrixXmlXPathEvaluator.JNodePath(const Item, Options: TLandrixXmlXPathItem;
  HasOptions: Boolean): TLandrixXmlUtf8;
const
  Name = 'path()';
var
  Fields: TLandrixXmlXPathSequences;
  Origin, J: TJNodeValue;
  Keys: TLandrixXmlXPathSequence;
  Buffer: TLandrixXmlBuffer;
  I: Integer;

  function Step(const Key: TLandrixXmlXPathItem): TLandrixXmlUtf8;
  var
    K: Integer;
  begin
    Result := StringOf(Key);
    if Key.Kind = xikQName then
      Result := '#Q' + AnsiChar(123) + ItemQName(Key).NamespaceUri + AnsiChar(125) + ItemQName(Key).LocalName
    else if Key.Kind = xikBoolean then
      Result := Result + '()'
    else if IsStringLike(Key.Kind) then
    begin
      { a name with white space around it is one after a cast only, so it
        would not select the JNode: quoted }
      if IsNCName40(Result) then
        Exit;
      for K := Length(Result) downto 1 do
        if Result[K] = '"' then
          Insert('"', Result, K);
      Result := '"' + Result + '"';
    end
    else if not IsNumeric(Key.Kind) then
      Result := 'child::' + AnsiChar(123) + LandrixXmlStringToUtf8(KindName(Key.Kind)) + '("' + Result + '")' +
        AnsiChar(125);
  end;

begin
  Origin := nil;
  if HasOptions then
  begin
    ReadRecord40(Options, ['origin', '!lexical', 'namespaces', '!indexes'], Name, Fields);
    { lexical, namespaces and indexes are for the names of XNodes }
    for I := 1 to 3 do
      if Fields[I].Count > 0 then
        if I = 2 then
          ConvertTo(Fields[I], ParsedType('map(xs:string, xs:anyURI)'), Name, False)
        else
          ConvertTo(Fields[I], ParsedType('xs:boolean'), Name, False);
    if Fields[0].Count > 0 then
    begin
      Fields[0] := ConvertTo(Fields[0], ParsedType('node()'), Name, False);
      if Fields[0].Items[0].Kind = xikJNode then
        Origin := ItemJNode(Fields[0].Items[0]);
      if (Origin = nil) or (ItemJNode(Item).FDepth <= Origin.FDepth) or not JContains(Origin, ItemJNode(Item)) then
        Fail('FOPA0001', Name + ': the origin is not an ancestor of the node');
    end;
  end;
  { the keys, from the node up }
  Keys := LandrixXmlXPathEmpty;
  J := ItemJNode(Item);
  while (J.FParent <> nil) and ((Origin = nil) or (J.FDepth > Origin.FDepth)) do
  begin
    LandrixXmlXPathAppend(Keys, J.FKey);
    J := JParent(J);
  end;
  if Keys.Count = 0 then
  begin
    Result := '/';
    Exit;
  end;
  Buffer := TLandrixXmlBuffer.Create;
  try
    for I := Keys.Count - 1 downto 0 do
    begin
      if (Origin = nil) or (I < Keys.Count - 1) then
        Buffer.AppendUtf8('/');
      Buffer.AppendUtf8(Step(Keys.Items[I]));
    end;
    Result := Buffer.AsUtf8;
  finally
    Buffer.Free;
  end;
end;

{ jtree, jkey, jvalue, array:members, array:of-members }
function TLandrixXmlXPathEvaluator.CallJNodeFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  C: TJChildren;
  Builder: TArrayBuilder;
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  if Id = xfnJTree then
    Result := SingleSeq(JTree(Args[0]))
  else if Id = xfnArrayMembers then
  begin
    CheckContainer(Args[0].Items[0]);
    C := OpenChildren(JTree(Args[0]), False);
    for I := 0 to C.Count - 1 do
      LandrixXmlXPathAppend(Result, ChildAt(C, I));
  end
  else if Id = xfnArrayOfMembers then
  begin
    Builder := TArrayBuilder.Create(Self);
    try
      for I := 0 to Args[0].Count - 1 do
      begin
        CheckContainer(Args[0].Items[I]);
        Builder.Add(ItemJNode(Args[0].Items[I]).Value);
      end;
      Result := SingleSeq(Builder.Freeze);
    finally
      Builder.Free;
    end;
  end
  else if Args[0].Count > 0 then
  begin
    CheckContainer(Args[0].Items[0]);
    if Args[0].Items[0].Kind <> xikJNode then
      { jvalue of another item }
      Result := Args[0]
    else if Id = xfnJValue then
      Result := ItemJNode(Args[0].Items[0]).Value
    else if ItemJNode(Args[0].Items[0]).FKey.Kind <> xikNone then
      Result := SingleSeq(ItemJNode(Args[0].Items[0]).FKey);
  end;
end;
