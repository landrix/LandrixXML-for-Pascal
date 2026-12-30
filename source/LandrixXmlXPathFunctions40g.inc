{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: fn:element-to-map-plan, fn:element-to-map and
  fn:map-to-element of XPath 4.0 (profile xppXPath40 only; F&O 4.0, draft of
  16 December 2026, section 14.6). Every node is untyped here, so the rules
  for elements validated by a schema never apply. }

type
  TPlanLayout = (plNone, plEmpty, plEmptyPlus, plSimple, plSimplePlus, plList, plListPlus, plRecord, plSequence,
    plMixed, plXml, plError, plDeepSkip);
  TPlanLayouts = set of TPlanLayout;
  TPlanType = (ptNone, ptInteger, ptDecimal, ptDouble, ptBoolean, ptString, ptSkip);

  { What a plan says about one name; Child: the name of the children of the
    layouts list and list-plus as the plan writes names }
  TPlanEntry = record
    Layout: TPlanLayout;
    Child: TLandrixXmlUtf8;
    DataType: TPlanType;
  end;

  { What the rules of section 14.6.2 ask about the elements of one name, or
    those of section 14.6.3 about the values of one attribute name }
  TPlanFacts = record
    Name: TLandrixXmlUtf8;
    { an element without xsi:nil="true" }
    Seen: Boolean;
    Elements, Texts, NonSpace, Attributes: Boolean;
    { the name of the first child; Mixed: some child has another one }
    Child: TLandrixXmlUtf8;
    OtherChild: Boolean;
    { some element has more than one child, two of one name }
    Several, Repeated: Boolean;
    { the values so far; NotX: some value is no X }
    Values: Boolean;
    NotInteger, NotDecimal, NotDouble, NotBoolean, LeadingZero: Boolean;
  end;

  TPlanAttribute = record
    Uri, Prefix, Local, Value: TLandrixXmlUtf8;
  end;

  TPlanAttributes = array of TPlanAttribute;

  { What a key of a map stands for (section 14.6.12) }
  TKeyRole = (krContent, krComment, krInstruction, krAttribute, krElement);

  { One call of the functions of this file }
  TElementConverter = class
  private
    FEvaluator: TLandrixXmlXPathEvaluator;
    { for messages }
    FName: string;
    { the options; FPlan: the numbers in FEntries by name, nil for no plan }
    FPlan: TMapBuilder;
    FEntries: array of TPlanEntry;
    FMarker, FContentKey, FFormat: TLandrixXmlUtf8;
    FEscape, FLiberal: Boolean;
    { the tree read, with the number of its first node; the tree built }
    FTree: TLandrixXmlXPathTree;
    FBase: Integer;
    { the last parent (FParent) under which a child of an expanded name was
      seen }
    FSeenUnder: array of Integer;
    FParent: Integer;
    { the namespaces in scope of the element being built }
    FScopePrefixes, FScopeUris: TLandrixXmlUtf8Array;
    FScopeCount: Integer;
    procedure ReadPlan(const Plan: TLandrixXmlXPathSequence);
    function Entry(const PlanName: TLandrixXmlUtf8; out E: TPlanEntry): Boolean;
    { element-to-map }
    procedure SetTree(Node: Integer; out Index: Integer);
    function PlanNameOf(Index: Integer): TLandrixXmlUtf8;
    procedure AddElement(Element: Integer; var F: TPlanFacts);
    function KeyFor(const Uri, Prefix, Local: TLandrixXmlUtf8; Attribute: Boolean;
      Parent: Integer): TLandrixXmlUtf8;
    function KeyOf(Index, Parent: Integer): TLandrixXmlUtf8;
    function DataOf(const Value: TLandrixXmlUtf8; T: TPlanType): TLandrixXmlXPathItem;
    function LayoutFits(Element: Integer; const E: TPlanEntry): Boolean;
    function AttributeItems(Element: Integer; out Keys: TLandrixXmlUtf8Array;
      out Items: TLandrixXmlXPathItems): Integer;
    function MapOf(Element: Integer; const E: TPlanEntry): TLandrixXmlXPathItem;
    function ArrayOf(Element: Integer; const E: TPlanEntry): TLandrixXmlXPathItem;
    function Laid(Element: Integer; const E: TPlanEntry): TLandrixXmlXPathItem;
    function Converted(Element: Integer; out Item: TLandrixXmlXPathItem): Boolean;
    { map-to-element }
    procedure Invalid(const Msg: string);
    procedure EntriesOf(const Map: TLandrixXmlXPathItem; out Keys: TLandrixXmlXPathItems;
      out Values: TArrayMembers);
    function Decoded(const Key: TLandrixXmlUtf8; Attribute, Top: Boolean; const ParentUri: TLandrixXmlUtf8;
      out Uri, Prefix, Local: TLandrixXmlUtf8): Boolean;
    procedure Roles(const Keys: TLandrixXmlXPathItems; Member: Boolean; out Content: Integer;
      out Marker: TLandrixXmlUtf8);
    function RoleOf(const Keys: TLandrixXmlXPathItems; I, Content: Integer; const Marker: TLandrixXmlUtf8;
      Member: Boolean): TKeyRole;
    function Matches(const Item: TLandrixXmlXPathItem; const E: TPlanEntry; const Uri: TLandrixXmlUtf8;
      Member: Boolean): Boolean;
    function Selected(const V: TLandrixXmlXPathSequence; const Uri, Local: TLandrixXmlUtf8; Member: Boolean;
      out Item: TLandrixXmlXPathItem; out E: TPlanEntry): Boolean;
    function AllMatch(const Members: TArrayMembers; const Uri, Local: TLandrixXmlUtf8): Boolean;
    function TextOf(const V: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
    function PrefixInScope(const Prefix: TLandrixXmlUtf8; out Uri: TLandrixXmlUtf8): Boolean;
    procedure Declare(Tree: TLandrixXmlXPathTree; const Prefix, Uri: TLandrixXmlUtf8);
    procedure StartElement(Tree: TLandrixXmlXPathTree; const Uri, Prefix, Local: TLandrixXmlUtf8;
      var Attributes: TPlanAttributes; Count: Integer);
    procedure AddAttribute(var Attributes: TPlanAttributes; var Count: Integer; const Key: TLandrixXmlUtf8;
      const V: TLandrixXmlXPathSequence);
    procedure AddNil(var Attributes: TPlanAttributes; var Count: Integer);
    procedure CopyParsed(Tree: TLandrixXmlXPathTree; const Text: TLandrixXmlUtf8);
    procedure BuildFromMap(Tree: TLandrixXmlXPathTree; const Item: TLandrixXmlXPathItem;
      const Uri, Prefix, Local: TLandrixXmlUtf8; const E: TPlanEntry);
    procedure BuildFromArray(Tree: TLandrixXmlXPathTree; const Item: TLandrixXmlXPathItem;
      const Uri, Prefix, Local: TLandrixXmlUtf8);
    procedure Build(Tree: TLandrixXmlXPathTree; const V: TLandrixXmlXPathSequence;
      const Uri, Prefix, Local: TLandrixXmlUtf8; Member: Boolean);
  public
    constructor Create(Evaluator: TLandrixXmlXPathEvaluator; const AName: string);
    destructor Destroy; override;
    procedure ReadOptions(const Options: TLandrixXmlXPathSequence);
    function PlanFor(const Input: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    function ToMap(Node: Integer): TLandrixXmlXPathSequence;
    function ToElement(const Map: TLandrixXmlXPathItem): Integer;
  end;

const
  XsiNamespace = 'http://www.w3.org/2001/XMLSchema-instance';

  PlanLayoutNames: array[plEmpty .. plDeepSkip] of string = ('empty', 'empty-plus', 'simple', 'simple-plus', 'list',
    'list-plus', 'record', 'sequence', 'mixed', 'xml', 'error', 'deep-skip');
  PlanTypeNames: array[ptInteger .. ptSkip] of string = ('integer', 'decimal', 'double', 'boolean', 'string', 'skip');

  ListLayouts: TPlanLayouts = [plList, plListPlus];
  SimpleLayouts: TPlanLayouts = [plSimple, plSimplePlus];

  { what a value may be without a plan, in this order }
  GuessedLayouts: array[0..3] of TPlanLayout = (plSimple, plSimplePlus, plRecord, plMixed);

{ --- names --------------------------------------------------------------------- }

function IsNCName40(const S: TLandrixXmlUtf8): Boolean;
begin
  Result := (Pos(TLandrixXmlUtf8(':'), S) = 0) and (LandrixXmlCheckName(PAnsiChar(S), TextLen(S)) < 0);
end;

{ the name as the keys of a plan write it }
function PlanName(const Uri, Local: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  if Uri = '' then
    Result := Local
  else
    Result := 'Q' + AnsiChar(123) + Uri + AnsiChar(125) + Local;
end;

{ S as Q, a URI in braces and the rest, whatever that is; False if it does
  not have that form }
function SplitBraced(const S: TLandrixXmlUtf8; out Uri, Rest: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  Uri := '';
  Rest := '';
  if (TextLen(S) < 3) or (S[1] <> 'Q') or (Ord(S[2]) <> 123) then
    Exit;
  I := 3;
  while (I <= TextLen(S)) and not (Ord(S[I]) in [123, 125]) do
    Inc(I);
  if (I > TextLen(S)) or (Ord(S[I]) = 123) then
    Exit;
  Uri := NormalizeSpace(Copy(S, 3, I - 3));
  Rest := Copy(S, I + 1, MaxInt);
  Result := True;
end;

{ the parts of a name as PlanName writes it }
procedure SplitPlanName(const Name: TLandrixXmlUtf8; out Uri, Local: TLandrixXmlUtf8);
begin
  if not SplitBraced(Name, Uri, Local) then
    Local := Name;
end;

{ S as PlanName writes it; False if it is no name of a plan (also with an
  empty URI in braces) }
function CanonicalPlanName(const S: TLandrixXmlUtf8; out Name: TLandrixXmlUtf8): Boolean;
var
  Uri, Local: TLandrixXmlUtf8;
begin
  SplitPlanName(S, Uri, Local);
  Name := PlanName(Uri, Local);
  Result := IsNCName40(Local) and ((Uri <> '') or (Local = S));
end;

{ The key Key as a local name with the option escape-names }
function EscapedName(const Key: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  B: TTextBuffer;
  I, N, Len: Integer;
  C: Cardinal;
  Hex: TLandrixXmlUtf8;
begin
  Len := TextLen(Key);
  if Len = 0 then
  begin
    Result := '_x_';
    Exit;
  end;
  BufInit(B, MaxInt);
  I := 1;
  while I <= Len do
  begin
    N := LandrixXmlDecodeUtf8(PAnsiChar(Key) + I - 1, Len - I + 1, C);
    if N = 0 then
    begin
      N := 1;
      C := $FFFD;
    end;
    if (C <> Ord(':')) and (LandrixXmlIsNameStartChar(C) or ((I > 1) and LandrixXmlIsNameChar(C))) and
      not ((C = Ord('_')) and (I < Len) and (Key[I + 1] = 'x')) then
      BufAdd(B, PAnsiChar(Key) + I - 1, N)
    else
    begin
      if C > $FFFF then
        Hex := LandrixXmlStringToUtf8('_x' + IntToHex(Integer(C), 6) + '_')
      else
        Hex := LandrixXmlStringToUtf8('_x' + IntToHex(Integer(C), 4) + '_');
      BufAdd(B, PAnsiChar(Hex), TextLen(Hex));
    end;
    Inc(I, N);
  end;
  Result := BufText(B);
end;

{ The key EscapedName makes Local of, Local if there is none }
function UnescapedName(const Local: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  B: TTextBuffer;
  I, K, Len, Digits: Integer;
  C: Cardinal;
  Bytes: array[0..3] of AnsiChar;
begin
  Result := Local;
  if Pos(TLandrixXmlUtf8('_x'), Local) = 0 then
    Exit;
  if Local = '_x_' then
  begin
    Result := '';
    Exit;
  end;
  Len := TextLen(Local);
  BufInit(B, MaxInt);
  I := 1;
  while I <= Len do
  begin
    Digits := 0;
    C := 0;
    if (Local[I] = '_') and (I < Len) and (Local[I + 1] = 'x') then
    begin
      K := I + 2;
      while (K <= Len) and (Digits < 6) and (Local[K] in ['0'..'9', 'A'..'F']) do
      begin
        if Local[K] <= '9' then
          C := C * 16 + Cardinal(Ord(Local[K]) - Ord('0'))
        else
          C := C * 16 + Cardinal(Ord(Local[K]) - Ord('A') + 10);
        Inc(K);
        Inc(Digits);
      end;
      if not (Digits in [4, 6]) or (K > Len) or (Local[K] <> '_') or not LandrixXmlIsXmlChar(C) then
        Digits := 0;
    end;
    if Digits = 0 then
    begin
      BufAdd(B, PAnsiChar(Local) + I - 1, 1);
      Inc(I);
    end
    else
    begin
      BufAdd(B, @Bytes[0], LandrixXmlEncodeUtf8(C, @Bytes[0]));
      Inc(I, Digits + 3);
    end;
  end;
  Result := BufText(B);
  if EscapedName(Result) <> Local then
    Result := Local;
end;

{ S with U+FFFD for each character XML 1.0 does not allow }
function CleanText(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  B: TTextBuffer;
  I, N, Len: Integer;
  C: Cardinal;
  Bytes: array[0..7] of AnsiChar;
  Bad: Boolean;
begin
  Len := TextLen(S);
  Bad := False;
  I := 1;
  while (I <= Len) and not Bad do
  begin
    { only U+0001 to U+001F, U+FFFE and U+FFFF }
    Bad := (S[I] < ' ') and not (S[I] in [#9, #10, #13]) or
      (S[I] = AnsiChar($EF)) and (I + 2 <= Len) and (S[I + 1] = AnsiChar($BF)) and (S[I + 2] >= AnsiChar($BE));
    Inc(I);
  end;
  Result := S;
  if not Bad then
    Exit;
  BufInit(B, MaxInt);
  I := 1;
  while I <= Len do
  begin
    N := LandrixXmlDecodeUtf8(PAnsiChar(S) + I - 1, Len - I + 1, C);
    if (N > 0) and LandrixXmlIsXmlChar(C) then
      BufAdd(B, PAnsiChar(S) + I - 1, N)
    else
    begin
      BufAdd(B, @Bytes[0], LandrixXmlEncodeUtf8($FFFD, @Bytes[0]));
      if N = 0 then
        N := 1;
    end;
    Inc(I, N);
  end;
  Result := BufText(B);
end;

{ --- the type of a value (section 14.6.3) --------------------------------------- }

{ Adds Value to the values of F }
procedure AddValue(const Value: TLandrixXmlUtf8; var F: TPlanFacts);
var
  S: TLandrixXmlUtf8;
  I, Len, Digits, Points: Integer;
  Number: Boolean;
  Item: TLandrixXmlXPathItem;
begin
  F.Values := True;
  S := Trimmed(Value);
  Len := TextLen(S);
  if (S <> 'true') and (S <> 'false') and (S <> '0') and (S <> '1') then
    F.NotBoolean := True;
  if F.NotDouble then
    Exit;
  if (Len > 1) and (S[1] = '0') and (S[2] in ['0'..'9']) then
    F.LeadingZero := True;
  I := 1;
  if (Len > 0) and (S[1] in ['+', '-']) then
    I := 2;
  Digits := 0;
  Points := 0;
  while (I <= Len) and (S[I] in ['0'..'9', '.']) do
  begin
    if S[I] = '.' then
      Inc(Points)
    else
      Inc(Digits);
    Inc(I);
  end;
  if (Digits = 0) or (Points > 1) then
    F.NotDouble := True
  else if I <= Len then
  begin
    { a double with an exponent; one too large is infinite }
    F.NotInteger := True;
    F.NotDecimal := True;
    Number := S[I] in ['e', 'E'];
    if Number then
    begin
      Item := StringItem(xikUntypedAtomic, S);
      Number := Castable(Item, xikDouble, False) and
        not LandrixXmlDoubleIsInfinite(ItemDouble(CastTo(Item, xikDouble, False)));
    end;
    if not Number then
      F.NotDouble := True;
  end
  else if Points > 0 then
    F.NotInteger := True;
end;

function TypeOfFacts(const F: TPlanFacts): TPlanType;
begin
  Result := ptString;
  if not F.Values then
    Exit;
  if not F.NotDouble then
  begin
    if not F.NotInteger then
    begin
      if not F.LeadingZero then
        Result := ptInteger;
    end
    else if not F.NotDecimal then
      Result := ptDecimal
    else
      Result := ptDouble;
  end
  else if not F.NotBoolean then
    Result := ptBoolean;
end;

procedure ClearFacts(out F: TPlanFacts; const Name: TLandrixXmlUtf8);
begin
  F.Name := Name;
  F.Seen := False;
  F.Elements := False;
  F.Texts := False;
  F.NonSpace := False;
  F.Attributes := False;
  F.Child := '';
  F.OtherChild := False;
  F.Several := False;
  F.Repeated := False;
  F.Values := False;
  F.NotInteger := False;
  F.NotDecimal := False;
  F.NotDouble := False;
  F.NotBoolean := False;
  F.LeadingZero := False;
end;

{ The layout the rules of section 14.6.2 select }
function LayoutOfFacts(const F: TPlanFacts): TPlanLayout;
const
  Plus: array[Boolean, 0..2] of TPlanLayout = ((plEmpty, plSimple, plList), (plEmptyPlus, plSimplePlus, plListPlus));
begin
  if not F.Seen then
    Result := plMixed
  else if not F.Elements then
    Result := Plus[F.Attributes, Ord(F.Texts)]
  else if F.NonSpace then
    Result := plMixed
  else if F.Several and not F.OtherChild then
    Result := Plus[F.Attributes, 2]
  else if F.Repeated then
    Result := plSequence
  else
    Result := plRecord;
end;

{ --- options -------------------------------------------------------------------- }

constructor TElementConverter.Create(Evaluator: TLandrixXmlXPathEvaluator; const AName: string);
begin
  inherited Create;
  FEvaluator := Evaluator;
  FName := AName;
  FMarker := '@';
  FContentKey := '#content';
  FFormat := 'default';
end;

destructor TElementConverter.Destroy;
begin
  FPlan.Free;
  inherited Destroy;
end;

procedure TElementConverter.ReadOptions(const Options: TLandrixXmlXPathSequence);
var
  Fields: TLandrixXmlXPathSequences;

  procedure Text(I: Integer; var Value: TLandrixXmlUtf8);
  begin
    if Fields[I].Count > 0 then
      Value := FEvaluator.ConvertTo(Fields[I], OptionStringType, FName, False).Items[0].Text;
  end;

begin
  if Options.Count = 0 then
    Exit;
  FEvaluator.ReadRecord40(Options.Items[0], ['!plan', '!attribute-marker', '!content-key', '!name-format',
    '!escape-names', '!liberal'], FName, Fields);
  Text(1, FMarker);
  Text(2, FContentKey);
  FFormat := FEvaluator.OptionText40(Fields[3], ['default', 'lexical', 'local', 'eqname'], 'name-format', FName);
  FEscape := FEvaluator.OptionFlag40(Fields[4], FName);
  FLiberal := FEvaluator.OptionFlag40(Fields[5], FName);
  if Fields[0].Count > 0 then
    ReadPlan(Fields[0]);
end;

{ The option plan (section 14.6.5) }
procedure TElementConverter.ReadPlan(const Plan: TLandrixXmlXPathSequence);
var
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  Fields: TLandrixXmlXPathSequences;
  V: TLandrixXmlXPathSequence;
  E: TPlanEntry;
  Key, Name: TLandrixXmlUtf8;
  Attribute, Known: Boolean;
  I, Count: Integer;

  procedure Bad(const Msg: string);
  begin
    Fail('XPTY0004', FName + ': the plan entry "' + LandrixXmlEscapeForMessage(Key, 60) + '" ' + Msg);
  end;

  { the value of a field, a string or none }
  function Text(const Field: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
  begin
    Result := '';
    if Field.Count = 0 then
      Exit;
    { atomizing a map would be another error }
    if Field.Items[0].Kind in [xikMap, xikArray, xikFunction] then
      Bad('has a value that is no string');
    Result := FEvaluator.ConvertTo(Field, OptionStringType, FName, False).Items[0].Text;
  end;

  procedure ReadType(const Field: TLandrixXmlXPathSequence; Last: TPlanType);
  var
    T: TPlanType;
    S: TLandrixXmlUtf8;
  begin
    if Field.Count = 0 then
      Exit;
    S := Text(Field);
    for T := ptInteger to Last do
      if LandrixXmlStringToUtf8(PlanTypeNames[T]) = S then
        E.DataType := T;
    if E.DataType = ptNone then
      Bad('has a type that is not allowed');
  end;

  procedure ReadLayout;
  var
    L: TPlanLayout;
    S: TLandrixXmlUtf8;
  begin
    S := Text(Fields[0]);
    for L := plEmpty to plDeepSkip do
      if LandrixXmlStringToUtf8(PlanLayoutNames[L]) = S then
        E.Layout := L;
    if E.Layout = plNone then
      Bad('has no layout, or one that is not allowed');
    if (E.Layout in ListLayouts) <> (Fields[1].Count > 0) then
      Bad('has the layout ' + PlanLayoutNames[E.Layout] + ', which does not go with its entry "child"');
    if (Fields[1].Count > 0) and not CanonicalPlanName(Text(Fields[1]), E.Child) then
      Bad('has a child that is no name');
    if (Fields[2].Count > 0) and not (E.Layout in SimpleLayouts) then
      Bad('has a type with the layout ' + PlanLayoutNames[E.Layout]);
    ReadType(Fields[2], ptString);
  end;

begin
  if (Plan.Count <> 1) or (Plan.Items[0].Kind <> xikMap) then
    Fail('XPTY0004', FName + ': the option plan is no map');
  FPlan := TMapBuilder.Create(FEvaluator);
  FEvaluator.CheckContainer(Plan.Items[0]);
  ItemMap(Plan.Items[0]).GetEntries(Keys, Values);
  SetLength(FEntries, Length(Keys));
  Count := 0;
  for I := 0 to Integer(High(Keys)) do
  begin
    if not IsStringLike(Keys[I].Kind) then
      Fail('XPTY0004', FName + ': the plan has a key that is no string');
    Key := Keys[I].Text;
    V := SharedSequence(Values[I]);
    if (V.Count <> 1) or (V.Items[0].Kind <> xikMap) then
      Bad('is no map');
    Attribute := Copy(Key, 1, 1) = '@';
    if Attribute then
    begin
      Known := CanonicalPlanName(Copy(Key, 2, MaxInt), Name);
      Name := '@' + Name;
    end
    else
    begin
      Known := CanonicalPlanName(Key, Name) or (Key = '*');
      if Key = '*' then
        Name := Key;
    end;
    { another key is ignored }
    if not Known then
      Continue;
    E.Layout := plNone;
    E.Child := '';
    E.DataType := ptNone;
    if Attribute then
    begin
      FEvaluator.ReadRecord40(V.Items[0], ['type'], FName, Fields);
      ReadType(Fields[0], ptSkip);
    end
    else
    begin
      FEvaluator.ReadRecord40(V.Items[0], ['!layout', 'child', 'type'], FName, Fields);
      ReadLayout;
    end;
    FEntries[Count] := E;
    FPlan.Add(StringItem(xikString, Name), SingleSeq(IntegerItemOf(Count)), True);
    Inc(Count);
  end;
end;

{ The entry of the plan for PlanName }
function TElementConverter.Entry(const PlanName: TLandrixXmlUtf8; out E: TPlanEntry): Boolean;
var
  V: TLandrixXmlXPathSequence;
begin
  E.Layout := plNone;
  E.Child := '';
  E.DataType := ptNone;
  Result := (FPlan <> nil) and FPlan.Get(StringItem(xikString, PlanName), V);
  if Result then
    E := FEntries[Integer(V.Items[0].Bits)];
end;

{ --- fn:element-to-map-plan ------------------------------------------------------- }

{ Makes the tree of Node the one that is read }
procedure TElementConverter.SetTree(Node: Integer; out Index: Integer);
begin
  FTree := FEvaluator.TreeOf(Node, FBase);
  Index := Node - FBase;
end;

{ the name of an element or, with @, of an attribute }
function TElementConverter.PlanNameOf(Index: Integer): TLandrixXmlUtf8;
begin
  Result := PlanName(FTree.NamespaceUriUtf8(Index), FTree.LocalNameUtf8(Index));
  if FTree.Kind[Index] = xnkAttribute then
    Result := '@' + Result;
end;

{ Adds what the rules ask about Element to F }
procedure TElementConverter.AddElement(Element: Integer; var F: TPlanFacts);
var
  I, Id, Children: Integer;
  Name: TLandrixXmlUtf8;
begin
  F.Seen := True;
  for I := Element + 1 to Element + FTree.AttributeCount[Element] do
    if FTree.NamespaceUriUtf8(I) <> XsiNamespace then
      F.Attributes := True;
  Children := 0;
  Inc(FParent);
  I := FTree.FirstChild(Element);
  while I >= 0 do
  begin
    case FTree.Kind[I] of
      xnkText:
        begin
          F.Texts := True;
          if not F.NonSpace then
            F.NonSpace := Trimmed(FTree.ValueUtf8(I)) <> '';
        end;
      xnkElement:
        begin
          Inc(Children);
          { the name of the first child, and whether there are others }
          if not F.OtherChild then
          begin
            Name := PlanNameOf(I);
            if not F.Elements then
              F.Child := Name
            else if Name <> F.Child then
              F.OtherChild := True;
          end;
          F.Elements := True;
          Id := FTree.ExpandedName[I];
          if Id > Integer(High(FSeenUnder)) then
            SetLength(FSeenUnder, Id * 2 + 16);
          if FSeenUnder[Id] = FParent then
            F.Repeated := True;
          FSeenUnder[Id] := FParent;
        end;
    end;
    I := FTree.NextSibling[I];
  end;
  if Children > 1 then
    F.Several := True;
  if Children = 0 then
    AddValue(FTree.StringValueUtf8(Element), F);
end;

function TElementConverter.PlanFor(const Input: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
var
  Facts: array[Boolean] of array of TPlanFacts;
  Counts: array[Boolean] of Integer;
  Names, B: TMapBuilder;
  Fields: array[0..2] of TLandrixXmlXPathSequence;
  L: TPlanLayout;
  ElementRecord, AttributeRecord, Place, N, I, K: Integer;

  { the number of the facts of the name of node Index }
  function Number(Index: Integer; Attribute: Boolean): Integer;
  var
    Key: TLandrixXmlXPathItem;
    V: TLandrixXmlXPathSequence;
  begin
    Key := StringItem(xikString, PlanNameOf(Index));
    if Names.Get(Key, V) then
    begin
      Result := Integer(V.Items[0].Bits);
      Exit;
    end;
    Result := Counts[Attribute];
    if Result > Integer(High(Facts[Attribute])) then
      SetLength(Facts[Attribute], Result * 2 + 8);
    ClearFacts(Facts[Attribute][Result], Key.Text);
    Inc(Counts[Attribute]);
    Names.Add(Key, SingleSeq(IntegerItemOf(Result)), False);
  end;

  { xsi:nil="true" }
  function Nil40(Element: Integer): Boolean;
  var
    J: Integer;
    S: TLandrixXmlUtf8;
  begin
    Result := False;
    for J := Element + 1 to Element + FTree.AttributeCount[Element] do
      if (FTree.LocalNameUtf8(J) = 'nil') and (FTree.NamespaceUriUtf8(J) = XsiNamespace) then
      begin
        S := Trimmed(FTree.ValueUtf8(J));
        Result := (S = 'true') or (S = '1');
      end;
  end;

  function TypeField(T: TPlanType): TLandrixXmlXPathSequence;
  begin
    Result := LandrixXmlXPathStringItem(LandrixXmlStringToUtf8(PlanTypeNames[T]));
  end;

begin
  Counts[False] := 0;
  Counts[True] := 0;
  B := nil;
  Names := TMapBuilder.Create(FEvaluator);
  try
    for I := 0 to Input.Count - 1 do
    begin
      SetTree(Input.Items[I].Node, N);
      for K := N to FTree.SubtreeEnd[N] do
        case FTree.Kind[K] of
          xnkElement:
            begin
              Place := Number(K, False);
              if not Nil40(K) then
                AddElement(K, Facts[False][Place]);
            end;
          xnkAttribute:
            if FTree.NamespaceUriUtf8(K) <> XsiNamespace then
            begin
              { a statement of its own: Number may move the array }
              Place := Number(K, True);
              AddValue(FTree.ValueUtf8(K), Facts[True][Place]);
            end;
        end;
    end;
    ElementRecord := FEvaluator.RecordNumber('element-conversion-plan-record');
    AttributeRecord := FEvaluator.RecordNumber('attribute-conversion-plan-record');
    B := TMapBuilder.Create(FEvaluator);
    for I := 0 to Counts[False] - 1 do
    begin
      L := LayoutOfFacts(Facts[False][I]);
      Fields[0] := LandrixXmlXPathStringItem(LandrixXmlStringToUtf8(PlanLayoutNames[L]));
      Fields[1] := LandrixXmlXPathEmpty;
      Fields[2] := LandrixXmlXPathEmpty;
      if L in ListLayouts then
        Fields[1] := LandrixXmlXPathStringItem(Facts[False][I].Child);
      if L in SimpleLayouts then
        Fields[2] := TypeField(TypeOfFacts(Facts[False][I]));
      B.Add(StringItem(xikString, Facts[False][I].Name), SingleSeq(FEvaluator.MakeRecord40(ElementRecord, Fields)),
        True);
    end;
    for I := 0 to Counts[True] - 1 do
      B.Add(StringItem(xikString, Facts[True][I].Name), SingleSeq(FEvaluator.MakeRecord40(AttributeRecord,
        [TypeField(TypeOfFacts(Facts[True][I]))])), True);
    Result := B.Freeze;
  finally
    B.Free;
    Names.Free;
  end;
end;

{ --- fn:element-to-map ------------------------------------------------------------ }

{ A name as a key, without the marker of an attribute (section 14.6.8);
  Parent: the parent of an element, -1 for the one at the top }
function TElementConverter.KeyFor(const Uri, Prefix, Local: TLandrixXmlUtf8; Attribute: Boolean;
  Parent: Integer): TLandrixXmlUtf8;
var
  Name: TLandrixXmlUtf8;
begin
  Name := Local;
  if FEscape then
    Name := UnescapedName(Local);
  if Attribute and (Uri = LandrixXmlNamespaceXml) then
    Result := 'xml:' + Name
  else if (FFormat = 'lexical') and (Prefix <> '') then
    Result := Prefix + ':' + Name
  else if (FFormat = 'lexical') or (FFormat = 'local') then
    Result := Name
  else if (FFormat <> 'default') or Attribute or (Parent < 0) then
    Result := PlanName(Uri, Name)
  else if Uri = FTree.NamespaceUriUtf8(Parent) then
    Result := Name
  else
    Result := 'Q' + AnsiChar(123) + Uri + AnsiChar(125) + Name;
end;

function TElementConverter.KeyOf(Index, Parent: Integer): TLandrixXmlUtf8;
begin
  Result := KeyFor(FTree.NamespaceUriUtf8(Index), FTree.PrefixUtf8(Index), FTree.LocalNameUtf8(Index),
    FTree.Kind[Index] = xnkAttribute, Parent);
end;

{ Value as an item of the type T of the plan, ptNone for the one it looks
  like (section 14.6.9) }
function TElementConverter.DataOf(const Value: TLandrixXmlUtf8; T: TPlanType): TLandrixXmlXPathItem;
const
  Kinds: array[ptInteger .. ptBoolean] of TLandrixXmlXPathItemKind = (xikInteger, xikDecimal, xikDouble, xikBoolean);
var
  F: TPlanFacts;
begin
  Result := StringItem(xikUntypedAtomic, Value);
  if (T = ptString) or (Trimmed(Value) = '') then
    Exit;
  if T = ptNone then
  begin
    ClearFacts(F, '');
    AddValue(Value, F);
    T := TypeOfFacts(F);
  end;
  if T = ptString then
    Exit;
  if Castable(Result, Kinds[T], False) then
    Result := CastTo(Result, Kinds[T], False)
  else if not FLiberal then
    Fail('FOJS0010', FName + ': "' + LandrixXmlEscapeForMessage(Value, 60) + '" is not of the type ' +
      PlanTypeNames[T] + ' of the plan');
end;

{ Whether the layout of E can represent Element }
function TElementConverter.LayoutFits(Element: Integer; const E: TPlanEntry): Boolean;
var
  I: Integer;
begin
  Result := True;
  if E.Layout in [plMixed, plXml, plDeepSkip] then
    Exit;
  Result := False;
  I := FTree.FirstChild(Element);
  while I >= 0 do
  begin
    case FTree.Kind[I] of
      xnkText:
        if not (E.Layout in SimpleLayouts) and (Trimmed(FTree.ValueUtf8(I)) <> '') then
          Exit;
      xnkElement:
        if (E.Layout in SimpleLayouts + [plEmpty, plEmptyPlus]) or
          (E.Layout in ListLayouts) and (PlanNameOf(I) <> E.Child) then
          Exit;
    end;
    I := FTree.NextSibling[I];
  end;
  Result := True;
end;

{ The attributes of Element that are not left out: their names (without the
  marker) and values; the number of them }
function TElementConverter.AttributeItems(Element: Integer; out Keys: TLandrixXmlUtf8Array;
  out Items: TLandrixXmlXPathItems): Integer;
var
  I: Integer;
  E: TPlanEntry;
begin
  Result := 0;
  Keys := nil;
  Items := nil;
  SetLength(Keys, FTree.AttributeCount[Element]);
  SetLength(Items, FTree.AttributeCount[Element]);
  for I := Element + 1 to Element + FTree.AttributeCount[Element] do
  begin
    if FTree.NamespaceUriUtf8(I) = XsiNamespace then
      Continue;
    Entry(PlanNameOf(I), E);
    if E.DataType = ptSkip then
      Continue;
    Keys[Result] := KeyOf(I, -1);
    Items[Result] := DataOf(FTree.ValueUtf8(I), E.DataType);
    Inc(Result);
  end;
end;

{ The layouts empty-plus, simple-plus, list-plus and record }
function TElementConverter.MapOf(Element: Integer; const E: TPlanEntry): TLandrixXmlXPathItem;
var
  HasChild: Boolean;
  B, Children: TMapBuilder;
  List: TArrayBuilder;
  Names, Repeated: TLandrixXmlUtf8Array;
  Items: TLandrixXmlXPathItems;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  V: TLandrixXmlXPathSequence;
  Item: TLandrixXmlXPathItem;
  Marker, Key, Uri: TLandrixXmlUtf8;
  RepeatedCount, Count, I, K: Integer;

  { adds an entry; the values of one key follow each other until Join }
  procedure Put(const Name: TLandrixXmlUtf8; const Value: TLandrixXmlXPathItem);
  var
    Before: Integer;
  begin
    Before := B.Count;
    B.Combine(StringItem(xikString, Name), SingleSeq(Value));
    if B.Count > Before then
      Exit;
    if RepeatedCount > Integer(High(Repeated)) then
      SetLength(Repeated, RepeatedCount * 2 + 4);
    Repeated[RepeatedCount] := Name;
    Inc(RepeatedCount);
  end;

  { an array of the values of a key that has several }
  procedure Join(const Name: TLandrixXmlUtf8);
  var
    Joined: TLandrixXmlXPathSequence;
    J: Integer;
  begin
    if not B.Get(StringItem(xikString, Name), Joined) or (Joined.Count < 2) then
      Exit;
    for J := 0 to Joined.Count - 1 do
      List.Add(SingleSeq(Joined.Items[J]));
    B.Add(StringItem(xikString, Name), SingleSeq(List.Freeze), True);
  end;

begin
  Repeated := nil;
  RepeatedCount := 0;
  List := nil;
  Children := nil;
  B := TMapBuilder.Create(FEvaluator);
  try
    List := TArrayBuilder.Create(FEvaluator);
    { the children first: an attribute whose key is that of a child gets the
      marker @ }
    I := FTree.FirstChild(Element);
    if E.Layout = plListPlus then
    begin
      SplitPlanName(E.Child, Uri, Key);
      Key := KeyFor(Uri, '', Key, False, Element);
      HasChild := False;
      while I >= 0 do
      begin
        if FTree.Kind[I] = xnkElement then
        begin
          HasChild := True;
          Key := KeyOf(I, Element);
          if Converted(I, Item) then
            List.Add(SingleSeq(Item));
        end;
        I := FTree.NextSibling[I];
      end;
      { an untyped element without child elements has no entry for them }
      if HasChild then
        Put(Key, List.Freeze);
    end
    else if E.Layout = plRecord then
      while I >= 0 do
      begin
        if (FTree.Kind[I] = xnkElement) and Converted(I, Item) then
          Put(KeyOf(I, Element), Item);
        I := FTree.NextSibling[I];
      end;
    Count := AttributeItems(Element, Names, Items);
    if (Count = 0) and (E.Layout <> plSimplePlus) then
    begin
      for I := 0 to RepeatedCount - 1 do
        Join(Repeated[I]);
      Result := B.Freeze;
      Exit;
    end;
    Marker := FMarker;
    for I := 0 to Count - 1 do
      if B.Get(StringItem(xikString, FMarker + Names[I]), V) then
        Marker := '@';
    { attributes, content, children }
    Children := B;
    B := nil;
    B := TMapBuilder.Create(FEvaluator);
    for I := 0 to Count - 1 do
      Put(Marker + Names[I], Items[I]);
    if E.Layout = plSimplePlus then
    begin
      Key := FContentKey;
      while B.Get(StringItem(xikString, Key), V) do
        Key := '#' + Key;
      Put(Key, DataOf(FTree.StringValueUtf8(Element), E.DataType));
    end;
    Item := Children.Freeze;
    ItemMap(Item).GetEntries(Keys, Values);
    for I := 0 to Integer(High(Keys)) do
      for K := 0 to Values[I].Count - 1 do
        Put(Keys[I].Text, Values[I].Items[K]);
    for I := 0 to RepeatedCount - 1 do
      Join(Repeated[I]);
    Result := B.Freeze;
  finally
    Children.Free;
    List.Free;
    B.Free;
  end;
end;

{ The layouts list, sequence and mixed }
function TElementConverter.ArrayOf(Element: Integer; const E: TPlanEntry): TLandrixXmlXPathItem;
var
  List: TArrayBuilder;
  Names: TLandrixXmlUtf8Array;
  Items: TLandrixXmlXPathItems;
  Item: TLandrixXmlXPathItem;
  Text: TLandrixXmlUtf8;
  I: Integer;

  { the value for a processing instruction }
  function Instruction(Node: Integer): TLandrixXmlXPathItem;
  var
    B: TMapBuilder;
  begin
    B := TMapBuilder.Create(FEvaluator);
    try
      B.Add(StringItem(xikString, '#target'), SingleSeq(StringItem(xikNCName, FTree.LocalNameUtf8(Node))), True);
      B.Add(StringItem(xikString, '#data'), SingleSeq(StringItem(xikString, FTree.ValueUtf8(Node))), True);
      Result := B.Freeze;
    finally
      B.Free;
    end;
  end;

  { a member with one entry }
  procedure Add(const Key: TLandrixXmlUtf8; const Value: TLandrixXmlXPathItem);
  var
    B: TMapBuilder;
  begin
    B := TMapBuilder.Create(FEvaluator);
    try
      B.Add(StringItem(xikString, Key), SingleSeq(Value), True);
      List.Add(SingleSeq(B.Freeze));
    finally
      B.Free;
    end;
  end;

begin
  List := TArrayBuilder.Create(FEvaluator);
  try
    if E.Layout <> plList then
      for I := 0 to AttributeItems(Element, Names, Items) - 1 do
        Add(FMarker + Names[I], Items[I]);
    I := FTree.FirstChild(Element);
    while I >= 0 do
    begin
      if FTree.Kind[I] = xnkElement then
      begin
        if Converted(I, Item) then
        begin
          if E.Layout = plList then
            List.Add(SingleSeq(Item))
          else
            Add(KeyOf(I, Element), Item);
        end;
      end
      else if E.Layout <> plList then
        case FTree.Kind[I] of
          xnkText:
            begin
              Text := FTree.ValueUtf8(I);
              if (E.Layout = plMixed) or (Trimmed(Text) <> '') then
                List.Add(SingleSeq(StringItem(xikUntypedAtomic, Text)));
            end;
          xnkComment:
            Add('#comment', StringItem(xikString, FTree.ValueUtf8(I)));
          xnkProcessingInstruction:
            Add('#processing-instruction', Instruction(I));
        end;
      I := FTree.NextSibling[I];
    end;
    Result := List.Freeze;
  finally
    List.Free;
  end;
end;

{ Element in the layout of E, which fits }
function TElementConverter.Laid(Element: Integer; const E: TPlanEntry): TLandrixXmlXPathItem;
begin
  case E.Layout of
    plEmpty:
      Result := StringItem(xikString, '');
    plSimple:
      Result := DataOf(FTree.StringValueUtf8(Element), E.DataType);
    plEmptyPlus, plSimplePlus, plListPlus, plRecord:
      Result := MapOf(Element, E);
    plXml:
      Result := StringItem(xikString, FEvaluator.SerializeNodeText(FBase + Element, 'xml'));
  else
    Result := ArrayOf(Element, E);
  end;
end;

{ The value for Element; False if the plan leaves it out }
function TElementConverter.Converted(Element: Integer; out Item: TLandrixXmlXPathItem): Boolean;
var
  E, Fallback: TPlanEntry;
  F: TPlanFacts;
  Name: TLandrixXmlUtf8;

  { the layout must be able to represent the element }
  procedure Check;
  begin
    if E.Layout = plError then
      Fail('FOJS0008', FName + ': the plan has the layout error for the element ' +
        LandrixXmlEscapeForMessage(Name, 60));
    if not LayoutFits(Element, E) then
      Fail('FOJS0008', FName + ': the element ' + LandrixXmlEscapeForMessage(Name, 60) +
        ' has content that the layout ' + PlanLayoutNames[E.Layout] + ' cannot represent');
  end;

begin
  FEvaluator.EnterUser(@E);
  Inc(FEvaluator.FDepth);
  try
    Name := PlanNameOf(Element);
    if Entry(Name, E) then
    begin
      if (E.Layout <> plError) and not LayoutFits(Element, E) and Entry('*', Fallback) then
        E := Fallback;
      Check;
    end
    else if Entry('*', E) then
      Check
    else
    begin
      ClearFacts(F, Name);
      AddElement(Element, F);
      E.Layout := LayoutOfFacts(F);
      E.Child := F.Child;
      E.DataType := TypeOfFacts(F);
    end;
    Result := E.Layout <> plDeepSkip;
    if Result then
      Item := Laid(Element, E);
  finally
    Dec(FEvaluator.FDepth);
  end;
end;

{ fn:element-to-map of an element or a document with one element }
function TElementConverter.ToMap(Node: Integer): TLandrixXmlXPathSequence;
var
  B: TMapBuilder;
  Item: TLandrixXmlXPathItem;
  Element: Integer;
begin
  SetTree(Node, Element);
  if FTree.Kind[Element] = xnkDocument then
    Element := FTree.DocumentElement;
  Result := LandrixXmlXPathEmpty;
  if not Converted(Element, Item) then
    Exit;
  B := TMapBuilder.Create(FEvaluator);
  try
    B.Add(StringItem(xikString, KeyOf(Element, -1)), SingleSeq(Item), True);
    Result := SingleSeq(B.Freeze);
  finally
    B.Free;
  end;
end;

{ --- fn:map-to-element ------------------------------------------------------------ }

procedure TElementConverter.Invalid(const Msg: string);
begin
  Fail('FOJS0009', FName + ': ' + Msg);
end;

{ the QName fn:null }
function IsNullMark(const Item: TLandrixXmlXPathItem): Boolean;
begin
  Result := (Item.Kind = xikQName) and (ItemQName(Item).LocalName = 'null') and
    (ItemQName(Item).NamespaceUri = LandrixXmlXPathFunctionNamespace);
end;

function IsAtomicItem(const Item: TLandrixXmlXPathItem): Boolean;
begin
  Result := not (Item.Kind in [xikNode, xikMap, xikArray, xikFunction]);
end;

{ The name the key Key (an attribute's: without its marker) stands for;
  False if there is none. ParentUri: the namespace of the parent of an
  element that is not at the Top }
function TElementConverter.Decoded(const Key: TLandrixXmlUtf8; Attribute, Top: Boolean;
  const ParentUri: TLandrixXmlUtf8; out Uri, Prefix, Local: TLandrixXmlUtf8): Boolean;
var
  Colon: Integer;
begin
  Result := False;
  Prefix := '';
  if SplitBraced(Key, Uri, Local) then
  begin
    if FEscape then
      Local := EscapedName(Local);
    Uri := CleanText(Uri);
    if Uri = LandrixXmlNamespaceXml then
      Prefix := 'xml';
  end
  else
  begin
    Uri := '';
    Local := Key;
    Colon := Integer(Pos(TLandrixXmlUtf8(':'), Key));
    if Colon > 0 then
      Prefix := Copy(Key, 1, Colon - 1);
    if FEscape and (Prefix <> 'xml') and ((FFormat <> 'lexical') or not IsNCName40(Prefix)) then
    begin
      Colon := 0;
      Prefix := '';
    end;
    if Colon > 0 then
      Local := Copy(Key, Colon + 1, MaxInt);
    if FEscape then
      Local := EscapedName(Local);
    if Prefix = 'xml' then
      Uri := LandrixXmlNamespaceXml
    else if Colon > 0 then
    begin
      if (Prefix = '') or (Prefix = 'xmlns') or not FEvaluator.FExpr.LookupNamespace(Prefix, Uri) then
        Exit;
    end
    else if not Attribute and not Top and (FFormat = 'default') then
    begin
      Uri := ParentUri;
      if Uri = LandrixXmlNamespaceXml then
        Prefix := 'xml';
    end;
  end;
  Result := IsNCName40(Local) and (Uri <> LandrixXmlNamespaceXmlns) and
    not (Attribute and (Uri = '') and (Local = 'xmlns'));
end;

{ The entries of Map; the role of a key and its name come from its string
  value }
procedure TElementConverter.EntriesOf(const Map: TLandrixXmlXPathItem; out Keys: TLandrixXmlXPathItems;
  out Values: TArrayMembers);
var
  I: Integer;
begin
  ItemMap(Map).GetEntries(Keys, Values);
  for I := 0 to Integer(High(Keys)) do
    if not IsStringLike(Keys[I].Kind) then
      Keys[I] := StringItem(xikString, FEvaluator.StringOf(Keys[I]));
end;

{ The content key among the keys of a map (-1 for none) and the marker of
  its attributes; Member: the map is a member of the layouts sequence and
  mixed }
procedure TElementConverter.Roles(const Keys: TLandrixXmlXPathItems; Member: Boolean; out Content: Integer;
  out Marker: TLandrixXmlUtf8);
var
  I, J, Extra, Longest: Integer;
begin
  Content := -1;
  Longest := -1;
  for I := 0 to Integer(High(Keys)) do
  begin
    Extra := TextLen(Keys[I].Text) - TextLen(FContentKey);
    if (Extra <= Longest) or (Member and (Extra <> 0)) or
      (Copy(Keys[I].Text, Extra + 1, MaxInt) <> FContentKey) then
      Continue;
    J := 1;
    while (J <= Extra) and (Keys[I].Text[J] = '#') do
      Inc(J);
    if J > Extra then
    begin
      Content := I;
      Longest := Extra;
    end;
  end;
  Marker := FMarker;
  if Copy(FMarker, 1, 1) <> '@' then
    for I := 0 to Integer(High(Keys)) do
      if (I <> Content) and (Copy(Keys[I].Text, 1, 1) = '@') then
        Marker := '@';
end;

function TElementConverter.RoleOf(const Keys: TLandrixXmlXPathItems; I, Content: Integer;
  const Marker: TLandrixXmlUtf8; Member: Boolean): TKeyRole;
begin
  if I = Content then
    Result := krContent
  else if Member and (Keys[I].Text = '#comment') then
    Result := krComment
  else if Member and (Keys[I].Text = '#processing-instruction') then
    Result := krInstruction
  else if Copy(Keys[I].Text, 1, TextLen(Marker)) = Marker then
    Result := krAttribute
  else
    Result := krElement;
end;

{ Whether Item has the form of the layout of E (section 14.6.12.2); Uri: the
  namespace of the element; Member: the item is one of an array }
function TElementConverter.Matches(const Item: TLandrixXmlXPathItem; const E: TPlanEntry;
  const Uri: TLandrixXmlUtf8; Member: Boolean): Boolean;
var
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  Marker, ChildUri, ChildPrefix, ChildLocal: TLandrixXmlUtf8;
  Content, Elements, I: Integer;
  Text: Boolean;
begin
  Result := IsNullMark(Item);
  if Result then
    Exit;
  Keys := nil;
  Values := nil;
  case E.Layout of
    plEmpty:
      Result := IsStringLike(Item.Kind) and (Item.Text = '');
    plSimple:
      Result := IsAtomicItem(Item);
    plXml:
      Result := IsStringLike(Item.Kind);
    plRecord, plEmptyPlus, plSimplePlus, plListPlus:
      begin
        if Item.Kind <> xikMap then
          Exit;
        EntriesOf(Item, Keys, Values);
        Roles(Keys, False, Content, Marker);
        { in an array these keys are no names of elements }
        if Member and (Length(Keys) = 1) and
          (RoleOf(Keys, 0, Content, Marker, True) in [krComment, krInstruction]) then
          Exit;
        Text := (Content >= 0) and not ((Values[Content].Count = 1) and IsNullMark(Values[Content].Items[0]));
        if E.Layout = plSimplePlus then
        begin
          if Content < 0 then
            Exit;
        end
        else if Text then
          Exit;
        if E.Layout <> plRecord then
        begin
          Elements := 0;
          for I := 0 to Integer(High(Keys)) do
            if RoleOf(Keys, I, Content, Marker, False) = krElement then
            begin
              Inc(Elements);
              if (E.Layout <> plListPlus) or (Elements > 1) or (Values[I].Count <> 1) or
                (Values[I].Items[0].Kind <> xikArray) or
                not Decoded(Keys[I].Text, False, False, Uri, ChildUri, ChildPrefix, ChildLocal) or
                (PlanName(ChildUri, ChildLocal) <> E.Child) then
                Exit;
            end;
        end;
        Result := True;
      end;
    plList, plSequence, plMixed:
      begin
        if Item.Kind <> xikArray then
          Exit;
        ArrayMembersOf(ItemArray(Item), Values);
        if E.Layout = plList then
        begin
          SplitPlanName(E.Child, ChildUri, ChildLocal);
          Result := AllMatch(Values, ChildUri, ChildLocal);
          Exit;
        end;
        for I := 0 to Integer(High(Values)) do
        begin
          if Values[I].Count > 1 then
            Exit;
          if (Values[I].Count = 1) and (Values[I].Items[0].Kind = xikMap) then
          begin
            if ItemMap(Values[I].Items[0]).Count <> 1 then
              Exit;
          end
          else if (E.Layout = plSequence) or
            (Values[I].Count = 1) and not (BasicKind(Values[I].Items[0].Kind) in [xikString, xikUntypedAtomic]) then
            Exit;
        end;
        Result := True;
      end;
  end;
end;

{ The item V holds, the empty sequence as the empty string, and the first
  layout of the element Uri, Local it matches (section 14.6.12.1); False if
  there is none }
function TElementConverter.Selected(const V: TLandrixXmlXPathSequence; const Uri, Local: TLandrixXmlUtf8;
  Member: Boolean; out Item: TLandrixXmlXPathItem; out E: TPlanEntry): Boolean;
var
  I: Integer;
  Given: Boolean;

  function Fits(const Name: TLandrixXmlUtf8): Boolean;
  begin
    Result := False;
    if not Entry(Name, E) or (E.Layout in [plError, plDeepSkip]) then
      Exit;
    Given := True;
    Result := Matches(Item, E, Uri, Member);
  end;

begin
  Result := False;
  Item := StringItem(xikString, '');
  if V.Count > 1 then
    Exit;
  if V.Count = 1 then
    Item := V.Items[0];
  FEvaluator.EnterUser(@Given);
  Inc(FEvaluator.FDepth);
  try
    Given := False;
    Result := Fits(PlanName(Uri, Local)) or Fits('*');
    if Result or Given then
      Exit;
    I := 0;
    while not Result and (I <= High(GuessedLayouts)) do
    begin
      E.Layout := GuessedLayouts[I];
      Result := Matches(Item, E, Uri, Member);
      Inc(I);
    end;
  finally
    Dec(FEvaluator.FDepth);
  end;
end;

{ Whether each of Members can be an element Uri, Local }
function TElementConverter.AllMatch(const Members: TArrayMembers; const Uri, Local: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
  Item: TLandrixXmlXPathItem;
  E: TPlanEntry;
begin
  I := 0;
  while (I <= Integer(High(Members))) and Selected(Members[I], Uri, Local, True, Item, E) do
    Inc(I);
  Result := I > Integer(High(Members));
end;

{ The text of the value of an attribute, of simple content and of the parts
  of comments and processing instructions }
function TElementConverter.TextOf(const V: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
begin
  Result := '';
  if V.Count = 0 then
    Exit;
  if (V.Count > 1) or not IsAtomicItem(V.Items[0]) or IsNullMark(V.Items[0]) then
    Invalid('the value of an attribute or of text content is not one atomic item');
  Result := CleanText(FEvaluator.StringOf(V.Items[0]));
end;

function TElementConverter.PrefixInScope(const Prefix: TLandrixXmlUtf8; out Uri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  I := FScopeCount - 1;
  while (I >= 0) and (FScopePrefixes[I] <> Prefix) do
    Dec(I);
  Result := I >= 0;
  Uri := '';
  if Result then
    Uri := FScopeUris[I];
end;

{ Declares a namespace of the element just started, unless it is in scope }
procedure TElementConverter.Declare(Tree: TLandrixXmlXPathTree; const Prefix, Uri: TLandrixXmlUtf8);
var
  Bound: TLandrixXmlUtf8;
begin
  if (Prefix = 'xml') or (PrefixInScope(Prefix, Bound) and (Bound = Uri)) or ((Uri = '') and (Bound = '')) then
    Exit;
  if FScopeCount > Integer(High(FScopePrefixes)) then
  begin
    SetLength(FScopePrefixes, FScopeCount * 2 + 8);
    SetLength(FScopeUris, FScopeCount * 2 + 8);
  end;
  FScopePrefixes[FScopeCount] := Prefix;
  FScopeUris[FScopeCount] := Uri;
  Inc(FScopeCount);
  Tree.BuildNamespace(Prefix, Uri);
end;

{ Starts an element with its attributes and the namespaces both need; the
  caller restores FScopeCount at its end }
procedure TElementConverter.StartElement(Tree: TLandrixXmlXPathTree; const Uri, Prefix, Local: TLandrixXmlUtf8;
  var Attributes: TPlanAttributes; Count: Integer);
var
  Names: TMapBuilder;
  Bound: TLandrixXmlUtf8;
  I, N: Integer;

  { a prefix other than '' that is bound to the namespace of attribute I }
  function PrefixOf: TLandrixXmlUtf8;
  var
    J: Integer;
  begin
    for J := FScopeCount - 1 downto 0 do
      if (FScopeUris[J] = Attributes[I].Uri) and (FScopePrefixes[J] <> '') and
        PrefixInScope(FScopePrefixes[J], Bound) and (Bound = Attributes[I].Uri) then
      begin
        Result := FScopePrefixes[J];
        Exit;
      end;
    if (Attributes[I].Uri = XsiNamespace) and not PrefixInScope('xsi', Bound) then
    begin
      Result := 'xsi';
      Exit;
    end;
    repeat
      Result := LandrixXmlStringToUtf8('ns' + IntToStr(N));
      Inc(N);
    until not PrefixInScope(Result, Bound);
  end;

begin
  if Count > 1 then
  begin
    Names := TMapBuilder.Create(FEvaluator);
    try
      for I := 0 to Count - 1 do
        if not Names.Add(StringItem(xikString, PlanName(Attributes[I].Uri, Attributes[I].Local)),
          LandrixXmlXPathEmpty, False) then
          Invalid('two attributes have the name ' +
            LandrixXmlEscapeForMessage(PlanName(Attributes[I].Uri, Attributes[I].Local), 60));
    finally
      Names.Free;
    end;
  end;
  Tree.BuildStartElement(Uri, Prefix, Local);
  Declare(Tree, Prefix, Uri);
  { the prefixes of keys first, then those made here }
  for I := 0 to Count - 1 do
    if Attributes[I].Prefix <> '' then
      Declare(Tree, Attributes[I].Prefix, Attributes[I].Uri);
  N := 0;
  for I := 0 to Count - 1 do
    if (Attributes[I].Prefix = '') and (Attributes[I].Uri <> '') then
    begin
      Attributes[I].Prefix := PrefixOf;
      Declare(Tree, Attributes[I].Prefix, Attributes[I].Uri);
    end;
  for I := 0 to Count - 1 do
    Tree.BuildAttribute(Attributes[I].Uri, Attributes[I].Prefix, Attributes[I].Local, Attributes[I].Value);
end;

{ Adds the attribute whose key without the marker is Key }
procedure TElementConverter.AddAttribute(var Attributes: TPlanAttributes; var Count: Integer;
  const Key: TLandrixXmlUtf8; const V: TLandrixXmlXPathSequence);
begin
  if Count > Integer(High(Attributes)) then
    SetLength(Attributes, Count * 2 + 4);
  if not Decoded(Key, True, False, '', Attributes[Count].Uri, Attributes[Count].Prefix, Attributes[Count].Local) then
    Invalid('"' + LandrixXmlEscapeForMessage(Key, 60) + '" is no name of an attribute');
  Attributes[Count].Value := TextOf(V);
  Inc(Count);
end;

{ Adds xsi:nil="true" }
procedure TElementConverter.AddNil(var Attributes: TPlanAttributes; var Count: Integer);
begin
  AddAttribute(Attributes, Count, PlanName(XsiNamespace, 'nil'), LandrixXmlXPathStringItem('true'));
end;

{ The layout xml: Text is the element }
procedure TElementConverter.CopyParsed(Tree: TLandrixXmlXPathTree; const Text: TLandrixXmlUtf8);
var
  Parsed: TLandrixXmlXPathTree;
  Root: Integer;
  Uri, Own: TLandrixXmlUtf8;
begin
  Parsed := TLandrixXmlXPathTree.Create;
  try
    try
      LoadDocument40(Parsed, Text, False, False);
    except
      on E: ELandrixXmlError do
      begin
        if E.Code = xecLimit then
          raise;
        Invalid('a value of the layout xml is no well-formed document: ' + E.Message);
      end;
    end;
    Root := Parsed.DocumentElement;
    if (Parsed.FirstChild(0) <> Root) or (Parsed.NextSibling[Root] >= 0) then
      Invalid('a value of the layout xml has more than an element');
    PrefixInScope('', Uri);
    CopyNodes(Parsed, Root, Parsed.SubtreeEnd[Root], Tree, True,
      (Uri <> '') and not Parsed.LookupNamespace(Root, '', Own));
  finally
    Parsed.Free;
  end;
end;

{ An element of the layouts record, empty-plus, simple-plus and list-plus }
procedure TElementConverter.BuildFromMap(Tree: TLandrixXmlXPathTree; const Item: TLandrixXmlXPathItem;
  const Uri, Prefix, Local: TLandrixXmlUtf8; const E: TPlanEntry);
var
  Keys: TLandrixXmlXPathItems;
  Values, Members: TArrayMembers;
  Attributes: TPlanAttributes;
  Marker, ChildUri, ChildPrefix, ChildLocal: TLandrixXmlUtf8;
  Content, Count, I, J: Integer;
begin
  EntriesOf(Item, Keys, Values);
  Roles(Keys, False, Content, Marker);
  Attributes := nil;
  Count := 0;
  for I := 0 to Integer(High(Keys)) do
    if RoleOf(Keys, I, Content, Marker, False) = krAttribute then
      AddAttribute(Attributes, Count, Copy(Keys[I].Text, TextLen(Marker) + 1, MaxInt), Values[I]);
  if (Content >= 0) and (Values[Content].Count = 1) and IsNullMark(Values[Content].Items[0]) then
  begin
    AddNil(Attributes, Count);
    Content := -2 - Content;
  end;
  StartElement(Tree, Uri, Prefix, Local, Attributes, Count);
  if Content >= 0 then
    Tree.BuildText(TextOf(Values[Content]))
  else if Content < -1 then
    { nilled: its key is no name of an element }
    Content := -2 - Content;
  for I := 0 to Integer(High(Keys)) do
    if RoleOf(Keys, I, Content, Marker, False) = krElement then
    begin
      if not Decoded(Keys[I].Text, False, False, Uri, ChildUri, ChildPrefix, ChildLocal) then
        Invalid('"' + LandrixXmlEscapeForMessage(Keys[I].Text, 60) + '" is no name of an element');
      Members := nil;
      if (Values[I].Count = 1) and (Values[I].Items[0].Kind = xikArray) then
        ArrayMembersOf(ItemArray(Values[I].Items[0]), Members);
      if (E.Layout = plListPlus) or (Length(Members) > 0) and AllMatch(Members, ChildUri, ChildLocal) then
        for J := 0 to Integer(High(Members)) do
          Build(Tree, Members[J], ChildUri, ChildPrefix, ChildLocal, True)
      else
        Build(Tree, Values[I], ChildUri, ChildPrefix, ChildLocal, False);
    end;
end;

{ An element of the layouts mixed and sequence }
procedure TElementConverter.BuildFromArray(Tree: TLandrixXmlXPathTree; const Item: TLandrixXmlXPathItem;
  const Uri, Prefix, Local: TLandrixXmlUtf8);
var
  Members, Values, Parts: TArrayMembers;
  Keys, PartKeys: TLandrixXmlXPathItems;
  Attributes: TPlanAttributes;
  Marker, Text, Target, ChildUri, ChildPrefix, ChildLocal: TLandrixXmlUtf8;
  Content, Count, I, K: Integer;
  { the start tag is written; the last member was a string }
  Started, AfterText: Boolean;

  procedure Start;
  begin
    if not Started then
      StartElement(Tree, Uri, Prefix, Local, Attributes, Count);
    Started := True;
  end;

begin
  ArrayMembersOf(ItemArray(Item), Members);
  Attributes := nil;
  Count := 0;
  Started := False;
  AfterText := False;
  for I := 0 to Integer(High(Members)) do
  begin
    if (Members[I].Count = 0) or (Members[I].Items[0].Kind <> xikMap) then
    begin
      if AfterText then
        Invalid('two strings follow each other');
      AfterText := True;
      Start;
      Tree.BuildText(TextOf(Members[I]));
      Continue;
    end;
    AfterText := False;
    EntriesOf(Members[I].Items[0], Keys, Values);
    Roles(Keys, True, Content, Marker);
    case RoleOf(Keys, 0, Content, Marker, True) of
      krAttribute, krContent:
        begin
          if Started then
            Invalid('an attribute or a nilled marker follows other content');
          if Content < 0 then
            AddAttribute(Attributes, Count, Copy(Keys[0].Text, TextLen(Marker) + 1, MaxInt), Values[0])
          else if (Values[0].Count = 1) and IsNullMark(Values[0].Items[0]) then
          begin
            AddNil(Attributes, Count);
            Start;
          end
          else
            Invalid('an array has a map with the key for the content that is no nilled marker');
        end;
      krComment:
        begin
          Start;
          Text := TextOf(Values[0]);
          if (Pos(TLandrixXmlUtf8('--'), Text) > 0) or (Copy(Text, TextLen(Text), 1) = '-') then
            Invalid('a comment has "--" or ends with "-"');
          Tree.BuildComment(Text);
        end;
      krInstruction:
        begin
          Start;
          if (Values[0].Count <> 1) or (Values[0].Items[0].Kind <> xikMap) then
            Invalid('the value of "#processing-instruction" is no map');
          EntriesOf(Values[0].Items[0], PartKeys, Parts);
          Text := '';
          Target := '';
          for K := 0 to Integer(High(PartKeys)) do
            if IsStringLike(PartKeys[K].Kind) and (PartKeys[K].Text = '#target') then
              Target := TextOf(Parts[K])
            else if IsStringLike(PartKeys[K].Kind) and (PartKeys[K].Text = '#data') then
              Text := TextOf(Parts[K])
            else
              Invalid('a processing instruction has a key other than "#target" and "#data"');
          if (Length(PartKeys) <> 2) or not IsNCName40(Target) or
            (TextLen(Target) = 3) and (Target[1] in ['x', 'X']) and (Target[2] in ['m', 'M']) and
            (Target[3] in ['l', 'L']) or (Pos(TLandrixXmlUtf8('?>'), Text) > 0) then
            Invalid('a processing instruction has no valid target or data');
          { white space before the data is not part of it }
          K := 1;
          while (K <= TextLen(Text)) and (Text[K] in [' ', #9, #10, #13]) do
            Inc(K);
          Tree.BuildProcessingInstruction(Target, Copy(Text, K, MaxInt));
        end;
    else
      Start;
      if not Decoded(Keys[0].Text, False, False, Uri, ChildUri, ChildPrefix, ChildLocal) then
        Invalid('"' + LandrixXmlEscapeForMessage(Keys[0].Text, 60) + '" is no name of an element');
      Build(Tree, Values[0], ChildUri, ChildPrefix, ChildLocal, False);
    end;
  end;
  Start;
end;

{ Builds the element with the value V; Member: V is one of an array of
  elements of this name }
procedure TElementConverter.Build(Tree: TLandrixXmlXPathTree; const V: TLandrixXmlXPathSequence;
  const Uri, Prefix, Local: TLandrixXmlUtf8; Member: Boolean);
var
  Item: TLandrixXmlXPathItem;
  E: TPlanEntry;
  Attributes: TPlanAttributes;
  Members: TArrayMembers;
  ChildUri, ChildLocal: TLandrixXmlUtf8;
  Count, Scope, I: Integer;
begin
  if not Selected(V, Uri, Local, Member, Item, E) then
    Invalid('the value of the element ' + LandrixXmlEscapeForMessage(PlanName(Uri, Local), 60) +
      ' has the form of none of its layouts');
  FEvaluator.EnterUser(@E);
  Inc(FEvaluator.FDepth);
  try
    Attributes := nil;
    Count := 0;
    Scope := FScopeCount;
    if IsNullMark(Item) then
    begin
      AddNil(Attributes, Count);
      StartElement(Tree, Uri, Prefix, Local, Attributes, Count);
    end
    else
      case E.Layout of
        plXml:
          begin
            CopyParsed(Tree, Item.Text);
            Exit;
          end;
        plRecord, plEmptyPlus, plSimplePlus, plListPlus:
          BuildFromMap(Tree, Item, Uri, Prefix, Local, E);
        plSequence, plMixed:
          BuildFromArray(Tree, Item, Uri, Prefix, Local);
      else
        StartElement(Tree, Uri, Prefix, Local, Attributes, Count);
        if E.Layout = plSimple then
          Tree.BuildText(TextOf(SingleSeq(Item)))
        else if E.Layout = plList then
        begin
          ArrayMembersOf(ItemArray(Item), Members);
          SplitPlanName(E.Child, ChildUri, ChildLocal);
          for I := 0 to Integer(High(Members)) do
            Build(Tree, Members[I], ChildUri, '', ChildLocal, True);
        end;
      end;
    Tree.BuildEndElement;
    FScopeCount := Scope;
  finally
    Dec(FEvaluator.FDepth);
  end;
end;

{ fn:map-to-element: the number of the element }
function TElementConverter.ToElement(const Map: TLandrixXmlXPathItem): Integer;
var
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  Uri, Prefix, Local: TLandrixXmlUtf8;
  Tree: TLandrixXmlXPathTree;
begin
  FEvaluator.CheckContainer(Map);
  EntriesOf(Map, Keys, Values);
  if Length(Keys) <> 1 then
    Invalid('the map has not one entry');
  if not Decoded(Keys[0].Text, False, True, '', Uri, Prefix, Local) then
    Invalid('"' + LandrixXmlEscapeForMessage(Keys[0].Text, 60) + '" is no name of an element');
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.BeginBuild(False);
    Build(Tree, Values[0], Uri, Prefix, Local, False);
    Tree.EndBuild;
  except
    Tree.Free;
    raise;
  end;
  Tree.BaseUri := FEvaluator.FExpr.BaseUri;
  Result := FEvaluator.KeepTree(Tree);
end;

{ the functions of this file }
function TLandrixXmlXPathEvaluator.CallElementMapFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  C: TElementConverter;
begin
  Result := LandrixXmlXPathEmpty;
  if (Args[0].Count = 0) and (Id <> xfnElementToMapPlan) then
    Exit;
  C := TElementConverter.Create(Self, LandrixXmlXPathFunctionName(Id) + '()');
  try
    if Id = xfnElementToMapPlan then
      Result := SingleSeq(C.PlanFor(Args[0]))
    else
    begin
      C.ReadOptions(Args[1]);
      if Id = xfnElementToMap then
        Result := C.ToMap(Args[0].Items[0].Node)
      else
        Result := LandrixXmlXPathNodeItem(C.ToElement(Args[0].Items[0]));
    end;
  finally
    C.Free;
  end;
end;
