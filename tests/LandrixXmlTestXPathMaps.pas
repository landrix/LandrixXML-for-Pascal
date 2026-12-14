{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Tests for the maps and arrays of the XPath evaluator (XPath 3.1, profile
  xppSaxon): op:same-key and its hash, the storage of maps (flat and
  trie) and arrays (flat and vector), their release, the guards where
  values are needed (atomization, string value, effective boolean value,
  deep-equal, serialization, calls) and the binding to an evaluator. }

unit LandrixXmlTestXPathMaps;

{$I LandrixXml.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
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
    $a, $b and $m, and an evaluator }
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
  finally
    F.Free;
  end;
end;

{ the storage of maps and arrays (flat and trie, flat and vector,
  insertion order, sharing, subarrays, the copies of 100,000 changes) }
procedure TestStorage;
begin
  CheckEqualsStr('', LandrixXmlXPathContainerSelfCheck, 'the checks of the storage');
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
    { the dynamic context changes }
    F.Evaluator.ImplicitTimeZone := 60;
    CheckEqualsStr('error FOER0000', F.Text('$m(1)', nil), 'a captured focus after a new time zone');
    CheckEqualsStr('1', F.Text('$b(1)', nil), 'atomic values after a new time zone');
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

procedure Register;
begin
  RegisterTest('XPathMaps.SameKey', TestSameKey);
  RegisterTest('XPathMaps.Reading', TestReading);
  RegisterTest('XPathMaps.Storage', TestStorage);
  RegisterTest('XPathMaps.DeepNesting', TestDeepNesting);
  RegisterTest('XPathMaps.SharedMatch', TestSharedMatch);
  RegisterTest('XPathMaps.Guards', TestGuards);
  RegisterTest('XPathMaps.Owners', TestOwners);
  RegisterTest('XPathMaps.Compatibility', TestCompatibility);
end;

end.
