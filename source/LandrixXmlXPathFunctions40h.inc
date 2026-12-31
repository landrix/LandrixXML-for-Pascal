{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the node constructors (XPath 4.0, draft of
  16 December 2026, section 4.13) and fn:update for XML trees (F&O 4.0,
  section 12.5; profile xppXPath40 only). Every node made is untyped. }

type
  TNodeName40 = record
    Uri, Prefix, Local: TLandrixXmlUtf8;
  end;

  TNodeAttribute40 = record
    Name: TNodeName40;
    Value: TLandrixXmlUtf8;
  end;

  TNodeAttributes40 = record
    Items: array of TNodeAttribute40;
    Count: Integer;
  end;

  { namespace bindings; an empty URI: none for this prefix }
  TNodeBindings40 = record
    Prefixes, Uris: TLandrixXmlUtf8Array;
    Count: Integer;
  end;

  { Builds one tree and declares each namespace where it is needed only }
  TNodeBuilder40 = class
  private
    FEvaluator: TLandrixXmlXPathEvaluator;
    FTree: TLandrixXmlXPathTree;
    { the declarations of the open elements, and how many there were before
      each of these elements }
    FScope: TNodeBindings40;
    FMarks: TLandrixXmlXPathIntArray;
    FDepth: Integer;
    { a copied element inherits the default namespace around the copy }
    FInherit: Boolean;
    function InScope(const Prefix: TLandrixXmlUtf8): TLandrixXmlUtf8;
    procedure Declare(const Prefix, Uri: TLandrixXmlUtf8);
    procedure Open(const Name: TNodeName40);
  public
    constructor Create(AEvaluator: TLandrixXmlXPathEvaluator; Document, Inherit: Boolean);
    destructor Destroy; override;
    procedure StartElement(Name: TNodeName40; var Bindings: TNodeBindings40; var Attributes: TNodeAttributes40;
      NameFirst: Boolean);
    procedure EndElement;
    procedure CopyNode(Source: TLandrixXmlXPathTree; Node: Integer);
    procedure CopyChildren(Source: TLandrixXmlXPathTree; Node: Integer);
    function TakeTree: TLandrixXmlXPathTree;
    function Take(const BaseUri: TLandrixXmlUtf8): Integer;
    property Tree: TLandrixXmlXPathTree read FTree;
  end;

{ --- names and bindings -------------------------------------------------------- }

function NodeName40(const Uri, Prefix, Local: TLandrixXmlUtf8): TNodeName40;
begin
  Result.Uri := Uri;
  Result.Prefix := Prefix;
  Result.Local := Local;
end;

function NodeNameAt(Tree: TLandrixXmlXPathTree; Node: Integer): TNodeName40;
begin
  Result := NodeName40(Tree.NamespaceUriUtf8(Node), Tree.PrefixUtf8(Node), Tree.LocalNameUtf8(Node));
end;

function FindBinding(const B: TNodeBindings40; const Prefix: TLandrixXmlUtf8): Integer;
begin
  Result := B.Count - 1;
  while (Result >= 0) and (B.Prefixes[Result] <> Prefix) do
    Dec(Result);
end;

procedure AddBinding(var B: TNodeBindings40; const Prefix, Uri: TLandrixXmlUtf8);
begin
  if B.Count = Integer(Length(B.Prefixes)) then
  begin
    SetLength(B.Prefixes, B.Count * 2 + 8);
    SetLength(B.Uris, B.Count * 2 + 8);
  end;
  B.Prefixes[B.Count] := Prefix;
  B.Uris[B.Count] := Uri;
  Inc(B.Count);
end;

{ the namespaces in scope of an element, without xml }
procedure ReadBindings(Tree: TLandrixXmlXPathTree; Element: Integer; out B: TNodeBindings40);
var
  Prefixes, Uris: TLandrixXmlUtf8Array;
  I: Integer;
begin
  B.Prefixes := nil;
  B.Uris := nil;
  B.Count := 0;
  Tree.InScopeNamespacesUtf8(Element, Prefixes, Uris);
  for I := 0 to Integer(High(Prefixes)) do
    if (Prefixes[I] <> 'xml') and (Uris[I] <> '') then
      AddBinding(B, Prefixes[I], Uris[I]);
end;

procedure AddNodeAttribute(var A: TNodeAttributes40; const Name: TNodeName40; const Value: TLandrixXmlUtf8);
begin
  if A.Count = Integer(Length(A.Items)) then
    SetLength(A.Items, A.Count * 2 + 4);
  A.Items[A.Count].Name := Name;
  A.Items[A.Count].Value := Value;
  Inc(A.Count);
end;

{ Whether Name is allowed for an element or an attribute (the rules of
  XQDY0096 and XQDY0044) }
function NodeNameAllowed(const Name: TNodeName40; Attribute: Boolean): Boolean;
begin
  Result := (Name.Prefix <> 'xmlns') and (Name.Uri <> LandrixXmlNamespaceXmlns) and
    ((Name.Prefix = 'xml') = (Name.Uri = LandrixXmlNamespaceXml)) or
    { without a prefix it gets the prefix xml }
    Attribute and (Name.Prefix = '') and (Name.Uri = LandrixXmlNamespaceXml);
  if Attribute and (Name.Prefix = '') and (Name.Uri = '') and (Name.Local = 'xmlns') then
    Result := False;
end;

{ the value of an attribute: that of xml:id is normalized }
function AttributeText40(const Name: TNodeName40; const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  Result := Value;
  if (Name.Uri = LandrixXmlNamespaceXml) and (Name.Local = 'id') then
    Result := NormalizeSpace(Value);
end;

{ --- TNodeBuilder40 ------------------------------------------------------------ }

constructor TNodeBuilder40.Create(AEvaluator: TLandrixXmlXPathEvaluator; Document, Inherit: Boolean);
begin
  inherited Create;
  FEvaluator := AEvaluator;
  FInherit := Inherit;
  FTree := TLandrixXmlXPathTree.Create;
  FTree.BeginBuild(Document);
end;

destructor TNodeBuilder40.Destroy;
begin
  FTree.Free;
  inherited Destroy;
end;

{ the tree, which the caller frees }
function TNodeBuilder40.TakeTree: TLandrixXmlXPathTree;
begin
  FTree.EndBuild;
  { a loop may make very many }
  FTree.TrimSpace;
  Result := FTree;
  FTree := nil;
end;

{ the number of the first node of the tree, which the evaluator keeps }
function TNodeBuilder40.Take(const BaseUri: TLandrixXmlUtf8): Integer;
begin
  FTree.BaseUri := BaseUri;
  Result := FEvaluator.KeepTree(TakeTree);
end;

function TNodeBuilder40.InScope(const Prefix: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  I := FindBinding(FScope, Prefix);
  if I >= 0 then
    Result := FScope.Uris[I];
end;

procedure TNodeBuilder40.Declare(const Prefix, Uri: TLandrixXmlUtf8);
begin
  if (Prefix = 'xml') or (InScope(Prefix) = Uri) then
    Exit;
  AddBinding(FScope, Prefix, Uri);
  FTree.BuildNamespace(Prefix, Uri);
end;

procedure TNodeBuilder40.Open(const Name: TNodeName40);
begin
  FTree.BuildStartElement(Name.Uri, Name.Prefix, Name.Local);
  if FDepth = Integer(Length(FMarks)) then
    SetLength(FMarks, FDepth * 2 + 8);
  FMarks[FDepth] := FScope.Count;
  Inc(FDepth);
end;

procedure TNodeBuilder40.EndElement;
begin
  FTree.BuildEndElement;
  Dec(FDepth);
  FScope.Count := FMarks[FDepth];
end;

{ Starts an element whose namespaces in scope are Bindings and those its
  name and its attributes need. Two that differ for one prefix: the prefix
  of an attribute changes, and that of the element unless NameFirst. }
procedure TNodeBuilder40.StartElement(Name: TNodeName40; var Bindings: TNodeBindings40;
  var Attributes: TNodeAttributes40; NameFirst: Boolean);
var
  I, K, N: Integer;

  function NewPrefix: TLandrixXmlUtf8;
  begin
    repeat
      Result := LandrixXmlStringToUtf8('ns' + IntToStr(N));
      Inc(N);
    until FindBinding(Bindings, Result) < 0;
  end;

  { a prefix that is bound to Uri, or a new one }
  function PrefixFor(const Uri: TLandrixXmlUtf8): TLandrixXmlUtf8;
  var
    J: Integer;
  begin
    for J := 0 to Bindings.Count - 1 do
      if (Bindings.Uris[J] = Uri) and (Bindings.Prefixes[J] <> '') then
      begin
        Result := Bindings.Prefixes[J];
        Exit;
      end;
    Result := NewPrefix;
    AddBinding(Bindings, Result, Uri);
  end;

begin
  N := 0;
  if Name.Uri <> LandrixXmlNamespaceXml then
  begin
    I := FindBinding(Bindings, Name.Prefix);
    if I < 0 then
      AddBinding(Bindings, Name.Prefix, Name.Uri)
    else if Bindings.Uris[I] <> Name.Uri then
      if NameFirst then
        Bindings.Uris[I] := Name.Uri
      else
      begin
        Name.Prefix := NewPrefix;
        AddBinding(Bindings, Name.Prefix, Name.Uri);
      end;
  end;
  for I := 0 to Attributes.Count - 1 do
    with Attributes.Items[I] do
      if (Name.Uri <> '') and (Name.Uri <> LandrixXmlNamespaceXml) and (Name.Prefix <> '') then
      begin
        K := FindBinding(Bindings, Name.Prefix);
        if K < 0 then
          AddBinding(Bindings, Name.Prefix, Name.Uri)
        else if Bindings.Uris[K] <> Name.Uri then
          Name.Prefix := '';
      end;
  for I := 0 to Attributes.Count - 1 do
    if Attributes.Items[I].Name.Uri = LandrixXmlNamespaceXml then
      Attributes.Items[I].Name.Prefix := 'xml'
    else if (Attributes.Items[I].Name.Uri <> '') and (Attributes.Items[I].Name.Prefix = '') then
      Attributes.Items[I].Name.Prefix := PrefixFor(Attributes.Items[I].Name.Uri);
  Open(Name);
  if FindBinding(Bindings, '') < 0 then
    Declare('', '');
  for I := 0 to Bindings.Count - 1 do
    Declare(Bindings.Prefixes[I], Bindings.Uris[I]);
  for I := 0 to Attributes.Count - 1 do
    FTree.BuildAttribute(Attributes.Items[I].Name.Uri, Attributes.Items[I].Name.Prefix,
      Attributes.Items[I].Name.Local, Attributes.Items[I].Value);
end;

{ A copy of Node (a document by its children) with its subtree; an element
  keeps the namespaces it has in scope and inherits the others (without
  FInherit not the default namespace) }
procedure TNodeBuilder40.CopyNode(Source: TLandrixXmlXPathTree; Node: Integer);
var
  Bindings: TNodeBindings40;
  Prefixes, Uris: TLandrixXmlUtf8Array;
  Name: TNodeName40;
  Ends: TLandrixXmlXPathIntArray;
  I, K, Depth: Integer;
begin
  if Source.Kind[Node] = xnkDocument then
  begin
    CopyChildren(Source, Node);
    Exit;
  end;
  Ends := nil;
  Depth := 0;
  I := Node;
  repeat
    while (Depth > 0) and (I > Ends[Depth - 1]) do
    begin
      EndElement;
      Dec(Depth);
    end;
    case Source.Kind[I] of
      xnkElement:
        begin
          Name := NodeNameAt(Source, I);
          Open(Name);
          if I = Node then
          begin
            ReadBindings(Source, I, Bindings);
            if not FInherit and (FindBinding(Bindings, '') < 0) then
              Declare('', '');
            for K := 0 to Bindings.Count - 1 do
              Declare(Bindings.Prefixes[K], Bindings.Uris[K]);
          end;
          Source.GetDeclarations(I, Prefixes, Uris);
          for K := 0 to Integer(High(Prefixes)) do
            Declare(Prefixes[K], Uris[K]);
          { an element in no namespace never inherits }
          if (Name.Prefix = '') and (Name.Uri = '') then
            Declare('', '');
          for K := I + 1 to I + Source.AttributeCount[I] do
            FTree.BuildAttribute(Source.NamespaceUriUtf8(K), Source.PrefixUtf8(K), Source.LocalNameUtf8(K),
              Source.ValueUtf8(K));
          if Depth = Integer(Length(Ends)) then
            SetLength(Ends, Depth * 2 + 8);
          Ends[Depth] := Source.SubtreeEnd[I];
          Inc(Depth);
          Inc(I, Source.AttributeCount[I]);
        end;
      xnkAttribute:
        FTree.BuildAttribute(Source.NamespaceUriUtf8(I), Source.PrefixUtf8(I), Source.LocalNameUtf8(I),
          Source.ValueUtf8(I));
      xnkText:
        FTree.BuildText(Source.ValueUtf8(I));
      xnkComment:
        FTree.BuildComment(Source.ValueUtf8(I));
      xnkProcessingInstruction:
        FTree.BuildProcessingInstruction(Source.LocalNameUtf8(I), Source.ValueUtf8(I));
    end;
    Inc(I);
  until I > Source.SubtreeEnd[Node];
  while Depth > 0 do
  begin
    EndElement;
    Dec(Depth);
  end;
end;

procedure TNodeBuilder40.CopyChildren(Source: TLandrixXmlXPathTree; Node: Integer);
var
  I: Integer;
begin
  I := Source.FirstChild(Node);
  while I >= 0 do
  begin
    CopyNode(Source, I);
    I := Source.NextSibling[I];
  end;
end;

{ Whether S can be the text of a comment }
function CommentAllowed(const S: TLandrixXmlUtf8): Boolean;
begin
  Result := (Pos(TLandrixXmlUtf8('--'), S) = 0) and (Copy(S, TextLen(S), 1) <> '-');
end;

{ --- the constructors ---------------------------------------------------------- }

{ The atomized items of S, joined with spaces (section 4.13.2.2) }
function TLandrixXmlXPathEvaluator.JoinedText40(const S: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
var
  A: TLandrixXmlXPathSequence;
  B: TTextBuffer;
  T: TLandrixXmlUtf8;
  I: Integer;
begin
  A := Atomize(S);
  Result := '';
  if A.Count = 1 then
    Result := StringOf(A.Items[0]);
  if A.Count < 2 then
    Exit;
  BufInit(B, MaxInt);
  for I := 0 to A.Count - 1 do
  begin
    if I > 0 then
      BufAdd(B, ' ', 1);
    T := StringOf(A.Items[I]);
    BufAdd(B, PAnsiChar(T), TextLen(T));
  end;
  Result := BufText(B);
end;

{ The name V gives an element or an attribute; DefaultUri: the namespace of
  a string without a prefix }
procedure ReadNodeName(E: TLandrixXmlXPathEvaluator; const V: TLandrixXmlXPathSequence; Attribute: Boolean;
  const DefaultUri: TLandrixXmlUtf8; out Name: TNodeName40);
const
  What: array[Boolean] of string = ('element', 'attribute');
var
  A: TLandrixXmlXPathSequence;
  S, Rest: TLandrixXmlUtf8;
  Colon: Integer;
  Ok: Boolean;
begin
  A := E.Atomize(V);
  if (A.Count <> 1) or not (IsStringLike(A.Items[0].Kind) or (A.Items[0].Kind = xikQName)) then
    Fail('XPTY0004', 'the name of a constructed ' + What[Attribute] + ' is not one string or xs:QName');
  if A.Items[0].Kind = xikQName then
    Name := NodeName40(ItemQName(A.Items[0]).NamespaceUri, ItemQName(A.Items[0]).Prefix,
      ItemQName(A.Items[0]).LocalName)
  else
  begin
    S := NormalizeSpace(A.Items[0].Text);
    Name := NodeName40(DefaultUri, '', S);
    Ok := SplitBraced(S, Name.Uri, Rest);
    if not Ok then
      Rest := S;
    Colon := Integer(Pos(TLandrixXmlUtf8(':'), Rest));
    Name.Prefix := Copy(Rest, 1, Colon - 1);
    Name.Local := Copy(Rest, Colon + 1, MaxInt);
    if Ok then
      Ok := (Colon = 0) or (Name.Uri <> '')
    else if Colon > 0 then
      Ok := E.FExpr.LookupNamespace(Name.Prefix, Name.Uri)
    else
    begin
      Ok := True;
      Name.Uri := DefaultUri;
    end;
    if not Ok or not IsNCName40(Name.Local) or (Colon > 0) and not IsNCName40(Name.Prefix) then
      Fail('XQDY0074', '"' + LandrixXmlEscapeForMessage(S, 60) + '" is no name of an ' + What[Attribute]);
  end;
  if not NodeNameAllowed(Name, Attribute) then
    if Attribute then
      Fail('XQDY0044', 'a constructed attribute cannot be a namespace declaration, and xml belongs to its namespace')
    else
      Fail('XQDY0096', 'a constructed element cannot have the prefix xmlns, and xml belongs to its namespace');
end;

{ Adds the value of the content expression to B: that of a document, or
  (Element) the element Name (section 4.13.1) }
procedure AddContent(E: TLandrixXmlXPathEvaluator; B: TNodeBuilder40; const Content: TLandrixXmlXPathSequence;
  Element: Boolean; const Name: TNodeName40);
var
  S, Part: TLandrixXmlXPathSequence;
  Bindings: TNodeBindings40;
  Attributes: TNodeAttributes40;
  Source: TLandrixXmlXPathTree;
  Started: Boolean;
  Text: TLandrixXmlUtf8;
  Memo: Pointer;
  I, K, Node, Base: Integer;

  { before the first child }
  procedure Start;
  begin
    if Element and not Started then
      B.StartElement(Name, Bindings, Attributes, False);
    Started := True;
  end;

  procedure AddText;
  begin
    if Text = '' then
      Exit;
    Start;
    B.Tree.BuildText(Text);
  end;

  { attributes and namespaces belong to an element, before its children }
  procedure CheckPlace;
  begin
    if not Element then
      Fail('XPTY0004', 'an attribute or a namespace node in the content of a document');
    if Started then
      Fail('XQTY0024', 'an attribute or a namespace node after the children of a constructed element');
  end;

  procedure AddNamespace;
  var
    Prefix, Uri: TLandrixXmlUtf8;
    J: Integer;
  begin
    CheckPlace;
    Prefix := E.NamespacePrefix(Node);
    Uri := E.NamespaceUri(Node);
    if Prefix = 'xml' then
      Exit;
    if (Prefix = '') and (Name.Uri = '') then
      Fail('XQDY0102', 'a default namespace for a constructed element in no namespace');
    J := FindBinding(Bindings, Prefix);
    if J < 0 then
      AddBinding(Bindings, Prefix, Uri)
    else if Bindings.Uris[J] <> Uri then
      Fail('XQDY0102', 'two namespaces for the prefix "' + LandrixXmlEscapeForMessage(Prefix, 60) + '"');
  end;

  procedure AddAttribute;
  var
    N: TNodeName40;
    J: Integer;
  begin
    CheckPlace;
    N := NodeNameAt(Source, Node - Base);
    for J := 0 to Attributes.Count - 1 do
      if (Attributes.Items[J].Name.Local = N.Local) and (Attributes.Items[J].Name.Uri = N.Uri) then
        Fail('XQDY0025', 'two attributes with the name ' + LandrixXmlEscapeForMessage(PlanName(N.Uri, N.Local), 60));
    AddNodeAttribute(Attributes, N, Source.ValueUtf8(Node - Base));
  end;

begin
  Bindings.Prefixes := nil;
  Bindings.Uris := nil;
  Bindings.Count := 0;
  Attributes.Items := nil;
  Attributes.Count := 0;
  Started := False;
  S := LandrixXmlXPathEmpty;
  Memo := nil;
  try
    for I := 0 to Content.Count - 1 do
      if Content.Items[I].Kind = xikArray then
        E.AppendFlattened(S, Content.Items[I], Memo, False)
      else
        LandrixXmlXPathAppend(S, Content.Items[I]);
  finally
    FreeFlattenMemo(Memo);
  end;
  { the values of JNodes }
  if HasJNode(S) then
    S := LandrixXmlXPathFlattenArrays(E, S);
  for I := 0 to S.Count - 1 do
    if S.Items[I].Kind in LandrixXmlXPathFunctionItemKinds then
      Fail('XQTY0105', 'a function item or a map in the content of a constructed node');
  I := 0;
  while I < S.Count do
  begin
    if S.Items[I].Kind <> xikNode then
    begin
      Part := LandrixXmlXPathEmpty;
      while (I < S.Count) and (S.Items[I].Kind <> xikNode) do
      begin
        LandrixXmlXPathAppend(Part, S.Items[I]);
        Inc(I);
      end;
      Text := E.JoinedText40(Part);
      AddText;
      Continue;
    end;
    Node := S.Items[I].Node;
    Inc(I);
    if E.IsNamespaceNode(Node) then
    begin
      AddNamespace;
      Continue;
    end;
    Source := E.TreeOf(Node, Base);
    case Source.Kind[Node - Base] of
      xnkAttribute:
        AddAttribute;
      xnkText:
        begin
          Text := Source.ValueUtf8(Node - Base);
          AddText;
        end;
      xnkDocument:
        begin
          K := Source.FirstChild(Node - Base);
          if K >= 0 then
          begin
            Start;
            B.CopyChildren(Source, Node - Base);
          end;
        end;
    else
      Start;
      B.CopyNode(Source, Node - Base);
    end;
  end;
  Start;
  if Element then
    B.EndElement;
end;

{ V converted to an xs:NCName by the coercion rules: an xs:anyURI
  is taken as a string first }
function NodeNCName40(E: TLandrixXmlXPathEvaluator; const V: TLandrixXmlXPathSequence;
  const What: string): TLandrixXmlUtf8;
var
  S: TLandrixXmlXPathSequence;
begin
  S := V;
  if (S.Count = 1) and (S.Items[0].Kind = xikAnyUri) then
    S := E.CoerceValue(S, E.ParsedType('xs:string'), What);
  Result := E.CoerceValue(S, E.ParsedType('xs:NCName'), What).Items[0].Text;
end;

procedure TLandrixXmlXPathEvaluator.EvalConstructor(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Kind: TLandrixXmlXPathNodeKind;
  NameValue, Content: TLandrixXmlXPathSequence;
  Name: TNodeName40;
  Text: TLandrixXmlUtf8;
  B: TNodeBuilder40;
  I: Integer;
  Namespace: Boolean;

  procedure Finish(const BaseUri: TLandrixXmlUtf8);
  begin
    Output := LandrixXmlXPathNodeItem(B.Take(BaseUri));
  end;

begin
  Namespace := FNodes[Index].Op = LandrixXmlXPathNamespaceConstructor;
  Kind := xnkElement;
  if not Namespace then
    Kind := TLandrixXmlXPathNodeKind(FNodes[Index].Op);
  NameValue := LandrixXmlXPathEmpty;
  Content := LandrixXmlXPathEmpty;
  I := 0;
  if Namespace or (Kind in [xnkElement, xnkAttribute, xnkProcessingInstruction]) then
  begin
    NameValue := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
    I := 1;
  end;
  if Length(FNodes[Index].Children) > I then
    Content := Eval(FNodes[Index].Children[I], Context, Position, Size, ContextItem);
  if Namespace then
  begin
    NameValue := Atomize(NameValue);
    Name.Prefix := '';
    if (NameValue.Count > 1) or (NameValue.Count = 1) and not (IsStringLike(NameValue.Items[0].Kind) and
      (NameValue.Items[0].Text = '')) then
      Name.Prefix := NodeNCName40(Self, NameValue, 'the prefix of a namespace node');
    Content := Atomize(Content);
    if Content.Count > 1 then
      Fail('XPTY0004', 'the URI of a namespace node is not one value');
    Text := NormalizeSpace(JoinedText40(Content));
    if (Name.Prefix = 'xmlns') or (Text = '') or (Text = LandrixXmlNamespaceXmlns) or
      ((Name.Prefix = 'xml') <> (Text = LandrixXmlNamespaceXml)) then
      Fail('XQDY0101', 'a namespace node cannot bind the prefix "' + LandrixXmlEscapeForMessage(Name.Prefix, 60) +
        '" to "' + LandrixXmlEscapeForMessage(Text, 60) + '"');
    Output := LandrixXmlXPathNodeItem(AddNamespaceNode(Name.Prefix, Text));
    Exit;
  end;
  if Kind in [xnkElement, xnkAttribute] then
    ReadNodeName(Self, NameValue, Kind = xnkAttribute, FNodes[Index].NamespaceUri, Name)
  else if Kind = xnkProcessingInstruction then
  begin
    Name.Local := NodeNCName40(Self, Atomize(NameValue), 'the name of a processing instruction');
    if SameText(LandrixXmlUtf8ToString(Name.Local), 'xml') then
      Fail('XQDY0064', 'a processing instruction cannot have the name xml');
  end;
  if not (Kind in [xnkDocument, xnkElement]) then
  begin
    Text := JoinedText40(Content);
    { no text node without a value; an array may be without one }
    if (Kind = xnkText) and (Text = '') and (Atomize(Content).Count = 0) then
    begin
      Output := LandrixXmlXPathEmpty;
      Exit;
    end;
  end;
  B := TNodeBuilder40.Create(Self, Kind = xnkDocument, True);
  try
    case Kind of
      xnkDocument, xnkElement:
        begin
          AddContent(Self, B, Content, Kind = xnkElement, Name);
          Finish(FExpr.BaseUri);
        end;
      xnkAttribute:
        begin
          if (Name.Uri <> '') and (Name.Prefix = '') then
            if Name.Uri = LandrixXmlNamespaceXml then
              Name.Prefix := 'xml'
            else
              Name.Prefix := 'ns0';
          B.Tree.BuildAttribute(Name.Uri, Name.Prefix, Name.Local, AttributeText40(Name, Text));
          Finish('');
        end;
      xnkText:
        begin
          B.Tree.BuildText(Text);
          Finish('');
        end;
      xnkComment:
        begin
          if not CommentAllowed(Text) then
            Fail('XQDY0072', 'a comment with two hyphens in a row or one at its end');
          B.Tree.BuildComment(Text);
          Finish('');
        end;
      xnkProcessingInstruction:
        begin
          if Pos(TLandrixXmlUtf8('?>'), Text) > 0 then
            Fail('XQDY0026', 'a processing instruction that contains "?>"');
          I := 1;
          while (I <= TextLen(Text)) and (Text[I] in [#9, #10, #13, ' ']) do
            Inc(I);
          B.Tree.BuildProcessingInstruction(Name.Local, Copy(Text, I, MaxInt));
          Finish('');
        end;
    end;
  finally
    B.Free;
  end;
end;

{ --- fn:update ----------------------------------------------------------------- }

type
  TUpdateAction = (uaDelete, uaReplace, uaReplaceValue, uaRename, uaInsertBefore, uaInsertAfter);
  TUpdateActions = set of TUpdateAction;

  { One call of fn:update for an XML tree }
  TNodeUpdater = class
  private
    FEvaluator: TLandrixXmlXPathEvaluator;
    FSource: TLandrixXmlXPathTree;
    FBase, FOrigin: Integer;
    FGiven: TUpdateActions;
    FValues: array[TUpdateAction] of TLandrixXmlXPathSequence;
    { an action has a function that is called with the new node }
    FCalls: Boolean;
    { the selected nodes in document order; the next one, as the tree is
      walked in this order }
    FSelected: TLandrixXmlXPathIntArray;
    FNext: Integer;
    procedure Invalid(const Msg: string);
    procedure ReadActions(const Actions: TLandrixXmlXPathItem);
    procedure Select(const Nodes: TLandrixXmlXPathSequence);
    function BaseOf(Node: Integer): TLandrixXmlUtf8;
    function SelectedIn(First, Last: Integer): Boolean;
    function Operand(Action: TUpdateAction; Node: Integer): TLandrixXmlXPathSequence;
    procedure Contribute(const Items: TLandrixXmlXPathSequence; B: TNodeBuilder40; var List: TNodeAttributes40);
    procedure AddChanged(Tree: TLandrixXmlXPathTree; Node: Integer; B: TNodeBuilder40; var List: TNodeAttributes40);
    procedure AddSelected(Node: Integer; B: TNodeBuilder40; var List: TNodeAttributes40);
    procedure AddElement(Node: Integer; B: TNodeBuilder40);
    procedure AddChildren(Node: Integer; B: TNodeBuilder40);
  public
    constructor Create(AEvaluator: TLandrixXmlXPathEvaluator);
    function Update(const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
  end;

const
  UpdateActionNames: array[TUpdateAction] of string = ('delete', 'replace', 'replace-value', 'rename',
    'insert-before', 'insert-after');

constructor TNodeUpdater.Create(AEvaluator: TLandrixXmlXPathEvaluator);
begin
  inherited Create;
  FEvaluator := AEvaluator;
end;

procedure TNodeUpdater.Invalid(const Msg: string);
begin
  Fail('FOUP0004', 'update(): ' + Msg);
end;

procedure TNodeUpdater.ReadActions(const Actions: TLandrixXmlXPathItem);
var
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  A: TUpdateAction;
  I: Integer;
begin
  FEvaluator.CheckContainer(Actions);
  ItemMap(Actions).GetEntries(Keys, Values);
  for I := 0 to Integer(High(Keys)) do
    for A := Low(TUpdateAction) to High(TUpdateAction) do
      if Keys[I].Text = LandrixXmlStringToUtf8(UpdateActionNames[A]) then
      begin
        Include(FGiven, A);
        FValues[A] := SharedSequence(Values[I]);
        if (FValues[A].Count = 1) and (FValues[A].Items[0].Kind = xikFunction) then
          FCalls := True;
      end;
  if FGiven = [] then
    Invalid('there is no action');
  if ([uaDelete, uaReplace] * FGiven = [uaDelete, uaReplace]) or ([uaDelete, uaReplace] * FGiven <> []) and
    ([uaReplaceValue, uaRename] * FGiven <> []) then
    Invalid('delete and replace go only with insert-before and insert-after');
end;

procedure TNodeUpdater.Select(const Nodes: TLandrixXmlXPathSequence);
var
  S: TLandrixXmlXPathSequence;
  I, N, Base: Integer;
begin
  S := Nodes;
  S.Items := Copy(Nodes.Items, 0, Nodes.Count);
  FEvaluator.SortNodes(S);
  SetLength(FSelected, S.Count);
  for I := 0 to S.Count - 1 do
  begin
    N := -1;
    if not FEvaluator.IsNamespaceNode(S.Items[I].Node) and
      (FEvaluator.TreeOf(S.Items[I].Node, Base) = FSource) and (Base = FBase) then
      N := S.Items[I].Node - Base;
    if (FSource = nil) or (N <= FOrigin) or (N > FSource.SubtreeEnd[FOrigin]) then
      Fail('FOUP0003', 'update(): a selected node is no attribute or descendant of the node to be updated');
    FSelected[I] := N;
  end;
end;

{ the base URI around a node of the tree to be updated: xml:base of the node
  itself is copied and resolved against it }
function TNodeUpdater.BaseOf(Node: Integer): TLandrixXmlUtf8;
begin
  Node := FSource.Parent[Node];
  if Node < 0 then
    Result := FSource.BaseUri
  else if not NodeBaseUri(FSource, Node, Result) then
    Result := '';
end;

{ Whether one of the nodes First to Last is still to be updated }
function TNodeUpdater.SelectedIn(First, Last: Integer): Boolean;
begin
  Result := (FNext < Integer(Length(FSelected))) and (FSelected[FNext] >= First) and (FSelected[FNext] <= Last);
end;

{ The operand of Action for the new node Node }
function TNodeUpdater.Operand(Action: TUpdateAction; Node: Integer): TLandrixXmlXPathSequence;
var
  F: TLandrixXmlXPathSequence;
begin
  Result := FValues[Action];
  if (Result.Count <> 1) or (Result.Items[0].Kind <> xikFunction) then
    Exit;
  F := FEvaluator.CoerceValue(Result, FEvaluator.ParsedType('function(node()) as item()*'),
    'the action ' + UpdateActionNames[Action] + ' of update()');
  Result := FEvaluator.CallFunctionItem(F.Items[0], [LandrixXmlXPathNodeItem(Node)]);
end;

{ Adds the nodes that Items contribute in the place of a child (to B) or
  of an attribute (B = nil: to List) }
procedure TNodeUpdater.Contribute(const Items: TLandrixXmlXPathSequence; B: TNodeBuilder40;
  var List: TNodeAttributes40);
var
  Source: TLandrixXmlXPathTree;
  I, Node, Base: Integer;
begin
  for I := 0 to Items.Count - 1 do
  begin
    { a map or an array contributes its JNodes: none if it is empty }
    if (Items.Items[I].Kind = xikMap) and (ItemMap(Items.Items[I]).Count = 0) or
      (Items.Items[I].Kind = xikArray) and (ItemArray(Items.Items[I]).Count = 0) then
      Continue;
    if Items.Items[I].Kind <> xikNode then
      Invalid('only nodes can take the place of a node or be inserted next to it');
    Node := Items.Items[I].Node;
    if FEvaluator.IsNamespaceNode(Node) then
      Invalid('a namespace node cannot be inserted');
    Source := FEvaluator.TreeOf(Node, Base);
    if (B = nil) and (Source.Kind[Node - Base] = xnkDocument) and (Source.FirstChild(Node - Base) < 0) then
      Continue;
    if (B = nil) <> (Source.Kind[Node - Base] = xnkAttribute) then
      Invalid('only attributes can be next to an attribute, and only there');
    if B = nil then
      AddNodeAttribute(List, NodeNameAt(Source, Node - Base), Source.ValueUtf8(Node - Base))
    else
      B.CopyNode(Source, Node - Base);
  end;
end;

{ Adds the new node (the first one of Tree; Node: its number for the
  operands), changed by replace-value and rename }
procedure TNodeUpdater.AddChanged(Tree: TLandrixXmlXPathTree; Node: Integer; B: TNodeBuilder40;
  var List: TNodeAttributes40);
var
  Kind: TLandrixXmlXPathNodeKind;
  Name: TNodeName40;
  Value: TLandrixXmlUtf8;
  V: TLandrixXmlXPathSequence;
  Bindings: TNodeBindings40;
  Attributes: TNodeAttributes40;
  I: Integer;
begin
  Kind := Tree.Kind[0];
  Name := NodeName40('', '', '');
  if Kind in [xnkElement, xnkAttribute, xnkProcessingInstruction] then
    Name := NodeNameAt(Tree, 0);
  Value := '';
  if uaReplaceValue in FGiven then
    Value := FEvaluator.JoinedText40(Operand(uaReplaceValue, Node))
  else if Kind <> xnkElement then
    Value := Tree.ValueUtf8(0);
  if uaRename in FGiven then
  begin
    if not (Kind in [xnkElement, xnkAttribute, xnkProcessingInstruction]) then
      Invalid('only an element, an attribute or a processing instruction can be renamed');
    V := FEvaluator.Atomize(Operand(uaRename, Node));
    if (V.Count <> 1) or (V.Items[0].Kind <> xikQName) then
      Fail('XPTY0004', 'update(): the new name of a node is not one xs:QName');
    Name := NodeName40(ItemQName(V.Items[0]).NamespaceUri, ItemQName(V.Items[0]).Prefix,
      ItemQName(V.Items[0]).LocalName);
    if Kind = xnkProcessingInstruction then
    begin
      if (Name.Uri <> '') or SameText(LandrixXmlUtf8ToString(Name.Local), 'xml') then
        Invalid('the new name of a processing instruction has a namespace or is xml');
    end
    else if not NodeNameAllowed(Name, Kind = xnkAttribute) then
      Invalid('the new name of a node is one of a namespace declaration, or xml without its namespace');
  end;
  case Kind of
    xnkElement:
      begin
        ReadBindings(Tree, 0, Bindings);
        Attributes.Items := nil;
        Attributes.Count := 0;
        for I := 1 to Tree.AttributeCount[0] do
          AddNodeAttribute(Attributes, NodeNameAt(Tree, I), Tree.ValueUtf8(I));
        B.StartElement(Name, Bindings, Attributes, True);
        if uaReplaceValue in FGiven then
          B.Tree.BuildText(Value)
        else
          B.CopyChildren(Tree, 0);
        B.EndElement;
      end;
    xnkAttribute:
      AddNodeAttribute(List, Name, AttributeText40(Name, Value));
    xnkText:
      B.Tree.BuildText(Value);
    xnkComment:
      begin
        if not CommentAllowed(Value) then
          Invalid('a comment with two hyphens in a row or one at its end');
        B.Tree.BuildComment(Value);
      end;
    xnkProcessingInstruction:
      begin
        if Pos(TLandrixXmlUtf8('?>'), Value) > 0 then
          Invalid('a processing instruction that contains "?>"');
        B.Tree.BuildProcessingInstruction(Name.Local, Value);
      end;
  end;
end;

{ Adds what takes the place of the selected node Node, an attribute to List
  (B = nil), another one to B }
procedure TNodeUpdater.AddSelected(Node: Integer; B: TNodeBuilder40; var List: TNodeAttributes40);
var
  Own: TNodeBuilder40;
  Tree, Made: TLandrixXmlXPathTree;
  Number, Base: Integer;
begin
  Inc(FNext);
  Made := nil;
  Number := -1;
  Own := TNodeBuilder40.Create(FEvaluator, False, False);
  try
    if FSource.Kind[Node] = xnkElement then
      AddElement(Node, Own)
    else
      Own.CopyNode(FSource, Node);
    { a function may give the node back: the evaluator keeps it }
    if FCalls then
    begin
      Number := Own.Take(BaseOf(Node));
      Tree := FEvaluator.TreeOf(Number, Base);
    end
    else
    begin
      Made := Own.TakeTree;
      Tree := Made;
    end;
    if uaInsertBefore in FGiven then
      Contribute(Operand(uaInsertBefore, Number), B, List);
    if uaDelete in FGiven then
    begin
      if Operand(uaDelete, Number).Count > 0 then
        Invalid('the value of delete is not the empty sequence');
    end
    else if uaReplace in FGiven then
      Contribute(Operand(uaReplace, Number), B, List)
    else
      AddChanged(Tree, Number, B, List);
    if uaInsertAfter in FGiven then
      Contribute(Operand(uaInsertAfter, Number), B, List);
  finally
    Own.Free;
    Made.Free;
  end;
end;

{ Adds the new element for Node, a descendant or an attribute of which is
  selected, or which is itself }
procedure TNodeUpdater.AddElement(Node: Integer; B: TNodeBuilder40);
var
  Bindings: TNodeBindings40;
  Attributes: TNodeAttributes40;
  I, J: Integer;
  Changed: Boolean;
begin
  FEvaluator.EnterUser(@I);
  Inc(FEvaluator.FDepth);
  try
    Attributes.Items := nil;
    Attributes.Count := 0;
    Changed := False;
    for I := Node + 1 to Node + FSource.AttributeCount[Node] do
      if SelectedIn(I, I) then
      begin
        Changed := True;
        AddSelected(I, nil, Attributes);
      end
      else
        AddNodeAttribute(Attributes, NodeNameAt(FSource, I), FSource.ValueUtf8(I));
    if Changed then
      for I := 1 to Attributes.Count - 1 do
        for J := 0 to I - 1 do
          if (Attributes.Items[J].Name.Local = Attributes.Items[I].Name.Local) and
            (Attributes.Items[J].Name.Uri = Attributes.Items[I].Name.Uri) then
            Invalid('two attributes with the name ' + LandrixXmlEscapeForMessage(
              PlanName(Attributes.Items[I].Name.Uri, Attributes.Items[I].Name.Local), 60));
    ReadBindings(FSource, Node, Bindings);
    B.StartElement(NodeNameAt(FSource, Node), Bindings, Attributes, True);
    AddChildren(Node, B);
    B.EndElement;
  finally
    Dec(FEvaluator.FDepth);
  end;
end;

procedure TNodeUpdater.AddChildren(Node: Integer; B: TNodeBuilder40);
var
  None: TNodeAttributes40;
  I: Integer;
begin
  None.Items := nil;
  None.Count := 0;
  I := FSource.FirstChild(Node);
  while I >= 0 do
  begin
    if SelectedIn(I, I) then
      AddSelected(I, B, None)
    else if SelectedIn(I, FSource.SubtreeEnd[I]) then
      AddElement(I, B)
    else
      B.CopyNode(FSource, I);
    I := FSource.NextSibling[I];
  end;
end;

function TNodeUpdater.Update(const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  B: TNodeBuilder40;
  Node: Integer;
begin
  if Args[0].Items[0].Kind <> xikNode then
    Fail('XPTY0004', 'update(): a map or an array needs JNodes, which are not supported yet');
  ReadActions(Args[2].Items[0]);
  Node := Args[0].Items[0].Node;
  if not FEvaluator.IsNamespaceNode(Node) then
    FSource := FEvaluator.TreeOf(Node, FBase);
  FOrigin := Node - FBase;
  Select(FEvaluator.CallFunctionItem(Args[1].Items[0], [Args[0]]));
  if FSource = nil then
  begin
    Result := LandrixXmlXPathNodeItem(FEvaluator.AddNamespaceNode(FEvaluator.NamespacePrefix(Node),
      FEvaluator.NamespaceUri(Node)));
    Exit;
  end;
  B := TNodeBuilder40.Create(FEvaluator, FSource.Kind[FOrigin] = xnkDocument, False);
  try
    if FSelected = nil then
      B.CopyNode(FSource, FOrigin)
    else if FSource.Kind[FOrigin] = xnkDocument then
      AddChildren(FOrigin, B)
    else
      AddElement(FOrigin, B);
    Result := LandrixXmlXPathNodeItem(B.Take(BaseOf(FOrigin)));
  finally
    B.Free;
  end;
end;

function TLandrixXmlXPathEvaluator.CallUpdate40(const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  U: TNodeUpdater;
begin
  U := TNodeUpdater.Create(Self);
  try
    Result := U.Update(Args);
  finally
    U.Free;
  end;
end;
