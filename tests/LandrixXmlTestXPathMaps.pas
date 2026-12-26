{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Tests for the maps and arrays of the XPath evaluator (XPath 3.1, profile
  xppSaxon): op:same-key and its hash, the storage of maps (flat and
  trie) and arrays (flat and vector) through LandrixXmlXPathContainerSelfCheck
  (forms, hash collisions, work), the functions of the map and array
  namespaces, their release, the guards where
  values are needed (atomization, string value, effective boolean value,
  deep-equal, serialization, calls) and the binding to an evaluator;
  JSON input (parse-json without recursion, large texts) and the catalog
  of text resources (AddTextResource, LandrixXmlXPathDecodeText);
  fn:random-number-generator. }

unit LandrixXmlTestXPathMaps;

{$I LandrixXml.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlDecimal,
  LandrixXmlXsdTypes,
  LandrixXmlXPathTree,
  LandrixXmlXPath,
  LandrixXmlXPathEval,
  LandrixXmlTestFramework;

function U(const S: string): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(S);
end;

type
  { a tree, a static context in the Saxon profile with the variables
    $a, $b and $m and the prefix map, and an evaluator }
  TFixture = class
  public
    Tree: TLandrixXmlXPathTree;
    Context: TLandrixXmlXPathStaticContext;
    Evaluator: TLandrixXmlXPathEvaluator;
    SlotA, SlotB, SlotM: Integer;
    IntTemplate: TLandrixXmlXPathItem;
    constructor Create;
    destructor Destroy; override;
    { the value of an expression (context node: the document node) }
    function Value(const Expr: string): TLandrixXmlXPathSequence;
    function Item(const Expr: string): TLandrixXmlXPathItem;
    { the value as a string (EvaluateString in the evaluator E, nil: this
      one), "error CODE" or "unsupported" }
    function Text(const Expr: string; E: TLandrixXmlXPathEvaluator): string;
    { the xs:integer N }
    function Int(N: Integer): TLandrixXmlXPathItem;
  end;

constructor TFixture.Create;
begin
  inherited Create;
  Tree := TLandrixXmlXPathTree.Create;
  Tree.LoadFromUtf8(U('<r><a>1</a><b>2</b></r>'));
  Context := TLandrixXmlXPathStaticContext.Create;
  Context.Profile := xppSaxon;
  Context.AddNamespace(U('map'), U('http://www.w3.org/2005/xpath-functions/map'));
  Context.AddNamespace(U('array'), U('http://www.w3.org/2005/xpath-functions/array'));
  SlotA := Context.DeclareVariable(U('a'));
  SlotB := Context.DeclareVariable(U('b'));
  SlotM := Context.DeclareVariable(U('m'));
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Evaluator.SetGlobalCount(Context.VariableCount);
  IntTemplate := Item('0');
end;

destructor TFixture.Destroy;
begin
  Evaluator.Free;
  Context.Free;
  Tree.Free;
  inherited Destroy;
end;

function TFixture.Value(const Expr: string): TLandrixXmlXPathSequence;
var
  E: TLandrixXmlXPathExpression;
begin
  E := TLandrixXmlXPathExpression.Create(U(Expr), Context);
  try
    Result := Evaluator.EvaluateSequence(E, 0);
  finally
    E.Free;
  end;
end;

function TFixture.Item(const Expr: string): TLandrixXmlXPathItem;
var
  S: TLandrixXmlXPathSequence;
begin
  S := Value(Expr);
  Check(S.Count = 1, Expr + ' gives one item');
  Result := S.Items[0];
end;

function TFixture.Text(const Expr: string; E: TLandrixXmlXPathEvaluator): string;
var
  X: TLandrixXmlXPathExpression;
begin
  if E = nil then
    E := Evaluator;
  X := TLandrixXmlXPathExpression.Create(U(Expr), Context);
  try
    try
      Result := LandrixXmlUtf8ToString(E.EvaluateString(X, 0));
    except
      on Err: ELandrixXmlXPathError do
        if Err.Code = xecUnsupported then
          Result := 'unsupported'
        else
          Result := 'error ' + Err.XPathCode;
    end;
  finally
    X.Free;
  end;
end;

function TFixture.Int(N: Integer): TLandrixXmlXPathItem;
begin
  Result := IntTemplate;
  Result.Bits := N;
end;

function One(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
begin
  Result := LandrixXmlXPathEmpty;
  LandrixXmlXPathAppend(Result, Item);
end;

function Two(const A, B: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
begin
  Result := LandrixXmlXPathEmpty;
  LandrixXmlXPathAppend(Result, A);
  LandrixXmlXPathAppend(Result, B);
end;

{ the error of making a map of Keys and Values: the XPath code,
  "invalid argument" or '' }
function MapError(const Keys: array of TLandrixXmlXPathItem; const Values: array of TLandrixXmlXPathSequence;
  E: TLandrixXmlXPathEvaluator): string;
begin
  Result := '';
  try
    LandrixXmlXPathMakeMap(Keys, Values, E);
  except
    on X: ELandrixXmlXPathError do
      Result := X.XPathCode;
    on X: ELandrixXmlError do
      if X.Code = xecInvalidArgument then
        Result := 'invalid argument'
      else
        Result := 'other';
  end;
end;

{ op:same-key and its hash, through the duplicate keys of a map (a flat
  one, and one of 20 entries in its trie form) }
procedure TestSameKey;
const
  { A, B, the same key? }
  Pairs: array[0..48] of array[0..2] of string = (
    ('1', '1.0', 'y'), ('1', '1e0', 'y'), ('1', 'xs:float(1)', 'y'), ('1.0', 'xs:float(1)', 'y'),
    ('0.1', '0.1e0', 'n'), ('0.1', 'xs:float(0.1)', 'n'), ('xs:float(0.1)', '0.1e0', 'n'),
    ('xs:float(0.1)', 'xs:double(xs:float(0.1))', 'y'), ('xs:decimal(0.1e0)', '0.1e0', 'y'),
    ('number(''NaN'')', 'number(''NaN'')', 'y'), ('number(''NaN'')', 'xs:float(''NaN'')', 'y'),
    ('-0e0', '0e0', 'y'), ('-0e0', '0', 'y'), ('xs:float(''-0'')', '0', 'y'),
    ('number(''INF'')', 'xs:float(''INF'')', 'y'), ('number(''INF'')', '-number(''INF'')', 'n'),
    ('9007199254740993', '9007199254740992e0', 'n'), ('9007199254740992', '9007199254740992e0', 'y'),
    ('16777217', 'xs:float(16777217)', 'n'), ('xs:float(16777217)', 'xs:float(16777216)', 'y'),
    ('''a''', 'xs:untypedAtomic(''a'')', 'y'), ('''a''', 'xs:anyURI(''a'')', 'y'),
    ('xs:string(''a'')', 'xs:NCName(''a'')', 'y'), ('''1''', '1', 'n'), ('true()', '1', 'n'),
    ('true()', '''true''', 'n'), ('xs:integer(1)', 'xs:byte(1)', 'y'),
    ('xs:date(''2000-01-01'')', 'xs:date(''2000-01-01Z'')', 'n'),
    ('xs:date(''2000-01-01Z'')', 'xs:date(''2000-01-01+00:00'')', 'y'),
    ('xs:date(''2000-01-01+01:00'')', 'xs:date(''2000-01-01Z'')', 'n'),
    ('xs:date(''2000-01-02+14:00'')', 'xs:date(''2000-01-01-10:00'')', 'y'),
    ('xs:dateTime(''2000-01-01T00:00:00'')', 'xs:dateTime(''2000-01-01T00:00:00Z'')', 'n'),
    ('xs:dateTime(''2000-01-01T01:00:00+01:00'')', 'xs:dateTime(''2000-01-01T00:00:00Z'')', 'y'),
    ('xs:dateTime(''2000-01-01T24:00:00'')', 'xs:dateTime(''2000-01-02T00:00:00'')', 'y'),
    ('xs:dateTime(''2000-01-01T00:00:00'')', 'xs:date(''2000-01-01'')', 'n'),
    ('xs:time(''12:00:00'')', 'xs:time(''12:00:00Z'')', 'n'),
    ('xs:time(''23:00:00-05:00'')', 'xs:time(''04:00:00Z'')', 'y'),
    ('xs:time(''01:00:00+02:00'')', 'xs:time(''23:00:00Z'')', 'y'),
    ('xs:time(''00:00:00'')', 'xs:time(''24:00:00'')', 'y'),
    ('xs:gYear(''2000'')', 'xs:gYear(''2000Z'')', 'n'),
    ('xs:gMonthDay(''--12-31+14:00'')', 'xs:gMonthDay(''--12-30-10:00'')', 'y'),
    ('xs:gDay(''---31+14:00'')', 'xs:gDay(''---30-10:00'')', 'y'),
    ('xs:duration(''P1Y'')', 'xs:yearMonthDuration(''P12M'')', 'y'),
    ('xs:yearMonthDuration(''P0M'')', 'xs:dayTimeDuration(''PT0S'')', 'y'),
    ('xs:duration(''P1D'')', 'xs:duration(''PT24H'')', 'y'),
    ('xs:hexBinary(''0F'')', 'xs:hexBinary(''0f'')', 'y'),
    ('xs:hexBinary(''0F'')', 'xs:base64Binary(''Dw=='')', 'n'),
    ('QName(''u'', ''a:b'')', 'QName(''u'', ''c:b'')', 'y'),
    ('QName(''u'', ''b'')', 'QName(''v'', ''b'')', 'n'));
var
  F: TFixture;
  I, J: Integer;
  A, B: TLandrixXmlXPathItem;
  Expected: string;
  Keys: array[0..19] of TLandrixXmlXPathItem;
  Values: array[0..19] of TLandrixXmlXPathSequence;
begin
  F := TFixture.Create;
  try
    for J := 0 to 19 do
    begin
      Keys[J] := F.Int(1000 + J);
      Values[J] := LandrixXmlXPathEmpty;
    end;
    for I := Low(Pairs) to High(Pairs) do
    begin
      A := F.Item(Pairs[I][0]);
      B := F.Item(Pairs[I][1]);
      if Pairs[I][2] = 'y' then
        Expected := 'XQDY0137'
      else
        Expected := '';
      CheckEqualsStr(Expected, MapError([A, B], [LandrixXmlXPathEmpty, LandrixXmlXPathEmpty], nil),
        Pairs[I][0] + ' and ' + Pairs[I][1] + ': same key ' + Pairs[I][2]);
      CheckEqualsStr(Expected, MapError([B, A], [LandrixXmlXPathEmpty, LandrixXmlXPathEmpty], nil),
        Pairs[I][1] + ' and ' + Pairs[I][0] + ': symmetric');
      Keys[3] := A;
      Keys[17] := B;
      CheckEqualsStr(Expected, MapError(Keys, Values, nil),
        Pairs[I][0] + ' and ' + Pairs[I][1] + ' among 20 keys');
    end;
    { only atomic values are keys }
    CheckEqualsStr('XPTY0004', MapError([F.Item('/r')], [LandrixXmlXPathEmpty], nil), 'a node is no key');
    CheckEqualsStr('XPTY0004', MapError([LandrixXmlXPathMakeMap([F.Int(1)], [LandrixXmlXPathEmpty], nil)],
      [LandrixXmlXPathEmpty], nil), 'a map is no key');
    CheckEqualsStr('XPTY0004', MapError([LandrixXmlXPathMakeArray([LandrixXmlXPathEmpty], nil)],
      [LandrixXmlXPathEmpty], nil), 'an array is no key');
    CheckEqualsStr('XPTY0004', MapError([F.Item('abs#1')], [LandrixXmlXPathEmpty], nil),
      'a function item is no key');
    CheckEqualsStr('invalid argument', MapError([F.Int(1)], [LandrixXmlXPathEmpty, LandrixXmlXPathEmpty], nil),
      'as many keys as values');
  finally
    F.Free;
  end;
end;

{ the unit-level routines that read maps and arrays }
procedure TestReading;
var
  F: TFixture;
  M, A: TLandrixXmlXPathItem;
  Keys: TLandrixXmlXPathItems;
  Values, Members: TLandrixXmlXPathSequences;
  Raised: Boolean;
  V: TLandrixXmlXPathSequence;
  E: TLandrixXmlXPathExpression;
  Focus: TLandrixXmlXPathFocus;
begin
  F := TFixture.Create;
  try
    M := LandrixXmlXPathMakeMap([F.Int(3), F.Item('''x'''), F.Int(1)],
      [One(F.Int(30)), LandrixXmlXPathEmpty, Two(F.Int(10), F.Int(11))], nil);
    LandrixXmlXPathMapEntries(F.Evaluator, M, Keys, Values);
    CheckEquals(3, Integer(Length(Keys)), 'three keys');
    CheckEquals(3, Integer(Length(Values)), 'three values');
    Check((Keys[0].Bits = 3) and (Keys[1].Kind = xikString) and (Keys[2].Bits = 1), 'the keys in insertion order');
    Check((Values[0].Count = 1) and (Values[0].Items[0].Bits = 30), 'the first value');
    CheckEquals(0, Values[1].Count, 'the empty value');
    Check((Values[2].Count = 2) and (Values[2].Items[1].Bits = 11), 'the third value');
    A := LandrixXmlXPathMakeArray([One(F.Int(5)), LandrixXmlXPathEmpty, Two(F.Int(6), F.Int(7))], nil);
    Members := LandrixXmlXPathArrayMembers(F.Evaluator, A);
    CheckEquals(3, Integer(Length(Members)), 'three members');
    Check((Members[0].Count = 1) and (Members[0].Items[0].Bits = 5), 'the first member');
    CheckEquals(0, Members[1].Count, 'the empty member');
    Check((Members[2].Count = 2) and (Members[2].Items[1].Bits = 7), 'the third member');
    Raised := False;
    try
      LandrixXmlXPathArrayMembers(F.Evaluator, M);
    except
      on E: ELandrixXmlError do
        Raised := E.Code = xecInvalidArgument;
    end;
    Check(Raised, 'the members of a map');
    Raised := False;
    try
      LandrixXmlXPathMapEntries(F.Evaluator, A, Keys, Values);
    except
      on E: ELandrixXmlError do
        Raised := E.Code = xecInvalidArgument;
    end;
    Check(Raised, 'the entries of an array');
    { a sequence the caller changes after handing it over leaves the maps
      made of it as they were }
    { (items without spare room, which a map would share) }
    V := Two(F.Int(1), F.Int(2));
    SetLength(V.Items, V.Count);
    M := LandrixXmlXPathMakeMap([F.Int(1)], [V], nil);
    V.Items[0] := F.Int(9);
    LandrixXmlXPathMapEntries(F.Evaluator, M, Keys, Values);
    CheckEquals(1, Integer(Values[0].Items[0].Bits), 'LandrixXmlXPathMakeMap: the value copied');
    V := Two(F.Int(1), F.Int(2));
    SetLength(V.Items, V.Count);
    F.Evaluator.BindValue(F.SlotA, V);
    M := F.Item('map{''k'': $a}');
    V.Items[0] := F.Int(9);
    CheckEqualsStr('1 2', F.Text('$a', nil), 'BindValue: the value copied');
    LandrixXmlXPathMapEntries(F.Evaluator, M, Keys, Values);
    CheckEquals(1, Integer(Values[0].Items[0].Bits), 'BindValue: the map made of the variable');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    E := TLandrixXmlXPathExpression.Create(U('map{''k'': .}'), F.Context);
    try
      Focus.Node := -1;
      Focus.Item := One(F.Int(1));
      SetLength(Focus.Item.Items, 1);
      Focus.Position := 1;
      Focus.Size := 1;
      M := F.Evaluator.EvaluateInFocus(E, Focus).Items[0];
      Focus.Item.Items[0] := F.Int(9);
      LandrixXmlXPathMapEntries(F.Evaluator, M, Keys, Values);
      CheckEquals(1, Integer(Values[0].Items[0].Bits), 'EvaluateInFocus: the context item copied');
    finally
      E.Free;
    end;
  finally
    F.Free;
  end;
end;

{ the integers From to N joined with spaces }
function Upto(From, N: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := From to N do
  begin
    if I > From then
      Result := Result + ' ';
    Result := Result + IntToStr(I);
  end;
end;

{ the storage of maps through the functions of the map namespace: the
  switch between the flat form (up to 16 entries) and the trie, insertion
  order (a replaced key keeps its place and becomes the new key, a key
  removed and put again comes last), sharing (the map before a change is
  unchanged) }
procedure TestMapStorage;
var
  F: TFixture;
  I, Size: Integer;
  M: TLandrixXmlXPathItem;
  Raised: string;
begin
  F := TFixture.Create;
  try
    F.Evaluator.BindValue(F.SlotA, One(F.Item('fold-left(1 to 16, map{}, function($m, $i) { map:put($m, $i, 10 * $i) })')));
    CheckEqualsStr(Upto(1, 16), F.Text('map:keys($a)', nil), 'the order of 16 entries');
    F.Evaluator.BindValue(F.SlotB, One(F.Item('map:put($a, 17, 170)')));
    CheckEqualsStr(Upto(1, 17), F.Text('map:keys($b)', nil), 'the order of 17 entries');
    CheckEqualsStr('16 17', F.Text('map:size($a), map:size($b)', nil), 'the map before is unchanged');
    CheckEqualsStr('false true', F.Text('map:contains($a, 17), map:contains($b, 17)', nil), 'the new key');
    CheckEqualsStr('true', F.Text('every $i in 1 to 17 satisfies $b($i) eq 10 * $i', nil), 'the values of 17 entries');
    CheckEqualsStr('', F.Text('$b(18)', nil), 'no key 18');
    { replacing keeps the place; the key becomes the new one }
    F.Evaluator.BindValue(F.SlotM, One(F.Item('map:put($b, xs:long(3), -3)')));
    CheckEqualsStr(Upto(1, 17), F.Text('map:keys($m)', nil), 'a replaced key keeps its place');
    CheckEqualsStr('17 -3 30', F.Text('map:size($m), $m(3), $b(3)', nil), 'replaced, not added');
    CheckEqualsStr('true false', F.Text('map:keys($m)[3] instance of xs:long, map:keys($b)[3] instance of xs:long', nil),
      'the new key is kept');
    CheckEqualsStr(Upto(1, 16), F.Text('map:keys(map:put($a, xs:long(3), -3))', nil),
      'a replaced key keeps its place (flat)');
    { removed: 16 entries again in their order; put again: at the end }
    CheckEqualsStr('1 2 3 4 6 7 8 9 10 11 12 13 14 15 16 17', F.Text('map:keys(map:remove($m, 5))', nil),
      'the order after a removal');
    CheckEqualsStr('-3', F.Text('map:remove($m, 5)(3)', nil), 'the value after the switch');
    CheckEqualsStr('1 2 3 4 6 7 8 9 10 11 12 13 14 15 16 17 5', F.Text('map:keys(map:put(map:remove($m, 5), 5, 50))', nil),
      'removed and put again: at the end');
    CheckEqualsStr('17', F.Text('map:size(map:remove($m, 99))', nil), 'removing a missing key');
    CheckEqualsStr('2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 1', F.Text('map:keys(map:put(map:remove($a, 1), 1, 1))', nil),
      'removed and put again (flat)');
    CheckEqualsStr('2 4 6', F.Text('map:keys(map:remove(map:merge((1 to 6) ! map{.: .}), (1, 3, 5, 7)))', nil),
      'several keys removed');
    { from a trie of 200 entries down to the empty map, one key at a time }
    M := F.Item('map:merge((1 to 200) ! map{.: .})');
    for I := 200 downto 1 do
    begin
      F.Evaluator.BindValue(F.SlotM, One(M));
      M := F.Item('map:remove($m, ' + IntToStr(I) + ')');
      F.Evaluator.BindValue(F.SlotM, One(M));
      Size := StrToInt(F.Text('map:size($m)', nil));
      CheckEquals(I - 1, Size, 'the size after removing ' + IntToStr(I));
      if (Size = 16) or (Size = 17) or (Size = 100) then
        CheckEqualsStr(Upto(1, Size), F.Text('map:keys($m)', nil), 'the keys after the removals to ' + IntToStr(Size));
    end;
    { the same key in another type }
    CheckEqualsStr('1', F.Text('map:size(map:put(map{1: 1}, 1.0, 2))', nil), 'put with 1.0 on 1');
    CheckEqualsStr('true', F.Text('map:keys(map:put(map{1: 1}, 1.0, 2)) instance of xs:decimal', nil), 'the key 1.0');
    CheckEqualsStr('1', F.Text('map:size(map:put(map{xs:double(''NaN''): 1}, xs:float(''NaN''), 2))', nil),
      'NaN is the same key as NaN');
    Raised := F.Text('map:put(map{}, map{}, 1)', nil);
    CheckEqualsStr('error FOTY0013', Raised, 'a map is no key');
  finally
    F.Free;
  end;
end;

{ map:merge: duplicates and order; the builder (many maps) and the
  persistent first map (few entries put into a large one) agree }
procedure TestMapMerge;
var
  F: TFixture;
begin
  F := TFixture.Create;
  try
    CheckEqualsStr('3 1 2 4', F.Text('map:keys(map:merge((map{3: 1, 1: 2}, map{2: 3, 3: 4, 4: 5})))', nil),
      'the order of first occurrence');
    CheckEqualsStr('1 2 3 5', F.Text('let $m := map:merge((map{3: 1, 1: 2}, map{2: 3, 3: 4, 4: 5})) return ' +
      'map:keys($m) ! $m(.)', nil), 'use-first by default');
    CheckEqualsStr('3 1 2 4 / 4 2 3 5', F.Text('let $m := map:merge((map{3: 1, 1: 2}, map{2: 3, 3: 4, 4: 5}), ' +
      'map{''duplicates'': ''use-last''}) return (map:keys($m), ''/'', map:keys($m) ! $m(.))', nil), 'use-last');
    CheckEqualsStr('1 4 2 3 5', F.Text('let $m := map:merge((map{3: 1, 1: 2}, map{2: 3, 3: 4, 4: 5}), ' +
      'map{''duplicates'': ''combine''}) return map:keys($m) ! $m(.)', nil), 'combine');
    CheckEqualsStr('true', F.Text('map:keys(map:merge((map{1: 1}, map{1.0: 2}), map{''duplicates'': ''combine''})) ' +
      'instance of xs:decimal', nil), 'combine takes the last key');
    CheckEqualsStr('error FOJS0003', F.Text('map:merge((map{1: 1}, map{1.0: 2}), map{''duplicates'': ''reject''})',
      nil), 'reject');
    CheckEqualsStr('error FOJS0005', F.Text('map:merge((), map{''duplicates'': ''first''})', nil),
      'an unknown policy without maps');
    { a large first map and a few more entries: put into it }
    F.Evaluator.BindValue(F.SlotA, One(F.Item('map:merge((1 to 1000) ! map{.: .})')));
    CheckEqualsStr('1002 -5 1001 1002', F.Text('let $m := map:merge(($a, map{1001: 1001, 5: -5}, map{1002: 1002}), ' +
      'map{''duplicates'': ''use-last''}) return (map:size($m), $m(5), map:keys($m)[position() ge 1001])', nil),
      'use-last into a large map');
    CheckEqualsStr('5 -5 / 5 1001', F.Text('let $m := map:merge(($a, map{1001: 1001, 5: -5}), ' +
      'map{''duplicates'': ''combine''}) return ($m(5), ''/'', map:keys($m)[5], map:keys($m)[last()])', nil),
      'combine into a large map');
    CheckEqualsStr('5', F.Text('map:merge(($a, map{5: -5}))(5)', nil), 'use-first into a large map');
    CheckEqualsStr('error FOJS0003', F.Text('map:merge(($a, map{5: -5}), map{''duplicates'': ''reject''})', nil),
      'reject into a large map');
    CheckEqualsStr('1000', F.Text('map:size(map:merge(($a, map{})))', nil), 'an empty map into a large map');
    { a few entries before a large map: first in the order }
    CheckEqualsStr('x 5 y 1 2 3 4 6 / 1002 a', F.Text('let $m := map:merge((map{''x'': 1, 5: ''a''}, ' +
      'map{5: ''c'', ''y'': 2}, $a)) return (subsequence(map:keys($m), 1, 8), ''/'', map:size($m), $m(5))', nil),
      'use-first before a large map');
    CheckEqualsStr('x 5 y 1 / 5', F.Text('let $m := map:merge((map{''x'': 1, 5: ''a''}, map{''y'': 2}, $a), ' +
      'map{''duplicates'': ''use-last''}) return (subsequence(map:keys($m), 1, 4), ''/'', $m(5))', nil),
      'use-last before a large map');
    CheckEqualsStr('x 5 1 / a c 5', F.Text('let $m := map:merge((map{''x'': 1, 5: ''a''}, map{5: ''c''}, $a), ' +
      'map{''duplicates'': ''combine''}) return (subsequence(map:keys($m), 1, 3), ''/'', $m(5))', nil),
      'combine before a large map');
    CheckEqualsStr('error FOJS0003', F.Text('map:merge((map{5: 1}, $a), map{''duplicates'': ''reject''})', nil),
      'reject before a large map');
    CheckEqualsStr('y x 1 2 1000 z', F.Text('let $m := map:put(map:merge((map{''y'': 1}, map:merge((map{''x'': 1}, $a)))), ' +
      '''z'', 1) return (map:keys($m)[position() = (1 to 4, 1002, 1003)])', nil), 'put after two merges in front');
    CheckEqualsStr('3 2 1', F.Text('map:keys(map:remove(fold-left(1 to 1000, map{}, function($m, $i) { ' +
      'map:merge((map{$i: $i}, $m)) }), 4 to 1000))', nil), 'back to a small map, the order kept');
    CheckEqualsStr('1', F.Text('map:size(map:merge(map{1: 2}, map{''x'': 1}))', nil), 'one map');
  finally
    F.Free;
  end;
end;

procedure TestStorage;
begin
  CheckEqualsStr('', LandrixXmlXPathContainerSelfCheck, 'the checks of the storage');
end;

{ map:find through 100,000 levels of maps and arrays: no recursion }
procedure TestMapFindDeep;
var
  F: TFixture;
begin
  F := TFixture.Create;
  try
    F.Evaluator.BindValue(F.SlotA, One(F.Item('fold-left(1 to 100000, map{0: 1}, function($m, $i) { ' +
      'if ($i mod 2 = 0) then map:entry(1, $m) else map{1: [$m]} })')));
    CheckEqualsStr('1', F.Text('map:find($a, 0)?*', nil), 'the innermost value');
    CheckEqualsStr('100000', F.Text('count(map:find($a, 1)?*)', nil), 'a value on every level');
    CheckEqualsStr('true', F.Text('deep-equal($a, $a)', nil), 'deep-equal of the nesting');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    Check(True, 'released');
    { the order: of a map the value of the key and what it holds first,
      then what the other values hold, in the order of the map (F&O 3.1
      section 17.1.7) }
    CheckEqualsStr('Kit Part R', F.Text('map:find(map{''returns'': map{''items'': [map{''id'': ''R''}]}, ' +
      '''items'': [map{''id'': ''Kit'', ''items'': [map{''id'': ''Part''}]}]}, ''items'')?*?1?id', nil),
      'map:find: the value of the key searched before the others');
    CheckEqualsStr('C C B', F.Text('map:find(map{''k'': map{''k'': ''C''}, ''branch'': map{''k'': ''B''}}, ''k'')?* ! ' +
      '(if (. instance of map(*)) then ?k else .)', nil), 'the order of map:find');
    { a value shared 2^30 times: each part searched once }
    CheckEqualsStr('0', F.Text('count(map:find(fold-left(1 to 30, map{}, function($a, $i) { [$a, $a] }), ''k'')?*)',
      nil), 'a shared value without the key');
    CheckEqualsStr('1024 1024', F.Text('let $f := map:find(fold-left(1 to 10, [map{''k'': 1}, map{''k'': 2}], ' +
      'function($a, $i) { [$a, $a] }), ''k'') return (count($f?*[. = 1]), count($f?*[. = 2]))', nil),
      'a shared value with the key');
    CheckEqualsStr('1 2 1 2', F.Text('map:find([[map{''k'': 1}, map{''k'': 2}], [map{''k'': 1}, map{''k'': 2}]], ''k'')?*',
      nil), 'equal values, not shared');
  finally
    F.Free;
  end;
end;

{ large maps through the functions of the map namespace: 100,000 puts,
  merges, removals, a combined key; the arrays of the constructors (the
  work they take is counted in LandrixXmlXPathContainerSelfCheck) }
procedure TestLargeMaps;
var
  F: TFixture;
begin
  F := TFixture.Create;
  try
    F.Evaluator.BindValue(F.SlotA, One(F.Item('fold-left(0 to 99999, map{}, function($m, $i) { map:put($m, $i, $i + 1) })')));
    CheckEqualsStr('100000', F.Text('map:size($a)', nil), '100,000 keys by map:put');
    CheckEqualsStr('true', F.Text('every $i in 0 to 99999 satisfies $a($i) eq $i + 1', nil), 'every key');
    CheckEqualsStr('false', F.Text('map:contains($a, 100000)', nil), 'a missing key');
    CheckEqualsStr('true', F.Text('deep-equal(map:keys($a), 0 to 99999)', nil), 'the insertion order');
    CheckEqualsStr('0', F.Text('map:size(map:remove($a, 0 to 99999))', nil), 'every key removed');
    CheckEqualsStr('true', F.Text('let $m := map:remove($a, (0 to 99999)[. mod 2 = 0]) return ' +
      'map:size($m) = 50000 and deep-equal(map:keys($m), (0 to 99999)[. mod 2 = 1])', nil), 'half of the keys removed');
    { a key that hashes like another one is likely among 300,000 keys (the
      buckets of the trie): every key found, the order kept }
    F.Evaluator.BindValue(F.SlotB, One(F.Item('map:merge((1 to 300000) ! map{.: -.})')));
    CheckEqualsStr('true', F.Text('every $i in 1 to 300000 satisfies $b($i) eq -$i', nil), '300,000 keys by map:merge');
    CheckEqualsStr('true', F.Text('deep-equal(map:keys($b), 1 to 300000)', nil), 'the order of 300,000 keys');
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
    CheckEqualsStr('20000 20000', F.Text('let $m := fold-left(1 to 20000, map{}, function($m, $i) { ' +
      'map:merge(($m, map{$i: $i})) }) return (map:size($m), map:keys($m)[last()])', nil), 'merged one at a time');
    CheckEqualsStr('100000 100000 1', F.Text('let $m := fold-left(1 to 100000, map{}, function($m, $i) { ' +
      'map:merge((map:entry($i, $i), $m)) }) return (map:size($m), map:keys($m)[position() = (1, last())])', nil),
      'merged one at a time in front');
    CheckEqualsStr('100000 1 100000', F.Text('let $v := map:merge((1 to 100000) ! map{0: .}, ' +
      'map{''duplicates'': ''combine''})(0) return (count($v), $v[1], $v[last()])', nil), 'one key combined 100,000 times');
    CheckEqualsStr('5000 517', F.Text('let $s := map:merge((1 to 5000) ! map{''k'' || .: .}) return ' +
      '(map:size($s), $s(''k517''))', nil), 'string keys');
    CheckEqualsStr('5000', F.Text('map:merge((1 to 5000) ! map{''k'' || .: .})(xs:untypedAtomic(''k5000''))', nil),
      'an untyped key');
    { arrays of the constructors: flat up to 32 members, a vector above }
    CheckEqualsStr(Upto(1, 32) + ' / ' + Upto(1, 33), F.Text('array{1 to 32}?*, ''/'', array{1 to 33}?*', nil),
      'the members of 32 and 33');
    F.Evaluator.BindValue(F.SlotB, One(F.Item('array{0 to 99999}')));
    CheckEqualsStr('true 54321', F.Text('(every $i in 1 to 100000 satisfies $b($i) eq $i - 1), $b(54322)', nil),
      'every member of 100,000');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
  finally
    F.Free;
  end;
end;

{ nested 100,000 levels: built, read and released without recursion }
procedure TestDeepNesting;
const
  N = 100000;
var
  F: TFixture;
  A, B, M: TLandrixXmlXPathItem;
  I: Integer;
begin
  F := TFixture.Create;
  try
    A := LandrixXmlXPathMakeArray([One(F.Int(1))], nil);
    B := A;
    for I := 1 to N do
    begin
      A := LandrixXmlXPathMakeArray([One(A)], nil);
      B := LandrixXmlXPathMakeArray([One(B)], nil);
    end;
    M := LandrixXmlXPathMakeMap([F.Int(0)], [One(F.Int(1))], nil);
    for I := 1 to N do
      M := LandrixXmlXPathMakeMap([F.Int(1)], [One(M)], nil);
    F.Evaluator.BindValue(F.SlotA, One(A));
    F.Evaluator.BindValue(F.SlotB, One(B));
    F.Evaluator.BindValue(F.SlotM, One(M));
    CheckEqualsStr('1', F.Text('$a', nil), 'a nested array as simple content');
    CheckEqualsStr('1', F.Text('data($a)', nil), 'a nested array atomized');
    CheckEqualsStr('true', F.Text('deep-equal($a, $b)', nil), 'deep-equal of nested arrays');
    CheckEqualsStr('true', F.Text('deep-equal($m, $m)', nil), 'deep-equal of nested maps');
    CheckEqualsStr('1', F.Text('serialize($a)', nil), 'a nested array serialized');
    { released: the variables, then the locals }
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotM, LandrixXmlXPathEmpty);
    A.Payload := nil;
    B.Payload := nil;
    M.Payload := nil;
    Check(True, 'released');
  finally
    F.Free;
  end;
end;

{ a value shared by both members of an array on each of 60 levels (2^60
  paths) against a type 61 levels deep: each value is read once per
  type, else the test would never end; a map the same way }
procedure TestSharedMatch;
const
  Levels = 60;
var
  F: TFixture;
  A, M: TLandrixXmlXPathItem;
  ArrayType, MapType, BadType: string;
  I: Integer;
  Lazy: TLandrixXmlXPathExpression;
begin
  F := TFixture.Create;
  try
    A := LandrixXmlXPathMakeArray([One(F.Int(1))], nil);
    M := LandrixXmlXPathMakeMap([F.Int(0)], [One(F.Int(1))], nil);
    ArrayType := 'xs:integer';
    BadType := 'xs:string';
    MapType := 'xs:integer';
    for I := 1 to Levels do
    begin
      A := LandrixXmlXPathMakeArray([One(A), One(A)], nil);
      M := LandrixXmlXPathMakeMap([F.Int(1), F.Int(2)], [One(M), One(M)], nil);
      ArrayType := 'array(' + ArrayType + ')';
      BadType := 'array(' + BadType + ')';
      MapType := 'map(xs:integer, ' + MapType + ')';
    end;
    ArrayType := 'array(' + ArrayType + ')';
    BadType := 'array(' + BadType + ')';
    MapType := 'map(xs:integer, ' + MapType + ')';
    F.Evaluator.BindValue(F.SlotA, One(A));
    F.Evaluator.BindValue(F.SlotM, One(M));
    CheckEqualsStr('true', F.Text('$a instance of ' + ArrayType, nil), 'a shared array');
    CheckEqualsStr('false', F.Text('$a instance of ' + BadType, nil), 'a shared array of another type');
    CheckEqualsStr('true', F.Text('$m instance of ' + MapType, nil), 'a shared map');
    CheckEqualsStr('true', F.Text('count(($a, $a, $m) treat as item()+) = 3 and ' +
      'exists(function($x as ' + ArrayType + ') { $x }($a))', nil), 'a shared array as an argument');
    { the limit: a level per call towards MaxDepth }
    F.Evaluator.MaxDepth := 10;
    CheckEqualsStr('error FOER0000', F.Text('$a instance of ' + ArrayType, nil), 'beyond MaxDepth');
    { a lazy variable whose type check reached MaxDepth keeps no error:
      read within a larger MaxDepth, it is checked again }
    Lazy := TLandrixXmlXPathExpression.Create(U('[[1]]'), F.Context);
    try
      F.Evaluator.BindLazyAs(F.SlotB, Lazy, 0, LandrixXmlXPathParseSequenceType(U('array(array(xs:integer))'),
        F.Context));
      F.Evaluator.MaxDepth := 1;
      CheckEqualsStr('error FOER0000', F.Text('$b?1?1', nil), 'a lazy variable checked beyond MaxDepth');
      F.Evaluator.MaxDepth := 2;
      CheckEqualsStr('1', F.Text('$b?1?1', nil), 'the same variable within a larger MaxDepth');
      F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
    finally
      Lazy.Free;
    end;
  finally
    F.Free;
  end;
end;

{ deep-equal of containers that share their members: each pair compared
  once (2^60 paths otherwise), a pair with a function item still an
  error }
procedure TestSharedDeepEqual;
const
  Levels = 60;
var
  F: TFixture;
  A, B, M: TLandrixXmlXPathItem;
  I: Integer;
begin
  F := TFixture.Create;
  try
    A := LandrixXmlXPathMakeArray([One(F.Int(1))], nil);
    B := LandrixXmlXPathMakeArray([One(F.Int(1))], nil);
    M := LandrixXmlXPathMakeMap([F.Int(0)], [One(F.Int(1))], nil);
    for I := 1 to Levels do
    begin
      A := LandrixXmlXPathMakeArray([One(A), One(A)], nil);
      B := LandrixXmlXPathMakeArray([One(B), One(B)], nil);
      M := LandrixXmlXPathMakeMap([F.Int(1), F.Int(2)], [One(M), One(M)], nil);
    end;
    F.Evaluator.BindValue(F.SlotA, One(A));
    F.Evaluator.BindValue(F.SlotB, One(B));
    F.Evaluator.BindValue(F.SlotM, One(M));
    CheckEqualsStr('true', F.Text('deep-equal($a, $a)', nil), 'a shared array with itself');
    CheckEqualsStr('true', F.Text('deep-equal($a, $b)', nil), 'two shared arrays of the same structure');
    CheckEqualsStr('true', F.Text('deep-equal($m, $m)', nil), 'a shared map with itself');
    CheckEqualsStr('false', F.Text('deep-equal([$a, 1], [$b, 2])', nil), 'a difference after them');
    CheckEqualsStr('false', F.Text('deep-equal($a, $m)', nil), 'an array and a map');
    CheckEqualsStr('error FOTY0015', F.Text('deep-equal([$a, abs#1], [$a, abs#1])', nil),
      'a function item after them');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotM, LandrixXmlXPathEmpty);
  finally
    F.Free;
  end;
end;

{ maps and arrays in expressions: the guards }
procedure TestGuards;
var
  F: TFixture;
  M, A, B: TLandrixXmlXPathItem;
  E: TLandrixXmlXPathExpression;
  R: TLandrixXmlXPathResult;
  Raised: string;
begin
  F := TFixture.Create;
  try
    M := LandrixXmlXPathMakeMap([F.Int(1)], [One(F.Int(2))], nil);
    A := LandrixXmlXPathMakeArray([One(F.Int(5)), One(F.Int(6))], nil);
    B := LandrixXmlXPathMakeArray([One(F.Int(1)), One(LandrixXmlXPathMakeArray([One(F.Int(2)),
      One(LandrixXmlXPathMakeArray([One(F.Int(3))], nil))], nil)), LandrixXmlXPathEmpty], nil);
    F.Evaluator.BindValue(F.SlotM, One(M));
    F.Evaluator.BindValue(F.SlotA, One(A));
    F.Evaluator.BindValue(F.SlotB, One(B));
    CheckEqualsStr('1 2 3', F.Text('data($b)', nil), 'an array atomized');
    CheckEqualsStr('1 2 3', F.Text('$b', nil), 'an array as simple content');
    CheckEqualsStr('3', F.Text('count(data($b))', nil), 'the atomized array flattened');
    CheckEqualsStr('error FOTY0013', F.Text('data($m)', nil), 'a map atomized');
    CheckEqualsStr('error FOTY0013', F.Text('$m', nil), 'a map as simple content');
    CheckEqualsStr('error FOTY0014', F.Text('string($a)', nil), 'the string of an array');
    CheckEqualsStr('error FOTY0014', F.Text('string($m)', nil), 'the string of a map');
    CheckEqualsStr('error FORG0006', F.Text('boolean($a)', nil), 'the boolean of an array');
    CheckEqualsStr('error FORG0006', F.Text('boolean($m)', nil), 'the boolean of a map');
    CheckEqualsStr('true true true false', F.Text('$m instance of map(*), $a instance of array(*), ' +
      '$a instance of function(*), $m instance of array(*)', nil), 'instance of');
    CheckEqualsStr('1 1', F.Text('function-arity($m), function-arity($a)', nil), 'the arity');
    CheckEqualsStr('false false', F.Text('$m instance of function(item(), item()) as item()*, ' +
      '$a instance of function() as item()*', nil), 'instance of a function test of another arity');
    CheckEqualsStr('false true true', F.Text('$m instance of function(item()) as item()*, ' +
      '$m instance of function(xs:string) as xs:integer?, $a instance of function(xs:integer) as xs:integer', nil),
      'instance of a function test of arity 1');
    CheckEqualsStr('0 0', F.Text('count(function-name($m)), count(function-name($a))', nil), 'no name');
    CheckEqualsStr('2', F.Text('$m(1)', nil), 'a map called');
    CheckEqualsStr('2', F.Text('$m(1.0)', nil), 'a map called with the same key');
    CheckEqualsStr('', F.Text('$m(xs:untypedAtomic(''1''))', nil), 'an untyped key is not cast');
    CheckEqualsStr('error XPTY0004', F.Text('$m(())', nil), 'a map called with no key');
    CheckEqualsStr('error XPTY0004', F.Text('$m((1, 2))', nil), 'a map called with two keys');
    CheckEqualsStr('6', F.Text('$a(2)', nil), 'an array called');
    CheckEqualsStr('6', F.Text('$a(xs:untypedAtomic(''2''))', nil), 'an untyped index is cast');
    CheckEqualsStr('error FOAY0001', F.Text('$a(3)', nil), 'an index past the end');
    CheckEqualsStr('error FOAY0001', F.Text('$a(0)', nil), 'the index 0');
    CheckEqualsStr('error XPTY0004', F.Text('$a(''2'')', nil), 'a string index');
    CheckEqualsStr('error XPTY0004', F.Text('$a(2.0)', nil), 'a decimal index');
    CheckEqualsStr('5 6', F.Text('serialize($a)', nil), 'an array serialized');
    CheckEqualsStr('error SENR0001', F.Text('serialize($m)', nil), 'a map serialized');
    { deep-equal }
    CheckEqualsStr('true', F.Text('deep-equal($a, $a)', nil), 'deep-equal of an array');
    CheckEqualsStr('false', F.Text('deep-equal($a, $b)', nil), 'deep-equal of two arrays');
    CheckEqualsStr('true', F.Text('deep-equal($m, $m)', nil), 'deep-equal of a map');
    CheckEqualsStr('false', F.Text('deep-equal($m, $a)', nil), 'deep-equal of a map and an array');
    CheckEqualsStr('false', F.Text('deep-equal($a, 1)', nil), 'deep-equal of an array and a number');
    CheckEqualsStr('false', F.Text('deep-equal($m, abs#1)', nil), 'deep-equal of a map and a function item');
    CheckEqualsStr('error FOTY0015', F.Text('deep-equal(abs#1, $m)', nil),
      'deep-equal of a function item and a map');
    CheckEqualsStr('error FOTY0015', F.Text('deep-equal(abs#1, $a)', nil),
      'deep-equal of a function item and an array');
    { TLandrixXmlXPathResult }
    E := TLandrixXmlXPathExpression.Create(U('$a, $m'), F.Context);
    R := nil;
    try
      R := F.Evaluator.Evaluate(E, 0);
      CheckEquals(2, R.Count, 'an array and a map');
      Check(R.Kind[0] = xikArray, 'the kind of an array');
      Check(R.Kind[1] = xikMap, 'the kind of a map');
      Check((xikMap in LandrixXmlXPathFunctionItemKinds) and (xikArray in LandrixXmlXPathFunctionItemKinds),
        'maps and arrays are function items');
      CheckEqualsStr('array(*)', R.TypeName(0), 'the type name of an array');
      CheckEqualsStr('map(*)', R.TypeName(1), 'the type name of a map');
      CheckEquals(-1, R.Node[0], 'an array is no node');
      Raised := '';
      try
        R.StringValueUtf8(0);
      except
        on X: ELandrixXmlXPathError do
          Raised := X.XPathCode;
      end;
      CheckEqualsStr('FOTY0014', Raised, 'an array has no string value');
      Raised := '';
      try
        R.AsBoolean;
      except
        on X: ELandrixXmlXPathError do
          Raised := X.XPathCode;
      end;
      CheckEqualsStr('FORG0006', Raised, 'an array and a map have no effective boolean value');
    finally
      R.Free;
      E.Free;
    end;
  finally
    F.Free;
  end;
end;

{ the error of making an array of the member S with the evaluator E:
  the XPath code, "invalid argument" or '' }
function ArrayError(const S: TLandrixXmlXPathSequence; E: TLandrixXmlXPathEvaluator): string;
begin
  Result := '';
  try
    LandrixXmlXPathMakeArray([S], E);
  except
    on X: ELandrixXmlXPathError do
      Result := X.XPathCode;
    on X: ELandrixXmlError do
      if X.Code = xecInvalidArgument then
        Result := 'invalid argument'
      else
        Result := 'other';
  end;
end;

{ the same for putting S into a map }
function PutError(const Key: TLandrixXmlXPathItem; const S: TLandrixXmlXPathSequence;
  E: TLandrixXmlXPathEvaluator): string;
begin
  Result := '';
  try
    LandrixXmlXPathMakeMap([Key], [S], E);
  except
    on X: ELandrixXmlXPathError do
      Result := X.XPathCode;
    on X: ELandrixXmlError do
      if X.Code = xecInvalidArgument then
        Result := 'invalid argument'
      else
        Result := 'other';
  end;
end;

{ the XPath code of reading the map or array C with the evaluator E,
  '' if it can be read }
function ReadError(E: TLandrixXmlXPathEvaluator; const C: TLandrixXmlXPathItem): string;
var
  Keys: TLandrixXmlXPathItems;
  Values: TLandrixXmlXPathSequences;
begin
  Result := '';
  try
    if C.Kind = xikMap then
      LandrixXmlXPathMapEntries(E, C, Keys, Values)
    else
      LandrixXmlXPathArrayMembers(E, C);
  except
    on X: ELandrixXmlXPathError do
      Result := X.XPathCode;
  end;
end;

{ maps and arrays with nodes or bound function items belong to their
  evaluator }
procedure TestOwners;
var
  F: TFixture;
  Second: TLandrixXmlXPathEvaluator;
  Node, Focused: TLandrixXmlXPathItem;
  A, M, Pure: TLandrixXmlXPathItem;
begin
  F := TFixture.Create;
  Second := nil;
  try
    Second := TLandrixXmlXPathEvaluator.Create(F.Tree);
    Second.SetGlobalCount(F.Context.VariableCount);
    Node := F.Item('/r/a');
    Focused := F.Item('/r/b ! local-name#0');
    A := LandrixXmlXPathMakeArray([One(Node)], F.Evaluator);
    M := LandrixXmlXPathMakeMap([F.Int(1)], [One(Focused)], nil);
    Pure := LandrixXmlXPathMakeArray([One(F.Int(1)), One(LandrixXmlXPathMakeMap([F.Int(2)], [LandrixXmlXPathEmpty], nil))], nil);
    CheckEqualsStr('invalid argument', ArrayError(One(Node), nil), 'a node needs the evaluator');
    CheckEqualsStr('invalid argument', PutError(F.Int(1), One(Node), nil), 'a node in a map needs the evaluator');
    CheckEqualsStr('', ArrayError(One(Node), F.Evaluator), 'a node with its evaluator');
    CheckEqualsStr('FOER0000', ArrayError(Two(Node, Focused), Second), 'two evaluators in one array');
    CheckEqualsStr('FOER0000', PutError(F.Int(1), Two(A, Node), Second), 'two evaluators in one map');
    F.Evaluator.BindValue(F.SlotA, One(A));
    F.Evaluator.BindValue(F.SlotM, One(M));
    F.Evaluator.BindValue(F.SlotB, One(Pure));
    Second.BindValue(F.SlotA, One(A));
    Second.BindValue(F.SlotM, One(M));
    Second.BindValue(F.SlotB, One(Pure));
    CheckEqualsStr('a', F.Text('local-name($a(1))', nil), 'the node in its evaluator');
    CheckEqualsStr('1', F.Text('data($a)', nil), 'the node atomized in its evaluator');
    CheckEqualsStr('b', F.Text('$m(1)()', nil), 'the focused function in its evaluator');
    CheckEqualsStr('error FOER0000', F.Text('local-name($a(1))', Second), 'the node in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('data($a)', Second), 'atomized in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('$a', Second), 'simple content in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('$m(1)', Second), 'a map called in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('deep-equal($a, $a)', Second), 'deep-equal in another evaluator');
    CheckEqualsStr('1', F.Text('$b(1)', Second), 'atomic values only: free');
    { typed tests read the content (map(*), array(*) do not) }
    CheckEqualsStr('true', F.Text('$a instance of array(element(a))', nil), 'a typed test in its evaluator');
    CheckEqualsStr('error FOER0000', F.Text('$a instance of array(element(a))', Second),
      'a typed test in another evaluator');
    CheckEqualsStr('true', F.Text('$a instance of array(*)', Second), 'array(*) in another evaluator');
    CheckEqualsStr('false', F.Text('$b instance of array(xs:integer)', Second), 'atomic values typed: free');
    CheckEqualsStr('1', F.Text('function($g as function(xs:integer) as item()?) {1}($m)', nil),
      'a map as a function test in its evaluator');
    CheckEqualsStr('error FOER0000', F.Text('function($g as function(xs:integer) as item()?) {1}($m)', Second),
      'a map as a function test in another evaluator');
    { the routines that read them check the evaluator }
    CheckEqualsStr('FOER0000', ReadError(Second, A), 'the members read with another evaluator');
    CheckEqualsStr('FOER0000', ReadError(Second, M), 'the entries read with another evaluator');
    CheckEqualsStr('', ReadError(F.Evaluator, A), 'the members read with their evaluator');
    CheckEqualsStr('', ReadError(Second, Pure), 'atomic values read with another evaluator');
    { an inline function that captures a bound array is bound too }
    CheckEqualsStr('1', F.Text('let $f := function() { $a } return count($f())', nil),
      'a captured array called in its evaluator');
    CheckEqualsStr('error FOER0000', F.Text('let $f := function() { $a } return count($f())', Second),
      'a captured array of another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('let $f := function() { count($a), implicit-timezone() } return function-arity($f)',
      Second), 'a captured array of another evaluator and a body of this one');
    { the functions of the map namespace bind what they make only to
      what it holds }
    Second.BindValue(F.SlotA, One(F.Item('map:remove(map{1: /r/a, 2: 2}, 1)')));
    CheckEqualsStr('2', F.Text('$a(2)', Second), 'a node removed: free');
    Second.BindValue(F.SlotA, One(F.Item('map:put(map{1: /r/a, 2: 2}, 1, 5)')));
    CheckEqualsStr('5', F.Text('$a(1)', Second), 'a node replaced: free');
    Second.BindValue(F.SlotA, One(F.Item('map:merge((map{1: /r/a}, map{1: 3}), map{''duplicates'': ''use-last''})')));
    CheckEqualsStr('3', F.Text('$a(1)', Second), 'a node merged away: free');
    Second.BindValue(F.SlotA, One(F.Item('map:merge((map{1: /r/a}, map{1: /r/b}, map{1: 3, 2: 4}), ' +
      'map{''duplicates'': ''use-last''})')));
    CheckEqualsStr('3', F.Text('$a(1)', Second), 'two nodes merged away: free');
    Second.BindValue(F.SlotA, One(F.Item('map:merge((map{1: 3}, map{1: /r/a}, map{2: 4}), ' +
      'map{''duplicates'': ''use-last''})')));
    CheckEqualsStr('error FOER0000', F.Text('$a(2)', Second), 'a node merged in last: bound');
    Second.BindValue(F.SlotA, One(F.Item('map:entry(1, /r/a)')));
    CheckEqualsStr('error FOER0000', F.Text('$a(1)', Second), 'map:entry with a node: bound');
    Second.BindValue(F.SlotA, One(F.Item('map:find(map{1: map{1: /r/a}}, 1)')));
    CheckEqualsStr('error FOER0000', F.Text('$a(2)', Second), 'map:find with a node: bound');
    Second.BindValue(F.SlotA, One(F.Item('map:merge((map{0: /r/a}, map:merge((1 to 100) ! map{.: .})))')));
    CheckEqualsStr('error FOER0000', F.Text('$a(1)', Second), 'a node merged before a large map: bound');
    Second.BindValue(F.SlotA, One(F.Item('map:merge((map{1: /r/a}, map:merge((1 to 100) ! map{.: .})), ' +
      'map{''duplicates'': ''use-last''})')));
    CheckEqualsStr('1', F.Text('$a(1)', Second), 'a node replaced by one of a large map: free');
    Second.BindValue(F.SlotA, One(F.Item('[/r/a]')));
    CheckEqualsStr('error FOER0000', F.Text('apply(string#1, $a)', Second), 'fn:apply in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('map:size($m)', Second), 'map:size in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('map:merge($m)', Second), 'map:merge in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('map:merge(map{}, $m)', Second), 'options of another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('map:find([$m], 1)', Second), 'map:find in another evaluator');
    CheckEqualsStr('1', F.Text('map:size($m)', nil), 'map:size in its evaluator');
    { the dynamic context changes }
    F.Evaluator.ImplicitTimeZone := 60;
    CheckEqualsStr('error FOER0000', F.Text('$m(1)', nil), 'a captured focus after a new time zone');
    CheckEqualsStr('1', F.Text('$b(1)', nil), 'atomic values after a new time zone');
  finally
    Second.Free;
    F.Free;
  end;
end;

{ the integers From to N as members, each in parentheses }
function Members(From, N: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := From to N do
    Result := Result + '(' + IntToStr(I) + ')';
end;

const
  { the members of $x, each in parentheses (an XPath expression) }
  ShowMembers = 'string-join(array:for-each($x, function($m) { ''('' || string-join($m ! string(), '' '') || '')'' })?*)';

{ ShowMembers for the array Expr }
function Show(const Expr: string): string;
begin
  Result := 'let $x := ' + Expr + ' return ' + ShowMembers;
end;

{ the storage of arrays through the functions of the array namespace:
  flat up to 32 members (of up to 64 items), a vector above, parts that
  share the vector (views), changes that leave the array before as it
  was, and the errors of positions out of range }
procedure TestArrayStorage;
var
  F: TFixture;
begin
  F := TFixture.Create;
  try
    CheckEqualsStr('(1)()(2 3)', F.Text(Show('[1, (), (2, 3)]'), nil), 'the members');
    CheckEqualsStr('error FOAY0001', F.Text('array:get([1, (), (2, 3)], 4)', nil), 'past the end');
    CheckEqualsStr('error FOAY0001', F.Text('array:get([1, (), (2, 3)], 0)', nil), 'before the start');
    { 32 members and one more; the array before is unchanged }
    F.Evaluator.BindValue(F.SlotA, One(F.Item('fold-left(1 to 32, [], function($a, $i) { array:append($a, $i) })')));
    F.Evaluator.BindValue(F.SlotB, One(F.Item('array:append($a, 33)')));
    CheckEqualsStr(Members(1, 32), F.Text(Show('$a'), nil), 'the members of 32');
    CheckEqualsStr(Members(1, 33), F.Text(Show('$b'), nil), 'the members of 33');
    CheckEqualsStr('(2 3)(2)(3)', F.Text('substring(' + Show('array:put($b, 1, (2, 3))') + ', 1, 11)', nil),
      'put on the vector');
    CheckEqualsStr('(1)(2)', F.Text('substring(' + Show('$b') + ', 1, 6)', nil), 'put leaves the array before');
    CheckEqualsStr('34 (1)(0)(2)', F.Text('let $c := array:insert-before($b, 2, 0) return (array:size($c), ' +
      'substring(' + Show('$c') + ', 1, 9))', nil), 'insert-before');
    CheckEqualsStr(Members(1, 34), F.Text(Show('array:insert-before($b, 34, 34)'), nil), 'insert-before at the end');
    CheckEqualsStr(Members(1, 32) + '(0)(33)', F.Text(Show('array:insert-before($b, 33, 0)'), nil),
      'insert-before the last member');
    CheckEqualsStr(Members(1, 32), F.Text(Show('array:remove($b, 33)'), nil), 'remove the last member');
    CheckEqualsStr('32 (1)(3)(4)', F.Text('let $c := array:remove($b, 2) return (array:size($c), ' +
      'substring(' + Show('$c') + ', 1, 9))', nil), 'remove in the middle');
    CheckEqualsStr(Members(1, 34), F.Text(Show('array:join(($b, [34]))'), nil), 'join a small array');
    CheckEqualsStr('(0)' + Members(1, 33), F.Text(Show('array:join(([0], $b))'), nil), 'join to a small array');
    CheckEqualsStr(Members(1, 33), F.Text(Show('array:join(([], $b, []))'), nil), 'join empty arrays');
    CheckEqualsStr(Members(1, 33), F.Text(Show('$b'), nil), 'the array before all changes');
    { members of many items: a vector of few members }
    CheckEqualsStr('2 65 3 / 60', F.Text('let $c := array:append([1 to 60], 61 to 65) return (array:size($c), ' +
      'count($c(2)) + 60, count(array:put($c, 1, (1, 2, 3))(1)), ''/'', count($c(1)))', nil),
      'members of many items');
    { the parts of 200 members }
    F.Evaluator.BindValue(F.SlotA, One(F.Item('array{0 to 199}')));
    F.Evaluator.BindValue(F.SlotB, One(F.Item('array:subarray($a, 51, 100)')));
    CheckEqualsStr('100 50 149', F.Text('array:size($b), $b(1), $b(100)', nil), 'the members of a part');
    CheckEqualsStr('error FOAY0001', F.Text('$b(101)', nil), 'past the end of a part');
    CheckEqualsStr('101 1000 150 100', F.Text('let $c := array:append($b, 1000) return (array:size($c), $c(101), ' +
      '$a(151), array:size($b))', nil), 'appended to a part: the array and the part unchanged');
    CheckEqualsStr('20 60 79', F.Text('let $c := array:subarray($b, 11, 20) return (array:size($c), $c(1), $c(20))',
      nil), 'a small part of a part');
    CheckEqualsStr('40 39', F.Text('let $c := array:subarray($a, 1, 40) return (array:size($c), $c(40))', nil),
      'a part of less than a quarter');
    CheckEqualsStr('0', F.Text('array:size(array:subarray($a, 201, 0))', nil), 'an empty part at the end');
    CheckEqualsStr('error FOAY0001', F.Text('array:subarray($a, 202, 0)', nil), 'a start past the end');
    CheckEqualsStr('error FOAY0002', F.Text('array:subarray($a, 1, -1)', nil), 'a negative length');
    CheckEqualsStr('error FOAY0001', F.Text('array:subarray($a, 151, 51)', nil), 'a part past the end');
    CheckEqualsStr('error FOAY0001', F.Text('array:subarray($a, 2, 2147483647)', nil), 'a length past the end (overflow)');
    CheckEqualsStr('error FOAY0001', F.Text('array:subarray($a, 2147483647, 1)', nil), 'a start past the end (overflow)');
    CheckEqualsStr('error FOAY0001', F.Text('array:subarray($a, 1, 18446744073709551617)', nil),
      'a length beyond 64 bits');
    CheckEqualsStr('error FOAY0002', F.Text('array:subarray($a, 1, -18446744073709551617)', nil),
      'a negative length beyond 64 bits');
    CheckEqualsStr('51 99 / 50', F.Text('let $c := array:remove($b, 1) return ($c(1), array:size($c), ''/'', $b(1))',
      nil), 'remove the first member of a part');
    CheckEqualsStr('1005 55 55', F.Text('let $c := array:put($b, 6, 1005) return ($c(6), $a(56), $b(6))', nil),
      'put on a part');
    CheckEqualsStr('50 0 51 / 101', F.Text('let $c := array:insert-before($b, 2, 0) return ($c(1), $c(2), $c(3), ' +
      '''/'', array:size($c))', nil), 'insert-before at the start of a part');
    CheckEqualsStr('148 0 149 150 / 101 149', F.Text('let $c := array:insert-before($b, 100, 0) return ($c(99), $c(100), ' +
      '$c(101), $a(151), ''/'', array:size($c), $b(100))', nil), 'insert-before near the end of a part');
    CheckEqualsStr('50 52 148 / 97', F.Text('let $c := array:remove($b, (2, 100, 98)) return ($c(1), $c(2), ' +
      '$c(array:size($c)), ''/'', array:size($c))', nil), 'remove members of a part');
    CheckEqualsStr('50 146 149 / 98 150', F.Text('let $c := array:remove($b, (99, 98)) return ($c(1), $c(97), $c(98), ' +
      '''/'', array:size($c), $a(151))', nil), 'remove members near the end of a part');
    CheckEqualsStr('149 50 / 100 1000', F.Text('let $c := array:join(($b, [1000])) return ($c(100), $c(1), ''/'', ' +
      'array:size($b), $c(101))', nil), 'join to a part');
    { the members after a part in the vector are not the part's }
    CheckEqualsStr('100 150', F.Text('array:size(array:join(($b, []))), array:get(array:join(([], $a)), 151)', nil),
      'join with empty arrays');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
  finally
    F.Free;
  end;
end;

{ large and deep arrays through the functions of the array namespace:
  100,000 appends, puts, parts, joins, removals; a nesting of 100,000
  levels flattened without recursion; folds over 100,000 members }
procedure TestLargeArrays;
var
  F: TFixture;
begin
  F := TFixture.Create;
  try
    F.Evaluator.BindValue(F.SlotA, One(F.Item('fold-left(0 to 99999, [], function($a, $i) { array:append($a, $i) })')));
    CheckEqualsStr('100000', F.Text('array:size($a)', nil), '100,000 members by array:append');
    CheckEqualsStr('true', F.Text('every $i in 1 to 100000 satisfies $a($i) eq $i - 1', nil), 'every member');
    CheckEqualsStr('true', F.Text('deep-equal(array:flatten($a), 0 to 99999)', nil), 'flattened');
    CheckEqualsStr('-1 54322 54320', F.Text('let $c := array:put($a, 54322, -1) return ($c(54322), $c(54323), ' +
      '$a(54321))', nil), 'put');
    CheckEqualsStr('true', F.Text('deep-equal($a, array{0 to 99999})', nil), 'the same as the constructor');
    CheckEqualsStr('99999 1 99999', F.Text('let $c := fold-left(1 to 99999, $a, function($a, $i) { array:tail($a) }) ' +
      'return (array:size(array:tail(array:subarray($a, 1, 100000))) + 0, array:size($c), $c(1))', nil),
      'tails to the last member');
    CheckEqualsStr('50000 99999', F.Text('let $c := array:remove($a, (1 to 100000)[. mod 2 = 1]) return ' +
      '(array:size($c), $c(array:size($c)))', nil), 'every second member removed');
    CheckEqualsStr('100001 7 99999', F.Text('let $c := array:insert-before($a, 50001, 7) return (array:size($c), ' +
      '$c(50001), $c(100001))', nil), 'insert-before in the middle');
    CheckEqualsStr('200000 99999 0', F.Text('let $c := array:join(($a, $a)) return (array:size($c), $c(100000), ' +
      '$c(100001))', nil), 'two large arrays joined');
    CheckEqualsStr('100000 99999 0', F.Text('let $c := array:reverse($a) return (array:size($c), $c(1), $c(100000))',
      nil), 'reversed');
    CheckEqualsStr('4999950000 99999 1', F.Text('array:fold-left($a, 0, function($s, $m) { $s + $m }), ' +
      'array:fold-right($a, (), function($m, $s) { if (empty($s)) then $m else $s }), ' +
      'array:fold-left($a, (), function($s, $m) { if (empty($s) and $m = 1) then $m else $s })', nil),
      'folds over 100,000 members');
    CheckEqualsStr('99999 50000', F.Text('let $c := array:sort($a, (), function($m) { -$m }) return ($c(1), ' +
      'array:size(array:filter($a, function($m) { $m mod 2 = 0 })))', nil), 'sorted and filtered');
    CheckEqualsStr('100000', F.Text('array:size(array:for-each-pair($a, $a, function($x, $y) { $x + $y }))', nil),
      'for-each-pair');
    { a nesting of 100,000 levels }
    F.Evaluator.BindValue(F.SlotB, One(F.Item('fold-left(1 to 100000, [1], function($a, $i) { [$a, $i] })')));
    CheckEqualsStr('100001 1 100000', F.Text('let $f := array:flatten($b) return (count($f), $f[1], $f[last()])', nil),
      'flattened from 100,000 levels');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
    Check(True, 'released');
  finally
    F.Free;
  end;
end;

{ the array Expr bound to $a of Second, then its size read there: the
  size if the array is free, "error FOER0000" if it is bound to the
  first evaluator }
function SizeIn(F: TFixture; Second: TLandrixXmlXPathEvaluator; const Expr: string): string;
begin
  Second.BindValue(F.SlotA, One(F.Item(Expr)));
  Result := F.Text('array:size($a)', Second);
  Second.BindValue(F.SlotA, LandrixXmlXPathEmpty);
end;

{ the functions of the array namespace bind what they make to the
  evaluator only as long as it holds a node or a bound function item:
  flat arrays, vectors and parts of them }
procedure TestArrayOwners;
var
  F: TFixture;
  Second: TLandrixXmlXPathEvaluator;
begin
  F := TFixture.Create;
  Second := nil;
  try
    Second := TLandrixXmlXPathEvaluator.Create(F.Tree);
    Second.SetGlobalCount(F.Context.VariableCount);
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, '[/r/a, 2]'), 'a node: bound');
    CheckEqualsStr('1', SizeIn(F, Second, 'array:remove([/r/a, 2], 1)'), 'the node removed');
    CheckEqualsStr('1', SizeIn(F, Second, 'array:subarray([/r/a, 2], 2)'), 'a part without the node');
    CheckEqualsStr('2', SizeIn(F, Second, 'array:put([/r/a, 2], 1, 1)'), 'the node replaced');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:put([1, 2], 1, /r/a)'), 'a node put in');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:append([1], /r/a)'), 'a node appended');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:insert-before([1], 1, /r/a)'), 'a node inserted');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'let $n := /r/a return array:for-each([1], function($m) { $n })'),
      'a node from for-each');
    CheckEqualsStr('1', SizeIn(F, Second, 'array:filter([/r/a, 2], function($m) { $m instance of xs:integer })'),
      'the node filtered out');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:filter([/r/a, 2], function($m) { true() })'),
      'the node kept by filter');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:sort([/r/a, 2], (), function($m) { 1 })'),
      'the node kept by sort');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:reverse([/r/a, 2])'), 'the node kept by reverse');
    CheckEqualsStr('2', SizeIn(F, Second, 'array:join(([1], [2]))'), 'free arrays joined');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:join(([1], [/r/a]))'), 'a bound array joined');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:join((array{1 to 100}, [/r/a]))'),
      'a bound array joined to a vector');
    { a vector with a node first: parts, changes, the tail }
    F.Evaluator.BindValue(F.SlotA, One(F.Item('array{/r/a, 1 to 199}')));
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, '$a'), 'a bound vector');
    CheckEqualsStr('150', SizeIn(F, Second, 'array:subarray($a, 2, 150)'), 'a part without the node');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:subarray($a, 1, 150)'), 'a part with the node');
    CheckEqualsStr('199', SizeIn(F, Second, 'array:tail($a)'), 'the tail without the node');
    CheckEqualsStr('200', SizeIn(F, Second, 'array:put($a, 1, 0)'), 'the node of a vector replaced');
    CheckEqualsStr('199', SizeIn(F, Second, 'array:remove($a, 1)'), 'the node of a vector removed');
    CheckEqualsStr('198', SizeIn(F, Second, 'array:remove($a, (1, 100))'), 'the node and another removed');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:append(array:tail($a), /r/a)'),
      'a node appended to a part');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:insert-before(array:tail($a), 199, /r/a)'),
      'a node inserted near the end of a part');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:join((array:tail($a), [/r/a]))'),
      'a bound array joined to a part');
    { a vector with nodes far apart: the parts between them are free }
    F.Evaluator.BindValue(F.SlotA, One(F.Item('let $n := /r/a return array{(1 to 3000) ! (if (. mod 1000 = 0) then $n else .)}')));
    CheckEqualsStr('998', SizeIn(F, Second, 'array:subarray($a, 1001, 998)'), 'a part between two nodes');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:subarray($a, 1001, 1000)'), 'a part to a node');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:subarray($a, 1000, 999)'), 'a part from a node');
    CheckEqualsStr('2000', SizeIn(F, Second, 'array:subarray(array:put(array:put($a, 2000, 0), 3000, 0), 1001)'),
      'the nodes of a part replaced');
    CheckEqualsStr('error FOER0000', SizeIn(F, Second, 'array:subarray(array:put($a, 2000, 0), 1001)'),
      'one node of a part replaced');
    Second.BindValue(F.SlotA, One(F.Item('$a')));
    CheckEqualsStr('error FOER0000', F.Text('array:size($a)', Second), 'read in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('array:get($a, 1)', Second), 'get in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('array:join(([1], $a))', Second), 'join in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('array:flatten([$a])', Second), 'flatten in another evaluator');
    CheckEqualsStr('error FOER0000', F.Text('array:for-each-pair([1], $a, function($x, $y) { 1 })', Second),
      'for-each-pair in another evaluator');
    Second.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
  finally
    Second.Free;
    F.Free;
  end;
end;

{ arrays in XPath 1.0 compatibility mode: a number from the first item,
  atomized (a committed oracle case follows with the array syntax) }
procedure TestCompatibility;
var
  F: TFixture;
begin
  F := TFixture.Create;
  try
    F.Context.XPath10Compatible := True;
    F.Evaluator.BindValue(F.SlotA, One(LandrixXmlXPathMakeArray([One(F.Int(1)), One(F.Int(2))], nil)));
    F.Evaluator.BindValue(F.SlotB, One(LandrixXmlXPathMakeArray([One(F.Int(5))], nil)));
    F.Evaluator.BindValue(F.SlotM, One(LandrixXmlXPathMakeArray([LandrixXmlXPathEmpty], nil)));
    CheckEqualsStr('error XPTY0004', F.Text('$a + 3', nil), 'an array of two values as an operand');
    CheckEqualsStr('8', F.Text('$b + 3', nil), 'an array of one value as an operand');
    CheckEqualsStr('NaN', F.Text('$m + 3', nil), 'an array of no value as an operand');
    CheckEqualsStr('-5', F.Text('-$b', nil), 'an array of one value negated');
    CheckEqualsStr('error XPTY0004', F.Text('-$a', nil), 'an array of two values negated');
    CheckEqualsStr('error XPTY0004', F.Text('abs($a)', nil), 'abs of an array of two values');
    CheckEqualsStr('error XPTY0004', F.Text('number($a)', nil), 'number of an array of two values');
    CheckEqualsStr('6', F.Text('(3, $a) + 3', nil), 'the first item only');
    CheckEqualsStr('error XPTY0004', F.Text('($a, 3) + 3', nil), 'an array first');
  finally
    F.Free;
  end;
end;

{ the bytes Codes }
function Raw(const Codes: array of Integer): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, Length(Codes));
  for I := 0 to Integer(High(Codes)) do
    Result[I + 1] := AnsiChar(Codes[I]);
end;

{ S N times }
function Repeat8(const S: TLandrixXmlUtf8; N: Integer): TLandrixXmlUtf8;
var
  I, K: Integer;
begin
  Result := '';
  SetLength(Result, Length(S) * N);
  K := 0;
  for I := 1 to N do
  begin
    Move(PAnsiChar(S)^, PAnsiChar(Result)[K], Length(S));
    Inc(K, Length(S));
  end;
end;

{ parse-json without recursion: 100,000 levels of arrays and objects,
  read, atomized and released; an unclosed nesting is FOJS0001 }
procedure TestJsonNesting;
const
  N = 100000;
var
  F: TFixture;
  S: TLandrixXmlUtf8;
  I: Integer;
begin
  F := TFixture.Create;
  try
    S := '';
    SetLength(S, 2 * N + 1);
    for I := 1 to N do
    begin
      S[I] := '[';
      S[N + 1 + I] := ']';
    end;
    S[N + 1] := '7';
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(S));
    CheckEqualsStr('7', F.Text('data(parse-json($a))', nil), 'arrays of 100,000 levels');
    CheckEqualsStr('1', F.Text('array:size(parse-json($a))', nil), 'the outer array');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(Copy(S, 1, N + 1)));
    CheckEqualsStr('error FOJS0001', F.Text('parse-json($a)', nil), 'unclosed arrays');
    S := Repeat8(U('{"a":'), N) + U('1') + Repeat8(U('}'), N);
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(S));
    CheckEqualsStr('a', F.Text('parse-json($a)?a?a?a?a?a?a?a?a?a?a => map:keys()', nil), 'objects of 100,000 levels');
    CheckEqualsStr('error FOJS0001', F.Text('parse-json($a || '']'')', nil), 'a wrong close after them');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    Check(True, 'released');
  finally
    F.Free;
  end;
end;

{ large JSON texts: 200,000 members, 100,000 keys (with use-last and
  reject), long strings with escapes }
procedure TestJsonLarge;
const
  N = 100000;
var
  F: TFixture;
  S, E: TLandrixXmlUtf8;
  I, K: Integer;
begin
  F := TFixture.Create;
  try
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(U('[') + Repeat8(U('1,'), 2 * N - 1) + U('2]')));
    CheckEqualsStr('200000', F.Text('array:size(parse-json($a))', nil), '200,000 members');
    CheckEqualsStr('200001', F.Text('sum(parse-json($a)?*)', nil), 'their sum');
    { "k1":1,"k2":2,... in one buffer }
    S := '';
    SetLength(S, 20 * N);
    K := 0;
    for I := 1 to N do
    begin
      E := U('"k' + IntToStr(I) + '":' + IntToStr(I) + ',');
      Move(PAnsiChar(E)^, PAnsiChar(S)[K], Length(E));
      Inc(K, Length(E));
    end;
    SetLength(S, K);
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(U('{') + S + U('"k1":0}')));
    CheckEqualsStr('100000', F.Text('map:size(parse-json($a))', nil), '100,000 keys');
    CheckEqualsStr('1', F.Text('parse-json($a)?k1', nil), 'use-first');
    CheckEqualsStr('0', F.Text('parse-json($a, map{''duplicates'':''use-last''})?k1', nil), 'use-last');
    CheckEqualsStr('error FOJS0003', F.Text('parse-json($a, map{''duplicates'':''reject''})', nil), 'reject');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(U('"') + Repeat8(U('a\n\u00e9'), N) + U('"')));
    CheckEqualsStr(IntToStr(3 * N), F.Text('string-length(parse-json($a))', nil), 'a long string');
    CheckEqualsStr(IntToStr(4 * N), F.Text('string-length(parse-json($a, map{''escape'':true()}))', nil),
      'a long string, escaped');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
  finally
    F.Free;
  end;
end;

{ json-to-xml and xml-to-json without recursion: 100,000 levels of
  arrays and of maps turned into elements and back; the deep tree read
  by the evaluator's walks (string value, descendants, paths, document
  order, deep-equal; the serializer recurses and stops at its stack
  budget) }
procedure TestJsonXmlNesting;
const
  N = 100000;
var
  F: TFixture;
  S: TLandrixXmlUtf8;
  I: Integer;
begin
  F := TFixture.Create;
  try
    S := '';
    SetLength(S, 2 * N + 1);
    for I := 1 to N do
    begin
      S[I] := '[';
      S[N + 1 + I] := ']';
    end;
    S[N + 1] := '7';
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(S));
    F.Evaluator.BindValue(F.SlotB, F.Value('json-to-xml($a)'));
    CheckEqualsStr('100000 1', F.Text('count($b//*:array), count($b//*:number)', nil), 'arrays of 100,000 levels');
    CheckEqualsStr('7 7', F.Text('string($b), data($b//*:number)', nil), 'their string value');
    CheckEqualsStr('true', F.Text('xml-to-json($b) eq $a', nil), 'back to JSON');
    CheckEqualsStr(IntToStr(N), F.Text('count($b//*:number/ancestor::*)', nil), 'the ancestors');
    CheckEqualsStr('true', F.Text('$b/*:array << $b//*:number', nil), 'document order');
    CheckEqualsStr('true', F.Text('deep-equal($b, json-to-xml($a))', nil), 'deep-equal');
    { the serializer goes down the tree by recursion, within its stack
      budget: a limit error, not a crash; 1,000 levels are written }
    CheckEqualsStr('error FOER0000', F.Text('serialize($b)', nil), 'too deep to serialize');
    CheckEqualsStr('true', F.Text('let $d := json-to-xml(string-join((1 to 1000) ! ''['') || ''1'' || ' +
      'string-join((1 to 1000) ! '']'')) return starts-with(serialize($d), ''<array xmlns="'')', nil),
      '1,000 levels serialized');
    { fn:path builds its result by prepending each step (quadratic in
      the depth, BACKLOG): the path of a node 1,000 levels down }
    CheckEqualsStr('true', F.Text('ends-with(path(($b//*:array)[1000]), ''Q{http://www.w3.org/2005/' +
      'xpath-functions}array[1]'')', nil), 'a path');
    CheckEqualsStr('true', F.Text('let $n := codepoints-to-string(10), $d := json-to-xml(string-join((1 to 1000) ' +
      '! ''['') || string-join((1 to 1000) ! '']'')) return starts-with(xml-to-json($d, map{''indent'':true()}), ' +
      '$n || '' [ '' || $n || ''  [ '')', nil), '1,000 levels indented');
    S := Repeat8(U('{"a":'), N) + U('1') + Repeat8(U('}'), N);
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(S));
    F.Evaluator.BindValue(F.SlotB, F.Value('json-to-xml($a, map{''duplicates'':''reject''})'));
    CheckEqualsStr('100000 99999', F.Text('count($b//*:map), count($b//*:map[@key = ''a''])', nil),
      'maps of 100,000 levels');
    CheckEqualsStr('true', F.Text('xml-to-json($b) eq $a', nil), 'maps back to JSON');
    CheckEqualsStr('error FOJS0001', F.Text('json-to-xml(substring($a, 2))', nil), 'unbalanced');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
  finally
    F.Free;
  end;
end;

{ json-to-xml and xml-to-json on 100,000 keys and members (the keys of
  a map are kept in one hash table, not compared with each other) }
procedure TestJsonXmlLarge;
const
  N = 100000;
var
  F: TFixture;
  S, E: TLandrixXmlUtf8;
  I, K: Integer;
begin
  F := TFixture.Create;
  try
    S := '';
    SetLength(S, 20 * N);
    K := 0;
    for I := 1 to N do
    begin
      E := U('"k' + IntToStr(I) + '":' + IntToStr(I) + ',');
      Move(PAnsiChar(E)^, PAnsiChar(S)[K], Length(E));
      Inc(K, Length(E));
    end;
    SetLength(S, K);
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(U('{') + S + U('"k1":0}')));
    CheckEqualsStr(IntToStr(N + 1), F.Text('count(json-to-xml($a)/*/*)', nil), '100,000 keys and a duplicate');
    CheckEqualsStr(IntToStr(N) + ' 1', F.Text('let $d := json-to-xml($a, map{''duplicates'':''use-first''}) ' +
      'return (count($d/*/*), $d/*/*[@key = ''k1''])', nil), 'use-first');
    CheckEqualsStr('error FOJS0003', F.Text('json-to-xml($a, map{''duplicates'':''reject''})', nil), 'reject');
    CheckEqualsStr('error FOJS0006', F.Text('xml-to-json(json-to-xml($a))', nil), 'the duplicate in xml-to-json');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(U('{') + S + U('"k0":0}')));
    CheckEqualsStr('true', F.Text('xml-to-json(json-to-xml($a, map{''duplicates'':''reject''})) eq ' +
      'translate($a, '' '', '''')', nil), '100,000 keys back to JSON');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(U('[') + Repeat8(U('"a\n\u00e9",'), 2 * N) +
      U('1]')));
    CheckEqualsStr(IntToStr(2 * N + 1), F.Text('count(json-to-xml($a)/*/*)', nil), '200,001 members');
    CheckEqualsStr('true', F.Text('xml-to-json(json-to-xml($a)) eq ' +
      'replace($a, ''\\u00e9'', codepoints-to-string(233))', nil), 'members back to JSON');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
  finally
    F.Free;
  end;
end;

const
  BaseA = 'http://a.example/d/';
  BaseB = 'http://b.example/d/';

{ the static base URI (TLandrixXmlXPathStaticContext.BaseUri) is bound
  when an expression is compiled: static-base-uri(), resolve-uri#1 and
  the documents of json-to-xml, parse-xml and parse-xml-fragment have
  the one of the expression that calls them or refers to them, wherever
  the item is called }
procedure TestJsonXmlBaseUri;
var
  A, B: TFixture;
  Ctx: TLandrixXmlXPathStaticContext;
  X: TLandrixXmlXPathExpression;
begin
  A := nil;
  B := nil;
  Ctx := nil;
  X := nil;
  try
    A := TFixture.Create;
    B := TFixture.Create;
    { no static base URI: () and documents without a base URI }
    CheckEqualsStr('0 0 0 0', A.Text('string-join((count(static-base-uri()), count(base-uri(json-to-xml(''1''))), ' +
      'count(base-uri(parse-xml(''<x/>''))), count(base-uri(parse-xml-fragment(''x'')))) ! string(.), '' '')', nil),
      'no static base URI');
    CheckEqualsStr('error FONS0005', A.Text('resolve-uri(''x'')', nil), 'resolve-uri#1 without a base');
    CheckEqualsStr('error FONS0005', A.Text('resolve-uri#1(''x'')', nil), 'resolve-uri#1 item without a base');
    A.Context.BaseUri := U(BaseA);
    B.Context.BaseUri := U(BaseB);
    CheckEqualsStr(BaseA + ' ' + BaseA + 'x ' + BaseA + ' ' + BaseA + ' ' + BaseA,
      A.Text('string-join((static-base-uri(), resolve-uri(''x''), base-uri(json-to-xml(''1'')), ' +
      'base-uri(parse-xml(''<x/>'')), base-uri(parse-xml-fragment(''x''))), '' '')', nil), 'static calls');
    CheckEqualsStr('xs:anyURI', A.Text('if (static-base-uri() instance of xs:anyURI) then ''xs:anyURI'' else ''no''',
      nil), 'static-base-uri() is an xs:anyURI');
    CheckEqualsStr(BaseB, B.Text('base-uri(parse-xml(''<x/>''))', nil), 'the other static context');
    { compiled under A, the property changed afterwards: the expression
      keeps A; and evaluated in the evaluator of B }
    X := TLandrixXmlXPathExpression.Create(U('string-join((static-base-uri(), base-uri(parse-xml(''<x/>''))), '' '')'),
      A.Context);
    A.Context.BaseUri := U(BaseB);
    CheckEqualsStr(BaseA + ' ' + BaseA, LandrixXmlUtf8ToString(A.Evaluator.EvaluateString(X, 0)),
      'the property changed after compiling');
    CheckEqualsStr(BaseA + ' ' + BaseA, LandrixXmlUtf8ToString(B.Evaluator.EvaluateString(X, 0)),
      'evaluated in another evaluator');
    FreeAndNil(X);
    A.Context.BaseUri := U(BaseA);
    { the static context freed after compiling }
    Ctx := TLandrixXmlXPathStaticContext.Create;
    Ctx.Profile := xppSaxon;
    Ctx.BaseUri := U(BaseB);
    X := TLandrixXmlXPathExpression.Create(U('base-uri(json-to-xml(''1''))'), Ctx);
    FreeAndNil(Ctx);
    CheckEqualsStr(BaseB, LandrixXmlUtf8ToString(A.Evaluator.EvaluateString(X, 0)),
      'the static context freed after compiling');
    FreeAndNil(X);
    { a relative static base URI is not checked: resolve-uri#1 raises
      FORG0002 }
    B.Context.BaseUri := U('rel/');
    CheckEqualsStr('rel/ error FORG0002', B.Text('static-base-uri()', nil) + ' ' + B.Text('resolve-uri(''x'')', nil),
      'a relative static base URI');
    B.Context.BaseUri := U(BaseB);
    { references, a partial application, a closure, a nested closure and
      items in a map and an array made in A, called in B }
    B.Evaluator.BindValue(B.SlotA, A.Value('(parse-xml#1, json-to-xml(?, map{}), parse-xml-fragment#1, ' +
      'static-base-uri#0, resolve-uri#1)'));
    CheckEqualsStr(BaseA + ' ' + BaseA + ' ' + BaseA + ' ' + BaseA + ' ' + BaseA + 'y',
      B.Text('string-join((base-uri($a[1](''<x/>'')), base-uri($a[2](''1'')), base-uri($a[3](''x'')), $a[4](), ' +
      '$a[5](''y'')), '' '')', nil), 'references and a partial application of A called in B');
    B.Evaluator.BindValue(B.SlotA, A.Value('function($s) { parse-xml($s) }'));
    B.Evaluator.BindValue(B.SlotB, A.Value('function() { function($s) { base-uri(json-to-xml($s)) } }'));
    CheckEqualsStr(BaseA + ' ' + BaseA, B.Text('base-uri($a(''<x/>'')) || '' '' || $b()(''1'')', nil),
      'a closure and a nested closure of A called in B');
    B.Evaluator.BindValue(B.SlotA, A.Value('map{''p'': parse-xml#1}'));
    B.Evaluator.BindValue(B.SlotB, A.Value('[json-to-xml#1]'));
    CheckEqualsStr(BaseA + ' ' + BaseA, B.Text('base-uri($a?p(''<x/>'')) || '' '' || base-uri($b(1)(''1''))', nil),
      'items in a map and an array');
    { one compiled expression evaluated in A and in B (with a context
      node: the expression cache): its inline functions have A }
    X := TLandrixXmlXPathExpression.Create(U('function($n) { $n ! base-uri(parse-xml(''<x/>'')) }'), A.Context);
    B.Evaluator.BindValue(B.SlotA, A.Evaluator.EvaluateSequence(X, 0));
    B.Evaluator.BindValue(B.SlotB, B.Evaluator.EvaluateSequence(X, 0));
    CheckEqualsStr(BaseA + ' ' + BaseA + ' ' + BaseA + ' ' + BaseA,
      B.Text('string-join(($a(.), $b(.), $a(/r), $b(/r)) ! string(.), '' '')', nil),
      'one expression of A evaluated in A and in B');
    FreeAndNil(X);
    B.Evaluator.BindValue(B.SlotA, LandrixXmlXPathEmpty);
    B.Evaluator.BindValue(B.SlotB, LandrixXmlXPathEmpty);
    { items of expressions under A and under B called alternately in one
      evaluator, from an expression without a base: A B A B (the kept
      trampoline of a function holds one base URI) }
    A.Evaluator.BindValue(A.SlotA, A.Value('(parse-xml#1, static-base-uri#0, resolve-uri#1)'));
    A.Context.BaseUri := U(BaseB);
    A.Evaluator.BindValue(A.SlotB, A.Value('(parse-xml#1, static-base-uri#0, resolve-uri#1)'));
    A.Context.BaseUri := '';
    CheckEqualsStr(BaseA + ' ' + BaseB + ' ' + BaseA + ' ' + BaseB,
      A.Text('string-join(($a[1], $b[1], $a[1], $b[1]) ! base-uri(.(''<x/>'')), '' '')', nil),
      'two base URIs called alternately (parse-xml)');
    CheckEqualsStr(BaseA + ' ' + BaseB + ' ' + BaseA + ' ' + BaseB,
      A.Text('string-join(for $f in ($a[2], $b[2], $a[2], $b[2]) return $f(), '' '')', nil),
      'two base URIs called alternately (static-base-uri)');
    CheckEqualsStr(BaseA + 'z ' + BaseB + 'z ' + BaseA + 'z',
      A.Text('string-join(for $f in ($a[3], $b[3], $a[3]) return $f(''z''), '' '')', nil),
      'two base URIs called alternately (resolve-uri)');
    CheckEqualsStr('0', A.Text('count(base-uri(parse-xml#1(''<x/>'')))', nil), 'a reference without a base');
    { nested: the fallback of the json-to-xml item of A calls the one of
      B }
    A.Context.BaseUri := U(BaseA);
    A.Evaluator.BindValue(A.SlotA, A.Value('json-to-xml#2'));
    A.Context.BaseUri := U(BaseB);
    A.Evaluator.BindValue(A.SlotB, A.Value('json-to-xml#2'));
    CheckEqualsStr(BaseA + ' ' + BaseB, A.Text('let $d := $a(''"\uD800"'', map{''fallback'': function($s) { ' +
      'string(base-uri($b(''1'', map{}))) }}) return base-uri($d) || '' '' || string($d)', nil),
      'two base URIs nested');
    A.Context.BaseUri := U(BaseA);
    { function-lookup: the base URI of the lookup }
    CheckEqualsStr(BaseA, A.Text('base-uri(function-lookup(QName(''http://www.w3.org/2005/xpath-functions'', ' +
      '''parse-xml''), 1)(''<x/>''))', nil), 'function-lookup called directly');
    CheckEqualsStr(BaseA, A.Text('let $f := function-lookup#2 return base-uri($f(QName(' +
      '''http://www.w3.org/2005/xpath-functions'', ''parse-xml''), 1)(''<x/>''))', nil),
      'function-lookup#2 called as an item');
    B.Evaluator.BindValue(B.SlotA, A.Value('function-lookup(QName(''http://www.w3.org/2005/xpath-functions'', ' +
      '''json-to-xml''), 1)'));
    CheckEqualsStr(BaseA, B.Text('base-uri($a(''1''))', nil), 'an item function-lookup found in A called in B');
    B.Evaluator.BindValue(B.SlotA, LandrixXmlXPathEmpty);
    A.Evaluator.BindValue(A.SlotA, LandrixXmlXPathEmpty);
    A.Evaluator.BindValue(A.SlotB, LandrixXmlXPathEmpty);
  finally
    X.Free;
    Ctx.Free;
    B.Free;
    A.Free;
  end;
end;

{ the error codes of json-to-xml and xml-to-json, and inputs the oracle
  cases do not hold (an attribute node) }
procedure TestJsonXmlErrors;
var
  F: TFixture;
begin
  F := TFixture.Create;
  try
    CheckEqualsStr('error FOJS0001', F.Text('json-to-xml(''[1,]'')', nil), 'FOJS0001');
    CheckEqualsStr('error FOJS0003', F.Text('json-to-xml(''{"a":1,"a":2}'', map{''duplicates'':''reject''})',
      nil), 'FOJS0003');
    CheckEqualsStr('error FOJS0004', F.Text('json-to-xml(''1'', map{''validate'':true()})', nil), 'FOJS0004');
    CheckEqualsStr('error FOJS0005', F.Text('json-to-xml(''1'', map{''duplicates'':''use-last''})', nil),
      'FOJS0005');
    CheckEqualsStr('error FOJS0006', F.Text('xml-to-json(parse-xml(''<a/>''))', nil), 'FOJS0006');
    CheckEqualsStr('error FOJS0007', F.Text('xml-to-json(parse-xml(''<string xmlns="http://www.w3.org/2005/' +
      'xpath-functions" escaped="true">\x</string>''))', nil), 'FOJS0007');
    CheckEqualsStr('error FOJS0006', F.Text('xml-to-json(parse-xml(''<a x="1"/>'')//@x)', nil),
      'an attribute node');
    CheckEqualsStr('error FOJS0006', F.Text('xml-to-json(/r/a/text())', nil), 'a text node of the document');
    CheckEqualsStr('[1]', F.Text('xml-to-json(json-to-xml(''[1]'')/*)', nil), 'an element');
    CheckEqualsStr('{"k":"\u0001\\"}', F.Text('xml-to-json(json-to-xml(''{"k":"\u0001\\"}'', ' +
      'map{''escape'':true()}))', nil), 'the escapes kept');
    CheckEqualsStr('error FOJS0006', F.Text('xml-to-json(json-to-xml(''{"\n":1,"\u000A":2}'', ' +
      'map{''escape'':true()}))', nil), 'two keys escaped alike');
    CheckEqualsStr('true true false true true', F.Text('(1 to 3) ! exists(function-lookup(' +
      'QName(''http://www.w3.org/2005/xpath-functions'', ''json-to-xml''), .)), (1, 2) ! ' +
      'exists(function-lookup(QName(''http://www.w3.org/2005/xpath-functions'', ''xml-to-json''), .))', nil),
      'the arities');
  finally
    F.Free;
  end;
end;

{ "character N " of the FOJS0001 message of Expr, '' for none }
function JsonErrorAt(F: TFixture; const Expr: string): string;
var
  K: Integer;
begin
  Result := '';
  try
    F.Value(Expr);
  except
    on E: ELandrixXmlXPathError do
      if E.XPathCode = 'FOJS0001' then
      begin
        K := Pos('character ', E.Message);
        if K > 0 then
        begin
          Result := Copy(E.Message, K, MaxInt);
          K := Pos(' of ', Result);
          if K > 0 then
            Result := Copy(Result, 1, K);
        end;
      end;
  end;
end;

{ the json output method of fn:serialize on 100,000 levels of arrays and
  maps (no recursion), with and without indent: one member per level
  keeps every level on one line }
procedure TestSerializeJsonNesting;
const
  N = 100000;
var
  F: TFixture;
  S: TLandrixXmlUtf8;
begin
  F := TFixture.Create;
  try
    S := Repeat8(U('['), N) + U('7') + Repeat8(U(']'), N);
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(S));
    F.Evaluator.BindValue(F.SlotB, F.Value('parse-json($a)'));
    CheckEqualsStr('true', F.Text('serialize($b, map{''method'':''json''}) eq $a', nil),
      'arrays of 100,000 levels');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(Repeat8(U('[ '), N) + U('7') +
      Repeat8(U(' ]'), N)));
    CheckEqualsStr('true', F.Text('serialize($b, map{''method'':''json'', ''indent'':true()}) eq $a', nil),
      'arrays of 100,000 levels indented');
    S := Repeat8(U('{"a":'), N) + U('1') + Repeat8(U('}'), N);
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(S));
    F.Evaluator.BindValue(F.SlotB, F.Value('parse-json($a)'));
    CheckEqualsStr('true', F.Text('serialize($b, map{''method'':''json''}) eq $a', nil),
      'maps of 100,000 levels');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(Repeat8(U('{ "a":'), N) + U('1') +
      Repeat8(U(' }'), N)));
    CheckEqualsStr('true', F.Text('serialize($b, map{''method'':''json'', ''indent'':true()}) eq $a', nil),
      'maps of 100,000 levels indented');
    { two members per level: every level on its own lines (the double 0
      of parse-json is written 0.0E0) }
    CheckEqualsStr('true', F.Text('let $d := parse-json(string-join((1 to 1000) ! ''[0,'') || ''1'' || ' +
      'string-join((1 to 1000) ! '']'')), $s := serialize($d, map{''method'':''json'', ''indent'':true()}) ' +
      'return parse-json($s) => deep-equal($d) and contains($s, codepoints-to-string(10) || ' +
      'string-join((1 to 999) ! ''  '') || ''[ 0.0E0, 1 ]'')', nil),
      '1,000 levels of two members indented (the innermost on one line)');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
  finally
    F.Free;
  end;
end;

{ the json output method on 100,000 entries and members }
procedure TestSerializeJsonLarge;
var
  F: TFixture;
begin
  F := TFixture.Create;
  try
    F.Evaluator.BindValue(F.SlotA, F.Value('map:merge((1 to 100000) ! map{string(.): .})'));
    F.Evaluator.BindValue(F.SlotB, F.Value('serialize($a, map{''method'':''json''})'));
    CheckEqualsStr('true', F.Text('deep-equal(parse-json($b), $a)', nil), 'a map of 100,000 entries');
    CheckEqualsStr('true', F.Text('let $s := serialize($a, map{''method'':''json'', ''indent'':true()}) ' +
      'return deep-equal(parse-json($s), $a) and count(tokenize($s, codepoints-to-string(10))) = 100002',
      nil), 'a map of 100,000 entries indented, one line each');
    CheckEqualsStr('error SERE0022', F.Text('serialize(map:put($a, 100001, 1) => map:put(''100001'', 2), ' +
      'map{''method'':''json''})', nil), 'two keys of the same string among 100,000');
    { a character map of 50,000 entries in descending order (sorted once) }
    CheckEqualsStr('"x500001y"', F.Text('let $m := map:merge(reverse(1 to 50000) ! map{codepoints-to-string(' +
      '66000 + .): string(.)}) return serialize(''x'' || codepoints-to-string((116000, 66001)) || ''y'', ' +
      'map{''method'':''json'', ''use-character-maps'':$m})', nil), 'a large character map: both ends');
    CheckEqualsStr('true', F.Text('let $r := array{1 to 100000} return deep-equal(parse-json(' +
      'serialize($r, map{''method'':''json''})), array{(1 to 100000) ! xs:double(.)})', nil),
      'an array of 100,000 members');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
  finally
    F.Free;
  end;
end;

{ the adaptive output method on 100,000 levels of arrays and maps (no
  recursion), on long sequences and its error codes }
procedure TestSerializeAdaptive;
const
  N = 100000;
  Ser = 'xmlns:output="http://www.w3.org/2010/xslt-xquery-serialization"';
  Ad = 'map{''method'':''adaptive''}';
var
  F: TFixture;

  procedure Code(const Want, Expr, Msg: string);
  begin
    CheckEqualsStr(Want, F.Text(Expr, nil), Msg);
  end;

begin
  F := TFixture.Create;
  try
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(Repeat8(U('['), N) + U('7') + Repeat8(U(']'), N)));
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathStringItem(Repeat8(U('['), N) + U('7.0e0') +
      Repeat8(U(']'), N)));
    CheckEqualsStr('true', F.Text('serialize(parse-json($a), ' + Ad + ') eq $b', nil), 'arrays of 100,000 levels');
    CheckEqualsStr('true', F.Text('serialize(parse-json($a), map{''method'':''adaptive'', ''indent'':true()}) ' +
      'eq $b', nil), 'arrays of 100,000 levels: indent has no effect');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(Repeat8(U('{"a":'), N) + U('[1,"x"]') +
      Repeat8(U('}'), N)));
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathStringItem(Repeat8(U('map{"a":'), N) + U('[1.0e0,"x"]') +
      Repeat8(U('}'), N)));
    CheckEqualsStr('true', F.Text('serialize(parse-json($a), ' + Ad + ') eq $b', nil), 'maps of 100,000 levels');
    CheckEqualsStr('true', F.Text('serialize(array{1 to 100000}, ' + Ad + ') eq ''['' || ' +
      'string-join(1 to 100000, '','') || '']''', nil), 'an array of 100,000 members');
    CheckEqualsStr('true', F.Text('serialize((1 to 100000) ! string(.), map{''method'':''adaptive'', ' +
      '''item-separator'':''-''}) eq string-join((1 to 100000) ! (''"'' || . || ''"''), ''-'')', nil),
      '100,000 strings');
    CheckEqualsStr('true', F.Text('let $d := fold-left(1 to 1000, parse-xml(''<e/>'')/*, ' +
      'function($a, $i) { [$a] }) return serialize($d, ' + Ad + ') eq string-join((1 to 1000) ! ''['') || ' +
      '''<e/>'' || string-join((1 to 1000) ! '']'')', nil), 'a node in 1,000 levels of arrays');
    Code('[[[<e>1</e>]]]', 'serialize([[[parse-xml(''<e>1</e>'')/*]]], ' + Ad + ')', 'a node in arrays');
    { a character map of 50,000 entries on a node of 50,000 mapped characters
      and 10,000 nodes with 10,000 names of suppress-indentation or of
      cdata-section-elements (each prepared once: linear) }
    CheckEqualsStr('50007', F.Text('let $m := map:merge((1 to 50000) ! map{codepoints-to-string(66000 + .): ''x''}) ' +
      'return string-length(serialize(parse-xml(''<e>'' || codepoints-to-string((1 to 50000) ! (66000 + .)) || ' +
      '''</e>''), map{''method'':''adaptive'', ''use-character-maps'':$m}))', nil), 'a large character map on a node');
    CheckEqualsStr('true', F.Text('let $n := (1 to 10000) ! QName('''', ''n'' || .), $d := parse-xml(''<r>'' || ' +
      'string-join((1 to 10000) ! ''<a><b/></a>'') || ''</r>'')/r/a return string-length(serialize($d, ' +
      'map{''method'':''adaptive'', ''indent'':true(), ''suppress-indentation'':($n, xs:QName(''a''))})) ' +
      'eq 10000 * 12 + 9999', nil), '10,000 nodes and 10,000 suppressed names');
    CheckEqualsStr('true', F.Text('let $n := (1 to 10000) ! QName('''', ''n'' || .), $d := parse-xml(''<r>'' || ' +
      'string-join((1 to 10000) ! ''<a>x</a>'') || ''</r>'')/r/a return string-length(serialize($d, ' +
      'map{''method'':''adaptive'', ''cdata-section-elements'':($n, xs:QName(''a''))})) eq 10000 * 20 + 9999', nil),
      '10,000 nodes and 10,000 names of cdata-section-elements');
    Code('b=''"''', 'serialize(parse-xml(''<a b="x"/>'')/a/@b, map{''method'':''adaptive'', ' +
      '''use-character-maps'':map{''x'':''"''}})', 'an attribute mapped to a quotation mark: apostrophes');
    { the error codes }
    Code('error SESU0011', 'serialize(1, map{''method'':''adaptive'', ''normalization-form'':''bogus''})',
      'an unknown normalization form');
    Code('1', 'serialize(1, map{''method'':''adaptive'', ''encoding'':''x-unknown''})',
      'an unknown encoding without a node');
    Code('error SESU0007', 'serialize((1, parse-xml(''<e/>'')), map{''method'':''adaptive'', ' +
      '''encoding'':''x-unknown''})', 'an unknown encoding with a node');
    Code('error SESU0013', 'serialize(parse-xml(''<e/>''), map{''method'':''adaptive'', ''version'':''1.2''})',
      'XML 1.2 with a node');
    Code('1', 'serialize(1, map{''method'':''adaptive'', ''version'':''1.2''})', 'XML 1.2 without a node');
    Code('error XPTY0004', 'serialize(1, map{''method'':''adaptive'', ''item-separator'':1})',
      'the item separator is a string');
    Code('1|2', 'serialize((1, 2), parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:method value="adaptive"/><output:item-separator value="|"/>' +
      '</output:serialization-parameters>'')/*)', 'the element form');
    Code('error SEPM0017', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:method value="adaptive"/><output:item-separator/></output:serialization-parameters>'')/*)',
      'the element form: a parameter without value');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
  finally
    F.Free;
  end;
end;

{ suppress-indentation: both forms of fn:serialize, its errors and 200
  levels of elements in a suppressed one }
procedure TestSerializeSuppress;
const
  Ser = 'xmlns:output="http://www.w3.org/2010/xslt-xquery-serialization"';
var
  F: TFixture;

  procedure Code(const Want, Expr, Msg: string);
  begin
    CheckEqualsStr(Want, F.Text(Expr, nil), Msg);
  end;

begin
  F := TFixture.Create;
  try
    Code('<r>'#10'   <a><b/></a>'#10'   <c>'#10'      <b/>'#10'   </c>'#10'</r>'#10,
      'serialize(parse-xml(''<r><a><b/></a><c><b/></c></r>''), map{''indent'':true(), ' +
      '''suppress-indentation'':xs:QName(''a'')})', 'the map form');
    Code('<r>'#10'   <a><b/></a>'#10'   <c><b/></c>'#10'</r>'#10,
      'serialize(parse-xml(''<r><a><b/></a><c><b/></c></r>''), parse-xml(''<output:serialization-parameters ' +
      Ser + '><output:indent value="yes"/><output:suppress-indentation value="a Q{}c"/>' +
      '</output:serialization-parameters>'')/*)', 'the element form');
    Code('error SEPM0019', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:suppress-indentation value="a"/><output:suppress-indentation value="b"/>' +
      '</output:serialization-parameters>'')/*)', 'the element form: twice');
    Code('error SEPM0017', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:suppress-indentation value="x:a"/></output:serialization-parameters>'')/*)',
      'the element form: an undeclared prefix');
    Code('error XPTY0004', 'serialize(1, map{''suppress-indentation'':''a''})', 'the map form: a string');
    CheckEqualsStr('true', F.Text('let $s := serialize(parse-xml(''<r><a>'' || string-join((1 to 200) ! ''<b>'') ' +
      '|| string-join((1 to 200) ! ''</b>'') || ''</a><c><d/></c></r>''), map{''indent'':true(), ' +
      '''suppress-indentation'':xs:QName(''a'')}) return count(tokenize($s, codepoints-to-string(10))) = 7', nil),
      '200 levels in a suppressed element');
  finally
    F.Free;
  end;
end;

{ the error codes of fn:serialize with a map and of the json method }
procedure TestSerializeErrors;
const
  Ser = 'xmlns:output="http://www.w3.org/2010/xslt-xquery-serialization"';
var
  F: TFixture;
  Raised: Boolean;

  procedure Code(const Want, Expr, Msg: string);
  begin
    CheckEqualsStr(Want, F.Text(Expr, nil), Msg);
  end;

begin
  F := TFixture.Create;
  try
    Code('error SERE0020', 'serialize(xs:double(''NaN''), map{''method'':''json''})', 'NaN');
    Code('error SERE0021', 'serialize([abs#1], map{''method'':''json''})', 'a function item');
    Code('error SERE0022', 'serialize(map{1:1, ''1'':2}, map{''method'':''json''})', 'duplicate names');
    Code('{"1":1,"1":2}', 'serialize(map{1:1, ''1'':2}, map{''method'':''json'', ' +
      '''allow-duplicate-names'':true()})', 'duplicate names allowed');
    Code('error SERE0023', 'serialize((1, 2), map{''method'':''json''})', 'two items');
    Code('error SERE0023', 'serialize(map{''a'':(1, 2)}, map{''method'':''json''})', 'two items in a map');
    Code('error SERE0008', 'serialize(''a'', map{''method'':''json'', ''encoding'':''US-ASCII'', ' +
      '''use-character-maps'':map{''a'':codepoints-to-string(233)}})', 'a mapped character the encoding lacks');
    Code('"\u00E9"', 'serialize(codepoints-to-string(233), map{''method'':''json'', ''encoding'':''US-ASCII''})',
      'an unmapped one is escaped');
    Code('error SENR0001', 'serialize(parse-xml(''<e x="1"/>'')/*/@x, map{''method'':''json''})', 'no attribute node');
    Code('error SENR0001', 'serialize([parse-xml(''<e x="1"/>'')/*/@x], map{''method'':''json''})', 'an attribute in an array');
    Code('error SESU0011', 'serialize(1, map{''method'':''json'', ''normalization-form'':''bogus''})',
      'an unknown normalization form');
    { a string that is no UTF-8: BindString refuses it; one bound as an
      item is written with U+FFFD, escaped where the encoding lacks it }
    Raised := False;
    try
      F.Evaluator.BindString(F.SlotA, Raw([34, $ED, $A0, $80, 34]));
    except
      on E: ELandrixXmlError do
        Raised := (E.Code = xecInvalidUnicode) and (E.Offset = 1);
    end;
    Check(Raised, 'BindString: a surrogate in UTF-8');
    F.Evaluator.BindString(F.SlotA, U('ok'));
    CheckEqualsStr('ok', F.Text('$a', nil), 'BindString: valid UTF-8');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathStringItem(Raw([97, $FF, 98])));
    Code('"a\uFFFDb"', 'serialize($a, map{''method'':''json'', ''encoding'':''US-ASCII''})',
      'a byte that is no UTF-8, US-ASCII');
    Check(F.Value('serialize($a, map{''method'':''json''})').Items[0].Text = Raw([34, 97, $EF, $BF, $BD, 98, 34]),
      'a byte that is no UTF-8, UTF-8');
    Code('"a\uFFFDb"', 'serialize($a, map{''method'':''json'', ''encoding'':''US-ASCII'', ' +
      '''normalization-form'':''NFC''})', 'a byte that is no UTF-8, normalized');
    Check(F.Value('serialize(''x'', map{''method'':''json'', ''use-character-maps'':map{''x'':$a}})').Items[0].Text =
      Raw([34, 97, $EF, $BF, $BD, 98, 34]), 'a byte that is no UTF-8 in a string of the character map');
    Code('error SERE0008', 'serialize(''x'', map{''method'':''json'', ''encoding'':''US-ASCII'', ' +
      '''use-character-maps'':map{''x'':$a}})', 'a byte that is no UTF-8 in a string of the character map, US-ASCII');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    Code('error SEPM0016', 'serialize(1, map{''method'':''jsonx''})', 'an unknown method');
    Code('error SEPM0016', 'serialize(1, map{''json-node-output-method'':''json''})',
      'json as the node method');
    Code('error SEPM0016', 'serialize(1, map{''normalization-form'':''a b''})', 'no NMTOKEN');
    Code('error SEPM0016', 'serialize(1, map{''use-character-maps'':map{''ab'':''x''}})', 'a key of two characters');
    Code('error SEPM0016', 'serialize(1, map{''method'':QName('''', ''json'')})', 'a method QName in no namespace');
    Code('error XPTY0004', 'serialize(1, map{''indent'':''yes''})', 'indent is a boolean');
    Code('error XPTY0004', 'serialize(1, map{''method'':1})', 'the method is a string');
    Code('error XPTY0004', 'serialize(1, map{''use-character-maps'':map{1:''x''}})', 'a key is a string');
    Code('error XPTY0004', 'serialize(1, 1)', 'neither element nor map');
    Code('1', 'serialize(1, map{''indent'':(), ''bogus'':1, QName(''urn:x'', ''y''):1})',
      'unknown keys and the empty sequence');
    Code('error SEPM0016', 'serialize(1, map{''json-node-output-method'':''adaptive''})',
      'adaptive as the node method');
    Code('error SEPM0016', 'serialize(1, map{''encoding'':'' utf-8 ''})', 'an encoding with spaces');
    Code('error SESU0007', 'serialize(1, map{''encoding'':''x-unknown''})', 'an unknown encoding');
    Code('error SESU0007', 'serialize(1, map{''method'':''json'', ''encoding'':''x-unknown''})',
      'an unknown encoding of the json method');
    Code('unsupported', 'serialize(1, map{''encoding'':''UTF-16''})', 'UTF-16 with the xml method');
    Code('error SEPM0016', 'serialize(1, map{''media-type'':''text/plain;charset=utf-8''})',
      'a media type with a charset');
    Code('error SEPM0016', 'serialize(1, map{''doctype-public'':codepoints-to-string(9)})', 'a tab in a public id');
    Code('error SESU0013', 'serialize(1, map{''method'':''html'', ''html-version'':4})', 'HTML 4');
    Code('1', 'serialize(1, map{''method'':''json'', ''html-version'':4})', 'html-version is not for json');
    Code('1', 'serialize(1, map{''method'':''xhtml''})', 'XHTML5 (the default html-version)');
    Code('<!DOCTYPE html><html></html>', 'serialize(parse-xml(''<html/>''), map{''method'':''xhtml''})',
      'XHTML5: the document type');
    Code('<html></html>', 'serialize(parse-xml(''<html/>''), map{''method'':''xhtml'', ''html-version'':4})',
      'XHTML 1 with html-version 4');
    Code('error SESU0013', 'serialize(1, map{''version'':''1.2''})', 'XML 1.2');
    Code('error SESU0013', 'serialize(1, map{''version'':''1.1''})', 'XML 1.1');
    Code('error SEPM0016', 'serialize(1, map{''version'':'' 1.0 ''})', 'a version with spaces');
    Code('error SEPM0016', 'serialize(1, map{''version'':''2.0''})', 'a version that is no VersionNum');
    Code('error SESU0013', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:version value="1.1"/></output:serialization-parameters>'')/*)', 'the element form: XML 1.1');
    Code('error SEPM0016', 'serialize(1, map{''media-type'':''text/plain;(c)charset=utf-8''})',
      'a charset after a comment');
    Code('1', 'serialize(1, map{''media-type'':''text/plain; (a;charset=x (b\) c)) a=b''})',
      'charset in a nested comment');
    Code('error SEPM0016', 'serialize(1, map{''media-type'':''text/html (open''})', 'an unclosed comment');
    Code('error SEPM0016', 'serialize(1, map{''media-type'':''text/plain; a="x''})', 'an unclosed quoted string');
    Code('error SEPM0016', 'serialize(1, map{''media-type'':''text/plain; a="x\''})', 'a backslash at the end');
    Code('error SEPM0016', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:media-type value="text/html (open"/></output:serialization-parameters>'')/*)',
      'the element form: an unclosed comment');
    Code('error SEPM0016', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:media-type value="text/html; charset=UTF-8"/></output:serialization-parameters>'')/*)',
      'the element form: a charset parameter');
    Code('<r><a>x</a><z xmlns="urn:x a b"><![CDATA[y]]></z></r>',
      'serialize(parse-xml(''<r><a>x</a><z xmlns="urn:x a b">y</z></r>''), ' +
      'map{''cdata-section-elements'':QName(''urn:x a b'', ''z'')})', 'cdata: spaces in the namespace URI');
    Code('<r><a>x</a><z xmlns="urn:x a b"><![CDATA[y]]></z></r>',
      'serialize(parse-xml(''<r><a>x</a><z xmlns="urn:x a b">y</z></r>''), parse-xml(''' +
      '<output:serialization-parameters ' + Ser + ' xmlns:p="urn:x a b"><output:cdata-section-elements ' +
      'value="p:z"/></output:serialization-parameters>'')/*)', 'the element form: the same');
    Code('error SEPM0017', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:method value="Q{a{b}text"/></output:serialization-parameters>'')/*)',
      'the element form: a brace in the namespace');
    Code('error SEPM0017', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:indent value="yes" output:x="1"/></output:serialization-parameters>'')/*)',
      'the element form: an attribute in the serialization namespace');
    Code('error SEPM0017', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:use-character-maps><output:character-map character="a" map-string="b" output:x="1"/>' +
      '</output:use-character-maps></output:serialization-parameters>'')/*)',
      'the element form: such an attribute on a character map');
    Code('error SEPM0017', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:html-version value="1.'' || string-join((1 to 1000001) ! ''1'') || ''"/>' +
      '</output:serialization-parameters>'')/*)', 'the element form: html-version too long');
    Code('error SEPM0016', 'serialize(1, map{''method'':''json'' || codepoints-to-string(65354)})',
      'a method name with a fullwidth letter');
    Code('1', 'serialize(1, map{''media-type'':''text/plain; a="x;charset=y"''})', 'charset in a quoted value');
    Code('<!DOCTYPE HTML><html></html>', 'serialize(parse-xml(''<html/>''), parse-xml(''' +
      '<output:serialization-parameters ' + Ser + '><output:method value="html"/><output:indent value="no"/>' +
      '<output:version value="+5.0"/></output:serialization-parameters>'')/*)', 'the element form: version +5.0');
    Code('1', 'serialize(1, map{''suppress-indentation'':QName('''', ''a'')})', 'suppress-indentation');
    Code('1', 'serialize(1, map{''method'':''adaptive''})', 'the adaptive method');
    Code('unsupported', 'serialize(1, map{''method'':QName(''urn:x'', ''m'')})', 'a vendor method');
    Code('error SEPM0017', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:indent value="yes"><x/></output:indent></output:serialization-parameters>'')/*)',
      'the element form: content in a parameter');
    Code('[1]', 'serialize([1], parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:method value="Q{ }json"/></output:serialization-parameters>'')/*)',
      'the element form: white space as no namespace');
    Code('error SEPM0017', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:encoding value="a&#233;"/></output:serialization-parameters>'')/*)',
      'the element form: an encoding that is not ASCII');
    Code('error SEPM0017', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:allow-duplicate-names value="maybe"/></output:serialization-parameters>'')/*)',
      'the element form: a boolean');
    Code('error SEPM0017', 'serialize(1, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:json-node-output-method value="json"/></output:serialization-parameters>'')/*)',
      'the element form: json as the node method');
    Code('{"a":1}', 'serialize(map{''a'':1}, parse-xml(''<output:serialization-parameters ' + Ser + '>' +
      '<output:method value="json"/></output:serialization-parameters>'')/*)', 'the element form: json');
  finally
    F.Free;
  end;
end;

{ the catalog of text resources: the URI as written, the last call
  wins, the encoding of the resource, no file access }
procedure TestTextResources;
var
  F: TFixture;
  Doc: TLandrixXmlXPathTree;
  T: TLandrixXmlUtf8;
  Code: string;
begin
  F := TFixture.Create;
  Doc := TLandrixXmlXPathTree.Create;
  try
    Doc.LoadFromUtf8(U('<d/>'));
    CheckEqualsStr('error FOUT1170', F.Text('unparsed-text(''r.txt'')', nil), 'empty catalog');
    CheckEqualsStr('false', F.Text('unparsed-text-available(''r.txt'')', nil), 'not available');
    F.Evaluator.AddTextResource(U('r.txt'), U('one'));
    CheckEqualsStr('one', F.Text('unparsed-text(''r.txt'')', nil), 'the resource');
    CheckEqualsStr('error FOUT1170', F.Text('unparsed-text(''./r.txt'')', nil), 'the URI as written');
    F.Evaluator.AddTextResource(U('r.txt'), U('two'));
    CheckEqualsStr('two', F.Text('unparsed-text(''r.txt'')', nil), 'the last call wins');
    F.Evaluator.AddTextResource(U('l.txt'), Raw([97, $E9, 98]), U('iso-8859-1'));
    CheckEqualsStr('3', F.Text('string-length(unparsed-text(''l.txt''))', nil), 'the encoding of the resource');
    CheckEqualsStr('3', F.Text('string-length(unparsed-text(''l.txt'', ''utf-8''))', nil),
      'it wins over the argument');
    CheckEqualsStr('error FOUT1190', F.Text('unparsed-text(''l.txt'', ''x'')', nil), 'a bad argument still fails');
    F.Evaluator.AddTextResource(U('l.txt'), Raw([97, $E9, 98]));
    CheckEqualsStr('error FOUT1200', F.Text('unparsed-text(''l.txt'')', nil), 'without it: not UTF-8');
    F.Evaluator.AddTextResource(U('l.txt'), Raw([97, $E9, 98]), U('nonsense'));
    CheckEqualsStr('error FOUT1190', F.Text('unparsed-text(''l.txt'')', nil), 'an unknown resource encoding');
    F.Evaluator.AddTextResource(U('c.txt'), Raw([$80, $93, $E9]), U('windows-1252'));
    CheckEqualsStr('8364 8220 233', F.Text('string-to-codepoints(unparsed-text(''c.txt''))', nil),
      'Windows-1252 as the encoding of the resource');
    F.Evaluator.AddTextResource(U('c.json'), Raw([$22, $A4, $E9, $22]), U('ISO-8859-15'));
    CheckEqualsStr('8364 233', F.Text('string-to-codepoints(json-doc(''c.json''))', nil),
      'ISO-8859-15 as the encoding of a json-doc resource');
    F.Evaluator.AddTextResource(U('w.txt'), Raw([104, 0, 105, 0]), U('UTF-16LE'));
    CheckEqualsStr('hi', F.Text('unparsed-text(''w.txt'')', nil), 'UTF-16LE without byte order mark');
    F.Evaluator.AddTextResource(U('j.json'), U('{"a":[1,2]}'));
    CheckEqualsStr('2', F.Text('json-doc(''j.json'')?a?2', nil), 'json-doc');
    CheckEqualsStr('1', F.Text('count(unparsed-text-lines(''j.json''))', nil), 'one line');
    CheckEqualsStr('error FOUT1170', F.Text('unparsed-text(''file:///etc/hostname'')', nil), 'no file access');
    { a relative URI against the static base URI, if there is one }
    F.Context.BaseUri := U('http://h.org/p/q.xq');
    CheckEqualsStr('error FOUT1170', F.Text('unparsed-text(''r.txt'')', nil), 'resolved, not as written');
    F.Evaluator.AddTextResource(U('http://h.org/p/r.txt'), U('absolute'));
    CheckEqualsStr('absolute', F.Text('unparsed-text(''r.txt'')', nil), 'the resolved URI');
    CheckEqualsStr('absolute', F.Text('unparsed-text-lines(''../p/r.txt'')', nil), 'a relative path');
    CheckEqualsStr('absolute', F.Text('unparsed-text(''http://h.org/p/r.txt'')', nil), 'an absolute URI');
    F.Evaluator.AddTextResource(U('http://h.org/p/j.json'), U('[7]'));
    CheckEqualsStr('7', F.Text('json-doc(''j.json'')?1', nil), 'json-doc');
    F.Evaluator.AddDocument(U('http://h.org/p/d.xml'), Doc);
    CheckEqualsStr('true', F.Text('doc-available(''d.xml'') and doc(''d.xml'') is doc(''http://h.org/p/d.xml'')', nil),
      'doc');
    CheckEqualsStr('absolute absolute 7 true true true', F.Text('string-join((unparsed-text#1(''r.txt''), unparsed-text-lines#1(''r.txt''), ' +
      'json-doc#1(''j.json'')?1, unparsed-text-available#1(''r.txt''), doc-available#1(''d.xml''), ' +
      'doc#1(''d.xml'') is doc(''d.xml'')) ! string(), '' '')', nil), 'function references');
    F.Context.BaseUri := U('rel/');
    CheckEqualsStr('two', F.Text('unparsed-text(''r.txt'')', nil), 'a base URI that is not absolute');
    F.Context.BaseUri := '';
    { a query is part of the URI; a fragment or an invalid URI is no
      resource, also when the catalog has it }
    F.Evaluator.AddTextResource(U('q.json?v=2'), U('[5]'));
    CheckEqualsStr('5', F.Text('json-doc(''q.json?v=2'')?1', nil), 'a URI with a query');
    CheckEqualsStr('true', F.Text('unparsed-text-available(''q.json?v=2'')', nil), 'available with a query');
    F.Evaluator.AddTextResource(U('%41.txt'), U('A'));
    CheckEqualsStr('A', F.Text('unparsed-text(''%41.txt'')', nil), 'a percent escape');
    F.Evaluator.AddTextResource(U('%gg'), U('x'));
    CheckEqualsStr('error FOUT1170', F.Text('unparsed-text(''%gg'')', nil), 'an invalid percent escape');
    CheckEqualsStr('false', F.Text('unparsed-text-available(''%gg'')', nil), 'not available');
    F.Evaluator.AddTextResource(U('f.txt#x'), U('x'));
    CheckEqualsStr('error FOUT1170', F.Text('unparsed-text(''f.txt#x'')', nil), 'a fragment');
    { the position of a JSON syntax error, in characters }
    CheckEqualsStr('character 3 ', JsonErrorAt(F, 'parse-json(''[01]'')'), 'at the digit after a leading zero');
    CheckEqualsStr('character 6 ', JsonErrorAt(F, 'parse-json(''["'' || codepoints-to-string(233) || ''",x]'')'),
      'characters, not bytes');
    { a value of the resource is not kept across a change of it }
    F.Evaluator.AddTextResource(U('r.txt'), U('three'));
    CheckEqualsStr('three', F.Text('unparsed-text(''r.txt'')', nil), 'the new value');
    { the resources are part of the dynamic context: a reference that
      took it fails once they change, an inline function reads them when
      it is called }
    F.Evaluator.BindValue(F.SlotA, One(F.Item('unparsed-text#1')));
    F.Evaluator.BindValue(F.SlotB, One(F.Item('function($u) { unparsed-text($u) }')));
    CheckEqualsStr('three', F.Text('$a(''r.txt'')', nil), 'a reference before the change');
    F.Evaluator.AddTextResource(U('r.txt'), U('four'));
    CheckEqualsStr('error FOER0000', F.Text('$a(''r.txt'')', nil), 'a reference after the change');
    CheckEqualsStr('four', F.Text('$b(''r.txt'')', nil), 'an inline function after the change');
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    F.Evaluator.BindValue(F.SlotB, LandrixXmlXPathEmpty);
    { the decoding routine of the XSLT units }
    Code := LandrixXmlXPathDecodeText(Raw([$FE, $FF, 0, 120]), '', False, False, T);
    CheckEqualsStr('', Code, 'UTF-16BE with byte order mark');
    CheckEqualsStr('x', LandrixXmlUtf8ToString(T), 'its text');
    Code := LandrixXmlXPathDecodeText(Raw([97, 1]), '', False, True, T);
    CheckEqualsStr('', Code, 'json: a control character');
    CheckEqualsStr('a' + Chr(1), LandrixXmlUtf8ToString(T), 'as it is, for the parser');
    Code := LandrixXmlXPathDecodeText(Raw([0, 91, 0, 49, 0, 93]), '', False, True, T);
    CheckEqualsStr('', Code, 'json: UTF-16BE by its zero bytes');
    CheckEqualsStr('[1]', LandrixXmlUtf8ToString(T), 'its text');
    Code := LandrixXmlXPathDecodeText(Raw([97, $E9, 98]), U('latin1'), True, False, T, True);
    CheckEqualsStr('', Code, 'check only: no error');
    CheckEqualsStr('', LandrixXmlUtf8ToString(T), 'check only: no text');
    Code := LandrixXmlXPathDecodeText(Raw([97, 1]), '', False, False, T, True);
    CheckEqualsStr('FOUT1190', Code, 'check only: no XML character');
    Code := LandrixXmlXPathDecodeText(Raw([97, 1]), '', False, False, T);
    CheckEqualsStr('FOUT1190', Code, 'text: no XML character');
    Code := LandrixXmlXPathDecodeText(U('a'), U('ebcdic'), True, False, T);
    CheckEqualsStr('FOUT1190', Code, 'an unknown encoding');
    { a name with a non-ASCII character (U+FF0D) is no name of UTF-8 }
    Code := LandrixXmlXPathDecodeText(U('a'), Raw([117, 116, 102, $EF, $BC, $8D, 56]), True, False, T);
    CheckEqualsStr('FOUT1190', Code, 'a non-ASCII encoding name');
    Check(LandrixXmlXPathTextUriOk(U('a%20b?x=1')), 'a URI with an escape and a query');
    Check(not LandrixXmlXPathTextUriOk(U('a b')), 'a space');
    Check(not LandrixXmlXPathTextUriOk(U('1:bad')), 'an invalid scheme');
    Check(not LandrixXmlXPathTextUriOk(U('a[b]')), 'brackets in a path');
  finally
    F.Free;
    Doc.Free;
  end;
end;

{ fn:random-number-generator: the numbers of a seed (the values of the
  generator's own model, xoshiro128** on a hash of type and value:
  the same on every compiler and target), the range, permute of 0, 1 and
  100,000 items (nodes keep their identity), a chain of 100,000 calls of
  next, the types, the seed without an argument (the instant of
  current-dateTime()) and the binding of the generator's functions to no
  evaluator }
procedure TestRandom;
const
  N = 100000;
  OneBits = Int64($3FF0000000000000);
  HalfBits = Int64($3FE0000000000000);
var
  F: TFixture;
  Second: TLandrixXmlXPathEvaluator;
  NumberExpr, NextExpr: TLandrixXmlXPathExpression;
  G, V: TLandrixXmlXPathSequence;
  D: TLandrixXmlXsdDateTime;
  I, Below: Integer;
  Ok: Boolean;
  Code: string;
begin
  F := TFixture.Create;
  try
    { the numbers and permutations of a few seeds }
    CheckEqualsStr('true', F.Text('random-number-generator(1)?number eq 0.8916608828690182e0', nil),
      'the number of seed 1');
    CheckEqualsStr('true', F.Text('random-number-generator(1)?next()?number eq 0.689867330304781e0', nil),
      'the next number');
    CheckEqualsStr('1 7 2 5 6 3 8 4 10 9', F.Text('string-join(random-number-generator(1)?permute(1 to 10), '' '')',
      nil), 'its permutation');
    CheckEqualsStr('6 3 2 8 5 10 1 9 4 7',
      F.Text('string-join(random-number-generator(1)?next()?permute(1 to 10), '' '')', nil), 'the next one');
    CheckEqualsStr('true', F.Text('random-number-generator(''a'')?number eq 0.36942608269875765e0', nil),
      'a string seed');
    CheckEqualsStr('true', F.Text('random-number-generator(xs:double(''NaN''))?number eq 0.15977799828127592e0', nil),
      'NaN as the seed');
    CheckEqualsStr('false', F.Text('random-number-generator(''a'')?number eq ' +
      'random-number-generator(xs:untypedAtomic(''a''))?number', nil), 'the type counts');
    CheckEqualsStr('false', F.Text('random-number-generator(1)?number eq random-number-generator(1.0)?number', nil),
      'xs:integer and xs:decimal');
    CheckEqualsStr('true', F.Text('deep-equal(random-number-generator(//a)?permute(1 to 20), ' +
      'random-number-generator(xs:untypedAtomic(''1''))?permute(1 to 20))', nil), 'a node seed is atomized');
    { identical seeds (the same type, the same value) give the same
      generator: -0 and 0, QNames by their expanded names, dates and times
      with a time zone on the time line, without one in the implicit
      time zone }
    CheckEqualsStr('true', F.Text('random-number-generator(-0.0e0)?number eq ' +
      'random-number-generator(0.0e0)?number', nil), '-0 and 0');
    CheckEqualsStr('true', F.Text('random-number-generator(xs:float(''-0''))?number eq ' +
      'random-number-generator(xs:float(''0''))?number', nil), 'xs:float -0 and 0');
    CheckEqualsStr('true', F.Text('random-number-generator(QName(''urn:x'', ''p:x''))?number eq ' +
      'random-number-generator(QName(''urn:x'', ''q:x''))?number', nil), 'two prefixes, one QName');
    CheckEqualsStr('false', F.Text('random-number-generator(QName(''urn:x'', ''x''))?number eq ' +
      'random-number-generator(QName(''urn:y'', ''x''))?number', nil), 'two namespaces');
    CheckEqualsStr('true', F.Text('random-number-generator(xs:dateTime(''2026-12-16T12:00:00Z''))?number eq ' +
      'random-number-generator(xs:dateTime(''2026-12-16T13:00:00+01:00''))?number', nil), 'one instant');
    CheckEqualsStr('true', F.Text('random-number-generator(xs:dateTime(''2026-12-16T12:00:00''))?number eq ' +
      'random-number-generator(xs:dateTime(''2026-12-16T12:00:00.000''))?number', nil), 'no time zone, one value');
    { without a time zone: in the implicit one, as eq compares }
    CheckEqualsStr('true', F.Text('random-number-generator(xs:dateTime(''2026-12-16T12:00:00''))?number eq ' +
      'random-number-generator(xs:dateTime(''2026-12-16T12:00:00Z''))?number', nil),
      'without a time zone, in the implicit one (UTC)');
    F.Evaluator.ImplicitTimeZone := 60;
    CheckEqualsStr('true false', F.Text('string-join((' +
      'random-number-generator(xs:time(''12:00:00''))?number eq random-number-generator(xs:time(''11:00:00Z''))?number, ' +
      'random-number-generator(xs:time(''12:00:00''))?number eq random-number-generator(xs:time(''12:00:00Z''))?number' +
      '), '' '')', nil), 'without a time zone, in the implicit one (+01:00)');
    CheckEqualsStr('true', F.Text('random-number-generator(xs:gDay(''---05''))?number eq ' +
      'random-number-generator(xs:gDay(''---05+01:00''))?number', nil), 'a Gregorian type too');
    F.Evaluator.ImplicitTimeZone := 0;
    CheckEqualsStr('true', F.Text('random-number-generator(xs:decimal(''1.50''))?number eq ' +
      'random-number-generator(1.5)?number', nil), 'a decimal by its value');
    CheckEqualsStr('true', F.Text('random-number-generator(xs:dayTimeDuration(''PT60M''))?number eq ' +
      'random-number-generator(xs:dayTimeDuration(''PT1H''))?number', nil), 'a duration by its value');
    CheckEqualsStr('false', F.Text('random-number-generator(xs:duration(''PT1H''))?number eq ' +
      'random-number-generator(xs:dayTimeDuration(''PT1H''))?number', nil), 'but by its type too');
    CheckEqualsStr('error XPTY0004', F.Text('random-number-generator((1, 2))', nil), 'two seeds');
    CheckEqualsStr('error FOTY0013', F.Text('random-number-generator(map{})', nil), 'a map as the seed');
    { the generator and its functions }
    CheckEqualsStr('number next permute', F.Text('string-join(map:keys(random-number-generator(1)), '' '')', nil),
      'the keys');
    CheckEqualsStr('true true true', F.Text('let $g := random-number-generator(1) return string-join((' +
      '$g instance of map(xs:string, item()), $g?next instance of function() as map(xs:string, item()), ' +
      '$g?permute instance of function(item()*) as item()*), '' '')', nil), 'the types');
    CheckEqualsStr('false', F.Text('random-number-generator(1)?next instance of function() as xs:string', nil),
      'not another result type');
    CheckEqualsStr('0 1 true', F.Text('let $g := random-number-generator(1) return string-join((' +
      'function-arity($g?next), function-arity($g?permute), empty(function-name($g?permute))), '' '')', nil),
      'arity, no name');
    CheckEqualsStr('error XPTY0004', F.Text('random-number-generator(1)?next(1)', nil), 'next has no parameter');
    CheckEqualsStr('error FOTY0013', F.Text('data(random-number-generator(1)?next)', nil),
      'a function item is not atomized');
    { permute: 0, 1 and 100,000 items, nodes by identity }
    CheckEqualsStr('0', F.Text('count(random-number-generator(1)?permute(()))', nil), 'nothing to permute');
    CheckEqualsStr('x', F.Text('random-number-generator(1)?permute(''x'')', nil), 'one item');
    CheckEqualsStr('100000 true false', F.Text('let $p := random-number-generator(3)?permute(1 to 100000) ' +
      'return string-join((count($p), deep-equal(sort($p), 1 to 100000), deep-equal($p, 1 to 100000)), '' '')', nil),
      '100,000 items');
    CheckEqualsStr('true', F.Text('let $g := random-number-generator(3) return ' +
      'deep-equal($g?permute(1 to 100000), $g?permute(1 to 100000))', nil), 'the same permutation twice');
    CheckEqualsStr('3 3', F.Text('let $p := random-number-generator(2)?permute((//a, //b, /r)) ' +
      'return string-join((count($p | //*), count($p)), '' '')', nil), 'nodes keep their identity');
    CheckEqualsStr('2', F.Text('count(random-number-generator(2)?permute(//a) intersect /r/a) + ' +
      'count(random-number-generator(5)?permute(/r/*) except //a)', nil), 'node identity in set operations');
    { a chain of 100,000 calls of next in one expression and step by step:
      no recursion, no growth; every number in [0, 1) }
    CheckEqualsStr('true', F.Text('fold-left(1 to 99999, random-number-generator(1), function($g, $i) ' +
      '{ $g?next() })?number eq 0.1873320134934513e0', nil), 'the number after 99,999 steps');
    NumberExpr := TLandrixXmlXPathExpression.Create(U('$a?number'), F.Context);
    NextExpr := TLandrixXmlXPathExpression.Create(U('$a?next()'), F.Context);
    try
      G := F.Value('random-number-generator(''chain'')');
      Ok := True;
      Below := 0;
      for I := 1 to N do
      begin
        F.Evaluator.BindValue(F.SlotA, G);
        V := F.Evaluator.EvaluateSequence(NumberExpr, 0);
        if (V.Count <> 1) or (V.Items[0].Kind <> xikDouble) or (V.Items[0].Bits < 0) or
          (V.Items[0].Bits >= OneBits) then
          Ok := False;
        if (V.Count = 1) and (V.Items[0].Bits < HalfBits) then
          Inc(Below);
        G := F.Evaluator.EvaluateSequence(NextExpr, 0);
      end;
      Check(Ok, 'every number in [0, 1)');
      Check((Below > 49000) and (Below < 51000), 'about half below 0.5: ' + IntToStr(Below));
    finally
      F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
      G := LandrixXmlXPathEmpty;
      NextExpr.Free;
      NumberExpr.Free;
    end;
    { without a seed: current-dateTime(), the same in the whole evaluation
      and after it, another one after the clock is set }
    D.Year := 2026;
    D.Month := 12;
    D.Day := 16;
    D.Hour := 12;
    D.Minute := 0;
    D.Second := LandrixXmlDecimalZero;
    D.HasTimeZone := True;
    D.TimeZone := 0;
    F.Evaluator.CurrentDateTime := D;
    CheckEqualsStr('true', F.Text('random-number-generator()?number eq ' +
      'random-number-generator(xs:dateTime(''2026-12-16T12:00:00Z''))?number', nil),
      'the seed is current-dateTime()');
    CheckEqualsStr('true true 1', F.Text('string-join((random-number-generator()?number eq ' +
      'random-number-generator(())?number, deep-equal(random-number-generator()?permute(1 to 9), ' +
      'random-number-generator(current-dateTime())?permute(1 to 9)), ' +
      'count(distinct-values(for $i in 1 to 5 return random-number-generator()?number))), '' '')', nil),
      'the same within the evaluation');
    Code := F.Text('random-number-generator()?number', nil);
    CheckEqualsStr(Code, F.Text('random-number-generator()?number', nil), 'and after it');
    { the implicit time zone moves current-dateTime() to another offset,
      not to another instant: the same seed }
    F.Evaluator.ImplicitTimeZone := 60;
    CheckEqualsStr(Code, F.Text('random-number-generator()?number', nil), 'another implicit time zone');
    F.Evaluator.ImplicitTimeZone := 0;
    D.Hour := 13;
    F.Evaluator.CurrentDateTime := D;
    CheckEqualsStr('false', F.Text('random-number-generator()?number eq ' + Code, nil),
      'another clock, another seed');
    CheckEqualsStr('true', F.Text('random-number-generator#0()?number eq ' +
      'random-number-generator(current-dateTime())?number', nil), 'through a function item');
    { in the evaluator that made them they work as the direct call }
    CheckEqualsStr('true true true true true', F.Text('let $r := random-number-generator()?number return ' +
      'string-join((random-number-generator#1(())?number eq $r, ' +
      'function($s) { random-number-generator($s)?number }(()) eq $r, ' +
      '(let $s := () return function() { random-number-generator($s) })()?number eq $r, ' +
      'function-lookup(QName(''http://www.w3.org/2005/xpath-functions'', ''random-number-generator''), 1)(1)?number ' +
      'eq random-number-generator(1)?number, ' +
      'count(distinct-values(for $i in 1 to 5 return function() { random-number-generator(())?number }())) eq 1' +
      '), '' '')', nil), 'references and inline functions in the same evaluator');
    { the generator is bound to no evaluator }
    Second := TLandrixXmlXPathEvaluator.Create(F.Tree);
    try
      Second.SetGlobalCount(F.Context.VariableCount);
      Second.BindValue(F.SlotA, F.Value('random-number-generator(1)'));
      CheckEqualsStr('true', F.Text('$a?next()?number eq 0.689867330304781e0', Second),
        'next called in another evaluator');
      CheckEqualsStr('1 7 2 5 6 3 8 4 10 9', F.Text('string-join($a?permute(1 to 10), '' '')', Second),
        'permute called in another evaluator');
      { both forms read the dynamic context (an empty seed the clock, a
        seed without a time zone the implicit one): every reference and
        every inline function with a call is bound to its evaluator as
        current-dateTime#0 }
      Second.BindValue(F.SlotA, F.Value('random-number-generator#0'));
      CheckEqualsStr('error FOER0000', F.Text('$a()?number', Second), 'the reference #0 in another evaluator');
      Second.BindValue(F.SlotA, F.Value('random-number-generator#1'));
      CheckEqualsStr('error FOER0000', F.Text('$a(())?number', Second), 'the reference #1 in another evaluator');
      CheckEqualsStr('error FOER0000', F.Text('$a(1)?number', Second), 'also with a seed');
      Second.BindValue(F.SlotA, F.Value('function-lookup(QName(''http://www.w3.org/2005/xpath-functions'', ' +
        '''random-number-generator''), 1)'));
      CheckEqualsStr('error FOER0000', F.Text('$a(())?number', Second), 'a reference from function-lookup');
      Second.BindValue(F.SlotA, F.Value('function() { random-number-generator()?number }'));
      CheckEqualsStr('error FOER0000', F.Text('$a()', Second), 'an inline function with the call');
      Second.BindValue(F.SlotA, F.Value('function() { random-number-generator(())?number }'));
      CheckEqualsStr('error FOER0000', F.Text('$a()', Second), 'an inline function with an empty seed');
      Second.BindValue(F.SlotA, F.Value('function($s) { random-number-generator($s)?number }'));
      CheckEqualsStr('error FOER0000', F.Text('$a(())', Second), 'an inline function with the seed as parameter');
      Second.BindValue(F.SlotA, F.Value('let $s := () return function() { random-number-generator($s) }'));
      CheckEqualsStr('error FOER0000', F.Text('$a()?number', Second), 'a closure over an empty seed');
      Second.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    finally
      Second.Free;
    end;
    { a call of next or permute counts towards MaxDepth as other calls of
      function items }
    F.Evaluator.BindValue(F.SlotA, F.Value('random-number-generator(1)?permute'));
    F.Evaluator.MaxDepth := 1;
    CheckEqualsStr('error FOER0000', F.Text('function() { for-each(1, $a) }()', nil), 'permute beyond MaxDepth');
    F.Evaluator.BindValue(F.SlotA, F.Value('random-number-generator(1)?next'));
    CheckEqualsStr('error FOER0000', F.Text('function() { $a() }()', nil), 'next beyond MaxDepth');
    F.Evaluator.MaxDepth := 2;
    CheckEqualsStr('true', F.Text('function() { $a()?number eq 0.689867330304781e0 }()', nil), 'within MaxDepth');
    F.Evaluator.MaxDepth := 500;
    F.Evaluator.BindValue(F.SlotA, LandrixXmlXPathEmpty);
    { only in the Saxon profile }
    F.Context.Profile := xppXPath20;
    Code := '';
    try
      TLandrixXmlXPathExpression.Create(U('random-number-generator(1)'), F.Context).Free;
    except
      on Err: ELandrixXmlXPathError do
        Code := Err.XPathCode;
    end;
    CheckEqualsStr('XPST0017', Code, 'not in XPath 2.0');
    F.Context.Profile := xppSaxon;
  finally
    F.Free;
  end;
end;

{ TLandrixXmlXPathResult: every item kind, nodes of several trees with
  NodeTree, maps and arrays read entry by entry and nested, the errors,
  and what a result needs after its evaluation }
procedure TestResultAccess;
var
  F: TFixture;
  Doc, Later: TLandrixXmlXPathTree;
  R, Inner, Value, Member: TLandrixXmlXPathResult;
  I, Local: Integer;
  Ok: Boolean;

  function Evaluate(const Expr: string): TLandrixXmlXPathResult;
  var
    X: TLandrixXmlXPathExpression;
  begin
    X := TLandrixXmlXPathExpression.Create(U(Expr), F.Context);
    try
      Result := F.Evaluator.Evaluate(X, 0);
    finally
      X.Free;
    end;
  end;

  { the items of a result as text: the type name and the string value }
  function Items(Res: TLandrixXmlXPathResult): string;
  var
    K: Integer;
  begin
    Result := '';
    for K := 0 to Res.Count - 1 do
    begin
      if K > 0 then
        Result := Result + ', ';
      Result := Result + Res.TypeName(K);
      if not (Res.Kind[K] in LandrixXmlXPathFunctionItemKinds) then
        Result := Result + ' ' + LandrixXmlUtf8ToString(Res.StringValueUtf8(K));
    end;
  end;

  { Items of a part, which is freed }
  function Part(Res: TLandrixXmlXPathResult): string;
  begin
    try
      Result := Items(Res);
    finally
      Res.Free;
    end;
  end;

  { the error of the accessor What of Res }
  function ErrorOf(Res: TLandrixXmlXPathResult; What, A, B: Integer): string;
  var
    N: Integer;
  begin
    Result := 'none';
    try
      case What of
        0: Res.NodeTree(A, N);
        1: Res.MapSize(A);
        2: Res.MapKey(A, B).Free;
        3: Res.MapValue(A, B).Free;
        4: Res.ArraySize(A);
        5: Res.ArrayMember(A, B).Free;
        6: Res.TypeName(A);
        7: Res.StringValueUtf8(A);
        8: Check(Res.Kind[A] = xikNone, 'not reached');
        9: Check(Res.Node[A] = 0, 'not reached');
      end;
    except
      on E: ELandrixXmlXPathError do
        Result := E.XPathCode;
      on E: ELandrixXmlError do
        if E.Code = xecInvalidArgument then
          Result := 'invalid argument'
        else
          Result := 'other';
    end;
  end;

begin
  F := TFixture.Create;
  Doc := TLandrixXmlXPathTree.Create;
  Later := TLandrixXmlXPathTree.Create;
  R := nil;
  Inner := nil;
  Value := nil;
  Member := nil;
  try
    Doc.LoadFromUtf8(U('<d><e>x</e></d>'));
    Later.LoadFromUtf8(U('<later/>'));
    F.Evaluator.AddDocument(U('urn:d'), Doc);
    R := Evaluate('/r/b, doc(''urn:d'')/d/e, map { ''k'': (1, /r/a), 2.5: [], ''m'': map { ''x'': [10, (), ' +
      '(20, doc(''urn:d'')//e)] } }, [/r/a, (), ''s''], xs:anyURI(''u''), abs#1');
    CheckEqualsStr('node() 2, node() x, map(*), array(*), xs:anyURI u, function(*)', Items(R), 'the items');
    { nodes: the tree and the index in it }
    Check(R.NodeTree(0, Local) = F.Tree, 'a node of the evaluator''s tree');
    CheckEquals(R.Node[0], Local, 'its index');
    CheckEqualsUtf8(U('b'), F.Tree.LocalNameUtf8(Local), 'its name');
    Check(R.NodeTree(1, Local) = Doc, 'a node of an added document');
    CheckEqualsUtf8(U('e'), Doc.LocalNameUtf8(Local), 'its name in that tree');
    Check(R.Node[1] > Local, 'Node numbers all trees');
    for I := 2 to 5 do
    begin
      Check(R.NodeTree(I, Local) = nil, 'no node: no tree');
      CheckEquals(-1, Local, 'no node: -1');
    end;
    { a map: its entries in their order }
    CheckEquals(3, R.MapSize(2), 'MapSize');
    CheckEqualsStr('xs:string k', Part(R.MapKey(2, 0)), 'the first key');
    CheckEqualsStr('xs:decimal 2.5', Part(R.MapKey(2, 1)), 'the second key');
    CheckEqualsStr('xs:integer 1, node() 1', Part(R.MapValue(2, 0)), 'the value of the first entry');
    CheckEqualsStr('array(*)', Part(R.MapValue(2, 1)), 'the value of the second entry');
    { an array }
    CheckEquals(3, R.ArraySize(3), 'ArraySize');
    CheckEqualsStr('node() 1', Part(R.ArrayMember(3, 0)), 'the first member');
    CheckEqualsStr('', Part(R.ArrayMember(3, 1)), 'an empty member');
    CheckEqualsStr('xs:string s', Part(R.ArrayMember(3, 2)), 'the last member');
    { a wrong index and an item of another kind }
    for I := 0 to 9 do
    begin
      CheckEqualsStr('invalid argument', ErrorOf(R, I, -1, 0), 'the index -1, accessor ' + IntToStr(I));
      CheckEqualsStr('invalid argument', ErrorOf(R, I, 6, 0), 'the index Count, accessor ' + IntToStr(I));
    end;
    for I := 1 to 3 do
    begin
      CheckEqualsStr('invalid argument', ErrorOf(R, I, 0, 0), 'a node as a map, accessor ' + IntToStr(I));
      CheckEqualsStr('invalid argument', ErrorOf(R, I, 3, 0), 'an array as a map, accessor ' + IntToStr(I));
      CheckEqualsStr('invalid argument', ErrorOf(R, I, 5, 0), 'a function as a map, accessor ' + IntToStr(I));
    end;
    for I := 4 to 5 do
    begin
      CheckEqualsStr('invalid argument', ErrorOf(R, I, 4, 0), 'an atomic value as an array, accessor ' + IntToStr(I));
      CheckEqualsStr('invalid argument', ErrorOf(R, I, 2, 0), 'a map as an array, accessor ' + IntToStr(I));
    end;
    CheckEqualsStr('invalid argument', ErrorOf(R, 2, 2, -1), 'MapKey, entry -1');
    CheckEqualsStr('invalid argument', ErrorOf(R, 2, 2, 3), 'MapKey, entry MapSize');
    CheckEqualsStr('invalid argument', ErrorOf(R, 3, 2, 3), 'MapValue, entry MapSize');
    CheckEqualsStr('invalid argument', ErrorOf(R, 5, 3, -1), 'ArrayMember, member -1');
    CheckEqualsStr('invalid argument', ErrorOf(R, 5, 3, 3), 'ArrayMember, member ArraySize');
    { nested, each result read after the one it comes from is freed, and
      after the evaluator got another document }
    Inner := R.MapValue(2, 2);
    R.Free;
    R := nil;
    F.Evaluator.AddDocument(U('urn:later'), Later);
    Value := Inner.MapValue(0, 0);
    Inner.Free;
    Inner := nil;
    CheckEquals(3, Value.ArraySize(0), 'the nested array');
    Member := Value.ArrayMember(0, 2);
    Value.Free;
    Value := nil;
    CheckEqualsStr('xs:integer 20, node() x', Items(Member), 'its last member');
    Check(Member.NodeTree(1, Local) = Doc, 'a node in it: its tree');
    CheckEqualsUtf8(U('e'), Doc.LocalNameUtf8(Local), 'a node in it: its index');
    Member.Free;
    Member := nil;
    { a map with a node of a dynamic context the evaluator had before }
    F.Evaluator.BindValue(F.SlotM, F.Value('map { 1: /r }, map { 1: 2 }'));
    F.Evaluator.AddTextResource(U('urn:t'), U('t'));
    R := Evaluate('$m');
    CheckEqualsStr('FOER0000', ErrorOf(R, 1, 0, 0), 'MapSize: the dynamic context has changed');
    CheckEqualsStr('FOER0000', ErrorOf(R, 3, 0, 0), 'MapValue: the dynamic context has changed');
    CheckEqualsStr('xs:integer 2', Part(R.MapValue(1, 0)), 'a map of atomic values');
    R.Free;
    R := nil;
    F.Evaluator.BindValue(F.SlotM, LandrixXmlXPathEmpty);
    { large ones, two maps read in turn }
    R := Evaluate('map:merge((1 to 300) ! map { . : . * 2 }), map { ''a'': ''b'' }, array { 1 to 300 }, map { }, []');
    CheckEquals(300, R.MapSize(0), 'a large map');
    CheckEquals(300, R.ArraySize(2), 'a large array');
    Ok := True;
    for I := 0 to 299 do
      Ok := Ok and (Part(R.MapKey(0, I)) = 'xs:integer ' + IntToStr(I + 1)) and
        (Part(R.MapValue(1, 0)) = 'xs:string b') and
        (Part(R.MapValue(0, I)) = 'xs:integer ' + IntToStr(2 * I + 2)) and
        (Part(R.ArrayMember(2, I)) = 'xs:integer ' + IntToStr(I + 1));
    Check(Ok, 'their entries and members in order');
    CheckEquals(0, R.MapSize(3), 'the empty map');
    CheckEqualsStr('invalid argument', ErrorOf(R, 3, 3, 0), 'the empty map has no entry');
    CheckEquals(0, R.ArraySize(4), 'the empty array');
    CheckEqualsStr('invalid argument', ErrorOf(R, 5, 4, 0), 'the empty array has no member');
    R.Free;
    R := nil;
    R := Evaluate('()');
    CheckEquals(0, R.Count, 'the empty sequence');
    CheckEqualsStr('invalid argument', ErrorOf(R, 8, 0, 0), 'the empty sequence has no item');
    R.Free;
    R := nil;
    { the evaluator freed first: the tree is enough for its nodes }
    R := Evaluate('map { ''n'': /r/b }, 1 to 2');
    F.Evaluator.Free;
    F.Evaluator := nil;
    CheckEqualsStr('node() 2', Part(R.MapValue(0, 0)), 'after the evaluator is freed');
    CheckEqualsStr('map(*), xs:integer 1, xs:integer 2', Items(R), 'after the evaluator is freed: the items');
  finally
    Member.Free;
    Value.Free;
    Inner.Free;
    R.Free;
    F.Free;
    Later.Free;
    Doc.Free;
  end;
end;

procedure Register;
begin
  RegisterTest('XPathMaps.SameKey', TestSameKey);
  RegisterTest('XPathMaps.Reading', TestReading);
  RegisterTest('XPathMaps.Storage', TestStorage);
  RegisterTest('XPathMaps.MapStorage', TestMapStorage);
  RegisterTest('XPathMaps.MapMerge', TestMapMerge);
  RegisterTest('XPathMaps.MapFindDeep', TestMapFindDeep);
  RegisterTest('XPathMaps.LargeMaps', TestLargeMaps);
  RegisterTest('XPathMaps.DeepNesting', TestDeepNesting);
  RegisterTest('XPathMaps.SharedMatch', TestSharedMatch);
  RegisterTest('XPathMaps.SharedDeepEqual', TestSharedDeepEqual);
  RegisterTest('XPathMaps.Guards', TestGuards);
  RegisterTest('XPathMaps.ResultAccess', TestResultAccess);
  RegisterTest('XPathMaps.Owners', TestOwners);
  RegisterTest('XPathMaps.ArrayStorage', TestArrayStorage);
  RegisterTest('XPathMaps.LargeArrays', TestLargeArrays);
  RegisterTest('XPathMaps.ArrayOwners', TestArrayOwners);
  RegisterTest('XPathMaps.Compatibility', TestCompatibility);
  RegisterTest('XPathMaps.JsonNesting', TestJsonNesting);
  RegisterTest('XPathMaps.JsonLarge', TestJsonLarge);
  RegisterTest('XPathMaps.JsonXmlNesting', TestJsonXmlNesting);
  RegisterTest('XPathMaps.JsonXmlLarge', TestJsonXmlLarge);
  RegisterTest('XPathMaps.JsonXmlErrors', TestJsonXmlErrors);
  RegisterTest('XPathMaps.JsonXmlBaseUri', TestJsonXmlBaseUri);
  RegisterTest('XPathMaps.TextResources', TestTextResources);
  RegisterTest('XPathMaps.SerializeJsonNesting', TestSerializeJsonNesting);
  RegisterTest('XPathMaps.SerializeJsonLarge', TestSerializeJsonLarge);
  RegisterTest('XPathMaps.SerializeErrors', TestSerializeErrors);
  RegisterTest('XPathMaps.SerializeAdaptive', TestSerializeAdaptive);
  RegisterTest('XPathMaps.SerializeSuppress', TestSerializeSuppress);
  RegisterTest('XPathMaps.Random', TestRandom);
end;

end.
