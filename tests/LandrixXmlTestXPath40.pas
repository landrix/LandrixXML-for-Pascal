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
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(X, 0));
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

{ Findings of a review }
procedure TestReviewed;
const
  Html = '''http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive''';
  Compatible: array[0..27] of string = (
    'timezone-from-dateTime(xs:untypedAtomic("2026-12-31T12:00:00+01:00"))', 'PT1H',
    'year-from-dateTime(xs:untypedAtomic("2026-12-31T12:00:00"))', '2026',
    'concat(/r/*, "-")', '1-',
    'replace("100 USD", "USD", /r/a)', '100 1',
    'name(parse-xml(xs:untypedAtomic("<a/>"))/*)', 'a',
    'upper-case(/r/*)', '1',
    'string-length(//none)', '0',
    { no string is a position, as elsewhere in 4.0 }
    'substring("abcd", "2")', 'error XPTY0004',
    'round(/r/*)', '1',
    'sum(/r/*)', '24',
    'count(/r/*)', '3',
    'normalize-space(12)', '12',
    'contains("abc", //none)', 'true',
    'string-join(("a", "b"), 1)', 'a1b');
var
  I: Integer;
begin
  CheckCases([
    '. instance of document-node(element)', 'false',
    '. instance of document-node(element|r)', 'true',
    '. instance of document-node(element(r))', 'true',
    '. instance of document-node(schema-element)', 'false',
    'generate(0, fn { . + 2 })[0 to 4]', '0 2 4 6',
    'generate(0, fn { . + 2 })[-3 to 1]', '0',
    'string(count(generate(0, fn { . + 2 })[-3 to 0]))', '0',
    { the order is that of the lower-case letters, "_" before them }
    'compare("_", "a", ' + Html + ')', '-1',
    'compare("_", "A", ' + Html + ')', '-1',
    'compare("B", "a", ' + Html + ')', '1',
    'compare("LX", "lx", ' + Html + ')', '0',
    'array:members([1, (), 3])', '1 3',
    'let $json := parse-json(''{"labels":{"DE":"Deutschland"}}''), $lookup := ($json/labels)(?) ' +
      'return $lookup("DE")', 'Deutschland',
    'data(parse-json("[1, [2, 3], 4]")/*)', '1 2 3 4',
    'substring("12345", 2, ())', '2345',
    { ordered="false" holds for the members and values too }
    'deep-equal([(1, 2)], [(2, 1)], { "ordered": false() })', 'true',
    'deep-equal([(1, 2)], [(2, 1)])', 'false',
    'deep-equal({ "a": (1, 2) }, { "a": (2, 1) }, { "ordered": false() })', 'true',
    { use-last: the entry has the place of the last one }
    'string-join(map:keys(parse-json(''{"a":1,"b":2,"a":3}'', { "duplicates": "use-last" })), " ")', 'b a',
    { a map is a function of its key, here of the two values }
    'map:merge(({ "k": 1 }, { "k": 2 }), { "duplicates": fn($a, $b) { $a + $b } })?k', '3',
    'parse-json("[[1, 2], [3]]")/* ! (. cast as array(xs:string)) ! string(array:size(.))', '2 1',
    'format-number(xs:float("0.165"), "0%")', '16%',
    'format-number(xs:float("0.025"), "0%")', '2%',
    'format-number(0.145e0, "0%")', '14%']);
  CheckEqualsStr('16% 2%', Run('string-join((format-number(xs:float("0.165"), "0%"), ' +
    'format-number(xs:float("0.025"), "0%")), " ")', xppXPath31), 'percent of an xs:float');
  CheckEqualsStr('1', Run('compare("_", "a", ' + Html + ')', xppXPath31), 'XPath 3.1 as Saxon');
  { XPath 1.0 compatibility mode: the arguments are converted there too }
  for I := 0 to High(Compatible) div 2 do
    CheckEqualsStr(Compatible[2 * I + 1], Run(Compatible[2 * I], xppXPath40, '', True),
      Compatible[2 * I] + ' (compatible)');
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
    'round#4', 'error XPST0017',
    'string(empty(function-lookup(xs:QName("fn:round"), 4)))', 'true']);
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
  Check(LandrixXmlXPathFindSignature(xfnXsInt, 1, xppXPath31, Sig) and not Sig.Params[0].ContextDefault,
    'xs:int#1 in XPath 3.1');
  CheckEqualsStr('arg', Sig.Params[0].Name, 'xs:int#1 in XPath 3.1: the name');
  Check(not LandrixXmlXPathFindSignature(xfnXsInt, 0, xppXPath31, Sig), 'no xs:int#0 in XPath 3.1');
  Check(LandrixXmlXPathBuiltinExists(LandrixXmlXPathSchemaNamespace, U('int'), 0, xppXPath40), 'xs:int#0 exists');
  Check(not LandrixXmlXPathBuiltinExists(LandrixXmlXPathSchemaNamespace, U('int'), 0, xppXPath31),
    'xs:int#0 does not exist in XPath 3.1');
  { every form of XPath 3.1 is one of 4.0, its names are given and differ }
  for Id := Low(TLandrixXmlXPathFunctionId) to High(TLandrixXmlXPathFunctionId) do
    for A := 0 to 6 do
      if LandrixXmlXPathFindSignature(Id, A, xppXPath31, Sig) then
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
  { fn:replace takes a function in XPath 4.0 only }
  Check(LandrixXmlXPathFindSignature(xfnReplace, 3, xppXPath40, Sig) and (xfpHigherOrder in Sig.Properties),
    'replace#3 is higher order');
  Check(LandrixXmlXPathFindSignature(xfnReplace, 3, xppXPath31, Sig) and not (xfpHigherOrder in Sig.Properties),
    'replace#3 of XPath 3.1 is not');
  CheckEqualsStr('true true true false', Run('string-join((fn:error#0 instance of fn() as xs:error, ' +
    'fn:error#1 instance of fn(xs:QName?) as xs:integer, fn:error#0 instance of fn() as empty-sequence(), ' +
    'fn:true#0 instance of fn() as xs:error), " ")', xppXPath40), 'the type of fn:error is within every type');
  CheckEqualsStr('false', Run('string(error#0 instance of function() as xs:integer)', xppXPath31), 'not in XPath 3.1');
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

{ The functions of XPath 4.0 only: sequences }
procedure TestNewSequences;
begin
  CheckCases([
    'string-join(identity((1, 2)) ! string(), " ")', '1 2',
    'string(count(identity(())))', '0',
    'string(count(void((1, 2))))', '0',
    'string(count(void()))', '0',
    'foot(("a", "b", "c"))', 'c',
    'string(count(foot(())))', '0',
    'string-join(trunk(("a", "b", "c")), " ")', 'a b',
    'string(count((trunk("a"), trunk(()))))', '0',
    { items-at: any order, repeated, others ignored }
    'string-join(items-at(("a", "b", "c"), (3, 1, 3, 0, 4, -1)), " ")', 'c a c',
    'string(count(items-at(("a", "b"), 99999999999999999999)))', '0',
    'string(count((items-at((), 1), items-at("a", ()))))', '0',
    'items-at("a", "1")', 'error XPTY0004',
    { slice }
    'string-join(slice(("a", "b", "c", "d", "e"), 2, 4), "")', 'bcd',
    'string-join(slice(("a", "b", "c", "d", "e"), start := 2), "")', 'bcde',
    'string-join(slice(("a", "b", "c", "d", "e"), end := 2), "")', 'ab',
    'string-join(slice(("a", "b", "c", "d", "e"), -2), "")', 'de',
    'string-join(slice(("a", "b", "c", "d", "e"), 2, -2), "")', 'bcd',
    'string-join(slice(("a", "b", "c", "d", "e"), 4, 2), "")', 'dcb',
    'string-join(slice(("a", "b", "c", "d", "e"), step := -1), "")', 'edcba',
    'string-join(slice(("a", "b", "c", "d", "e"), 2, 5, 2), "")', 'bd',
    'string-join(slice(("a", "b", "c", "d", "e"), 5, 1, -2), "")', 'eca',
    'string-join(slice(("a", "b", "c", "d", "e"), -8, (), 3), "")', 'ad',
    'string-join(slice(("a", "b", "c", "d", "e"), 1, 5, -1), "")', '',
    'string-join(slice(("a", "b", "c", "d", "e"), 1, 99999999999999999999, 99999999999999999999), "")', 'a',
    'string-join(slice(("a", "b", "c"), 9223372036854775807, -9223372036854775807 - 1, -2), "")', 'ca',
    'string-join(slice(("a", "b", "c"), (), (), ()), "")', 'abc',
    'string(count(slice((), 1, 2)))', '0',
    'slice(("a", "b"), 1.5)', 'error XPTY0004',
    { replicate and insert-separator }
    'string-join(replicate(("a", "b"), 3), "")', 'ababab',
    'string(count((replicate("a", 0), replicate((), 5), replicate((), 99999999999999999999))))', '0',
    'replicate("a", -1)', 'error XPTY0004',
    'replicate(("a", "b"), 9000000)', 'error FOAR0002',
    'string-join(insert-separator(("a", "b", "c"), ("-", "+")), "")', 'a-+b-+c',
    'string-join(insert-separator("a", "-"), "")', 'a',
    'string(count(insert-separator((), "-")))', '0',
    'string-join(insert-separator(("a", "b"), ()), "")', 'ab']);
end;

{ The functions of XPath 4.0 only: atomic values and strings }
procedure TestNewValues;
const
  NoCase = '"http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"';
begin
  CheckCases([
    'string-join(characters("a b"), "|")', 'a| |b',
    'string(count((characters(""), characters(()))))', '0',
    'string-join(characters(codepoints-to-string((97, 128512, 233))) ! string(string-to-codepoints(.)), " ")',
    '97 128512 233',
    'characters(1)', 'error XPTY0004',
    'characters(("a", "b"))', 'error XPTY0004',
    'string-join((xs:double("NaN"), xs:float("NaN"), 1, "NaN", 1e0) ! string(is-NaN(.)), " ")',
    'true true false false false',
    'is-NaN(())', 'error XPTY0004',
    'string(atomic-equal(1, 1.0e0))', 'true',
    'string(atomic-equal(0.1, 0.1e0))', 'false',
    'string(atomic-equal(1, "1"))', 'false',
    'string(atomic-equal(xs:double("NaN"), xs:float("NaN")))', 'true',
    'string(atomic-equal(xs:hexBinary("61"), xs:base64Binary("YQ==")))', 'true',
    'string(atomic-equal(xs:date("2026-01-01"), xs:date("2026-01-01Z")))', 'false',
    'atomic-equal(1, ())', 'error XPTY0004',
    { equal as for distinct-values }
    'string(all-equal((1, 1.0, 1e0)))', 'true',
    'string(all-equal((1, 2, 1)))', 'false',
    'string(all-equal(()) and all-equal("a"))', 'true',
    'string(all-equal(("a", "A")))', 'false',
    'string(all-equal(("a", "A"), ' + NoCase + '))', 'true',
    'string(all-equal((xs:date("2026-01-01"), xs:date("2026-01-01Z"))))', 'true',
    'all-equal(("a", "A"), "urn:none")', 'error FOCH0002',
    'string(all-different((1, 2, "1")))', 'true',
    'string(all-different((1, 2, 1.0)))', 'false',
    'string(all-different(()))', 'true',
    'string(all-different(/r/*, ()))', 'true',
    'string(all-different(("a", "A"), ' + NoCase + '))', 'false',
    'string-join(duplicate-values((1, 2, 3, 2, 1, 2)) ! string(), " ")', '2 1',
    'string-join(duplicate-values(("a", "B", "A", "b", "a"), ' + NoCase + '), " ")', 'A b',
    'string(count((duplicate-values(()), duplicate-values((1, 2)))))', '0',
    'duplicate-values({ "a": 1 })', 'error FOTY0013',
    { the last occurrence }
    'substring-before-last("a/b/c", "/")', 'a/b',
    'substring-after-last("a/b/c", "/")', 'c',
    'substring-before-last("aaa", "aa")', 'a',
    'substring-after-last("aaa", "aa")', '',
    'substring-before-last("abc", "x") || substring-after-last("abc", "x")', '',
    'substring-before-last("abc", "")', 'abc',
    'substring-after-last("abc", "")', '',
    'substring-before-last((), "a") || substring-after-last("a", ()) || "."', '.',
    'substring-before-last("aXbxc", "X", ' + NoCase + ')', 'aXb',
    'substring-after-last("aXbxc", "X")', 'bxc',
    'substring-before-last("a", "a", "urn:none")', 'error FOCH0002',
    'string-join(index-of-substring("abcabcab", "ab") ! string(), " ")', '1 4 7',
    'string-join(index-of-substring("aaaa", "aa") ! string(), " ")', '1 2 3',
    'string-join(index-of-substring("abaabaaabaab", "abaab") ! string(), " ")', '1 8',
    'string-join(index-of-substring(codepoints-to-string((128512, 97, 233, 97)), "a") ! string(), " ")', '2 4',
    'string-join(index-of-substring("ab", "") ! string(), " ")', '1 2 3',
    'string-join(index-of-substring((), ()) ! string(), " ")', '1',
    'string(count((index-of-substring("ab", "abc"), index-of-substring("ab", "x"))))', '0',
    'index-of-substring(("a", "b"), "a")', 'error XPTY0004']);
  CheckEqualsStr('aXb true A', Run('substring-before-last("aXbxc", "X") || " " || all-equal(("a", "A")) || " " || ' +
    'duplicate-values(("a", "A"))', xppXPath40, LandrixXmlXPathHtmlAsciiCollation),
    'the default collation of the static context');
end;

{ The functions of XPath 4.0 only that call a function }
procedure TestNewCallbacks;
begin
  CheckCases([
    'string-join(index-where((5, 1, 7), fn { . > 4 }) ! string(), " ")', '1 3',
    'string-join(index-where((5, 1, 7), fn($x, $p) { $p > 1 }) ! string(), " ")', '2 3',
    'string(count((index-where((), fn { true() }), index-where(1, fn { () }))))', '0',
    'index-where(1, fn { 1 })', 'error XPTY0004',
    'string-join(take-while((5, 6, 1, 7), fn { . > 4 }) ! string(), " ")', '5 6',
    'string-join(take-while(("a", "b", "c"), fn($x, $p) { $p < 3 }), " ")', 'a b',
    'string(count((take-while((), fn { true() }), take-while(1, fn { () }))))', '0',
    'string-join(drop-while((5, 6, 1, 7), fn { . > 4 }) ! string(), " ")', '1 7',
    'string(count((drop-while((), fn { true() }), drop-while((1, 2), fn { true() }))))', '0',
    'drop-while(1, true#0)', '',
    'string(some((1, 2), fn { . = 2 }))', 'true',
    'string(some((1, 2), fn { . = 3 }))', 'false',
    'string(some(()))', 'false',
    'string(some((0, 1)) and not(some((0, "", false()))))', 'true',
    'string(some((1, 0), fn { 1 div . = 1 }))', 'true',
    'string(every((1, 2), fn { . > 0 }))', 'true',
    'string(every((1, 2), fn($x, $p) { $p = 1 }))', 'false',
    'string(every(()) and every((1, "a"), ()) and not(every((1, 0))))', 'true',
    'every(xs:date("2026-01-01"))', 'error FORG0006',
    { highest and lowest: every item with that key }
    'string-join(highest((3, 1, 3.0)) ! string(), " ")', '3 3',
    'string-join(highest(("a", "ccc", "bbb"), key := string-length#1), " ")', 'ccc bbb',
    'string-join(highest(/r/*) ! name(), " ")', 'b',
    'string-join(lowest(("b", "A", "a"), ' +
      '"http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"), " ")', 'A a',
    'string-join(lowest((3, 1, 2), (), ()) ! string(), " ")', '1',
    'string-join(lowest(("aa", "b", "ab"), key := fn { string-length(.), . }), " ")', 'b',
    'string(count((highest(()), lowest(()))))', '0',
    'string(count(lowest(({}, { "price": 10 }, { "price": 9 }), key := fn { ?price })))', '1',
    'lowest(({}, { "price": 10 }, { "price": "N/A" }), key := fn { ?price })', 'error XPTY0004',
    'highest(({}, { "price": 10 }, { "price": "N/A" }), key := fn { ?price })', 'error XPTY0004',
    'lowest(([1], [1, 10], [1, "N/A"]), key := fn { ?* })', 'error XPTY0004',
    'highest((1, "a"))', 'error XPTY0004',
    'highest(xs:untypedAtomic("a"))', 'error FORG0001',
    { arrays }
    'string-join(partition(1 to 5, fn($p, $n) { count($p) = 2 }) ! string-join(array:for-each(., string#1)?*, "+"), " ")',
      '1+2 3+4 5',
    'string-join(partition(("a", "b", "c"), fn($p, $n, $i) { $i = 3 }) ! string(array:size(.)), " ")', '2 1',
    'string(count(partition((), fn($p, $n) { true() })))', '0',
    'partition((1, 2), fn($p, $n) { "x" })', 'error XPTY0004',
    'string-join(scan(1 to 4, 0, fn($a, $b) { $a + $b }) ! string(?*), " ")', '0 1 3 6 10',
    'string-join(scan(("a", "b"), (), fn($a, $b, $p) { $a, $b || $p }) ! string(array:size(.) || count(?*)), " ")',
      '10 11 12',
    'string(count(scan((), 5, op("+"))))', '1',
    'scan(1, "a", op("+"))', 'error XPTY0004',
    { loops }
    'string(while-do(1, fn { . < 100 }, fn { . * 2 }))', '128',
    'string(while-do(1, fn { () }, fn { . * 2 }))', '1',
    'string-join(while-do((), fn($s, $p) { $p < 4 }, fn($s, $p) { $s, $p }) ! string(), " ")', '1 2 3',
    'string(while-do(0, fn { . < 20000 }, fn { . + 1 }))', '20000',
    'while-do(1, fn { 1 }, fn { 1 })', 'error XPTY0004',
    'string(do-until(200, fn { . * 2 }, fn { . > 100 }))', '400',
    'string-join(do-until((), fn($s, $p) { $s, $p }, fn($s, $p) { $p = 3 }) ! string(), " ")', '1 2 3',
    'do-until(1, fn { error() }, fn { true() })', 'error FOER0000',
    { subsequences }
    'string(starts-with-subsequence(1 to 5, 1 to 2))', 'true',
    'string(starts-with-subsequence(1 to 5, 2 to 3))', 'false',
    'string(starts-with-subsequence((), ()))', 'true',
    'string(starts-with-subsequence(("a", "b"), ("A", "B", "C"), fn($x, $y) { upper-case($x) = $y }))', 'false',
    'string(ends-with-subsequence(1 to 5, (4, 5.0)))', 'true',
    'string(ends-with-subsequence(("a", "b"), "B", fn($x, $y) { upper-case($x) = $y }))', 'true',
    'string(ends-with-subsequence(1, (1, 1)))', 'false',
    'string(contains-subsequence((1, 2, 1, 2, 3), (1, 2, 3)))', 'true',
    'string(contains-subsequence((1, 2, 3), (1, 3)))', 'false',
    'string(contains-subsequence((), ()) and not(contains-subsequence((), 1)))', 'true',
    'string(contains-subsequence((/r/a, /r/b, [1]), (/r/b, [1])))', 'true',
    'contains-subsequence(1, 1, fn($x, $y) { "x" })', 'error XPTY0004']);
end;

{ The functions of XPath 4.0 only: functions and nodes }
procedure TestNewFunctionsNodes;
begin
  CheckCases([
    'partial-apply(substring#3, { 2: 2, 3: 1 })("abc")', 'b',
    'partial-apply(concat#2, { 1: "a", 2: "b", 3: "c", 0: "d" })()', 'ab',
    'string(function-arity(partial-apply(substring#3, { 2: 2 })))', '2',
    'local-name-from-QName(function-name(partial-apply(substring#3, {})))', 'substring',
    'string(empty(function-name(partial-apply(substring#3, { 1: "a" }))))', 'true',
    'partial-apply({ "a": 5 }, { 1: "a" })()', '5',
    'partial-apply(["a", "b"], { 1: 2 })()', 'b',
    'partial-apply(partial-apply(fn($x, $y, $z) { $x || $y || $z }, { 2: "b" }), { 2: "c" })("a")', 'abc',
    'partial-apply(substring#2, { 2: "x" })', 'error XPTY0004',
    'partial-apply(substring#2, { "a": 1 })', 'error XPTY0004',
    { op }
    'string(op("+")(1, 2))', '3',
    'string(fold-left(1 to 5, 1, op("*")))', '120',
    'string(count(op(",")((1, 2), 3)))', '3',
    'string(op("and")(1, 0)) || op("or")(1, 0)', 'falsetrue',
    'string(op("=")((1, 2), 2)) || op("ne")(1, 2) || op("<=")(3, 2)', 'truetruefalse',
    'string-join(op("to")(1, 3) ! string(), " ")', '1 2 3',
    'op("||")("a", 1) || op("otherwise")((), 2) || op("idiv")(7, 2) || op("mod")(7, 4)', 'a1233',
    'string(count(op("|")(/r/a, /r/*))) || count(op("except")(/r/*, /r/a)) || count(op("intersect")(/r/*, /r/a))',
      '321',
    'string(op("<<")(/r/a, /r/b)) || op("is")(/r/a, /r/b) || op("follows-or-is")(/r/a, /r/a)', 'truefalsetrue',
    'string(op("+") instance of fn(item()*, item()*) as item()*)', 'true',
    'op("+")("a", 1)', 'error XPTY0004',
    'op("plus")', 'error XPTY0004',
    'op(" + ")', 'error XPTY0004',
    { nodes }
    'string-join(distinct-ordered-nodes((/r/c, /r/a, /r/c)) ! name(), "")', 'ac',
    'string(count(distinct-ordered-nodes(())))', '0',
    'let $s := (/r/c, /r/a), $d := distinct-ordered-nodes($s) return string-join(($s, $d) ! name(), "")', 'caac',
    'distinct-ordered-nodes(1)', 'error XPTY0004',
    'string-join(siblings(/r/b) ! name(), "")', 'abc',
    'string-join(/r/b/siblings() ! name(), "")', 'abc',
    'string-join(/r/b/(siblings#0)() ! name(), "")', 'abc',
    'string-join(siblings(/r/@xml:lang) ! name(), "")', 'xml:lang',
    'string(count((siblings(/), siblings(()), siblings(/r))))', '2',
    'fn() { siblings() }()', 'error XPDY0002',
    'siblings((/r/a, /r/b))', 'error XPTY0004',
    'string-join(transitive-closure(/, fn { * }) ! name(), " ")', 'r a b c',
    'string-join(transitive-closure(/r/c, fn { preceding-sibling::*[1] }) ! name(), " ")', 'a b',
    { the start only if it is reached }
    'string-join(transitive-closure(/r/a, fn { .., ../a }) ! name(), "|")', '|r|a',
    'string(count(transitive-closure((), fn { .. })))', '0',
    'transitive-closure(/r/a, fn { 1 })', 'error XPTY0004']);
end;

{ The functions of XPath 4.0 only: math, map and array }
procedure TestNewMapsArrays;
const
  M = 'Q{http://www.w3.org/2005/xpath-functions/math}';
begin
  CheckCases([
    'string(' + M + 'e())', '2.718281828459045',
    'string(' + M + 'cosh(1))', '1.5430806348152437',
    'string(' + M + 'cosh(0)) || ' + M + 'cosh(xs:double("-INF"))', '1INF',
    'string(' + M + 'sinh(1))', '1.1752011936438014',
    'string(' + M + 'sinh(1e-10)) || " " || ' + M + 'sinh(-0e0) || " " || ' + M + 'sinh(-800)', '1.0E-10 -0 -INF',
    'string(' + M + 'sinh(-2.5)) || " " || ' + M + 'sinh(710.4)', '-6.0502044810397875 1.6663642832806496E308',
    'string(' + M + 'tanh(1))', '0.7615941559557649',
    'string(' + M + 'tanh(100)) || " " || ' + M + 'tanh(xs:double("-INF")) || " " || ' + M + 'tanh(1e-20)', '1 -1 1.0E-20',
    'string(' + M + 'tanh(xs:double("NaN"))) || count(' + M + 'cosh(()))', 'NaN0',
    M + 'cosh("1")', 'error XPTY0004',
    M + 'e(1)', 'error XPST0017',
    { map }
    'string(map:empty({}))', 'true',
    'string(map:empty({ "a": () }))', 'false',
    'map:empty([])', 'error XPTY0004',
    'string-join(map:entries({ "a": 1, "b": 2 }) ! (map:keys(.) || ?*), " ")', 'a1 b2',
    'string(count(map:entries({})))', '0',
    'string-join(map:items({ "a": (1, 2), "b": (), "c": 3 }) ! string(), " ")', '1 2 3',
    'string(count(map:items({})))', '0',
    'string-join(map:filter({ "a": 1, "b": 2, "c": 3 }, fn($k, $v) { $v ne 2 }) => map:keys(), " ")', 'a c',
    'string-join(map:filter({ "a": 1, "b": 2 }, fn($k, $v, $p) { $p = 2 }) => map:keys(), " ")', 'b',
    'string(map:size(map:filter({ "a": 1 }, fn($k) { () })))', '0',
    'map:filter({ "a": 1 }, fn($k) { 1 })', 'error XPTY0004',
    'map:build(("a", "bb", "cc"), string-length#1) ! (string-join(?1, "") || string-join(?2, "+"))', 'abb+cc',
    'map:build(("a", "b"), fn($x, $p) { $p }, upper-case#1)?2', 'B',
    'string(map:size(map:build((1, 1.0, 2))))', '2',
    'string(map:size(map:build("ab", characters#1)))', '2',
    'string(map:size(map:build((), string#1)))', '0',
    'string(map:build((1, 2, 3), fn { "k" }, options := { "duplicates": "use-first" })?k)', '1',
    'string(map:build((1, 2, 3), fn { "k" }, (), { "duplicates": "use-last" })?k)', '3',
    'string(map:build((1, 2, 3), fn { "k" }, options := { "duplicates": op("+") })?k)', '6',
    'string(count(map:build((1, 2, 3), fn { "k" }, options := { "duplicates": () })?k))', '3',
    'map:build((1, 2), fn { "k" }, options := { "duplicates": "reject" })', 'error FOJS0003',
    'map:build(1, options := { "duplicates": "none" })', 'error FOJS0005',
    'map:build(("A", "a"), options := { "collation": default-collation() })', 'error XPTY0004',
    'string(map:size(map:build(1, options := { QName("urn:x", "x"): 1 })))', '1',
    'map:build((1, 2), fn { "k" }, options := { "duplicates": 1 })', 'error XPTY0004',
    { array }
    'string(array:empty([])) || array:empty([()])', 'truefalse',
    'array:empty(())', 'error XPTY0004',
    'string(count(array:foot([1, (2, 3)])))', '2',
    'array:foot([])', 'error FOAY0001',
    'string-join(array:trunk(["a", "b", "c"])?*, "")', 'ab',
    'string(array:size(array:trunk([1])))', '0',
    'array:trunk([])', 'error FOAY0001',
    'string-join(array:slice(["a", "b", "c", "d"], 2, 3)?*, "")', 'bc',
    'string-join(array:slice(["a", "b", "c", "d"], step := -2)?*, "")', 'db',
    'string(array:size(array:slice(["a"], 5, 7)))', '0',
    'string(array:size(array:slice([], 1)))', '0',
    'array:slice((), 1)', 'error XPTY0004',
    'string-join(array:build((1, 2), fn($x, $p) { 1 to $x + $p }) ! (?1, 0, ?2) ! string(), " ")', '1 2 0 1 2 3 4',
    'string(array:size(array:build((1, 2, 3))) || array:size(array:build(())))', '30',
    'array:build(1, fn { error() })', 'error FOER0000',
    'string-join(array:items([1, (2, 3), [4, 5], ()]) ! string(count(data(.))), " ")', '1 1 1 2',
    'string(count(array:items([])))', '0',
    'string-join(array:split([1, (2, 3), ()]) ! string(count(?1)), " ")', '1 2 0',
    'string(count(array:split([])))', '0',
    'string-join(array:index-where([1, (), (2, 3)], fn { count(.) ne 1 }) ! string(), " ")', '2 3',
    'string-join(array:index-where(["a", "b"], fn($m, $p) { $p = 2 }) ! string(), " ")', '2',
    'string(count(array:index-where([], fn { true() })))', '0',
    'array:index-where([1], fn { 1 })', 'error XPTY0004',
    'string-join(array:index-of([1, (1, 2), 1.0, "1"], 1) ! string(), " ")', '1 3',
    'string-join(array:index-of([(1, 2), [1], /r/a, ()], ()) ! string(), " ")', '4',
    'string-join(array:index-of([1, [1], /r/a], [1]) ! string(), " ")', '2',
    'string-join(array:index-of([1, [1], /r/a], /r/a) ! string(), " ")', '3',
    'string-join(array:index-of(["a", "A", ["A"]], ["a"], ' +
      '"http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive") ! string(), " ")', '3',
    'array:index-of(["a"], "a", "urn:none")', 'error FOCH0002']);
end;

{ fn:generate: as many items as are asked for, or up to an empty result }
procedure TestGenerate;
begin
  CheckCases([
    'string-join(generate(1, fn { if (. < 40) { . * 3 } }) ! string(), " ")', '1 3 9 27 81',
    'string-join(generate("a", fn($x, $p) { if ($p < 3) { $x || $p } }), " ")', 'a a1 a12',
    'generate((), fn { . })', 'error XPTY0004',
    { without an end }
    'string(generate(1, fn { . * 2 })[11])', '1024',
    'string(head(generate(7, fn { . })))', '7',
    'string-join(subsequence(generate(1, fn { . + 1 }), 3, 3) ! string(), " ")', '3 4 5',
    'string-join(take-while(generate(1, fn { . * 2 }), fn { . < 100 }) ! string(), " ")', '1 2 4 8 16 32 64',
    'string-join(take-while(generate(1, fn { . + 1 }), fn($x, $p) { $p < 40 })[last()] ! string(), " ")', '39',
    'string-join(generate([1, 1], fn { [?2, ?1 + ?2] })?1[10] ! string(), " ")', '55',
    'string((generate([1, 1], fn { [?2, ?1 + ?2] })?1)[10])', '55',
    { no more than are asked for, also one inside another }
    'string(generate(5, fn { if (. = 0) then error() else . - 1 })[6])', '0',
    'string(generate(5, fn { if (. = 0) then error() else . - 1 })[7])', 'error FOER0000',
    'string(generate(head(generate(3, fn { . })), fn { generate(., fn { . + 1 })[2] })[4])', '6',
    'string-join(take-while(generate([1, 2], fn { array:tail(.) }), fn { array:size(.) gt 0 }) ! string(array:size(.)), ' +
      '" ")', '2 1',
    'string-join(subsequence(generate(1, fn { . + 1 }), 0, 3) ! string(), " ")', '1 2',
    'string(count((subsequence(generate(1, fn { . + 1 }), 1, 0), generate(1, fn { . + 1 })[0])))', '0',
    'string(count(slice(generate(1, fn { . + 1 }), end := 20)))', '20',
    'string-join(slice(generate(1, fn { . + 1 }), 3, 5) ! string(), " ")', '3 4 5',
    'string-join(slice(generate(1, fn { . + 1 }), 1, 6, 2) ! string(), " ")', '1 3 5',
    'string-join(slice(generate(1, fn { . + 1 }), 5, 3) ! string(), " ")', '5 4 3',
    'string-join(slice(generate(1, fn { . + 1 }), 5, 1, -3) ! string(), " ")', '5 2',
    'string(count(slice(generate(1, fn { . + 1 }), 5, 3, 1)))', '0',
    'string-join(slice(generate(1, fn { if (. < 7) { . + 1 } }), end := 3, step := -1) ! string(), " ")', '7 6 5 4 3',
    'string-join(slice(generate(1, fn { if (. < 7) { . + 1 } }), start := 5) ! string(), " ")', '5 6 7',
    'string-join(slice(generate(1, fn { if (. < 7) { . + 1 } }), -2, 3) ! string(), " ")', '6 5 4 3',
    'string-join(slice(generate(1, fn { . + 1 }), start := 3, step := -1) ! string(), " ")', '3 2 1',
    'string-join(slice(generate([1, 2], fn { array:tail(.) }), 1, 4, 2) ! string(array:size(.)), " ")', '2 0',
    'string-join(slice(generate([1], fn { [?1 + 1] })?1, 2, 6, 2) ! string(), " ")', '2 4 6',
    'string-join(subsequence(generate(1, fn { . + 1 }), -1, 4) ! string(), " ")', '1 2',
    'string(starts-with-subsequence(generate(1, fn { . + 1 }), (1, 2)))', 'true',
    'string(starts-with-subsequence(generate(1, fn { . + 1 }), (1, 3)))', 'false',
    'string(starts-with-subsequence(generate(1, fn { . + 1 }), ()))', 'true',
    'string(starts-with-subsequence(generate(1, fn { if (. < 2) { . + 1 } }), (1, 2, 3)))', 'false',
    { in an inline function with variables of its own }
    'let $a := 5 return string((fn($x) { let $y := 2 return generate($x, fn { . + $y })[3] })($a))', '9',
    'string((1 to 3) ! generate(., fn { . + 10 })[2] => string-join(" "))', '11 12 13',
    'string(count(generate(1, fn { . })))', 'error FOAR0002',
    'generate((1, 2), fn { . })', 'error XPTY0004']);
end;

{ sort-by and sort-with, also for arrays }
procedure TestSorting40;
const
  NoCase = '"http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"';
begin
  CheckCases([
    'string-join(sort-by((3, 1, 2), ()) ! string(), " ")', '1 2 3',
    'string-join(sort-by((3, 1, 2), { "order": "descending" }) ! string(), " ")', '3 2 1',
    'string-join(sort-by((-3, 1, 2), { "key": abs#1 }) ! string(), " ")', '1 2 -3',
    'string(count(sort-by((), { "key": abs#1 })))', '0',
    { the second key decides, equal ones keep their order }
    'string-join(sort-by(("bb", "a", "cc", "B", "aa", "b"), ({ "key": string-length#1, "order": "descending" }, ' +
      '{ "collation": ' + NoCase + ' })), " ")', 'aa bb cc a B b',
    'string-join(sort-by(("b1", "a1", "b2", "a2"), { "key": fn { substring(., 1, 1) }, "order": "descending" }), " ")',
    'b1 b2 a1 a2',
    'string-join(sort-by((1, 2, 3), { "key": fn { if (. = 2) then () else . } }) ! string(), " ")', '2 1 3',
    'string-join(sort-by(/r/*, { "key": fn { string-length(.) }, "order": "descending" }), " ")', '20 1 3',
    'sort-by((1, 2), { "order": "up" })', 'error XPTY0004',
    'sort-by((1, 2), { "keys": abs#1 })', 'error XPTY0004',
    'sort-by((1, 2), { "collation": "urn:none" })', 'error FOCH0002',
    'sort-by((1, "a"), ())', 'error XPTY0004',
    'string-join(sort-with((3, 1, 2), fn($a, $b) { $b - $a }) ! string(), " ")', '3 2 1',
    'string-join(sort-with(("b2", "a1", "a2", "b1"), (fn($a, $b) { compare(substring($a, 1, 1), substring($b, 1, 1)) },' +
      ' fn($a, $b) { compare($b, $a) })), " ")', 'a2 a1 b2 b1',
    { a function that contradicts itself ends too }
    'string(count(sort-with(1 to 100, fn($a, $b) { 1 })))', '100',
    'sort-with((1, 2), ())', 'error XPTY0004',
    'sort-with((1, 2), fn($a, $b) { "x" })', 'error XPTY0004',
    { 0 .. 999 in another order }
    'string(count(sort-by((1 to 1000) ! (. * 7919 mod 1000), ())[. = position() - 1]))', '1000',
    'string-join(array:sort-by([3, 1, 2], ())?* ! string(), " ")', '1 2 3',
    'string-join(array:items(array:sort-by([(1, 2, 3), 4, (), (5, 6)], { "key": count#1 })) ! string(), " ")',
    '4 5 6 1 2 3',
    'string(array:size(array:sort-by([(1, 2), ()], { "key": count#1 })))', '2',
    'string(array:size(array:sort-by([], ())))', '0',
    'string-join(array:sort-with([3, (), (1, 2)], fn($a, $b) { count($a) - count($b) })?* ! string(), " ")', '3 1 2',
    'array:sort-by([1, 2], { "order": () , "x": 1 })', 'error XPTY0004']);
end;

{ char, trim-space, pad-string, collation, collation-available and
  matching-segments }
procedure TestStrings40;
begin
  CheckCases([
    'char("amp") || char("lt") || char(65) || char(0x42)', '&<AB',
    'string-join(("nbsp", "aacute", "AMP", "Aacute", "zwnj", "zwj", "NotEqualTilde", "\n", "\r", "\t") ! ' +
      '(string-to-codepoints(char(.)) ! string()), " ")', '160 225 38 193 8204 8205 8770 824 10 13 9',
    'string(string-to-codepoints(char(0x1F600)))', '128512',
    'char("no such name")', 'error FOCH0001',
    'char("")', 'error FOCH0001',
    'char("am")', 'error FOCH0001',
    'char("zzzz")', 'error FOCH0001',
    'char(0)', 'error FOCH0001',
    'char(0xD800)', 'error FOCH0001',
    'char(99999999999999999999)', 'error FOCH0001',
    'char(())', 'error XPTY0004',
    '"[" || trim-space("  a  b" || char("\n")) || "]"', '[a  b]',
    '"[" || trim-space("  a ", { "side": "start" }) || "]"', '[a ]',
    '"[" || trim-space("  a ", { "side": "end" }) || "]"', '[  a]',
    '"[" || trim-space(()) || trim-space("   ") || "]"', '[]',
    'string(string-length(trim-space(char("nbsp"))))', '1',
    'trim-space("a", { "side": "left" })', 'error XPTY0004',
    '"[" || pad-string("ab", 5) || "]"', '[ab   ]',
    'pad-string("7", 3, { "side": "start", "padding": "0" })', '007',
    'pad-string("ab", 7, { "side": "both", "padding": "xyz" })', 'xyabxyz',
    'pad-string("abc", 2) || pad-string((), 2, { "padding": "-" }) || pad-string("a", -1)', 'abc--a',
    'pad-string("a", 3, { "padding": "" })', 'error FORG0001',
    'pad-string("a", 3, { "padding": () })', 'error XPTY0004',
    'trim-space("a", { "side": () })', 'error XPTY0004',
    'pad-string("a", 10000001)', 'error FOAR0002',
    'collation({ "lang": "de", "numeric": true() })', 'http://www.w3.org/2013/collation/UCA?lang=de;numeric=yes',
    'collation({ "strength": () })', 'http://www.w3.org/2013/collation/UCA',
    'collation({ "numeric": xs:untypedAtomic("1") })', 'http://www.w3.org/2013/collation/UCA?numeric=yes',
    'collation({ "numeric": "yes" })', 'http://www.w3.org/2013/collation/UCA?numeric=yes',
    'collation({ 1: "x" })', 'error XPTY0004',
    'string-join(("codepoint", "html-ascii-case-insensitive", "none") ! ' +
      'string(collation-available("http://www.w3.org/2005/xpath-functions/collation/" || .)), " ")', 'true true false',
    { the library has none of the Unicode Collation Algorithm }
    'string(collation-available(collation({ "lang": "de" })))', 'false',
    'string-join(matching-segments("A1,C15", "([A-Z])([0-9]+)") ! (?substring, ?position, ?groups?1?value, ' +
      '?groups?2?position) ! string(), " ")', 'A1 1 A 2 C15 4 C 5',
    { only the groups that took part }
    'string-join(matching-segments("ab", "(a)|(b)") ! (map:keys(?groups), ?groups?*?nr) ! string(), " ")', '1 1 2 2',
    'string(count(matching-segments("abc", "x")))', '0',
    'string-join(matching-segments((), "b?") ! (?substring, ?position, map:size(?groups)) ! string(), "/")', '/1/0',
    'string-join(matching-segments("aAb", "a", "i") ! string(?position), " ")', '1 2',
    'matching-segments("a", "(")', 'error FORX0002',
    'matching-segments("a", "a", "?")', 'error FORX0001']);
end;

{ parse-integer, divide-decimals and the functions on dates, times and
  durations }
procedure TestDates40;
const
  AllFields = '?("year", "month", "day", "hours", "minutes", "seconds", "timezone")';
begin
  CheckCases([
    'string(parse-integer("-12_345 "))', '-12345',
    'string-join((parse-integer("ff", 16), parse-integer("+0101", 2), parse-integer("Zz", 36)) ! string(), " ")',
    '255 5 1295',
    'string(parse-integer("FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF", 16))', '340282366920938463463374607431768211455',
    'string(parse-integer("123456789012345678901234567890"))', '123456789012345678901234567890',
    'string(count(parse-integer(())))', '0',
    'parse-integer("12", 2)', 'error FORG0012',
    'parse-integer("")', 'error FORG0012',
    'parse-integer("1.5")', 'error FORG0012',
    'parse-integer("1", 37)', 'error FORG0011',
    'string-join(divide-decimals(10, 3)?(''quotient'', ''remainder'') ! string(), " ")', '3 1',
    'string-join(divide-decimals(-10, 3, 2)?(''quotient'', ''remainder'') ! string(), " ")', '-3.33 -0.01',
    'string-join(divide-decimals(1234, 1, -2)?(''quotient'', ''remainder'') ! string(), " ")', '1200 34',
    'divide-decimals(1, 0)', 'error FOAR0001',
    'string(build-dateTime({ "year": 2026, "month": 2, "day": 28 }))', '2026-02-28',
    'string(build-dateTime({ "year": 2026, "month": 2, "day": 28, "hours": 7, "minutes": 5, "seconds": 1.5, ' +
      '"timezone": xs:dayTimeDuration("PT1H") }))', '2026-02-28T07:05:01.5+01:00',
    'string(build-dateTime({ "year": 2026, "month": 2, "day": 28, "hours": 7, "minutes": 5, "seconds": 0, ' +
      '"timezone": xs:dayTimeDuration("PT0S") }) instance of xs:dateTimeStamp)', 'true',
    'string-join((build-dateTime({ "year": 2026 }), build-dateTime({ "year": 2026, "month": 2 }), ' +
      'build-dateTime({ "month": 2 }), build-dateTime({ "month": 2, "day": 29 }), build-dateTime({ "day": 9 }), ' +
      'build-dateTime({ "hours": 1, "minutes": 2, "seconds": 3 })) ! string(), " ")',
    '2026 2026-02 --02 --02-29 ---09 01:02:03',
    'string(count(build-dateTime(())))', '0',
    'build-dateTime({ "year": 2026, "day": 1 })', 'error FODT0005',
    'build-dateTime({})', 'error FODT0005',
    'build-dateTime({ "year": 2026, "month": 2, "day": 29 })', 'error FORG0001',
    'build-dateTime({ "hours": 24, "minutes": 0, "seconds": 0 })', 'error FORG0001',
    'build-dateTime({ "year": 2026, "timezone": xs:dayTimeDuration("PT15H") })', 'error FODT0003',
    'build-dateTime({ "years": 2026 })', 'error XPTY0004',
    'string-join(parts-of-dateTime(xs:dateTime("2026-02-28T07:05:01.5-01:00"))' + AllFields + ' ! string(), " ")',
    '2026 2 28 7 5 1.5 -PT1H',
    'string-join(parts-of-dateTime(xs:gMonthDay("--02-29Z"))' + AllFields + ' ! string(), " ")', '2 29 PT0S',
    'string(map:size(parts-of-dateTime(xs:time("01:02:03"))))', '7',
    'string(deep-equal(build-dateTime(parts-of-dateTime(xs:date("2026-01-31+02:00"))), xs:date("2026-01-31+02:00")))',
    'true',
    'string(count(parts-of-dateTime(())))', '0',
    'parts-of-dateTime("2026-01-01")', 'error XPTY0004',
    'string(unix-dateTime())', '1970-01-01T00:00:00Z',
    'string(unix-dateTime(-1))', '1969-12-31T23:59:59.999Z',
    'string(unix-dateTime(1767225600000))', '2026-01-01T00:00:00Z',
    'string(unix-dateTime(1) instance of xs:dateTimeStamp)', 'true',
    'string-join((days-in-month(xs:date("2024-02-01")), days-in-month(xs:gYearMonth("1900-02")), ' +
      'days-in-month(xs:dateTime("2026-04-01T00:00:00"))) ! string(), " ")', '29 28 30',
    'string(count(days-in-month(())))', '0',
    'days-in-month(xs:gYear("2026"))', 'error XPTY0004',
    'string(seconds(90.5))', 'PT1M30.5S',
    'string(seconds(-86400))', '-P1D',
    'string(seconds(3.14159265358979))', 'PT3.141592654S',
    'string(seconds(-3.14159265358979))', '-PT3.141592654S',
    'string(count(seconds(())))', '0',
    'string(duration-to-seconds(xs:dayTimeDuration("P1DT0.5S")))', '86400.5',
    'string(count(duration-to-seconds(())))', '0',
    'duration-to-seconds(xs:yearMonthDuration("P1M"))', 'error XPTY0004']);
end;

{ The functions on types and names, and those that tell about the
  environment }
procedure TestTypes40;
begin
  CheckCases([
    'type-of(())', 'empty-sequence()',
    'type-of(1)', 'xs:integer',
    'type-of((1, 2))', 'xs:integer+',
    'type-of((1, "a", 2.5, 3))', '(xs:integer|xs:string|xs:decimal)+',
    'type-of((/, /r, /r/@*, /r/a/text()))', '(document-node()|element()|attribute()|text())+',
    'type-of(({}, [], abs#1))', '(map(*)|array(*)|fn(*))+',
    'string(schema-type(xs:QName("xs:integer"))?name)', 'xs:integer',
    'string(schema-type(xs:QName("xs:integer"))?base-type()?name)', 'xs:decimal',
    'string(schema-type(xs:QName("xs:unsignedByte"))?primitive-type()?name)', 'xs:decimal',
    'schema-type(xs:QName("xs:int"))?variety', 'atomic',
    'string-join(schema-type(xs:QName("xs:int"))?matches ! (.(5), .(xs:int(5)), .("a")) ! string(), " ")',
    'false true false',
    'string(schema-type(xs:QName("xs:int"))?constructor("5") instance of xs:int)', 'true',
    'string(count(schema-type(xs:QName("xs:QName"))?constructor))', '0',
    'string-join(schema-type(xs:QName("xs:numeric"))?members()?name ! string(), " ")', 'xs:double xs:float xs:decimal',
    'string(schema-type(xs:QName("xs:NMTOKENS"))?members()?name)', 'xs:NMTOKEN',
    'string(schema-type(xs:QName("xs:anyType"))?is-simple)', 'false',
    'string(count((schema-type(xs:QName("xs:none")), schema-type(xs:QName("integer")))))', '0',
    'string(atomic-type-annotation(xs:short(1))?name)', 'xs:short',
    'atomic-type-annotation(())', 'error XPTY0004',
    'string-join((/r, /r/@*) ! string(node-type-annotation(.)?name), " ")', 'xs:untyped xs:untypedAtomic',
    'node-type-annotation(/r/a/text())', 'error XPTY0004',
    { names }
    'expanded-QName(parse-QName("xs:int"))', 'Q{http://www.w3.org/2001/XMLSchema}int',
    'expanded-QName(parse-QName(" Q{urn:a}b "))', 'Q{urn:a}b',
    'expanded-QName(parse-QName("Q{}b")) || expanded-QName(parse-QName("c"))', 'Q{}bQ{}c',
    'expanded-QName(parse-QName#1("u:x"))', 'Q{urn:u}x',
    'string(count((parse-QName(()), expanded-QName(()))))', '0',
    'parse-QName("none:x")', 'error FONS0004',
    'parse-QName("a b")', 'error FOCA0002',
    'parse-QName("Q{urn:a")', 'error FOCA0002',
    { the environment }
    'string(count((message("not shown"), message((1, 2), "label"), location(/r))))', '0',
    'message(error())', 'error FOER0000',
    'string-join(in-scope-namespaces(/r) ! (map:keys(.), ?*) ! string(), " ")', 'xml http://www.w3.org/XML/1998/namespace',
    'in-scope-namespaces(/)', 'error XPTY0004',
    'string(system-properties()(#xpath-version))', '4',
    'system-properties()(#product-name)', 'LandrixXML',
    'string-join(distinct-values(map:items(system-properties())[. instance of xs:boolean]) ! string(), " ")', 'false',
    'string(count(function-annotations(abs#1)))', '0',
    'function-annotations(1)', 'error XPTY0004']);
end;

{ fn:deep-equal with the options of XPath 4.0, and of function items }
procedure TestDeepEqual40;
begin
  CheckCases([
    'string(deep-equal((1, 2), (2, 1)))', 'false',
    'string(deep-equal((1, 2), (2, 1), { "ordered": false() }))', 'true',
    'string(deep-equal((1, 1, 2, 3), (1, 2, 3, 3), { "ordered": false() }))', 'false',
    'string(deep-equal((1, 1, 2), (1, 2, 3), { "ordered": false() }))', 'false',
    'string(deep-equal((1, 2, 3), (1, 1, 2), { "ordered": false() }))', 'false',
    'string(deep-equal(1 to 20000, reverse(1 to 20000), { "ordered": false() }))', 'true',
    'string(deep-equal(parse-xml("<a><b/><b/><c/></a>"), parse-xml("<a><c/><b/><c/></a>"), ' +
      '{ "unordered-elements": #a }))', 'false',
    'string(deep-equal("a", "A", "http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"))',
    'true',
    'string(deep-equal(("a", { "k": "b" }), ("A", { "k": "B" }), { "collation": ' +
      '"http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive" }))', 'true',
    'string(deep-equal(parse-xml("<a><b/><!--x--><c/></a>"), parse-xml("<a><b/><c/></a>")))', 'true',
    'string(deep-equal(parse-xml("<a><b/><!--x--><c/></a>"), parse-xml("<a><b/><c/></a>"), { "comments": true() }))',
    'false',
    'string(deep-equal(parse-xml("<a><?p x?></a>"), parse-xml("<a/>"), { "processing-instructions": true() }))',
    'false',
    'string(deep-equal(parse-xml("<a><b/><c/></a>"), parse-xml("<a><c/><b/></a>"), { "unordered-elements": ' +
      'xs:QName("a") }))', 'true',
    'string(deep-equal(parse-xml("<a><b/><c/></a>"), parse-xml("<a><c/><b/></a>")))', 'false',
    'string(deep-equal(parse-xml("<a> <b/> </a>"), parse-xml("<a><b/></a>"), { "whitespace": "strip" }))', 'true',
    'string(deep-equal(parse-xml("<a> x  y </a>"), parse-xml("<a>x y</a>"), { "whitespace": "normalize" }))', 'true',
    'string(deep-equal(parse-xml("<p:a xmlns:p=''urn:p''/>"), parse-xml("<q:a xmlns:q=''urn:p''/>")))', 'true',
    'string(deep-equal(parse-xml("<p:a xmlns:p=''urn:p''/>"), parse-xml("<q:a xmlns:q=''urn:p''/>"), ' +
      '{ "namespace-prefixes": true() }))', 'false',
    'string(deep-equal({ "a": 1, "b": 2 }, { "b": 2, "a": 1 }))', 'true',
    'string(deep-equal({ "a": 1, "b": 2 }, { "b": 2, "a": 1 }, { "map-order": true() }))', 'false',
    'string(deep-equal((1, 2.1), (1.4, 2), { "items-equal": fn($x, $y) { floor($x) = floor($y) } }))', 'true',
    { functions: the same function, or the same code with the same values }
    'string(deep-equal(abs#1, abs#1))', 'true',
    'string(deep-equal(abs#1, round#1))', 'false',
    'let $f := fn($x) { fn() { $x } } return string-join((deep-equal($f(1), $f(1.0)), ' +
      'deep-equal($f(1), $f(2))) ! string(), " ")', 'true false',
    'string(deep-equal(char(233), "e" || char(769), { "normalization-form": " nfc " }))', 'true',
    'string(deep-equal(schema-type(#xs:int), schema-type(#xs:int)))', 'true',
    'deep-equal(1, 1, { "order": true() })', 'error XPTY0004',
    'deep-equal(1, 1, { "whitespace": "keep" })', 'error XPTY0004']);
end;

{ fn:round, fn:replace, fn:tokenize and fn:path in their forms of XPath
  4.0 }
procedure TestChangedFunctions40;
begin
  CheckCases([
    'string-join(for $m in ("floor", "ceiling", "toward-zero", "away-from-zero", "half-to-floor", ' +
      '"half-to-ceiling", "half-toward-zero", "half-away-from-zero", "half-to-even") ' +
      'return round(-2.5, 0, $m), " ")', '-3 -2 -2 -3 -3 -2 -2 -3 -2',
    'string-join(for $m in ("floor", "ceiling", "away-from-zero", "half-to-even") ' +
      'return round(1.25e0, 1, $m), " ")', '1.2 1.3 1.3 1.2',
    'string(round(1250, -2, "half-to-even"))', '1200',
    'string(round(2.5, ()))', '3',
    'round(1, 0, "up")', 'error XPTY0004',
    'replace("abcd", "[bc]", fn($m, $g) { "[" || upper-case($m) || "]" })', 'a[B][C]d',
    'replace("2026-02", "(\d+)-(\d+)", fn($m, $g) { $g(2) || "/" || $g(1) })', '02/2026',
    'replace("abc", "x*", "-")', '-a-b-c-',
    'replace("abc", "b", "$$")', 'error FORX0004',
    'replace("abc", "b", ())', 'ac',
    'string-join(tokenize("abc", ""), "|")', 'a|b|c',
    'string-join(tokenize(" a  b "), "|")', 'a|b',
    'string-join(for $s in ("", "abc", "x") return serialize(analyze-string($s, "b?")/*/name()), "|")',
    'match|match non-match match match non-match match|match non-match match',
    'path(/r/b)', '/Q{}r[1]/Q{}b[1]',
    'path(/r/b, { "lexical": true() })', '/r[1]/b[1]',
    'path(/r/b, { "indexes": false() })', '/Q{}r/Q{}b',
    'path(/r/b, { "origin": /r })', 'Q{}b[1]',
    'path(/r/b, { "origin": /r/a })', 'error FOPA0001',
    'path(/r/b, { "index": false() })', 'error XPTY0004',
    { a predicate of several numbers }
    'string-join((0 to 20)[3 to 5], " ")', '2 3 4',
    'string-join((0 to 20)[5, 3, 3, 2.5, -1], " ")', '2 4',
    'string-join((1 to 5)[2 to last()], " ")', '2 3 4 5',
    'string-join((8, 6, 4, 2)[(. - 1) to (. + 1)], " ")', '4',
    'string-join(/r/*[(1, last())] ! name(), " ")', 'a c',
    'string-join(//*[position() = 1 or true()][2 to 3] ! name(), " ")', 'b c',
    'let $p := (3, 1) return string-join((1 to 5)[$p], " ")', '1 3',
    '(1 to 5)[1, "a"]', 'error FORG0006',
    { positions as numbers of any type }
    'substring("abcde", 2.4999999999999999999)', 'bcde',
    'substring("XY", -9223372036854775805, 9223372036854775807)', 'X',
    'substring("12345", 1.5, 2.6)', '234',
    'substring("12345", 0e0 div 0e0, 3)', '',
    'substring("12345", -1e0 div 0e0, 1e0 div 0e0)', '',
    'substring("12345", -42, 1e0 div 0e0)', '12345',
    'substring("12345", 2, ())', '2345',
    'string-join(subsequence(1 to 5, -18446744073709551615, 18446744073709551618), " ")', '1 2',
    'string-join(subsequence(1 to 5, 2.5, 2), " ")', '3 4',
    'string(resolve-uri("b.html", "http://example.com/a.html#x"))', 'http://example.com/b.html',
    'string(resolve-uri("#s", "urn:uuid:1234"))', 'urn:uuid:1234#s',
    'string(resolve-uri("b", "a.html"))', 'error FORG0002',
    'string(deep-equal(random-number-generator(1)?take(3), let $r := random-number-generator(1) return ' +
      '($r?number, $r?next()?number, $r?next()?next()?number)))', 'true',
    'string(count(random-number-generator()?take(0)))', '0',
    'random-number-generator()?take(-1)', 'error XPTY0004',
    'string(random-number-generator()?take instance of function(xs:nonNegativeInteger) as xs:double*)', 'true',
    'string(random-number-generator()?take instance of function(xs:integer) as xs:double*)', 'false',
    { path(): a prefix goes before the default namespace }
    'path(parse-xml("<a xmlns=''u''/>")/*, { "namespaces": { "": "u", "p": "u" } })', '/p:a[1]',
    'path(parse-xml("<a xmlns=''u''/>")/*, { "namespaces": { "": "u" } })', '/a[1]',
    { arguments that are literals or a map of literals, in a predicate }
    'string(count((1 to 1000)[replace("abc", "b", "x") = "axc"]))', '1000',
    'string(count((1 to 1000)[map:merge(({ "a": 1 }, { "a": 2 }), { "duplicates": "use-last" })?a = 2]))', '1000',
    { the characters of XML 1.0 only, as in the other profiles }
    'codepoints-to-string(0)', 'error FOCH0001',
    'codepoints-to-string(1)', 'error FOCH0001',
    'codepoints-to-string(65535)', 'error FOCH0001',
    'char(1)', 'error FOCH0001',
    'char("\b")', 'error FOCH0001',
    'char("\f")', 'error FOCH0001']);
end;

{ fn:year-from-dateTime and its like, the format functions and arithmetic
  on durations as XPath 4.0 has them }
procedure TestChangedValues40;
begin
  CheckCases([
    'string-join((year-from-dateTime(xs:gYearMonth("2026-03")), month-from-dateTime(xs:date("2026-03-04")), ' +
      'day-from-dateTime(xs:gMonthDay("--03-04")), hours-from-dateTime(xs:time("05:06:07.5")), ' +
      'minutes-from-dateTime(xs:time("05:06:07.5")), seconds-from-dateTime(xs:time("05:06:07.5")), ' +
      'timezone-from-dateTime(xs:gYear("2026Z"))) ! string(), " ")', '2026 3 4 5 6 7.5 PT0S',
    'string(count((year-from-dateTime(xs:time("01:02:03")), hours-from-dateTime(xs:date("2026-01-01")), ' +
      'day-from-dateTime(xs:gYear("2026")), timezone-from-dateTime(xs:date("2026-01-01")))))', '0',
    'year-from-dateTime(2026)', 'error XPTY0004',
    'format-integer(1234, "16^xxxx")', '04d2',
    'format-integer(12345678, "16^XXXX_XXXX")', '00BC_614E',
    'format-integer(12345678, "16^#_xxxx")', 'bc_614e',
    'format-integer(-12, "16^XX")', '-0C',
    'format-integer(21, "16^xx;o")', '15st',
    'format-integer(340282366920938463463374607431768211455, "36^X")', 'F5LXX1ZZ5PNORYNQGLHZMSP33',
    'format-integer(2345, "9^000")', '2^345',
    'format-integer(1234, "Wwfoo")', '1234',
    'format-integer(1, "16^xX")', 'error FODF1310',
    'format-integer(1, "16^x1")', 'error FODF1310',
    'format-number(1234.56, "#.##0,0", { "decimal-separator": ",", "grouping-separator": "." })', '1.234,6',
    'format-number(0.14, "01%", { "percent": "%:pc" })', '14pc',
    'format-number(12345, "0.0###^0", { "exponent-separator": "^:x10^" })', '1.2345x10^4',
    'format-number(1234.5, "#,##0.0", { "grouping-separator": ",: " , "decimal-separator": ".:" })', '1 2345',
    'format-number(-1e0 div 0, "0", { "infinity": "inf", "minus-sign": "minus " })', 'minus inf',
    'format-number(0.01, "0e0", { "minus-sign": "~" })', '1e~2',
    'format-number(1, "0", ())', '1',
    'format-number(1, "0", "f")', 'error FODF1280',
    'format-number(1, "0", { "format-name": "f" })', 'error FODF1280',
    'format-number(1, "0", { "digit": "0" })', 'error FODF1290',
    'format-number(1, "0", { "percent": "ab" })', 'error FODF1290',
    'format-number(1, "0", { "percents": "a" })', 'error XPTY0004',
    'format-date(xs:date("2026-03-04"), "[MNn] [D]", "en")', 'March 4',
    'string(xs:dayTimeDuration("PT0.003S") div 3)', 'PT0.001S',
    'string(xs:dayTimeDuration("PT2S") div 3)', 'PT0.666666667S',
    'string(xs:dayTimeDuration("PT1S") * (1 div 3))', 'PT0.333333333S',
    'string(avg((xs:dayTimeDuration("PT1S"), xs:dayTimeDuration("PT0S"), xs:dayTimeDuration("PT1S"))))',
    'PT0.666666667S',
    'string(xs:duration("P1Y1D") * -1)', '-P1Y1D',
    'string(2 * xs:duration("P1Y1D"))', 'P2Y2D',
    'string(xs:duration("P1M1D") div 2)', 'P1MT12H',
    'xs:duration("P1D") div 0', 'error FODT0002',
    'xs:duration("P1D") div (1e0 div 0)', 'error FOCA0002',
    'xs:yearMonthDuration("P1Y") * xs:double("INF")', 'error FOCA0002',
    'xs:yearMonthDuration("P1Y") * xs:float("NaN")', 'error FOCA0002',
    'xs:double("NaN") * xs:dayTimeDuration("P1D")', 'error FOCA0002',
    'xs:dayTimeDuration("P1D") * xs:double("-INF")', 'error FOCA0002',
    'xs:dayTimeDuration("P1D") div xs:untypedAtomic("NaN")', 'error FOCA0002',
    'xs:duration("P1D") + xs:duration("P1D")', 'error XPTY0004']);
end;

{ Maps, arrays and JSON: the functions with new arguments and options }
procedure TestJsonOptions40;
const
  Text = '''[1, 2.50, 1e2, null]''';
begin
  CheckCases([
    'string(map:get({ "a": 1 }, "b", 7))', '7',
    'string(map:get({ "a": 1 }, "a", 7))', '1',
    'string(count(map:get({ "a": () }, "a", 7)))', '0',
    'string(array:get([1, 2], 3, 9))', '9',
    'array:get([1, 2], 3)', 'error FOAY0001',
    'string(map:merge(({ "a": 1 }, { "a": 2 }, { "a": 3 }), { "duplicates": op("+") })?a)', '6',
    'map:merge((), { "duplicate": "use-last" })', 'error XPTY0004',
    'string(map:merge(({ "a": 1 }, { "a": 2 }), { "duplicates": () })?a)', '1',
    { map:find goes through the entries in their order }
    'string-join(map:find({ "returns": { "items": [{ "id": "R" }] }, ' +
      '"items": [{ "id": "Kit", "items": [{ "id": "Part" }] }] }, "items")?*?1?id, " ")', 'R Kit Part',
    'string-join(map:find(({ "a": { "k": 1 }, "k": (2, { "k": 3 }), "b": { "k": () }, "c": [{ "k": 4 }] }, ' +
      '{ "k": 5 }), "k") => array:for-each(fn($v) { count($v) }) => array:items(), " ")', '1 2 1 0 1 1',
    'string-join(parse-json(' + Text + ')?* ! type-of(.), " ")', 'xs:double xs:double xs:double',
    'string-join(parse-json(' + Text + ', { "number-format": "decimal" })?* ! (type-of(.) || "=" || .), " ")',
    'xs:integer=1 xs:decimal=2.5 xs:decimal=100',
    'string-join(parse-json(' + Text + ', { "number-format": "adaptive" })?* ! (type-of(.) || "=" || .), " ")',
    'xs:integer=1 xs:decimal=2.5 xs:double=100',
    'string(parse-json(' + Text + ', { "null": #fn:null })?4)', 'fn:null',
    'serialize(parse-json("[null]", { "null": #fn:null }), { "method": "json" })', '[null]',
    'parse-json("null", { "null": (1, 2) })', 'error XPTY0004',
    'parse-json("1", { "number-format": "integer" })', 'error XPTY0004',
    'parse-json("1", { "validate": true() })', 'error XPTY0004',
    'parse-json(''"\u0001"'', { "fallback": fn($s) { "?" } })', '?',
    'string(string-to-codepoints(parse-json(''"\u0001"'')))', '65533',
    'parse-json(''"a\u0000b"'', { "fallback": fn($s) { string-length($s) } })', 'a6b',
    'string(json-to-xml(''"\u0001"'', { "fallback": fn($s) { $s } }))', '\u0001',
    'json-to-xml("1", { "number-format": "decimal" })', 'error XPTY0004',
    'xml-to-json(json-to-xml(''{"a/b": "c/d"}''))', '{"a\/b":"c\/d"}',
    'xml-to-json(json-to-xml(''{"a/b": "c/d"}''), { "escape-solidus": false() })', '{"a/b":"c/d"}',
    'xml-to-json(parse-xml("<array xmlns=''http://www.w3.org/2005/xpath-functions''><number> +007.50 </number>' +
      '<number>-.5E+02</number><number>10.</number><number>1.e3</number><number>00</number>' +
      '<number>12345678901234567890</number></array>"))', '[7.50,-0.5E+02,10.0,1.0e3,0,12345678901234567890]',
    'xml-to-json(json-to-xml("1"), { "solidus": false() })', 'error XPTY0004']);
end;

{ the operands of "to" are converted to xs:integer }
procedure TestRangeBounds40;
begin
  CheckCases([
    'string-join(1 to ceiling(101 div 50), " ")', '1 2 3',
    'string-join(2.0 to 3.0, " ")', '2 3',
    'string(3 = (1 to ceiling(101 div 50)))', 'true',
    'string(4 = 1 to 3.0)', 'false',
    'string-join((5 to 9)[position() = 1 to ceiling(1.5)], " ")', '5 6',
    '1 to 3.5', 'error XPTY0004',
    '3 = 1 to 3.5', 'error XPTY0004',
    'string(count(1 to ()))', '0',
    'string(adjust-time-to-timezone(xs:time("12:00:00Z"), xs:duration("PT2H")))', '14:00:00+02:00',
    'adjust-time-to-timezone(xs:time("12:00:00Z"), xs:duration("P1M"))', 'error XPTY0004']);
  CheckEqualsStr('error XPTY0004', Run('1 to 3.0', xppXPath31), 'to with an xs:decimal in XPath 3.1');
end;

{ fn:serialize with the parameters of Serialization 4.0 }
procedure TestSerialize40;
const
  Two = 'parse-xml("<a><b/><b/></a>")';
begin
  CheckCases([
    'serialize(parse-xml("<b z=''1'' xmlns:q=''urn:q'' q:a=''2'' a=''3''><c/>x &amp;amp; y</b>"), ' +
      '{ "canonical": true() })',
    '<b xmlns:q="urn:q" a="3" z="1" q:a="2"><c></c>x &amp;amp; y</b>',
    'serialize((1, 2), { "canonical": true() })', 'error SERE0024',
    'serialize(parse-xml("<a/>"), { "canonical": true(), "version": "1.1", "encoding": "utf-16" })', '<a></a>',
    'format-date(xs:date("2025-03-04"), "[F] [FNn] [FN]")', 'tuesday Tuesday TUESDAY',
    'serialize(parse-xml("<a/>"), { "version": "1.1" })', 'error SESU0013',
    'serialize({ "b": "a/b", "a": xs:double("NaN") }, { "method": "json" })', '{"b":"a\/b","a":null}',
    { a labeled record is written without its empty fields, another map
      has null for them }
    'serialize(parts-of-dateTime(xs:date("2025-03-04")), { "method": "json", "canonical": true() })',
    '{"day":4,"month":3,"year":2025}',
    'serialize([parts-of-dateTime(xs:gYear("2025"))], { "method": "json" })', '[{"year":2025}]',
    'serialize(parts-of-dateTime(xs:gYear("2025")), { "method": "json", "indent": true() })', '{ "year":2025 }',
    'serialize({ "year": 2025, "month": () }, { "method": "json", "canonical": true() })',
    '{"month":null,"year":2025}',
    'serialize(xs:double("-INF"), { "method": "json" })', '-1e9999',
    'serialize(fold-left(1 to 200, 1, op("*")), { "method": "json", "canonical": true() })', 'error SERE0020',
    'serialize({ char(233): 1, "e" || char(769): 2 }, { "method": "json", "canonical": true(), ' +
      '"normalization-form": "NFC" })', 'error SERE0022',
    'serialize({ char(233): 1, "e" || char(769): 2 }, { "method": "json", "canonical": true() }) => ' +
      'string-length() => string()', '14',
    'serialize("a/b", { "method": "json", "escape-solidus": false() })', '"a/b"',
    'serialize({ "b": "a/b", "a": 1.50, "c": 1e21 }, { "method": "json", "canonical": true() })',
    '{"a":1.5,"b":"a/b","c":1e+21}',
    'serialize(({ "a": 1 }, [1, 2], "x"), { "method": "json", "json-lines": true() })',
    '{"a":1}'#10'[1,2]'#10'"x"',
    'serialize((1, 2), { "method": "json" })', 'error SERE0023',
    'serialize(' + Two + ')', '<a><b/><b/></a>',
    'serialize(' + Two + ', { "indent": true(), "indent-unit": char("\t") })',
    '<a>'#10#9'<b/>'#10#9'<b/>'#10'</a>'#10,
    'serialize(' + Two + ', { "indent": true(), "indent-unit": " ", "line-ending": "\r\n" })',
    '<a>'#13#10' <b/>'#13#10' <b/>'#13#10'</a>'#13#10,
    'serialize(parse-xml("<a x=''1'' y=''2''/>"), { "indent": true(), "indent-attributes": true() })',
    '<a x="1"'#10'   y="2"/>'#10,
    'serialize(parse-xml("<a x=''" || string-join(replicate("x", 90)) || "'' y=''2''/>"), { "indent": true() }) => ' +
      'contains(" y=") => string()', 'true',
    'serialize({ "A" || char(778): 1, "Z": 2 }, { "method": "json", "canonical": true(), ' +
      '"normalization-form": "NFC" }) => substring(3, 1)', 'Z',
    'serialize({ "a": #xs:int, "b": true#0 }, { "method": "adaptive" })', '{"a":#xs:int,"b":fn:true#0}',
    'serialize(parse-xml("<html><head/></html>"), { "method": "html" })',
    '<!DOCTYPE HTML><html><head><meta charset="UTF-8"></head></html>',
    'serialize(1, { "method": "csv" })', 'error SERE0025',
    'serialize(1, { "method": "csv", "csv-separator": "ab" })', 'error SEPM0016',
    'serialize(1, { "nonsense": 1 })', 'error XPTY0004',
    'serialize(1, { "canonical": "maybe" })', 'error XPTY0004',
    'serialize(1, { "indent-unit": "x" })', 'error SEPM0016',
    'serialize(1, { "line-ending": "x" })', 'error SEPM0016']);
  { XPath 3.1 }
  CheckEqualsStr('error SERE0020', Run('serialize(xs:double("NaN"), map { "method": "json" })', xppXPath31),
    'NaN in JSON');
  CheckEqualsStr('map{"a":1}', Run('serialize(map { "a": 1 }, map { "method": "adaptive" })', xppXPath31),
    'a map in the adaptive method');
  CheckEqualsStr('"a\/b"', Run('serialize("a/b", map { "method": "json", "escape-solidus": false() })', xppXPath31),
    'an unknown parameter');
end;

{ fn:parse-xml and fn:parse-xml-fragment with options: nothing outside the
  text is read, whatever they say }
procedure TestParseXmlOptions40;
const
  Entity = '"<!DOCTYPE a [<!ENTITY e SYSTEM ''urn:e''>]><a>&e;</a>"';
  Subset = '"<!DOCTYPE a SYSTEM ''urn:d''><a/>"';
  Include = '"<a xmlns:i=''http://www.w3.org/2001/XInclude''><i:include href=''urn:i''/></a>"';
begin
  CheckCases([
    'serialize(parse-xml("<a> <b> </b></a>"))', '<a> <b> </b></a>',
    'serialize(parse-xml("<a> <b> </b></a>", { "strip-space": "all" }))', '<a><b/></a>',
    'serialize(parse-xml-fragment("<a> </a> <b/>", { "strip-space": "all" }))', '<a/><b/>',
    'serialize(parse-xml(xs:hexBinary("3C612F3E")))', '<a/>',
    'serialize(parse-xml-fragment(xs:base64Binary("PGEvPg==")))', '<a/>',
    'string(count(parse-xml((), {})))', '0',
    'parse-xml("<a>")', 'error FODC0006',
    'parse-xml("<a/>", { "nonsense": true() })', 'error XPTY0004',
    'parse-xml(' + Entity + ')', 'error FODC0016',
    'parse-xml(' + Entity + ', { "trust-external": true() })', 'error FODC0013',
    'parse-xml(' + Subset + ')', 'error FODC0016',
    'parse-xml("<!DOCTYPE a SYSTEM ''urn:d''><a>&e;</a>")', 'error FODC0016',
    'serialize(parse-xml(parse-xml("<a>&lt;b/></a>")/a, {}))', '<b/>',
    'serialize(parse-xml(' + Subset + ', { "trust-external": true() }))', '<a/>',
    'parse-xml("<a/>", { "dtd-validation": true() })', 'error FODC0013',
    'parse-xml("<a/>", { "xsd-validation": "strict" })', 'error FODC0009',
    'parse-xml(' + Include + ', { "xinclude": true() })', 'error FODC0013',
    'name(parse-xml(' + Include + ')/*/*)', 'i:include']);
  CheckEqualsStr('a', Run('name(parse-xml(' + Subset + ')/*)', xppXPath31), 'an external subset in XPath 3.1');
  CheckEqualsStr('error XPST0017', Run('parse-xml("<a/>", map {})', xppXPath31), 'parse-xml#2');
end;

{ fn:doc, fn:doc-available, the fn:unparsed-text functions and
  fn:unparsed-binary with options, from what the host has added }
procedure TestResources40;
var
  Tree, Other: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Bytes: TLandrixXmlUtf8;

  procedure CheckOne(const Expected, Expr: string);
  var
    X: TLandrixXmlXPathExpression;
    S: string;
  begin
    X := nil;
    try
      try
        X := TLandrixXmlXPathExpression.Create(U(Expr), Context);
        S := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(X, 0));
      except
        on E: ELandrixXmlXPathError do
          S := 'error ' + E.XPathCode;
      end;
    finally
      X.Free;
    end;
    CheckEqualsStr(Expected, S, Expr);
  end;

begin
  Evaluator := nil;
  Context := nil;
  Other := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Other := TLandrixXmlXPathTree.Create;
    Tree.LoadFromUtf8(U('<r/>'));
    Other.LoadFromUtf8(U('<d> <e> </e></d>'));
    Context := TLandrixXmlXPathStaticContext.Create;
    Context.Profile := xppXPath40;
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Evaluator.AddDocument(U('urn:d'), Other);
    { a, CR LF, b, CR, a byte that is no UTF-8 }
    Bytes := 'a'#13#10'b'#13'?';
    Bytes[6] := AnsiChar($FF);
    Evaluator.AddTextResource(U('urn:t'), Bytes, '');
    CheckOne('true', 'string(doc-available("urn:d", {}))');
    Context.AddNamespacesFrom(Tree);
    CheckOne('true', 'string(doc-available("urn:d", {}))');
    CheckOne('4', 'string(count(doc("urn:d")//node()))');
    CheckOne('1', 'string(count(doc("urn:d", { "strip-space": "all" })//e))');
    CheckOne('2', 'string(count(doc("urn:d", { "strip-space": "all" })//node()))');
    CheckOne('true', 'string(doc("urn:d", { "strip-space": "all" }) is doc("urn:d", { "strip-space": "all" }))');
    CheckOne('error FODC0002', 'doc("urn:none", {})');
    CheckOne('d', 'name(doc(parse-xml("<u h=''urn:d''/>")/u/@h, {})/*)');
    CheckOne('error FODC0013', 'doc("urn:d", { "dtd-validation": true() })');
    CheckOne('error XPTY0004', 'doc("urn:d", { "nonsense": 1 })');
    CheckOne('true', 'string(doc-available("urn:d", { "strip-space": "all" }))');
    CheckOne('false', 'string(doc-available("urn:none", {}))');
    CheckOne('false', 'string(doc-available("urn:d", { "xsd-validation": "strict" }))');
    CheckOne('error FOUT1190', 'unparsed-text("urn:t", { "encoding": "utf-8" })');
    CheckOne('97 13 10 98 13 65533',
      'string-join(string-to-codepoints(unparsed-text("urn:t", { "fallback": true() })) ! string(.), " ")');
    CheckOne('97 10 98 10 255', 'string-join(string-to-codepoints(unparsed-text("urn:t", ' +
      '{ "encoding": "iso-8859-1", "normalize-newlines": true() })) ! string(.), " ")');
    CheckOne('3', 'string(count(unparsed-text-lines("urn:t", { "encoding": "iso-8859-1" })))');
    CheckOne('false true', 'string-join((unparsed-text-available("urn:t"), ' +
      'unparsed-text-available("urn:t", { "fallback": true() })) ! string(.), " ")');
    CheckOne('610D0A620DFF', 'string(xs:hexBinary(unparsed-binary("urn:t")))');
    CheckOne('error FOUT1170', 'unparsed-binary("urn:none")');
    CheckOne('error FOUT1200', 'csv-doc("urn:t")');
    { with a byte order mark }
    Bytes := '???n,v'#13#10'x,1'#13#10;
    Bytes[1] := AnsiChar($EF);
    Bytes[2] := AnsiChar($BB);
    Bytes[3] := AnsiChar($BF);
    Evaluator.AddTextResource(U('urn:c'), Bytes, '');
    CheckOne('1', 'csv-doc("urn:c", { "header": true() })?get(1, "v")');
    CheckOne('n', 'csv-doc("urn:c")?get(1, 1)');
    { UTF-16: half a surrogate pair before "<" }
    Bytes := '????';
    Bytes[1] := AnsiChar(0);
    Bytes[2] := AnsiChar($D8);
    Bytes[3] := '<';
    Bytes[4] := AnsiChar(0);
    Evaluator.AddTextResource(U('urn:u'), Bytes, '');
    CheckOne('65533 60', 'string-join(string-to-codepoints(unparsed-text("urn:u", ' +
      '{ "encoding": "utf-16le", "fallback": true() })) ! string(.), " ")');
    CheckOne('error FOUT1190', 'unparsed-text("urn:u", "utf-16le")');
  finally
    Evaluator.Free;
    Context.Free;
    Other.Free;
    Tree.Free;
  end;
end;

{ The pictures of fn:format-date and its like }
procedure TestDatePictures40;
const
  D = 'format-date(xs:date("2025-03-04"), ';
  Z = 'format-dateTime(xs:dateTime("2025-03-04T13:01:02-05:00"), ';
begin
  CheckCases([
    D + '"[Y9;999] [Y9,999,*] [Y##99] [Y#0]")', '2;025 2,025 2025 25',
    D + '"[D,3] [D#1,2] [D9o] [DW] [D16^x]")', '004 04 4th FOUR 4',
    { not supported: the default form }
    D + '"[YQ] [DN]")', '2025 4',
    D + '"[Y9#]")', 'error FOFD1340',
    D + '"[MNn,1-2] [MNn,3-3] [FNn,1-1] [FNn,3-3]|")', 'Ma Mar T Tue|',
    { a Tuesday; the Thursday of its week is the first one of the month }
    D + '"[F1] [w] [W]")', '2 1 10',
    'string-join((xs:date("2026-10-01"), xs:date("2026-11-30"), xs:date("2025-01-01"), xs:date("2027-01-01")) ! ' +
      'format-date(., "[w]"), " ")', '1 1 1 5',
    D + '"[ZZ]")', 'J',
    Z + '"[ZZ] [Z0] [Z0000] [z00.00] [Z,8]|")', 'R -5 -0500 GMT-05.00 -05:00  |',
    'format-time(xs:time("12:00:00+05:30"), "[ZZ] [Z1]")', '+05:30 +5:30',
    'format-time(xs:time("12:00:02.1234567"), "[f] [f001] [f01,2-4] [f000''000]")',
    '1234567 123 1234 123''456',
    'format-time(xs:time("12:00:02.5"), "[f] [f001] [f1#,2-3] [f#1]")', 'error FOFD1340',
    'format-time(xs:time("12:00:02.5"), "[f] [f001] [f1#,2-3]")', '5 500 50',
    D + '"[Y]", (), "Q{}ISO")', '2025',
    D + '"[Y]", (), "AH")', '[Calendar: AD]2025',
    D + '"[Y]", (), "Q{urn:c}x")', '[Calendar: AD]2025',
    D + '"[Y]", (), "u:x")', '[Calendar: AD]2025',
    D + '"[Y]", (), "nope:x")', 'error FOFD1340',
    D + '"[Y]", (), "ZODIAC")', 'error FOFD1340',
    'format-date(xs:date("-0043-03-13"), "[Y] [E]")', '44 BC',
    'format-date(xs:date("-0043-03-13"), "[Y] [E]", (), "ISO")', '43 -']);
  CheckEqualsStr('error FOER0000', Run(D + '"[w]")', xppXPath31), 'the week in the month in XPath 3.1');
  CheckEqualsStr('error FOER0000', Run(D + '"[Y##99]")', xppXPath31), 'optional digits in XPath 3.1');
end;

{ fn:generate-id }
procedure TestGenerateId40;
begin
  CheckCases([
    'generate-id(())', '',
    'string(generate-id() = generate-id(/))', 'true',
    'string(generate-id(/r/a) = generate-id(/r/*[1]))', 'true',
    'string(count(distinct-values((//(.|@*), parse-xml("<r/>")//.) ! generate-id())))', '11',
    'string(every $n in //(.|@*) satisfies matches(generate-id($n), "^[a-z][a-z0-9]*$"))', 'true',
    'generate-id((/r, /r/a))', 'error XPTY0004']);
  CheckEqualsStr('error XPST0017', Run('generate-id()', xppXPath31), 'generate-id outside of XSLT');
end;

{ fn:decode-from-uri, fn:parse-uri and fn:build-uri }
procedure TestUris40;

  { the fields of parse-uri that are not empty, as "name=value|..." }
  function Parts(const Arguments: string): string;
  begin
    Result := Run('let $m := parse-uri(' + Arguments + ') return string-join(map:for-each($m, fn($k, $v) { ' +
      'if (empty($v)) then () else if ($v instance of map(*)) then string-join(map:for-each($v, ' +
      'fn($a, $b) { $a || ":" || string-join($b, ",") }), ";") else $k || "=" || string-join($v, ",") }), "|")',
      xppXPath40);
  end;

begin
  CheckCases([
    'string(count(decode-from-uri(())))', '1',
    'decode-from-uri(())', '',
    'string(count((parse-uri(()), hash(()))))', '0',
    'decode-from-uri("a%42%20c+d")', 'aB c+d',
    'string-join(string-to-codepoints(decode-from-uri("%C3%A9%F0%9F%92%A1")), " ")', '233 128161',
    { no two hex digits: one U+FFFD for them and the "%" }
    'string-join(string-to-codepoints(decode-from-uri("%")), " ")', '65533',
    'string-join(string-to-codepoints(decode-from-uri("%4")), " ")', '65533',
    'string-join(string-to-codepoints(decode-from-uri("%4Xy")), " ")', '65533 121',
    'string-join(string-to-codepoints(decode-from-uri("%X" || codepoints-to-string((8364, 33)))), " ")', '65533 33',
    { incomplete, not the shortest form, a surrogate, no first octet, no
      character of XML 1.0, beyond U+10FFFF }
    'string-join(string-to-codepoints(decode-from-uri("%F0%9F%92A")), " ")', '65533 65',
    'string-join(string-to-codepoints(decode-from-uri("%C1%81a")), " ")', '65533 97',
    'string-join(string-to-codepoints(decode-from-uri("%ED%A0%80a")), " ")', '65533 97',
    'string-join(string-to-codepoints(decode-from-uri("%80%FFa")), " ")', '65533 65533 97',
    'string-join(string-to-codepoints(decode-from-uri("%00%01%EF%BF%BF%09")), " ")', '65533 65533 65533 9',
    'string-join(string-to-codepoints(decode-from-uri("%F4%90%80%80a")), " ")', '65533 97']);
  CheckEqualsStr('uri=https://u@a.example:80/p%2Fq/r+s?a=1&b=2+%26&a=3&c#x%20y|scheme=https|hierarchical=true|' +
    'authority=u@a.example:80|userinfo=u|host=a.example|port=80|path=/p%2Fq/r+s|query=a=1&b=2+%26&a=3&c|' +
    'fragment=x y|path-segments=,p/q,r+s|a:1,3;b:2 &;:c',
    Parts('"https://u@a.example:80/p%2Fq/r+s?a=1&b=2+%26&a=3&c#x%20y"'), 'all parts');
  CheckEqualsStr('uri=HTTP://u:p@a:80/|scheme=HTTP|absolute=true|hierarchical=true|authority=u:p@a:80|host=a|' +
    'path=/|path-segments=,', Parts('"HTTP://u:p@a:80/", { "omit-default-ports": true() }'), 'password, port');
  CheckEqualsStr('uri=ssh://u:p@a:22|scheme=ssh|absolute=true|hierarchical=true|authority=u:p@a:22|userinfo=u:p|' +
    'host=a|port=22', Parts('"ssh://u:p@a:22", { "allow-deprecated-features": true() }'), 'a password allowed');
  { a port that is no number }
  CheckEqualsStr('uri=xy://a:b/|scheme=xy|absolute=true|hierarchical=true|authority=a:b|host=a|path=/|path-segments=,',
    Parts('"xy://a:b/"'), 'a port of letters');
  CheckEqualsStr('uri=xy://[::1]:7|scheme=xy|absolute=true|hierarchical=true|authority=[::1]:7|host=[::1]|port=7',
    Parts('"xy://[::1]:7"'), 'an IPv6 address');
  CheckEqualsStr('uri=C:\a b\c|scheme=file|hierarchical=true|path=/C:/a b/c|path-segments=,C:,a b,c|' +
    'filepath=C:/a b/c', Parts('"C:\a b\c"'), 'a Windows path');
  CheckEqualsStr('uri=FILE:///a%20b|scheme=FILE|absolute=true|hierarchical=true|path=/a%20b|path-segments=,a b|' +
    'filepath=/a b', Parts('"FILE:///a%20b"'), 'a file URI');
  CheckEqualsStr('uri=\\h\d|scheme=file|hierarchical=true|path=//h/d|path-segments=,,h,d|filepath=//h/d',
    Parts('"\\h\d", { "unc-path": true() }'), 'a UNC path');
  CheckEqualsStr('uri=urn:a:b|scheme=urn|hierarchical=false|path=a:b|path-segments=a:b', Parts('"urn:a:b"'),
    'a URN');
  CheckEqualsStr('uri=', Parts('""'), 'an empty string');
  CheckCases([
    'string(count(parse-uri(())))', '0',
    'string(map:size(parse-uri("a")))', '14',
    'string(parse-uri("http://a:80")?port instance of xs:integer)', 'true',
    'parse-uri("http://[::1/a")', 'error FOUR0001',
    'parse-uri("a", { "unc": true() })', 'error XPTY0004',
    'parse-uri("a", { "unc-path": "yes" })', 'error XPTY0004',
    'build-uri({ "scheme": "http", "userinfo": "u:p", "host": "h", "port": 80, "path": "/a b" })', 'http://h:80/a b',
    'build-uri({ "scheme": "http", "userinfo": "u:p", "host": "h", "port": 80 }, ' +
      '{ "omit-default-ports": true(), "allow-deprecated-features": true() })', 'http://u:p@h',
    'build-uri({ "scheme": "http", "authority": "h", "path-segments": ("", "a/b", "c+d[1]") })',
    'http://h/a%2Fb/c+d%5B1%5D',
    { of a scheme without a hierarchy as they are }
    'build-uri({ "scheme": "urn", "path-segments": "a b" })', 'urn:a b',
    'build-uri({ "query-parameters": { "a+b": ("1", "=/?"), "": "x y" }, "query": "no", "fragment": "a%b/c" })',
    '?a%2Bb=1&a%2Bb=%3D/?&x%20y#a%25b/c',
    'build-uri({ "query-parameters": {} })', '',
    'build-uri({ "port": "80" })', 'error XPTY0004',
    'build-uri({ "name": "x" })', 'error XPTY0004',
    'build-uri({}, { "unc-path": true() })', '',
    'build-uri({}, { "other": true() })', 'error XPTY0004',
    'build-uri(parse-uri("https://u@h:1/a%2Fb/?c=%26&d=1+2#e"))', 'https://u@h:1/a%2Fb/?c=%26&d=1%202#e']);
end;

{ fn:element-to-map-plan and fn:element-to-map; ` in an expression is a
  quotation mark inside a string }
procedure TestElementToMap;

  function Json(const Expr: string): string;
  begin
    Result := Run(StringReplace('serialize(' + Expr + ', { "method": "json" })', '`', '""', [rfReplaceAll]),
      xppXPath40);
  end;

  procedure Map(const Expected, Xml, Options: string);
  begin
    CheckEqualsStr(Expected, Json('element-to-map(parse-xml("' + Xml + '"), ' + Options + ')'), Xml + ' ' + Options);
  end;

  procedure Plan(const Expected, Xml: string);
  begin
    CheckEqualsStr(Expected, Json('element-to-map-plan(("' + Xml + '") ! parse-xml(.))'), 'plan ' + Xml);
  end;

begin
  { a layout for each kind of content }
  Map('{"a":""}', '<a/>', '{}');
  Map('{"a":{"@x":1,"@y":"b"}}', '<a x=`1` y=`b`/>', '()');
  Map('{"a":"x"}', '<a>x</a>', '{}');
  Map('{"a":{"@x":true,"#content":1.5}}', '<a x=`true`>1.5</a>', '{}');
  Map('{"a":[1,2]}', '<a><b>1</b> <b>2</b></a>', '{}');
  Map('{"a":{"@x":1,"b":[1,2]}}', '<a x=`1`><b>1</b><b>2</b></a>', '{}');
  Map('{"a":{"b":"","c":{"d":"x"}}}', '<a><b/><c><d>x</d></c></a>', '{}');
  Map('{"a":[{"@x":1},{"b":1},{"c":2},{"b":3}]}', '<a x=`1`><b>1</b><c>2</c><b>3</b></a>', '{}');
  Map('{"p":["a ",{"i":"b"}," ",{"#comment":"c"},{"#processing-instruction":{"#target":"t","#data":"d"}}]}',
    '<p>a <i>b</i> <!--c--><?t d?></p>', '{}');
  { values that look like numbers }
  Map('{"a":["007",-1,"1.5.2","1e999","NaN",""]}',
    '<a><b>007</b><b>-1</b><b>1.5.2</b><b>1e999</b><b>NaN</b><b/></a>', '{}');
  Map('{"a":123456789012345678901234567890}', '<a>123456789012345678901234567890</a>', '{}');
  { names }
  Map('{"Q{urn:a}a":{"@Q{urn:p}y":1,"@xml:lang":"de","b":"","Q{}c":""}}',
    '<a xmlns=`urn:a` xmlns:p=`urn:p` p:y=`1` xml:lang=`de`><b/><c xmlns=``/></a>', '{}');
  Map('{"p:a":{"@p:y":1,"b":""}}', '<p:a xmlns:p=`urn:p` p:y=`1`><b/></p:a>', '{ "name-format": "lexical" }');
  Map('{"a":{"@y":1,"b":""}}', '<p:a xmlns:p=`urn:p` p:y=`1`><b/></p:a>', '{ "name-format": "local" }');
  Map('{"a":{"b":["x","y"]}}', '<a xmlns:p=`urn:p`><b>x</b><p:b>y</p:b></a>', '{ "name-format": "local" }');
  Map('{"a b":{"":1}}', '<a_x0020_b><_x_>1</_x_></a_x0020_b>', '{ "escape-names": true() }');
  { the marker is @ where an attribute and a child have the same name }
  Map('{"a":{"x":1,"b":{"@c":2,"c":3}}}', '<a x=`1`><b c=`2`><c>3</c></b></a>', '{ "attribute-marker": "" }');
  Map('{"a":{"v":1,"#v":2}}', '<a v=`1`>2</a>', '{ "attribute-marker": "", "content-key": "v" }');
  { plans }
  Plan('{"a":{"layout":"list","child":"b"},"b":{"layout":"simple-plus","type":"integer"},' +
    '"@x":{"type":"string"}}', '<a><b x=`y`>1</b><b>2</b></a>');
  Plan('{"a":{"layout":"record"},"b":{"layout":"simple","type":"decimal"}}',
    '<a><b>1</b></a>", "<a><b>2.5</b></a>');
  Plan('{"a":{"layout":"mixed"}}',
    '<a xmlns:x=`http://www.w3.org/2001/XMLSchema-instance` x:nil=`true`/>');
  Map('{"a":["1","2"]}', '<a><b>1</b><b>2</b></a>', '{ "plan": { "b": { "layout": "simple", "type": "string" } } }');
  Map('{"a":{"@x":1}}', '<a x=`1`> </a>', '{ "plan": { "a": { "layout": "list-plus", "child": "b" } } }');
  Map('{"a":{"b":1}}', '<a x=`1`><b>1</b><c/></a>',
    '{ "plan": { "@x": { "type": "skip" }, "c": { "layout": "deep-skip" } } }');
  Map('{"a":{"b":"<b>1<i\/><\/b>","c":["t",{"i":[]}]}}', '<a><b>1<i/></b><c>t<i/></c></a>',
    '{ "plan": { "b": { "layout": "xml" }, "a": { "layout": "record" }, "*": { "layout": "mixed" } } }');
  { a name in no namespace has no braces in a plan }
  Map('{"a":{"b":1}}', '<a><b>1</b></a>', '{ "plan": { "Q{}b": { "layout": "deep-skip" } } }');
  Map('{"a":["x",{"b":[]}]}', '<a>x<b/></a>', '{ "plan": { "a": { "layout": "simple" }, "*": { "layout": "mixed" } } }');
  Map('{"a":"x"}', '<a>x</a>', '{ "liberal": true(), "plan": { "a": { "layout": "simple", "type": "integer" } } }');
  CheckCases([
    'string(count(element-to-map(())))', '0',
    'string(map:size(element-to-map-plan(())))', '0',
    'element-to-map(parse-xml("<a>x<b/></a>"), { "plan": { "a": { "layout": "simple" } } })', 'error FOJS0008',
    'element-to-map(parse-xml("<a>x</a>"), { "plan": { "a": { "layout": "list", "child": "b" } } })', 'error FOJS0008',
    'element-to-map(parse-xml("<a><b/></a>"), { "plan": { "b": { "layout": "error" }, "a": { "layout": "record" } } })',
      'error FOJS0008',
    'element-to-map(parse-xml("<a>x</a>"), { "plan": { "a": { "layout": "simple", "type": "integer" } } })',
      'error FOJS0010',
    'element-to-map(parse-xml("<a/>"), { "plan": { "b": { "layout": "list" } } })', 'error XPTY0004',
    'element-to-map(parse-xml("<a/>"), { "plan": { "b": { "layout": "none" } } })', 'error XPTY0004',
    'element-to-map(parse-xml("<a/>"), { "plan": { "b": { "layout": "list", "child": { "layout": "simple" } } } })',
      'error XPTY0004',
    'element-to-map(parse-xml("<a/>"), { "other": 1 })', 'error XPTY0004',
    'element-to-map(parse-xml-fragment("<a/><b/>"))', 'error XPTY0004',
    'element-to-map-plan(1)', 'error XPTY0004',
    'string(element-to-map-plan(parse-xml("<a x=""1""/>"))?a instance of fn:element-conversion-plan-record)', 'true',
    'string(element-to-map(parse-xml("<a>1</a>"))?a instance of xs:integer)', 'true',
    'string(element-to-map(parse-xml("<a>x</a>"))?a instance of xs:untypedAtomic)', 'true']);
end;

{ fn:map-to-element }
procedure TestMapToElement;

  procedure Element(const Expected, Map, Options: string);
  begin
    CheckEqualsStr(Expected, Run('serialize(map-to-element(' + Map + ', ' + Options + '))', xppXPath40),
      Map + ' ' + Options);
  end;

  { there and back }
  procedure Same(const Xml, Options: string);
  begin
    CheckEqualsStr('true', Run('let $e := parse-xml("' + StringReplace(Xml, '`', '""', [rfReplaceAll]) +
      '")/*, $o := ' + Options + ' return string(deep-equal(map-to-element(element-to-map($e, $o), $o), $e))',
      xppXPath40), Xml + ' ' + Options);
  end;

begin
  Element('<a>x</a>', '{ "a": "x" }', '{}');
  Element('<a/>', '{ "a": () }', '()');
  Element('<a x="1" y="&lt;">true</a>', '{ "a": { "#content": true(), "@x": 1, "@y": "<" } }', '{}');
  Element('<a><b>1</b><b>2</b><c><d/></c></a>', '{ "a": { "b": [1, 2], "c": { "d": "" } } }', '{}');
  Element('<a x="1">s<b/><!--c--><?t d?></a>', '{ "a": [{ "@x": 1 }, "s", { "b": () }, { "#comment": "c" }, ' +
    '{ "#processing-instruction": { "#target": "t", "#data": " d" } }] }', '{}');
  { an array with a comment is one element, not several }
  Element('<a><b><!--c--></b></a>', '{ "a": { "b": [{ "#comment": "c" }] } }', '{}');
  Element('<a><b>1</b><b>2</b></a>', '{ "a": [1, 2] }',
    '{ "plan": { "a": { "layout": "list", "child": "b" } } }');
  Element('<r><a>1</a><b><c>2</c></b></r>', '{ "r": parse-json("{""a"":1,""b"":{""c"":2}}") }', '{}');
  { namespaces: each declared once, xmlns="" where it is needed }
  Element('<a xmlns="urn:a"><b/><c xmlns=""><d xmlns="urn:a"/></c></a>',
    '{ "Q{urn:a}a": { "b": "", "Q{}c": { "Q{urn:a}d": "" } } }', '{}');
  Element('<a xmlns:ns0="urn:p" ns0:x="1"><b ns0:x="2" xml:lang="de"/></a>',
    '{ "a": { "@Q{urn:p}x": 1, "b": { "@Q{urn:p}x": 2, "@xml:lang": "de" } } }', '{}');
  Element('<fn:a xmlns:fn="http://www.w3.org/2005/xpath-functions" fn:x="1"/>', '{ "fn:a": { "@fn:x": 1 } }', '{}');
  Element('<a xmlns="urn:a"><b xmlns=""><i/></b></a>', '{ "Q{urn:a}a": { "b": "<b><i/></b>" } }',
    '{ "plan": { "Q{urn:a}b": { "layout": "xml" } } }');
  Element('<a xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:nil="true"/>', '{ "a": #fn:null }', '{}');
  Element('<a_x0020_b _x0031_="x"/>', '{ "a b": { "@1": "x" } }', '{ "escape-names": true() }');
  Element('<sales><_x0032_025>42</_x0032_025></sales>', '{ "sales": { 2025: 42 } }', '{ "escape-names": true() }');
  { a character XML does not have becomes U+FFFD }
  CheckEqualsStr('65533', Run('string(string-to-codepoints(map-to-element({ "a": "' + #1 + '" })))', xppXPath40),
    'U+0001');
  Same('<a x=`1`><b>2</b><b>3</b></a>', '{}');
  Same('<p xmlns=`urn:a` xmlns:p=`urn:p` p:x=`1`>a<p:b>b</p:b><!--c--><?t d?><c xmlns=``/></p>', '{}');
  Same('<a v=`1`>t</a>', '{ "attribute-marker": "", "content-key": "v" }');
  Same('<a_x0020_b c_x003A_d=`1`/>', '{ "escape-names": true() }');
  CheckCases([
    'string(count(map-to-element(())))', '0',
    'string(map-to-element({ "a": 1 }) is map-to-element({ "a": 1 }))', 'false',
    'string(map-to-element#1({ "a": 1 }))', '1',
    'string(empty(map-to-element({ "a": 1 })/..))', 'true',
    'map-to-element({ "a": 1, "b": 2 })', 'error FOJS0009',
    'map-to-element({ "a b": 1 })', 'error FOJS0009',
    'map-to-element({ 1: 1 })', 'error FOJS0009',
    'map-to-element({ "none:a": 1 })', 'error FOJS0009',
    'map-to-element({ "a": (1, 2) })', 'error FOJS0009',
    'map-to-element({ "a": ["x", "y"] })', 'error FOJS0009',
    'map-to-element({ "a": { "@x": 1, "@Q{}x": 2 } })', 'error FOJS0009',
    'map-to-element({ "a": { "@xmlns": 1 } })', 'error FOJS0009',
    'map-to-element({ "a": [{ "#comment": "a--b" }] })', 'error FOJS0009',
    'map-to-element({ "a": "<b>" }, { "plan": { "a": { "layout": "xml" } } })', 'error FOJS0009',
    'map-to-element({ "a": "x" }, { "plan": { "a": { "layout": "list" } } })', 'error XPTY0004',
    'map-to-element(fold-left(1 to 1000, { "a": "x" }, fn($m, $i) { { "a": $m } }))', 'error FOER0000']);
end;

{ The node constructors }
procedure TestNodeConstructors;

  procedure Xml(const Expected, Expr: string);
  begin
    CheckEqualsStr(Expected, Run('serialize(' + Expr + ')', xppXPath40), Expr);
  end;

begin
  Xml('<a/>', 'element #a {}');
  Xml('<a x="1 2">3 4<b/>5<!--c--><?t d?></a>',
    'element #a { attribute #x { 1, 2 }, 3, 4, element { "b" } {}, text { 5 }, comment { "c" }, ' +
    'processing-instruction #t { "  d" } }');
  Xml('<a>1 2 3</a>', 'element { "a" } { [1, [2, 3]] }');
  Xml('<a>x</a>', 'element #a { document { "x" } }');
  Xml('<a/>', 'document { element #a { "" } }');
  { copies: the nodes have another identity and another parent }
  Xml('<n><b>1</b><b>1</b></n>', 'parse-xml("<a><b>1</b></a>")/a/element #n { b, b }');
  Xml('<n x="1"/>', 'parse-xml("<a x=''1''/>")/a/element #n { @x }');
  { namespaces }
  Xml('<a xmlns="urn:a"><b xmlns=""/></a>', 'element #Q{urn:a}a { element #b {} }');
  Xml('<p:a xmlns:p="urn:a"/>', 'element { "Q{urn:a}p:a" } {}');
  Xml('<fn:a xmlns:fn="http://www.w3.org/2005/xpath-functions"/>', 'element { "fn:a" } {}');
  Xml('<a xmlns:p="urn:p" p:x="1"/>', 'element #a { namespace #p { "urn:p" }, attribute #Q{urn:p}p:x { 1 } }');
  Xml('<a xmlns:ns0="urn:p" ns0:x="1"/>', 'element #a { attribute #Q{urn:p}x { 1 } }');
  CheckEqualsStr('<a xmlns="urn:d"/>', Run('declare default element namespace "urn:d"; serialize(element #a {})',
    xppXPath40), 'the default namespace');
  { a copy inherits the default namespace, but not a name without one }
  Xml('<a xmlns="urn:a"><p:b xmlns:p="urn:p"><c xmlns=""/></p:b></a>',
    'element #Q{urn:a}a { element #Q{urn:p}p:b { element #c {} } }');
  CheckEqualsStr('urn:a', Run('namespace-uri-for-prefix("", (element #Q{urn:a}a { element #Q{urn:p}p:b {} })/*)',
    xppXPath40), 'inherited');
  { a namespace in scope at the copied element is declared with it }
  Xml('<n><b xmlns:p="urn:p">p:x</b></n>', 'element #n { parse-xml("<a xmlns:p=''urn:p''><b>p:x</b></a>")//b }');
  CheckCases([
    'string(count(text { () }))', '0',
    'string(count(text { "" }))', '1',
    'string(count(text { [] }))', '0',
    'string(element #a {} is element #a {})', 'false',
    'string(count(for $i in 1 to 3 return element #a {}) = count((1 to 3) ! element #a {}))', 'true',
    'string(let $e := element #a {} return $e is $e)', 'true',
    'string(count(distinct-ordered-nodes((1 to 3) ! element #a {})))', '3',
    'string(empty(element #a {}/..))', 'true',
    'string(element #a { element #b { 1 } }/b + 1)', '2',
    'string(attribute { "x" } { 1 to 3 })', '1 2 3',
    'string(node-name(attribute #xml:id { " i " }))', 'xml:id',
    'string(attribute #xml:id { " i " })', 'i',
    'name(processing-instruction { xs:anyURI("t") } {})', 't',
    'name(namespace { xs:anyURI("p") } { "urn:p" })', 'p',
    'string(namespace { "" } { "urn:p" })', 'urn:p',
    'name(namespace { () } { "urn:p" })', '',
    { a step of these names stays a step }
    'string(count(parse-xml("<element><text/></element>")/element/text))', '1',
    'string(count(parse-xml("<a>x</a>")/a/text()))', '1',
    { the names }
    'element { "a b" } {}', 'error XQDY0074',
    'element { "none:a" } {}', 'error XQDY0074',
    'element { 1 } {}', 'error XPTY0004',
    'element { "a", "b" } {}', 'error XPTY0004',
    'element { "Q{http://www.w3.org/2000/xmlns/}xmlns:a" } {}', 'error XQDY0096',
    'attribute { "xmlns" } {}', 'error XQDY0044',
    'processing-instruction { "XML" } {}', 'error XQDY0064',
    'processing-instruction { "a b" } {}', 'error XPTY0004',
    'processing-instruction #a:b {}', 'error XPST0003',
    'text #a {}', 'error XPST0003',
    { a bare name is not allowed in 4.0 }
    'element a {}', 'error XPST0003',
    'element # a {}', 'error XPST0003',
    { the content }
    'element #a { "x", attribute #b {} }', 'error XQTY0024',
    'element #a { attribute #b {}, attribute #b {} }', 'error XQDY0025',
    'document { attribute #b {} }', 'error XPTY0004',
    'element #a { { "b": 1 } }', 'error XQTY0105',
    'element #a { namespace { "" } { "urn:a" } }', 'error XQDY0102',
    'element #a { namespace #p { "urn:a" }, namespace #p { "urn:b" } }', 'error XQDY0102',
    'namespace #xmlns { "urn:a" }', 'error XQDY0101',
    'namespace #p { "" }', 'error XQDY0101',
    'namespace #p { "urn:a", "urn:b" }', 'error XPTY0004',
    'comment { "a--b" }', 'error XQDY0072',
    'comment { "a-" }', 'error XQDY0072',
    'processing-instruction #a { "?>" }', 'error XQDY0026']);
  CheckEqualsStr('error XPST0003', Run('string(element { "a" } {})', xppXPath31), 'xppXPath31');
end;

{ fn:update for XML trees }
procedure TestUpdateNodes;
const
  Source = 'parse-xml("<o c=''EUR''><i n=''1''>a</i><i n=''2''>b</i><!--r--><?t d?></o>")';

  procedure Update(const Expected, Select, Actions: string);
  begin
    CheckEqualsStr(Expected, Run('serialize(update(' + Source + ', fn { ' + Select + ' }, { ' + Actions + ' }))',
      xppXPath40), Select + ' ' + Actions);
  end;

begin
  Update('<o c="EUR"><i n="2">b</i><!--r--><?t d?></o>', '//i[1]', '"delete": ()');
  Update('<o c="EUR"><i>a</i><i>b</i><!--r--><?t d?></o>', '//i/@n', '"delete": ()');
  Update('<o c="EUR"><x/><x/><!--r--><?t d?></o>', '//i', '"replace": element #x {}');
  Update('<o c="EUR"><i n="1">A</i><i n="2">B</i><!--r--><?t d?></o>', '//i',
    '"replace-value": fn { upper-case(.) }');
  Update('<o c="USD"><i n="1">a</i><i n="2">b</i><!--r--><?t d?></o>', '/o/@c', '"replace-value": "USD"');
  Update('<o c="EUR"><i n="1">a</i><i n="2">b</i><!--x--><?t x?></o>', '/o/comment(), /o/processing-instruction()',
    '"replace-value": "x"');
  Update('<o c="EUR"><p:j xmlns:p="urn:p" n="1">a</p:j><i n="2">b</i><!--r--><?t d?></o>', '//i[1]',
    '"rename": #Q{urn:p}p:j');
  { the children keep their namespaces: they do not inherit the new one }
  CheckEqualsStr('<g xmlns="urn:g"><p:l xmlns="" xmlns:p="urn:p"/></g>',
    Run('serialize(update(parse-xml("<a><p:l xmlns:p=''urn:p''/></a>"), fn { /a }, { "rename": #Q{urn:g}g }))',
    xppXPath40), 'rename, the namespaces of the children');
  Update('<o c="EUR"><i n="1">a</i><x/><i n="2">b</i><y/><!--r--><?t d?></o>', '//i[2]',
    '"insert-before": element #x {}, "insert-after": element #y {}');
  Update('<o c="EUR" d="1"><i n="1">a</i><i n="2">b</i><!--r--><?t d?></o>', '/o/@c',
    '"insert-after": attribute #d { 1 }');
  { nested: an inner node is changed first, the function of the outer one gets the result }
  Update('<o c="EUR">[A]<i n="2">b</i><!--r--><?t d?></o>', '//i[1], //i[1]/text()',
    '"replace": fn($n) { if ($n instance of element()) then text { `[{$n}]` } else text { upper-case($n) } }');
  Update('<o c="EUR"><i n="1">a</i><i n="2">b</i><!--r--><?t d?></o>', '()', '"delete": ()');
  CheckCases([
    'string(let $d := ' + Source + ' return update($d, fn { //i }, { "delete": () }) is $d)', 'false',
    { the tree given stays as it is }
    'string(let $d := ' + Source + ', $u := update($d, fn { //i }, { "delete": () }) ' +
      'return count($d//i) - count($u//i))', '2',
    'update(' + Source + ', fn { . }, { "delete": () })', 'error FOUP0003',
    'update(' + Source + '/o, fn { .. }, { "delete": () })', 'error FOUP0003',
    'update(' + Source + ', fn { //i }, {})', 'error FOUP0004',
    'update(' + Source + ', fn { //i }, { "delete": (), "replace": () })', 'error FOUP0004',
    'update(' + Source + ', fn { //i/@n }, { "replace": element #x {} })', 'error FOUP0004',
    'update(' + Source + ', fn { //text() }, { "rename": #x })', 'error FOUP0004',
    'update(' + Source + ', fn { /o/@c }, { "insert-after": attribute #c {} })', 'error FOUP0004',
    'update(' + Source + ', fn { //i }, { "rename": "x" })', 'error XPTY0004']);
end;

{ fn:parse-csv, fn:csv-to-xml and fn:csv-doc, and the method csv of
  fn:serialize. "|" in a text is a line feed. }
procedure TestCsv40;

  { the rows of Text as [field][field] with a line feed after each }
  procedure Rows(const Expected, Text, Options: string);
  begin
    CheckEqualsStr(Expected, Run('string-join(parse-csv(translate("' + Text + '", "|", char(10)), ' + Options +
      ')?rows ! (string-join(array:items(.) ! ("[" || . || "]")) || "/"))', xppXPath40), Text + ' ' + Options);
  end;

  procedure Xml(const Expected, Text, Options: string);
  begin
    CheckEqualsStr('<csv xmlns="http://www.w3.org/2005/xpath-functions">' + Expected + '</csv>',
      Run('serialize(csv-to-xml(translate("' + Text + '", "|", char(10)), ' + Options + '))', xppXPath40),
      'csv-to-xml ' + Text + ' ' + Options);
  end;

  procedure Csv(const Expected, Values, Options: string);
  begin
    CheckEqualsStr(Expected, Run('translate(serialize(' + Values + ', map:put(' + Options +
      ', "method", "csv")), char(13) || char(10), "~|")', xppXPath40), 'serialize ' + Values + ' ' + Options);
  end;

const
  Header = '{ "header": true() }';
  Trim = '{ "trim-whitespace": true() }';
begin
  Rows('', '', '{}');
  Rows('/', '|', '{}');
  Rows('[a]//[b]/', 'a||b|', '{}');
  Rows('[a][]/[][]/', 'a,|,', '{}');
  Rows('[ a][b ]/[ ]/', ' a,b | ', '{}');
  Rows('[a][b]/', ' a,b | ', Trim);
  Rows('[a]//[b]/', 'a| |b', Trim);
  Rows('[]/[a,b][c'#10'd]/[e"f]/', '""""|""a,b"",""c|d""|""e""""f""', '{}');
  Rows('[a"b"][ "c"]/', 'a""b"", ""c""', '{}');
  Rows('[ a ][b]/', '"" a "", b ', Trim);
  Rows('[a;1][b]/', '~a;1~;b', '{ "separator": ";", "quote-character": "~" }');
  { a separator beyond ASCII }
  Rows('[a][b]/', 'aXb', '{ "separator": "X" }');
  CheckCases([
    'parse-csv("a" || char(8364) || "b", { "separator": char(8364) })?get(1, 2)', 'b',
    'parse-csv("a" || char(13) || "b" || char(13) || char(10) || "c")?rows => count() => string()', '3']);
  Rows('[a]/[ #b]/', '#x|a| #b|#y', '{ "comment-marker": "#" }');
  { a comment ends at the next line feed, quoted or not }
  Rows('[b]/', '#""x|b', '{ "comment-marker": "#" }');
  Rows('[c][][a]/[f][][d]/', 'a,b,c|d,e,f', '{ "select-columns": (3, 9999999999, 1) }');
  Rows('[1][2]/[3][]/', '1,2|3|', '{ "trim-rows": true() }');
  Rows('[1]/', 'a|1,2,3', '{ "trim-rows": true(), "header": true() }');
  Rows('[2][2]/', '1,2', '{ "trim-rows": true(), "select-columns": (2, 2) }');
  CheckCases([
    { names, their numbers and fields }
    'string-join(parse-csv(" a ,b" || char(10) || "1, 2 ", { "header": true() })?columns, "/")', 'a/b',
    'parse-csv("a,,a" || char(10) || "1,2,3", { "header": true() }) ! (string(map:size(?column-index)) || ' +
      '?get(1, "a") || ?get(1, 3) || "." || ?get(1, 4) || ?get(2, 1) || ?get(0, 1) || ?get(1, -1) || ".")', '113..',
    'parse-csv("a,b" || char(10) || "1,2", { "header": true(), "select-columns": (2, 1) })?get(1, "a")', '1',
    'parse-csv("1,2", { "header": ("", "b") }) ! (string(count(?columns)) || ?get(1, "b") || map:keys(?column-index))',
      '22b',
    'parse-csv("a", { "header": true() })?get(1, "b")', 'error FOCV0004',
    'parse-csv("1,2", { "header": ("a", "") })?get(1, "")', 'error FOCV0004',
    'parse-csv("a")?get(99999999999999999999, 1)', '',
    'parse-csv("a")?get("1", 1)', 'error XPTY0004',
    'parse-csv("a")?get(1, xs:untypedAtomic("1"))', 'a',
    'string(parse-csv("a")?get instance of fn(xs:integer, (xs:integer | xs:string)) as xs:string)', 'true',
    'string(parse-csv("a") instance of fn:parsed-csv-structure-record)', 'true',
    'string(deep-equal(parse-csv("a,b"), parse-csv("a,b")))', 'true',
    'string(deep-equal(parse-csv("a,b")?get, parse-csv("a,c")?get))', 'false',
    'string(count((parse-csv(()), csv-doc(()), csv-to-xml(()))))', '0',
    'parse-csv("a", ())?get(1, 1)', 'a',
    'parse-csv#1("a,b")?get(1, 2)', 'b',
    'parse-csv("a", { "header": (true(), true()) })', 'error XPTY0004',
    'parse-csv("a", { "header": ("a", true()) })', 'error XPTY0004',
    'parse-csv("a", { "separator": () })', 'error XPTY0004',
    'parse-csv("a", { "row-delimiter": "x" })', 'error XPTY0004',
    'parse-csv("a", { "separator": "ab" })', 'error FOCV0002',
    'parse-csv("a", { "separator": "" })', 'error FOCV0002',
    'parse-csv("a", { "quote-character": char(10) })', 'error FOCV0002',
    'parse-csv("a", { "comment-marker": "," })', 'error FOCV0002',
    'parse-csv("a,""b")', 'error FOCV0001',
    'parse-csv("a,""b""c")', 'error FOCV0001',
    'parse-csv("a,""b"" ")', 'error FOCV0001',
    { a first row of 6000 fields and 3000 of one }
    'parse-csv(string-join((1 to 6000) ! ",") || string-join((1 to 3000) ! char(10)), { "trim-rows": true() })',
      'error FOER0000']);
  Xml('<rows/>', '', '{}');
  Xml('<rows><row/><row><field>a</field><field/></row></rows>', '|a,', '{}');
  Xml('<columns><column>a</column><column/><column>c</column></columns><rows><row><field column="a">1</field>' +
    '<field>2</field><field column="c">&lt;</field><field>4</field></row></rows>', 'a,,c,|1,2,<,4', Header);
  Xml('<rows><row><field>1</field></row></rows>', '1', '{ "header": ("", "") }');
  CheckCases([
    'string(csv-to-xml("a") instance of document-node(element(fn:csv)))', 'true',
    'string(count(csv-to-xml("a,b")/fn:csv/fn:rows/fn:row/fn:field))', '2',
    'csv-to-xml("a", { "separator": "ab" })', 'error FOCV0002',
    'csv-doc("urn:none")', 'error FOUT1170']);
  Csv('a,b|c|', '(["a", "b"], ["c"])', '{}');
  Csv('', '()', '{}');
  Csv('|', '[]', '{}');
  Csv('1,true,2000-01-01|', '[1, true(), xs:date("2000-01-01")]', '{}');
  Csv('"a,b","c""d","""","e|f"|', '["a,b", "c""d", """", "e" || char(13) || char(10) || "f"]', '{}');
  Csv('a,b;''c;''''d''|', '["a,b", "c;''d"]', '{ "csv-separator": ";", "csv-quote-character": "''" }');
  Csv('a~|"b~|c"~|', '(["a"], ["b" || char(10) || "c"])', '{ "line-ending": char(13) || char(10) }');
  Csv('a~|', '["a"]', '{ "line-ending": char(13) || char(10), "canonical": true() }');
  Csv('h|1|', 'parse-csv("h" || char(10) || "1", { "header": true() })', '{ "csv-header": true() }');
  Csv('1|', 'parse-csv("h" || char(10) || "1", { "header": true() })', '{}');
  Csv('', '{ "other": 1 }', '{ "csv-header": true() }');
  Csv('x,"1,2"|', '[["x"], "12"]', '{ "use-character-maps": { "1": "1," } }');
  Csv('1|', '(csv-to-xml("1")//fn:field) ! [.]', '{}');
  CheckCases([
    'serialize(["a" || char(776)], { "method": "csv", "normalization-form": "NFC" }) => string-length() => string()',
      '2',
    'serialize([char(8364)], { "method": "csv", "encoding": "iso-8859-1" })', 'error SERE0008',
    'serialize(["a"], { "method": "csv", "encoding": "x-none" })', 'error SESU0007',
    'serialize([("a", "b")], { "method": "csv" })', 'error SERE0025',
    'serialize([()], { "method": "csv" })', 'error SERE0025',
    'serialize([{}], { "method": "csv" })', 'error SERE0025',
    'serialize(({}, {}), { "method": "csv" })', 'error SERE0025',
    'serialize({ "rows": "a" }, { "method": "csv" })', 'error SERE0025',
    'serialize({ "columns": true#0 }, { "method": "csv" })', 'error SERE0025',
    'serialize(["a"], { "method": "csv", "csv-separator": char(10) })', 'error SEPM0016',
    'serialize(["a"], { "method": "csv", "csv-separator": """" })', 'error SEPM0016',
    'serialize(["a"], { "method": "json", "json-node-output-method": "csv" })', 'error SEPM0016',
    { the parameters as an element }
    'serialize(["a", "b"], parse-xml("<serialization-parameters ' +
      'xmlns=''http://www.w3.org/2010/xslt-xquery-serialization''><method value=''csv''/>' +
      '<csv-separator value='';''/></serialization-parameters>")/*) => normalize-space()', 'a;b',
    'serialize(["a", "b,c"], parse-xml("<serialization-parameters ' +
      'xmlns=''http://www.w3.org/2010/xslt-xquery-serialization''><method value=''Q{}csv''/>' +
      '</serialization-parameters>")/*) => normalize-space()', 'a,"b,c"']);
  CheckEqualsStr('error XPST0017', Run('parse-csv("a")', xppXPath31), 'parse-csv in XPath 3.1');
  CheckEqualsStr('error SEPM0016', Run('serialize(1, map { "method": "csv" })', xppXPath31), 'csv in XPath 3.1');
end;

{ fn:hash }
procedure TestHash40;
begin
  CheckCases([
    'string(hash("abc"))', '900150983CD24FB0D6963F7D28E17F72',
    'string(hash("abc", ()))', '900150983CD24FB0D6963F7D28E17F72',
    'string(hash("", "crc-32"))', '00000000',
    'string(hash("input", "CRC-32"))', 'D82832D7',
    'string(hash("ABC", " sha-1 "))', '3C01BDBB26F358BAB27F267924AA2C9A03FCFDB8',
    'string(hash("ABC", "sha-256"))', 'B5D4045C3F466FA91FE2CC6ABE79232A1A57CDF104F7A26E716E0A1E2789DF78',
    'string(hash("ABC", "BLAKE3"))', 'D1717274597CF0289694F75D96D444B992A096F1AFD8E7BBFA6EBB1D360FEDFC',
    { a string is its UTF-8; the binary types; an untyped value }
    'string(hash(codepoints-to-string(233)) = hash(xs:hexBinary("C3A9")))', 'true',
    'string(hash(xs:base64Binary("w6k=")) = hash(xs:hexBinary("C3A9")))', 'true',
    'string(hash(/r/a) = hash("1"))', 'true',
    'string(hash("a") instance of xs:hexBinary)', 'true',
    'string(count((hash(()), hash((), "x"))))', '0',
    'string(hash("a", options := {}) = hash("a"))', 'true',
    'hash("a", "SHA-512")', 'error FOHA0001',
    'hash("a", "MD5", { "salt": "b" })', 'error XPTY0004',
    'hash(1)', 'error XPTY0004']);
end;

{ "cast as" and "castable as" with array and map types }
procedure TestContainerCasts;
begin
  CheckCases([
    'serialize([1, "2", (3, 4)] cast as array(xs:string+), { "method": "adaptive" })', '["1","2",("3","4")]',
    'string(([1, "2"] cast as array(xs:integer))?2 + 1)', '3',
    'string([1, 2] cast as array(*) instance of array(xs:integer))', 'true',
    'string(array:size([["1"], 2] cast as array(array(xs:integer))))', 'error XPTY0004',
    'serialize([["1"], [2]] cast as array(array(xs:integer)), { "method": "adaptive" })', '[[1],[2]]',
    'serialize([["1"], /r/b] cast as array(xs:integer), { "method": "adaptive" })', '[1,20]',
    'serialize({ "1": "2" } cast as map(xs:integer, xs:double), { "method": "adaptive" })', '{1:2.0e0}',
    'local-name-from-QName(([#xml:id] cast as array(xs:QName))?1)', 'id',
    'namespace-uri-from-QName((["u:a"] cast as array(xs:QName))?1)', 'urn:u',
    'string(count(() cast as array(xs:string)?))', '0',
    '() cast as map(*)', 'error XPTY0004',
    '([1], [2]) cast as array(*)', 'error XPTY0004',
    '1 cast as array(*)', 'error XPTY0004',
    '[1] cast as map(*)', 'error XPTY0004',
    '["a"] cast as array(xs:integer)', 'error FORG0001',
    '[(1, 2)] cast as array(xs:integer)', 'error XPTY0004',
    '[/r/a] cast as array(text())', 'error XPTY0004',
    '{ 1: "a", "1": "b" } cast as map(xs:string, xs:string)', 'error XQDY0137',
    '[1] cast as (array(*) | xs:integer)', 'error XPST0080',
    { items that match stay as they are, functions with what they captured }
    'let $x := 5 return (["1", fn() { $x }] cast as array((xs:string | function(*))))?2()', '5',
    '["1", abs#1] cast as array((xs:integer | function(*)))', 'error XPTY0004',
    'string(["1", "x"] castable as array(xs:integer))', 'false',
    'string(["1", "2"] castable as array(xs:integer))', 'true',
    'string(() castable as map(*)?)', 'true',
    'string(() castable as map(*))', 'false',
    'string(["u:a", "nope:a"] castable as array(xs:QName))', 'false',
    'string({ 1: "a", "1": "b" } castable as map(xs:string, xs:string))', 'false',
    { a value without a typed value is not castable, but its own errors stay }
    'string({ "a": 1 } castable as xs:integer)', 'false',
    'string(abs#1 castable as enum("a", "b"))', 'false',
    'string([1] castable as xs:string)', 'true',
    '({} + 1) castable as xs:integer', 'error FOTY0013',
    '{ "a": 1 } cast as xs:integer', 'error FOTY0013',
    { a cast may give a number for a predicate }
    'string(("a", "b")[2 cast as (xs:integer | xs:string)])', 'b',
    'string(("a", "b")[data([2] cast as array(xs:integer))])', 'b']);
  CheckEqualsStr('error XPST0003', Run('[1] cast as array(*)', xppXPath31), 'an array type in XPath 3.1');
  CheckEqualsStr('error XPST0003', Run('map{} castable as map(*)', xppXPath31), 'a map type in XPath 3.1');
  CheckEqualsStr('error FOTY0013', Run('string(map{} castable as xs:integer)', xppXPath31), 'a map in XPath 3.1');
end;

{ S, a type, is a result type within that of the function type B }
procedure Within(const Expected, S, B: string);
begin
  CheckEqualsStr(Expected, Run('string(fn() as ' + S + ' { error() } instance of fn() as ' + B + ')', xppXPath40),
    S + ' within ' + B);
end;

{ the value of Expr, a map, with its order and the types of its numbers }
procedure Gives(const Expected, Expr: string);
begin
  CheckEqualsStr(Expected, Run('serialize(' + Expr + ', { "method": "adaptive" })', xppXPath40), Expr);
end;

{ Simple record types: matching, subtypes, errors in the type }
procedure TestRecordTypes;
var
  Context: TLandrixXmlXPathStaticContext;
  T, P: TLandrixXmlXPathSequenceType;

  procedure TypeName(const Expected, Text: string);
  begin
    CheckEqualsStr(Expected, LandrixXmlXPathSequenceTypeName(LandrixXmlXPathParseSequenceType(U(Text), Context)), Text);
  end;

begin
  CheckCases([
    'string({ "x": 3, "y": 4 } instance of record(x, y))', 'true',
    { the order of the entries does not matter, their number does }
    'string({ "x": 3, "y": 4 } instance of record(y, x))', 'true',
    'string({ "x": 3, "y": 4 } instance of record(x))', 'false',
    'string({ "x": 3 } instance of record(x, y as item()?))', 'false',
    'string({ "x": 3, "z": 4 } instance of record(x, y))', 'false',
    'string({ "x": 3, "y": "a" } instance of record(x as xs:integer, y as xs:integer))', 'false',
    'string({ "x": 3, "y": "a" } instance of record(x as xs:integer, y as xs:string+))', 'true',
    'string({} instance of record())', 'true',
    'string({ "x": 3 } instance of record())', 'false',
    { a field with a string as its name, or that of a keyword }
    'string({ "a b": 1, "as": 2, "x": 3 } instance of record("a b", as as xs:integer, ''x''))', 'true',
    { the keys have to be strings }
    'string({ xs:untypedAtomic("x"): 1 } instance of record(x))', 'false',
    'string({ xs:anyURI("x"): 1 } instance of record(x))', 'false',
    'string({ xs:NCName("x"): 1 } instance of record(x))', 'true',
    'string({ 1: 1 } instance of record("1"))', 'false',
    'string([1] instance of record(x))', 'false',
    'string(1 instance of record())', 'false',
    'string(({ "x": 1 }, { "x": 2 }) instance of record(x)+)', 'true',
    'string(({ "x": 1 }, { "y": 2 }) instance of record(x)+)', 'false',
    { within other types }
    'string({ "x": { "y": [{ "z": 1 }] } } instance of record(x as record(y as array(record(z as xs:integer)))))', 'true',
    'string({ "x": { "y": [{ "z": 1 }] } } instance of record(x as record(y as array(record(z as xs:string)))))', 'false',
    'string({ 1: { "x": 1 } } instance of map(xs:integer, record(x)))', 'true',
    'string({ "x": 1 } instance of (xs:string | record(x)))', 'true',
    { many entries: more, as many with the same keys, as many with one other key }
    'string(map:build(1 to 60, fn($n) { "k" || $n }) instance of record(k1))', 'false',
    'string(map:build(1 to 20, fn($n) { "k" || $n }) instance of record(k1, k2, k3, k4, k5, k6, k7, k8, k9, k10, ' +
      'k11, k12, k13, k14, k15, k16, k17, k18, k19, k20))', 'true',
    'string(map:build(2 to 21, fn($n) { "k" || $n }) instance of record(k1, k2, k3, k4, k5, k6, k7, k8, k9, k10, ' +
      'k11, k12, k13, k14, k15, k16, k17, k18, k19, k20))', 'false',
    'string(({ "x": 1 } treat as record(x))?x)', '1',
    '({ "x": 1 } treat as record(y))?x', 'error XPDY0050',
    { these maps have no label }
    'string({ "x": 3 } instance of record(*))', 'false',
    'string({} instance of record(*))', 'false',
    'string(() instance of record(*)?)', 'true',
    'string([{ "x": 3 }] instance of array((map(*) | record(*))))', 'true',
    { errors in the type }
    '{} instance of record(x, x)', 'error XPST0021',
    '{} instance of record(x, "x")', 'error XPST0021',
    '{} instance of record(u:x)', 'error XPST0003',
    '{} instance of record(x?)', 'error XPST0003',
    '{} instance of record(x, *)', 'error XPST0003',
    '{} instance of record(1)', 'error XPST0003',
    '{} instance of record(x,)', 'error XPST0003',
    '{} instance of map(record(x), item())', 'error XPST0152',
    '{} instance of fn:date-record', 'error XPST0051',
    '{} instance of dateTime-record', 'error XPST0051',
    '{} instance of xs:dateTime-record', 'error XPST0051',
    '{} cast as fn:date-record', 'error XPST0051',
    '{} cast as xs:nope', 'error XQST0052']);
  CheckEqualsStr('error XPST0003', Run('map{} instance of record()', xppXPath31), 'a record type in XPath 3.1');
  CheckEqualsStr('error XPST0003', Run('map{} cast as record()', xppXPath31), 'a cast to a record in XPath 3.1');
  Within('true', 'record(x, y as xs:integer)', 'record(y as xs:decimal, x)');
  Within('true', 'record(x as xs:integer)', 'record(x as xs:integer*)');
  Within('false', 'record(x as xs:integer*)', 'record(x as xs:integer)');
  Within('false', 'record(x)', 'record(x, y)');
  Within('false', 'record(x, y)', 'record(x)');
  Within('false', 'record(x, y)', 'record(x, z)');
  Within('true', 'record()', 'record()');
  Within('true', 'record(x as xs:integer, y as xs:decimal)', 'map(xs:string, xs:decimal)');
  Within('false', 'record(x as xs:integer, y as xs:string)', 'map(xs:string, xs:decimal)');
  Within('true', 'record(x, y)', 'map(xs:anyAtomicType, item()*)');
  Within('false', 'record(x)', 'map(xs:integer, item()*)');
  Within('false', 'record(x)', 'map(xs:NCName, item()*)');
  Within('true', 'record(x)', 'map(*)');
  Within('true', 'record(x as xs:integer)', 'fn(xs:anyAtomicType) as xs:integer?');
  Within('false', 'record(x as xs:integer)', 'fn(xs:anyAtomicType) as xs:integer');
  Within('false', 'record(x as xs:integer)', 'fn(xs:string) as xs:integer?');
  Within('true', 'record(x)', 'function(*)');
  Within('true', 'record(x)', 'item()');
  Within('true', 'record(x)', '(record(x) | xs:string)');
  Within('false', 'record(x)', 'array(*)');
  Within('false', 'record(x)', 'xs:string');
  Within('false', 'map(xs:string, item()*)', 'record(x)');
  Within('false', 'item()', 'record(x)');
  Within('true', 'record(*)', 'record(*)');
  Within('true', 'record(*)', 'map(xs:string, item()*)');
  Within('false', 'record(*)', 'map(xs:string, item())');
  Within('false', 'record(*)', 'record(x)');
  Within('false', 'record(x)', 'record(*)');
  Within('false', 'record()', 'record(*)');
  Context := TLandrixXmlXPathStaticContext.Create;
  try
    Context.Profile := xppXPath40;
    TypeName('record(*)', 'record( * )');
    TypeName('record()?', 'record()?');
    TypeName('record(x, "a ""b" as xs:int*, "1")*', 'record("x" as item()*, ''a "b'' as xs:int*, "1")*');
    { two parts for each field }
    T := LandrixXmlXPathParseSequenceType(U('record(x, y as xs:int?)'), Context);
    Check(T.Kind = xtkRecord, 'the kind of the record type');
    CheckEquals(4, LandrixXmlXPathTypePartCount(T), 'two fields');
    P := LandrixXmlXPathTypePart(T, 2);
    Check((P.Kind = xtkEnum) and (P.LocalName = 'y'), 'the name of the second field');
    P := LandrixXmlXPathTypePart(T, 3);
    Check((P.Kind = xtkAtomic) and (P.AtomicType = xikInt) and (P.Occurrence = xocOptional), 'its type');
    T := LandrixXmlXPathParseSequenceType(U('record()'), Context);
    Check((T.Parts <> nil) and (LandrixXmlXPathTypePartCount(T) = 0), 'no fields');
    T := LandrixXmlXPathParseSequenceType(U('record(*)'), Context);
    Check((T.Parts = nil) and (T.LocalName = ''), 'record(*)');
    T := LandrixXmlXPathParseSequenceType(U('fn:dateTime-record?'), Context);
    Check((T.Kind = xtkRecord) and (T.Parts = nil) and (T.LocalName = 'dateTime-record') and
      (T.NamespaceUri = LandrixXmlXPathFunctionNamespace) and (T.Occurrence = xocOptional), 'a labeled record type');
    CheckEquals(0, LandrixXmlXPathTypePartCount(T), 'its parts');
    CheckEqualsStr('Q{http://www.w3.org/2005/xpath-functions}dateTime-record?', LandrixXmlXPathSequenceTypeName(T),
      'its name');
  finally
    Context.Free;
  end;
end;

{ Values converted to simple record types: the coercion rules, casts }
procedure TestRecordConversions;
begin
  Gives('{"r":0.0e0,"i":1.0e0}', 'let $c as record(r as xs:double, i as xs:double) := { "r": 0, "i": 1 } return $c');
  { the entries keep their order, the missing fields follow in that of the type }
  Gives('{"c":3,"a":1,"b":(),"d":()}', '{ "c": 3, "a": 1 } coerce as record(a, b, c as xs:integer, d)');
  Gives('{"b":1,"a":2}', '{ "b": 1, "a": 2 } coerce as record(a, b)');
  Gives('{"x":1}', '{ xs:untypedAtomic("x"): 1 } coerce as record(x)');
  Gives('{"x":[1.0e0]}', '{ "x": [/r/a] } coerce as record(x as array(xs:double))');
  Gives('{"x":{"y":1.0e0,"z":()}}', '{ "x": { "y": 1 } } coerce as record(x as record(y as xs:double, z))');
  Gives('{"x":-1,"y":1}', '{ "x": -1, "y": 1 } coerce as (record(x as xs:positiveInteger, y as xs:negativeInteger) | ' +
    'record(y as xs:positiveInteger, x as xs:negativeInteger))');
  { an entry that is no field is an error, a cast leaves it out }
  CheckCases([
    '{ "x": 1, "z": 2 } coerce as record(x)', 'error XPTY0004',
    '{ "x": 1, 1: 2 } coerce as record(x, "1")', 'error XPTY0004',
    '{ "x": 1 } coerce as record()', 'error XPTY0004',
    '{ "x": 1 } coerce as record(x, y as xs:integer)', 'error XPTY0004',
    '{ "x": "a" } coerce as record(x as xs:integer)', 'error XPTY0004',
    '{ "x": 1 } coerce as record(*)', 'error XPTY0004',
    '[1] coerce as record(x)', 'error XPTY0004',
    '1 coerce as record(x)', 'error XPTY0004',
    'string(xs:untypedAtomic("x") ! { .: 1 } ! (. coerce as record(x)) ! (. instance of record(x)))', 'true',
    { parameters and results }
    'string((fn($p as record(size as xs:double)) as xs:double { $p?size + 1 })({ "size": 12 }) instance of xs:double)',
    'true',
    'string((fn() as record(a as xs:integer?, b as xs:integer?) { { "b": 1 } })() => map:size())', '2',
    '(fn($p as record(a)) { 1 })({ "b": 1 })', 'error XPTY0004',
    'string(let ${ $x, $z } as record(x, y) := { "x": 1, "y": 2 } return count($z))', '0',
    'string(let $r as record(x, y) := { "x": 1, "y": 2 } return count($r?w))', '0',
    'string(some $m as record(k, v) in ({ "k": 1, "v": 2 }, { "k": 3, "v": 3 }) satisfies $m?k eq $m?v)', 'true',
    { a function in a field }
    'string(({ "f": fn($n) { $n + 1 } } coerce as record(f as fn(xs:double) as xs:double))?f(1) instance of xs:double)',
    'true']);
  Gives('{"x":"1","y":()}', '{ "z": 0, "x": 1 } cast as record(y, x as xs:string)');
  Gives('{"first":"John","last":"Smith","title":()}',
    '{ "first": "John", "middle": "Ignatius", "last": "Smith" } cast as record(title, first, last)');
  Gives('[{"x":1}]', '[{ "x": "1", "y": 2 }] cast as array(record(x as xs:integer))');
  Gives('{1:{"x":(1,2)}}', '{ "1": { "x": ("1", 2) } } cast as map(xs:integer, record(x as xs:integer+))');
  Gives('{}', '{ "x": 1 } cast as record()');
  CheckCases([
    '{ "x": 1 } cast as record(*)', 'error XPTY0004',
    '{ "x": 1 } cast as record(x as xs:date)', 'error XPTY0004',
    '{ "x": "a" } cast as record(x as xs:integer)', 'error FORG0001',
    '{ "x": (1, 2) } cast as record(x as xs:string)', 'error XPTY0004',
    '{ "x": 1 } cast as record(y as xs:integer)', 'error XPTY0004',
    '() cast as record(x)', 'error XPTY0004',
    'string(count(() cast as record(x)?))', '0',
    '[1] cast as record(x)', 'error XPTY0004',
    '{ "x": 1 } cast as (record(x) | xs:string)', 'error XPST0080',
    'string({ "x": "1", "y": 2 } castable as record(x as xs:integer))', 'true',
    'string({ "x": "a" } castable as record(x as xs:integer))', 'false',
    'string({ "x": 1 } castable as record(*))', 'false',
    'string([1] castable as record(x))', 'false']);
end;

{ The records that the built-in functions give: each has its label and the
  declared fields, in their order }
procedure TestBuiltinRecords;
const
  Results: array[0..17] of string = (
    'parse-uri("http://u@h:80/a/b?q=1#f")', 'uri-structure-record',
    'schema-type(#xs:integer)', 'schema-type-record',
    'schema-type(#xs:numeric)', 'schema-type-record',
    'atomic-type-annotation(1)', 'schema-type-record',
    'regex("(a)(?<n>b)?", "i")', 'compiled-regex-record',
    'matching-segments("abca", "(a)(?<n>b)?")[1]', 'matching-segment-record',
    'matching-segments("abca", "(a)(?<n>b)?")[1]?groups?n', 'captured-group-record',
    'parts-of-dateTime(xs:date("2026-09-13"))', 'dateTime-record',
    'random-number-generator(1)', 'random-number-generator-record');
var
  I, N, Seen: Integer;
  LocalName, Fields, Names: string;
begin
  Seen := 0;
  for I := 0 to High(Results) div 2 do
  begin
    N := 1;
    while LandrixXmlXPathRecordType(N, LocalName, Fields) and (LocalName <> Results[2 * I + 1]) do
      Inc(N);
    CheckEqualsStr(Results[2 * I + 1], LocalName, 'a known type');
    { the fields: a simple record type, which a record matches by its entries }
    CheckEqualsStr('true true false', Run('let $r := ' + Results[2 * I] + ' return $r instance of fn:' + LocalName +
      ' || " " || $r instance of ' + Fields + ' || " " || $r instance of fn:location-record', xppXPath40), Results[2 * I]);
    { the coercion of its entries keeps them and gives the declared order }
    Names := 'string-join(map:keys($r), " ")';
    CheckEqualsStr('true', Run('string(let $r := ' + Results[2 * I] + ' let $s as fn:' + LocalName +
      ' := map:merge($r) return ' + Names + ' eq string-join(map:keys($s), " "))', xppXPath40), Results[2 * I]);
  end;
  { every type of the table can be read, and names itself }
  N := 1;
  while LandrixXmlXPathRecordType(N, LocalName, Fields) do
  begin
    CheckEqualsStr('false', Run('string({} instance of ' + Fields + ')', xppXPath40), LocalName);
    CheckEqualsStr('false', Run('string({} instance of fn:' + LocalName + ')', xppXPath40), LocalName);
    Inc(N);
    Inc(Seen);
  end;
  CheckEquals(17, Seen, 'the labeled record types');
  CheckCases([
    'string(divide-decimals(10, 3, 1) instance of fn:division-record)', 'true',
    'string(random-number-generator(1)?next()?next() instance of fn:random-number-generator-record)', 'true',
    'string(random-number-generator(1)?next instance of fn() as fn:random-number-generator-record)', 'true',
    'string(schema-type(#xs:int)?base-type() instance of fn:schema-type-record)', 'true',
    'string(schema-type(#xs:int)?base-type instance of fn() as fn:schema-type-record?)', 'true',
    'string(schema-type(#xs:numeric)?members() instance of fn:schema-type-record+)', 'true',
    'string(regex("b")?matching-segments("abc") instance of fn:matching-segment-record)', 'true',
    'string(count(schema-type(#xs:int)?simple-content-type))', '0',
    { the declared types }
    'string(parts-of-dateTime#1 instance of fn((xs:dateTime | xs:date | xs:time | xs:gYear | xs:gYearMonth | ' +
      'xs:gMonth | xs:gMonthDay | xs:gDay)?) as fn:dateTime-record?)', 'true',
    'string(parts-of-dateTime#1 instance of fn((xs:dateTime | xs:date | xs:time | xs:gYear | xs:gYearMonth | ' +
      'xs:gMonth | xs:gMonthDay | xs:gDay)?) as fn:division-record?)', 'false',
    'string(sort-by(?, ?) instance of fn(item()*, fn:sort-key-record*) as item()*)', 'true',
    'string(random-number-generator#0 instance of fn() as fn:random-number-generator-record)', 'true',
    'string(parse-uri(?, ?) instance of fn(xs:string?, map(*)?) as record(*)?)', 'true',
    { their names }
    'type-of(parse-uri("a"))', 'Q{http://www.w3.org/2005/xpath-functions}uri-structure-record',
    'type-of((divide-decimals(1, 1), {}))', '(Q{http://www.w3.org/2005/xpath-functions}division-record|map(*))+',
    { a map as an argument, its entries converted }
    'string(build-dateTime({ "day": 5, "month": 4.0 }))', '--04-05',
    'build-uri({ "scheme": "http", "host": "h", "path": "/a" })', 'http://h/a',
    'build-dateTime({ "years": 2026 })', 'error XPTY0004',
    'build-uri({ "port": "80" })', 'error XPTY0004',
    'string-join(sort-by((3, 1, 2), { "order": "descending" }) ! string(.))', '321',
    'sort-by((3, 1), { "order": "down" })', 'error XPTY0004',
    'sort-by((3, 1), { "keys": string#1 })', 'error XPTY0004']);
  { without a label in XPath 3.1 }
  CheckEqualsStr('3 0', Run('let $r := random-number-generator(1) return concat(map:size($r), " ", count($r?take))',
    xppXPath31), 'a random number generator in XPath 3.1');
  CheckEqualsStr('error XPST0051', Run('random-number-generator(1) instance of fn:random-number-generator-record',
    xppXPath31), 'a labeled record type in XPath 3.1');
end;

{ Labeled record types: matching, subtypes, conversions, what keeps the
  label and what loses it, records as functions }
procedure TestLabeledRecords;
const
  R = 'let $r := divide-decimals(10, 3) return ';
  Labeled = ' instance of record(*))';
begin
  CheckCases([
    R + 'string($r' + Labeled, 'true',
    R + 'string($r instance of fn:division-record)', 'true',
    R + 'string($r instance of Q{http://www.w3.org/2005/xpath-functions}division-record)', 'true',
    R + 'string($r instance of fn:dateTime-record)', 'false',
    R + 'string($r instance of record(remainder, quotient))', 'true',
    R + 'string($r instance of map(xs:string, xs:decimal))', 'true',
    R + 'string(($r, $r) instance of (xs:string | fn:division-record)+)', 'true',
    R + 'string([$r] instance of array(fn:division-record))', 'true',
    'string({ "quotient": 3.0, "remainder": 1.0 } instance of fn:division-record)', 'false',
    { what gives the same record keeps the label }
    R + 'string(($r treat as map(*))' + Labeled, 'true',
    R + 'string(($r treat as fn:division-record)?quotient)', '3',
    R + 'string(($r coerce as map(*))' + Labeled, 'true',
    R + 'string(($r cast as map(*))' + Labeled, 'true',
    R + 'string(($r cast as record(*))?remainder)', '1',
    R + 'string($r cast as fn:division-record' + Labeled, 'true',
    R + 'string(([$r] cast as array(record(quotient, remainder)))?1' + Labeled, 'true',
    R + 'string(({ "a": $r })?a' + Labeled, 'true',
    { a map made of it has none }
    R + 'string(($r cast as map(xs:string, xs:decimal))' + Labeled, 'false',
    R + 'string(($r cast as record(quotient, remainder))' + Labeled, 'false',
    R + 'string({ $r }' + Labeled, 'false',
    R + 'string(map:merge($r)' + Labeled, 'false',
    R + 'string(map:merge(($r, {}))' + Labeled, 'false',
    R + 'string(map:merge(({}, $r))' + Labeled, 'false',
    R + 'string(map:merge(($r, {}), { "duplicates": "use-last" })' + Labeled, 'false',
    R + 'string(map:merge($r, { "duplicates": fn($a, $b) { $a } })' + Labeled, 'false',
    R + 'string(map:put($r, "quotient", 1.0)' + Labeled, 'false',
    R + 'string(map:remove($r, ())' + Labeled, 'false',
    R + 'string(map:remove($r, "x")' + Labeled, 'false',
    R + 'string(map:remove($r, "quotient")' + Labeled, 'false',
    R + 'string(map:filter($r, fn($k, $v) { true() })' + Labeled, 'false',
    R + 'string(map:entries($r)' + Labeled, 'false',
    { and the record is unchanged }
    R + 'string(map:size(map:remove($r, "quotient")) + map:size($r))', '3',
    R + 'string(count($r cast as map(xs:string, xs:decimal)) || $r instance of record(*))', '1true',
    R + 'string($r castable as record(quotient, remainder) || $r instance of record(*))', 'truetrue',
    'string(map:merge(parse-uri("a?b=1")) => map:put("x", 1) => map:size())', '15',
    { the entries are what counts elsewhere }
    R + 'string(deep-equal($r, { "remainder": 1.0, "quotient": 3.0 }))', 'true',
    R + 'serialize($r, { "method": "json" })', '{"quotient":3,"remainder":1}',
    { a key that is no field: an error for a record only, not in map:get }
    R + '$r("x")', 'error XPTY0004',
    R + '$r(1)', 'error XPTY0004',
    R + '$r?x', 'error XPTY0004',
    R + '$r?(("quotient", "x"))', 'error XPTY0004',
    R + 'let $k := "x" return $r?$k', 'error XPTY0004',
    R + 'let ${ $x } := $r return count($x)', 'error XPTY0004',
    R + 'string(let ${ $remainder } := $r return $remainder)', '1',
    R + 'string(count(map:get($r, "x")))', '0',
    R + 'string(map:contains($r, "x"))', 'false',
    R + 'string(count(map:merge($r)?x))', '0',
    R + 'string(count(($r cast as record(quotient, remainder))?x))', '0',
    R + 'string($r?*  => sum())', '4',
    R + 'string($r?(xs:untypedAtomic("quotient")))', '3',
    { as a function }
    R + 'string($r instance of fn(*))', 'true',
    R + 'string($r instance of fn(xs:anyAtomicType) as item()*)', 'true',
    R + 'string($r instance of fn(enum("quotient", "remainder")) as item()*)', 'true',
    R + 'string($r instance of fn(enum("remainder", "quotient")) as item()*)', 'true',
    R + 'string($r instance of fn(enum("quotient")) as item()*)', 'false',
    R + 'string($r instance of fn(enum("quotient", "remainder", "x")) as item()*)', 'false',
    R + 'string($r instance of fn(enum("quotient", "remainder")) as xs:decimal)', 'false',
    'string({ "a": 1 } instance of fn(enum("a", "b")) as item()*)', 'false',
    R + 'string($r(?) instance of fn(enum("quotient", "remainder")) as item()*)', 'true',
    R + 'string($r(?)("remainder"))', '1',
    R + '$r(?)("x")', 'error XPTY0004',
    R + 'partial-apply($r, { 1: "x" })', 'error XPTY0004',
    R + 'string-join(("quotient", "remainder") ! $r(.) ! string(.), " ")', '3 1',
    { conversions }
    '{ "quotient": 1.0 } coerce as fn:division-record', 'error XPTY0004',
    '{ "quotient": 1, "remainder": 0, "x": 1 } coerce as fn:division-record', 'error XPTY0004',
    '{ "quotient": "1", "remainder": 0 } coerce as fn:division-record', 'error XPTY0004',
    '{ "year": 1 } coerce as record(*)', 'error XPTY0004',
    '{ "year": 1 } cast as record(*)', 'error XPTY0004',
    '1 cast as fn:division-record', 'error XPTY0004',
    '() cast as fn:division-record', 'error XPTY0004',
    'string(count(() cast as fn:division-record?))', '0',
    'string({ "quotient": 1 } castable as fn:division-record)', 'false',
    'string({ "quotient": 1, "remainder": "2", "x": 3 } castable as fn:division-record)', 'true',
    '1 cast as (fn:division-record | xs:string)', 'error XPST0080',
    '(fn($d as fn:dateTime-record) { $d?hour })({ "year": 1 })', 'error XPTY0004',
    'string((fn($d as fn:dateTime-record) { map:size($d) })({ "year": 1 }))', '7',
    'string((fn() as fn:division-record { { "quotient": 1, "remainder": 0 } })()' + Labeled, 'true',
    { a record of one type is a map for another one }
    R + '$r coerce as fn:dateTime-record', 'error XPTY0004',
    R + 'string(map:size($r cast as fn:dateTime-record))', '7',
    { a field whose type is the type itself }
    'let $g as fn:random-number-generator-record := { "number": 1, "next": fn() { random-number-generator(2) }, ' +
    '"permute": reverse#1, "take": fn($n) { 1e0 } } return string($g?next()?next() instance of ' +
    'fn:random-number-generator-record)', 'true',
    'let $g as fn:random-number-generator-record := { "number": 1, "next": fn() { {} }, "permute": reverse#1, ' +
    '"take": fn($n) { 1e0 } } return $g?next()', 'error XPTY0004']);
  { the order of the type, the missing fields too }
  Gives('{"quotient":1,"remainder":2}', '{ "remainder": 2.0, "quotient": 1.0 } coerce as fn:division-record');
  Gives('{"key":(),"collation":"c","order":"ascending"}',
    '{ "order": "ascending", "collation": "c" } coerce as fn:sort-key-record');
  Gives('{"year":2026,"month":9,"day":(),"hours":(),"minutes":(),"seconds":(),"timezone":()}',
    '{ "month": "9", "x": 0, "year": "2026" } cast as fn:dateTime-record');
  Within('true', 'fn:division-record', 'fn:division-record');
  Within('false', 'fn:division-record', 'fn:dateTime-record');
  Within('true', 'fn:division-record', 'record(*)');
  Within('false', 'record(*)', 'fn:division-record');
  Within('false', 'fn:division-record', 'record(quotient, remainder)');
  Within('false', 'record(quotient as xs:decimal, remainder as xs:decimal)', 'fn:division-record');
  Within('true', 'fn:division-record', 'map(xs:string, item()*)');
  Within('true', 'fn:division-record', 'map(*)');
  Within('false', 'fn:division-record', 'map(xs:string, xs:decimal)');
  Within('false', 'map(*)', 'fn:division-record');
  Within('true', 'fn:division-record', 'fn(*)');
  Within('true', 'fn:division-record', '(xs:string | record(*))');
  Within('false', 'fn:division-record', 'array(*)');
end;

{ A JNode as the value of a variable of XPath 3.1: no node there }
procedure TestJNodeInOldProfile;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator, Other: TLandrixXmlXPathEvaluator;
  Made, Read, Read40, Closure: TLandrixXmlXPathExpression;
  R, Q: Integer;
  S: string;
begin
  Context := nil;
  Evaluator := nil;
  Other := nil;
  Made := nil;
  Read := nil;
  Read40 := nil;
  Closure := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<r/>'));
    Context := TLandrixXmlXPathStaticContext.Create;
    Context.Profile := xppXPath40;
    Made := TLandrixXmlXPathExpression.Create(U('jtree([1])'), Context);
    R := Context.DeclareVariable('r');
    Q := Context.DeclareVariable('q');
    Read40 := TLandrixXmlXPathExpression.Create(U('count(distinct-ordered-nodes(($r, $q)))'), Context);
    Closure := TLandrixXmlXPathExpression.Create(U('count(transitive-closure($q, fn($n) { ($r, $n) }))'), Context);
    Context.Profile := xppXPath31;
    Read := TLandrixXmlXPathExpression.Create(U('has-children($r)'), Context);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Evaluator.SetGlobalCount(Context.VariableCount);
    Evaluator.BindValue(R, Evaluator.EvaluateSequence(Made, 0));
    try
      S := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Read, 0));
    except
      on E: ELandrixXmlXPathError do
        S := E.XPathCode;
    end;
    CheckEqualsStr('XPTY0004', S, 'has-children() of a JNode in XPath 3.1');
    { of another evaluator, whose numbers of trees are its own }
    Other := TLandrixXmlXPathEvaluator.Create(Tree);
    Other.SetGlobalCount(Context.VariableCount);
    Evaluator.BindValue(Q, Other.EvaluateSequence(Made, 0));
    try
      S := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Read40, 0));
    except
      on E: ELandrixXmlXPathError do
        S := E.XPathCode;
    end;
    CheckEqualsStr('FOER0000', S, 'a JNode of another evaluator');
    try
      S := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Closure, 0));
    except
      on E: ELandrixXmlXPathError do
        S := E.XPathCode;
    end;
    CheckEqualsStr('FOER0000', S, 'transitive-closure() of a JNode of another evaluator');
  finally
    Evaluator.Free;
    Other.Free;
    Read.Free;
    Read40.Free;
    Closure.Free;
    Made.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ A record of XPath 4.0 as the value of a variable of XPath 3.1: a map }
procedure TestRecordInOldProfile;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Made, Read: TLandrixXmlXPathExpression;
  R: Integer;
begin
  Context := nil;
  Evaluator := nil;
  Made := nil;
  Read := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<r/>'));
    Context := TLandrixXmlXPathStaticContext.Create;
    Context.Profile := xppXPath40;
    Made := TLandrixXmlXPathExpression.Create(U('divide-decimals(10, 3)'), Context);
    R := Context.DeclareVariable('r');
    Context.Profile := xppXPath31;
    Read := TLandrixXmlXPathExpression.Create(U('concat($r?quotient, count($r?x), count($r("x")))'), Context);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Evaluator.SetGlobalCount(Context.VariableCount);
    Evaluator.BindValue(R, Evaluator.EvaluateSequence(Made, 0));
    CheckEqualsStr('300', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Read, 0)), 'a record in XPath 3.1');
  finally
    Evaluator.Free;
    Read.Free;
    Made.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ E1 but with E2 (section 4.15.4) }
procedure TestButWith;
const
  D = 'let $d := parts-of-dateTime(xs:date("2026-09-13")) return ';
begin
  CheckCases([
    D + 'string(($d but with { "year": 2027 }) => build-dateTime())', '2027-09-13',
    D + 'string(($d but with { "year": 2027 }) instance of fn:dateTime-record)', 'true',
    { from left to right; the record itself stays as it is }
    D + 'string(build-dateTime($d but with { "year": 1, "day": 2 } but with { "year": 2027 }) || build-dateTime($d))',
    '2027-09-022026-09-13',
    D + 'string(($d but with {}) instance of record(*))', 'true',
    D + 'string(map:size($d but with { "day": () }))', '7',
    { the coercion rules }
    D + 'string(($d but with { "year": 2027.0 })?year instance of xs:integer)', 'true',
    D + 'string(($d but with { xs:untypedAtomic("year"): xs:untypedAtomic("3") })?year)', '3',
    D + 'string(($d but with (parts-of-dateTime(xs:date("2027-01-01")) cast as map(*)))?day)', '1',
    D + '$d but with { "year": "2027" }', 'error XPTY0004',
    D + '$d but with { "years": 2027 }', 'error XPTY0004',
    D + '$d but with { 1: 2027 }', 'error XPTY0004',
    D + '$d but with ()', 'error XPTY0004',
    D + '$d but with ({}, {})', 'error XPTY0004',
    D + '$d but with 1', 'error XPTY0004',
    D + '($d, $d) but with {}', 'error XPTY0004',
    '() but with {}', 'error XPTY0004',
    '{ "year": 1 } but with {}', 'error XPTY0004',
    'divide-decimals(1, 1) but with { "quotient": () }', 'error XPTY0004',
    { the precedence }
    D + 'string(($d treat as record(*) but with { "year": 1 } treat as map(*))?year)', '1',
    D + '$d but with { "year": 1 } instance of record(*)', 'error XPTY0004',
    D + 'string((() otherwise $d but with { "year": 1 })?year)', '1',
    D + 'string(count(($d but with { "year": 1 }, 2)))', '2',
    { with the focus and in a loop }
    D + 'string-join((1 to 3) ! ($d but with { "year": . })?year ! string(.))', '123',
    D + 'string-join(for $y in 1 to 3 return string(($d but with { "year": $y })?year))', '123',
    D + 'string-join(for $y in 1 to 3 return string(($d but with { "year": 2 * 2 })?year))', '444',
    D + 'string(op("but with")($d, { "year": 1 })?year)', '1',
    { names }
    'string(count(/r/but))', '0',
    D + '$d but { "year": 1 }', 'error XPST0003',
    D + '$d but without { "year": 1 }', 'error XPST0003',
    D + '$d but with', 'error XPST0003']);
  CheckEqualsStr('error XPST0003', Run('map{} but with map{}', xppXPath31), 'but with in XPath 3.1');
end;

{ A nested record type is a level of MaxDepth }
procedure TestRecordDepth;
const
  Levels = 60;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Value, TypeText: string;
  I: Integer;

  function Evaluated(const Expr: string; Depth: Integer): string;
  var
    X: TLandrixXmlXPathExpression;
  begin
    Evaluator.MaxDepth := Depth;
    X := TLandrixXmlXPathExpression.Create(U(Expr), Context);
    try
      try
        Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(X, 0));
      except
        on E: ELandrixXmlXPathError do
          Result := 'error ' + E.XPathCode;
      end;
    finally
      X.Free;
    end;
  end;

begin
  Value := '1';
  TypeText := 'xs:integer';
  for I := 1 to Levels do
  begin
    Value := '{ "x": ' + Value + ' }';
    TypeText := 'record(x as ' + TypeText + ')';
  end;
  Context := nil;
  Evaluator := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<r/>'));
    Context := TLandrixXmlXPathStaticContext.Create;
    Context.Profile := xppXPath40;
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    CheckEqualsStr('true', Evaluated('string(' + Value + ' instance of ' + TypeText + ')', Levels + 5), 'deep enough');
    CheckEqualsStr('error FOER0000', Evaluated('string(' + Value + ' instance of ' + TypeText + ')', Levels - 5),
      'too deep to match');
    { with a field missing at every level no level matches: only the
      conversion goes down }
    TypeText := StringReplace(TypeText, 'record(', 'record(y, ', [rfReplaceAll]);
    CheckEqualsStr('true', Evaluated('string(exists(' + Value + ' coerce as ' + TypeText + '))', Levels + 5),
      'deep enough to convert');
    CheckEqualsStr('error FOER0000', Evaluated('string(exists(' + Value + ' coerce as ' + TypeText + '))', Levels - 5),
      'too deep to convert');
  finally
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ A string without a prefix cast to xs:QName is in the default namespace
  for elements and types (XPath 4.0 only; not by parse-QName), and "+INF"
  is an xs:numeric there }
procedure TestScalarCasts;

  procedure InNamespace(const Uri, Expected, Expr: string; Profile: TLandrixXmlXPathProfile);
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
      Tree.LoadFromUtf8(U('<r a="n"/>'));
      Context := TLandrixXmlXPathStaticContext.Create;
      Context.Profile := Profile;
      Context.DefaultElementNamespace := U(Uri);
      Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
      X := TLandrixXmlXPathExpression.Create(U(Expr), Context);
      CheckEqualsStr(Expected, LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(X, 0)), Expr + ' with ' + Uri);
    finally
      X.Free;
      Evaluator.Free;
      Context.Free;
      Tree.Free;
    end;
  end;

begin
  InNamespace('urn:d', 'urn:d', 'namespace-uri-from-QName(xs:QName("n"))', xppXPath40);
  InNamespace('urn:d', 'urn:d', 'namespace-uri-from-QName("n" cast as Q{http://www.w3.org/2001/XMLSchema}QName)',
    xppXPath40);
  InNamespace('urn:d', 'urn:d', 'namespace-uri-from-QName(xs:QName(/*/@a))', xppXPath40);
  InNamespace('urn:d', 'urn:d', 'namespace-uri-from-QName(("n" ! xs:QName#1(.)))', xppXPath40);
  InNamespace('urn:d', '', 'namespace-uri-from-QName(parse-QName("n"))', xppXPath40);
  InNamespace('##any', '', 'namespace-uri-from-QName(xs:QName("n"))', xppXPath40);
  InNamespace('', '', 'namespace-uri-from-QName(xs:QName("n"))', xppXPath40);
  InNamespace('urn:d', '', 'namespace-uri-from-QName(xs:QName("n"))', xppXPath31);
  InNamespace('urn:d', '', 'namespace-uri-from-QName(xs:QName("n"))', xppXPath20);
  CheckCases([
    'string("+INF" cast as xs:numeric)', 'INF',
    'string(xs:numeric(" +INF "))', 'INF',
    'string(xs:numeric(xs:untypedAtomic("+INF")) instance of xs:double)', 'true',
    'string("+INF" castable as xs:numeric)', 'true',
    'string("+INF" cast as (xs:boolean | xs:numeric))', 'INF',
    'string((["+INF"] cast as array(xs:numeric))?1)', 'INF',
    'string(xs:numeric(2.5) instance of xs:decimal)', 'true',
    'xs:numeric("x")', 'error FORG0001',
    'xs:numeric(xs:date("2000-01-01"))', 'error FORG0001',
    'string([1, 2] castable as xs:integer)', 'false',
    'string([[5]] castable as xs:integer)', 'true']);
  CheckEqualsStr('error FORG0001', Run('xs:numeric("+INF")', xppXPath31), '+INF in XPath 3.1');
  CheckEqualsStr('false', Run('string("+INF" castable as xs:numeric)', xppXPath31), '+INF castable in XPath 3.1');
end;

{ A cast to a choice type may give a number: after an error on an earlier
  sibling a later predicate of a pattern with one matches nothing, as in
  TestPatternNumericComponents (LandrixXmlTestXPathEval) }
procedure TestPatternNumericCasts;
const
  Casts: array[0..1] of string = ('1 cast as (xs:integer | xs:string)', '1 cast as xs:integer');
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  X: TLandrixXmlXPathExpression;
  I: Integer;
begin
  X := nil;
  Evaluator := nil;
  Context := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<r><a k="bad"/><a k="5"/></r>'));
    Context := TLandrixXmlXPathStaticContext.Create;
    Context.Profile := xppXPath40;
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    for I := 0 to High(Casts) do
    begin
      X.Free;
      X := nil;
      X := TLandrixXmlXPathExpression.Create(U('//a[xs:integer(@k) gt 0][' + Casts[I] + ']'), Context);
      CheckEquals(0, Evaluator.EvaluatePattern(X, 0).Count, Casts[I]);
    end;
  finally
    X.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ The functions after xfnXsENTITIES exist in xppXPath40 only: in static
  calls, as references and for function-lookup }
{ The functions that use regular expressions with the constructs of
  XPath 4.0, and fn:regex. }
procedure TestRegex40;
const
  { the lookahead groups of a match behind its other content }
  Outline = 'function($r) { string-join($r/*/(name() || "(" || string-join(node()/(name() || @nr || @name || ":" || .), ' +
    '"|") || ")" || string-join(*[name() = "lookahead-group"]/(@nr || @name || "=" || @value || "@" || @position))), ' +
    '" ") }';
var
  P: TLandrixXmlXPathProfile;
begin
  CheckCases([
    'string(matches("ab", "a(?=b)"))', 'true',
    'string(matches("ab", "a(?!b)"))', 'false',
    'string(matches("abcabc", "(?<x>abc)\k<x>"))', 'true',
    'string(matches("ab", "a#c#b", "c"))', 'true',
    'matches("ab", "a(?=")', 'error FORX0002',
    'matches("ab", "^*")', 'error FORX0002',
    'matches("ab", "a", "C")', 'error FORX0001',
    'matches("ab", string-join((1 to 1001) ! ("(?<n" || . || ">)")))', 'error FOER0000',
    'matches(string-join((1 to 40) ! "a"), "^(?=(a+)+b)")', 'error FOER0000',
    { replace }
    'replace("abcd!", "[a-z](?=.*(.)$)", "$0$1")', 'a!b!c!d!!',
    'replace("In the word", "\b", "|")', '|In| |the| |word|',
    'replace("2026-06-25", "(?<y>\d{4})-(?<m>\d{2})-(?<d>\d{2})", "$<d>/$<m>/$<y>$1")', '25/06/20262026',
    'replace("ab", "(?<x>a)|(?<y>b)", "[$<x>$<y>$2]")', '[a][bb]',
    'replace("a", "(?<x>a)", "\$<x>$<x>\\$<x>")', '$<x>a\a',
    'replace("a", "(?<x>a)", "$<x>", "q")', 'a',
    'replace("(?<x>a)", "(?<x>a)", "$<x>", "q")', '$<x>',
    'replace("a", "(?<x>a)", "$<y>")', 'error FORX0004',
    'replace("a", "(?<x>a)", "$<x")', 'error FORX0004',
    'replace("a", "(?<x>a)", "$<>")', 'error FORX0004',
    'replace("a", "(a)", "$<1>")', 'error FORX0004',
    'replace("b", "(?<x>a)", "$<y>")', 'error FORX0004',
    'replace("42 plus 7", "(?<a>\d+) plus (?<b>\d+)", function($s, $g) { $g?a + $g?b })', '49',
    'replace("ab", "(?<x>a)(b)(c)?", function($s, $g) { string-join(map:keys($g), ",") })', 'x,2',
    { the keys are known before the first call, which uses the evaluator }
    'replace("aa", "(?<x>a)", function($s, $g) { string(count((1 to 1100)[matches("x", "x" || .)])) || $g?x })', '0a0a',
    { tokenize and matching-segments }
    'string-join(tokenize("a,b,c", "(?<=,)"), "|")', 'a,|b,|c',
    'string-join(tokenize("Do not eat", "\b"), "|")', 'Do| |not| |eat',
    'string-join(matching-segments("ab1", "(?<l>[a-z]+)(?=(\d))") ! (map:keys(?groups), ?groups?*?nr, ' +
      '?groups?*!count(?name), ?groups?*?value, ?groups?*?position, ?substring), " ")', 'l 2 1 2 1 0 ab 1 1 3 ab',
    'string(matching-segments("a", "(?<l>a)")?groups?l?name instance of xs:string)', 'true',
    { analyze-string }
    Outline + '(analyze-string("Chapter 5", "(Chapter|Part)(?=\s+([0-9]+))"))',
      'match(group1:Chapter|lookahead-group2:)2=5@9 non-match(: 5)',
    Outline + '(analyze-string("we go", "\b(?=(?<w>\w+))"))',
      'match(lookahead-group1w:)1w=we@1 non-match(:we ) match(lookahead-group1w:)1w=go@4 non-match(:go)',
    Outline + '(analyze-string("ab", "(?<x>a)((?=(c)|(b)).)"))',
      'match(group1x:a|group2:b|lookahead-group4:)4=b@2',
    { a group in a lookahead does not take the place of another }
    Outline + '(analyze-string("ab", "(?=(ab))(a)(b)"))', 'match(group2:a|group3:b|lookahead-group1:)1=ab@1',
    'string(analyze-string("ab", "(?=(b|a))(?<n>a)")/*[1]/*[1]/@name)', 'n',
    { regex }
    'string-join(map:keys(regex("a")), " ")',
      'pattern flags matches tokenize replace analyze-string matching-segments',
    'regex("a", "i")?flags || regex("b", ())?flags || regex("c")?pattern', 'ic',
    'string-join(("alpha", "beta")[regex("^a.*a$")?matches(.)])', 'alpha',
    'regex("A", "i")?replace("banana", "o")', 'bonono',
    'regex("a")?replace("banana", ())', 'bnn',
    'regex("(?<n>[0-9]+)")?replace("Chapter 9", function($m, $g) { $g?n + 1 })', 'Chapter 10',
    'string-join(regex(" ")?tokenize("a b c"), "|")', 'a|b|c',
    'string(count(regex("a(?=(.))")?matching-segments("banana")))', '2',
    'string(regex("a")?analyze-string("banana") => count())', '1',
    'string-join(for-each(("ab", "c"), regex("b")?matches) ! string(.), " ")', 'true false',
    'string(function-arity(regex("b")?replace))', '2',
    'string(regex("b")?matches instance of function(xs:string) as xs:boolean)', 'true',
    'string(regex("b")?matches instance of function(xs:string?) as xs:boolean)', 'false',
    'regex("a")?matches(())', 'error XPTY0004',
    'regex("a")?matches("a", "b")', 'error XPTY0004',
    'regex("a")?replace((), "b")', 'error XPTY0004',
    'regex(())', 'error XPTY0004',
    'regex("(")', 'error FORX0002',
    'regex("a", "z")', 'error FORX0001',
    'regex(pattern := "a", flags := "q")?flags', 'q']);
  { the older profiles }
  for P := xppXPath20 to xppXPath31 do
  begin
    CheckEqualsStr('error FORX0002', Run('matches("ab", "a(?=b)")', P), 'a lookahead');
    CheckEqualsStr('error FORX0001', Run('matches("ab", "a", "c")', P), 'the flag c');
    CheckEqualsStr('error FORX0004', Run('replace("ab", "(a)", "$<x>")', P), 'a name in replace');
    CheckEqualsStr('true', Run('string(matches("ab", "^?a"))', P), 'a quantifier after ^');
  end;
end;

procedure TestNewFunctionProfiles;
var
  Id: TLandrixXmlXPathFunctionId;
  P: TLandrixXmlXPathProfile;
  A, Count, Colon: Integer;
  Sig: TLandrixXmlXPathSignature;
  Name, Uri: string;
begin
  for Id := Succ(xfnXsENTITIES) to High(TLandrixXmlXPathFunctionId) do
  begin
    Name := LandrixXmlXPathFunctionName(Id);
    Uri := 'http://www.w3.org/2005/xpath-functions';
    Colon := Pos(':', Name);
    if Colon > 0 then
      Uri := Uri + '/' + Copy(Name, 1, Colon - 1);
    Count := 0;
    for A := 0 to 6 do
    begin
      if LandrixXmlXPathBuiltinExists(U(Uri), U(Copy(Name, Colon + 1, MaxInt)), A, xppXPath40) then
        Inc(Count);
      for P := xppXPath20 to xppXPath31 do
        Check(not LandrixXmlXPathFindSignature(Id, A, P, Sig) and
          not LandrixXmlXPathBuiltinExists(U(Uri), U(Copy(Name, Colon + 1, MaxInt)), A, P),
          Name + '#' + IntToStr(A) + ' in an older profile');
    end;
    Check(Count > 0, Name + ' in XPath 4.0');
  end;
  Check(LandrixXmlXPathFindSignature(xfnSiblings, 1, xppXPath40, Sig) and Sig.Params[0].ContextDefault,
    'siblings takes the context item');
  for A := 0 to LandrixXmlXPathSignatureCount - 1 do
    if LandrixXmlXPathSignatureAt(A).Id = xfnSiblings then
      Check(LandrixXmlXPathSignatureAt(A).Params[0].ContextDefault, 'also in the list of all');
  CheckCases([
    'string-join(function-lookup(xs:QName("fn:foot"), 1)(("a", "b")), "")', 'b',
    'string(function-arity(slice#2))', '2',
    'string-join(slice#2(("a", "b", "c"), 2), "")', 'bc',
    'local-name-from-QName(function-name(map:build#2))', 'build',
    'prefix-from-QName(function-name(array:build#1))', 'array',
    'highest(?, key := string-length#1)(("a", "bb"))', 'bb',
    'slice#5', 'error XPST0017',
    'items-at("a")', 'error XPST0017',
    'string-join((1, 2) ! string(some(., fn { . = 2 })), " ")', 'false true']);
  for P := xppXPath20 to xppXPath31 do
  begin
    CheckEqualsStr('error XPST0017', Run('identity(1)', P), 'identity');
    CheckEqualsStr('error XPST0017', Run('foot((1, 2))', P), 'foot');
    CheckEqualsStr('error XPST0017', Run('slice((1, 2), 1, 2, 1)', P), 'slice');
    CheckEqualsStr('error XPST0017', Run('siblings(/r/a)', P), 'siblings');
    CheckEqualsStr('error XPST0017', Run('substring-before-last("a", "b", "c")', P), 'substring-before-last');
    CheckEqualsStr('error XPST0017', Run('map:empty(1)', P), 'map:empty');
    CheckEqualsStr('error XPST0017', Run('array:foot(1)', P), 'array:foot');
    CheckEqualsStr('error XPST0017', Run('sort-by(1, ())', P), 'sort-by');
    CheckEqualsStr('error XPST0017', Run('array:sort-by(1, ())', P), 'array:sort-by');
    CheckEqualsStr('error XPST0017', Run('char(65)', P), 'char');
    CheckEqualsStr('error XPST0017', Run('parse-integer("1")', P), 'parse-integer');
    CheckEqualsStr('error XPST0017', Run('unix-dateTime(1)', P), 'unix-dateTime');
    CheckEqualsStr('error XPST0017', Run('type-of(1)', P), 'type-of');
    CheckEqualsStr('error XPST0017', Run('parse-QName("a")', P), 'parse-QName');
    CheckEqualsStr('error XPST0017', Run('message(1)', P), 'message');
    CheckEqualsStr('error XPST0017', Run('system-properties()', P), 'system-properties');
    CheckEqualsStr('error XPST0017', Run('generate(1, 2)', P), 'generate');
    CheckEqualsStr('error XPST0017', Run('parse-uri("a")', P), 'parse-uri');
    CheckEqualsStr('error XPST0017', Run('hash("a")', P), 'hash');
  end;
  CheckEqualsStr('error XPST0017', Run('Q{http://www.w3.org/2005/xpath-functions/math}e()', xppXPath31), 'math:e');
  CheckEqualsStr('error XPST0017', Run('op#1', xppXPath31), 'op#1');
  CheckEqualsStr('true', Run('string(empty(function-lookup(xs:QName("fn:foot"), 1)))', xppXPath31),
    'function-lookup in XPath 3.1');
end;

{ The other profiles have none of it }
procedure TestOldProfiles;
var
  P: TLandrixXmlXPathProfile;
begin
  for P := xppXPath20 to xppXPath31 do
  begin
    CheckEqualsStr('error XPST0003', Run('substring("landrix", start := 3)', P), 'a keyword argument');
    CheckEqualsStr('error XPST0003', Run('xs:int(value := 3)', P), 'a keyword argument of a constructor');
    CheckEqualsStr('error XPST0017', Run('xs:int()', P), 'a constructor without an argument');
    CheckEqualsStr('error XPST0017', Run('replace("a", "a")', P), 'replace#2');
    CheckEqualsStr('error XPST0017', Run('concat("a")', P), 'concat#1');
    CheckEqualsStr('error XPST0017', Run('replicate(1, 2)', P), 'replicate');
    CheckEqualsStr('error XPST0017', Run('all-different((1, 2))', P), 'all-different');
    CheckEqualsStr('error XPST0017', Run('substring-after-last("a", "b")', P), 'substring-after-last');
  end;
  CheckEqualsStr('error XPST0003', Run('let $x as xs:integer := 1 return $x', xppXPath31), 'let with a type');
  CheckEqualsStr('error XPST0003', Run('1 instance of (xs:integer | xs:string)', xppXPath31), 'a choice');
  CheckEqualsStr('true', Run('function($x as item()) { 1 } instance of function(xs:integer) as item()*', xppXPath31),
    'a wider parameter type');
  CheckEqualsStr('error XPTY0004', Run('for-each(1, function($x, $p) { $p })', xppXPath31), 'a callback with a position');
  CheckEqualsStr('error XPTY0004', Run('string-length(1234)', xppXPath31), 'string-length of a number');
  for P := xppXPath20 to xppXPath31 do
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
  for P := xppXPath20 to xppXPath31 do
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
  { the functions whose rules XPath 4.0 changes }
  for P := xppXPath20 to xppXPath31 do
  begin
    CheckEqualsStr('error XPTY0004', Run('string(year-from-dateTime(xs:date("2026-01-01")))', P),
      'year-from-dateTime() of a date');
    CheckEqualsStr('error XPTY0004', Run('xs:duration("P1D") * 2', P), 'an xs:duration by a number');
    CheckEqualsStr('error FORX0003', Run('replace("abc", "x*", "-")', P), 'replace() of nothing');
    CheckEqualsStr('error FOCH0001', Run('codepoints-to-string(1)', P), 'a control character');
    CheckEqualsStr('error FORG0006', Run('(1 to 5)[position() to 3]', P), 'a predicate of several numbers');
    CheckEqualsStr('cde', Run('substring("abcde", 2.4999999999999999999)', P), 'a position as xs:double');
    CheckEqualsStr('error FORG0002', Run('string(resolve-uri("#s", "urn:uuid:1234"))', P), 'an opaque base');
  end;
  CheckEqualsStr('PT0.000999999S', Run('string(xs:dayTimeDuration("PT0.003S") div 3)', xppXPath31),
    'a duration by 3');
  CheckEqualsStr('error XPST0017', Run('round(1, 0, "floor")', xppXPath31), 'round#3');
  CheckEqualsStr('error XPST0017', Run('path(/, map{})', xppXPath31), 'path#2');
  CheckEqualsStr('error FOTY0015', Run('string(deep-equal(abs#1, abs#1))', xppXPath31), 'deep-equal() of functions');
  CheckEqualsStr('error FODF1310', Run('format-integer(255, "16^xx")', xppXPath31), 'a radix');
  CheckEqualsStr('One', Run('format-integer(1, "Wwfoo")', xppXPath31), 'a longer token');
  CheckEqualsStr('1', Run('string(parse-json("1", map { "number-format": "x", "validate": 1 }))', xppXPath31),
    'unknown options');
  CheckEqualsStr('100', Run('xml-to-json(json-to-xml("1e2"))', xppXPath31), 'a JSON number');
  CheckEqualsStr('2', Run('string(map:size(map { xs:hexBinary("61"): 1, xs:base64Binary("YQ=="): 2 }))', xppXPath31),
    'binary keys');
  CheckEqualsStr('error XPTY0020', Run('1 ! a', xppXPath31), 'a step from an atomic value');
  CheckEqualsStr('error XPTY0019', Run('(1, 2)/a', xppXPath31), 'a path from an atomic value');
  CheckEqualsStr('error XPTY0004', Run('()("a")', xppXPath31), 'a call of no function');
  CheckEqualsStr('error XPST0017', Run('xs:int#0', xppXPath31), 'xs:int#0');
  CheckEqualsStr('true', Run('string(empty(function-lookup(xs:QName("xs:int"), 0)))', xppXPath31),
    'function-lookup of xs:int#0');
  CheckEqualsStr('true', Run('string(empty(function-name(substring(?, ?))))', xppXPath31),
    'a partial application has no name');
end;

{ The ids of the functions of XPath 4.0 go beyond 255, the last value a
  set can hold; the evaluator asks "Id in [...]" for older ids. A compiler
  that cut the id to a byte would take a new function for an old one:
  each form of the test (ranges, single ids, a set constant, a larger set)
  has to be false for all of them, in a variable, a parameter and an
  integer made an id. }
procedure TestFunctionIds;
const
  Old = [xfnNot .. xfnConcat, xfnMapMerge .. xfnMapForEach, xfnXsDateTimeStamp];
var
  Id, Last: TLandrixXmlXPathFunctionId;
  N, Beyond: Integer;

  function InOld(F: TLandrixXmlXPathFunctionId): Boolean;
  begin
    Result := F in Old;
  end;

begin
  Last := High(TLandrixXmlXPathFunctionId);
  Check(Ord(Last) > 255, 'there are ids beyond 255');
  Beyond := 0;
  for Id := Succ(xfnXsENTITIES) to Last do
  begin
    N := Ord(Id);
    if N > 255 then
      Inc(Beyond);
    Check(not (Id in [xfnNot .. xfnXsENTITIES]), 'a range of all, id ' + IntToStr(N));
    Check(not (Id in [xfnNot .. xfnFalse]), 'the first ids, id ' + IntToStr(N));
    Check(not (Id in [xfnNot, xfnCount, xfnSubstring, xfnReplace, xfnXsInteger]), 'single ids, id ' + IntToStr(N));
    Check(not (Id in Old), 'a set constant, id ' + IntToStr(N));
    Check(not InOld(Id), 'a parameter, id ' + IntToStr(N));
    Check(not (TLandrixXmlXPathFunctionId(N) in Old), 'an integer, id ' + IntToStr(N));
  end;
  Check(Beyond > 0, 'ids beyond 255 were tested');
  Check(xfnNot in Old, 'an old id is found');
  Check(InOld(xfnXsDateTimeStamp), 'the last old id is found');
end;

{ The JNodes (sections 3.2.12, 3.4.2 and 4.1): made by jtree, their types,
  their value where a JNode is no value of the type needed }
procedure TestJNodes;
const
  Ser = '{ "method": "adaptive" }';
begin
  CheckCases([
    { the key and the value }
    'array:size(jvalue(jtree([1, 2])))', '2',
    'count(jkey(jtree([1, 2])))', '0',
    'count(jvalue(jtree(())))', '0',
    'string-join(jvalue(jtree((1, 2))), " ")', '1 2',
    'jvalue(7)', '7',
    'count((jkey(()), jvalue(())))', '0',
    '(jtree(5), 6) ! jvalue() => string-join(" ")', '5 6',
    'jkey(1)', 'error XPTY0004',
    'jvalue((1, 2))', 'error XPTY0004',
    { types }
    'jtree([1]) instance of jnode()', 'true',
    'jtree([1]) instance of jnode(*)', 'true',
    'jtree([1]) instance of jnode(())', 'true',
    'jtree([1]) instance of node()', 'true',
    'jtree([1]) instance of xnode()', 'false',
    'jtree([1]) instance of (xnode() | jnode())', 'true',
    'jtree([1]) instance of item()', 'true',
    'jtree([1]) instance of array(*)', 'false',
    'jtree([1]) instance of function(*)', 'false',
    'jtree(1) instance of xs:anyAtomicType', 'false',
    '/r instance of jnode()', 'false',
    '/r instance of node()', 'true',
    'jtree([1]) instance of jnode("a")', 'false',
    'jtree([1]) instance of jnode((), array(xs:integer))', 'true',
    'jtree([1]) instance of jnode(*, array(xs:string))', 'false',
    'jtree(()) instance of jnode(*, empty-sequence())', 'true',
    '(jtree(1), jtree(2)) instance of jnode(*, xs:integer)+', 'true',
    'type-of((jtree(1), 1))', '(jnode()|xs:integer)+',
    'count(for $j as jnode(a) in () return $j) + count(for $j as jnode(-1.50) in () return $j)', '0',
    'count(for $j as jnode(#a) in () return $j) + count(for $j as jnode(false()) in () return $j)', '0',
    '1 instance of jnode(1 + 1)', 'error XPST0003',
    '1 instance of jnode(a:b)', 'error XPST0003',
    { subtypes, seen by the invariant parameters of function types }
    'fn($x as node()) { 1 } instance of fn((jnode() | xnode())) as item()*', 'true',
    'fn($x as node()) { 1 } instance of fn(xnode()) as item()*', 'false',
    'fn($x as xnode()) { 1 } instance of fn((document-node() | element() | attribute() | text() | comment() | ' +
      'processing-instruction() | namespace-node())) as item()*', 'true',
    'fn() as jnode(a, xs:int) { () } instance of fn() as jnode("a", xs:integer)', 'true',
    'fn() as jnode(a, xs:int) { () } instance of fn() as jnode()', 'true',
    'fn() as jnode(1.0) { () } instance of fn() as jnode(1)', 'true',
    'fn() as jnode() { () } instance of fn() as jnode(a)', 'false',
    'fn() as jnode() { () } instance of fn() as jnode(*, item()*)', 'true',
    'fn() as jnode(a, xs:string) { () } instance of fn() as jnode(a, xs:integer)', 'false',
    'fn() as jnode(()) { () } instance of fn() as node()', 'true',
    'fn() as jnode(()) { () } instance of fn() as xnode()', 'false',
    { the value: atomized, converted, called, looked up }
    'jtree([22]) + 21', '43',
    'jtree((1, 2)) = 2', 'true',
    'jtree([1, jtree([2, 3])]) = 3', 'true',
    'string-join(data(jtree((1, [2, 3]))), " ")', '1 2 3',
    'data(jtree({}))', 'error FOTY0013',
    'map:size(jtree({ "a": 1 }))', '1',
    'array:size(jtree(jtree([1, 2, 3])))', '3',
    'jtree([5, 6])(2)', '6',
    'string-join((jtree({ "a": 1 }), jtree({ "a": 2 }))("a"), " ")', '1 2',
    'jtree({ "a": 7 })?a', '7',
    'string-join(for member $m in jtree([8, 9]) return $m, " ")', '8 9',
    'string-join(for key $k value $v in jtree({ "a": 1 }) return ($k, $v), " ")', 'a 1',
    'name(jtree(/r/a))', 'a',
    'fn($n as element()) { local-name($n) }(jtree(/r/b))', 'b',
    'fn($n as jnode()) { count(jvalue($n)) }(jtree((1, 2)))', '2',
    'fn($n as xs:string) { $n }(jtree(1))', 'error XPTY0004',
    'fn($s as (xs:string | array(*))) { array:size($s) }(jtree([1, 2]))', '2',
    '"5" cast as xs:integer + jtree("6") cast as xs:integer', '11',
    'jtree({}) castable as xs:string', 'false',
    { fn:string takes the value as it is }
    'string(jtree("x"))', 'x',
    'string(jtree(/r/b))', '20',
    'string(jtree(jtree(5)))', '5',
    'string(jtree(()))', '',
    'string(jtree((1, 2)))', 'error XPTY0004',
    'string(jtree([1]))', 'error FOTY0014',
    { a JNode is a node: true }
    'boolean(jtree(false()))', 'true',
    'if ((jtree(()), 1)) then 1 else 2', '1',
    { deep-equal looks at the values only }
    'deep-equal(jtree([1, 2]), jtree([1, 2]))', 'true',
    'deep-equal(jtree([1, 2]), jtree([1, 3]))', 'false',
    'deep-equal(jtree(1), 1)', 'false',
    'count(distinct-values((jtree(1), 1, jtree(2))))', '2',
    { serialized: the value; by the adaptive method as what it is }
    'serialize(jtree({ "a": [4, 5] }), ' + Ser + ')', 'jtree({"a":[4,5]})',
    'serialize([jtree((1, 2)), jtree(())], ' + Ser + ')', '[jtree((1,2)),jtree(())]',
    'serialize(jtree({ "a": jtree(1) }), { "method": "json" })', '{"a":1}',
    'serialize(jtree((1, 2)), { "method": "json" })', 'error SERE0023',
    'serialize((jtree(()), 1), { "method": "json" })', 'error SERE0023',
    'serialize([jtree(())], { "method": "json" })', '[null]',
    'serialize((jtree(()), jtree(1)), { "method": "json", "json-lines": true() }) => tokenize("\n") => string-join("|")',
    'null|1',
    'serialize(jtree((1, 2)), { "method": "json", "json-lines": true() })', 'error SERE0023',
    { in a map constructor and the operand of a cast }
    'serialize({ jtree(({ "a": 1 }, { "b": 2 })), "c": 3 }, { "method": "json" })', '{"a":1,"b":2,"c":3}',
    'map:size({ jtree(()) })', '0',
    '{ jtree(1) }', 'error XPTY0004',
    '{ jtree({ "a": 1 }), "a": 2 }', 'error XQDY0137',
    'array:size(jtree([1, 2]) cast as array(*))', '2',
    'jtree({ "a": 1 }) castable as map(*)', 'true',
    'jtree(1) castable as map(*)', 'false',
    'jtree(1) castable as array(*)', 'false',
    'serialize((jtree(1), jtree([2, jtree(3)])))', '1 2 3',
    'serialize(element #a { jtree((1, 2)), [jtree(3)] })', '<a>1 2 3</a>',
    'serialize(jtree(["a", "b"]), { "method": "csv" }) => normalize-space()', 'a,b',
    { not in the functions on nodes yet }
    'name(jtree(1))', 'error XPTY0004']);
  CheckEqualsStr('error XPST0017', Run('jtree([1])', xppXPath31), 'jtree in XPath 3.1');
  CheckEqualsStr('error XPST0003', Run('1 instance of jnode()', xppXPath31), 'jnode() in XPath 3.1');
end;

{ paths and axes on JNodes (sections 4.7.1 to 4.7.5 of the draft) }
procedure TestJNodePaths;
const
  Keys = ' ! (jkey(), "-")[1] => string-join(" ")';
  Books = '{ "books": [{ "title": "A", "price": 5 }, { "title": "B", "price": 7, "tags": ("x", "y") }] }';
var
  I: Integer;
  Long: string;
begin
  CheckCases([
    { a map or an array on the left side is the root of a tree }
    '{ "a": { "b": 3 } }/a/b + 1', '4',
    '[4, 5, 6]/2 + 0', '5',
    '{ "a b": 1 }/"a b" + 0', '1',
    'jtree([4, 5])/2 ! jkey()', '2',
    Books + '/books/*/title => string-join(" ")', 'A B',
    Books + '//title => string-join(" ")', 'A B',
    Books + '//*[title = "B"]/price + 0', '7',
    Books + '//*[title = "B"]/tags/2 => string()', 'y',
    Books + '//tags/* => string-join(" ")', 'x y',
    'count(' + Books + '//*)', '10',
    'count(' + Books + '//node())', '10',
    '(' + Books + ' ! //price) => sum()', '12',
    Books + ' ! /books/1/title => string()', 'A',
    '({ "a": 1 }, { "a": 2 }) ! a => string-join(" ")', '1 2',
    '({ "a": 1 }, { "a": 2 })/a => string-join(" ")', '1 2',
    { a step that is no navigational expression gives keys, without a focus }
    'let $k := "a" return { "a": 1, "b": 2 }/$k + 0', '1',
    '{ "a": 1, "b": 2, "c": 3 }/("c", "a", "c") => string-join(" ")', '1 3',
    '["x", "y", "z"]/(1 + 1) => string()', 'y',
    '["x", "y", "z"]/(3, 0, 4, -1, 1.5, "1", 1e0) => string-join(" ")', 'x z',
    '{ 1: "a" }/1.0 => string()', 'a',
    '{ #xml:id: 7 }/#xml:id + 0', '7',
    '{ "a": 1 }/(if (true()) then a else b) + 0', '1',
    '{ "a": 1 }/(b otherwise a) + 0', '1',
    '{ "a": 1 }/(let $x := 1 return a) + 0', '1',
    '{ "a": 1, "b": 2 }/(a | b)' + Keys, 'a b',
    '{ "a": 1, "b": 2 }/(b, a)' + Keys, 'a b',
    'count({ "a": 1 }/())', '0',
    '{ "a": 1 }/jkey()', 'error XPDY0002',
    '{ "a": 1, "b": 2 }/(a + b)', 'error XPDY0002',
    '{ "a": 1 }/string()', 'error XPDY0002',
    '(1, 2)/a', 'error XPTY0004',
    '1 ! a', 'error XPTY0004',
    '1 ! /a', 'error XPTY0004',
    { nodes and JNodes on the left side }
    'count((/r, { "a": 1 })/(a, *))', '4',
    '(/r, { "r": "J" })/name()', 'error XPDY0002',
    { the names of steps: string keys, other names xs:QName keys }
    '{ "a": 1, xs:anyURI("b"): 2, xs:untypedAtomic("c"): 3, #a: 4 }/(a, b, c) => string-join(" ")', '1 2 3',
    '{ "a": 1, #a: 4 }/Q{}a + 0', '4',
    '{ "xml:id": 1, #xml:id: 2 }/xml:id + 0', '2',
    '{ "xml:id": 1, #xml:id: 2, #a: 3 }/xml:* + 0', '2',
    '{ "id": 1, #xml:id: 2 }/*:id + 0', '2',
    'count(({ "a": 1 }, [1, 2])/*)', '3',
    { kind tests }
    '{ "a": 1, "b": "x" }/jnode(*, xs:string)' + Keys, 'b',
    '{ "a": 1, "b": "x" }/jnode("a") + 0', '1',
    'count({ "a": 1, "b": "x" }/child::(a | jnode(b) | text()))', '2',
    'count([1]/(xnode() | text() | element() | document-node()))', '0',
    'count([1]/child::(xnode() | node()))', '1',
    'count(/r/xnode())', '3',
    'count(/r/jnode())', '0',
    { a node test in braces }
    '{ "a": 1, "b": 2, "c": 3 }/child::{ "c", "a" }' + Keys, 'a c',
    '[[1, 2], [3, 4]]/descendant::{ 2 }[last()] + 0', '4',
    '{ "a": 1 }/child::{ jkey() }', 'error XPDY0002',
    'count({ "a": 1 }/child::{})', '0',
    'let $d := <r><a i="1" j="2"/><b/></r> return $d/child::{ "b", #a, 3 } ! name() => string-join(" ")',
    'error XPST0003',
    'let $d := parse-xml("<r><a i=''1'' j=''2''/><b/></r>")/r return $d/child::{ "b", #a, 3 } ! name() ' +
      '=> string-join(" ")', 'a b',
    'parse-xml("<r><a i=''1'' j=''2''/><b/></r>")//@{ "j" } => string()', '2',
    'parse-xml("<r><a/><b/><c/></r>")/r/c/preceding-sibling::{ "a", "b" }[1] ! name()', 'b',
    'parse-xml("<r><a/></r>")/r/child::{ name(.) }', 'error XPDY0002',
    'parse-xml("<r xmlns:a=''urn:a'' xmlns:b=''urn:b''/>")/r/namespace::{ "b" }[1] => string()', 'urn:b',
    'count(parse-xml("<r/>")/r/namespace::*/self::jnode())', '0',
    'count(parse-xml("<r/>")/r/namespace::*/self::xnode())', '1',
    { up }
    'jtree({ "a": [1, 2] })/a/2/.. ! jkey()', 'a',
    'jtree({ "a": [1, 2] })/a/2/ancestor-or-self::*' + Keys, '- a 2',
    'jtree({ "a": [1, 2] })/a/2/ancestor::*[1] ! jkey()', 'a',
    'jtree({ "a": [1, 2] })/a/2 ! /a/1 + 0', '1',
    'count([1]/..)', '0',
    { siblings, following and preceding }
    '{ "a": 1, "b": 2, "c": 3, "d": 4 }/c/preceding-sibling::*' + Keys, 'a b',
    '{ "a": 1, "b": 2, "c": 3, "d": 4 }/c/preceding-sibling::*[1] ! jkey()', 'b',
    '{ "a": 1, "b": 2, "c": 3, "d": 4 }/b/following-sibling::*' + Keys, 'c d',
    '{ "a": 1, "b": 2, "c": 3, "d": 4 }/b/following-sibling-or-self::*[2] ! jkey()', 'c',
    '{ "a": 1, "b": 2, "c": 3, "d": 4 }/(b, c)/following-sibling::*' + Keys, 'c d',
    '{ "a": 1, "b": 2, "c": 3, "d": 4 }/(b, c)/preceding-sibling::*' + Keys, 'a b',
    'for $j in jtree({ "a": 1, "b": 2, "c": 3 }) return ($j/c, $j/a)/following-sibling::*' + Keys, 'b c',
    '{ "a": [1, 2], "b": [3, 4], "c": [5, 6] }/b/1/following::*' + Keys, '2 c 1 2',
    '{ "a": [1, 2], "b": [3, 4], "c": [5, 6] }/b/2/preceding::*' + Keys, 'a 1 2 1',
    '{ "a": [1, 2], "b": [3, 4], "c": [5, 6] }/b/2/preceding::*[1] + 0', '3',
    '{ "a": [1, 2], "b": [3, 4], "c": [5, 6] }/b/2/preceding::*[2] + 0', '2',
    'count({ "a": [1, 2], "b": [3, 4] }/*/following::*)', '3',
    'count({ "a": [1, 2], "b": [3, 4] }/*/preceding::*)', '3',
    { the item axis }
    '{ "a": (), "b": 1, "c": (2, 3) }/*/item::* => string-join(" ")', '1 2 3',
    'count({ "a": (), "b": 1, "c": (2, 3) }/*/child::*)', '2',
    'jtree(1)/item::* ! count(ancestor::*)', '1',
    'jtree([1, 2])/item::*/child::*[1]/following::* => string-join(" ")', '1 2',
    'jtree([1, 2])/item::*/following::* => string-join(" ")', '1 2',
    'jtree([1, 2])/item::*/child::*[2]/preceding::* => string-join(" ")', '1',
    'jtree([1, 2])/item::*/child::*[1]/following-sibling::* => string-join(" ")', '2',
    'jtree(1) ! (item::* is item::*)', 'true',
    'jtree((1, 2)) ! (item::*[2] is *[2])', 'true',
    'jtree([5]) ! ((*, item::*) | ()) ! jvalue() ! (if (. instance of array(*)) then "array" else .) ' +
      '=> string-join(" ")', 'array 5',
    'parse-xml("<a/>")/item::*', 'error XPTY0004',
    '{ "a": 1 }/@a', 'error XPTY0004',
    '{ "a": 1 }/namespace::*', 'error XPTY0004']);
  { a long step: the check whether it is navigational does not recurse }
  Long := 'a';
  for I := 1 to 20000 do
    Long := Long + ' | a';
  Check(Copy(Run('count({ "a": 1 }/(' + Long + '))', xppXPath40), 1, 14) = 'error FOER0000', 'a union of 20,001 names');
  { in XPath 3.1 as before }
  CheckEqualsStr('error XPTY0019', Run('map { "a": 1 }/a', xppXPath31), 'a map on the left side of "/" in XPath 3.1');
  CheckEqualsStr('error XPTY0020', Run('map { "a": 1 } ! a', xppXPath31), 'a step from a map in XPath 3.1');
  CheckEqualsStr('error XPST0003', Run('/r/item::*', xppXPath31), 'item:: in XPath 3.1');
  CheckEqualsStr('error XPST0003', Run('/r/child::{ "a" }', xppXPath31), 'a node test in braces in XPath 3.1');
end;

{ fn:update for maps, arrays and JNodes; array:members, array:of-members }
procedure TestJNodeUpdate;
const
  U1 = 'let $m := { "a": [1, { "b": [2, 3] }], "c": 4 } return serialize(update($m, fn { ';
  U2 = ' }), { "method": "json", "json-lines": false() })';
begin
  CheckCases([
    U1 + './/b }, { "delete": ()' + U2, '{"a":[1,{}],"c":4}',
    U1 + 'a/1 }, { "delete": ()' + U2, '{"a":[{"b":[2,3]}],"c":4}',
    U1 + 'a/2 }, { "replace": [7, 8]' + U2, '{"a":[1,7,8],"c":4}',
    U1 + 'a/2 }, { "replace-value": [7, 8]' + U2, '{"a":[1,[7,8]],"c":4}',
    U1 + 'a }, { "replace": { "x": 1, "y": 2 }' + U2, '{"x":1,"y":2,"c":4}',
    U1 + '* }, { "rename": fn { upper-case(jkey()) }' + U2, '{"A":[1,{"b":[2,3]}],"C":4}',
    U1 + 'c, a/1 }, { "replace-value": fn { . * 10 }' + U2, '{"a":[10,{"b":[2,3]}],"c":40}',
    U1 + 'c }, { "insert-before": { "x": 0 }, "insert-after": { "y": 9 }' + U2,
    '{"a":[1,{"b":[2,3]}],"x":0,"c":4,"y":9}',
    U1 + 'zz }, { "delete": 1' + U2, '{"a":[1,{"b":[2,3]}],"c":4}',
    { from the inside out, the new node has no parent }
    U1 + 'a, .//b }, { "rename": "d", "replace-value": fn { if (jkey() = "b") then count(..) else jvalue() }' + U2,
    '{"d":[1,{"d":0}],"c":4}',
    { the items of a sequence }
    'update({ "x": (1, 2, 3) }, fn { x/2 }, { "insert-after": [(8, 9)] })?x => string-join(" ")', '1 2 8 9 3',
    'update({ "x": (1, 2) }, fn { x/* }, { "delete": () })?x => count()', '0',
    'jvalue(update(jtree((1, 2, 3)), fn { ./2 }, { "replace": jtree((7, 8))/* })) => string-join(" ")', '1 7 8 3',
    { a JNode gives a JNode with its key and without a parent }
    'let $j := jtree({ "a": { "b": 1 } }), $u := update($j/a, fn { b }, { "replace-value": 2 }) ' +
      'return (jkey($u), $u/b, count($u/..), $j/a/b) => string-join(" ")', 'a 2 0 1',
    { such a one is an entry or a member itself, a root gives its children }
    'let $u := update(jtree({ "a": { "b": 1 } })/a, fn { b }, { "replace-value": 2 }) return ' +
      'serialize((update({ "x": 1 }, fn { x }, { "replace": $u }), update([1, 3], fn { ./1 }, { "replace": $u }), ' +
      'update({ "x": 1 }, fn { x }, { "replace": jtree({ "y": 5 }) })), { "method": "json", "json-lines": true() })',
    '{"a":{"b":2}}'#10'[{"b":2},3]'#10'{"y":5}',
    { the nodes in it stay the same ones }
    'let $x := /r return update({ "a": $x, "c": 1 }, fn { c }, { "delete": () })?a is $x', 'true',
    { errors }
    'update({ "a": 1 }, fn { . }, { "delete": () })', 'error FOUP0003',
    'let $j := jtree([[1], 2]) return update($j/1, fn { $j/2 }, { "delete": () })', 'error FOUP0003',
    'update({ "a": 1 }, fn { a/item::* }, { "delete": () })', 'error FOUP0003',
    'update({ "a": /r }, fn { a ! jvalue() }, { "delete": () })', 'error FOUP0003',
    'update(/r, fn { jtree([1])/1 }, { "delete": () })', 'error FOUP0003',
    'update([1], fn { ./1 }, { "replace": { "a": 1 } })', 'error FOUP0004',
    'update({ "a": 1 }, fn { a }, { "replace": [1] })', 'error FOUP0004',
    'update({ "a": 1 }, fn { a }, { "replace": 1 })', 'error FOUP0004',
    'update({ "a": 1, "b": 2 }, fn { b }, { "rename": "a" })', 'error FOUP0004',
    'update([1], fn { ./1 }, { "rename": 2 })', 'error FOUP0004',
    'update({ "a": 1 }, fn { a }, { "rename": ("b", "c") })', 'error XPTY0004',
    { array:members, array:of-members }
    'array:members([1, (2, 3), ()]) ! (jkey() || ":" || count(jvalue())) => string-join(" ")', '1:1 2:2 3:0',
    'count(array:members([]))', '0',
    'deep-equal([1, (2, 3), ()], array:of-members(array:members([1, (2, 3), ()])))', 'true',
    'array:of-members({ "x": 23, "y": (1 to 5) }/y) => array:size()', '1',
    'array:size(array:of-members(()))', '0',
    'array:of-members((1, 2))', 'error XPTY0004']);
end;

{ the functions on nodes with JNodes }
procedure TestJNodeFunctions;
const
  J = 'let $j := jtree({ "a": [1, [2, 3]], "b": { "c": 4, "d": () }, "e": (5, 6) }) return ';
begin
  CheckCases([
    J + 'root($j/a/2/1) is $j', 'true',
    J + '$j/a/2 ! (root() is $j)', 'true',
    J + 'root($j) is $j', 'true',
    J + '($j, $j/a, $j/a/1, $j/b, $j/b/d, $j/e, $j/e/1) ! has-children() => string-join(" ")',
    'true true false true false true false',
    '(jtree({}), jtree([]), jtree(()), jtree([()])) ! has-children() => string-join(" ")', 'false false false true',
    'has-children(jtree((1 to 100) ! {}))', 'true',
    { siblings }
    J + 'siblings($j/b) ! jkey() => string-join(" ")', 'a b e',
    J + '$j/a/1 ! siblings() ! jkey() => string-join(" ")', '1 2',
    J + 'siblings($j) is $j', 'true',
    J + '$j/b/item::* ! (siblings() is .)', 'true',
    'count(siblings(()))', '0',
    { path }
    J + '$j//* ! path() => string-join(" ")', '/a /a/1 /a/2 /a/2/1 /a/2/2 /b /b/c /b/d /e /e/1 /e/2',
    J + 'path($j)', '/',
    J + 'path($j/a/2/1, { "origin": $j/a })', '2/1',
    J + 'path($j/a/2/1, {})', '/a/2/1',
    J + 'path($j/a/2/1, { "lexical": true(), "indexes": false() })', '/a/2/1',
    J + 'path($j/a, { "origin": $j/b })', 'error FOPA0001',
    J + 'path($j/a, { "origin": $j/a })', 'error FOPA0001',
    J + 'path($j/a, { "origin": /r })', 'error FOPA0001',
    J + 'path(/r/a, { "origin": $j })', 'error FOPA0001',
    J + 'path($j/a, { "indexes": "x" })', 'error XPTY0004',
    '{ "a b": 1, " c": 1, 1.5: 1, #xml:id: 1, true(): 1, xs:date("2024-01-31"): 1, "say ""x""": 1 }/* ! path() ' +
      '=> string-join(" ")',
    '/"a b" /" c" /1.5 /#Q{http://www.w3.org/XML/1998/namespace}id /true() /child::{xs:date("2024-01-31")} ' +
      '/"say ""x"""',
    { innermost, outermost }
    J + 'innermost($j//*) ! path() => string-join(" ")', '/a/1 /a/2/1 /a/2/2 /b/c /b/d /e/1 /e/2',
    J + 'innermost(($j/b/c, $j, $j/a, $j/b/c)) ! path() => string-join(" ")', '/a /b/c',
    J + 'outermost(($j/b/c, $j/a/2/1, $j/a, $j/a/2)) ! path() => string-join(" ")', '/a /b/c',
    J + 'outermost($j//*) ! path() => string-join(" ")', '/a /b /e',
    J + 'outermost(($j/a/1, /r/a, /r)) ! (if (. instance of xnode()) then name() else path()) => string-join(" ")',
    'r /a/1',
    J + 'innermost(($j/a/1, /r/a, /r)) ! (if (. instance of xnode()) then name() else path()) => string-join(" ")',
    'a /a/1',
    'innermost({ "a": 1 })', 'error XPTY0004',
    { order and closure }
    J + 'distinct-ordered-nodes(($j/e, $j/a, /r, $j/*)) ! (if (. instance of xnode()) then "r" else path()) ' +
      '=> string-join(" ")', 'r /a /b /e',
    J + 'transitive-closure($j, fn { * }) ! path() => string-join(" ")',
    '/a /a/1 /a/2 /a/2/1 /a/2/2 /b /b/c /b/d /e /e/1 /e/2',
    J + 'transitive-closure($j/a/2/1, fn { .. }) ! path() => string-join(" ")', '/ /a /a/2',
    J + 'deep-equal(transitive-closure($j/a, fn { siblings() | * }) ! path(), $j//* ! path())', 'true',
    { generate-id }
    J + '$j//* ! generate-id() => distinct-values() => count()', '11',
    J + 'generate-id($j/a/2/1) = generate-id($j//*[path() = "/a/2/1"])', 'true',
    J + '$j/b ! (generate-id(item::*) = (generate-id(), generate-id(*[1])))', 'false',
    'generate-id(jtree([1])/1) = generate-id(jtree([1])/1)', 'false',
    'let $m := map:merge(({ "id": 1, "x": 2 }, map:merge((1 to 100) ! { string(.): . }))), $j := jtree($m) ' +
      'return ($j/* ! generate-id()) -> (count(distinct-values(.)), every(., matches(?, "^j1[a-z0-9]+$"))) ' +
      '=> string-join(" ")', '102 true',
    'every $n in (jtree([1])/descendant-or-self::*, /r//node(), /r) satisfies ' +
      'matches(generate-id($n), "^[a-z][a-z0-9]*$")',
    'true',
    { not for JNodes }
    'local-name(jtree(1))', 'error XPTY0004',
    { deep, without recursion }
    'string-length(path((jtree(fold-left(1 to 20000, 0, fn($a, $i) { [$a] }))//*)[last()]))', '40000']);
end;

{ identity and document order of JNodes }
procedure TestJNodeOrder;
begin
  CheckCases([
    'jtree([1]) is jtree([1])', 'false',
    'let $j := jtree([1, 2]) return $j is $j', 'true',
    'let $j := jtree([1, 2]) return ($j/1 is $j/*[1], $j/1 is $j/2, $j/1 is-not $j/2) => string-join(" ")',
    'true false true',
    'let $j := jtree([1, 2]) return ($j/1 << $j/2, $j/1 >> $j/2, $j << $j/1, $j/2 >> $j) => string-join(" ")',
    'true false true true',
    'let $j := jtree([1, [2]]) return ($j/2/1 precedes $j/2, $j/1 precedes $j/2/1, $j/2/1 precedes-or-is $j/2/1) ' +
      '=> string-join(" ")', 'false true true',
    'let $j := jtree([1]), $k := jtree([1]) return ($j/1 is $k/1, $j/1 << $k/1) => string-join(" ")', 'false true',
    'jtree(1) << /r', 'false',
    '/r << jtree(1)', 'true',
    '/r is jtree(1)', 'false',
    '1 is jtree(1)', 'error XPTY0004',
    '{ "a": 1 } is jtree(1)', 'error XPTY0004',
    { the order of a map's entries is that of the map, also after a change }
    'let $j := jtree(map:put({ "c": 1, "a": 2 }, "b", 3)) return (($j/b, $j/a, $j/c, $j/a) | ()) ! jkey() ' +
      '=> string-join(" ")', 'c a b',
    'let $j := jtree(map:merge((1 to 40) ! { string(.): . })) return ' +
      'deep-equal(reverse($j/*)/. ! jvalue(), 1 to 40)', 'true',
    { the operators on sets of nodes }
    'let $j := jtree({ "a": 1, "b": 2, "c": 3 }) return ($j/* except $j/b) ! jkey() => string-join(" ")', 'a c',
    'let $j := jtree({ "a": 1, "b": 2, "c": 3 }) return ($j/(c, b) intersect $j/(a, b)) ! jkey()', 'b',
    'count({ "a": 1 }/* except { "a": 1 }/*)', '1',
    'let $j := jtree([1]) return (($j/1, $j, /r) union /r) ! (if (. instance of xnode()) then "x" ' +
      'else string(count(jkey()))) => string-join(" ")', 'x 0 1',
    'jtree(1) | 1', 'error XPTY0004',
    'jtree(1) except 1', 'error XPTY0004',
    { many of them, in an order that needs sorting }
    'let $j := jtree(array { 1 to 1000 }), $s := (for $i in 1 to 1000 return $j/(($i * 7) mod 1000 + 1)) ' +
      'return deep-equal(($s | $s) ! jkey(), 1 to 1000)', 'true',
    { deep trees, without recursion }
    'count(jtree(fold-left(1 to 20000, 0, fn($a, $i) { [$a] }))//*)', '20000',
    'count(jtree(fold-left(1 to 2000, 0, fn($a, $i) { [$a] }))//*/ancestor::*)', '2000']);
end;

{ JNodes many levels deep: made, read and released without recursion }
procedure TestJNodeDepth;
begin
  CheckCases([
    'fold-left(1 to 100000, 0, fn($j, $i) { jtree($j) }) + 0', '0',
    'string(fold-left(1 to 100000, 5, fn($j, $i) { jtree($j) }))', '5',
    'count(fold-left(1 to 100000, (), fn($j, $i) { jtree([$j]) }))', '1',
    'fold-left(1 to 100000, 0, fn($j, $i) { jtree([$j]) }) + 0', 'error FOER0000']);
end;

{ JNodes in the result: the public methods }
procedure TestJNodeResult;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  X: TLandrixXmlXPathExpression;
  Res, Part: TLandrixXmlXPathResult;
  Code: TLandrixXmlErrorCode;
begin
  X := nil;
  Evaluator := nil;
  Context := nil;
  Res := nil;
  Part := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<r>x</r>'));
    Context := TLandrixXmlXPathStaticContext.Create;
    Context.Profile := xppXPath40;
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    X := TLandrixXmlXPathExpression.Create(U('jtree((1, "b")), jtree(/r), jtree(()), 5'), Context);
    Res := Evaluator.Evaluate(X, 0);
    CheckEquals(4, Res.Count, 'the items');
    Check(Res.Kind[0] = xikJNode, 'the kind');
    CheckEquals(-1, Res.Node[0], 'no node of a tree');
    CheckEqualsStr('jnode()', Res.TypeName(0), 'the type name');
    Check(not (xikJNode in LandrixXmlXPathFunctionItemKinds), 'no function item');
    Check(Res.AsBoolean, 'the effective boolean value');
    Part := Res.JNodeKey(0);
    CheckEquals(0, Part.Count, 'the root has no key');
    FreeAndNil(Part);
    Part := Res.JNodeValue(0);
    CheckEquals(2, Part.Count, 'the value');
    CheckEqualsStr('b', LandrixXmlUtf8ToString(Part.StringValueUtf8(1)), 'its second item');
    FreeAndNil(Part);
    CheckEqualsStr('x', LandrixXmlUtf8ToString(Res.StringValueUtf8(1)), 'the string value of a node');
    CheckEqualsStr('', LandrixXmlUtf8ToString(Res.StringValueUtf8(2)), 'the string value of an empty one');
    try
      Res.StringValueUtf8(0);
      Fail('the string value of two items');
    except
      on E: ELandrixXmlXPathError do
        CheckEqualsStr('XPTY0004', E.XPathCode, 'the string value of two items');
    end;
    Code := xecNone;
    try
      Part := Res.JNodeValue(3);
    except
      on E: ELandrixXmlError do
        Code := E.Code;
    end;
    Check(Code = xecInvalidArgument, 'an item that is no JNode');
  finally
    Part.Free;
    Res.Free;
    X.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ The collation unicode-case-insensitive (F&O 4.0 section 5.2.5): strings
  compare as their fn:lower-case does }
procedure TestUnicodeCollation;

  procedure Check(const Expected, Call, Msg: string);
  begin
    CheckEqualsStr(Expected, Run('let $c := "' + string(LandrixXmlXPathUnicodeCollation) + '", $i := char(0x130), ' +
      '$a := char(0xC4), $b := char(0xE4) return string-join((' + Call + ') ! string(), " ")', xppXPath40), Msg);
  end;

begin
  Check('0', 'compare($a, $b, $c)', 'compare');
  Check('-1', 'compare("Z", $a, $c)', 'compare: by code points');
  Check('-1', 'compare("_", "A", $c)', 'compare: the underscore is before the lower-case letters');
  Check('true', 'contains("x" || $a || "y", $b || "Y", $c)', 'contains');
  Check('true', 'starts-with($a || "y", $b, $c)', 'starts-with');
  Check('true', 'ends-with("y" || $b, $a, $c)', 'ends-with');
  Check('x', 'substring-before("x" || $a || "y", $b, $c)', 'substring-before');
  Check('y', 'substring-after("x" || $a || "y", $b, $c)', 'substring-after');
  { U+0130 has two code points in lower case: a match of a part of it takes
    the whole character }
  Check('y', 'substring-after("x" || $i || "y", "i", $c)', 'substring-after: the first of two code points');
  Check('y', 'substring-after("x" || $i || "y", char(0x307), $c)', 'substring-after: the second of them');
  Check('x', 'substring-before("x" || $i || "y", char(0x307), $c)', 'substring-before: the second of them');
  Check('true', 'substring-before("x" || $i || "y", "I" || char(0x307) || "Y", $c) = "x"',
    'substring-before: both and the next');
  Check('', 'substring-after($i, char(0x307), $c)', 'substring-after: at the end');
  Check('z', 'substring-after-last($i || $a || $i || $b || "z", $a, $c)', 'substring-after-last');
  Check('2', 'string-length(substring-before-last($a || $i || "I", "i", $c))', 'substring-before-last');
  Check('1', 'count(distinct-values(($a, $b), $c))', 'distinct-values');
  Check('2 4', 'index-of(("x", $a, "y", $b), $a, $c)', 'index-of');
  Check('true', 'deep-equal(($a, "x"), ($b, "X"), $c)', 'deep-equal');
  Check('true', 'contains-token("x " || $a, $b, $c)', 'contains-token');
  Check('a B c', 'sort(("c", "B", "a"), $c)', 'sort');
  Check('true', 'collation-key($a, $c) = collation-key($b, $c)', 'collation-key');
  Check('true', 'collation-available($c)', 'collation-available');
  { as the default collation }
  CheckEqualsStr('true true ' + string(LandrixXmlXPathUnicodeCollation), Run('string-join((char(0xC4) = char(0xE4), ' +
    'op("eq")(char(0xC4), char(0xE4)), default-collation()), " ")', xppXPath40, LandrixXmlXPathUnicodeCollation),
    'the default collation');
  { only in XPath 4.0 }
  CheckEqualsStr('error FOCH0002', Run('string(compare("a", "A", "' + string(LandrixXmlXPathUnicodeCollation) + '"))',
    xppXPath31), 'not in XPath 3.1');
  CheckEqualsStr('error FOCH0002', Run('string(1)', xppXPath31, LandrixXmlXPathUnicodeCollation),
    'no default collation of XPath 3.1');
end;

{ fn:graphemes: the cases of the Unicode test file, without those that
  have characters XML does not allow }
procedure TestGraphemes;
var
  Lines: TStringList;
  I, K, Done: Integer;
  Numbers, Part: string;
  Ok: Boolean;
begin
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(IncludeTrailingPathDelimiter(RepositoryRoot) + 'tests' + PathDelim + 'data' + PathDelim +
      'xpath' + PathDelim + 'graphemes.txt');
    Done := 0;
    for I := 0 to Lines.Count - 1 do
    begin
      if (Lines[I] = '') or (Lines[I][1] = '#') then
        Continue;
      { the line with 0x before each number and a comma between them }
      Numbers := '';
      Part := '';
      Ok := True;
      for K := 1 to Length(Lines[I]) + 1 do
        if (K <= Length(Lines[I])) and (Lines[I][K] <> ' ') and (Lines[I][K] <> '|') then
          Part := Part + Lines[I][K]
        else if Part <> '' then
        begin
          if (StrToInt('$' + Part) < 32) and (Part <> '000A') and (Part <> '000D') then
            Ok := False;
          if Numbers <> '' then
            Numbers := Numbers + ', ';
          Numbers := Numbers + '0x' + Part;
          Part := '';
        end;
      if not Ok then
        Continue;
      Inc(Done);
      CheckEqualsStr(Lines[I], Run('string-join(graphemes(codepoints-to-string((' + Numbers + '))) ! ' +
        'string-join(string-to-codepoints(.) ! format-integer(., "16^XXXX"), " "), " | ")', xppXPath40), Lines[I]);
    end;
    Check(Done > 600, 'the number of cases');
  finally
    Lines.Free;
  end;
  { a family without the one in the middle: two joiners in a row }
  CheckEqualsStr('2', Run('string(count(graphemes(codepoints-to-string((0x1F468, 0x200D, 0x200D, 0x1F467)))))',
    xppXPath40), 'two joiners');
  { the name of Myanmar: the asat (U+103A) joins no consonants }
  CheckEqualsStr('4', Run('string(count(graphemes(codepoints-to-string((0x1019, 0x103C, 0x1014, 0x103A, 0x1019, ' +
    '0x102C)))))', xppXPath40), 'an asat');
  CheckEqualsStr('0 0', Run('count(graphemes("")) || " " || count(graphemes(()))', xppXPath40), 'nothing');
  CheckEqualsStr('error XPST0017', Run('string(count(graphemes("a")))', xppXPath31), 'not in XPath 3.1');
end;

{ The final sigma (Unicode, condition Final_Sigma) in fn:lower-case and in
  the collation unicode-case-insensitive. The other profiles keep the
  sigma they gave before. }
procedure TestFinalSigma;

  function Lower(const Text: string; Profile: TLandrixXmlXPathProfile): string;
  begin
    Result := Run('string-join(string-to-codepoints(lower-case(codepoints-to-string((' + Text + ')))), " ")', Profile);
  end;

begin
  { 931: capital sigma, 963: small sigma, 962: small final sigma }
  CheckEqualsStr('945 962', Lower('913, 931', xppXPath40), 'at the end of a word');
  CheckEqualsStr('945 962 32 945', Lower('913, 931, 32, 913', xppXPath40), 'before a space');
  CheckEqualsStr('945 963 945', Lower('913, 931, 913', xppXPath40), 'within a word');
  CheckEqualsStr('963', Lower('931', xppXPath40), 'alone');
  CheckEqualsStr('963 945', Lower('931, 913', xppXPath40), 'at the start');
  CheckEqualsStr('945 769 962 46', Lower('913, 769, 931, 46', xppXPath40), 'ignorable characters around it');
  CheckEqualsStr('945 963 39 945', Lower('913, 931, 39, 913', xppXPath40), 'an ignorable one, then a letter');
  { U+1D43, a raised a, is cased and ignorable: it is ignored }
  CheckEqualsStr('945 962 7491', Lower('913, 931, 7491', xppXPath40), 'a raised letter behind it');
  CheckEqualsStr('7491 963', Lower('7491, 931', xppXPath40), 'a raised letter only before it');
  CheckEqualsStr('945 963', Lower('913, 931', xppXPath31), 'XPath 3.1');
  CheckEqualsStr('true', Run('string(lower-case(codepoints-to-string((913, 931))) = codepoints-to-string((945, 963)))',
    xppXPath20), 'XPath 2.0');
  CheckEqualsStr('true false', Run('let $c := "' + string(LandrixXmlXPathUnicodeCollation) + '", ' +
    '$s := codepoints-to-string((913, 931)) return string-join((' +
    'compare($s, codepoints-to-string((945, 962)), $c) = 0, ' +
    'compare($s, codepoints-to-string((945, 963)), $c) = 0), " ")',
    xppXPath40), 'the collation');
end;

procedure Register;
begin
  RegisterTest('XPath40.UnicodeCollation', TestUnicodeCollation);
  RegisterTest('XPath40.Graphemes', TestGraphemes);
  RegisterTest('XPath40.FinalSigma', TestFinalSigma);
  RegisterTest('XPath40.FunctionIds', TestFunctionIds);
  RegisterTest('XPath40.Reviewed', TestReviewed);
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
  RegisterTest('XPath40.NewSequences', TestNewSequences);
  RegisterTest('XPath40.NewValues', TestNewValues);
  RegisterTest('XPath40.NewCallbacks', TestNewCallbacks);
  RegisterTest('XPath40.NewFunctionsNodes', TestNewFunctionsNodes);
  RegisterTest('XPath40.NewMapsArrays', TestNewMapsArrays);
  RegisterTest('XPath40.Generate', TestGenerate);
  RegisterTest('XPath40.Sorting', TestSorting40);
  RegisterTest('XPath40.Strings', TestStrings40);
  RegisterTest('XPath40.Dates', TestDates40);
  RegisterTest('XPath40.Types', TestTypes40);
  RegisterTest('XPath40.DeepEqual', TestDeepEqual40);
  RegisterTest('XPath40.ChangedFunctions', TestChangedFunctions40);
  RegisterTest('XPath40.ChangedValues', TestChangedValues40);
  RegisterTest('XPath40.JsonOptions', TestJsonOptions40);
  RegisterTest('XPath40.RangeBounds', TestRangeBounds40);
  RegisterTest('XPath40.Serialize', TestSerialize40);
  RegisterTest('XPath40.ParseXmlOptions', TestParseXmlOptions40);
  RegisterTest('XPath40.Resources', TestResources40);
  RegisterTest('XPath40.DatePictures', TestDatePictures40);
  RegisterTest('XPath40.GenerateId', TestGenerateId40);
  RegisterTest('XPath40.Uris', TestUris40);
  RegisterTest('XPath40.Hash', TestHash40);
  RegisterTest('XPath40.Csv', TestCsv40);
  RegisterTest('XPath40.ElementToMap', TestElementToMap);
  RegisterTest('XPath40.MapToElement', TestMapToElement);
  RegisterTest('XPath40.NodeConstructors', TestNodeConstructors);
  RegisterTest('XPath40.UpdateNodes', TestUpdateNodes);
  RegisterTest('XPath40.JNodes', TestJNodes);
  RegisterTest('XPath40.JNodePaths', TestJNodePaths);
  RegisterTest('XPath40.JNodeOrder', TestJNodeOrder);
  RegisterTest('XPath40.JNodeFunctions', TestJNodeFunctions);
  RegisterTest('XPath40.JNodeUpdate', TestJNodeUpdate);
  RegisterTest('XPath40.JNodeInOldProfile', TestJNodeInOldProfile);
  RegisterTest('XPath40.JNodeDepth', TestJNodeDepth);
  RegisterTest('XPath40.JNodeResult', TestJNodeResult);
  RegisterTest('XPath40.Regex', TestRegex40);
  RegisterTest('XPath40.ContainerCasts', TestContainerCasts);
  RegisterTest('XPath40.RecordTypes', TestRecordTypes);
  RegisterTest('XPath40.RecordConversions', TestRecordConversions);
  RegisterTest('XPath40.BuiltinRecords', TestBuiltinRecords);
  RegisterTest('XPath40.LabeledRecords', TestLabeledRecords);
  RegisterTest('XPath40.RecordInOldProfile', TestRecordInOldProfile);
  RegisterTest('XPath40.ButWith', TestButWith);
  RegisterTest('XPath40.RecordDepth', TestRecordDepth);
  RegisterTest('XPath40.ScalarCasts', TestScalarCasts);
  RegisterTest('XPath40.PatternNumericCasts', TestPatternNumericCasts);
  RegisterTest('XPath40.NewFunctionProfiles', TestNewFunctionProfiles);
  RegisterTest('XPath40.OldProfiles', TestOldProfiles);
end;

end.
