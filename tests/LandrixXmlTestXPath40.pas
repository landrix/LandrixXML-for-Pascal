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
function Run(const Expr: string; Profile: TLandrixXmlXPathProfile; const Collation: TLandrixXmlUtf8 = ''): string;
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
    { the default would not be a valid argument of the function yet }
    'tokenize("a b", flags := "i")', 'error XPST0017',
    'error(value := 1)', 'error XPST0017',
    { the code of fn:error has one that is }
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
  RegisterTest('XPath40.OldProfiles', TestOldProfiles);
end;

end.
