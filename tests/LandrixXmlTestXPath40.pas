{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Tests for XPath 4.0 (profile xppXPath40, draft of 16 December 2026):
  keyword arguments and the default values of the parameters of the
  built-in functions, in static calls, partial applications, named
  references and fn:function-lookup. }

unit LandrixXmlTestXPath40;

{$I LandrixXml.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  LandrixXmlBase,
  LandrixXmlXPathTree,
  LandrixXmlXPath,
  LandrixXmlXPathEval,
  LandrixXmlTestFramework;

function U(const S: string): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(S);
end;

{ The string value of Expr in Profile, evaluated with the document node of
  a small document as the context item, or "error CODE". The static
  context has the user function u:f#1 (not implemented) and the default
  collation Collation. }
function Run(const Expr: string; Profile: TLandrixXmlXPathProfile; const Collation: TLandrixXmlUtf8 = '';
  Compatible: Boolean = False): string;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  X: TLandrixXmlXPathExpression;
begin
  X := nil;
  Evaluator := nil;
  Context := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<r xml:lang="de"><a>1</a><b>20</b><c>3</c></r>'));
    Context := TLandrixXmlXPathStaticContext.Create;
    Context.Profile := Profile;
    Context.DefaultCollation := Collation;
    Context.XPath10Compatible := Compatible;
    Context.AddNamespace(U('u'), U('urn:u'));
    Context.AddNamespace(U('map'), U('http://www.w3.org/2005/xpath-functions/map'));
    Context.AddNamespace(U('array'), U('http://www.w3.org/2005/xpath-functions/array'));
    Context.DeclareFunction(U('urn:u'), U('f'), 1);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    try
      X := TLandrixXmlXPathExpression.Create(U(Expr), Context);
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateString(X, 0));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
  finally
    X.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

procedure CheckCases(const Cases: array of string);
var
  I: Integer;
begin
  for I := 0 to Integer(Length(Cases)) div 2 - 1 do
    CheckEqualsStr(Cases[2 * I + 1], Run(Cases[2 * I], xppXPath40), Cases[2 * I]);
end;

procedure TestKeywords;
begin
  CheckCases([
    'substring("landrix", start := 3)', 'ndrix',
    'substring("landrix", length := 2, start := 3)', 'nd',
    'substring(length := 2, value := "landrix", start := 3)', 'nd',
    'fn:substring("landrix", 3, length:=2)', 'nd',
    'substring("landrix", (: from :) start (: the third :) := (: on :) 3)', 'ndrix',
    { a name without a prefix is in no namespace }
    'substring("landrix", Q{}start := 3)', 'ndrix',
    'substring("landrix", fn:start := 3)', 'error XPST0017',
    'substring("landrix", Q{urn:x}start := 3)', 'error XPST0017',
    'substring("landrix", nope:start := 3)', 'error XPST0081',
    { the left operand of the arrow is the first argument }
    '"landrix" => substring(length := 2, start := 3)', 'nd',
    '"landrix" => substring(value := "x", start := 3)', 'error XPST0017',
    { the names of 4.0, not those of 3.1 }
    'abs(value := -4)', '4',
    'abs(arg := -4)', 'error XPST0017',
    'math:pow(x := 2, y := 3)', 'error XPST0081',
    'Q{http://www.w3.org/2005/xpath-functions/math}pow(y := 3, x := 2)', '8',
    'map:get(key := "k", map := map { "k": 5 })', '5',
    'string-join(array:sort(array := ["c", "a", "b"]), "")', 'abc',
    'string(array:get(position := 2, array := [7, 8]))', '8',
    'xs:int(value := "3") instance of xs:int', 'true',
    'xs:int(arg := "3")', 'error XPST0017',
    { a keyword argument is an ExprSingle, also a function item }
    'string-join(for-each(1 to 3, action := function($n) { 2 * $n }), "-")', '2-4-6',
    'string(lang(node := /r/a, language := "de"))', 'true']);
end;

procedure TestKeywordErrors;
begin
  CheckCases([
    { unknown, given twice, already given by position, a required one missing }
    'substring("landrix", start := 3, size := 2)', 'error XPST0017',
    'substring("landrix", start := 3, start := 3)', 'error XPST0017',
    'substring("landrix", 3, start := 3)', 'error XPST0017',
    'substring("landrix", length := 3)', 'error XPST0017',
    'substring(start := 3)', 'error XPST0017',
    'true(value := 1)', 'error XPST0017',
    'nothing(value := 1)', 'error XPST0017',
    { fn:concat takes no keywords }
    'concat(values := "x")', 'error XPST0017',
    { a parameter of 4.0 whose function does not know it yet }
    'round(2.5, mode := "half-up")', 'error XPST0017',
    { a positional argument after a keyword }
    'substring("landrix", start := 3, 2)', 'error XPST0003',
    { an argument is missing, or no name }
    'substring("landrix", start :=)', 'error XPST0003',
    'substring("landrix", "start" := 3)', 'error XPST0003',
    { a dynamic call has no keywords }
    'substring#2("landrix", start := 3)', 'error XPST0003',
    'let $f := substring#2 return $f("landrix", start := 3)', 'error XPST0003',
    { nor has a user function names }
    'u:f(value := 1)', 'error XPST0017']);
end;

procedure TestDefaults;
begin
  CheckCases([
    { a parameter left out between others }
    'string-join(sort((1, 20, 3), key := string#1), " ")', '1 20 3',
    'string-join(sort((1, 20, 3)), " ")', '1 3 20',
    'string-join(sort(key := function($n) { -$n }, input := (1, 20, 3)), " ")', '20 3 1',
    'string(array:size(array:sort([1, 20, 3], key := string#1)))', '3',
    'replace("Landrix", "[DR]", flags := "i")', 'Lanix',
    'format-date(xs:date("2026-12-16"), "[D].[M].[Y]", place := ())', '16.12.2026',
    'format-date(xs:date("2026-12-16"), "[MNn]", calendar := "AD", language := "en")', 'December',
    { and parameters no form of 3.1 leaves out }
    'format-date(xs:date("2026-12-16"), "[MNn]", "en")', 'December',
    'format-date(xs:date("2026-12-16"), "[MNn]", "en", ())', 'December',
    'format-dateTime(xs:dateTime("2026-12-16T01:02:03"), "[m]", "en")', '02',
    'format-time(xs:time("01:02:03"), "[s]", ())', '03',
    'replace("Landrix", "[dr]")', 'Lanix',
    'concat()', '',
    'concat("x")', 'x',
    'string-join(for-each(("a", "b"), concat#1), "+")', 'a+b',
    { without a pattern the form with one argument }
    'string-join(tokenize(" a  b ", flags := "i"), "+")', 'a+b',
    'error(value := 1)', 'error FOER0000',
    'error(description := "x")', 'error FOER0000']);
  { the default collation of the static context: a before b before c, or
    B between them }
  CheckEqualsStr('B a c', Run('string-join(sort(("c", "B", "a"), key := string#1), " ")', xppXPath40),
    'the code point collation');
  CheckEqualsStr('a B c', Run('string-join(sort(("c", "B", "a"), key := string#1), " ")', xppXPath40,
    LandrixXmlXPathHtmlAsciiCollation), 'the default collation of the static context');
end;

procedure TestContextItem;
begin
  CheckCases([
    { the focus of the call }
    'string-join(/r/* ! string(xs:int()), " ")', '1 20 3',
    'string-join(("1", "2") ! string(xs:integer() + 1), " ")', '2 3',
    'string(count(/r/*[xs:int() gt 2]))', '2',
    'string(sum(/r/*/xs:decimal()))', '24',
    'string(5[xs:string() = "5"])', '5',
    'string(xs:int())', '1203',
    'xs:date()', 'error FORG0001',
    '(1 to 2) ! xs:int(., .)', 'error XPST0017',
    '(function() { xs:int() })()', 'error XPDY0002',
    { of the reference, not of its call }
    'string-join(for $f in /r/*/xs:int#0 return string($f()), " ")', '1 20 3',
    'string(/r/b/(let $f := xs:int#0 return /r/a/$f()))', '20',
    'string(/r/b/function-lookup(xs:QName("xs:int"), 0)())', '20',
    'string(function-arity(/r/b/xs:int#0))', '0',
    'local-name-from-QName(function-name(xs:int#0))', 'int',
    '/r/b/xs:int#0 instance of function() as xs:int?', 'true',
    'string(/r/b/xs:QName#0() eq QName("", "x"))', 'error FORG0001',
    'local-name-from-QName("xs:date" ! xs:QName())', 'date']);
end;

procedure TestReferences;
begin
  CheckCases([
    'format-date#3(xs:date("2026-12-16"), "[MNn]", "en")', 'December',
    'let $f := replace#2 return $f("Landrix", "[dr]")', 'Lanix',
    'function-lookup(xs:QName("fn:replace"), 2)("Landrix", "[dr]")', 'Lanix',
    'string(function-arity(format-date#4))', '4',
    'format-date#3 instance of function(xs:date?, xs:string, xs:string?) as xs:string?', 'true',
    'concat#0()', '',
    'format-date#6', 'error XPST0017',
    'format-date#1', 'error XPST0017',
    'round#3', 'error XPST0017',
    'string(empty(function-lookup(xs:QName("fn:round"), 3)))', 'true']);
end;

procedure TestPlaceholders;
begin
  CheckCases([
    'substring("landrix", start := ?)(3)', 'ndrix',
    { the parameters of the result in the order of the placeholders }
    'substring("landrix", length := ?, start := ?)(2, 3)', 'nd',
    'substring(length := ?, value := ?, start := 3)(2, "landrix")', 'nd',
    'substring("landrix", start := ?, length := ?)(3, 2)', 'nd',
    'contains(substring := ?, value := ?)("land", "landrix")', 'true',
    'contains(substring := ?, value := "landrix")(5)', 'error XPTY0004',
    'math:nothing(x := ?)', 'error XPST0081',
    { with defaults, fixed where the function is made }
    'string-join(sort(?, key := function($n) { -$n })((1, 20, 3)), " ")', '20 3 1',
    'format-date(?, "[MNn]", "en")(xs:date("2026-12-16"))', 'December',
    'format-date(?, ?, place := ?)(xs:date("2026-12-16"), "[Y]", ())', '2026',
    'string(function-arity(format-date(?, ?, place := ?)))', '3',
    { all of them open and in order: the function itself, with its name }
    'local-name-from-QName(function-name(substring(?, ?)))', 'substring',
    'local-name-from-QName(function-name(substring(value := ?, start := ?)))', 'substring',
    'local-name-from-QName(function-name(replace(?, ?)))', 'replace',
    'string(empty(function-name(substring(start := ?, value := ?))))', 'true',
    'string(empty(function-name(substring(?, 1))))', 'true']);
end;

{ The parameter names and the forms through the public functions }
procedure TestSignatures;
var
  Sig: TLandrixXmlXPathSignature;
  Id: TLandrixXmlXPathFunctionId;
  A, B, I: Integer;
begin
  Check(LandrixXmlXPathFindSignature(xfnFormatDate, 3, xppXPath40, Sig), 'format-date#3');
  CheckEquals(3, Sig.Arity, 'format-date#3: Arity');
  CheckEquals(3, Integer(Length(Sig.Params)), 'format-date#3: parameters');
  CheckEqualsStr('language', Sig.Params[2].Name, 'format-date#3: the last name');
  Check(LandrixXmlXPathFindSignature(xfnXsInt, 0, xppXPath40, Sig) and (xfpFocusDependent in Sig.Properties),
    'xs:int#0 depends on the focus');
  Check(LandrixXmlXPathFindSignature(xfnXsInt, 1, xppXPath40, Sig) and Sig.Params[0].ContextDefault and
    (Sig.Profiles = [xppXPath40]), 'xs:int#1: the context item for xs:int#0');
  CheckEqualsStr('value', Sig.Params[0].Name, 'xs:int#1: the name');
  Check(LandrixXmlXPathFindSignature(xfnXsInt, 1, xppSaxon, Sig) and not Sig.Params[0].ContextDefault,
    'xs:int#1 in XPath 3.1');
  CheckEqualsStr('arg', Sig.Params[0].Name, 'xs:int#1 in XPath 3.1: the name');
  Check(not LandrixXmlXPathFindSignature(xfnXsInt, 0, xppSaxon, Sig), 'no xs:int#0 in XPath 3.1');
  Check(LandrixXmlXPathBuiltinExists(LandrixXmlXPathSchemaNamespace, U('int'), 0, xppXPath40), 'xs:int#0 exists');
  Check(not LandrixXmlXPathBuiltinExists(LandrixXmlXPathSchemaNamespace, U('int'), 0, xppSaxon),
    'xs:int#0 does not exist in XPath 3.1');
  { every form of XPath 3.1 is one of 4.0, its names are given and differ }
  for Id := Low(TLandrixXmlXPathFunctionId) to High(TLandrixXmlXPathFunctionId) do
    for A := 0 to 6 do
      if LandrixXmlXPathFindSignature(Id, A, xppSaxon, Sig) then
      begin
        Check(LandrixXmlXPathFindSignature(Id, A, xppXPath40, Sig), LandrixXmlXPathFunctionName(Id) + '#' +
          IntToStr(A));
        for I := 0 to Integer(Length(Sig.Params)) - 1 do
        begin
          Check(Sig.Params[I].Name <> '', LandrixXmlXPathFunctionName(Id) + ': a parameter name');
          for B := 0 to I - 1 do
            Check((Sig.Params[I].Name <> Sig.Params[B].Name) or Sig.Variadic, LandrixXmlXPathFunctionName(Id) +
              ': two parameters ' + Sig.Params[I].Name);
        end;
      end;
end;

{ let, for, some and every with a type: the coercion rules }
procedure TestCoercion;
begin
  CheckCases([
    { untyped values are cast, nodes and arrays atomized }
    'string-join(let $x as xs:integer* := /r/* return $x ! string(. + 1), " ")', '2 21 4',
    'string(let $x as xs:integer* := [1, [2, 3]] return sum($x))', '6',
    'let $x as xs:integer := /r return $x', '1203',
    'let $x as xs:date := /r/a return $x', 'error FORG0001',
    { between the primitive numeric types, both ways }
    'let $x as xs:double := 1.5 return $x instance of xs:double', 'true',
    'let $x as xs:decimal := 1.5e0 return $x instance of xs:decimal', 'true',
    'let $x as xs:float := 2 return $x instance of xs:float', 'true',
    { strings and URIs, the two binary types }
    'let $x as xs:string := xs:anyURI("u") return $x instance of xs:string', 'true',
    'let $x as xs:anyURI := "u" return $x instance of xs:anyURI', 'true',
    'let $x as xs:base64Binary := xs:hexBinary("00") return string($x)', 'AA==',
    { a derived type, if the value is one of it }
    'let $x as xs:unsignedByte := 200 return $x instance of xs:unsignedByte', 'true',
    'let $x as xs:integer := 3.0 return $x instance of xs:integer', 'true',
    'let $x as xs:unsignedByte := 300 return $x', 'error XPTY0004',
    'let $x as xs:integer := 3.5 return $x', 'error XPTY0004',
    'let $x as xs:integer := 3e0 return $x', 'error XPTY0004',
    'let $x as xs:NCName := "a" return $x instance of xs:NCName', 'true',
    'let $x as xs:NCName := "a b" return $x', 'error XPTY0004',
    'let $x as xs:dayTimeDuration := xs:duration("P1D") return string($x)', 'P1D',
    'let $x as xs:dayTimeDuration := xs:duration("P1Y") return string($x)', 'error XPTY0004',
    'let $x as xs:integer := "1" return $x', 'error XPTY0004',
    'let $x as xs:QName := /r/a return 1', '1',
    'let $x as xs:QName := /r/a return $x', 'error XPTY0117',
    { an instance keeps its type }
    'let $x as xs:decimal := xs:int(1) return $x instance of xs:int', 'true',
    { the number of items }
    'let $x as xs:integer := () return $x', 'error XPTY0004',
    'let $x as xs:integer? := (1, 2) return $x', 'error XPTY0004',
    'let $x as empty-sequence() := 1 return $x', 'error XPTY0004',
    'let $x as node() := 1 return $x', 'error XPTY0004',
    { arrays and maps member by member }
    'let $x as array(xs:double) := [1, 2] return $x(1) instance of xs:double', 'true',
    'let $x as array(xs:integer) := ["a"] return $x(1)', 'error XPTY0004',
    'let $x as map(xs:string, xs:double*) := map { xs:anyURI("k"): (1, 2) } return ' +
      'string(map:keys($x) instance of xs:string and $x?k instance of xs:double+)', 'true',
    'let $x as map(xs:float, item()) := map { 1.1: 1, 1.10000000001: 2 } return map:size($x)', 'error XPTY0004',
    { functions: one with fewer parameters ignores the rest }
    'let $f as function(xs:integer, xs:integer) as xs:double := function($a) { $a } return ' +
      '$f(4, 5) instance of xs:double', 'true',
    'let $f as function(xs:integer) as item() := function($a, $b) { $a } return $f(4)', 'error XPTY0004',
    'apply(upper-case#1, ["a", "b"])', 'A',
    'apply(contains#2, ["a"])', 'error FOAP0001',
    { each item by itself; an unused variable of a loop is converted too }
    'string-join(for $x as xs:integer in /r/*, $y as xs:double in ($x, 1) return string($x * $y), " ")',
      '1 1 400 20 9 3',
    'string(some $x as xs:integer in /r/* satisfies $x eq 20)', 'true',
    'string(every $x as xs:integer in /r/*, $y in $x satisfies $y gt 1)', 'false',
    'string(some $x as xs:integer in "a" satisfies true())', 'error XPTY0004',
    'for $x as xs:integer in (/r) return $x', '1203']);
end;

{ (A | B) and enum("a", "b") }
procedure TestChoiceEnum;
begin
  CheckCases([
    'string-join((1, "a", 1.5) ! string(. instance of (xs:integer | xs:string)), " ")', 'true true false',
    '(1, "a") instance of (xs:integer | xs:string)+', 'true',
    '/r/a instance of (element(a) | element(b))', 'true',
    '"a" instance of enum("a", "b")', 'true',
    '"c" instance of enum("a", "b")', 'false',
    'xs:untypedAtomic("a") instance of enum("a")', 'false',
    { the alternative it matches, else the first it converts to }
    'let $x as (xs:string | xs:double) := 1 return $x instance of xs:double', 'true',
    'let $x as (xs:integer | xs:date) := xs:untypedAtomic("2026-12-16") return $x instance of xs:date', 'true',
    'let $x as (xs:integer | xs:date) := "a" return $x', 'error XPTY0004',
    'let $x as enum("a", "b") := xs:untypedAtomic("b") return $x instance of xs:string', 'true',
    'let $x as enum("a", "b") := "c" return $x', 'error XPTY0004',
    { cast }
    '"2" cast as (xs:integer | xs:string) instance of xs:integer', 'true',
    '"x" cast as (xs:integer | xs:string) instance of xs:string', 'true',
    '"x" cast as (xs:integer | xs:date)', 'error FORG0001',
    '"x" castable as (xs:integer | xs:date)', 'false',
    '"a" cast as enum("a", "b")', 'a',
    '"c" castable as enum("a", "b")', 'false',
    '() castable as enum("a")?', 'true',
    '() cast as enum("a")', 'error XPTY0004',
    '1 cast as (element() | xs:integer)', 'error XPST0080',
    { subtypes, read from the types of functions }
    'function($x as item()) as enum("a") { "a" } instance of function(item()) as xs:string', 'true',
    'function($x as item()) as xs:string { "a" } instance of function(item()) as enum("a")', 'false',
    'function($x as item()) as xs:int { 1 } instance of function(item()) as (xs:string | xs:integer)', 'true',
    'function($x as item()) as (xs:int | xs:string) { 1 } instance of function(item()) as xs:anyAtomicType', 'true',
    { the type of a parameter has to be the same }
    'function($x as item()) { 1 } instance of function(xs:integer) as item()*', 'false',
    'function($x as xs:integer) { 1 } instance of function(xs:integer) as item()*', 'true',
    { keys of maps }
    'map { "a": 1 } instance of map(enum("a", "b"), xs:integer)', 'true',
    'map { "a": 1, 2: 2 } instance of map((xs:string | xs:integer), xs:integer)', 'true',
    'map { "c": 1 } instance of map(enum("a", "b"), xs:integer)', 'false']);
end;

{ Built-in functions with the parameter types of F&O 4.0 }
procedure TestParameterTypes;
begin
  CheckCases([
    'string(string-length(1234))', '4',
    'normalize-space(xs:date("2026-12-16"))', '2026-12-16',
    'concat(("a", "b"), 1, ())', 'ab1',
    'string-join(remove(("a", "b", "c", "d"), (2, 4, 9)), "")', 'ac',
    'string-join(remove(("a", "b"), ()), "")', 'ab',
    'string(array:size(array:subarray([1, 2, 3], 2, ())))', '2',
    '["a", "b"](2.0)', 'b',
    '["a", "b"](1.5)', 'error XPTY0004',
    { a callback gets the position too, if it takes it }
    'string-join(for-each(("a", "b"), function($x, $p) { $x || $p }), " ")', 'a1 b2',
    'string-join(for-each(("a", "b"), upper-case#1), " ")', 'A B',
    'string-join(filter(("a", "b", "c"), function($x, $p) { $p ne 2 }), " ")', 'a c',
    'string-join(filter(("a", "b"), function($x) { () }), " ")', '',
    'string-join(for-each-pair(("a", "b"), ("c", "d"), function($x, $y, $p) { $x || $y || $p }), " ")', 'ac1 bd2',
    'string-join(map:for-each(map { "k": "v" }, function($k, $v, $p) { $k || $v || $p }), " ")', 'kv1',
    'string-join(array:for-each(["a", "b"], function($x, $p) { $x || $p })?*, " ")', 'a1 b2',
    'string-join(array:filter(["a", "b"], function($x, $p) { $p eq 2 })?*, " ")', 'b',
    'string-join(array:for-each-pair(["a"], ["b"], function($x, $y, $p) { $x || $y || $p })?*, " ")', 'ab1',
    { all parameters open: the function itself }
    'let $f := function($x) { $x } return function-arity($f(?)) = 1 and string($f(?)(3)) = "3"', 'true',
    'local-name-from-QName(function-name(let $f := count#1 return $f(?)))', 'count']);
  { XPath 1.0 compatibility mode: arithmetic gives xs:double }
  CheckEqualsStr('b', Run('string(remove(("a", "b"), /r/a))', xppXPath40, '', True), 'remove, compatible, a node');
  CheckEqualsStr('error XPTY0004', Run('remove(("a", "b"), 1 + 0)', xppXPath40, '', True),
    'remove, compatible, xs:double');
end;

{ Maps without "map", fn, focus functions and the context value }
procedure TestShortForms;
begin
  CheckCases([
    '{ "a": 1, "b": 2 }?b', '2',
    'string(map:size({}))', '0',
    'string-join(map:keys({ { "a": 1 }, "b": 2, ({ "c": 3 }, { "d": 4 }) }), " ")', 'a b c d',
    'string(map:size({ (), if (/r/x) { { "x": 1 } } }))', '0',
    '{ { "a": 1 }, "a": 2 }', 'error XQDY0137',
    '{ 1 }', 'error XPTY0004',
    '{ (): 1 }', 'error XPTY0004',
    '{ "a": { "b": 3 } }?a?b', '3',
    'fn($x) { $x + 1 }(2)', '3',
    'fn($x as xs:integer) as xs:string { $x }(2)', 'error XPTY0004',
    'fn($x) { 1 } instance of fn(*)', 'true',
    'contains#2 instance of fn($a as xs:string?, $b as xs:string?) as xs:boolean', 'true',
    'contains#2 instance of fn($a as xs:string?, $a as xs:string?) as xs:boolean', 'error XQST0039',
    { the argument is the context value, position and size are 1 }
    'fn { . + 1 }(2)', '3',
    'function { string-join(., "-") }(("a", "b"))', 'a-b',
    'fn { count(.) }(())', '0',
    'fn { string() }(/r/a)', '1',
    'fn { "[" || string() || "]" }(())', '[]',
    'fn { string-length() }(())', '0',
    'fn { "[" || normalize-space() || "]" }(())', '[]',
    'fn { string-length() }(("abc", "d"))', 'error XPTY0004',
    'fn { position() || "/" || last() }((7, 8, 9))', '1/1',
    'string(fn { a + c }(/r))', '4',
    'string-join(fn { ../name() }(/r/*), " ")', 'r',
    'string(count(fn { /r }(/r/*)))', '1',
    'string-join(fn { following-sibling::* }((/r/b, /r/a)), " ")', '20 3',
    'fn { a }(())', '',
    'fn { a }((/r, 1))', 'error XPTY0004',
    'fn { a }(1)', 'error XPTY0004',
    'fn { / }(1)', 'error XPTY0004',
    'fn { 1 }()', 'error XPTY0004',
    'string(empty(fn { }(1)))', 'true',
    'string-join(let $y := 5 return for-each(1 to 3, fn { . * $y }), " ")', '5 10 15',
    'string-join(sort(("bb", "a", "ccc"), (), fn { -string-length(.) }), " ")', 'ccc bb a',
    'string(fn { fn { . + 1 }(. * 2) }(5))', '11',
    'fn { string#0 }(())()', '',
    { without a focus: absent, not empty }
    'fn() { . }()', 'error XPDY0002',
    { a call of several functions, or of none }
    'string-join((upper-case#1, lower-case#1)("aB"), " ")', 'AB ab',
    '()("a")', '',
    'string-join((contains#2, starts-with#2)(?, "b") ! string(.("ab")), " ")', 'true false',
    '(abs#1, 1)(2)', 'error XPTY0004',
    { the arrow with a function that is no name or variable }
    '(1, 2, 3) => fn { sum(.) }()', '6',
    '4 => fn($x, $y) { $x + $y }(3)', '7',
    '"b" => { "a": 1, "b": 2 }()', '2',
    '"b" => map { "a": 1, "b": 2 }()', '2',
    '2 => [5, 6]()', '6',
    '"a" => upper-case#1()', 'A',
    '"a" => *()', 'error XPST0003',
    { lookups with any literal, a variable and "." }
    '{ "a b": 1 }?"a b"', '1',
    'let $k := "a" return { "a": 2 }?$k', '2',
    '("a", "b") ! { "a": 3, "b": 4 }?. => string-join(" ")', '3 4',
    'string-join(("a", "b") ! string({ "a": 3, "b": 4 }?.), " ")', '3 4',
    '{ 1.5: "x" }?1.5', 'x',
    { a prefix in a braced name has no meaning }
    'let $Q{urn:v}p:x := 1 return $Q{urn:v}x', '1',
    { if with braces }
    'if (1 = 1) { "yes" }', 'yes',
    'if (1 = 2) { "yes" }', '',
    'if (1 = 2) { "yes" } else "no"', 'error XPST0003',
    'string(empty(if (1 = 1) { }))', 'true']);
end;

{ The forms of for and let }
procedure TestForLet;
begin
  CheckCases([
    'string-join(for member $m in ([1, (2, 3)], [()]) return string(count($m)), " ")', '1 2 0',
    'string-join(for member $m at $i in ([1, 2], [3]) return string($m * 10 + $i), " ")', '11 22 33',
    'for member $m in 1 return $m', 'error XPTY0141',
    'string-join(for key $k in { "a": 1, "b": 2 } return $k, " ")', 'a b',
    'string-join(for value $v in { "a": (1, 2), "b": 3 } return string(count($v)), " ")', '2 1',
    'string-join(for key $k value $v at $i in ({ "a": 1 }, { "a": 2 }) return $k || $v || $i, " ")', 'a11 a22',
    'for key $k in [] return $k', 'error XPTY0141',
    'for key $k value $k in {} return $k', 'error XQST0089',
    'for $x at $x in 1 return $x', 'error XQST0089',
    'string-join(for $x at $i in ("a", "b") return $x || $i, " ")', 'a1 b2',
    'string-join(for $x at $i in ("a", "b"), $y in (1, 2) return $x || $i || $y, " ")', 'a11 a12 b21 b22',
    'string-join(for $y in (1, 2), $x at $i in ("a", "b") return $x || $i || $y, " ")', 'a11 b21 a12 b22',
    { types }
    'string-join(for $x as xs:integer at $i in /r/* return string($x + $i), " ")', '2 22 6',
    'string-join(for key $k as xs:string value $v as xs:integer in { "a": /r/a } return $k || ($v + 1), " ")', 'a2',
    'for member $m as xs:integer in [(1, 2)] return 1', 'error XPTY0004',
    { without return between them }
    'string-join(for $x in (1, 2) for $y in (3, 4) return string($x * $y), " ")', '3 4 6 8',
    'string-join(for $x in (1, 2) let $y := $x + 1 for member $m in [$y] return string($m), " ")', '2 3',
    'let $a := 1 let $b := $a + 1 return $a + $b', '3',
    { a name step is still one }
    'string(count(for/let))', '0',
    'string(count(/r/for))', '0',
    { a value taken apart }
    'let $($a, $b, $c) := (1, 2, 3, 4) return $a || $b || count($c)', '122',
    'let $($a, $b) := 1 return $a || count($b)', '10',
    'let $($a, $b as xs:integer) := (1, "x") return $b', 'error XPTY0004',
    'let $($a, $b) as xs:string* := /r/* return ($a instance of xs:string) and count($b) = 2', 'true',
    'let $[$a, $b] := [1, (2, 3)] return $a + count($b)', '3',
    'let $[$a, $b] := [1] return $b', 'error FOAY0001',
    'let $[$a] := 1 return $a', 'error XPTY0004',
    'let ${$a, $b as xs:double} := { "a": 1, "b": 2 } return $b instance of xs:double', 'true',
    'let ${$a, $z} := { "a": 1 }, $y := 5 return $a || count($z) || $y', '105',
    'let $($_, $_, $x) := (1, 2, 3) return $x', '3']);
end;

{ The sign of XPath 4.0 for "*" (Last $97) or div (Last $B7) }
function Sign(Last: Byte): string;
var
  S: TLandrixXmlUtf8;
begin
  S := '';
  SetLength(S, 2);
  S[1] := AnsiChar($C3);
  S[2] := AnsiChar(Last);
  Result := LandrixXmlUtf8ToString(S);
end;

procedure TestOperators;
var
  Times, Divided: string;
begin
  CheckCases([
    { the pipeline: the whole value is the context value }
    '(1, 2, 3) -> sum(.)', '6',
    '"a b c" -> tokenize(.) -> count(.) -> concat("n=", .)', 'n=3',
    '(1, 2) -> (position() || last())', '11',
    'string(count(() -> (1, 2)))', '2',
    '/r -> string(a + b)', '21',
    '"5" -> . cast as xs:integer', '5',
    { it binds tighter than the minus sign }
    '3 - 1 -> string(.)', 'error XPTY0004',
    { the mapping arrow: a call for each item }
    'string-join((1, 2, 3) =!> string(), " ")', '1 2 3',
    'string-join(("a", "b") =!> concat("x") => reverse(), " ")', 'bx ax',
    'string-join((1, 4) =!> fn { . + 1 }() =!> string(), " ")', '2 5',
    'string-join(let $f := upper-case#1 return ("a", "b") =!> $f(), " ")', 'A B',
    'string-join(((1, 2) =!> (abs#1, fn($x) { $x * 10 })()) ! string(.), " ")', '1 10 2 20',
    'string(count(() =!> string()))', '0',
    'string-join(((1, 2) =!> concat(?, "x")) ! .("y"), " ")', '1yx 2yx',
    { the method call }
    '{ "x": 3, "f": fn($m, $n) { $m?x * $n } } =?> f(2)', '6',
    'string-join(({ "x": 1, "f": fn { ?x } }, { "x": 2, "f": fn { ?x } }) =?> f() ! string(.), " ")', '1 2',
    'let $l := { "f": fn($m, $i) { if ($i = 0) then 1 else $i * $m =?> f($i - 1) } } return $l =?> f(5)', '120',
    '1 =?> f()', 'error XPTY0004',
    '{ "f": 1 } =?> f()', 'error XPTY0004',
    '{ "f": fn($m, $n) { 1 } } =?> f(?)', 'error XPST0003',
    { otherwise }
    '() otherwise 2', '2',
    '1 otherwise error()', '1',
    '() otherwise () otherwise 3', '3',
    'string-join((/r/x otherwise /r/*) ! name(), "")', 'abc',
    'string(3 = () otherwise 1 + 2)', 'true',
    '"a" || () otherwise "b" || "c"', 'a',
    'string((1 to 3) ! (.[. > 2] otherwise 0) => sum())', '3',
    'let $x := 5 return () otherwise (fn { . + $x }(1))', '6',
    { node comparisons }
    '/r/a is-not /r/b', 'true',
    '/r/a is-not /r/a', 'false',
    '/r/a precedes /r/b', 'true',
    '/r/a follows /r/b', 'false',
    '/r/a precedes-or-is /r/a', 'true',
    '/r/b precedes-or-is /r/a', 'false',
    '/r/b follows-or-is /r/a', 'true',
    '/r/a follows-or-is /r/b', 'false',
    'string(empty(/r/a is-not /r/x))', 'true',
    '1 is-not 2', 'error XPTY0004',
    { coerce as }
    '(/r/a coerce as xs:integer) + 1', '2',
    '(1, 2) coerce as xs:double+ instance of xs:double+', 'true',
    '"a" coerce as xs:integer', 'error XPTY0004']);
  Times := Sign($97);
  Divided := Sign($B7);
  CheckCases([
    '2 ' + Times + ' 3', '6',
    '6' + Divided + '4', '1.5',
    'let $a := 2 return $a' + Times + '$a' + Times + '3', '12',
    '/r/b' + Divided + '/r/a', '20',
    '{ "a": 2 } ! (?a' + Times + '?a)', '4',
    Times, 'error XPST0003']);
end;

procedure TestLiterals;
begin
  CheckCases([
    '0xff', '255',
    '0xFFFF_FFFF', '4294967295',
    '0x7FFF_FFFF_FFFF_FFFF', '9223372036854775807',
    '0x0', '0',
    '0xffff-0xfffe', '1',
    '0b11-1', '2',
    '0b1000_0001', '129',
    '1_000_000', '1000000',
    '1_0.2_5', '10.25',
    '1_0.5e0_1 = 105', 'true',
    '.2_5', '0.25',
    '1_', 'error XPST0003',
    '1._5', 'error XPST0003',
    '0x', 'error XPST0003',
    '0x_1', 'error XPST0003',
    '0x1_', 'error XPST0003',
    '0b12', 'error XPST0003',
    '0xfg', 'error XPST0003',
    '10div 3', 'error XPST0003',
    'abs#0x1', 'error XPST0003',
    { QName literals }
    'local-name-from-QName(#xs:int)', 'int',
    'namespace-uri-from-QName(#xs:int)', 'http://www.w3.org/2001/XMLSchema',
    'string(#xs:int)', 'xs:int',
    'namespace-uri-from-QName(#a)', '',
    'string(#Q{urn:u}p:a)', 'p:a',
    'namespace-uri-from-QName(#Q{urn:u}a)', 'urn:u',
    'string(node-name(/r/a) = #a)', 'true',
    '{ #a: 1, #xs:b: 2 }?#xs:b', '2',
    '#Q{}p:a', 'error XPST0154',
    '#nix:a', 'error XPST0081',
    '# a', 'error XPST0003',
    'error(#Q{http://www.w3.org/2005/xqt-errors}FOER0000)', 'error FOER0000',
    { a function reference is still one }
    'abs#1(-2)', '2']);
end;

procedure TestTemplates;
begin
  CheckCases([
    '`abc`', 'abc',
    'string-length(``)', '0',
    '`a{1 + 1}b`', 'a2b',
    '`{ (1, 2, 3) }`', '1 2 3',
    '`[{()}{ }{(: nothing :)}]`', '[]',
    '`{{x}} ``{ 1 }```', '{x} `1`',
    '`He said: "it''s"`', 'He said: "it''s"',
    '`{ /r/a }-{ /r/* }`', '1-1 20 3',
    '`a{ `b{ "}" }` }c`', 'ab}c',
    '`{ { "a": 5 }?a}`', '5',
    '`(: no comment :)`', '(: no comment :)',
    'let $x := 3 return `{$x}` || `{$x}`', '33',
    '(`a` , `b`)[2]', 'b',
    '`a', 'error XPST0003',
    '`a}`', 'error XPST0003',
    '`a{1`', 'error XPST0003',
    '``[1]', 'error XPST0003',
    '`{ {} }`', 'error FOTY0013']);
end;

procedure TestAxes;
begin
  CheckCases([
    'string-join(/r/b/following-sibling-or-self::* ! name(), "")', 'bc',
    'string-join(/r/b/preceding-sibling-or-self::* ! name(), "")', 'ab',
    'string-join(/r/b/following-or-self::* ! name(), "")', 'bc',
    'string-join(/r/b/preceding-or-self::node() ! name(), "|")', 'a||b',
    { the nearest first in predicates, document order in the result }
    '/r/c/preceding-sibling-or-self::*[1]/name()', 'c',
    '/r/c/preceding-sibling-or-self::*[2]/name()', 'b',
    '/r/c/preceding-or-self::*[last()]/name()', 'a',
    '/r/a/following-or-self::*[1]/name()', 'a',
    '/r/a/following-sibling-or-self::*[position() = 2]/name()', 'b',
    'string-join(/r/*/following-sibling-or-self::* ! name(), "")', 'abc',
    'string-join(/r/*/preceding-or-self::* ! name(), "")', 'abc',
    { from an attribute and from the root }
    'string(count(/r/@*/following-sibling-or-self::node()))', '1',
    'string(count(/r/@*/preceding-sibling-or-self::node()))', '1',
    'string-join(/r/@*/following-or-self::node() ! name(), " ")', 'xml:lang a  b  c ',
    'string(count(//self::node()/preceding-or-self::r))', '1',
    'string(count(/r/namespace::xml/following-or-self::node()[self::element()]))', '3',
    'string(count(/r/namespace::xml/following-or-self::node()[1]))', '1',
    '/r/namespace::xml/following-or-self::node()[2]/name()', 'a',
    '/r/b/namespace::xml/preceding-or-self::node()[last()]/name()', 'a',
    { unions of node tests }
    'string-join(/r/child::(a|c) ! name(), "")', 'ac',
    'string-join(/r/a/following-or-self::(b | text()) ! string(), " ")', '20 20 3',
    'string(count(/r/@(xml:lang|x)))', '1',
    'string(count(/r/@(*:lang)))', '1',
    'string(count(/r/child::(xs:* | *:b)))', '1',
    'string(count(/r/child::(comment() | processing-instruction(p))))', '0',
    'string(count(/r/child::(node()|a)))', '3',
    'string(count(/r/namespace::(xml|x)))', '1',
    '/r/(a|c)[2]/name()', 'c',
    '/r/child::(a', 'error XPST0003',
    'string(count(/r/element(a|b)))', '2',
    'string(count(/r/attribute(xml:*|x)))', '1',
    '/r/a instance of element(b|a)', 'true',
    '/r/c instance of element(b|a, xs:untyped)', 'false',
    '/r/a instance of element(*:a)', 'true',
    '/r/a instance of element(xs:*)', 'false',
    '/r/a instance of element(Q{}*)', 'true',
    '(/) instance of document-node(r)', 'true',
    '(/) instance of document-node(a|b)', 'false',
    '(/) instance of document-node(*)', 'true',
    '(/) instance of document-node(element(a|r))', 'true',
    '/r instance of xnode()', 'true',
    'fn($x as element(a)) { 1 } instance of fn(element(a|b)) as item()*', 'false']);
end;

procedure TestProlog;
begin
  CheckCases([
    'declare namespace p = "urn:p"; namespace-uri-from-QName(#p:a)', 'urn:p',
    'declare namespace u = "urn:other"; namespace-uri-from-QName(#u:a)', 'urn:other',
    'declare default element namespace "urn:p"; string(count(/r))', '0',
    'declare default element namespace "##any"; string(count(/r/child::(a|b)))', '2',
    'declare default element namespace "##any"; /r/a coerce as integer', '1',
    'declare default element namespace "##any"; /r/a instance of element(Q{}a)', 'true',
    'declare default element namespace "##any"; /r/a instance of element(Q{urn}a)', 'false',
    'declare default element namespace ""; declare namespace p = "urn:p"; string(/r/a)', '1',
    'declare namespace xs = ""; xs:int(1)', 'error XPST0081',
    'declare namespace p = "urn:p"; xs:QName("p:a") => namespace-uri-from-QName()', 'urn:p',
    'declare namespace p = "urn:p"; declare namespace p = "urn:q"; 1', 'error XQST0033',
    'declare namespace xml = "urn:p"; 1', 'error XQST0070',
    'declare namespace p = "http://www.w3.org/2000/xmlns/"; 1', 'error XQST0070',
    'declare namespace p = "urn:p" 1', 'error XPST0003',
    'declare namespace p = "urn:p"; declare default element namespace "urn:p"; 1', 'error XPST0003',
    'declare namespace p = "urn:p"; u:f(1)', 'error XPST0017',
    'string(count(declare))', '0',
    'empty-sequence()', 'error XPST0017',
    'enum()', 'error XPST0003']);
end;

{ Comparisons by exact values, an order for every type }
procedure TestComparison;
begin
  CheckCases([
    { numbers of different types by their exact values }
    'string(0.1 = 0.1e0)', 'false',
    'string(0.1 lt 0.1e0)', 'true',
    'string(0.1e0 > 0.1)', 'true',
    'string(0.5 = 0.5e0)', 'true',
    'string(3 = 3e0)', 'true',
    'string(xs:float("0.1") = 0.1e0)', 'false',
    'string(xs:float("0.1") gt 0.1)', 'true',
    'string(9007199254740993 = 9007199254740992e0)', 'false',
    'string(9007199254740993 gt 9007199254740992e0)', 'true',
    'string(-9007199254740993 lt -9007199254740992e0)', 'true',
    'string(5 lt xs:double("INF"))', 'true',
    'string(xs:double("-INF") lt -5.5)', 'true',
    'string(xs:float("INF") = xs:double("INF"))', 'true',
    'string(0 = -0e0)', 'true',
    'string(xs:double("NaN") = 1)', 'false',
    'string(xs:double("NaN") ne 1.5)', 'true',
    'string(1.5 le xs:double("NaN"))', 'false',
    'string((1, 2.5) = (2.5e0, 7))', 'true',
    { untyped values become the type of the other side }
    'string(xs:untypedAtomic("0.1") = 0.1)', 'true',
    'string(0.1e0 = xs:untypedAtomic("0.1"))', 'true',
    'string(xs:untypedAtomic("0.1") = xs:float("0.1"))', 'true',
    'string(/r/b = 20)', 'true',
    'string(count(/r/*[. > 2.5]))', '2',
    'string(xs:untypedAtomic("1e0") = 1)', 'true',
    'string(xs:untypedAtomic("NaN") = 1)', 'false',
    'string(xs:untypedAtomic("one") = 1)', 'error FORG0001',
    'string(xs:untypedAtomic("P1D") = xs:dayTimeDuration("PT24H"))', 'true',
    'string(xs:untypedAtomic("P1Y") = xs:yearMonthDuration("P12M"))', 'true',
    'string(xs:untypedAtomic("1") eq 1)', 'error XPTY0004',
    'string(1 = "1")', 'error XPTY0004',
    { every type has an order }
    'string(xs:hexBinary("6162") = xs:base64Binary("YWI="))', 'true',
    'string(xs:hexBinary("6162") lt xs:base64Binary("YWM="))', 'true',
    'string(xs:hexBinary("61") lt xs:hexBinary("6100"))', 'true',
    'string(xs:duration("P1M") gt xs:dayTimeDuration("P100D"))', 'true',
    'string(xs:duration("P1D") lt xs:duration("P2D"))', 'true',
    'string(xs:gYear("2025") lt xs:gYear("2026"))', 'true',
    'string(xs:gMonthDay("--02-29") lt xs:gMonthDay("--03-01"))', 'true',
    'string(QName("urn:a", "z") lt QName("urn:b", "a"))', 'true',
    'string(QName("urn:a", "p:x") ge QName("urn:a", "q:x"))', 'true',
    'string(false() lt true())', 'true',
    'string(xs:date("2026-01-01") lt xs:dateTime("2026-01-01T00:00:00"))', 'error XPTY0004']);
  CheckEqualsStr('true', Run('string("A" = "a")', xppXPath40, LandrixXmlXPathHtmlAsciiCollation),
    'a general comparison in the default collation');
  CheckEqualsStr('false', Run('string(0.1 eq 0.1e0)', xppXPath40, LandrixXmlXPathHtmlAsciiCollation),
    'numbers beside a default collation');
  CheckEqualsStr('false', Run('string(0.1 = 0.1e0)', xppXPath40, LandrixXmlXPathHtmlAsciiCollation),
    'numbers beside a default collation (general)');
end;

{ The functions that compare and the keys of maps }
procedure TestOrder;
begin
  CheckCases([
    'string(compare(0.1e0, 0.1))', '1',
    'string(compare(0.1, 0.1e0))', '-1',
    'string(compare(2, 2.0))', '0',
    'string(compare(xs:double("NaN"), xs:float("NaN")))', '0',
    'string(compare(xs:double("NaN"), xs:double("-INF")))', '-1',
    'string(compare(-1, xs:double("NaN")))', '1',
    'string(compare(true(), false()))', '1',
    'string(compare(xs:base64Binary("YWI="), xs:hexBinary("6162")))', '0',
    'string(compare("b", xs:anyURI("a")))', '1',
    'string(compare("a", "A", "http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"))',
    '0',
    'string(count(compare((), 1)))', '0',
    'string(compare(1, "1"))', 'error XPTY0004',
    { min and max give one of the values }
    'string(max((1, 2, 1.5e0)) instance of xs:integer)', 'true',
    'string(min((0.1e0, 0.1)) instance of xs:decimal)', 'true',
    'string(max((0.1e0, 0.1)) instance of xs:double)', 'true',
    'string(max((xs:untypedAtomic("3"), 2)) instance of xs:double)', 'true',
    'string(max((xs:duration("P1D"), xs:duration("P1M"))))', 'P1M',
    'string(max((xs:gDay("---03"), xs:gDay("---12"))))', '---12',
    'string(min((3, xs:double("NaN"), 1)))', 'NaN',
    'string(max((1, "a")))', 'error FORG0006',
    'min(("b", "A"), "http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive")', 'A',
    { equal values: transitive, NaN equal to itself }
    'string(count(distinct-values((0.1, 0.1e0, xs:float("0.1"), 0.10))))', '3',
    'string(count(distinct-values((1, 1.0, 1e0, xs:float(1)))))', '1',
    'string(count(distinct-values((xs:double("NaN"), xs:float("NaN")))))', '1',
    'string(count(distinct-values((xs:hexBinary("61"), xs:base64Binary("YQ==")))))', '1',
    'string-join(index-of((1, xs:double("NaN"), 0.1), xs:float("NaN")) ! string())', '2',
    'string(count(index-of((0.1, 0.5), 0.1e0)))', '0',
    'string(deep-equal((1, 0.1), (1e0, 0.1e0)))', 'false',
    'string(deep-equal(xs:hexBinary("61"), xs:base64Binary("YQ==")))', 'true',
    { sorting }
    'string-join(sort((0.1e0, 0.1, xs:double("NaN"), -1)) ! string(), " ")', 'NaN -1 0.1 0.1',
    '(sort((0.1e0, 0.1))[1] instance of xs:decimal) ! string()', 'true',
    'string-join(sort((xs:gYear("2026"), xs:gYear("2025"))) ! string(), " ")', '2025 2026',
    'string-join(sort((xs:QName("map:b"), xs:QName("array:c"))) ! string(), " ")', 'array:c map:b',
    'string-join(array:sort([3, 1.5, 2e0])?* ! string(), " ")', '1.5 2 3',
    'sort((1, "a"))', 'error XPTY0004',
    { keys of maps }
    'string(map:size({ 1: 1, 0.1: 2, 0.1e0: 3 }))', '3',
    'string(map:size({ xs:hexBinary("61"): 1, xs:base64Binary("YQ=="): 2 }))', 'error XQDY0137',
    'string(map:get({ xs:hexBinary("61"): 5 }, xs:base64Binary("YQ==")))', '5',
    'string(map:size(map:put({ xs:hexBinary("61"): 5 }, xs:base64Binary("YQ=="), 6)))', '1',
    'string(map:size(map:put({}, xs:hexBinary("61"), 6) => map:remove(xs:base64Binary("YQ=="))))', '0',
    'string(map:get(map:merge(({ xs:hexBinary("61"): 5 }, { xs:base64Binary("YQ=="): 6 })), xs:hexBinary("61")))',
    '5',
    'string(array:size(map:find([{ xs:hexBinary("61"): 5 }], xs:base64Binary("YQ=="))))', '1',
    'string(map:size({ xs:time("23:00:00-05:00"): 1, xs:time("04:00:00Z"): 2 }))', '2',
    'string(map:size({ xs:time("16:00:00Z"): 1 } => map:put(xs:time("17:00:00+01:00"), 2)))', '1']);
end;

{ The other profiles have none of it }
procedure TestOldProfiles;
var
  P: TLandrixXmlXPathProfile;
begin
  for P := xppXPath20 to xppSaxon do
  begin
    CheckEqualsStr('error XPST0003', Run('substring("landrix", start := 3)', P), 'a keyword argument');
    CheckEqualsStr('error XPST0003', Run('xs:int(value := 3)', P), 'a keyword argument of a constructor');
    CheckEqualsStr('error XPST0017', Run('xs:int()', P), 'a constructor without an argument');
    CheckEqualsStr('error XPST0017', Run('replace("a", "a")', P), 'replace#2');
    CheckEqualsStr('error XPST0017', Run('concat("a")', P), 'concat#1');
  end;
  CheckEqualsStr('error XPST0003', Run('let $x as xs:integer := 1 return $x', xppSaxon), 'let with a type');
  CheckEqualsStr('error XPST0003', Run('1 instance of (xs:integer | xs:string)', xppSaxon), 'a choice');
  CheckEqualsStr('true', Run('function($x as item()) { 1 } instance of function(xs:integer) as item()*', xppSaxon),
    'a wider parameter type');
  CheckEqualsStr('error XPTY0004', Run('for-each(1, function($x, $p) { $p })', xppSaxon), 'a callback with a position');
  CheckEqualsStr('error XPTY0004', Run('string-length(1234)', xppSaxon), 'string-length of a number');
  for P := xppXPath20 to xppSaxon do
  begin
    CheckEqualsStr('error XPST0003', Run('{ "a": 1 }', P), 'a map without "map"');
    CheckEqualsStr('error XPST0003', Run('if (1 = 1) { 1 }', P), 'if with braces');
    CheckEqualsStr('error XPST0003', Run('for $x at $i in 1 return $i', P), 'for with "at"');
    CheckEqualsStr('error XPST0003', Run('for member $x in 1 return $x', P), 'for member');
    CheckEqualsStr('error XPST0003', Run('for $x in 1 for $y in 2 return $y', P), 'for without return');
    CheckEqualsStr('error XPST0003', Run('1 -> string(.)', P), 'the pipeline');
    CheckEqualsStr('error XPST0003', Run('1 =!> string()', P), 'the mapping arrow');
    CheckEqualsStr('error XPST0003', Run('() otherwise 1', P), 'otherwise');
    CheckEqualsStr('error XPST0003', Run('/r/a is-not /r/b', P), 'is-not');
    CheckEqualsStr('error XPST0003', Run('/r/a precedes /r/b', P), 'precedes');
    CheckEqualsStr('error XPST0003', Run('1 coerce as xs:integer', P), 'coerce as');
    CheckEqualsStr('error XPST0003', Run('2 ' + Sign($97) + ' 3', P), 'the multiplication sign');
    CheckEqualsStr('error XPST0003', Run('0xff', P), 'a hexadecimal number');
    CheckEqualsStr('error XPST0003', Run('1_000', P), 'underscores in a number');
    CheckEqualsStr('error XPST0003', Run('string(#xs:int)', P), 'a QName literal');
    CheckEqualsStr('error XPST0003', Run('`a`', P), 'a string template');
    CheckEqualsStr('error XPST0003', Run('/r/a/following-or-self::*', P), 'the axis following-or-self');
    CheckEqualsStr('error XPST0003', Run('/r/child::(a|b)', P), 'a union of node tests');
    CheckEqualsStr('error XPST0003', Run('/r/element(a|b)', P), 'element() with two names');
    CheckEqualsStr('error XPST0003', Run('declare namespace p = "urn:p"; 1', P), 'a declaration');
  end;
  for P := xppXPath20 to xppSaxon do
  begin
    CheckEqualsStr('true', Run('string(0.1 = 0.1e0)', P), 'a decimal and a double');
    CheckEqualsStr('false', Run('string(xs:untypedAtomic("0.1") = 0.1 and 0.1 lt 0.1e0)', P), 'their order');
    CheckEqualsStr('error XPTY0004', Run('string(xs:hexBinary("61") = xs:base64Binary("YQ=="))', P),
      'the binary types');
    CheckEqualsStr('error XPTY0004', Run('string(xs:gYear("2025") lt xs:gYear("2026"))', P), 'the order of years');
    CheckEqualsStr('error XPTY0004', Run('string(compare(1, 2))', P), 'compare() of numbers');
    CheckEqualsStr('true', Run('string(max((1, 1.5e0, 2)) instance of xs:double)', P), 'the type of max()');
    CheckEqualsStr('1', Run('string(count(distinct-values((0.1, 0.1e0))))', P), 'distinct-values()');
    CheckEqualsStr('0', Run('string(count(index-of(xs:double("NaN"), xs:double("NaN"))))', P), 'index-of() NaN');
  end;
  CheckEqualsStr('2', Run('string(map:size(map { xs:hexBinary("61"): 1, xs:base64Binary("YQ=="): 2 }))', xppSaxon),
    'binary keys');
  CheckEqualsStr('error XPTY0020', Run('1 ! a', xppSaxon), 'a step from an atomic value');
  CheckEqualsStr('error XPTY0019', Run('(1, 2)/a', xppSaxon), 'a path from an atomic value');
  CheckEqualsStr('error XPTY0004', Run('()("a")', xppSaxon), 'a call of no function');
  CheckEqualsStr('error XPST0017', Run('xs:int#0', xppSaxon), 'xs:int#0');
  CheckEqualsStr('true', Run('string(empty(function-lookup(xs:QName("xs:int"), 0)))', xppSaxon),
    'function-lookup of xs:int#0');
  CheckEqualsStr('true', Run('string(empty(function-name(substring(?, ?))))', xppSaxon),
    'a partial application has no name');
end;

procedure Register;
begin
  RegisterTest('XPath40.Keywords', TestKeywords);
  RegisterTest('XPath40.KeywordErrors', TestKeywordErrors);
  RegisterTest('XPath40.Defaults', TestDefaults);
  RegisterTest('XPath40.ContextItem', TestContextItem);
  RegisterTest('XPath40.References', TestReferences);
  RegisterTest('XPath40.Placeholders', TestPlaceholders);
  RegisterTest('XPath40.Signatures', TestSignatures);
  RegisterTest('XPath40.Coercion', TestCoercion);
  RegisterTest('XPath40.ChoiceEnum', TestChoiceEnum);
  RegisterTest('XPath40.ParameterTypes', TestParameterTypes);
  RegisterTest('XPath40.ShortForms', TestShortForms);
  RegisterTest('XPath40.ForLet', TestForLet);
  RegisterTest('XPath40.Operators', TestOperators);
  RegisterTest('XPath40.Literals', TestLiterals);
  RegisterTest('XPath40.Templates', TestTemplates);
  RegisterTest('XPath40.Axes', TestAxes);
  RegisterTest('XPath40.Comparison', TestComparison);
  RegisterTest('XPath40.Order', TestOrder);
  RegisterTest('XPath40.Prolog', TestProlog);
  RegisterTest('XPath40.OldProfiles', TestOldProfiles);
end;

end.
