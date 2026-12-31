{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the JNodes of XPath 4.0, the nodes of the
  tree that a map or an array is. Included in the implementation section. }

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
begin
  Values := JValues(SingleSeq(Item));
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

{ A function that takes JNodes in the draft and does not here yet }
procedure TLandrixXmlXPathEvaluator.NeedXNodes(const S: TLandrixXmlXPathSequence; const Name: string);
begin
  if HasJNode(S) then
    Fail('FOER0000', Name + '(): JNodes are not supported here yet');
end;

{ jtree, jkey, jvalue }
function TLandrixXmlXPathEvaluator.CallJNodeFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
begin
  Result := LandrixXmlXPathEmpty;
  if Id = xfnJTree then
    Result := SingleSeq(JTree(Args[0]))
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
