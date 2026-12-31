{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Tests for the XPath parser: the syntax tree of expressions (written as
  nested lists), name resolution and the static errors. }

unit LandrixXmlTestXPath;

{$I LandrixXml.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlDecimal,
  LandrixXmlDouble,
  LandrixXmlXPath,
  LandrixXmlTestFramework;

const
  AxisText: array[TLandrixXmlXPathAxis] of string = ('child', 'descendant', 'attribute', 'self',
    'descendant-or-self', 'following-sibling', 'parent', 'ancestor', 'preceding-sibling', 'preceding',
    'ancestor-or-self', 'following', 'namespace', 'following-or-self', 'following-sibling-or-self',
    'preceding-or-self', 'preceding-sibling-or-self', 'item');
  CompareText: array[TLandrixXmlXPathCompare] of string = ('eq', 'ne', 'lt', 'le', 'gt', 'ge');
  ArithText: array[TLandrixXmlXPathArithmetic] of string = ('+', '-', '*', 'div', 'idiv', 'mod');

function U(const S: string): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(S);
end;

function Dump(E: TLandrixXmlXPathExpression; Index: Integer): string;
var
  N: TLandrixXmlXPathAstNode;
  I: Integer;

  function Kids: string;
  var
    K: Integer;
  begin
    Result := '';
    for K := 0 to Integer(Length(N.Children)) - 1 do
      Result := Result + ' ' + Dump(E, N.Children[K]);
  end;

  function Preds: string;
  var
    K: Integer;
  begin
    Result := '';
    for K := 0 to Integer(Length(N.Predicates)) - 1 do
      Result := Result + '[' + Dump(E, N.Predicates[K]) + ']';
  end;

  function Test: string;
  begin
    case N.NodeTest of
      xptAnyNode: Result := 'node()';
      xptText: Result := 'text()';
      xptComment: Result := 'comment()';
      xptProcessingInstruction: Result := 'pi(' + LandrixXmlUtf8ToString(N.LocalName) + ')';
      xptDocumentNode: Result := 'document-node()';
      xptAnyElement: Result := 'element()';
      xptAnyAttribute: Result := 'attribute()';
      xptName: Result := '{' + LandrixXmlUtf8ToString(N.NamespaceUri) + '}' + LandrixXmlUtf8ToString(N.LocalName);
      xptNamespaceWildcard: Result := '{' + LandrixXmlUtf8ToString(N.NamespaceUri) + '}*';
      xptLocalWildcard: Result := '*:' + LandrixXmlUtf8ToString(N.LocalName);
      xptKindTest: Result := LandrixXmlXPathSequenceTypeName(N.SequenceType);
    else
      Result := '*';
    end;
  end;

begin
  N := E.Nodes[Index];
  case N.Kind of
    xakSequence: Result := '(seq' + Kids + ')';
    xakEmpty: Result := '()';
    xakFor: Result := '(for' + Kids + ')';
    xakSome: Result := '(some' + Kids + ')';
    xakEvery: Result := '(every' + Kids + ')';
    xakIf: Result := '(if' + Kids + ')';
    xakOr: Result := '(or' + Kids + ')';
    xakAnd: Result := '(and' + Kids + ')';
    xakGeneralCompare: Result := '(=' + CompareText[TLandrixXmlXPathCompare(N.Op)] + Kids + ')';
    xakValueCompare: Result := '(' + CompareText[TLandrixXmlXPathCompare(N.Op)] + Kids + ')';
    xakRange: Result := '(to' + Kids + ')';
    xakArithmetic: Result := '(' + ArithText[TLandrixXmlXPathArithmetic(N.Op)] + Kids + ')';
    xakUnion: Result := '(|' + Kids + ')';
    xakIntersectExcept:
      if N.Op = 0 then
        Result := '(intersect' + Kids + ')'
      else
        Result := '(except' + Kids + ')';
    xakNodeCompare:
      case TLandrixXmlXPathCompare(N.Op) of
        xpcLt: Result := '(<<' + Kids + ')';
        xpcGt: Result := '(>>' + Kids + ')';
      else
        Result := '(is' + Kids + ')';
      end;
    xakNegate: Result := '(neg' + Kids + ')';
    xakUnaryPlus: Result := '(plus' + Kids + ')';
    xakCast, xakCastable:
      begin
        if N.Kind = xakCast then
          Result := '(cast'
        else
          Result := '(castable';
        Result := Result + Kids + ' ' + LandrixXmlXPathAtomicTypeName(N.AtomicType);
        if N.AllowEmpty then
          Result := Result + '?';
        Result := Result + ')';
      end;
    xakInstanceOf: Result := '(instance-of' + Kids + ' ' + LandrixXmlXPathSequenceTypeName(N.SequenceType) + ')';
    xakTreat: Result := '(treat' + Kids + ' ' + LandrixXmlXPathSequenceTypeName(N.SequenceType) + ')';
    xakRoot: Result := '/';
    xakPath:
      begin
        if N.RootStart then
          Result := '(path/'
        else
          Result := '(path';
        Result := Result + Kids + ')';
      end;
    xakStep: Result := AxisText[N.Axis] + '::' + Test + Preds;
    xakFilter: Result := '(filter' + Kids + ')' + Preds;
    xakString: Result := '"' + LandrixXmlUtf8ToString(N.Text) + '"';
    xakInteger: Result := LandrixXmlUtf8ToString(LandrixXmlFormatDecimal(N.Decimal));
    xakDecimal: Result := LandrixXmlUtf8ToString(LandrixXmlFormatDecimal(N.Decimal)) + 'd';
    xakDouble: Result := LandrixXmlUtf8ToString(LandrixXmlDoubleFormat(N.DoubleValue)) + 'e';
    xakVariable: Result := '$' + IntToStr(N.Slot);
    xakContextItem: Result := '.';
    xakFunction:
      if N.Op < 0 then
        Result := '(user' + IntToStr(-1 - N.Op) + Kids + ')'
      else
        Result := '(' + LandrixXmlXPathFunctionName(TLandrixXmlXPathFunctionId(N.Op)) + Kids + ')';
  else
    Result := '?';
  end;
  for I := 0 to Integer(Length(N.Slots)) - 1 do
    Result := Result + ' $' + IntToStr(N.Slots[I]);
end;

var
  Context: TLandrixXmlXPathStaticContext;

procedure CheckParseUtf8(const Expr: TLandrixXmlUtf8; const Expected: string);
var
  E: TLandrixXmlXPathExpression;
begin
  E := nil;
  try
    try
      E := TLandrixXmlXPathExpression.Create(Expr, Context);
      CheckEqualsStr(Expected, Dump(E, E.Root), LandrixXmlEscapeForMessage(Expr, 60));
    except
      on X: ELandrixXmlError do
        Check(False, LandrixXmlEscapeForMessage(Expr, 60) + ': ' + X.Message);
    end;
  finally
    E.Free;
  end;
end;

procedure CheckParse(const Expr, Expected: string);
var
  E: TLandrixXmlXPathExpression;
begin
  E := nil;
  try
    try
      E := TLandrixXmlXPathExpression.Create(U(Expr), Context);
      CheckEqualsStr(Expected, Dump(E, E.Root), Expr);
    except
      on X: ELandrixXmlError do
        Check(False, Expr + ': ' + X.Message);
    end;
  finally
    E.Free;
  end;
end;

procedure CheckError(const Expr, Code: string);
var
  E: TLandrixXmlXPathExpression;
begin
  E := nil;
  try
    try
      E := TLandrixXmlXPathExpression.Create(U(Expr), Context);
      FailNotRaised(Code + ' for ' + Expr);
    except
      on X: ELandrixXmlXPathError do
      begin
        CheckEqualsStr(Code, X.XPathCode, Expr + ': ' + X.Message);
        CheckEquals(Ord(xecXPath), Ord(X.Code), Expr + ': error code');
      end;
      on X: ELandrixXmlError do
        Check(False, Expr + ': not an XPath error: ' + X.Message);
    end;
  finally
    E.Free;
  end;
end;

procedure CheckErrorUtf8(const Expr: TLandrixXmlUtf8; const Code: string);
var
  E: TLandrixXmlXPathExpression;
begin
  E := nil;
  try
    try
      E := TLandrixXmlXPathExpression.Create(Expr, Context);
      FailNotRaised(Code + ' for ' + LandrixXmlEscapeForMessage(Expr, 60));
    except
      on X: ELandrixXmlXPathError do
      begin
        CheckEqualsStr(Code, X.XPathCode, LandrixXmlEscapeForMessage(Expr, 60) + ': ' + X.Message);
        CheckEquals(Ord(xecXPath), Ord(X.Code), LandrixXmlEscapeForMessage(Expr, 60) + ': error code');
      end;
      on X: ELandrixXmlError do
        Check(False, LandrixXmlEscapeForMessage(Expr, 60) + ': not an XPath error: ' + X.Message);
    end;
  finally
    E.Free;
  end;
end;

procedure SetUpContext;
begin
  Context.Free;
  Context := TLandrixXmlXPathStaticContext.Create;
  Context.AddNamespace(U('cbc'), U('urn:cbc'));
  Context.AddNamespace(U('cac'), U('urn:cac'));
  Context.AddNamespace(U('u'), U('utils'));
  Context.DeclareVariable(U('profile'));
  Context.DeclareVariable(U('XR-MAJOR-MINOR-VERSION'));
  Context.DeclareFunction(U('utils'), U('slack'), 3);
end;

procedure TestPaths;
begin
  SetUpContext;
  { names with the characters of XML 1.0 fifth edition: U+00E4, U+037F }
  CheckParseUtf8(U('cbc:') + Utf8Bytes([$C3, $A4]), 'child::{urn:cbc}' + LandrixXmlUtf8ToString(Utf8Bytes([$C3, $A4])));
  CheckParseUtf8(Utf8Bytes([$CD, $BF]) + U('-a'), 'child::{}' + LandrixXmlUtf8ToString(Utf8Bytes([$CD, $BF])) + '-a');
  CheckParse('cbc:ID', 'child::{urn:cbc}ID');
  CheckParse('cac:Party/cbc:ID', '(path child::{urn:cac}Party child::{urn:cbc}ID)');
  CheckParse('/cac:Invoice', '(path/ child::{urn:cac}Invoice)');
  CheckParse('//cbc:ID', '(path/ descendant-or-self::node() child::{urn:cbc}ID)');
  CheckParse('a//b', '(path child::{}a descendant-or-self::node() child::{}b)');
  CheckParse('/', '/');
  CheckParse('../@currencyID', '(path parent::node() attribute::{}currencyID)');
  CheckParse('.', '.');
  CheckParse('*', 'child::*');
  CheckParse('cac:*', 'child::{urn:cac}*');
  CheckParse('*:ID', 'child::*:ID');
  CheckParse('/*/cbc:ProfileID', '(path/ child::* child::{urn:cbc}ProfileID)');
  CheckParse('ancestor::cac:Party[1]', 'ancestor::{urn:cac}Party[1]');
  CheckParse('self::node()', 'self::node()');
  CheckParse('text()', 'child::text()');
  CheckParse('preceding-sibling::*', 'preceding-sibling::*');
  CheckParse('attribute::x', 'attribute::{}x');
  CheckParse('element(cac:Party)', 'child::element(Q{urn:cac}Party)');
  CheckParse('element(*, xs:untyped?)', 'child::element(*, xs:untyped?)');
  CheckParse('attribute(x)', 'attribute::attribute(x)');
  CheckParse('attribute(*)', 'attribute::attribute()');
  CheckParse('namespace::x', 'namespace::{}x');
  CheckParse('namespace::*', 'namespace::*');
  CheckParse('self::document-node(element(a))', 'self::document-node(element(a))');
  CheckParse('cac:TaxCategory[cbc:ID = ''S''][1]',
    'child::{urn:cac}TaxCategory[(=eq child::{urn:cbc}ID "S")][1]');
  CheckParse('$profile/cbc:ID', '(path $0 child::{urn:cbc}ID)');
  CheckParse('(a, b)[1]', '(filter (seq child::{}a child::{}b))[1]');
  CheckParse('a/substring(b, 1, 2)', '(path child::{}a (substring child::{}b 1 2))');
  CheckParse('a/(b | c)', '(path child::{}a (| child::{}b child::{}c))');
  CheckParse('div', 'child::{}div');
  CheckParse('div div div', '(div child::{}div child::{}div)');
  CheckParse('processing-instruction(''x'')', 'child::pi(x)');
end;

procedure TestOperators;
begin
  SetUpContext;
  CheckParse('1 + 2 * 3', '(+ 1 (* 2 3))');
  CheckParse('a - b', '(- child::{}a child::{}b)');
  CheckParse('a-b', 'child::{}a-b');
  CheckParse('$XR-MAJOR-MINOR-VERSION', '$1');
  CheckParse('-1', '(neg 1)');
  CheckParse('- - 1', '(neg (neg 1))');
  CheckParse('1 div 2 idiv 3 mod 4', '(mod (idiv (div 1 2) 3) 4)');
  CheckParse('a = b and c != d or e', '(or (and (=eq child::{}a child::{}b) (=ne child::{}c child::{}d)) child::{}e)');
  CheckParse('a eq 1', '(eq child::{}a 1)');
  CheckParse('a le 1 and b >= 2', '(and (le child::{}a 1) (=ge child::{}b 2))');
  CheckParse('1 to 3', '(to 1 3)');
  CheckParse('a | b union c', '(| (| child::{}a child::{}b) child::{}c)');
  CheckParse('a castable as xs:decimal', '(castable child::{}a xs:decimal)');
  CheckParse('a cast as xs:date?', '(cast child::{}a xs:date?)');
  CheckParse('a instance of element(b)*', '(instance-of child::{}a element(b)*)');
  CheckParse('a treat as xs:integer', '(treat child::{}a xs:integer)');
  { instance of binds tighter than intersect and +, treat tighter than instance of }
  CheckParse('1 + a instance of item()', '(+ 1 (instance-of child::{}a item()))');
  CheckParse('a intersect b instance of node()', '(intersect child::{}a (instance-of child::{}b node()))');
  CheckParse('a treat as node() instance of node()', '(instance-of (treat child::{}a node()) node())');
  CheckParse('a castable as xs:integer treat as xs:boolean', '(treat (castable child::{}a xs:integer) xs:boolean)');
  CheckParse('1.5', '1.5d');
  CheckParse('.5', '0.5d');
  CheckParse('1e3', '1000e');
  CheckParse('''it''''s''', '"it''s"');
  CheckParse('"a""b"', '"a"b"');
  CheckParse('()', '()');
  CheckParse('1 (: a (: nested :) comment :) + 2', '(+ 1 2)');
end;

procedure TestExpressions;
begin
  SetUpContext;
  CheckParse('if (a) then 1 else 2', '(if child::{}a 1 2)');
  CheckParse('for $x in a, $y in $x return $y', '(for child::{}a $2 $3) $2 $3');
  CheckParse('some $x in a satisfies $x = 1', '(some child::{}a (=eq $2 1)) $2');
  CheckParse('every $x in (1, 2) satisfies $x', '(every (seq 1 2) $2) $2');
  CheckParse('not(a)', '(not child::{}a)');
  CheckParse('fn:count(a)', '(count child::{}a)');
  CheckParse('xs:decimal(a)', '(xs:decimal child::{}a)');
  CheckParse('concat(a, b, c, d)', '(concat child::{}a child::{}b child::{}c child::{}d)');
  CheckParse('u:slack(a, 1, 0.02)', '(user0 child::{}a 1 0.02d)');
  CheckParse('current()', '(current)');
end;

{ many variables: each has a slot of its own, a name declared again the
  slot it has }
procedure TestManyVariables;
var
  C: TLandrixXmlXPathStaticContext;
  I, K, Bad: Integer;
begin
  C := TLandrixXmlXPathStaticContext.Create;
  try
    Bad := 0;
    for K := 1 to 2 do
      for I := 0 to 999 do
        if C.DeclareVariable(U('v' + IntToStr(I))) <> I then
          Inc(Bad);
    CheckEquals(0, Bad, 'the slots of 1000 variables declared twice');
    CheckEquals(1000, C.VariableCount, 'VariableCount');
    for I := 0 to 999 do
      if C.FindVariable('', U('v' + IntToStr(I))) <> I then
        Inc(Bad);
    CheckEquals(0, Bad, 'the variables found');
    CheckEquals(-1, C.FindVariable('', U('v1000')), 'a variable that does not exist');
  finally
    C.Free;
  end;
end;

{ Variables by their expanded name (review): an unbound prefix names no
  variable. }
procedure TestVariableNames;
var
  C: TLandrixXmlXPathStaticContext;
begin
  C := TLandrixXmlXPathStaticContext.Create;
  try
    C.DeclareVariable(U('z:n'));
    CheckEquals(-1, C.FindVariable(U(''), U('n')), 'z unbound');
  finally
    C.Free;
  end;
end;

procedure TestErrors;
begin
  SetUpContext;
  CheckError('a +', 'XPST0003');
  CheckError('(a', 'XPST0003');
  CheckError('namespace-node(1)', 'XPST0017');
  { edges from the review }
  CheckError('.5div 2', 'XPST0003');
  CheckError('1 cast as xs:*', 'XPST0003');
  CheckError('1 castable as *:integer', 'XPST0003');
  CheckError('a/*(1)', 'XPST0003');
  CheckError('element(p:a)', 'XPST0081');
  CheckError('schema-element(a)', 'XPST0008');
  CheckError('attribute(x, xs:untyped?)', 'XPST0003');
  CheckError('''abc', 'XPST0003');
  { U+00B7 may not start a name, U+00D7 is no name character, $FF no UTF-8 }
  CheckErrorUtf8(Utf8Bytes([$C2, $B7]), 'XPST0003');
  CheckErrorUtf8(U('a') + Utf8Bytes([$C3, $97]), 'XPST0003');
  CheckErrorUtf8(U('cbc:') + Utf8Bytes([$C2, $B7]), 'XPST0003');
  CheckErrorUtf8(Utf8Bytes([$C2, $B7]) + U(':a'), 'XPST0003');
  CheckErrorUtf8(U('$') + Utf8Bytes([$C2, $B7]), 'XPST0003');
  CheckErrorUtf8(U('*:') + Utf8Bytes([$C2, $B7]), 'XPST0003');
  CheckErrorUtf8(U('a') + Utf8Bytes([$FF]), 'XPST0003');
  CheckErrorUtf8(U('processing-instruction(') + Utf8Bytes([$C2, $B7]) + U(')'), 'XPST0003');
  CheckError('1 instance of xs:integer instance of xs:boolean', 'XPST0003');
  CheckError('1 instance xs:integer', 'XPST0003');
  CheckError('1 treat xs:integer', 'XPST0003');
  CheckError('(1, 2) instance of xs:integer + 1', 'XPST0003');
  CheckError('1a', 'XPST0003');
  CheckError('$undeclared', 'XPST0008');
  CheckError('unknown(1)', 'XPST0017');
  CheckError('count(1, 2)', 'XPST0017');
  CheckError('u:slack(1)', 'XPST0017');
  CheckError('p:a', 'XPST0081');
  CheckError('a cast as xs:IDREFS', 'XPST0051');
  CheckError('a cast as cbc:x', 'XPST0051');
  CheckError('a cast as xs:anyAtomicType', 'XPST0080');
  CheckError('a cast as xs:NOTATION', 'XPST0080');
  CheckError('processing-instruction(cbc:x)', 'XPST0003');
  CheckError('processing-instruction('''')', 'XPTY0004');
  CheckError('document-node(element(p:a))', 'XPST0081');
end;

procedure CheckType(const Text, Expected: string);
begin
  CheckEqualsStr(Expected, LandrixXmlXPathSequenceTypeName(LandrixXmlXPathParseSequenceType(U(Text), Context)),
    Text);
end;

procedure CheckTypeError(const Text, Code: string);
begin
  try
    LandrixXmlXPathParseSequenceType(U(Text), Context);
    FailNotRaised(Code + ' for ' + Text);
  except
    on X: ELandrixXmlXPathError do
      CheckEqualsStr(Code, X.XPathCode, Text + ': ' + X.Message);
  end;
end;

procedure TestSequenceTypes;
var
  T: TLandrixXmlXPathSequenceType;
begin
  SetUpContext;
  CheckType('xs:decimal', 'xs:decimal');
  CheckType('xs:string?', 'xs:string?');
  CheckType(' xs:anyAtomicType * ', 'xs:anyAtomicType*');
  CheckType('item()+', 'item()+');
  CheckType('empty-sequence()', 'empty-sequence()');
  CheckType('node()*', 'node()*');
  CheckType('text()', 'text()');
  CheckType('comment()?', 'comment()?');
  CheckType('processing-instruction()', 'processing-instruction()');
  CheckType('processing-instruction(pi)', 'processing-instruction(pi)');
  CheckType('processing-instruction('' pi '')', 'processing-instruction(pi)');
  CheckType('element()', 'element()');
  CheckType('element(*)', 'element()');
  CheckType('element(cbc:ID)', 'element(Q{urn:cbc}ID)');
  CheckType('element(a, xs:untyped?)+', 'element(a, xs:untyped?)+');
  CheckType('element(*, xs:anyType)', 'element(*, xs:anyType)');
  CheckType('attribute(currencyID)', 'attribute(currencyID)');
  CheckType('attribute(*, xs:string)', 'attribute(*, xs:string)');
  CheckType('document-node()', 'document-node()');
  CheckType('document-node(element(cac:Invoice))', 'document-node(element(Q{urn:cac}Invoice))');
  T := LandrixXmlXPathParseSequenceType(U('document-node(element(a, xs:untyped))'), Context);
  Check((T.Kind = xtkNode) and (T.KindTest = xktDocument) and T.ElementTest and (T.LocalName = 'a') and
    (T.ContentType = 'untyped') and not T.Nilled and (T.Occurrence = xocOne) and T.Declared,
    'the fields of document-node(element(a, xs:untyped))');
  T := LandrixXmlXPathParseSequenceType(U('empty-sequence()'), Context);
  Check((T.Kind = xtkEmpty) and (T.Occurrence = xocOptional), 'the fields of empty-sequence()');
  CheckTypeError('', 'XPST0003');
  CheckTypeError('xs:IDREFS', 'XPST0051');
  CheckType('xs:float*', 'xs:float*');
  CheckType('element(*, xs:duration)', 'element(*, xs:duration)');
  CheckType('attribute(a, xs:QName)', 'attribute(a, xs:QName)');
  CheckType('element(a, xs:dayTimeDuration)', 'element(a, xs:dayTimeDuration)');
  CheckType('element(a, xs:unsignedByte)', 'element(a, xs:unsignedByte)');
  CheckTypeError('cbc:ID', 'XPST0051');
  CheckTypeError('item', 'XPST0051');
  CheckTypeError('q:a', 'XPST0081');
  CheckTypeError('element(q:a)', 'XPST0081');
  CheckTypeError('element(a, xs:unknown)', 'XPST0008');
  CheckTypeError('element(a, cbc:ID)', 'XPST0008');
  CheckTypeError('schema-element(a)', 'XPST0008');
  CheckTypeError('document-node(schema-element(a))', 'XPST0008');
  CheckTypeError('empty-sequence()?', 'XPST0003');
  CheckTypeError('element(a', 'XPST0003');
  CheckTypeError('element(*:a)', 'XPST0003');
  CheckTypeError('element(cbc:*)', 'XPST0003');
  CheckTypeError('attribute(a, xs:string?)', 'XPST0003');
  CheckTypeError('document-node(text())', 'XPST0003');
  CheckTypeError('xs:string xs:string', 'XPST0003');
  CheckTypeError('xs:string**', 'XPST0003');
  CheckTypeError('map(*)', 'XPST0003');
  CheckTypeError('processing-instruction(cbc:x)', 'XPST0003');
  CheckTypeError('processing-instruction('''')', 'XPTY0004');
  CheckTypeError('processing-instruction('' '')', 'XPTY0004');
  CheckTypeError('processing-instruction(''a b'')', 'XPTY0004');
  CheckTypeError('processing-instruction(''a:b'')', 'XPTY0004');
  { U+037F is a name character since XML 1.0 fifth edition }
  T := LandrixXmlXPathParseSequenceType(U('processing-instruction(''') + Utf8Bytes([$CD, $BF]) + U(''')'),
    Context);
  CheckEqualsUtf8(Utf8Bytes([$CD, $BF]), T.LocalName, 'a target with U+037F');
  { U+FF1A, a name character that a code page conversion could turn into a colon }
  T := LandrixXmlXPathParseSequenceType(U('processing-instruction(''') + Utf8Bytes([$EF, $BC, $9A]) + U(''')'),
    Context);
  CheckEqualsUtf8(Utf8Bytes([$EF, $BC, $9A]), T.LocalName, 'a target with U+FF1A');
  CheckTypeError('*', 'XPST0003');
  CheckTypeError('xs:*', 'XPST0003');
  CheckTypeError('*:string', 'XPST0003');
end;

{ XPath 3.1 function, map and array types (profile xppXPath31): the parts
  and the name written back }
procedure TestCompoundSequenceTypes;
var
  T, P: TLandrixXmlXPathSequenceType;
  S: string;
  I: Integer;
begin
  SetUpContext;
  Context.Profile := xppXPath31;
  CheckType('function(*)', 'function(*)');
  CheckType('function(*)?', 'function(*)?');
  CheckType('map(*)*', 'map(*)*');
  CheckType('array(*)+', 'array(*)+');
  CheckType('function() as xs:integer', 'function() as xs:integer');
  CheckType('function(xs:string, node()*) as item()?', 'function(xs:string, node()*) as item()?');
  CheckType('(function(xs:int) as xs:int)?', '(function(xs:int) as xs:int)?');
  CheckType('map(xs:string, element(cbc:ID)+)', 'map(xs:string, element(Q{urn:cbc}ID)+)');
  CheckType('array(array(node()))', 'array(array(node()))');
  CheckType('function(map(*)) as array(function(*))?', 'function(map(*)) as array(function(*))?');
  CheckType('(xs:integer)+', 'xs:integer+');
  CheckType('((element()))', 'element()');
  T := LandrixXmlXPathParseSequenceType(U('function(xs:string, map(xs:int, item())) as array(xs:date)*'), Context);
  Check((T.Kind = xtkFunction) and (T.Occurrence = xocOne), 'the kind of the function type');
  CheckEquals(3, LandrixXmlXPathTypePartCount(T), 'two parameters and the result');
  P := LandrixXmlXPathTypePart(T, 1);
  Check((P.Kind = xtkMap) and (LandrixXmlXPathTypePartCount(P) = 2), 'the map parameter');
  Check((LandrixXmlXPathTypePart(P, 0).Kind = xtkAtomic) and (LandrixXmlXPathTypePart(P, 0).AtomicType = xikInt),
    'the key type');
  P := LandrixXmlXPathTypePart(T, 2);
  Check((P.Kind = xtkArray) and (P.Occurrence = xocMany), 'the result type');
  { a copy shares the parts }
  P := T;
  T := LandrixXmlXPathParseSequenceType(U('xs:string'), Context);
  CheckEquals(3, LandrixXmlXPathTypePartCount(P), 'the copy keeps its parts');
  CheckEquals(0, LandrixXmlXPathTypePartCount(T), 'an atomic type has no parts');
  CheckEquals(0, LandrixXmlXPathTypePartCount(LandrixXmlXPathParseSequenceType(U('map(*)'), Context)),
    'a wildcard has no parts');
  try
    LandrixXmlXPathTypePart(T, 0);
    FailNotRaised('a part of an atomic type');
  except
    on X: ELandrixXmlError do
      Check(X.Code = xecInvalidArgument, 'xecInvalidArgument: ' + X.Message);
  end;
  CheckTypeError('function(xs:string)', 'XPST0003');
  CheckTypeError('function(*) as item()', 'XPST0003');
  CheckTypeError('map(xs:string)', 'XPST0003');
  CheckTypeError('map(xs:string?, item())', 'XPST0003');
  CheckTypeError('map(element(), item())', 'XPST0003');
  CheckTypeError('map(xs:foo, item())', 'XPST0051');
  CheckTypeError('array()', 'XPST0003');
  CheckTypeError('array(*, xs:int)', 'XPST0003');
  CheckTypeError('(xs:integer', 'XPST0003');
  { nested types count towards the nesting limit (FOER0000, no stack overflow) }
  CheckTypeError(StringOfChar('(', 5000) + 'xs:int' + StringOfChar(')', 5000), 'FOER0000');
  S := '';
  for I := 1 to 5000 do
    S := S + 'array(';
  CheckTypeError(S + 'xs:int' + StringOfChar(')', 5000), 'FOER0000');
  Context.Profile := xppXPath20;
  CheckTypeError('function(*)', 'XPST0003');
  CheckTypeError('(xs:integer)', 'XPST0003');
end;

{ The signature table: the arities of every built-in function in both
  profiles as the lookup before the table had them
  (tests/data/xpath/builtin-arities.txt), every declared type parses, and
  a few forms in detail. }
procedure TestBuiltinSignatures;
const
  ProfileNames: array[xppXPath20..xppXPath31] of string = ('xpath20', 'saxon');
var
  Lines: TStringList;
  Id: TLandrixXmlXPathFunctionId;
  Profile: TLandrixXmlXPathProfile;
  Sig: TLandrixXmlXPathSignature;
  I, J, A, MaxArity, Row: Integer;
  Name, Uri, Local, Arities, Expected: string;
begin
  SetUpContext;
  Context.Profile := xppXPath31;
  { every arity of the table and one more (a variadic form; at least
    0 .. 7 as in the file) }
  MaxArity := 6;
  for I := 0 to LandrixXmlXPathSignatureCount - 1 do
    if LandrixXmlXPathSignatureAt(I).Arity > MaxArity then
      MaxArity := LandrixXmlXPathSignatureAt(I).Arity;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(IncludeTrailingPathDelimiter(RepositoryRoot) + 'tests' + PathDelim + 'data' + PathDelim +
      'xpath' + PathDelim + 'builtin-arities.txt');
    Row := 0;
    while (Row < Lines.Count) and (Copy(Lines[Row], 1, 1) = '#') do
      Inc(Row);
    { the functions after xfnXsENTITIES are those of XPath 4.0 only }
    for Id := Low(TLandrixXmlXPathFunctionId) to xfnXsENTITIES do
      { the file lists the forms of 2.0 and 3.1 }
      for Profile := xppXPath20 to xppXPath31 do
      begin
        Name := LandrixXmlXPathFunctionName(Id);
        if Copy(Name, 1, 3) = 'xs:' then
        begin
          Uri := LandrixXmlUtf8ToString(LandrixXmlXPathSchemaNamespace);
          Local := Copy(Name, 4, MaxInt);
        end
        else if Copy(Name, 1, 5) = 'math:' then
        begin
          Uri := 'http://www.w3.org/2005/xpath-functions/math';
          Local := Copy(Name, 6, MaxInt);
        end
        else if Copy(Name, 1, 4) = 'map:' then
        begin
          Uri := 'http://www.w3.org/2005/xpath-functions/map';
          Local := Copy(Name, 5, MaxInt);
        end
        else if Copy(Name, 1, 6) = 'array:' then
        begin
          Uri := 'http://www.w3.org/2005/xpath-functions/array';
          Local := Copy(Name, 7, MaxInt);
        end
        else
        begin
          Uri := LandrixXmlUtf8ToString(LandrixXmlXPathFunctionNamespace);
          Local := Name;
        end;
        Arities := '';
        for A := 0 to MaxArity + 1 do
          if LandrixXmlXPathBuiltinExists(U(Uri), U(Local), A, Profile) then
          begin
            Check(LandrixXmlXPathFindSignature(Id, A, Profile, Sig), Name + '#' + IntToStr(A) + ' has a signature');
            Check((Sig.Id = Id) and (Profile in Sig.Profiles), Name + '#' + IntToStr(A) + ': the row');
            Arities := Arities + ' ' + IntToStr(A);
          end
          else
            Check(not LandrixXmlXPathFindSignature(Id, A, Profile, Sig), Name + '#' + IntToStr(A) + ' has none');
        if Arities = '' then
          Arities := ' -';
        Expected := '';
        if Row < Lines.Count then
          Expected := Lines[Row];
        Inc(Row);
        CheckEqualsStr(Expected, Name + #9 + ProfileNames[Profile] + #9 + Trim(Arities), 'arities of ' + Name);
        Check(LandrixXmlXPathBuiltinExists(U(Uri), U(Local), -1, Profile) = (Trim(Arities) <> '-'),
          Name + ' in profile ' + ProfileNames[Profile]);
      end;
    CheckEquals(Lines.Count, Row, 'every line of builtin-arities.txt');
  finally
    Lines.Free;
  end;
  { every declared type is a sequence type of the Saxon profile, or of XPath
    4.0 for a function or a form that only this has }
  for I := 0 to LandrixXmlXPathSignatureCount - 1 do
  begin
    Sig := LandrixXmlXPathSignatureAt(I);
    Context.Profile := xppXPath31;
    if Sig.Profiles = [xppXPath40] then
      Context.Profile := xppXPath40;
    CheckEquals(Sig.Arity, Integer(Length(Sig.Params)), 'parameters of signature ' + IntToStr(I));
    for J := 0 to Integer(Length(Sig.Params)) - 1 do
    begin
      Check(Sig.Params[J].Name <> '', 'parameter name of signature ' + IntToStr(I));
      LandrixXmlXPathParseSequenceType(U(Sig.Params[J].SequenceType), Context);
    end;
    if Sig.ResultType <> 'none' then
      LandrixXmlXPathParseSequenceType(U(Sig.ResultType), Context);
  end;
  Context.Profile := xppXPath31;
  try
    LandrixXmlXPathSignatureAt(LandrixXmlXPathSignatureCount);
    FailNotRaised('a signature after the last');
  except
    on X: ELandrixXmlError do
      Check(X.Code = xecInvalidArgument, 'xecInvalidArgument: ' + X.Message);
  end;
  { forms in detail }
  Check(LandrixXmlXPathFindSignature(xfnConcat, 5, xppXPath20, Sig) and Sig.Variadic and (Sig.Arity = 2),
    'concat with five arguments');
  CheckEqualsStr('xs:anyAtomicType?', Sig.Params[1].SequenceType, 'concat: the repeated type');
  Check(LandrixXmlXPathFindSignature(xfnStringJoin, 2, xppXPath20, Sig), 'string-join#2 in XPath 2.0');
  CheckEqualsStr('xs:string*', Sig.Params[0].SequenceType, 'string-join#2 in XPath 2.0');
  Check(LandrixXmlXPathFindSignature(xfnStringJoin, 2, xppXPath31, Sig), 'string-join#2 in XPath 3.1');
  CheckEqualsStr('xs:anyAtomicType*', Sig.Params[0].SequenceType, 'string-join#2 in XPath 3.1');
  Check(not LandrixXmlXPathFindSignature(xfnStringJoin, 1, xppXPath20, Sig), 'string-join#1 in XPath 2.0');
  Check(LandrixXmlXPathFindSignature(xfnNodeName, 1, xppXPath31, Sig) and Sig.Params[0].ContextDefault,
    'node-name#1: the context item for node-name#0');
  Check(LandrixXmlXPathFindSignature(xfnNodeName, 1, xppXPath20, Sig) and not Sig.Params[0].ContextDefault,
    'node-name#1 in XPath 2.0: no node-name#0');
  Check(LandrixXmlXPathFindSignature(xfnData, 1, xppXPath31, Sig) and Sig.Params[0].ContextDefault,
    'data#1: the context item for data#0');
  Check(LandrixXmlXPathFindSignature(xfnData, 1, xppXPath20, Sig) and not Sig.Params[0].ContextDefault,
    'data#1 in XPath 2.0: no data#0');
  Check(LandrixXmlXPathFindSignature(xfnNodeName, 0, xppXPath31, Sig) and
    (Sig.Properties = [xfpContextDependent, xfpFocusDependent]), 'node-name#0 depends on the focus');
  Check(LandrixXmlXPathFindSignature(xfnFormatDate, 5, xppXPath31, Sig) and
    not LandrixXmlXPathFindSignature(xfnFormatDate, 4, xppXPath31, Sig), 'format-date: two and five arguments');
  Check(LandrixXmlXPathFindSignature(xfnXsInt, 1, xppXPath20, Sig) and (Sig.ResultType = 'xs:int?'),
    'the constructor xs:int');
  Check(LandrixXmlXPathFindSignature(xfnError, 0, xppXPath31, Sig) and (Sig.ResultType = 'none') and
    (xfpNondeterministic in Sig.Properties), 'fn:error');
  Check(not LandrixXmlXPathFindSignature(xfnTrue, -1, xppXPath31, Sig), 'a negative arity');
end;

procedure TestSlots;
var
  E: TLandrixXmlXPathExpression;
begin
  SetUpContext;
  E := TLandrixXmlXPathExpression.Create(U('for $a in 1 return for $b in 2 return $a + $b'), Context);
  try
    CheckEquals(4, E.SlotCount, 'two context variables and two locals');
  finally
    E.Free;
  end;
  E := TLandrixXmlXPathExpression.Create(U('1'), nil);
  try
    CheckEquals(0, E.SlotCount, 'no context');
  finally
    E.Free;
  end;
  { a single step is not wrapped in a path node }
  E := TLandrixXmlXPathExpression.Create(U('a[1]'), nil);
  try
    CheckEquals(2, E.NodeCount, 'the step and its predicate only');
  finally
    E.Free;
  end;
  E := TLandrixXmlXPathExpression.Create(U('xs:date(a)'), nil);
  try
    CheckEquals(Ord(xikDate), Ord(E.Nodes[E.Root].AtomicType), 'constructor function with its type');
  finally
    E.Free;
  end;
end;

{ The namespaces an expression keeps from its static context: a copy,
  unaffected by later changes to the context or its release. }
procedure TestExpressionNamespaces;
var
  C: TLandrixXmlXPathStaticContext;
  E: TLandrixXmlXPathExpression;
  Uri: TLandrixXmlUtf8;
begin
  C := TLandrixXmlXPathStaticContext.Create;
  E := nil;
  try
    C.AddNamespace(U('p'), U('urn:p'));
    E := TLandrixXmlXPathExpression.Create(U('1'), C);
    C.AddNamespace(U('p'), U('urn:changed'));
    C.AddNamespace(U('q'), U('urn:q'));
    C.Free;
    C := nil;
    Check(E.LookupNamespace(U('p'), Uri) and (Uri = 'urn:p'), 'p as when compiled');
    Check(not E.LookupNamespace(U('q'), Uri) and (Uri = ''), 'q came later');
    Check(E.LookupNamespace(U('xml'), Uri) and (Uri = 'http://www.w3.org/XML/1998/namespace'), 'xml predeclared');
  finally
    E.Free;
    C.Free;
  end;
  E := TLandrixXmlXPathExpression.Create(U('1'), nil);
  try
    Check(E.LookupNamespace(U('xs'), Uri) and (Uri = 'http://www.w3.org/2001/XMLSchema'), 'xs without a context');
    Check(not E.LookupNamespace(U('p'), Uri), 'nothing else without a context');
  finally
    E.Free;
  end;
  { an empty URI undeclares a prefix, xs too }
  C := TLandrixXmlXPathStaticContext.Create;
  E := nil;
  try
    C.AddNamespace(U('xs'), U(''));
    C.AddNamespace(U('p'), U('urn:p'));
    C.AddNamespace(U('p'), U(''));
    Check(not C.LookupNamespace(U('xs'), Uri) and not C.LookupNamespace(U('p'), Uri), 'undeclared in the context');
    E := TLandrixXmlXPathExpression.Create(U('1'), C);
    Check(not E.LookupNamespace(U('xs'), Uri) and (Uri = ''), 'undeclared in the expression');
    try
      TLandrixXmlXPathExpression.Create(U('xs:integer(1)'), C).Free;
      Check(False, 'xs undeclared: no error');
    except
      on X: ELandrixXmlXPathError do
        CheckEqualsStr('XPST0081', X.XPathCode, 'xs undeclared');
    end;
  finally
    E.Free;
    C.Free;
  end;
end;

{ The compiled form outlives the expression while something holds it
  (function items will); a failed compile leaves nothing behind (the leak
  check of the runner sees it). }
procedure TestExpressionCode;
var
  C: TLandrixXmlXPathStaticContext;
  E: TLandrixXmlXPathExpression;
  Code: TLandrixXmlXPathCode;
  Held: IInterface;
  Uri: TLandrixXmlUtf8;
  Serial: Int64;
begin
  C := TLandrixXmlXPathStaticContext.Create;
  try
    C.AddNamespace(U('p'), U('urn:p'));
    E := TLandrixXmlXPathExpression.Create(U('for $i in 1 to 3 return $i'), C);
  finally
    C.Free;
  end;
  try
    Code := E.Code;
    Held := Code;
    Serial := E.Serial;
    CheckEquals(E.NodeCount, Code.NodeCount, 'the same nodes');
  finally
    E.Free;
  end;
  CheckEqualsUtf8(U('for $i in 1 to 3 return $i'), Code.Text, 'text after the expression is gone');
  CheckEqualsInt64(Serial, Code.Serial, 'serial after the expression is gone');
  Check(Code.LookupNamespace(U('p'), Uri) and (Uri = 'urn:p'), 'namespaces after the expression is gone');
  CheckEquals(1, Code.SlotCount, 'slots after the expression is gone');
  Check(Held <> nil, 'held');
  Held := nil;
  try
    TLandrixXmlXPathExpression.Create(U('1 +'), nil).Free;
    Check(False, 'syntax error: no error');
  except
    on X: ELandrixXmlXPathError do
      CheckEqualsStr('XPST0003', X.XPathCode, 'syntax error');
  end;
end;

procedure TearDown;
begin
  Context.Free;
  Context := nil;
end;

procedure TestAll;
begin
  try
    TestPaths;
    TestOperators;
    TestExpressions;
    TestErrors;
    TestSequenceTypes;
    TestCompoundSequenceTypes;
    TestBuiltinSignatures;
    TestSlots;
    TestExpressionNamespaces;
    TestExpressionCode;
    TestVariableNames;
  TestManyVariables;
  finally
    TearDown;
  end;
end;

procedure Register;
begin
  RegisterTest('XPath.Parser', TestAll);
end;

end.
