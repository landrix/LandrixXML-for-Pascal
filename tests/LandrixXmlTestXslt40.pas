{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Tests for XSLT 4.0 (TLandrixXmlXsltStylesheet.Xslt40, the draft of 16
  December 2026). }

unit LandrixXmlTestXslt40;

{$I LandrixXml.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlXPath,
  LandrixXmlXPathTree,
  LandrixXmlXslt,
  LandrixXmlTestFramework;

const
  Prolog = '<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:err="http://www.w3.org/2005/xqt-errors" ' +
    'xmlns:map="http://www.w3.org/2005/xpath-functions/map" ' +
    'xmlns:array="http://www.w3.org/2005/xpath-functions/array" ' +
    'exclude-result-prefixes="#all" version="';
  { the text of the result alone }
  AsText = '<xsl:output method="text"/>';

function U(const S: string): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(S);
end;

{ The result of the stylesheet Text on Source, as UTF-8 without an XML
  declaration, or 'error CODE'; 'unsupported' for xecUnsupported. }
function RunText(const Text, Source: string; Xslt40: Boolean): string;
var
  Sheet: TLandrixXmlXsltStylesheet;
  Transformer: TLandrixXmlXsltTransformer;
  Tree: TLandrixXmlXPathTree;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Transformer := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    try
      Tree.LoadFromUtf8(U(Source));
      Sheet.Xslt40 := Xslt40;
      Sheet.LoadFromUtf8(U(Text), U('urn:test:sheet'));
      Transformer := TLandrixXmlXsltTransformer.Create(Sheet);
      Transformer.SetOutputProperty(U('omit-xml-declaration'), U('yes'));
      Result := LandrixXmlUtf8ToString(Transformer.TransformToUtf8(Tree));
    except
      on E: ELandrixXmlXsltError do
        if E.Code = xecUnsupported then
          Result := 'unsupported'
        else
          Result := 'error ' + E.XPathCode;
    end;
  finally
    Transformer.Free;
    Sheet.Free;
    Tree.Free;
  end;
end;

{ RunText for a stylesheet with these declarations }
function RunSheet(const Declarations, Source, Version: string; Xslt40: Boolean): string;
begin
  Result := RunText(Prolog + Version + '">' + Declarations + '</xsl:stylesheet>', Source, Xslt40);
end;

function Run40(const Declarations, Source: string): string;
begin
  Result := RunSheet(Declarations, Source, '4.0', True);
end;

{ The switch: XPath 4.0 and the rules of XSLT 4.0 only with Xslt40,
  whatever the version attribute says }
procedure TestSwitch;
const
  Version = AsText + '<xsl:template match="/"><xsl:value-of select="system-property(''xsl:version''), ' +
    'system-property(''xsl:xpath-version'')"/></xsl:template>';
  Syntax = AsText + '<xsl:template match="/"><xsl:value-of select="string-join(1 to 3, sep := `,`)"/></xsl:template>';
  Compatible = AsText + '<xsl:template match="/"><xsl:value-of select="//b"/></xsl:template>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  Raised: Boolean;
begin
  CheckEqualsStr('3.0 3.1', RunSheet(Version, '<a/>', '4.0', False), 'version="4.0" alone');
  CheckEqualsStr('4.0 4.0', RunSheet(Version, '<a/>', '4.0', True), 'version 4.0');
  CheckEqualsStr('4.0 4.0', RunSheet(Version, '<a/>', '3.0', True), 'version 3.0');
  CheckEqualsStr('error XPST0003', RunSheet(Syntax, '<a/>', '4.0', False), 'a keyword argument without the switch');
  CheckEqualsStr('1,2,3', RunSheet(StringReplace(Syntax, 'sep', 'separator', []), '<a/>', '3.0', True),
    'a keyword argument');
  CheckEqualsStr('1', RunSheet(Compatible, '<a><b>1</b><b>2</b></a>', '1.0', True), 'XSLT 1.0 behaviour');
  CheckEqualsStr('1 2', RunSheet(Compatible, '<a><b>1</b><b>2</b></a>', '2.0', True), 'version 2.0');
  { an element of a later version is ignored in forwards compatible mode
    only }
  CheckEqualsStr('error XTSE0010', RunSheet('<xsl:later/>' + Compatible, '<a/>', '4.0', True), 'unknown, version 4.0');
  CheckEqualsStr('', RunSheet('<xsl:later/>' + Compatible, '<a/>', '4.1', True), 'unknown, version 4.1');

  Sheet := TLandrixXmlXsltStylesheet.Create;
  try
    Check(not Sheet.Xslt40, 'off by default');
    Sheet.LoadFromUtf8(U(Prolog + '3.0"/>'), U('urn:test:sheet'));
    Raised := False;
    try
      Sheet.Xslt40 := True;
    except
      on E: ELandrixXmlError do
        Raised := E.Code = xecInvalidOperation;
    end;
    Check(Raised, 'set after loading');
  finally
    Sheet.Free;
  end;
end;

{ The rules of XPath 4.0 for as, also where no expression is evaluated }
procedure TestTypes;
const
  Enum = '<xsl:template match="/"><xsl:variable name="v" as="enum(''a'', ''b'')" select="''%s''"/>' +
    '<xsl:value-of select="$v"/></xsl:template>';
  Param = '<xsl:template match="/"><xsl:call-template name="t"><xsl:with-param name="p" select="%s"/>' +
    '</xsl:call-template></xsl:template><xsl:template name="t"><xsl:param name="p" as="(xs:date | xs:decimal)"/>' +
    '<xsl:value-of select="$p instance of xs:date, $p instance of xs:decimal"/></xsl:template>';
begin
  CheckEqualsStr('b', Run40(AsText + Format(Enum, ['b']), '<a/>'), 'an enumeration');
  CheckEqualsStr('error XTTE0570', Run40(AsText + Format(Enum, ['c']), '<a/>'), 'not in the enumeration');
  CheckEqualsStr('true false', Run40(AsText + Format(Param, ['current-date()']), '<a/>'), 'a choice');
  CheckEqualsStr('false true', Run40(AsText + Format(Param, ['1.5e0']), '<a/>'), 'xs:double to xs:decimal');
  CheckEqualsStr('error XTTE0590', Run40(AsText + Format(Param, ['true()']), '<a/>'), 'no type of the choice');
  CheckEqualsStr('2', Run40(AsText + '<xsl:template match="/"><xsl:variable name="r" ' +
    'as="record(x as xs:integer)" select="{ `x`: 2 }"/><xsl:value-of select="$r?x"/></xsl:template>', '<a/>'),
    'a record');
  CheckEqualsStr('1', Run40(AsText + '<xsl:param name="s" static="yes" as="enum(''a'')" select="''a''"/>' +
    '<xsl:template match="/"><xsl:value-of select="1" use-when="$s = `a`"/></xsl:template>', '<a/>'), 'static');
end;

{ A string template of XPath 4.0 in a value template }
procedure TestStringTemplate;
const
  Sheet = '<xsl:template match="/"><r a="{%s}"/></xsl:template>';
begin
  CheckEqualsStr('<r a="Ann''s 1"/>', Run40(Format(Sheet, ['`{//@n}''s {1}`']), '<a n="Ann"/>'), 'an apostrophe');
  CheckEqualsStr('<r a="}` {x"/>', Run40(Format(Sheet, ['`}}`` {{{`x`}`']), '<a/>'), 'doubled characters');
  CheckEqualsStr('<r a="[}]"/>', Run40(Format(Sheet, ['`[{ ''}'' (: } :) }]`']), '<a/>'), 'a brace in a literal');
  CheckEqualsStr('error XTSE0350', Run40(Format(Sheet, ['`x']), '<a/>'), 'no end');
end;

{ The default priorities (6.4): a union is one rule with the lowest
  priority of its branches, xsl:next-match does not run it twice }
procedure TestPriority;

  { which of two rules comes first for the element b of urn:p }
  function First(const A, B: string): string;
  begin
    Result := Run40(AsText + '<xsl:template match="/"><xsl:apply-templates select="//*:b"/></xsl:template>' +
      '<xsl:template match="' + A + '" xmlns:p="urn:p">A</xsl:template>' +
      '<xsl:template match="' + B + '" xmlns:p="urn:p">B</xsl:template>', '<a><b xmlns="urn:p"/></a>');
  end;

const
  Union = '<xsl:template match="/"><r><xsl:apply-templates select="//b"/></r></xsl:template>' +
    '<xsl:template match="b | a/b"><u><xsl:next-match/></u></xsl:template>' +
    '<xsl:template match="*"><e/></xsl:template>';
begin
  CheckEqualsStr('<r><u><e/></u></r>', Run40(Union, '<a><b/></a>'), 'a union is one rule');
  CheckEqualsStr('<r><u><u><e/></u></u></r>', RunSheet(Union, '<a><b/></a>', '4.0', False), 'a union in XSLT 3.0');
  { the last of two equal ones wins: A shows a higher priority of the
    first pattern }
  CheckEqualsStr('A', First('p:b', '*/p:b | *:b'), 'the lowest branch');
  CheckEqualsStr('A', First('p:b', 'element(p:*)'), 'element(p:*) -0.25');
  CheckEqualsStr('A', First('element(p:*)', 'element()'), 'element() -0.5');
  CheckEqualsStr('A', First('element(p:b|p:c)', 'element(p:b|p:*)'), 'element with a union of names');
  CheckEqualsStr('A', First('element(p:*, xs:untyped)', 'p:b'), 'element(p:*, T) 0.125');
  CheckEqualsStr('A', First('element(p:b, xs:untyped)', 'element(p:*, xs:untyped)'), 'element(N, T) 0.25');
  CheckEqualsStr('B', First('element(*, xs:untyped)', 'p:b'), 'element(*, T) 0');
  CheckEqualsStr('A', First('(p:b | p:c) except p:d', 'p:*'), 'except: that of the first operand');
  CheckEqualsStr('B', First('.[self::p:b]', '*/p:b'), '.[...] 0.5');
  CheckEqualsStr('A', First('p:b', 'child::(p:b|*:b)'), 'a union of node tests');
  { xpath-default-namespace="##any": b is *:b }
  CheckEqualsStr('A', First('p:b', 'b" xpath-default-namespace="##any'), 'any namespace');
  CheckEqualsStr('A', First('p:b', 'element(b)" xpath-default-namespace="##any'), 'any namespace, element()');
end;

{ Enclosing modes (6.8.5) }
procedure TestEnclosingMode;
const
  Root = '<xsl:template match="/"><r><xsl:apply-templates select="a" mode="m"/></r></xsl:template>';
begin
  { the default mode in it is the mode }
  CheckEqualsStr('<r><x><y/></x></r>', Run40(Root + '<xsl:mode name="m"><xsl:template match="a"><x>' +
    '<xsl:apply-templates/></x></xsl:template><xsl:template match="b"><y/></xsl:template></xsl:mode>',
    '<a><b/></a>'), 'the rules');
  CheckEqualsStr('<r><b/></r>', Run40(Root + '<xsl:mode name="m" on-no-match="shallow-copy">' +
    '<xsl:template match="a"><xsl:apply-templates/></xsl:template></xsl:mode>' +
    '<xsl:template match="b" mode="#all"><z/></xsl:template>', '<a><b/></a>'), 'mode="#all" is not for it');
  CheckEqualsStr('error XTSE4005', Run40('<xsl:mode><xsl:template match="a"/></xsl:mode>', '<a/>'), 'no name');
  CheckEqualsStr('error XTSE4010', Run40('<xsl:mode name="m"><xsl:template match="a" mode="m"/></xsl:mode>', '<a/>'),
    'a mode attribute');
  CheckEqualsStr('error XTSE4010', Run40('<xsl:mode name="m"><xsl:template name="a"/></xsl:mode>', '<a/>'),
    'a named template');
  CheckEqualsStr('error XTSE4015', Run40('<xsl:mode name="m" default-mode="#unnamed"><xsl:template match="a"/>' +
    '</xsl:mode>', '<a/>'), 'another default mode');
  CheckEqualsStr('error XTSE4020', Run40('<xsl:mode name="m"><xsl:template match="a"/></xsl:mode>' +
    '<xsl:template match="b" mode="m"/>', '<a/>'), 'a rule outside');
  CheckEqualsStr('error XTSE4025', Run40('<xsl:mode name="m"><xsl:template match="a"/></xsl:mode>' +
    '<xsl:mode name="m"/>', '<a/>'), 'declared twice');
  CheckEqualsStr('error XTSE0010', Run40('<xsl:mode name="m"><xsl:variable name="a"/></xsl:mode>', '<a/>'),
    'another child');
  CheckEqualsStr('error XTSE0260', RunSheet('<xsl:mode name="m"><xsl:template match="a"/></xsl:mode>', '<a/>',
    '3.0', False), 'in XSLT 3.0');
end;

{ xsl:next-match and xsl:apply-imports pass the parameters on (6.10) with
  version 4.0 }
procedure TestPassParams;

  function Run(const Version: string): string;
  begin
    Result := Run40('<xsl:template match="/"><r><xsl:apply-templates select="a"><xsl:with-param name="p" ' +
      'select="1"/><xsl:with-param name="q" select="2"/></xsl:apply-templates></r></xsl:template>' +
      '<xsl:template match="a" priority="2"><xsl:next-match' + Version + '><xsl:with-param name="q" select="3"/>' +
      '</xsl:next-match></xsl:template><xsl:template match="a" priority="1"><xsl:param name="p" select="0"/>' +
      '<xsl:param name="q"/><n p="{$p}" q="{$q}"/></xsl:template>', '<a/>');
  end;

begin
  CheckEqualsStr('<r><n p="1" q="3"/></r>', Run(''), 'version 4.0');
  CheckEqualsStr('<r><n p="0" q="3"/></r>', Run(' version="3.0"'), 'version 3.0');
end;

{ Functions (10.3): optional parameters, keyword arguments, names in no
  namespace }
procedure TestFunctions;
const
  Fn = '<xsl:function name="f:add" xmlns:f="urn:f"><xsl:param name="a"/><xsl:param name="b" required="no" ' +
    'select="count(//b)"/><xsl:param name="c" required="no"><xsl:value-of select="$g"/></xsl:param>' +
    '<xsl:sequence select="$a || `-` || $b || `-` || $c"/></xsl:function><xsl:variable name="g" select="`G`"/>';

  function Call(const Expression: string; const Functions: string = Fn): string;
  begin
    Result := Run40(AsText + Functions + '<xsl:template match="/"><xsl:value-of select="' + Expression +
      '" xmlns:f="urn:f"/></xsl:template>', '<a><b/><b/></a>');
  end;

begin
  CheckEqualsStr('1-2-G', Call('f:add(1)'), 'two defaults');
  CheckEqualsStr('1-5-G', Call('f:add(1, 5)'), 'one default');
  CheckEqualsStr('1-2-3', Call('f:add(1, 2, 3)'), 'none');
  CheckEqualsStr('1-2-7', Call('f:add(1, c := 7)'), 'a parameter left out before a keyword argument');
  CheckEqualsStr('1-4-G', Call('f:add(b := 4, a := 1)'), 'keywords in another order');
  CheckEqualsStr('1-2-G', Call('f:add#1(1)'), 'a named reference');
  CheckEqualsStr('1-2-9', Call('f:add(1, c := ?)(9)'), 'a partial application');
  CheckEqualsStr('1-2-G', Call('function-lookup(#f:add, 1)(1)'), 'function-lookup');
  CheckEqualsStr('false true true false', Call('(0, 1, 3, 4) ! function-available(`f:add`, .)'), 'function-available');
  CheckEqualsStr('error XPST0017', Call('f:add()'), 'too few arguments');
  CheckEqualsStr('error XPST0017', Call('f:add(b := 1)'), 'a required parameter without a value');
  CheckEqualsStr('error XPST0017', Call('f:add(1, d := 1)'), 'no such parameter');
  CheckEqualsStr('error XPST0017', Call('f:add(1, a := 1)'), 'given twice');
  { the defaults have the focus of the caller, but no other parameter }
  CheckEqualsStr('1 2 3', Call('(1 to 3) ! f:me()', '<xsl:function name="f:me" xmlns:f="urn:f">' +
    '<xsl:param name="i" required="no" select="."/><xsl:sequence select="$i"/></xsl:function>'), 'the focus');
  CheckEqualsStr('error XPST0008', Call('f:me(1)', '<xsl:function name="f:me" xmlns:f="urn:f">' +
    '<xsl:param name="i"/><xsl:param name="j" required="no" select="$i"/></xsl:function>'), 'another parameter');
  CheckEqualsStr('error XTSE0760', Call('f:me(1)', '<xsl:function name="f:me" xmlns:f="urn:f">' +
    '<xsl:param name="i" select="1"/></xsl:function>'), 'the default of a required parameter');
  { one before a required parameter: a keyword argument is needed }
  CheckEqualsStr('D1', Call('f:me(j := 1)', '<xsl:function name="f:me" xmlns:f="urn:f">' +
    '<xsl:param name="i" required="no" select="`D`"/><xsl:param name="j"/><xsl:sequence select="$i || $j"/>' +
    '</xsl:function>'), 'an optional parameter first');
  CheckEqualsStr('error XTSE0770', Call('1', Fn + '<xsl:function name="f:add" xmlns:f="urn:f"><xsl:param name="a"/>' +
    '</xsl:function>'), 'overlapping numbers of arguments');
  { no namespace }
  CheckEqualsStr('3 1', Call('count(1, 2), count((1))', '<xsl:function name="count"><xsl:param name="a"/>' +
    '<xsl:param name="b"/><xsl:sequence select="$a + $b"/></xsl:function>'), 'no namespace');
  CheckEqualsStr('error XTSE0740', Call('1', '<xsl:function name="count" visibility="public"/>'), 'public');
  CheckEqualsStr('false true', Call('function-available(`count`, 2), function-available(#count, 2)',
    '<xsl:function name="count"><xsl:param name="a"/><xsl:param name="b"/></xsl:function>'), 'function-available');
  CheckEqualsStr('yes', Call('1', '<xsl:template match="/" priority="9" use-when="function-available(' +
    'arity := 2, name := `contains`) and system-property(name := #xsl:version) = `4.0`">yes</xsl:template>'),
    'keywords in a static expression');
  CheckEqualsStr('error XTSE0740', RunSheet('<xsl:function name="count"/>', '<a/>', '3.0', False), 'in XSLT 3.0');
  CheckEqualsStr('error XTSE0020', RunSheet('<xsl:function name="f:x" xmlns:f="urn:f"><xsl:param name="a" ' +
    'required="no"/></xsl:function>', '<a/>', '3.0', False), 'optional in XSLT 3.0');
end;

{ The XSLT functions: keyword arguments, xs:QName names, the options of
  format-number }
procedure TestXsltFunctions;

  function Value(const Expression: string): string;
  begin
    Result := Run40(AsText + '<xsl:decimal-format name="de" decimal-separator="," grouping-separator="."/>' +
      '<xsl:key name="k" match="b" use="@i"/><xsl:template match="/"><xsl:value-of select="' + Expression +
      '"/></xsl:template>', '<a><b i="1"/><b i="2">x</b></a>');
  end;

begin
  CheckEqualsStr('x', Value('key(key-value := `2`, key-name := `k`)'), 'keywords of key');
  CheckEqualsStr('x', Value('key(#k, `2`)'), 'an xs:QName');
  CheckEqualsStr('[x]', Run40(AsText + '<xsl:key name="k" match="b" use="@i"/><xsl:template match="key(#k, `2`)">' +
    '[<xsl:value-of select="."/>]</xsl:template>', '<a><b i="1"/><b i="2">x</b></a>'), 'an xs:QName in a pattern');
  CheckEqualsStr('error XPST0017', Value('key(`k`, value := `2`)'), 'no such parameter');
  CheckEqualsStr('1.234,50', Value('format-number(1234.5, `#.##0,00`, `de`)'), 'a name');
  CheckEqualsStr('1.234,50', Value('format-number(1234.5, `#.##0,00`, { `format-name`: #de })'), 'an xs:QName');
  CheckEqualsStr('1.234,50', Value('format-number(1234.5, options := { `format-name`: `de` }, picture := `#.##0,00`)'),
    'the option format-name');
  CheckEqualsStr('1''234,50', Value('format-number(1234.5, `#_##0,00`, { `format-name`: `de`, ' +
    '`grouping-separator`: `_:''` })'), 'an option over the format');
  CheckEqualsStr('1.234,50', Value('format-number(1234.5, `#.##0,00`, { `format-name`: `de` })'), 'not changed');
  CheckEqualsStr('error FODF1280', Value('format-number(1, `0`, { `format-name`: `fr` })'), 'no such format');
  CheckEqualsStr('error FOTY0013', RunSheet(AsText + '<xsl:template match="/"><xsl:value-of ' +
    'select="format-number(1, ''0'', map{})"/></xsl:template>', '<a/>', '3.0', False), 'in XSLT 3.0');
end;

{ The text a package gives for the initial template / with the library
  packages Used and Middle ('' for none), or 'error CODE' }
function RunPackages(const Used, Middle, Main: string): string;
var
  Sheet: TLandrixXmlXsltStylesheet;
  Transformer: TLandrixXmlXsltTransformer;
  Packages: TLandrixXmlXsltPackageLibrary;
  Tree: TLandrixXmlXPathTree;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Packages := TLandrixXmlXsltPackageLibrary.Create;
  Tree := TLandrixXmlXPathTree.Create;
  Transformer := nil;
  try
    try
      Tree.LoadFromUtf8(U('<a><b/><b/></a>'));
      Packages.AddPackageUtf8(U(Used), U('urn:test:used'));
      if Middle <> '' then
        Packages.AddPackageUtf8(U(Middle), U('urn:test:middle'));
      Sheet.Xslt40 := True;
      Sheet.Packages := Packages;
      Sheet.LoadFromUtf8(U(Main), U('urn:test:main'));
      Transformer := TLandrixXmlXsltTransformer.Create(Sheet);
      Result := LandrixXmlUtf8ToString(Transformer.TransformToUtf8(Tree));
    except
      on E: ELandrixXmlXsltError do
        Result := 'error ' + E.XPathCode;
    end;
  finally
    Transformer.Free;
    Sheet.Free;
    Packages.Free;
    Tree.Free;
  end;
end;

{ An optional parameter of a function of a library package (3.4): every
  number of arguments is there or replaced }
procedure TestPackageFunctions;
const
  Head = '<xsl:package xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f" version="4.0" ' +
    'package-version="1" name="';
  Used = Head + 'urn:used"><xsl:function name="f:x" visibility="public"><xsl:param name="a"/><xsl:param name="b" ' +
    'required="no" select="count(//b)"/><xsl:sequence select="`x` || $a || $b"/></xsl:function>' +
    '<xsl:function name="f:twice" visibility="public"><xsl:sequence select="f:x(1), f:x(1, b := 5)"/>' +
    '</xsl:function></xsl:package>';

  function Run(const Override, Expression: string): string;
  begin
    Result := RunPackages(Used, '', Head + 'urn:main">' + AsText + '<xsl:use-package name="urn:used">' + Override +
      '</xsl:use-package><xsl:mode/><xsl:template match="/"><xsl:value-of select="' + Expression +
      '"/></xsl:template></xsl:package>');
  end;

const
  Renamed = '<xsl:override><xsl:function name="f:x" visibility="public"><xsl:param name="c"/><xsl:param name="d" ' +
    'required="no"/><xsl:sequence select="`y` || $c || $d"/></xsl:function></xsl:override>';
  Override = '<xsl:override><xsl:function name="f:x" visibility="public"><xsl:param name="a"/><xsl:param name="b"%s/>' +
    '<xsl:sequence select="`y` || $a || $b"/></xsl:function></xsl:override>';
begin
  CheckEqualsStr('x12 x13 x24', Run('', 'f:x(1), f:x(1, 3), f:x(b := 4, a := 2)'), 'accepted');
  CheckEqualsStr('error XPST0017', Run('<xsl:accept component="function" names="f:x#2" visibility="hidden"/>',
    'f:x(1)'), 'hidden');
  { a function of the package within the range of an accepted one }
  CheckEqualsStr('error XTSE3050', Run('</xsl:use-package><xsl:function name="f:x"><xsl:param name="c"/>' +
    '</xsl:function><xsl:use-package name="urn:used"><xsl:accept component="*" names="*" visibility="hidden"/>',
    'f:twice()'), 'overlapping numbers of arguments');
  { the parameter names are those of the function replaced }
  CheckEqualsStr('y12', Run(Renamed, 'f:x(b := 2, a := 1)'), 'keywords of an override');
  CheckEqualsStr('error XPST0017', Run(Renamed, 'f:x(d := 2, c := 1)'), 'the names of the override');
  CheckEqualsStr('f:x x1D', Run('<xsl:override><xsl:function name="f:x" visibility="public"><xsl:param name="a"/>' +
    '<xsl:param name="b" required="no"/><xsl:sequence select="string(function-name(xsl:original#1)), ' +
    'xsl:original($a, `D`)"/></xsl:function></xsl:override>', 'f:x(1)'), 'xsl:original with fewer arguments');
  { the calls in the used package too, there without a focus }
  CheckEqualsStr('y1D y12 y1D y15', Run(Format(Override, [' required="no" select="`D`"']), 'f:x(1), f:x(1, 2), ' +
    'f:twice()'), 'an override');
  CheckEqualsStr('error XTSE3070', Run(Format(Override, ['']), 'f:x(1, 2)'), 'required in the override');
end;

{ xsl:with-param in xsl:use-package (3.4.4): values for the parameters of
  the used package }
procedure TestPackageParameters;
const
  Head = '<xsl:package xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema" version="4.0" package-version="1" name="';
  Used = Head + 'urn:used"><xsl:param name="p" as="xs:string" select="`default`"/>' +
    '<xsl:param name="s" static="yes" select="1"/><xsl:param name="r" required="yes"/>' +
    '<xsl:variable name="q" select="`q` || $p"/>' +
    '<xsl:function name="f:x" visibility="public"><xsl:sequence select="$p, $q, $s, $r"/></xsl:function>' +
    '<xsl:function name="f:s" visibility="public"><xsl:sequence select="`many`" use-when="$s gt 1"/>' +
    '<xsl:sequence select="`one`" use-when="$s le 1"/></xsl:function></xsl:package>';
  R = '<xsl:with-param name="r" select="0"/>';

  function Run(const Params, Expression: string): string;
  begin
    Result := RunPackages(Used, '', Head + 'urn:main">' + AsText + '<xsl:variable name="g" select="count(//b)"/>' +
      '<xsl:variable name="st" static="yes" select="7"/><xsl:use-package name="urn:used">' + Params +
      '</xsl:use-package><xsl:mode/><xsl:template match="/"><xsl:value-of select="' + Expression +
      '"/></xsl:template></xsl:package>');
  end;

begin
  CheckEqualsStr('default qdefault 1 0 one', Run(R, 'f:x(), f:s()'), 'the required one only');
  CheckEqualsStr('error XTDE0050', Run('', 'f:x()'), 'the required one is missing');
  CheckEqualsStr('new qnew 1 0', Run(R + '<xsl:with-param name="p" select="`new`"/>', 'f:x()'), 'a select');
  { evaluated as a variable of the package that uses the other one: with
    its global variables and the document }
  CheckEqualsStr('2 q2 1 2', Run('<xsl:with-param name="r" select="$g"/><xsl:with-param name="p" select="string(' +
    'count(//b))"/>', 'f:x()'), 'variables and the document');
  CheckEqualsStr('new qnew 1 0', Run(R + '<xsl:with-param name="p" as="xs:string">new</xsl:with-param>', 'f:x()'),
    'content');
  CheckEqualsStr('error XTTE0590', Run(R + '<xsl:with-param name="p" select="1, 2"/>', 'f:x()'), 'not of the type');
  CheckEqualsStr('default qdefault 3 0 many', Run(R + '<xsl:with-param name="s" select="3"/>', 'f:x(), f:s()'),
    'a static parameter');
  CheckEqualsStr('error XTSE3012', Run('</xsl:use-package><xsl:use-package name="urn:used">' + R + '<xsl:with-param ' +
    'name="s" select="$later"/></xsl:use-package><xsl:variable name="later" static="yes" select="2"/>' +
    '<xsl:use-package name="urn:used">' + R, 'f:x()'), 'a static variable declared after it');
  CheckEqualsStr('4', RunPackages(Head + 'urn:used"><xsl:param name="s" static="yes" as="xs:integer" select="1"/>' +
    '<xsl:function name="f:x" visibility="public"><xsl:sequence select="$s"/></xsl:function></xsl:package>', '',
    Head + 'urn:main">' + AsText + '<xsl:use-package name="urn:used"><xsl:with-param name="s" select="4"/>' +
    '</xsl:use-package><xsl:mode/><xsl:template match="/"><xsl:value-of select="f:x()"/></xsl:template></xsl:package>'),
    'a static parameter with a type, the first static declaration');
  CheckEqualsStr('true false true', RunPackages(Head + 'urn:used"><xsl:variable name="own" static="yes" ' +
    'select="parse-xml(''&lt;own/>'')"/><xsl:param name="s" static="yes" select="$own"/>' +
    '<xsl:function name="f:x" visibility="public"><xsl:sequence select="true()" use-when="exists($s/given)"/>' +
    '<xsl:sequence select="exists($s/own), exists($s/given)"/></xsl:function></xsl:package>', '',
    Head + 'urn:main">' + AsText + '<xsl:variable name="doc" static="yes" select="parse-xml(''&lt;given/>'')"/>' +
    '<xsl:use-package name="urn:used"><xsl:with-param name="s" select="$doc"/></xsl:use-package><xsl:mode/>' +
    '<xsl:template match="/"><xsl:value-of select="f:x()"/></xsl:template></xsl:package>'),
    'a document for a static parameter');
  CheckEqualsStr('false false', RunPackages(Head + 'urn:used"><xsl:param name="s" static="yes" select="1"/>' +
    '<xsl:function name="f:x" visibility="public"><xsl:sequence select="true()" use-when="$s?a"/>' +
    '<xsl:sequence select="false()" use-when="not($s?a)"/><xsl:sequence select="$s?a"/></xsl:function></xsl:package>',
    '', Head + 'urn:main">' + AsText + '<xsl:use-package name="urn:used"><xsl:with-param name="s" ' +
    'select="map{''a'': function-available(''copy-of'', 1)}"/></xsl:use-package><xsl:mode/>' +
    '<xsl:template match="/"><xsl:value-of select="f:x()"/></xsl:template></xsl:package>'),
    'the value of a static parameter is a static expression at run time too');
  CheckEqualsStr('default qdefault 7 0 many', Run(R + '<xsl:with-param name="s" select="$st"/>', 'f:x(), f:s()'),
    'a static variable for it');
  CheckEqualsStr('error XTSE3012', Run(R + '<xsl:with-param name="s" select="$g"/>', 'f:x()'), 'not static');
  CheckEqualsStr('error XTSE3012', Run(R + '<xsl:with-param name="s">3</xsl:with-param>', 'f:x()'), 'no select');
  CheckEqualsStr('default qdefault 1 0', Run(R + '<xsl:with-param name="unknown" select="3"/>', 'f:x()'),
    'no parameter of the package: ignored');
  CheckEqualsStr('error XPST0008', Run(R + '<xsl:with-param name="unknown" select="$nothing"/>', 'f:x()'),
    'an error in an ignored one');
  CheckEqualsStr('error XTSE0670', Run(R + R, 'f:x()'), 'the same name twice');
  { the type of a variable without "as" (3.4.5.3) }
  CheckEqualsStr('new', RunPackages(Head + 'urn:used"><xsl:variable name="v" visibility="public"><c>old</c>' +
    '</xsl:variable></xsl:package>', '', Head + 'urn:main">' + AsText + '<xsl:use-package name="urn:used">' +
    '<xsl:override><xsl:variable name="v" as="document-node()" select="parse-xml(`&lt;c>new&lt;/c>`)"/>' +
    '</xsl:override></xsl:use-package><xsl:mode/><xsl:template match="/"><xsl:value-of select="$v"/>' +
    '</xsl:template></xsl:package>'), 'a variable with content overridden by a document node');
  CheckEqualsStr('error XTSE0020', Run('<xsl:with-param name="r" select="0" tunnel="yes"/>', 'f:x()'), 'tunnel');
  { a value of the package in the middle, for its own use only }
  CheckEqualsStr('mid qmid 5 0', RunPackages(Used, Head + 'urn:middle"><xsl:variable name="v" select="`mid`"/>' +
    '<xsl:use-package name="urn:used">' + R + '<xsl:with-param name="p" select="$v"/><xsl:with-param name="s" ' +
    'select="5"/></xsl:use-package><xsl:function name="f:m" visibility="public"><xsl:sequence select="f:x()"/>' +
    '</xsl:function></xsl:package>', Head + 'urn:main">' + AsText + '<xsl:use-package name="urn:middle"/><xsl:mode/>' +
    '<xsl:template match="/"><xsl:value-of select="f:m()"/></xsl:template></xsl:package>'), 'a package in between');
  { a parameter is private (3.4.3.1): both packages may have one of a name }
  CheckEqualsStr('de q-de', RunPackages(Head + 'urn:used"><xsl:param name="p" select="`en`"/><xsl:function ' +
    'name="f:x" visibility="public"><xsl:sequence select="`q-` || $p"/></xsl:function></xsl:package>', '', Head +
    'urn:main">' + AsText + '<xsl:param name="p" select="`de`"/><xsl:use-package name="urn:used"><xsl:with-param ' +
    'name="p" select="$p"/></xsl:use-package><xsl:mode/><xsl:template match="/"><xsl:value-of ' +
    'select="$p, f:x()"/></xsl:template></xsl:package>'), 'a parameter of the same name');
  CheckEqualsStr('error XPST0008', Run(R, '$p'), 'the parameter in the package that uses it');
  CheckEqualsStr('error XPST0008', RunPackages(Used, Head + 'urn:middle"><xsl:use-package name="urn:used">' + R +
    '</xsl:use-package></xsl:package>', Head + 'urn:main">' + AsText + '<xsl:use-package name="urn:middle"/>' +
    '<xsl:mode/><xsl:template match="/"><xsl:value-of select="$p"/></xsl:template></xsl:package>'),
    'the parameter two packages up');
  CheckEqualsStr('error XTSE0010', RunSheet('<xsl:use-package name="urn:used">' + R + '</xsl:use-package>', '<a/>',
    '3.0', False), 'not in XSLT 3.0');
end;

{ names as arguments in static expressions, type-available() and the
  default namespace as an extension namespace }
procedure TestNamesAndDefaults;
begin
  CheckEqualsStr('true true false', Run40(AsText + '<xsl:variable name="f" static="yes" ' +
    'select="function-available(?, 1)"/><xsl:variable name="e" static="yes" select="element-available#1"/>' +
    '<xsl:variable name="r" static="yes" xmlns:fn="http://www.w3.org/2005/xpath-functions" ' +
    'select="$f(#fn:abs), $e(#xsl:switch), $f(`nothing`)"/>' +
    '<xsl:template match="/"><xsl:value-of select="$r"/></xsl:template>', '<a/>'),
    'an xs:QName for a function item in a static expression');
  CheckEqualsStr('true true false', Run40(AsText + '<xsl:template match="/"><xsl:value-of ' +
    'xpath-default-namespace="http://www.w3.org/2001/XMLSchema" select="type-available(`integer`)"/>' +
    '<xsl:text> </xsl:text><xsl:value-of xpath-default-namespace="##any" select="type-available(`integer`)"/>' +
    '<xsl:text> </xsl:text><xsl:value-of select="type-available(`integer`)"/></xsl:template>', '<a/>'),
    'type-available() without a prefix');
  CheckEqualsStr('<r/>', Run40('<xsl:template match="/"><w xmlns="urn:widgets" ' +
    'xsl:extension-element-prefixes="#default"><xsl:fallback><r xmlns=""/></xsl:fallback></w></xsl:template>',
    '<a/>'), 'the fallback of an extension instruction');
  CheckEqualsStr('<p:r xmlns:p="urn:p"/>', Run40('<xsl:template match="/"><p:r xmlns="urn:widgets" xmlns:p="urn:p" ' +
    'xsl:extension-element-prefixes="#default"/></xsl:template>', '<a/>'),
    'the default namespace is not copied to the result');
end;

{ the method html of Serialization 4.0: custom elements, and characters
  the encoding does not have in a script }
procedure TestHtmlOutput;

  { the bytes of the result in Encoding, all of them ASCII here }
  function Html(const Encoding, Content: string): string;
  var
    Sheet: TLandrixXmlXsltStylesheet;
    Transformer: TLandrixXmlXsltTransformer;
    Tree: TLandrixXmlXPathTree;
    Stream: TMemoryStream;
    Bytes: TLandrixXmlUtf8;
  begin
    Sheet := TLandrixXmlXsltStylesheet.Create;
    Transformer := nil;
    Stream := nil;
    Tree := TLandrixXmlXPathTree.Create;
    try
      try
        Tree.LoadFromUtf8('<a/>');
        Sheet.Xslt40 := True;
        Sheet.LoadFromUtf8(U(Prolog + '4.0"><xsl:output method="html" indent="yes" encoding="' + Encoding +
          '"/><xsl:template match="/">' + Content + '</xsl:template></xsl:stylesheet>'), 'urn:test:sheet');
        Transformer := TLandrixXmlXsltTransformer.Create(Sheet);
        Stream := TMemoryStream.Create;
        Transformer.Transform(Tree, Stream);
        SetString(Bytes, PAnsiChar(Stream.Memory), Integer(Stream.Size));
        Result := LandrixXmlUtf8ToString(Bytes);
      except
        on E: ELandrixXmlXPathError do
          Result := 'error ' + E.XPathCode;
      end;
    finally
      Stream.Free;
      Transformer.Free;
      Sheet.Free;
      Tree.Free;
    end;
  end;

begin
  CheckEqualsStr('<p>#<order-id>42</order-id>.</p>', Html('UTF-8', '<p>#<order-id>42</order-id>.</p>'),
    'a custom element is inline');
  CheckEqualsStr('error SERE0008', Html('US-ASCII', '<script>var x = "M&#xfc;nchen";</script>'), 'a script');
  CheckEqualsStr('error SERE0008', Html('US-ASCII', '<script><xsl:text disable-output-escaping="yes">x = "&#xfc;"' +
    '</xsl:text></script>'), 'a script, disable-output-escaping');
  CheckEqualsStr('<b>M&#xfc;nchen</b>', Html('US-ASCII', '<b>M&#xfc;nchen</b>'), 'a text');
end;

{ An element with the name of a named template calls it (10.1.3) }
procedure TestTemplateCall;
const
  Ext = '<xsl:template name="e:t" xmlns:e="urn:e">';

  function Typed(const Value, AsType: string): string;
  begin
    Result := Run40(AsText + Ext + '<xsl:param name="p" as="' + AsType + '"/><xsl:value-of select="$p" ' +
      'separator=","/></xsl:template><xsl:template match="/"><e:t xmlns:e="urn:e" xsl:extension-element-prefixes="e" ' +
      'p="' + Value + '"/></xsl:template>', '<a><b/><b/></a>');
  end;

begin
  { an attribute value template for one atomic item }
  CheckEqualsStr('n2', Typed('n{count(//b)}', 'xs:string'), 'xs:string');
  CheckEqualsStr('12', Typed('1{count(//b)}', 'xs:integer'), 'xs:integer');
  CheckEqualsStr('u', Typed('u', 'enum(''u'', ''v'')'), 'an enumeration');
  CheckEqualsStr('error XTTE0590', Typed('x', 'xs:integer'), 'not an integer');
  CheckEqualsStr('e:q', Typed('e:{`q`}', 'xs:QName'), 'xs:QName');
  CheckEqualsStr('2026-12-30', Typed('2026-12-30', '(xs:date | xs:time)'), 'a choice of atomic types');
  CheckEqualsStr('true', Typed(' y{`es`} ', 'xs:boolean'), 'xs:boolean');
  CheckEqualsStr('false', Typed('0', 'xs:boolean'), 'xs:boolean 0');
  CheckEqualsStr('error XTSE0020', Typed('maybe', 'xs:boolean'), 'no boolean');
  CheckEqualsStr('error XTDE0030', Typed('{`maybe`}', 'xs:boolean'), 'no boolean at run time');
  { an expression for every other type }
  CheckEqualsStr('2', Typed('count(//b)', 'xs:integer?'), 'an occurrence indicator');
  CheckEqualsStr('1,2', Typed('1 to 2', 'xs:integer*'), 'a sequence');
  CheckEqualsStr('2', Typed('count(//b)', 'item()'), 'item()');
end;

{ The parameters, content and names of these calls }
procedure TestTemplateCallRules;

  function Call(const Element, Content: string): string;
  begin
    Result := Run40(AsText + '<xsl:template name="e:t" xmlns:e="urn:e">' + Content + '</xsl:template>' +
      '<xsl:template match="/"><xsl:apply-templates select="a"><xsl:with-param name="t" select="`T`" tunnel="yes"/>' +
      '</xsl:apply-templates></xsl:template><xsl:template match="a" xmlns:e="urn:e" ' +
      '>' + Element + '</xsl:template>', '<a><b/><b/></a>');
  end;

const
  P = '<xsl:param name="p" select="`D`"/><xsl:value-of select="name(), $p"/>';
  X = ' xsl:extension-element-prefixes="e"';
begin
  CheckEqualsStr('a D', Call('<e:t' + X + '/>', P), 'the default, the focus');
  CheckEqualsStr('a 2', Call('<e:t' + X + ' p="count(b)"/>', P), 'an expression without a type');
  CheckEqualsStr('error XTSE0680', Call('<e:t' + X + ' q="1"/>', P), 'no such parameter');
  CheckEqualsStr('error XTSE0690', Call('<e:t' + X + '/>', '<xsl:param name="p" required="yes"/>'), 'required');
  CheckEqualsStr('T', Call('<e:t' + X + '/>', '<xsl:param name="t" tunnel="yes"/><xsl:value-of select="$t"/>'),
    'a tunnel parameter passes through');
  CheckEqualsStr('error XTSE0680', Call('<e:t' + X + ' t="1"/>', '<xsl:param name="t" tunnel="yes"/>'),
    'a tunnel parameter is not set');
  CheckEqualsStr('a D', Call('<e:t' + X + '><xsl:fallback>F</xsl:fallback></e:t>', P), 'xsl:fallback');
  CheckEqualsStr('error XTSE0010', Call('<e:t' + X + '><b/></e:t>', P), 'content');
  CheckEqualsStr('F', Call('<e:u' + X + '><xsl:fallback>F</xsl:fallback></e:u>', P), 'another name');
  CheckEqualsStr('', Call('<e:t/>', P), 'no extension namespace');
  CheckEqualsStr('a D', Call('<t xmlns="urn:e" xsl:extension-element-prefixes="#default"/>', P), 'the default namespace');
  CheckEqualsStr('F', RunSheet(AsText + '<xsl:template name="e:t" xmlns:e="urn:e"/><xsl:template match="/">' +
    '<e:t xmlns:e="urn:e"' + X + '><xsl:fallback>F</xsl:fallback></e:t></xsl:template>', '<a/>', '3.0', False),
    'in XSLT 3.0');
end;

{ A template of a library package called by its name, also where a third
  package overrides it }
procedure TestPackageTemplateCall;
const
  Head = '<xsl:package xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:e="urn:e" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema" extension-element-prefixes="e" version="4.0" ' +
    'package-version="1" name="';
  Used = Head + 'urn:used"><xsl:template name="e:t" visibility="public"><xsl:param name="p" as="xs:string"/>' +
    '[<xsl:value-of select="$p"/>]</xsl:template></xsl:package>';
  Middle = Head + 'urn:middle"><xsl:use-package name="urn:used"><xsl:accept component="template" names="e:t" ' +
    'visibility="public"/></xsl:use-package><xsl:template name="e:m" visibility="public"><e:t p="m"/>' +
    '</xsl:template></xsl:package>';

  function Main(const Override, Name: string): string;
  begin
    Result := Head + 'urn:main">' + AsText + '<xsl:use-package name="urn:middle">' + Override + '</xsl:use-package>' +
      '<xsl:mode/><xsl:template match="/">' + Name + '</xsl:template></xsl:package>';
  end;

const
  Override = '<xsl:override><xsl:template name="e:t"><xsl:param name="p" as="xs:string"/>(<xsl:value-of ' +
    'select="$p"/>)</xsl:template></xsl:override>';
begin
  CheckEqualsStr('[m][x]', RunPackages(Used, Middle, Main('', '<e:m/><e:t p="x"/>')), 'accepted');
  CheckEqualsStr('(m)(x)', RunPackages(Used, Middle, Main(Override, '<e:m/><e:t p="x"/>')), 'overridden');
end;

{ xsl:switch, and the attributes in place of content of xsl:if, xsl:when
  and xsl:otherwise }
procedure TestConditions;

  function Switch(const Select, Branches: string): string;
  begin
    Result := Run40(AsText + '<xsl:template match="/"><xsl:switch select="' + Select + '">' + Branches +
      '</xsl:switch></xsl:template>', '<a n="2"/>');
  end;

  function Instr(const Body: string): string;
  begin
    Result := Run40(AsText + '<xsl:template match="/">' + Body + '</xsl:template>', '<a n="2"/>');
  end;

const
  Branches = '<xsl:when test="1, 3">odd</xsl:when><xsl:when test="2" select="`even`"/>' +
    '<xsl:otherwise>other</xsl:otherwise>';
begin
  CheckEqualsStr('odd', Switch('3', Branches), 'a sequence constructor');
  CheckEqualsStr('even', Switch('2', Branches), 'a select attribute');
  CheckEqualsStr('even', Switch('/a/@n', Branches), 'a node is atomized, untyped as a number');
  CheckEqualsStr('other', Switch('5', Branches + '<xsl:fallback>x</xsl:fallback>'), 'xsl:otherwise');
  CheckEqualsStr('', Switch('5', '<xsl:when test="1">x</xsl:when>'), 'no xsl:otherwise');
  CheckEqualsStr('b', Switch('1', '<xsl:when test="()">a</xsl:when><xsl:when test="3, 1">b</xsl:when>'),
    'an empty test');
  CheckEqualsStr('2', Switch('2', '<xsl:when test="/a/@n"><xsl:switch select="`x`"><xsl:when test="`x`" ' +
    'select="string(/a/@n)"/></xsl:switch></xsl:when>'), 'nested');
  CheckEqualsStr('error XPTY0004', Switch('1, 2', Branches), 'two selectors');
  CheckEqualsStr('error XPTY0004', Switch('()', Branches), 'no selector');
  CheckEqualsStr('error XTSE0010', Switch('1', ''), 'no xsl:when');
  CheckEqualsStr('error XTSE0010', Switch('1', '<xsl:fallback/>' + Branches), 'xsl:fallback first');
  CheckEqualsStr('error XTSE3185', Switch('1', '<xsl:when test="1" select="1">x</xsl:when>'), 'select and content');

  CheckEqualsStr('y', Instr('<xsl:if test="/a" then="`y`" else="`n`"/>'), 'then');
  CheckEqualsStr('n', Instr('<xsl:if test="/b" then="`y`" else="`n`"/>'), 'else');
  CheckEqualsStr('n', Instr('<xsl:if test="/b" else="`n`">y</xsl:if>'), 'content and else');
  CheckEqualsStr('', Instr('<xsl:if test="/b" then="`y`"/>'), 'then alone');
  CheckEqualsStr('error XTSE0010', Instr('<xsl:if test="/b" then="`y`">y</xsl:if>'), 'then and content');
  CheckEqualsStr('b', Instr('<xsl:choose><xsl:when test="/b" select="`a`"/><xsl:otherwise select="`b`"/></xsl:choose>'),
    'xsl:choose');
  CheckEqualsStr('[1] a', Instr('<xsl:analyze-string select="`1a`" regex="[0-9]"><xsl:matching-substring ' +
    'select="`[{.}]`"/><xsl:non-matching-substring select="."/></xsl:analyze-string>'), 'xsl:analyze-string');
  CheckEqualsStr('error XTSE0090', RunSheet('<xsl:template match="/"><xsl:if test="/b" then="1"/></xsl:template>',
    '<a/>', '3.0', False), 'XSLT 3.0');
  CheckEqualsStr('y', RunSheet(AsText + '<xsl:template match="/"><xsl:for-each select="/a" separator="{1 idiv 0}">' +
    '<xsl:if test="/a">y</xsl:if></xsl:for-each></xsl:template>', '<a/>', '4.0', False), 'forwards compatible');
end;

{ xsl:text and xsl:value-of alike, xsl:sequence with as, xsl:select,
  xsl:note, separator }
procedure TestInstructions;

  function Instr(const Body: string): string;
  begin
    Result := Run40('<xsl:template match="/">' + Body + '</xsl:template><xsl:template match="b">[<xsl:value-of ' +
      'select="."/>]</xsl:template>', '<a><b>1</b><b>2</b></a>');
  end;

begin
  CheckEqualsStr('<r>1|2</r>', Instr('<r><xsl:text select="1 to 2" separator="|"/></r>'), 'xsl:text select');
  CheckEqualsStr('<r>  12  </r>', Instr('<r><xsl:text>  <xsl:sequence select="1 to 2"/>  </xsl:text></r>'),
    'xsl:text with instructions');
  CheckEqualsStr('<r>1 2</r>', Instr('<r xsl:version="1.0"><xsl:text select="1 to 2"/></r>'), 'XSLT 1.0 behaviour');
  CheckEqualsStr('error XTSE0870', Instr('<xsl:text select="1">x</xsl:text>'), 'select and content');
  CheckEqualsStr('<r>&lt;</r>', Instr('<r><xsl:text cdata="no" disable-output-escaping="yes">&lt;</xsl:text></r>'),
    'cdata switches disable-output-escaping off');
  CheckEqualsStr('<r a="&lt;">a<![CDATA[<]]]]><![CDATA[>]]>b<![CDATA[c]]></r>', Instr('<r><xsl:attribute name="a">' +
    '<xsl:text cdata="yes">&lt;</xsl:text></xsl:attribute>a<xsl:text cdata="yes">&lt;]]&gt;</xsl:text>b' +
    '<xsl:where-populated><xsl:value-of select="`c`" cdata="{true()}"/></xsl:where-populated></r>'), 'cdata');
  CheckEqualsStr('<r><![CDATA[a]]>&lt;</r>', Instr('<r><xsl:document><xsl:value-of select="`a`" cdata="yes"/>' +
    '</xsl:document><xsl:variable name="v"><xsl:text cdata="yes">&lt;</xsl:text></xsl:variable><xsl:copy-of ' +
    'select="$v"/></r>'), 'cdata in a document node and in a variable');
  CheckEqualsStr('error XTSE0870', Instr('<xsl:text select="1"> </xsl:text>'), 'white space in xsl:text is content');
  CheckEqualsStr('error XTSE0020', Instr('<xsl:if test="/b"><xsl:text cdata="$c">x</xsl:text></xsl:if>'), 'cdata="$c"');
  CheckEqualsStr('error XTDE0030', Instr('<xsl:text cdata="{`maybe`}">x</xsl:text>'), 'cdata is yes or no');

  CheckEqualsStr('<r>true</r>', Instr('<r><xsl:variable name="v" as="item()"><xsl:sequence select="/a/b[1]" ' +
    'as="xs:integer"/></xsl:variable><xsl:sequence select="$v instance of xs:integer"/></r>'), 'xsl:sequence as');
  CheckEqualsStr('error XPTY0004', Instr('<xsl:sequence as="xs:integer" select="1, 2"/>'), 'not of the type');
  CheckEqualsStr('error FORG0001', Instr('<xsl:sequence as="xs:integer">x</xsl:sequence>'), 'not castable');
  CheckEqualsStr('<r>2</r>', Instr('<r><xsl:select as="xs:integer"><xsl:fallback>x</xsl:fallback>' +
    'count({ "a": /a/b } ? a)</xsl:select></r>'), 'xsl:select');
  CheckEqualsStr('<r>3 1</r>', Run40('<xsl:variable name="g"><xsl:select>1 to 3</xsl:select></xsl:variable>' +
    '<xsl:template match="/"><xsl:variable name="v"><xsl:map><xsl:map-entry key="1" select="2"/></xsl:map>' +
    '</xsl:variable><r><xsl:sequence select="count($g), map:size($v)"/></r></xsl:template>', '<a/>'),
    'no document node in a variable');
  CheckEqualsStr('<r/>', Instr('<r><xsl:select> </xsl:select></r>'), 'an empty xsl:select');
  CheckEqualsStr('error XTSE0010', Instr('<xsl:select>1<b/></xsl:select>'), 'an element in xsl:select');

  CheckEqualsStr('<r>1, 2</r>', Instr('<r><xsl:for-each select="//b" separator=", "><xsl:value-of select="."/>' +
    '</xsl:for-each></r>'), 'xsl:for-each separator');
  CheckEqualsStr('<r>[2]-[1]</r>', Instr('<r><xsl:apply-templates select="//b" separator="{`-`}"><xsl:sort ' +
    'select="." order="descending"/></xsl:apply-templates></r>'), 'xsl:apply-templates separator');

  CheckEqualsStr('<r>ab</r>', Instr('<xsl:note select="x"><xsl:no/></xsl:note><r><xsl:text>a<xsl:note>n</xsl:note>' +
    'b</xsl:text> <xsl:note/> </r>'), 'xsl:note in a template');
  CheckEqualsStr('x', Run40('<xsl:note/>' + AsText + '<xsl:template match="/"><xsl:note/><xsl:call-template name="t">' +
    '<xsl:note/><xsl:with-param name="p" select="`x`"/></xsl:call-template></xsl:template><xsl:template name="t">' +
    '<xsl:note/><xsl:param name="p"/><xsl:value-of select="$p"/></xsl:template>', '<a/>'), 'xsl:note elsewhere');
end;

procedure TestGroups;

  function Groups(const Select, Attributes: string): string;
  begin
    Result := Run40('<xsl:template match="/"><r><xsl:for-each-group select="' + Select + '" ' + Attributes +
      '>(<xsl:value-of select="current-group()"/>)</xsl:for-each-group></r></xsl:template>', '<a/>');
  end;

  function Kept(const Body: string): string;
  begin
    Result := Run40('<xsl:template match="/">' + Body + '</xsl:template>', '<a><b>1</b><b>2</b></a>');
  end;

const
  Distinct = 'merge-when="not($group-a = $group-b)"';
begin
  CheckEqualsStr('<r>(1 2 3)(4 5 6)(7)</r>', Groups('1 to 7', 'split-when="count($group) = 3"'), 'split-when');
  CheckEqualsStr('<r>(1 2)(5 6 7)(10)</r>', Groups('1, 2, 5, 6, 7, 10', 'split-when="$next ne foot($group) + 1"'),
    'split-when with $next');
  CheckEqualsStr('<r>(1)(2 3)(4)</r>', Groups('1 to 4', 'split-when=". = 2 or position() = last()"'),
    'the focus of split-when');
  CheckEqualsStr('<r/>', Groups('()', 'split-when="true()"'), 'split-when, nothing');
  CheckEqualsStr('<r>(4 1 5 9)(1 4)(1)</r>', Groups('4, 1, 5, 1, 9, 4, 1', Distinct), 'merge-when');
  CheckEqualsStr('<r>(1 3 2)(7 8)(20)</r>', Groups('1, 7, 3, 20, 8, 2',
    'merge-when="some $a in $group-a, $b in $group-b satisfies abs($a - $b) le 1"'),
    'merge-when, transitive, in population order');
  CheckEqualsStr('<r>(1 2 3)(4)</r>', Groups('1 to 4', 'merge-when="position() = 1 and last() gt 2"'),
    'the position and the number of the groups');
  CheckEqualsStr('error XPDY0002', Groups('1 to 4', 'merge-when=". = 1"'), 'no context item');
  CheckEqualsStr('error XTSE1080', Groups('1', 'merge-when="1" split-when="1"'), 'both');
  CheckEqualsStr('error XTSE1090', Groups('1', 'split-when="1" composite="yes"'), 'composite');
  CheckEqualsStr('error XTSE1090', Groups('1', 'group-starting-with="b" composite="no"'), 'composite="no"');
  CheckEqualsStr('error XPST0008', Groups('1', 'split-when="$group-a"'), 'the variables of the other one');
  CheckEqualsStr('<r>1 2 3 5;4 6;7;</r>', Kept('<r><xsl:for-each-group select="4, 1, 5, 1, 9, 4, 1" ' + Distinct +
    '><xsl:value-of select="current-grouping-key()"/>;</xsl:for-each-group></r>'), 'the keys: positions');
  CheckEqualsStr('error XTDE1071', Kept('<xsl:for-each-group select="1" split-when="1"><xsl:value-of ' +
    'select="current-grouping-key()"/></xsl:for-each-group>'), 'no key with split-when');
  CheckEqualsStr('<r>(0.1)(0.1)</r>', Groups('0.1, xs:double(`0.1`)', 'group-by="."'), 'numbers by their exact value');
  CheckEqualsStr('<r>(1 1)</r>', Groups('1, xs:double(`1`)', 'group-by="."'), 'equal numbers');

  { what a function item keeps }
  CheckEqualsStr('<r>1 3 0</r>', Kept('<r><xsl:for-each-group select="1 to 3" group-by=". mod 2"><xsl:if ' +
    'test="position() = 1"><xsl:variable name="g" select="current-group#0"/><xsl:variable name="k" ' +
    'select="function-lookup(#current-grouping-key, 0)"/><xsl:for-each-group select="5 to 6" group-by="0">' +
    '<xsl:value-of select="$g(), current-grouping-key()"/></xsl:for-each-group><xsl:if test="$k() ne 1">x</xsl:if>' +
    '</xsl:if></xsl:for-each-group></r>'), 'current-group#0');
  CheckEqualsStr('<r>2</r>', Kept('<r><xsl:variable name="c" as="function(*)"><xsl:for-each select="//b[2]">' +
    '<xsl:sequence select="current#0"/></xsl:for-each></xsl:variable><xsl:value-of select="$c()"/></r>'), 'current#0');
  CheckEqualsStr('<r>2 2</r>', Kept('<r><xsl:variable name="c" as="function(*)"><xsl:for-each select="//b[2]">' +
    '<xsl:sequence select="current#0"/></xsl:for-each></xsl:variable><xsl:value-of select="' +
    'for-each(1 to 2, fn($x) { $c() })"/></r>'), 'current#0 called in an inline function');
  CheckEqualsStr('<r>b</r>', Kept('<r><xsl:variable name="g" as="function(*)"><xsl:analyze-string select="`abc`" ' +
    'regex="a(b)c"><xsl:matching-substring select="regex-group#1"/></xsl:analyze-string></xsl:variable>' +
    '<xsl:value-of select="$g(1)"/></r>'), 'regex-group#1');
  CheckEqualsStr('error XTDE1061', Kept('<xsl:for-each-group select="1" group-by="."><xsl:value-of ' +
    'select="fn(){current-group()}()"/></xsl:for-each-group>'), 'an inline function keeps nothing');
end;

{ key() compares by atomic-equal }
procedure TestKeys;

  function Found(const Use, Value: string; const More: string = ''): string;
  begin
    Result := Run40('<xsl:key name="k" match="b" use="' + Use + '" ' + More + '/><xsl:template match="/"><r>' +
      '<xsl:value-of select="key(`k`, ' + Value + ')/@n"/></r></xsl:template>',
      '<a><b n="1">NaN</b><b n="2">7</b><b n="3">10:00:00</b><b n="4">10:00:00Z</b></a>');
  end;

const
  Times = 'if (. castable as xs:time) then xs:time(.) else ()';
begin
  CheckEqualsStr('<r>2</r>', Found('number(.)', '7'), 'a number');
  CheckEqualsStr('<r>1 3 4</r>', Found('number(.)', 'xs:double(`NaN`)'), 'NaN');
  CheckEqualsStr('<r>1 3 4</r>', Found('number(.), 1', '(number(`x`), 1)', 'composite="yes"'), 'NaN in a composite key');
  CheckEqualsStr('<r/>', Found('number(.)', 'xs:untypedAtomic(`7`)'), 'an untyped value is a string');
  CheckEqualsStr('<r/>', Found('number(.)', 'xs:untypedAtomic(`x`)'), 'and not cast');
  CheckEqualsStr('<r>3</r>', Found(Times, 'xs:time(`10:00:00`)'), 'no time zone');
  CheckEqualsStr('<r>4</r>', Found(Times, 'xs:time(`11:00:00+01:00`)'), 'a time zone');
  CheckEqualsStr('<r>(1 1 2)(1)</r>', Run40('<xsl:template match="/"><r>' +
    '<xsl:for-each-group select="xs:date(`2026-01-02Z`), ' +
    'xs:date(`2026-01-02+00:00`), xs:date(`2026-01-02`), xs:date(`2026-01-02+01:00`)" ' +
    'group-by="."><xsl:text>(</xsl:text>' +
    '<xsl:value-of ' +
    'select="current-group() ! (if (timezone-from-date(.) instance of empty-sequence()) then 2 else 1)"/>' +
    '<xsl:text>)</xsl:text></xsl:for-each-group></r></xsl:template>', '<a/>'),
    'groups of dates: the implicit time zone');
  CheckEqualsStr('<r>1</r>', Run40('<xsl:template match="/"><r><xsl:for-each-group select="xs:hexBinary(`ff`), ' +
    'xs:base64Binary(`/w==`)" group-by=".">1</xsl:for-each-group></r></xsl:template>', '<a/>'), 'binary values');
end;

procedure TestSortKeys;
const
  Unicode = 'http://www.w3.org/2005/xpath-functions/collation/unicode-case-insensitive';

  function Sorted(const Items, Sort: string): string;
  begin
    Result := Run40('<xsl:template match="/"><r><xsl:for-each select="' + Items + '"><xsl:sort ' + Sort +
      '/><xsl:value-of select="string-join(.?*, `,`)"/>;</xsl:for-each></r></xsl:template>', '<a/>');
  end;

begin
  CheckEqualsStr('<r>;1;1,2;1,2,3;1,2,4;2;</r>', Sorted('[2], [1, 2, 4], [1, 2], [], [1], [1, 2, 3]', 'select="?*"'),
    'item by item, the shorter one first');
  CheckEqualsStr('<r>2;1,2,4;1,2;1;;</r>', Sorted('[2], [1, 2, 4], [1, 2], [], [1]', 'select="?*" order="descending"'),
    'descending');
  CheckEqualsStr('<r>a,B;A,c;b;</r>', Sorted('[`b`], [`A`, `c`], [`a`, `B`]', 'select="?*" ' +
    'collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"'), 'with a collation');
  CheckEqualsStr('<r>a;B;c;</r>', Sorted('[`c`], [`B`], [`a`]', 'select="?*" collation="' + Unicode + '"'),
    'with the collation unicode-case-insensitive');
  CheckEqualsStr('<r>a;B;c;</r>', Sorted('[`c`], [`B`], [`a`]', 'select="?*" collation="{`' + Unicode + '`}"'),
    'with the computed collation unicode-case-insensitive');
  CheckEqualsStr('<r>2 1 true</r>', Run40('<xsl:key name="k" match="a" use="." collation="' + Unicode + '"/>' +
    '<xsl:template match="/" default-collation="' + Unicode + '"><r><xsl:for-each-group select="r/a" group-by=".">' +
    '<xsl:value-of select="count(current-group())"/><xsl:text> </xsl:text></xsl:for-each-group>' +
    '<xsl:value-of select="count(key(`k`, `&#xE4;`)) = 2"/></r></xsl:template>',
    '<r><a>&#xC4;</a><a>b</a><a>&#xE4;</a></r>'), 'keys, groups and the default collation');
  CheckEqualsStr('error XTDE1035', RunSheet('<xsl:template match="/"><xsl:for-each select="1, 2"><xsl:sort ' +
    'collation="' + Unicode + '"/></xsl:for-each></xsl:template>', '<a/>', '3.0', False), 'not in XSLT 3.0');
  CheckEqualsStr('<r>1,9;1,10;</r>', Sorted('[`1`, `10`], [`1`, `9`]', 'select="?*" data-type="number"'), 'as numbers');
  CheckEqualsStr('<r>P1D;P1M;P2M;</r>', Sorted('[xs:duration(`P2M`)], [xs:duration(`P1D`)], [xs:duration(`P1M`)]',
    'select="?*"'), 'xs:duration has an order');
  CheckEqualsStr('error XTDE1030', Sorted('[1, 2], [1, `a`]', 'select="?*"'), 'no order');
  CheckEqualsStr('<r>[1|2,3] 2;[2|] 1;[2|4] 1;</r>', Run40('<xsl:template match="/"><r><xsl:merge><xsl:merge-source ' +
    'select="[1, (2, 3)], [2, 4]"><xsl:merge-key select="?1"/><xsl:merge-key select="?2"/></xsl:merge-source>' +
    '<xsl:merge-source select="[1, (2, 3)], [2, ()]"><xsl:merge-key select="?1"/><xsl:merge-key select="?2"/>' +
    '</xsl:merge-source><xsl:merge-action>[<xsl:value-of select="string-join(for $i in 1 to array:size(' +
    'current-merge-key-array()) return string-join(current-merge-key-array()($i), `,`), `|`)"/>] <xsl:value-of ' +
    'select="count(current-merge-group())"/>;</xsl:merge-action></xsl:merge></r></xsl:template>', '<a/>'),
    'composite merge keys, current-merge-key-array()');
  CheckEqualsStr('error XTDE3510', Run40('<xsl:template match="/"><xsl:sequence select="current-merge-key-array()"/>' +
    '</xsl:template>', '<a/>'), 'no current merge key');
end;

procedure TestRegexGroups;

  function Match(const Attributes, Select: string): string;
  begin
    Result := Run40('<xsl:template match="/"><r><xsl:analyze-string select="`on 2026-12-30`" ' + Attributes +
      '><xsl:matching-substring><xsl:value-of select="' + Select + '"/></xsl:matching-substring>' +
      '</xsl:analyze-string></r></xsl:template>', '<a/>');
  end;

const
  Date = 'regex="(?&lt;y&gt;[0-9]+)-([0-9]+)(x)?"';
begin
  CheckEqualsStr('<r>2026 12 2026-12</r>', Match(Date, 'regex-group(`y`), regex-group(2), regex-group(0)'),
    'a name and a number');
  CheckEqualsStr('<r>||</r>', Match(Date, 'string-join((regex-group(1), regex-group(`z`), regex-group(3)), `|`)'),
    'a named group has no number');
  CheckEqualsStr('<r>0 y 2</r>', Match(Date, 'map:keys(regex-groups())'), 'the groups that took part');
  CheckEqualsStr('<r>12 9 2</r>', Match(Date, 'regex-groups()?2 ! (?value, ?position, ?nr)'), 'a record');
  CheckEqualsStr('<r>0</r>', Run40('<xsl:template match="/"><r><xsl:value-of select="map:size(regex-groups())"/></r>' +
    '</xsl:template>', '<a/>'), 'outside');
  CheckEqualsStr('<r>ON</r>', Match('compiled-regex="regex(`O(N)`, `i`)"', 'upper-case(.)'), 'compiled-regex');
  CheckEqualsStr('error XTSE1132', Match('compiled-regex="regex(`O(N)`)" flags="i"', '.'), 'with flags');
  CheckEqualsStr('error XTSE1132', Match('', '.'), 'no regex');
  CheckEqualsStr('error XPTY0004', Match('compiled-regex="`a`"', '.'), 'not a record');
end;

{ apply-templates(), map-for-key() and character-map() }
procedure TestNewFunctions;
const
  Rules = '<xsl:mode name="m"/><xsl:mode name="p" visibility="private"/>' +
    '<xsl:mode name="n" on-no-match="shallow-copy"/>' +
    '<xsl:template match="b"><xsl:param name="x" select="0"/><xsl:param name="t" select="0" tunnel="yes"/>' +
    '<xsl:sequence select="number(.) + $x + $t"/></xsl:template>' +
    '<xsl:template match="b" mode="m"><xsl:sequence select="-number(.)"/></xsl:template>';
  Source = '<a><b k="x">1</b><b k="y">2</b><b k="x">3</b></a>';

  function Value(const Expr: string): string;
  begin
    Result := Run40(Rules + '<xsl:key name="k" match="b" use="@k"/><xsl:key name="c" match="b" composite="yes" ' +
      'use="@k, 1"/><xsl:character-map name="e" use-character-maps="f">' +
      '<xsl:output-character character="b" string="2"/>' +
      '</xsl:character-map><xsl:character-map name="f"><xsl:output-character character="a" string="1"/>' +
      '</xsl:character-map><xsl:template match="/"><r><xsl:value-of select="' + Expr + '"/></r></xsl:template>', Source);
  end;

begin
  CheckEqualsStr('<r>1 2 3</r>', Value('apply-templates(//b)'), 'apply-templates()');
  CheckEqualsStr('<r>6</r>', Value('sum(apply-templates(//b) ! xs:integer(.))'), 'items, not text');
  CheckEqualsStr('<r>12</r>', Value('apply-templates(//b[2], { `params`: { #x: 10 } })'), 'params');
  CheckEqualsStr('<r>22</r>', Value('apply-templates(//b[2], { `tunnel-params`: { #t: 20 } })'), 'tunnel-params');
  CheckEqualsStr('<r>-2</r>', Value('apply-templates(//b[2], { `mode`: #m })'), 'mode');
  CheckEqualsStr('<r>2</r>', Value('apply-templates(//b[2], { `mode`: `#current` })'), '#current');
  CheckEqualsStr('error XTDE0565', Value('apply-templates(//b[2], { `mode`: #p })'), 'a private mode');
  CheckEqualsStr('error XTDE0565', Value('apply-templates(//b[2], { `mode`: #q })'), 'no such mode');
  CheckEqualsStr('<r>1 2 3 a</r>', Value('apply-templates(//b), current()/*/name()'), 'current() after the call');
  CheckEqualsStr('<r>1 2 3 3 2 1 -1 -2 -3</r>', Run40(Rules + '<xsl:template match="/"><r>' +
    '<xsl:apply-templates select="*" ' +
    'mode="m"/></r></xsl:template><xsl:template match="a" mode="m"><xsl:variable name="s" as="item()*">' +
    '<xsl:perform-sort select="b"><xsl:sort select="apply-templates(., { `mode`: `#current` })"/></xsl:perform-sort>' +
    '</xsl:variable><xsl:variable name="q" as="item()*"><xsl:perform-sort select="b"><xsl:sort>' +
    '<xsl:sequence select="apply-templates(., { `mode`: `#current` })"/></xsl:sort></xsl:perform-sort>' +
    '</xsl:variable><xsl:value-of select="$q, $s, apply-templates(b, { `mode`: `#current` })"/></xsl:template>', Source),
    '#current is the unnamed mode in the body of xsl:sort');
  CheckEqualsStr('error XTDE0565', RunText('<xsl:package xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'version="4.0" default-mode="s"><xsl:expose component="mode" names="s" visibility="private"/>' +
    '<xsl:mode name="s"/><xsl:template match="/"><xsl:sequence select="apply-templates(a, { `mode`: #s })"/>' +
    '</xsl:template></xsl:package>', Source, True), 'a mode xsl:expose makes private');
  CheckEqualsStr('error XTDE1480', Run40('<xsl:template match="/"><xsl:value-of select="apply-templates(a)"/>' +
    '</xsl:template><xsl:template match="a"><xsl:result-document href="x.xml"/></xsl:template>', Source),
    'not the final output');
  CheckEqualsStr('<r>true</r>', Value('apply-templates(//b[2], { `mode`: #n }) instance of element(b)'), 'a node');
  CheckEqualsStr('<r>x 4 y 2</r>', Value('map:for-each(map-for-key(`k`), fn($k, $v) { $k, sum($v) })'), 'map-for-key()');
  CheckEqualsStr('<r>1</r>', Value('map:size(map-for-key(#k, //b[2]))'), 'inside a node');
  CheckEqualsStr('error XTDE1262', Value('map-for-key(`c`)'), 'a composite key');
  CheckEqualsStr('error XTDE1260', Value('map-for-key(`z`)'), 'no such key');
  CheckEqualsStr('<r>1 2</r>', Value('character-map(#e) ! (?a, ?b)'), 'character-map()');
  CheckEqualsStr('<r>0</r>', Value('count(character-map(#z))'), 'no such character map');
  CheckEqualsStr('error XPST0017', RunText('<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'version="3.0"><xsl:template match="/"><xsl:value-of select="map-for-key(1)"/></xsl:template></xsl:stylesheet>',
    '<a/>', False), 'not in XSLT 3.0');
end;

{ apply-templates() with a mode accepted from a used package }
procedure TestAcceptedMode;

  function Run(const Visibility: string): string;
  const
    Head = '<xsl:package xmlns:xsl="http://www.w3.org/1999/XSL/Transform" version="4.0" package-version="1" name="';
  begin
    Result := RunPackages(Head + 'urn:used"><xsl:mode name="m" visibility="public"/><xsl:template match="/" mode="m">' +
      '<xsl:sequence select="count(//b)"/></xsl:template></xsl:package>', '', Head + 'urn:main">' + AsText +
      '<xsl:use-package name="urn:used"><xsl:accept component="mode" names="m" visibility="' + Visibility +
      '"/></xsl:use-package><xsl:mode/><xsl:template match="/"><xsl:value-of select="apply-templates(., ' +
      '{ `mode`: #m })"/></xsl:template></xsl:package>');
  end;

begin
  CheckEqualsStr('2', Run('public'), 'accepted as public');
  CheckEqualsStr('error XTDE0565', Run('private'), 'accepted as private');
end;

procedure TestModeTypes;

  function Mode(const Attributes, Rules, Source: string): string;
  begin
    Result := Run40('<xsl:mode name="m" ' + Attributes + '/>' + Rules + '<xsl:template match="/"><r><xsl:variable ' +
      'name="v" as="item()*"><xsl:apply-templates select="a/node()" mode="m"/></xsl:variable><xsl:value-of ' +
      'select="$v ! (if (. instance of xs:integer) then . + 1 else `node`)"/></r></xsl:template>', Source);
  end;

begin
  CheckEqualsStr('<r>8</r>', Mode('as="xs:integer"', '<xsl:template match="b" mode="m"><xsl:value-of select="."/>' +
    '</xsl:template>', '<a><b>7</b></a>'), 'a rule without a type has that of the mode');
  CheckEqualsStr('<r>8</r>', Mode('as="xs:integer"', '', '<a>7</a>'), 'the built-in rule too');
  CheckEqualsStr('error XTTE0505', Mode('as="xs:integer"', '', '<a>x</a>'), 'not castable');
  CheckEqualsStr('error XTTE0505', Mode('as="xs:integer"', '', '<a><!--x--><b/></a>'), 'not of the type');
  CheckEqualsStr('error XTSE4040', Mode('as="xs:integer"', '<xsl:template match="b" mode="m" as="item()">1' +
    '</xsl:template>', '<a/>'), 'the type of a rule is a subtype');
  CheckEqualsStr('error XTSE4040', Mode('as="xs:integer"', '<xsl:template match="b" mode="#all" as="xs:decimal">1' +
    '</xsl:template>', '<a/>'), 'mode="#all"');
  CheckEqualsStr('<r>4</r>', Mode('as="xs:decimal"', '<xsl:template match="b" mode="m" as="xs:integer">3' +
    '</xsl:template>', '<a><b/></a>'), 'xs:integer for xs:decimal');
  CheckEqualsStr('<r>8</r>', Mode('as="xs:integer"', '<xsl:template match="c" mode="m" as="xs:error">' +
    '<xsl:sequence select="error()"/></xsl:template>', '<a>7</a>'), 'xs:error is within every type');
  CheckEqualsStr('<r>8</r>', Mode('as="xs:integer"/><xsl:mode name="m" xmlns:s="http://www.w3.org/2001/XMLSchema" ' +
    'as="s:integer"', '', '<a>7</a>'), 'one type with two prefixes');
  CheckEqualsStr('error XTSE0545', Mode('as="xs:integer"/><xsl:mode name="m" as="xs:int"', '', '<a>7</a>'), 'two types');
  CheckEqualsStr('<p:a xmlns:p="p"><b/></p:a>', Run40('<xsl:mode on-no-match="shallow-copy" copy-namespaces="no"/>',
    '<p:a xmlns:p="p" xmlns:q="q"><b/></p:a>'), 'copy-namespaces="no", shallow-copy');
  CheckEqualsStr('<p:a xmlns:p="p"><b/></p:a>', Run40('<xsl:mode on-no-match="deep-copy" copy-namespaces="no"/>',
    '<p:a xmlns:p="p" xmlns:q="q"><b/></p:a>'), 'deep-copy');
  CheckEqualsStr('<a xmlns:q="q"/>', Run40('<xsl:mode on-no-match="deep-copy"/>', '<a xmlns:q="q"/>'), 'the default');
end;

procedure TestFixedNamespaces;

  function Fixed(const Value, Body: string): string;
  begin
    Result := RunText('<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:p="other" ' +
      'version="4.0" fixed-namespaces="' + Value + '" exclude-result-prefixes="p">' + Body + '</xsl:stylesheet>',
      '<a xmlns="urn:x"><b xmlns="other">1</b></a>', True);
  end;

  function Value(const Fixeds, Expr: string): string;
  begin
    Result := Fixed(Fixeds, '<xsl:template match="/"><r><xsl:value-of select="' + Expr + '"/></r></xsl:template>');
  end;

begin
  CheckEqualsStr('<r>3</r>', Value('xs math p=urn:x', 'count(p:a) + xs:integer(math:sqrt(4))'), 'named and reserved');
  CheckEqualsStr('error XPST0081', Value('xs', 'count(p:a)'), 'the declared prefixes do not count');
  CheckEqualsStr('<r>1</r>', Value('#standard', 'map:size({ 1: 2 })'), '#standard');
  CheckEqualsStr('<r>1</r>', Value('p=other p=urn:x', 'count(p:a)'), 'the last one wins');
  CheckEqualsStr('error XTSE0122', Value('nonsense', '1'), 'no reserved prefix');
  CheckEqualsStr('error XTSE0122', Value('xmlns=urn:x', '1'), 'xmlns');
end;

{ RunText for a stylesheet that may read the resources Names[I] (relative to
  urn:test:sheet or absolute) with the text Texts[I]; with xsl:evaluate }
function RunResources(const Text, Source: string; const Names, Texts: array of string): string;
var
  Sheet: TLandrixXmlXsltStylesheet;
  Transformer: TLandrixXmlXsltTransformer;
  Resolver: TLandrixXmlXsltResolver;
  Tree: TLandrixXmlXPathTree;
  I: Integer;
begin
  Resolver := TLandrixXmlXsltResolver.Create;
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Transformer := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    for I := 0 to Integer(High(Names)) do
      if I <= Integer(High(Texts)) then
        Resolver.AddUtf8(U('http://t.example/' + Names[I]), U(Texts[I]));
    try
      Tree.LoadFromUtf8(U(Source));
      Sheet.Xslt40 := True;
      Sheet.LoadFromUtf8(U(Text), U('http://t.example/sheet.xsl'), Resolver);
      Transformer := TLandrixXmlXsltTransformer.Create(Sheet);
      Transformer.Resolver := Resolver;
      Transformer.AllowEvaluate := True;
      Transformer.SetOutputProperty(U('omit-xml-declaration'), U('yes'));
      Result := LandrixXmlUtf8ToString(Transformer.TransformToUtf8(Tree));
    except
      on E: ELandrixXmlXsltError do
        Result := 'error ' + E.XPathCode;
    end;
  finally
    Transformer.Free;
    Sheet.Free;
    Tree.Free;
    Resolver.Free;
  end;
end;

const
  ResourceNames: array[0..4] of string = ('d.xml', 'x.xml', 't.csv', 's/d.xml', 'j.json');
  ResourceTexts: array[0..4] of string = ('<d> <e>1</e> </d>',
    '<d xmlns:xi="http://www.w3.org/2001/XInclude"><xi:include href="d.xml"/></d>', 'a,b'#10'c,d', '<s/>', '{"a":1}');

{ the value of the expression Expr of XPath in a stylesheet with those
  resources }
function ResourceValue(const Expr, Declarations: string): string;
begin
  Result := RunResources(Prolog + '4.0">' + AsText + Declarations + '<xsl:template match="/"><xsl:value-of select="' +
    Expr + '"/></xsl:template></xsl:stylesheet>', '<a/>', ResourceNames, ResourceTexts);
end;

{ 3.10.2: a module included twice in a stylesheet level counts once }
procedure TestIncludedTwice;
const
  Sheet = '<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" version="';
  Names: array[0..4] of string = ('a.xsl', 'b.xsl', 'c.xsl', 'i.xsl', 'sheet.xsl');
  Texts: array[0..4] of string = (
    Sheet + '4.0"><xsl:include href="c.xsl"/><xsl:variable name="a" select="$z + 1"/></xsl:stylesheet>',
    Sheet + '4.0"><xsl:include href="c.xsl"/><xsl:include href="a.xsl"/><xsl:variable name="b" select="$z + 2"/>' +
      '</xsl:stylesheet>',
    Sheet + '4.0"><xsl:include href="b.xsl"/><xsl:variable name="z" select="1"/><xsl:variable name="s" static="yes" ' +
      'select="5"/></xsl:stylesheet>',
    Sheet + '4.0"><xsl:include href="c.xsl"/><xsl:include href="sheet.xsl"/></xsl:stylesheet>', '<none/>');

  function Run(const Declarations, Version: string): string;
  begin
    Result := RunResources(Sheet + Version + '">' + AsText + Declarations +
      '<xsl:template match="/"><xsl:value-of select="$a, $b, $z"/></xsl:template></xsl:stylesheet>', '<a/>',
      Names, Texts);
  end;

begin
  CheckEqualsStr('2 3 1', Run('<xsl:include href="a.xsl"/><xsl:include href="b.xsl"/>', '4.0'), 'in one level');
  CheckEqualsStr('8 9 7', Run('<xsl:import href="a.xsl"/><xsl:import href="b.xsl"/><xsl:variable name="z" ' +
    'select="7"/>', '4.0'), 'in two levels');
  CheckEqualsStr('error XTSE0210', Run('<xsl:import href="i.xsl"/>', '4.0'), 'a cycle with an import');
end;

{ The functions of XPath 4.0 that read resources use the resolver, and
  doc(), doc-available() and document() take options (20.1) }
procedure TestResources;
const
  Strip = '<xsl:strip-space elements="*"/>';
  Nodes = 'count(%s(''d.xml'', { ''strip-space'': ''%s'' })//text())';
begin
  { the second argument of the text functions }
  CheckEqualsStr('97 44 98 10 99 44 100', ResourceValue('string-to-codepoints(unparsed-text(''t.csv'', ' +
    '{ ''encoding'': ''utf-8'', ''normalize-newlines'': true() }))', ''), 'unparsed-text, options');
  CheckEqualsStr('2 true a,b', ResourceValue('count(unparsed-text-lines(''t.csv'', { ''fallback'': true() })), ' +
    'unparsed-text-available(''t.csv'', {}), unparsed-text-lines(''t.csv'', ''utf-8'')[1]', ''), 'text functions');
  CheckEqualsStr('error XPTY0004', ResourceValue('unparsed-text(''t.csv'', 1)', ''), 'unparsed-text, a number');
  CheckEqualsStr('2', ResourceValue('count(csv-doc(''t.csv'')?rows)', ''), 'csv-doc');
  CheckEqualsStr('error FOUT1170', ResourceValue('csv-doc(''none.csv'')', ''), 'csv-doc, no resource');
  CheckEqualsStr('YSxiCmMsZA==', ResourceValue('unparsed-binary(''t.csv'')', ''), 'unparsed-binary');
  CheckEqualsStr('YSxiCmMsZA==', ResourceValue('unparsed-binary#1(''t.csv'')', ''), 'unparsed-binary#1');
  CheckEqualsStr('3 1 3', ResourceValue('(''none'', ''all'', ''conditional'') ! ' +
    'count(doc(''d.xml'', { ''strip-space'': . })//text())', ''), 'doc, strip-space');
  CheckEqualsStr('3', ResourceValue(Format(Nodes, ['doc', 'none']), Strip), 'doc, none against xsl:strip-space');
  CheckEqualsStr('1', ResourceValue(Format(Nodes, ['doc', 'conditional']), Strip), 'doc, conditional');
  CheckEqualsStr('3', ResourceValue(Format(Nodes, ['document', 'none']), Strip), 'document, none');
  CheckEqualsStr('1', ResourceValue(Format(Nodes, ['document', 'all']), ''), 'document, all');
  CheckEqualsStr('true true false', ResourceValue('doc(''d.xml'') is document(''d.xml'', {}), ' +
    'document(''d.xml'', { ''strip-space'': ''all'' }) is doc(''d.xml'', { ''strip-space'': ''all'' }), ' +
    'doc(''d.xml'') is doc(''d.xml'', { ''strip-space'': ''all'' })', ''), 'one tree for the same options');
  CheckEqualsStr('s s d', ResourceValue('name(document(''d.xml'', { ''base-uri'': ' +
    '''http://t.example/s/'' })/*), name(document(''d.xml'', doc(''s/d.xml''))/*), name(document(''d.xml'', ())/*)',
    ''), 'document, base-uri');
  CheckEqualsStr('true false false', ResourceValue('doc-available(''d.xml'', {}), doc-available(''no.xml'', {}), ' +
    'doc-available(''d.xml'', { ''dtd-validation'': true() })', ''), 'doc-available');
  CheckEqualsStr('error FODC0002', ResourceValue('doc(''no.xml'', {})', ''), 'doc, no document');
  CheckEqualsStr('error FODC0013', ResourceValue('document(''d.xml'', { ''dtd-validation'': true() })', ''),
    'document, dtd-validation');
  CheckEqualsStr('error FODC0013', ResourceValue('document(''x.xml'', { ''xinclude'': true() })', ''),
    'document, xinclude');
  CheckEqualsStr('d', ResourceValue('document(''d.xml'', { ''xinclude'': true() })/name(*)', ''),
    'document without xi:include');
  CheckEqualsStr('error XPTY0004', ResourceValue('document(''d.xml'', 1)', ''), 'document, no options');
  CheckEqualsStr('d s', ResourceValue('document(jtree([''d.xml'', ''s/d.xml'']), { ''base-uri'': ' +
    '''http://t.example/'' }) ! name(*)', ''), 'document, the URIs of a JNode');
  CheckEqualsStr('1', ResourceValue('json-doc(''j.json'', ())?a', ''), 'json-doc, no options');
end;

{ The attribute trusted of xsl:evaluate (10.5): without it the functions
  the target expression refers to reach no external resource }
procedure TestTrusted;

  function Evaluate(const XPath, Trusted: string): string;
  begin
    Result := RunResources(Prolog + '4.0">' + AsText +
      '<xsl:function name="f:own" visibility="public"><xsl:sequence select="name(doc(''d.xml'')/*)"/></xsl:function>' +
      '<xsl:template match="/"><xsl:variable name="v" as="item()*"><xsl:evaluate xpath="&quot;' + XPath +
      '&quot;"' + Trusted + '><xsl:with-param name="doc" select="doc#1"/></xsl:evaluate></xsl:variable>' +
      '<xsl:value-of select="if ($v instance of fn(*)) then name($v(''d.xml'')/*) else $v" ' +
      'xpath-default-namespace=""/></xsl:template></xsl:stylesheet>', '<a/>', ResourceNames, ResourceTexts);
  end;

const
  Yes = ' trusted="yes"';
  Available = 'doc-available(''d.xml''), doc-available(''d.xml'', {}), unparsed-text-available(''t.csv'')';
begin
  CheckEqualsStr('d', Evaluate('name(doc(''d.xml'')/*)', Yes), 'doc, trusted');
  CheckEqualsStr('d', Evaluate('name(doc(''d.xml'')/*)', ' trusted="{1 = 1}"'), 'doc, trusted, computed');
  CheckEqualsStr('error FODC0016', Evaluate('name(doc(''d.xml'')/*)', ''), 'doc');
  CheckEqualsStr('error FODC0016', Evaluate('name(doc(''d.xml'')/*)', ' trusted="{1 = 2}"'), 'doc, not trusted');
  CheckEqualsStr('error XTDE0030', Evaluate('1', ' trusted="{1}{2}"'), 'no boolean');
  CheckEqualsStr('error XTSE0020', Evaluate('1', ' trusted="maybe"'), 'no boolean, static');
  CheckEqualsStr('error FODC0016', Evaluate('name(doc(''d.xml'', {})/*)', ''), 'doc with options');
  CheckEqualsStr('error FOUT1170', Evaluate('unparsed-text(''t.csv'')', ''), 'unparsed-text');
  CheckEqualsStr('error FOUT1170', Evaluate('csv-doc(''t.csv'')', ''), 'csv-doc');
  CheckEqualsStr('error FOUT1170', Evaluate('unparsed-binary(''t.csv'')', ''), 'unparsed-binary');
  CheckEqualsStr('true true true', Evaluate(Available, Yes), 'available, trusted');
  CheckEqualsStr('false false false', Evaluate(Available, ''), 'available');
  CheckEqualsStr('error FODC0016', Evaluate('parse-xml(''&lt;a/>'', { ''trust-external'': true() })/name(*)', ''),
    'parse-xml, trust-external');
  { what counts is where the function is referred to }
  CheckEqualsStr('d', Evaluate('doc#1', Yes), 'doc#1, trusted');
  CheckEqualsStr('error FODC0016', Evaluate('doc#1', ''), 'doc#1');
  CheckEqualsStr('error FODC0016', Evaluate('doc(?, {})', ''), 'doc, partially applied');
  CheckEqualsStr('error FODC0016', Evaluate('function-lookup(#Q{http://www.w3.org/2005/xpath-functions}doc, 1)', ''),
    'function-lookup');
  CheckEqualsStr('error FODC0016', Evaluate('fn($h) { doc($h) }', ''), 'an inline function');
  CheckEqualsStr('d', Evaluate('name($doc(''d.xml'')/*)', ''), 'a function item of the stylesheet');
  CheckEqualsStr('d', Evaluate('Q{urn:f}own()', ''), 'a function of the stylesheet');
end;

{ $err:stack-trace and $err:map in xsl:catch (8.4) }
procedure TestCatchDetails;
const
  Sheet = AsText + '<xsl:template match="/"><xsl:try select="error(#err:X, ''m'', 1 to 3)"><xsl:catch select="%s"/>' +
    '</xsl:try></xsl:template>';
begin
  CheckEqualsStr('0', Run40(Format(Sheet, ['count($err:stack-trace)']), '<a/>'), 'err:stack-trace');
  CheckEqualsStr('X m 3 urn:test:sheet true true', Run40(Format(Sheet, ['local-name-from-QName($err:map?code), ' +
    '$err:map?description, count($err:map?value), $err:map?module, $err:map?line-number = $err:line-number, ' +
    '$err:map instance of Q{http://www.w3.org/2005/xpath-functions}error-details-record']), '<a/>'), 'err:map');
  CheckEqualsStr('error XPST0008', RunSheet(StringReplace(Format(Sheet, ['$err:map']),
    'error(#err:X, ''m'', 1 to 3)', '1 div 0', []), '<a/>', '3.0', False), 'not in XSLT 3.0');
end;

{ xsl:decimal-format with what the result has for a character of the
  picture (5.5) }
procedure TestDecimalFormat;

  function Number(const Attributes, Picture: string): string;
  begin
    Result := Run40(AsText + '<xsl:decimal-format ' + Attributes + '/><xsl:template match="/">' +
      '<xsl:value-of select="format-number(-1234.5, ''' + Picture + ''')"/></xsl:template>', '<a/>');
  end;

begin
  CheckEqualsStr('-1 234 POINT 50', Number('decimal-separator=".: POINT " grouping-separator=",: "', '#,##0.00'),
    'a rendition');
  CheckEqualsStr('minus 1234.5', Number('minus-sign="minus "', '0.0'), 'a minus sign of several characters');
  CheckEqualsStr('1633 1634', Run40(AsText + '<xsl:decimal-format zero-digit="&#x660;"/><xsl:template match="/">' +
    '<xsl:value-of select="string-to-codepoints(format-number(12, ''&#x660;''))"/></xsl:template>', '<a/>'),
    'another zero digit');
  CheckEqualsStr('1633 46 1637 1632 101 1633', Run40(AsText + '<xsl:decimal-format zero-digit="&#x660;"/>' +
    '<xsl:template match="/"><xsl:value-of select="string-to-codepoints(format-number(15, ' +
    '''&#x660;.&#x660;&#x660;e&#x660;''))"/></xsl:template>', '<a/>'), 'another zero digit, exponent');
  CheckEqualsStr('error XTSE1295', Number('zero-digit="1"', '0'), 'no zero digit');
  CheckEqualsStr('error XTSE0020', Number('digit="#:x"', '0'), 'no rendition for the digit sign');
  CheckEqualsStr('error XTSE0020', Number('decimal-separator="ab"', '0'), 'two characters');
  CheckEqualsStr('error XTSE1300', Number('decimal-separator=",:x"', '0'), 'not distinct');
end;

{ Simplified stylesheets (3.7): no version, text value templates, any
  instruction }
procedure TestSimplified;
const
  Xsl = ' xmlns:xsl="http://www.w3.org/1999/XSL/Transform"';
begin
  CheckEqualsStr('<out>2</out>', RunText('<out>{count(//*)}</out>', '<a><b/></a>', True), 'without a version');
  CheckEqualsStr('error XTSE0150', RunText('<out>{count(//*)}</out>', '<a/>', False), 'without a version in 3.0');
  CheckEqualsStr('<out>{1}</out>', RunText('<out xsl:version="3.0"' + Xsl + '>{1}</out>', '<a/>', True), 'version 3.0');
  CheckEqualsStr('<out>{1}</out>', RunText('<out xsl:expand-text="no"' + Xsl + '>{1}</out>', '<a/>', True),
    'expand-text="no"');
  CheckEqualsStr('{"n":2}', RunText('<xsl:result-document method="json"' + Xsl +
    '><xsl:map><xsl:map-entry key="''n''" select="count(//*)"/></xsl:map></xsl:result-document>', '<a><b/></a>',
    True), 'an instruction');
  CheckEqualsStr('error XTSE0150', RunText('<xsl:template match="."' + Xsl + '/>', '<a/>', True), 'a declaration');
end;

{ xsl:package-location (3.4.3) }
procedure TestPackageLocation;

  function Package(const Name, Version, Value: string): string;
  begin
    Result := '<xsl:package name="' + Name + '" package-version="' + Version + '" version="4.0" ' +
      'xmlns:xsl="http://www.w3.org/1999/XSL/Transform"><xsl:variable name="v" visibility="public" select="' + Value +
      '"/></xsl:package>';
  end;

  function Use(const Locations: string): string;
  begin
    Result := RunResources(Prolog + '4.0">' + AsText + '<xsl:use-package name="urn:p" package-version="1.*">' +
      Locations + '</xsl:use-package><xsl:template match="/"><xsl:value-of select="$v"/></xsl:template>' +
      '</xsl:stylesheet>', '<a/>', ['p1.xsl', 'p2.xsl', 'q.xsl', 'n.xsl'], [Package('urn:p', '1.1', '1'),
      Package('urn:p', '2.0', '2'), Package('urn:p', '1.0', '3'), '<a/>']);
  end;

const
  L = '<xsl:package-location href="';
begin
  CheckEqualsStr('1', Use(L + 'p1.xsl"/>'), 'one');
  { a function item of doc() keeps the white space rules of its package }
  CheckEqualsStr('1 1 3', RunResources(Prolog + '4.0">' + AsText + '<xsl:use-package name="urn:p">' + L + 'p.xsl"/>' +
    '</xsl:use-package><xsl:template match="/"><xsl:value-of select="$v, string-length(doc(''d.xml''))"/>' +
    '</xsl:template></xsl:stylesheet>', '<a/>', ['p.xsl', 'd.xml'],
    [StringReplace(Package('urn:p', '1.0', '(doc(''d.xml'', {}), doc#2(''d.xml'', {})) ! string-length()'),
    '<xsl:variable', '<xsl:strip-space elements="*"/><xsl:variable', []), '<d> <e>1</e> </d>']), 'doc#2');
  CheckEqualsStr('3', Use(L + 'none.xsl"/>' + L + 'q.xsl" format="xslt"/>' + L + 'p1.xsl"/>'), 'the first there is');
  CheckEqualsStr('3', Use(L + 'p1.xsl" is-priority="no"/>' + L + 'q.xsl"/>'), 'is-priority="no" last');
  CheckEqualsStr('1', Use(L + 'p.zip" path-in-archive="p1.xsl" archive-type="zip"/>' + L + 'p1.xsl"/>'), 'an archive');
  CheckEqualsStr('1', Use(L + 'p2.xsl" use-when="false()"/>' + L + 'p1.xsl"/>'), 'use-when');
  CheckEqualsStr('error XTSE3000', Use(L + 'none.xsl"/>'), 'none');
  CheckEqualsStr('error XTSE3002', Use(L + 'n.xsl"/>'), 'no package');
  CheckEqualsStr('error XTSE3002', Use(L + 'p1.xsl" format="sef"/>'), 'another format');
  CheckEqualsStr('error XTSE3003', Use(L + 'p2.xsl"/>'), 'another version');
  CheckEqualsStr('error XTSE3004', Use(L + 'p1.xsl" archive-type="zip"/>'), 'archive-type alone');
end;

{ A name with a namespace URI and a prefix (5.1.1) }
procedure TestPrefixedNames;
begin
  CheckEqualsStr('1 2', Run40(AsText + '<xsl:variable name="Q{urn:f}p:v" select="1"/><xsl:function name="Q{urn:f}p:g">' +
    '<xsl:sequence select="2"/></xsl:function><xsl:template match="/"><xsl:value-of select="$f:v, f:g()"/>' +
    '</xsl:template>', '<a/>'), 'a prefix');
  CheckEqualsStr('3', Run40(AsText + '<xsl:mode name="Q{urn:f}p:m"/><xsl:mode use-accumulators="Q{urn:f}p:c"/>' +
    '<xsl:accumulator name="Q{urn:f}p:c" initial-value="2">' +
    '<xsl:accumulator-rule match="a" select="3"/></xsl:accumulator>' +
    '<xsl:template match="/"><xsl:apply-templates select="a" mode="f:m"/></xsl:template>' +
    '<xsl:template match="a" mode="Q{urn:f}q:m"><xsl:value-of select="accumulator-before(''Q{urn:f}r:c'')"/>' +
    '</xsl:template>',
    '<a/>'), 'a mode, an accumulator');
  CheckEqualsStr('1', Run40('<xsl:output name="Q{urn:f}p:o" method="text"/><xsl:template match="/">' +
    '<xsl:result-document format="Q{{urn:f}}q:o"><b>1</b></xsl:result-document></xsl:template>', '<a/>'), 'an output');
  CheckEqualsStr('<a><![CDATA[1]]></a>', Run40('<xsl:output cdata-section-elements="Q{urn:x}p:a a"/>' +
    '<xsl:strip-space elements="Q{urn:x}p:b"/><xsl:mode on-no-match="shallow-copy"/>', '<a>1</a>'), 'lists of names');
  CheckEqualsStr('caught', Run40(AsText + '<xsl:template match="/"><xsl:try><xsl:message terminate="yes" ' +
    'error-code="Q{{urn:f}}p:bad"/><xsl:catch errors="f:bad">caught</xsl:catch></xsl:try></xsl:template>', '<a/>'),
    'an error code');
  CheckEqualsStr('error XTSE0020', Run40('<xsl:variable name="Q{}p:v" select="1"/>', '<a/>'), 'without a URI');
end;

{ The value of Expr in a stylesheet with Declarations, or 'error CODE' }
function TypeValue(const Declarations, Expr: string): string;
begin
  Result := Run40(AsText + Declarations + '<xsl:template match="/"><xsl:value-of select="' + Expr +
    '"/></xsl:template>', '<a/>');
end;

{ xsl:item-type (5.4.1) }
procedure TestItemTypes;
const
  Color = '<xsl:item-type name="f:color" as="enum(''red'', ''green'')"/>';
begin
  CheckEqualsStr('true false true', TypeValue(Color, '`red` castable as f:color, `blue` castable as f:color, ' +
    '(`red` cast as f:color) instance of f:color'), 'castable, cast, instance of');
  CheckEqualsStr('error XTTE0570', TypeValue(Color + '<xsl:variable name="v" as="f:color" select="`blue`"/>', '$v'),
    'as of a variable');
  CheckEqualsStr('3 true', TypeValue('<xsl:item-type name="f:pair" as="record(a as f:num, b as f:num?)"/>' +
    '<xsl:item-type name="f:num" as="xs:integer"/><xsl:function name="f:sum" as="f:num"><xsl:param name="p" ' +
    'as="f:pair"/><xsl:sequence select="$p?a + $p?b"/></xsl:function>', 'f:sum({ `a`: 1, `b`: 2 }), ' +
    '{ `a`: 1, `b`: () } instance of f:pair'), 'one that refers to a later one');
  CheckEqualsStr('true', TypeValue('<xsl:item-type name="n" as="xs:integer"/>', '3 instance of n'), 'no namespace');
  CheckEqualsStr('true', TypeValue('<xsl:item-type name="n" as="xs:integer" xpath-default-namespace="urn:f"/>',
    '3 instance of f:n'), 'the default namespace for types');
  CheckEqualsStr('1', RunResources(Prolog + '4.0"><xsl:import href="i.xsl"/><xsl:item-type name="f:t" ' +
    'as="xs:integer"/>' + AsText + '<xsl:template match="/"><xsl:value-of select="$f:v[. instance of f:t]"/>' +
    '</xsl:template></xsl:stylesheet>', '<a/>', ['i.xsl'], [Prolog + '4.0"><xsl:item-type name="f:t" ' +
    'as="xs:string"/><xsl:variable name="f:v" as="f:t" select="1"/></xsl:stylesheet>']), 'import precedence');
  CheckEqualsStr('error XTSE4030', TypeValue(Color + Color, '1'), 'two of one name');
  CheckEqualsStr('error XTSE4030', TypeValue(Color + '<xsl:record-type name="f:color"/>', '1'), 'with a record type');
  CheckEqualsStr('error XTSE4035', TypeValue('<xsl:item-type name="f:a" as="map(xs:string, f:b)"/>' +
    '<xsl:item-type name="f:b" as="array(f:a)"/>', '1'), 'a cycle');
  CheckEqualsStr('error XPST0051', TypeValue(Color, '1 instance of f:colour'), 'an unknown name');
  CheckEqualsStr('error XPST0051', TypeValue(Color + '<xsl:variable name="v" static="yes" ' +
    'select="1 instance of f:color"/>', '$v'), 'not in a static expression');
  CheckEqualsStr('error XTSE0010', RunSheet('<xsl:item-type name="f:t" as="item()"/>', '<a/>', '3.0', False),
    'not in XSLT 3.0');
  CheckEqualsStr('(Q{urn:f}a|Q{urn:f}A)+', TypeValue('<xsl:record-type name="f:a"><xsl:field name="x"/>' +
    '</xsl:record-type><xsl:record-type name="f:A"><xsl:field name="x"/></xsl:record-type>',
    'type-of((f:a(1), f:A(1), f:a(2)))'), 'names that differ in case');
end;

const
  Point = '<xsl:record-type name="f:p" where="?x lt 100"><xsl:field name="x" as="xs:double"/><xsl:field name="y" ' +
    'as="xs:double" select="7"/><xsl:field name="sum" as="fn(f:p) as xs:double" fixed="yes" ' +
    'select="fn($r) { $r?x + $r?y }"/></xsl:record-type>';
  Named = Point + '<xsl:record-type name="f:q" extends="f:p" where="?z ne ''bad''"><xsl:field name="z" ' +
    'as="xs:string">none</xsl:field><xsl:field name="sum" fixed="yes" select="fn($r) { -1 }"/></xsl:record-type>';

{ The fields of the parameter $p, a record type, with the value Value
  (XPath) supplied for the run }
function SuppliedRecord(const Value: string): string;
var
  Sheet: TLandrixXmlXsltStylesheet;
  Transformer: TLandrixXmlXsltTransformer;
  Tree: TLandrixXmlXPathTree;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Transformer := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    try
      Tree.LoadFromUtf8(U('<a/>'));
      Sheet.Xslt40 := True;
      Sheet.LoadFromUtf8(U(Prolog + '4.0">' + AsText + '<xsl:param name="p" as="f:r"/><xsl:record-type name="f:r" ' +
        'where="?x lt $g"><xsl:field name="x"/><xsl:field name="y" select="$g"/></xsl:record-type>' +
        '<xsl:param name="g" as="xs:integer"/><xsl:template match="/"><xsl:value-of select="$p?y, $p?x"/>' +
        '</xsl:template></xsl:stylesheet>'), U('urn:test:sheet'));
      Transformer := TLandrixXmlXsltTransformer.Create(Sheet);
      Transformer.SetParameterXPath(U('p'), U(Value));
      Transformer.SetParameter(U('g'), U('5'));
      Result := LandrixXmlUtf8ToString(Transformer.TransformToUtf8(Tree));
    except
      on E: ELandrixXmlXsltError do
        Result := 'error ' + E.XPathCode;
    end;
  finally
    Transformer.Free;
    Sheet.Free;
    Tree.Free;
  end;
end;

{ xsl:record-type: constructor, coercion, casts, subtypes, methods (5.4.2) }
procedure TestRecordTypes;
begin
  CheckEqualsStr('7 3 5', TypeValue(Point, 'f:p(1)?y, f:p(y := 3, x := 2)?y, f:p(2, 3) =?> sum()'), 'constructor');
  CheckEqualsStr('x y sum 8', TypeValue(Point + '<xsl:variable name="v" as="f:p" select="{ `x`: 1 }"/>',
    'map:keys($v), $v =?> sum()'), 'coercion');
  CheckEqualsStr('x y sum z none', TypeValue(Named, 'map:keys(f:q(1)), f:q(1)?z'), 'fields of a subtype');
  CheckEqualsStr('true false -1', TypeValue(Named, 'f:q(1) instance of f:p, f:p(1) instance of f:q, f:q(1) =?> sum()'),
    'a subtype');
  CheckEqualsStr('false 3', TypeValue(Named, 'let $p := f:q(1, 2) cast as f:p return ($p instance of f:q, ' +
    '$p =?> sum())'), 'cast to the base type');
  CheckEqualsStr('5 true', TypeValue(Named, 'let $p := f:q(1, 2) but with { `x`: 5 } return ($p?x, ' +
    '$p instance of f:q)'), 'but with');
  CheckEqualsStr('2', TypeValue('<xsl:record-type name="f:list"><xsl:field name="v"/><xsl:field name="next" ' +
    'as="f:list?"/></xsl:record-type>', 'f:list(1, f:list(2, ()))?next?v'), 'a recursive type');
  CheckEqualsStr('4', TypeValue('<xsl:record-type name="f:c" constructor="no"><xsl:field name="v" ' +
    'as="xs:integer"/></xsl:record-type><xsl:function name="f:c" as="f:c"><xsl:sequence select="{ `v`: 4 }"/>' +
    '</xsl:function>', 'f:c()?v'), 'constructor="no"');
  CheckEqualsStr('0 true', TypeValue('<xsl:record-type name="f:e"/>', 'map:size(f:e()), f:e() instance of f:e'),
    'no fields');
  { the initial values see the global variables, not the focus }
  CheckEqualsStr('5', TypeValue('<xsl:variable name="g" select="5"/><xsl:record-type name="f:g"><xsl:field name="v" ' +
    'select="$g"/></xsl:record-type>', 'f:g()?v'), 'a global variable');
  CheckEqualsStr('error XPDY0002', TypeValue('<xsl:record-type name="f:g"><xsl:field name="v" select="."/>' +
    '</xsl:record-type>', 'f:g()?v'), 'no focus');
  { the integrity constraint }
  CheckEqualsStr('error XPDY0157', TypeValue(Point, 'f:p(100)?x'), 'where, constructor');
  CheckEqualsStr('error XPDY0157', TypeValue(Point + '<xsl:variable name="v" as="f:p" select="{ `x`: 100 }"/>',
    '$v?x'), 'where, a variable');
  CheckEqualsStr('error XPDY0157', TypeValue(Point, '(f:p(1) but with { `x`: 100 })?x'), 'where, but with');
  CheckEqualsStr('error XPDY0157', TypeValue(Named, 'f:q(100)?x'), 'where of the base type');
  CheckEqualsStr('error XPDY0157', TypeValue(Named, 'f:q(1, 2, `bad`)?x'), 'where of the subtype');
  CheckEqualsStr('error FORG0006', TypeValue('<xsl:record-type name="f:w" where="?v"><xsl:field name="v"/>' +
    '</xsl:record-type>', 'f:w((1, 2))?v'), 'an error of where');
  CheckEqualsStr('error Q{urn:f}bad', TypeValue('<xsl:record-type name="f:w" where="error(#f:bad)"/>',
    'map:size(f:w())'), 'fn:error() in where');
  CheckEqualsStr('error FOAR0001', TypeValue('<xsl:record-type name="f:w"><xsl:field name="v" select="1 idiv 0"/>' +
    '</xsl:record-type><xsl:variable name="v" as="f:w" select="{}"/>', '$v?v'), 'an error of an initial value');
  CheckEqualsStr('error XPDY0157', TypeValue(Point + '<xsl:variable name="v" as="(f:p | xs:date)" ' +
    'select="{ `x`: 100 }"/>', '$v?x'), 'where, one of two types');
  CheckEqualsStr('b', TypeValue('<xsl:record-type name="f:a" where="?k = `a` or error((), `no a`)">' +
    '<xsl:field name="k"/></xsl:record-type><xsl:record-type name="f:b"><xsl:field name="k"/></xsl:record-type>' +
    '<xsl:variable name="v" as="(f:a | f:b)" select="{ `k`: `b` }"/>', '$v[. instance of f:b]?k'),
    'fn:error() in where, the next type');
  CheckEqualsStr('0 0', TypeValue('<xsl:record-type name="f:m"><xsl:field name="v"/></xsl:record-type>',
    'count(({} coerce as f:m)?v), count(({ `v`: () } cast as f:m)?v)'), 'a field without a type');
  CheckEqualsStr('false false Q{http://www.w3.org/2005/xpath-functions}dateTime-record', TypeValue(
    '<xsl:record-type name="f:d" extends="Q{http://www.w3.org/2005/xpath-functions}dateTime-record">' +
    '<xsl:field name="v"/></xsl:record-type>', 'let $d := parts-of-dateTime(xs:date(`2026-01-02`)), $e := ' +
    'map:put($d, `v`, 1) coerce as f:d, $c := $e cast as Q{http://www.w3.org/2005/xpath-functions}dateTime-record ' +
    'return (map:contains($c, `v`), $c instance of f:d, type-of($c))'), 'cast to a base type of the library');
  CheckEqualsStr('Q{}r Q{urn:f}p', TypeValue(Point + '<xsl:record-type name="r"/>', 'type-of(r()), type-of(f:p(1))'),
    'type-of');
  { a cast between two types with a common base }
  CheckEqualsStr('1 2', TypeValue(Point + '<xsl:record-type name="f:a" extends="f:p"><xsl:field name="sum" ' +
    'fixed="yes" select="fn($r) { 1 }"/></xsl:record-type><xsl:record-type name="f:b" extends="f:p">' +
    '<xsl:field name="sum" fixed="yes" select="fn($r) { 2 }"/></xsl:record-type>', 'f:a(1) =?> sum(), ' +
    '(f:a(1) cast as f:b) =?> sum()'), 'cast to a sibling');
  { a parameter supplied for the run: the initial value reads a later one }
  CheckEqualsStr('5 1', SuppliedRecord('map { "x": 1 }'), 'a supplied parameter');
  CheckEqualsStr('error XPDY0157', SuppliedRecord('map { "x": 9 }'), 'where, a supplied parameter');
  { what does not fit }
  CheckEqualsStr('error XTTE0570', TypeValue(Point + '<xsl:variable name="v" as="f:p" select="{ `y`: 1 }"/>',
    '$v?x'), 'a missing field');
  CheckEqualsStr('error XTTE0570', TypeValue(Point + '<xsl:variable name="v" as="f:p" select="{ `x`: 1, `k`: 1 }"/>',
    '$v?x'), 'another key');
  CheckEqualsStr('error XPTY0004', TypeValue(Point, 'f:p(1)?k'), 'lookup of another key');
  CheckEqualsStr('error XPTY0004', TypeValue(Point, '(f:p(1) but with { `sum`: 1 })?x'), 'a fixed field');
  CheckEqualsStr('1.5', RunResources(Prolog + '4.0">' + AsText + '<xsl:template match="/"><xsl:evaluate ' +
    'xpath="&quot;({ ''x'': 1.5 } coerce as f:p)?x&quot;"/></xsl:template>' + Point + '</xsl:stylesheet>', '<a/>',
    [''], ['']), 'xsl:evaluate');
end;

{ The rules of the declaration }
procedure TestRecordTypeRules;

  function Rec(const Attributes, Fields: string): string;
  begin
    Result := TypeValue(Point + '<xsl:record-type name="f:r"' + Attributes + '>' + Fields + '</xsl:record-type>', '1');
  end;

begin
  CheckEqualsStr('1', Rec('', '<xsl:field name="a"/>'), 'right');
  CheckEqualsStr('error XTSE4050', Rec('', '<xsl:field name="a"/><xsl:field name="a"/>'), 'a field twice');
  CheckEqualsStr('error XTSE4050', Rec(' extends="f:p"', '<xsl:field name="x"/>'), 'a field of the base type');
  CheckEqualsStr('error XTSE4055', Rec(' extends="f:none"', ''), 'no such base type');
  CheckEqualsStr('error XTSE4055', Rec(' extends="f:r"', ''), 'itself');
  CheckEqualsStr('error XTSE4055', TypeValue('<xsl:item-type name="f:i" as="record(a)"/><xsl:record-type name="f:r" ' +
    'extends="f:i"/>', '1'), 'an item type');
  CheckEqualsStr('error XTSE4055', Rec(' extends="f:p"', '<xsl:field name="sum" as="xs:integer" fixed="yes" ' +
    'select="1"/>'), 'no subtype');
  CheckEqualsStr('error XTSE0010', Rec('', '<xsl:field name="a" fixed="yes"/>'), 'fixed without a value');
  CheckEqualsStr('error XTSE0020', Rec('', '<xsl:field name="f:a"/>'), 'no NCName');
  CheckEqualsStr('error XTSE0620', Rec('', '<xsl:field name="a" select="1">2</xsl:field>'), 'select and content');
  CheckEqualsStr('error XTSE0010', Rec('', '<xsl:sequence select="1"/>'), 'another child');
  CheckEqualsStr('error XTSE0770', Rec('', '</xsl:record-type><xsl:function name="f:r"/><xsl:record-type name="f:s">'),
    'a function of the name');
  CheckEqualsStr('error XTDE0640', TypeValue('<xsl:record-type name="f:r"><xsl:field name="a" select="f:r()"/>' +
    '</xsl:record-type>', 'f:r()?a'), 'a circular initial value');
end;

{ Named types across packages (3.4.7) }
procedure TestPackageTypes;
const
  Head = '<xsl:package xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema" version="4.0" package-version="1" name="';

  function Run(const Declarations, Accept, Own, Expr: string): string;
  begin
    Result := RunPackages(Head + 'urn:used">' + Declarations + '</xsl:package>', '', Head + 'urn:main">' + AsText +
      '<xsl:use-package name="urn:used">' + Accept + '</xsl:use-package>' + Own +
      '<xsl:mode/><xsl:template match="/"><xsl:value-of select="' + Expr + '"/></xsl:template></xsl:package>');
  end;

const
  Pub = ' visibility="public"';
  Rec = '<xsl:record-type name="f:r"%s><xsl:field name="a" as="xs:integer"/><xsl:field name="b" select="$f:g"/>' +
    '</xsl:record-type><xsl:variable name="f:g" select="8"/>';
  Num = '<xsl:item-type name="f:n" as="xs:integer"%s/>';
  Make = '<xsl:function name="f:make" as="f:r" visibility="public"><xsl:sequence select="f:r(3)"/></xsl:function>';
  Hide = '<xsl:accept component="%s" names="%s" visibility="hidden"/>';
begin
  CheckEqualsStr('true', Run(Format(Num, [Pub]), '', '', '1 instance of f:n'), 'a public item type');
  CheckEqualsStr('error XPST0051', Run(Format(Num, ['']), '', '', '1 instance of f:n'), 'a private one');
  CheckEqualsStr('8 true', Run(Format(Rec, [Pub]), '', '', 'f:r(1)?b, f:r(1) instance of f:r'), 'a public record type');
  CheckEqualsStr('error XPST0017', Run(Format(Rec, ['']), '', '', 'f:r(1)?b'), 'a private one');
  CheckEqualsStr('3', Run(Format(Rec, ['']) + Make, '', '', 'f:make()?a'), 'a public function of a private type');
  CheckEqualsStr('false', Run(Format(Rec, ['']) + Make, '', '<xsl:record-type name="f:r"><xsl:field name="a"/>' +
    '</xsl:record-type>', 'f:make() instance of f:r'), 'two types of one name');
  { xsl:expose }
  CheckEqualsStr('true 8', Run(Format(Num, ['']) + Format(Rec, ['']) + '<xsl:expose component="item-type" names="*" ' +
    'visibility="public"/><xsl:expose component="record-type" names="f:r" visibility="public"/>', '', '',
    '1 instance of f:n, f:r(1)?b'), 'xsl:expose');
  CheckEqualsStr('error XTSE3020', Run(Format(Num, ['']) + '<xsl:expose component="item-type" names="f:m" ' +
    'visibility="public"/>', '', '', '1'), 'xsl:expose without a type');
  CheckEqualsStr('true', Run(Format(Num, ['']) + '<xsl:expose component="item-type" names="*" visibility="final"/>',
    '<xsl:accept component="item-type" names="f:n" visibility="public"/>', '', '1 instance of f:n'),
    'final is public');
  { xsl:accept }
  CheckEqualsStr('error XTSE3050', Run(Format(Num, [Pub]), '', Format(Num, ['']), '1'), 'a clash');
  CheckEqualsStr('error XTSE3050', Run(Format(Rec, [Pub]), '', '<xsl:function name="f:r"><xsl:param name="x"/>' +
    '</xsl:function>', '1'), 'a clash with the constructor');
  CheckEqualsStr('true', Run(Format(Num, [Pub]), Format(Hide, ['item-type', 'f:n']), Format(Num, ['']),
    '1 instance of f:n'), 'hidden');
  CheckEqualsStr('error XPST0017', Run(Format(Rec, [Pub]), Format(Hide, ['record-type', 'f:r']), '', 'f:r(1)?b'),
    'hidden with its constructor');
  CheckEqualsStr('error XTSE3030', Run(Format(Num, [Pub]), Format(Hide, ['item-type', 'f:m']), '', '1'),
    'xsl:accept without a type');
  { a type of a used package as the base type; an override of a constructor }
  CheckEqualsStr('8 true 5', Run(Format(Rec, [Pub]), '', '<xsl:record-type name="f:s" extends="f:r">' +
    '<xsl:field name="c" select="5"/></xsl:record-type>', 'f:s(1)?b, f:s(1) instance of f:r, f:s(1)?c'), 'extends');
  CheckEqualsStr('1 0', Run(Format(Rec, [Pub]), '<xsl:override><xsl:function name="f:r" as="f:r" ' +
    'visibility="public"><xsl:param name="a" as="xs:integer"/><xsl:param name="b" required="no" select="0"/>' +
    '<xsl:sequence select="{ ''a'': $a, ''b'': $b }"/></xsl:function></xsl:override>', '', 'f:r(1)?a, f:r(1)?b'),
    'xsl:override of a constructor');
end;

{ xsl:map and xsl:map-entry (21.1), xsl:record (21.3), xsl:array and
  xsl:array-member (22.1) }
procedure TestMapsAndArrays;

  { the value of Expr for the variable $v with the content Content }
  function Value(const Content, Expr: string): string;
  begin
    Result := TypeValue(Point + '<xsl:variable name="v">' + Content + '</xsl:variable>', Expr);
  end;

  { the same with as="item()" }
  function ItemValue(const Content, Expr: string): string;
  begin
    Result := TypeValue(Point + '<xsl:variable name="v" as="item()">' + Content + '</xsl:variable>', Expr);
  end;

  function Merged(const Duplicates: string): string;
  begin
    Result := Value('<xsl:map ' + Duplicates + '><xsl:map-entry key="`a`" select="1"/><xsl:map-entry key="`b`" ' +
      'select="2"/><xsl:map-entry key="`a`" select="3"/></xsl:map>', '$v?a, map:keys($v)');
  end;

begin
  CheckEqualsStr('error XTDE3365', Merged(''), 'no duplicates');
  CheckEqualsStr('1 a b', Merged('duplicates="`use-first`"'), 'use-first');
  CheckEqualsStr('3 a b', Merged('duplicates="`use-last`"'), 'use-last');
  CheckEqualsStr('1 3 a b', Merged('duplicates="`combine`"'), 'combine');
  CheckEqualsStr('4 a b', Merged('duplicates="op(''+'')"'), 'a function');
  CheckEqualsStr('error FOJS0003', Merged('duplicates="`reject`"'), 'reject');
  CheckEqualsStr('error FOJS0005', Merged('duplicates="`other`"'), 'another value');
  CheckEqualsStr('error Q{urn:f}bad', Merged('duplicates="error(#f:bad)"'), 'an error');
  CheckEqualsStr('error XPTY0004', Merged('duplicates="()"'), 'nothing');
  CheckEqualsStr('error XPTY0004', Merged('duplicates="sum#1"'), 'a function of one parameter');
  CheckEqualsStr('5', Value('<xsl:map><xsl:map-entry key="xs:hexBinary(`61`)" select="5"/></xsl:map>',
    '$v(xs:base64Binary(`YQ==`))'), 'equal keys of two types');
  CheckEqualsStr('1 2', Value('<xsl:map select="{ `a`: 1 }, { `b`: 2 }"><xsl:fallback/></xsl:map>', '$v?a, $v?b'),
    'select');
  CheckEqualsStr('error XTSE3185', Value('<xsl:map select="{}"><xsl:map-entry key="1"/></xsl:map>', '1'),
    'select and content');
  CheckEqualsStr('error XTSE3185', Value('<xsl:map-entry key="1" select="1">2</xsl:map-entry>', '1'), 'an entry');
  CheckEqualsStr('error XTTE3375', Value('<xsl:map select="1"/>', 'map:size($v)'), 'no map');
  CheckEqualsStr('false', Value('<xsl:map select="f:p(1)"/>', '$v instance of f:p'), 'a record');
  CheckEqualsStr('true', TypeValue('<xsl:variable name="d"><a k="1"/></xsl:variable><xsl:variable name="v">' +
    '<xsl:map-entry key="$d/a/@k" select="1"/></xsl:variable>', 'map:keys($v) instance of xs:string'),
    'an untyped key');
  CheckEqualsStr('error XTSE0090', RunSheet('<xsl:template match="/"><xsl:map select="map{}"/></xsl:template>', '<a/>',
    '3.0', False), 'not in XSLT 3.0');
  { xsl:record }
  CheckEqualsStr('true 1 7', ItemValue('<xsl:record name="f:p" select="{ `x`: 1 }"/>',
    '$v instance of f:p, $v?x, $v?y'), 'xsl:record');
  CheckEqualsStr('true 2 5', ItemValue('<xsl:record name="f:p" duplicates="`use-last`"><xsl:map-entry key="`x`" ' +
    'select="1"/><xsl:map-entry key="`x`" select="2"/><xsl:map-entry key="`y`" select="3"/><xsl:map-entry key="`y`" ' +
    'select="5"/></xsl:record>', '$v instance of f:p, $v?x, $v?y'), 'xsl:record, entries');
  CheckEqualsStr('error XPDY0157', ItemValue('<xsl:record name="f:p" select="{ `x`: 100 }"/>', '$v?x'),
    'xsl:record, where');
  CheckEqualsStr('error FOJS0003', TypeValue('<xsl:record-type name="f:j" where="exists(parse-json(?v, ' +
    '{ `duplicates`: `reject` }))"><xsl:field name="v"/></xsl:record-type><xsl:variable name="v" as="item()">' +
    '<xsl:record name="f:j"><xsl:map-entry key="`v`">{"a": 1, "a": 2}</xsl:map-entry></xsl:record></xsl:variable>',
    '$v?v'), 'xsl:record, an error of where');
  CheckEqualsStr('error XPTY0004', ItemValue('<xsl:record name="f:p" select="{ `x`: 1, `sum`: 1 }"/>', '$v?x'),
    'xsl:record, a fixed field');
  CheckEqualsStr('error XPST0051', Value('<xsl:record name="f:none"/>', '1'), 'xsl:record, an unknown type');
  CheckEqualsStr('error XTSE0020', TypeValue('<xsl:item-type name="f:i" as="map(*)"/><xsl:variable name="v">' +
    '<xsl:record name="f:i"/></xsl:variable>', '1'), 'xsl:record, an item type');
  { xsl:array }
  CheckEqualsStr('3 2', Value('<xsl:array select="1 to 3"/>', 'array:size($v), $v?2'), 'xsl:array, select');
  CheckEqualsStr('3 2 0 1', Value('<xsl:array><xsl:array-member select="1, 2"/><xsl:array-member/>' +
    '<xsl:sequence select="5"/></xsl:array>', 'array:size($v), (1 to 3) ! count($v(.))'), 'xsl:array-member');
  CheckEqualsStr('2 1 1/2 2 2/2', Value('<xsl:array for-each="`a`, `b`" select="position(), ' +
    'position() || `/` || last()"/>', 'array:size($v), $v?*'), 'for-each');
  CheckEqualsStr('a1 b 2', Value('<xsl:array for-each="1, 2"><xsl:variable name="t"><a>a<xsl:value-of ' +
    'select="."/></a><b>b</b></xsl:variable><xsl:sequence select="if (. = 1) then string($t/a) else ($t/b, .)"/>' +
    '</xsl:array>', '$v?*'), 'for-each with temporary trees');
  CheckEqualsStr('2 2', Value('<xsl:array for-each="1, 2"><xsl:array-member select="., -."/></xsl:array>',
    'array:size($v), count($v(2))'), 'for-each with xsl:array-member');
  CheckEqualsStr('error XTTE4060', Value('<xsl:array for-each="1"><xsl:array-member select="1"/><xsl:sequence ' +
    'select="2"/></xsl:array>', 'array:size($v)'), 'a member among other items');
  CheckEqualsStr('1 3', Value('<xsl:array><xsl:array-member><xsl:sequence select="1"/><xsl:array-member ' +
    'select="2, 3"/></xsl:array-member></xsl:array>', 'array:size($v), count($v(1))'), 'nested');
  CheckEqualsStr('2 b', TypeValue('<xsl:variable name="v"><xsl:array><xsl:array-member><b/><c/></xsl:array-member>' +
    '</xsl:array></xsl:variable>', 'count($v(1)), $v(1)[1]/name()'), 'nodes');
  CheckEqualsStr('error XTSE3185', Value('<xsl:array select="1"><b/></xsl:array>', '1'), 'xsl:array, both');
  CheckEqualsStr('error XTDE0560', RunSheet('<xsl:template match="/"><xsl:array for-each="1"><xsl:next-match/>' +
    '</xsl:array></xsl:template>', '<a/>', '4.0', True), 'no template rule in for-each');
end;

{ JNodes in the instructions: xsl:copy (11.9.1.2), xsl:array-member and
  xsl:array (22.1), xsl:map (21.1), xsl:apply-templates without select
  (6.6) and the built-in template rules (6.9) }
procedure TestJNodes;
const
  Data = '{ `a`: 1, `b`: [2, { `c`: 3 }], `d`: () }';

  { the items of $v, a JNode as "key=value" (* without a key), as JSON }
  function Shown(const Declarations, Content: string): string;
  begin
    Result := TypeValue('<xsl:function name="f:s"><xsl:param name="i"/><xsl:sequence select="if ($i instance of ' +
      'jnode()) then (jkey($i) otherwise `*`) || `=` || string-join(jvalue($i) ! f:s(.), `;`) else if ($i instance of ' +
      'map(*) or $i instance of array(*)) then serialize($i, { `method`: `json` }) else string($i)"/></xsl:function>' +
      '<xsl:variable name="data" select="' + Data + '"/>' + Declarations +
      '<xsl:variable name="v" as="item()*">' + Content + '</xsl:variable>', 'string-join($v ! f:s(.), `|`)');
  end;

  { templates applied to Select in a mode with on-no-match="Rule" }
  function BuiltIn(const Rule, Select, Declarations: string): string;
  begin
    Result := Shown('<xsl:mode name="m" on-no-match="' + Rule + '"/>' + Declarations,
      '<xsl:apply-templates select="' + Select + '" mode="m"/>');
  end;

  function Copied(const Attributes, Content: string): string;
  begin
    Result := Shown('', '<xsl:copy ' + Attributes + '>' + Content + '</xsl:copy>');
  end;

begin
  { xsl:copy }
  CheckEqualsStr('b=[5,6,7]', Copied('select="$data/b"', '<xsl:sequence select="5"/><xsl:array-member select="6"/>' +
    '<xsl:sequence select="[7]/1"/>'), 'xsl:copy, an array');
  CheckEqualsStr('b=[]', Copied('select="$data/b"', ''), 'xsl:copy, an array without content');
  CheckEqualsStr('*={"x":2,"c":3}', Copied('select="jtree($data)"', '<xsl:map-entry key="`x`" select="1"/>' +
    '<xsl:sequence select="$data/b/2/c"/><xsl:map-entry key="`x`" select="2"/>'), 'xsl:copy, a map');
  CheckEqualsStr('*={"c":3}', Copied('select="jtree($data)"', '<xsl:sequence select="$data/b/2"/>'),
    'xsl:copy, a map with a member that is a map');
  CheckEqualsStr('error XTTE3375', Copied('select="jtree($data)"', '<xsl:sequence select="$data/b/1"/>'),
    'xsl:copy, a map with a member that is no map');
  CheckEqualsStr('a=1', Copied('select="$data/a"', '<xsl:sequence select="error()"/>'), 'xsl:copy, a number');
  CheckEqualsStr('d=', Copied('select="$data/d"', '<xsl:sequence select="5"/>'), 'xsl:copy, no value');
  CheckEqualsStr('1=30;[40]', Copied('select="[(30, [40])]/1"', '<xsl:sequence select=". + 1"/>'),
    'xsl:copy, several items');
  CheckEqualsStr('x', TypeValue('<xsl:variable name="t"><a k="1"/><b/></xsl:variable><xsl:variable name="v" ' +
    'as="item()"><xsl:copy select="jtree($t/*)"><xsl:attribute name="n" select="position()"/></xsl:copy>' +
    '</xsl:variable>', '`x`[string-join(jvalue($v) ! (name(), @*/concat(name(), .))) = `an1bn2`]'),
    'xsl:copy, several nodes');
  CheckEqualsStr('{"a":1}', Copied('select="{ `a`: 1 }"', '<xsl:sequence select="5"/>'), 'xsl:copy, no JNode');
  CheckEqualsStr('true true true', TypeValue('<xsl:variable name="j" select="[[1]]/1"/><xsl:variable name="v" ' +
    'as="item()"><xsl:copy select="$j"><xsl:sequence select="$j/*"/></xsl:copy></xsl:variable>',
    'empty($v/..), jkey($v) = 1, not($v is $j)'), 'xsl:copy, a new JNode');
  { xsl:array-member and xsl:array }
  CheckEqualsStr('*=1;2;3', Shown('', '<xsl:array-member select="1, jtree((2, 3))"/>'), 'xsl:array-member');
  CheckEqualsStr('true', TypeValue('<xsl:variable name="v" as="item()"><xsl:array-member select="1"/></xsl:variable>',
    'empty(jkey($v)) and empty($v/..)'), 'xsl:array-member, no key and no parent');
  CheckEqualsStr('[1,{"c":3}]', Shown('', '<xsl:array select="$data/a, $data/b/2"/>'), 'xsl:array');
  CheckEqualsStr('[2,{"c":3}]', Shown('', '<xsl:array for-each="$data/b/*"><xsl:sequence select="."/></xsl:array>'),
    'xsl:array, for-each');
  CheckEqualsStr('error XTTE4060', Shown('', '<xsl:array for-each="1"><xsl:sequence select="., $data/a"/></xsl:array>'),
    'xsl:array, a JNode among other items');
  { xsl:map }
  CheckEqualsStr('{"c":3,"x":1}', Shown('', '<xsl:map><xsl:sequence select="$data/b/2"/><xsl:map-entry key="`x`" ' +
    'select="1"/></xsl:map>'), 'xsl:map');
  CheckEqualsStr('error XTTE3375', Shown('', '<xsl:map select="$data/a"/>'), 'xsl:map, no map');
  { xsl:apply-templates without select }
  CheckEqualsStr('a=1|b=[2,{"c":3}]|d=', Shown('<xsl:mode name="m" on-no-match="deep-copy"/>',
    '<xsl:for-each select="$data"><xsl:apply-templates mode="m"/></xsl:for-each>'), 'the entries of a map');
  CheckEqualsStr('1=2|2={"c":3}', Shown('<xsl:mode name="m" on-no-match="deep-copy"/>',
    '<xsl:for-each select="$data?b, $data/a"><xsl:apply-templates mode="m"/></xsl:for-each>'), 'the members of an ' +
    'array, nothing in a number');
  CheckEqualsStr('error XTTE0510', Shown('', '<xsl:for-each select="1"><xsl:apply-templates/></xsl:for-each>'),
    'a number');
  CheckEqualsStr('error XTTE0510', RunSheet('<xsl:template match="/"><xsl:for-each select="map{}">' +
    '<xsl:apply-templates/></xsl:for-each></xsl:template>', '<a/>', '3.0', False), 'a map in XSLT 3.0');
  { the built-in rules }
  CheckEqualsStr('', BuiltIn('text-only-copy', 'jtree($data)', ''), 'text-only-copy');
  CheckEqualsStr('3', BuiltIn('text-only-copy', 'jtree($data)', '<xsl:template match=".[. instance of jnode(''c'')]" ' +
    'mode="m"><xsl:sequence select="jvalue()"/></xsl:template>'), 'text-only-copy goes to the children');
  CheckEqualsStr('*={"a":1,"b":[2,{"c":3}],"d":[]}', BuiltIn('shallow-copy', 'jtree(map:put($data, `d`, []))', ''),
    'shallow-copy');
  CheckEqualsStr('*={"a":1,"b":[2,{}]}', BuiltIn('shallow-copy', 'jtree(map:remove($data, `d`))',
    '<xsl:template match=".[. instance of jnode(''c'')]" mode="m"/>'), 'shallow-copy, an entry left out');
  CheckEqualsStr('*={"a":1,"b":[2,{"e":4}]}', BuiltIn('shallow-copy', 'jtree(map:remove($data, `d`))',
    '<xsl:template match=".[. instance of jnode(''c'')]" mode="m"><xsl:map-entry key="`e`" select=". + 1"/>' +
    '</xsl:template>'), 'shallow-copy, another entry');
  CheckEqualsStr('*={"a":1,"c":2}', BuiltIn('shallow-copy', 'jtree({ `l`: [{ `a`: 1 }, { `c`: 2 }] })',
    '<xsl:template match=".[. instance of jnode(''l'')]" mode="m"><xsl:apply-templates mode="m"/></xsl:template>'),
    'shallow-copy, the copies of members in a map');
  CheckEqualsStr('x', TypeValue('<xsl:mode name="m" on-no-match="shallow-copy"/><xsl:template match="@k" mode="m"/>' +
    '<xsl:variable name="t"><a k="1" j="2"/><b/></xsl:variable><xsl:variable name="v" as="item()">' +
    '<xsl:apply-templates select="jtree($t/*)" mode="m"/></xsl:variable>',
    '`x`[string-join(jvalue($v) ! (name(), @*/name())) = `ajb`]'), 'shallow-copy, several nodes');
  CheckEqualsStr('b=[2,{"c":3}]', BuiltIn('deep-copy', '$data/b', ''), 'deep-copy');
  CheckEqualsStr('3', BuiltIn('deep-skip', 'jtree({ `c`: 3 }), $data/b', '<xsl:template match=".[. instance of ' +
    'jnode(''c'')]" mode="m"><xsl:sequence select="jvalue()"/></xsl:template>'), 'deep-skip');
  CheckEqualsStr('', BuiltIn('shallow-skip', 'jtree({ `c`: 3 })', '<xsl:template match=".[. instance of ' +
    'jnode(''c'')]" mode="m">x</xsl:template>'), 'shallow-skip');
  CheckEqualsStr('error XTDE0555', BuiltIn('fail', '$data/a', ''), 'fail');
  CheckEqualsStr('9', Shown('<xsl:mode name="m"/><xsl:template match=".[. instance of jnode(''c'')]" mode="m">' +
    '<xsl:param name="p"/><xsl:sequence select="$p"/></xsl:template>', '<xsl:apply-templates select="jtree($data)" ' +
    'mode="m"><xsl:with-param name="p" select="9"/></xsl:apply-templates>'), 'the parameters');
end;

{ The patterns for atomic values, maps, records, arrays and JNodes (6.3.4 to
  6.3.9) and their default priorities (6.4) }
procedure TestItemPatterns;
const
  Types = '<xsl:record-type name="f:p"><xsl:field name="x"/></xsl:record-type><xsl:record-type name="f:q" ' +
    'extends="f:p"><xsl:field name="y"/></xsl:record-type><xsl:item-type name="f:m" as="map(*)"/>' +
    '<xsl:item-type name="f:e" as="enum(''a'', ''b'')"/>';

  { a template that Pattern matches and one for ".", run for each of Items: y or n }
  function Matched(const Pattern, Items: string): string;
  begin
    Result := Run40(AsText + Types + '<xsl:variable name="t"><doc a="1"><b/></doc></xsl:variable>' +
      '<xsl:template match="' + Pattern + '" mode="m" priority="2">y</xsl:template><xsl:template match="." mode="m">n' +
      '</xsl:template><xsl:template match="/"><xsl:apply-templates select="' + Items + '" mode="m"/></xsl:template>',
      '<a/>');
  end;

  { whether the default priority of Pattern, which matches Item, is
    Priority: it is above a rule just below that and below one just above }
  function Priority(const Pattern, Item, Priority: string): string;
  const
    Rule = '<xsl:template mode="m" match="';
  begin
    Result := Run40(AsText + Types + Rule + Pattern + '">b<xsl:next-match/></xsl:template>' + Rule + Pattern +
      '" _priority="{' + Priority + ' - 0.001}">c</xsl:template>' + Rule + Pattern + '" _priority="{' + Priority +
      ' + 0.001}">a<xsl:next-match/></xsl:template><xsl:template match="/"><xsl:apply-templates select="' + Item +
      '" mode="m"/></xsl:template>', '<a/>');
  end;

begin
  { atomic values }
  CheckEqualsStr('ynnnnn', Matched('atomic(xs:integer)', '1, 1.5, `1`, [1], jtree(1), $t/doc/@a'), 'atomic');
  CheckEqualsStr('yyn', Matched('atomic ( xs:integer | Q{http://www.w3.org/2001/XMLSchema}string )', '1, `1`, 1.5'),
    'atomic, two types');
  CheckEqualsStr('yn', Matched('atomic(xs:integer)[. = 1 to 100]', '5, 500'), 'atomic, a predicate');
  CheckEqualsStr('yy', Matched('atomic(xs:numeric)', '5, 1e0'), 'atomic, a union type');
  CheckEqualsStr('y', Matched('atomic(f:e)', '`a` cast as f:e'), 'atomic, a named type');
  CheckEqualsStr('error XTSE0340', Matched('atomic(f:m)', '1'), 'atomic, a map type');
  CheckEqualsStr('error XPST0051', Matched('atomic(xs:none)', '1'), 'atomic, an unknown type');
  CheckEqualsStr('error XTSE0340', Matched('atomic(xs:integer?)', '1'), 'atomic, an occurrence');
  CheckEqualsStr('error XTSE0340', Matched('atomic(xs:integer)/a', '1'), 'atomic, a step after it');
  CheckEqualsStr('error XTSE0340', Matched('a | atomic(xs:integer)', '1'), 'atomic in a union');
  CheckEqualsStr('error XTSE0340', Matched('atomic(xs:integer) | a', '1'), 'a union after it');
  CheckEqualsStr('error XTSE0340', Matched('(atomic(xs:integer))', '1'), 'atomic in parentheses');
  { records }
  CheckEqualsStr('yyn', Matched('record(f:p)', 'f:p(1), f:q(1, 2), { `x`: 1 }'), 'record');
  CheckEqualsStr('nyn', Matched('record(f:q)', 'f:p(1), f:q(1, 2), { `x`: 1 }'), 'record, extended');
  CheckEqualsStr('error XTSE0340', Matched('record(f:m)', '1'), 'record, no record type');
  CheckEqualsStr('error XTSE0340', Matched('record(x, y)', '1'), 'record, fields');
  { maps }
  CheckEqualsStr('ynn', Matched('{}', '{}, { `a`: 1 }, []'), 'an empty map');
  CheckEqualsStr('yyn', Matched('map { * }', '{}, { `a`: 1 }, []'), 'any map');
  CheckEqualsStr('ynn', Matched('{''a'', ''b''}', '{ `b`: 1, `a`: 2 }, { `a`: 1 }, { `a`: 1, `b`: 1, `c`: 1 }'),
    'two keys');
  CheckEqualsStr('yny', Matched('{''a'', ''b'', *}', '{ `b`: 1, `a`: 2 }, { `a`: 1 }, { `a`: 1, `b`: 1, `c`: 1 }'),
    'two keys and others');
  CheckEqualsStr('yn', Matched('{''a'': atomic(xs:integer), ''a'': .[. gt 0]}', '{ `a`: 1 }, { `a`: -1 }'),
    'a key twice');
  CheckEqualsStr('ynn', Matched('{#f:k : ., true(), -1.5: .*, 0}', '{ #f:k: 1, true(): 1, -1.5: (), 0.0: 1 }, ' +
    '{ #f:k: (), true(): 1, -1.5: 1, 0: 1 }, { `f:k`: 1, true(): 1, -1.5: 1, 0: 1 }'), 'keys of other types');
  CheckEqualsStr('yynn', Matched('{''a'': atomic(xs:string)+, *}', '{ `a`: (`x`, `y`) }, { `a`: `x`, `b`: 1 }, ' +
    '{ `a`: () }, { `a`: (`x`, 1) }'), 'one or more');
  CheckEqualsStr('yn', Matched('{''a'': empty-sequence()}', '{ `a`: () }, { `a`: 1 }'), 'empty-sequence()');
  CheckEqualsStr('ynn', Matched('{''a'': {''b'': array(.?)}}', '{ `a`: { `b`: [1, ()] } }, ' +
    '{ `a`: { `b`: [(1, 2)] } }, { `a`: 1 }'), 'a map in it');
  CheckEqualsStr('ynn', Matched('{''r'': doc, *}', '{ `r`: $t/doc }, { `r`: $t/doc/b }, { `r`: 1 }'), 'an element');
  CheckEqualsStr('yyn', Matched('{''r'': **}', '{ `r`: $t//* }, { `r`: () }, { `r`: $t }'), 'elements');
  CheckEqualsStr('yn', Matched('{''r'': doc/@a | b}', '{ `r`: $t//@a }, { `r`: $t/doc }'), 'a union');
  CheckEqualsStr('yy', Matched('{''r'': doc/* +}', '{ `r`: $t//b }, { `r`: ($t//b, $t//b) }'), 'steps and one or more');
  CheckEqualsStr('yn', Matched('{''x'', ''y''}[?x = ?y]', '{ `x`: 1, `y`: 1 }, { `x`: 1, `y`: 2 }'), 'a predicate');
  CheckEqualsStr('yn', Matched('{''a, }'', *}[?('']}'') = 1]', '{ `a, }}`: 1, `]}}`: 1 }, { `a, }}`: 1 }'),
    'brackets in strings');
  CheckEqualsStr('error XTSE0340', Matched('{*, ''a''}', '1'), 'the star first');
  CheckEqualsStr('error XTSE0340', Matched('{''a'',}', '1'), 'nothing after a comma');
  CheckEqualsStr('error XTSE0340', Matched('{a}', '1'), 'a name as the key');
  CheckEqualsStr('error XTSE0340', Matched('{''a'': 1}', '1'), 'a number as the pattern');
  { arrays }
  CheckEqualsStr('yyyn', Matched('array(.*)', '[], [1], [(1, 2)], 1'), 'any array');
  CheckEqualsStr('yyn', Matched('array(.)', '[], [1], [(1, 2)]'), 'an array of single items');
  CheckEqualsStr('yn', Matched('array(atomic(xs:integer))', '[1, 2], [1, `a`]'), 'an array of integers');
  CheckEqualsStr('yn', Matched('array(array(*))', '[[$t/doc]], [$t/doc]'), 'an array of arrays of elements');
  CheckEqualsStr('yn', Matched('array(.+)[array:size(.) gt 0]', '[1], []'), 'an array, a predicate');
  { JNodes }
  CheckEqualsStr('yn', Matched('jnode(''a'', atomic(xs:integer))', '{ `a`: 1, `b`: 1 }/*'), 'jnode');
  CheckEqualsStr('nyn', Matched('jnode(2, .)', '[1, 2]/*, jtree(1)'), 'jnode, a position');
  CheckEqualsStr('yn', Matched('jnode(*, array(.*))', 'jtree([1]), [1]'), 'jnode, no key');
  CheckEqualsStr('yn', Matched('jnode(*, empty-sequence())', '[(), 1]/*'), 'jnode, no value');
  CheckEqualsStr('ny', Matched('jnode(*, {''b'', *})[ancestor::a]', 'jtree({ `b`: 1 }), { `a`: [{ `b`: 1 }] }/a/1'),
    'jnode, a predicate');
  CheckEqualsStr('nn', Matched('jnode(*, .*)[jkey() = current-date()]', '{ `a`: 1 }/a, 1'), 'an error in a predicate');
  CheckEqualsStr('error XTSE0340', Matched('jnode(''a'')', '1'), 'jnode, no value pattern');
  CheckEqualsStr('error XTSE0340', RunSheet('<xsl:template match="map{*}"/>', '<a/>', '3.0', False), 'XSLT 3.0');
  { "." as a step }
  CheckEqualsStr('error XTSE0340', Matched('/a/(.[1])', '1'), 'a dot as a step');
  CheckEqualsStr('error XTSE0340', Matched('(.)/b', '1'), 'a dot as the first step');
  CheckEqualsStr('error XTSE0340', Matched('.[1]/b', '1'), 'a dot with a predicate as the first step');
  CheckEqualsStr('yn', Matched('.[. = 1][true()]', '1, 2'), 'a dot with two predicates');
  CheckEqualsStr('y', Run40(AsText + '<xsl:template match="{''ID'', ''id''}" default-collation="' +
    'http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive">y</xsl:template>' +
    '<xsl:template match="/"><xsl:apply-templates select="{ `ID`: 1, `id`: 2 }"/></xsl:template>', '<a/>'),
    'keys whatever the default collation is');
  { priorities }
  CheckEqualsStr('abc', Priority('atomic(xs:anyAtomicType)', '1', '-0.5'), 'priority of any atomic value');
  CheckEqualsStr('abc', Priority('atomic(xs:decimal)', '1', '0'), 'priority of a primitive type');
  CheckEqualsStr('abc', Priority('atomic(xs:int)', 'xs:int(1)', '0.4375'), 'priority of xs:int');
  CheckEqualsStr('abc', Priority('atomic(xs:integer | xs:double)', '1', '0'), 'priority of two types');
  CheckEqualsStr('abc', Priority('atomic(xs:integer)[true()]', '1', '0.5'), 'priority with a predicate');
  CheckEqualsStr('abc', Priority('{}', '{}', '0.5'), 'priority of an empty map');
  CheckEqualsStr('abc', Priority('{''a'': .}', '{ `a`: 1 }', '0.25'), 'priority of a map with a value');
  CheckEqualsStr('abc', Priority('{''a''}', '{ `a`: 1 }', '0'), 'priority of a map with a key');
  CheckEqualsStr('abc', Priority('{*}', '{ `a`: 1 }', '-0.25'), 'priority of any map');
  CheckEqualsStr('abc', Priority('record(f:p)', 'f:p(1)', '0'), 'priority of a record');
  CheckEqualsStr('abc', Priority('record(f:q)', 'f:q(1, 2)', '0.25'), 'priority of an extended record');
  CheckEqualsStr('abc', Priority('array(.*)', '[1]', '-1'), 'priority of any array');
  CheckEqualsStr('abc', Priority('array(atomic(xs:integer)+)', '[1]', '0.25'), 'priority of an array of integers');
  CheckEqualsStr('abc', Priority('array(a | *)', '[]', '-0.5'), 'priority of an array of elements');
  CheckEqualsStr('abc', Priority('array(empty-sequence())', '[()]', '0.5'), 'priority of an array of nothing');
  CheckEqualsStr('abc', Priority('jnode(*, .)', 'jtree(1)', '-1'), 'priority of a JNode');
  CheckEqualsStr('abc', Priority('jnode(''a'', .)', '{ `a`: 1 }/a', '0.5'), 'priority of a JNode with a key');
  CheckEqualsStr('abc', Priority('xnode()', '*', '-0.5'), 'priority of xnode()');
  CheckEqualsStr('abc', Priority('Q{}a', '*', '0'), 'priority of a name with a URI');
  CheckEqualsStr('abc', Priority('Q{urn:x}p:a', 'parse-xml(`&lt;a xmlns=''urn:x''/>`)/*', '0'),
    'priority of a name with a URI and a prefix');
  CheckEqualsStr('abc', Priority('Q{urn:x}*', 'parse-xml(`&lt;a xmlns=''urn:x''/>`)/*', '-0.25'),
    'priority of a URI and any name');
  CheckEqualsStr('abc', Priority('jnode(''a'', .)[1]', '{ `a`: 1 }/a', '1'), 'priority of a JNode with a predicate');
  { in other places than match }
  CheckEqualsStr('2 1', Run40(AsText + '<xsl:template match="/"><xsl:for-each-group select="`x`, 1, 2, `y`" ' +
    'group-starting-with="atomic(xs:string)"><xsl:if test="position() gt 1" then="` `"/><xsl:value-of ' +
    'select="count(current-group()) - (if (position() = 1) then 1 else 0)"/></xsl:for-each-group></xsl:template>',
    '<a/>'), 'group-starting-with');
end;

{ The parameters of Serialization 4.0 as output properties, and the default
  method (26.1) }
{ An element an XPath constructor makes without a prefix is in the default
  namespace of the stylesheet, not in xpath-default-namespace }
procedure TestNodeConstructors;

  { the element that xsl:evaluate with the attribute Attribute makes }
  function Evaluated(const Attribute: string): string;
  begin
    Result := RunResources(Prolog + '4.0"><xsl:output omit-xml-declaration="yes"/><xsl:template match="/">' +
      '<xsl:evaluate ' + Attribute + ' xpath="&quot;element #n {}&quot;"/></xsl:template></xsl:stylesheet>', '<a/>',
      [''], ['']);
  end;

const
  Open = '<xsl:template match="/" xpath-default-namespace="urn:x"><xsl:copy-of ';
  Close = '/></xsl:template>';
begin
  CheckEqualsStr('<n/>', Run40('<xsl:output omit-xml-declaration="yes"/>' + Open + 'select="element #n {}"' + Close,
    '<a/>'), 'no default namespace');
  CheckEqualsStr('<n xmlns="urn:d"><m/></n>', Run40('<xsl:output omit-xml-declaration="yes"/>' + Open +
    'xmlns="urn:d" select="element #n { element { `m` } {} }"' + Close, '<a/>'), 'xmlns');
  CheckEqualsStr('<n/>', Evaluated('xpath-default-namespace="urn:x"'),
    'xsl:evaluate');
  CheckEqualsStr('<n/>', Evaluated('xmlns="urn:d"'),
    'xsl:evaluate, xmlns');
  CheckEqualsStr('<n xmlns="urn:c"/>', Evaluated('namespace-context="parse-xml(''&lt;c xmlns=&quot;urn:c&quot;/>'')/*"'),
    'xsl:evaluate, namespace-context');
  CheckEqualsStr('<a><b>2</b></a>', Run40('<xsl:output omit-xml-declaration="yes"/><xsl:template match="/">' +
    '<xsl:sequence select="update(., fn { //b }, { `replace-value`: fn { . + 1 } })"/></xsl:template>',
    '<a><b>1</b></a>'), 'update');
end;

procedure TestOutput;

  { the result of Content with the attributes Attributes of xsl:output;
    each line feed as |, carriage return as ^, tab as ~ }
  function Shown(const S: string): string;
  begin
    Result := StringReplace(StringReplace(StringReplace(S, #10, '|', [rfReplaceAll]), #13, '^', [rfReplaceAll]), #9,
      '~', [rfReplaceAll]);
  end;

  function Output(const Attributes, Content: string): string;
  begin
    Result := Shown(Run40('<xsl:output ' + Attributes + '/><xsl:template match="/">' + Content + '</xsl:template>',
      '<a/>'));
  end;

  { the same for an xsl:result-document, principal or secondary }
  function ResultDoc(const Attributes, Content: string; Secondary: Boolean): string;
  var
    Sheet: TLandrixXmlXsltStylesheet;
    Transformer: TLandrixXmlXsltTransformer;
    Tree: TLandrixXmlXPathTree;
    Href: string;
  begin
    if not Secondary then
    begin
      Result := Output('', '<xsl:result-document ' + Attributes + '>' + Content + '</xsl:result-document>');
      Exit;
    end;
    Href := 'href="urn:test:r" ';
    Sheet := TLandrixXmlXsltStylesheet.Create;
    Transformer := nil;
    Tree := TLandrixXmlXPathTree.Create;
    try
      Tree.LoadFromUtf8(U('<a/>'));
      Sheet.Xslt40 := True;
      Sheet.LoadFromUtf8(U(Prolog + '4.0"><xsl:template match="/"><xsl:result-document ' + Href + Attributes + '>' +
        Content + '</xsl:result-document></xsl:template></xsl:stylesheet>'), U('urn:test:sheet'));
      Transformer := TLandrixXmlXsltTransformer.Create(Sheet);
      Transformer.TransformToUtf8(Tree);
      Result := Shown(LandrixXmlUtf8ToString(Transformer.ResultDocuments[0].SerializeToUtf8));
    finally
      Transformer.Free;
      Sheet.Free;
      Tree.Free;
    end;
  end;

  { the bytes of the result of Content with the attributes Attributes of
    xsl:output and line-ending CR LF }
  function Bytes(const Attributes, Content: string): string;
  var
    Sheet: TLandrixXmlXsltStylesheet;
    Transformer: TLandrixXmlXsltTransformer;
    Tree: TLandrixXmlXPathTree;
    M: TMemoryStream;
    I: Integer;
  begin
    Result := '';
    Sheet := TLandrixXmlXsltStylesheet.Create;
    Transformer := nil;
    Tree := TLandrixXmlXPathTree.Create;
    M := TMemoryStream.Create;
    try
      Tree.LoadFromUtf8(U('<a/>'));
      Sheet.Xslt40 := True;
      Sheet.LoadFromUtf8(U(Prolog + '4.0"><xsl:output ' + Attributes + '/><xsl:template match="/">' + Content +
        '</xsl:template></xsl:stylesheet>'), U('urn:test:sheet'));
      Transformer := TLandrixXmlXsltTransformer.Create(Sheet);
      Transformer.SetOutputProperty(U('line-ending'), U(#13#10));
      Transformer.Transform(Tree, M);
      for I := 0 to Integer(M.Size) - 1 do
        Result := Result + IntToHex(Ord((PAnsiChar(M.Memory) + I)^), 2);
    finally
      M.Free;
      Transformer.Free;
      Sheet.Free;
      Tree.Free;
    end;
  end;

const
  Rows = '<xsl:sequence select="[`a`, `b,c`], [1, ``]"/>';
  Html = '<html xmlns="http://www.w3.org/1999/xhtml"><head/></html>';
begin
  { json }
  CheckEqualsStr('["a/b"]', Output('method="json" escape-solidus="no"', '<xsl:sequence select="[`a/b`]"/>'),
    'escape-solidus');
  CheckEqualsStr('{"a":1}|[2]', Output('method="json" json-lines=" true "', '<xsl:sequence select="{`a`: 1}, [2]"/>'),
    'json-lines');
  CheckEqualsStr('{"a":1,"b":2}', Output('method="json" canonical="1"', '<xsl:sequence select="{`b`: 2, `a`: 1}"/>'),
    'canonical JSON');
  CheckEqualsStr('[null]', Output('method="json"', '<xsl:sequence select="[xs:double(`NaN`)]"/>'), 'NaN');
  { csv }
  CheckEqualsStr('a,"b,c"|1,|', Output('method="csv"', Rows), 'csv');
  CheckEqualsStr('a b,c^|1 ^|', Output('method="csv" csv-separator=" " line-ending="\r\n"', Rows), 'csv-separator');
  CheckEqualsStr('a,''b,c''|1,|', Output('method="csv" csv-quote-character="&apos;"', Rows), 'csv-quote-character');
  CheckEqualsStr('x|1|', Output('method="csv" csv-header="yes"', '<xsl:sequence select="{ `columns`: `x`, ' +
    '`rows`: [1] }"/>'), 'csv-header');
  CheckEqualsStr('error SEPM0016', Output('method="csv" csv-separator=";;"', Rows), 'two characters');
  CheckEqualsStr('a,"b,c"|1,|', ResultDoc('method="csv"', Rows, False), 'csv, xsl:result-document');
  CheckEqualsStr('a,"b,c"|1,|', ResultDoc('method="{`csv`}"', Rows, True), 'csv, a secondary result');
  { the methods that write a tree }
  CheckEqualsStr('<a x="1" y="2"></a>', Output('canonical="yes" encoding="ISO-8859-1"',
    '<a y="2" x="1"></a>'), 'canonical XML');
  CheckEqualsStr('<a>^|~<b/>^|</a>^|', Output('indent="yes" indent-unit="\t" line-ending="\r\n"', '<a><b/></a>'),
    'indent-unit and line-ending');
  CheckEqualsStr('<a>|  <b/>|</a>|', ResultDoc('indent="yes" indent-unit="  " omit-xml-declaration="yes"',
    '<a><b/></a>', True), 'indent-unit, xsl:result-document');
  CheckEqualsStr('a^b', Output('method="text" line-ending="&#13;"', 'a&#10;b'), 'line-ending, text');
  CheckEqualsStr('error SEPM0016', Output('line-ending="x"', '<a/>'), 'another line ending');
  CheckEqualsStr('error SEPM0016', ResultDoc('indent-unit="x"', '<a/>', False), 'another indent unit');
  CheckEqualsStr('error XTSE0020', Output('canonical="maybe"', '<a/>'), 'no Boolean');
  CheckEqualsStr('error XTDE0030', ResultDoc('canonical="{`maybe`}"', '<a/>', False), 'no Boolean, computed');
  CheckEqualsStr('610D0AE4', Bytes('method="text" encoding="ISO-8859-1"', 'a&#10;&#xE4;'),
    'line-ending, one byte');
  CheckEqualsStr('61000D000A00E400', Bytes('method="text" encoding="UTF-16LE"', 'a&#10;&#xE4;'),
    'line-ending, UTF-16');
  { canonical JSON ignores the encoding }
  CheckEqualsStr('5B22C3A4225D', Bytes('method="json" canonical="yes" encoding="UTF-16"',
    '<xsl:sequence select="[`&#xE4;`]"/>'), 'canonical JSON is UTF-8');
  { html-version is 5 }
  Check(Pos('<meta charset="UTF-8"', Output('method="xhtml"', Html)) > 0, 'xhtml');
  { an element with a prefix does not undeclare the default namespace }
  CheckEqualsStr('<div xmlns="http://www.w3.org/1999/xhtml"><p:a xmlns:p="urn:p"><b xmlns=""></b></p:a></div>',
    Output('method="xhtml" indent="no" omit-xml-declaration="yes"',
    '<h:div xmlns:h="http://www.w3.org/1999/xhtml"><p:a xmlns:p="urn:p"><b/></p:a></h:div>'), 'xhtml, prefix');
  Check(Pos('<meta charset="UTF-8"', Output('method="html"', '<html><head/></html>')) > 0, 'html');
  { the default method }
  CheckEqualsStr('{"a":1}', Output('', '<xsl:map-entry key="`a`" select="1"/>'), 'json for a map');
  CheckEqualsStr('[1]', Output('item-separator=","', '<xsl:sequence select="[1]"/>'), 'json for an array');
  CheckEqualsStr('[1]', ResultDoc('', '<xsl:sequence select="[1]"/>', False), 'json, xsl:result-document');
  CheckEqualsStr('[1]', ResultDoc('', '<xsl:sequence select="[1]"/>', True), 'json, a secondary result');
  CheckEqualsStr('error SERE0023', Output('', '<xsl:sequence select="[1], 2"/>'), 'json, two items');
  CheckEqualsStr('error XTDE1490', Output('', '<xsl:sequence select="[1]"/><xsl:result-document>1' +
    '</xsl:result-document>'), 'two principal results');
  CheckEqualsStr('1 2 3', Output('', '<xsl:sequence select="1, [2, 3]"/>'), 'no json for a number');
  { a JNode is written as its value }
  CheckEqualsStr('{"a":1}', Output('', '<xsl:sequence select="jtree({ ''a'': 1 })"/>'), 'json for a JNode');
  CheckEqualsStr('true', Output('', '<xsl:variable name="j" select="jtree([1, 2])"/>' +
    '<xsl:for-each select="$j/2"><xsl:sequence select="generate-id() = generate-id($j/*[2]) ' +
    'and generate-id() != generate-id($j/1)"/></xsl:for-each>'), 'generate-id() of a JNode');
  CheckEqualsStr('b', Output('', '<xsl:text use-when="generate-id(jtree(1)) = ``">a</xsl:text>' +
    '<xsl:text use-when="generate-id(jtree(1)) != ``">b</xsl:text>'), 'generate-id() of a JNode, static');
  CheckEqualsStr('ok', Output('', '<xsl:text use-when="jtree([1]) ! (generate-id() = generate-id(.))">ok</xsl:text>'),
    'generate-id() for a JNode as the context item, static');
  { only with Xslt40 }
  CheckEqualsStr('error XTSE0090', RunSheet('<xsl:output line-ending="\n"/>', '<a/>', '3.0', False), 'XSLT 3.0');
  CheckEqualsStr('unsupported', RunSheet('<xsl:output method="csv"/>', '<a/>', '3.0', False), 'csv, XSLT 3.0');
end;

{ A global variable in its own declaration (9.5): a recursive inline
  function }
procedure TestOwnVariable;
const
  Out = '<xsl:template match="/"><xsl:value-of select="';
  Fin = '"/></xsl:template>';
  Sum = '<xsl:variable name="v" select="function($x) { if ($x le 0) then 0 else $v($x - 1) + $x }"/>';
  Depth = '<xsl:variable name="d" select="fn($n as node()) { if (has-children($n)) then 1 + max($n/* ! $d(.)) ' +
    'else 0 }"/>';
begin
  CheckEqualsStr('15', Run40(AsText + Sum + Out + '$v(5)' + Fin, '<a/>'), 'a sum');
  CheckEqualsStr('3', Run40(AsText + Depth + Out + '$d(/*)' + Fin, '<a><b><c/></b><b><c><e/></c></b></a>'),
    'the depth of a tree');
  CheckEqualsStr('6 10', Run40(AsText + Sum + Out + '(3, 4) =!> $v()' + Fin, '<a/>'), 'called for each');
  CheckEqualsStr('24', Run40(AsText + '<xsl:variable name="one" select="1"/><xsl:variable name="f" as="function(*)">' +
    '<xsl:sequence select="fn($n) { if ($n = 0) then $one else $n * $f($n - 1) }"/></xsl:variable>' + Out +
    '$f(4)' + Fin, '<a/>'), 'in content, with another variable');
  CheckEqualsStr('6', Run40(AsText + '<xsl:variable name="f" select="fn($n) { if ($n = 0) then 0 else ' +
    'fn() { $n + $f($n - 1) }() }"/>' + Out + '$f(3)' + Fin, '<a/>'), 'in a function in the function');
  CheckEqualsStr('7', Run40(AsText + '<xsl:variable name="v" select="fn($v) { $v + 1 }"/>' + Out + '$v(6)' + Fin,
    '<a/>'), 'a parameter of the same name');
  CheckEqualsStr('error XTDE0640', Run40(AsText + '<xsl:variable name="v" select="$v + 1"/>' + Out + '$v' + Fin,
    '<a/>'), 'no function: circular');
  CheckEqualsStr('error XTDE0640', Run40(AsText + '<xsl:variable name="v" select="fn() { $v }()"/>' + Out + '$v' + Fin,
    '<a/>'), 'a call in the declaration: circular');
  CheckEqualsStr('error XPST0008', RunSheet(AsText + Sum + Out + '$v(5)' + Fin, '<a/>', '3.0', False),
    'not in scope in XSLT 3.0');
end;

{ Findings of a review }
procedure TestReviewed;
begin
  CheckEqualsStr('<r>[p][q]</r>', Run40('<xsl:template match="/"><r><xsl:apply-templates ' +
    'select="*/namespace::*"/></r></xsl:template><xsl:template match="namespace::(p|q)">[<xsl:value-of ' +
    'select="name()"/>]</xsl:template><xsl:template match="namespace-node()"/>',
    '<a xmlns="urn:d" xmlns:p="urn:p" xmlns:q="urn:q" xmlns:o="urn:o"/>'), 'only these prefixes');
  CheckEqualsStr('<r>true</r>', Run40('<xsl:item-type name="code" as="xs:string"/><xsl:template match="/"><r>' +
    '<xsl:value-of select="declare namespace p = ''urn:p''; ''x'' instance of code"/></r></xsl:template>', '<a/>'),
    'a named type after a prolog');
  { ##any: a name in every namespace, in patterns, for xsl:number and
    xsl:strip-space (there no namespace) }
  CheckEqualsStr('<r>2</r>', Run40('<xsl:template match="/"><r><xsl:for-each select="r/b"><xsl:number count="a|b" ' +
    'xpath-default-namespace="##any"/></xsl:for-each></r></xsl:template>', '<r><a xmlns="urn:a"/><b/></r>'),
    'xsl:number with ##any');
  CheckEqualsStr('<r>true</r>', Run40('<xsl:template match="/"><r xsl:xpath-default-namespace="##any">' +
    '<xsl:value-of select="1 instance of integer"/></r></xsl:template>', '<a/>'), 'a type name with ##any');
  { regex-group: an untyped value is a number, if it is one }
  CheckEqualsStr('<r>b y</r>', Run40('<xsl:template match="/"><r><xsl:variable name="d" select="."/>' +
    '<xsl:analyze-string select="''aby''" regex="a(b)(?&lt;n>y)"><xsl:matching-substring><xsl:value-of ' +
    'select="regex-group($d/a/@g), regex-group($d/a/@n)"/></xsl:matching-substring></xsl:analyze-string></r>' +
    '</xsl:template>', '<a g="1" n="n"/>'), 'regex-group of an attribute');
  { ordinal="no" is a cardinal number in XSLT 4.0 }
  CheckEqualsStr('<r>1 1st</r>', Run40('<xsl:template match="/"><r><xsl:number value="1" ordinal="no"/>' +
    '<xsl:text> </xsl:text><xsl:number value="1" ordinal="yes"/></r></xsl:template>', '<a/>'), 'ordinal="no"');
  { system-properties() has those of XSLT }
  CheckEqualsStr('<r>true</r>', Run40('<xsl:template match="/"><r><xsl:value-of select="system-properties()?' +
    '(#xsl:version) = system-property(''xsl:version'')"/></r></xsl:template>', '<a/>'), 'system-properties()');
  { level="any" in another order than that of the document }
  CheckEqualsStr('<r>4321</r>', Run40('<xsl:template match="/"><r><xsl:for-each select="reverse(//b)"><xsl:number ' +
    'level="any"/></xsl:for-each></r></xsl:template>', '<a><b/><c><b/><b/></c><b/></a>'), 'level="any" backwards');
  { a function in a later step of a pattern }
  CheckEqualsStr('<r>-x</r>', Run40('<xsl:variable name="d" select="/"/><xsl:template match="/"><r>' +
    '<xsl:apply-templates select="//b"/></r></xsl:template><xsl:template match="b">-</xsl:template>' +
    '<xsl:template match="$d/id(''i'')" priority="9">x</xsl:template>', '<a><b/><b xml:id="i"/></a>'),
    'a pattern with id()');
  { capture="yes": a copy of the element with what is below it }
  CheckEqualsStr('<r>12 2</r>', Run40('<xsl:mode use-accumulators="c"/><xsl:accumulator name="c" ' +
    'initial-value="()"><xsl:accumulator-rule match="b" phase="end" capture="yes" select="$value, ."/>' +
    '</xsl:accumulator><xsl:template match="/"><r><xsl:value-of select="string-join(accumulator-after(''c'')), ' +
    'count(accumulator-after(''c''))"/></r></xsl:template>', '<a><b>1</b><b>2</b></a>'), 'capture');
  CheckEqualsStr('error XTSE3355', Run40('<xsl:accumulator name="c" initial-value="()"><xsl:accumulator-rule ' +
    'match="b" capture="yes" select="."/></xsl:accumulator><xsl:template match="/"/>', '<a/>'), 'capture at the start');
  CheckEqualsStr('<r>1</r>', Run40('<xsl:variable name="v" as="item()*"><xsl:sequence select="jtree({ ''a'': () })/a"/>' +
    '<xsl:on-empty select="1, 2"/></xsl:variable><xsl:template match="/"><r><xsl:value-of select="count($v)"/></r>' +
    '</xsl:template>', '<a/>'), 'a JNode is not vacuous');
  CheckEqualsStr('<r>1</r>', Run40('<xsl:variable name="v" as="item()*"><xsl:sequence ' +
    'select="[[jtree({ ''a'': () })/a]]"/><xsl:on-empty select="1, 2"/></xsl:variable><xsl:template match="/"><r>' +
    '<xsl:value-of select="count($v)"/></r></xsl:template>', '<a/>'), 'nor one in an array');
  CheckEqualsStr('<r>2</r>', Run40('<xsl:variable name="v" as="item()*"><xsl:sequence ' +
    'select="[[], ['''']]"/><xsl:on-empty select="1, 2"/></xsl:variable><xsl:template match="/"><r>' +
    '<xsl:value-of select="count($v)"/></r></xsl:template>', '<a/>'), 'an array of nothing');
  { a context value of several items, or of none }
  CheckEqualsStr('<r>30 0</r>', RunResources(Prolog + '4.0"><xsl:param name="f" select="''sum(.)''"/>' +
    '<xsl:template match="/"><r><xsl:evaluate xpath="$f" context-item="//b"/><xsl:text> </xsl:text>' +
    '<xsl:evaluate xpath="$f" context-item="//c"/></r></xsl:template></xsl:stylesheet>',
    '<a><b>10</b><b>20</b></a>', ResourceNames, ResourceTexts), 'xsl:evaluate with a sequence');
  { xsl:number of JNodes }
  CheckEqualsStr('<r>1 2 3</r>', Run40('<xsl:template match="/"><r><xsl:for-each select="jtree([7, 8, 9])/*" ' +
    'separator=" "><xsl:number/></xsl:for-each></r></xsl:template>', '<a/>'), 'xsl:number of a JNode');
  CheckEqualsStr('<r>1 2</r>', Run40('<xsl:template match="/"><r><xsl:for-each select="jtree([''a'', 1, ''b''])/*' +
    '[jvalue() instance of xs:string]" xmlns:xs="http://www.w3.org/2001/XMLSchema" separator=" "><xsl:number ' +
    'count="jnode(*, atomic(xs:string))"/></xsl:for-each></r></xsl:template>', '<a/>'), 'the same with count');
  CheckEqualsStr('<r>1.2.1 4</r>', Run40('<xsl:template match="/"><r><xsl:for-each select="jtree([7, [8]])/*[2]/*">' +
    '<xsl:number level="multiple" format="1.1"/><xsl:text> </xsl:text><xsl:number level="any" select="."/>' +
    '</xsl:for-each></r></xsl:template>', '<a/>'), 'the same with other levels');
  CheckEqualsStr('error XTTE0990', Run40('<xsl:template match="/"><xsl:for-each select="1"><xsl:number/>' +
    '</xsl:for-each></xsl:template>', '<a/>'), 'xsl:number, no node');
  CheckEqualsStr('error XTSE0090', Run40('<xsl:template match="/"><xsl:source-document href="x.xml" xinclude="yes"/>' +
    '</xsl:template>', '<a/>'), 'xinclude of xsl:source-document');
  { a global variable has no tunnel parameters, whoever needs it first }
  CheckEqualsStr('<r>none given</r>', Run40('<xsl:variable name="g" select="string-join(apply-templates(//b))"/>' +
    '<xsl:template match="/"><r><xsl:apply-templates select="a"><xsl:with-param name="t" tunnel="yes" ' +
    'select="''given''"/></xsl:apply-templates></r></xsl:template><xsl:template match="a"><xsl:value-of ' +
    'select="$g, string-join(apply-templates(b))"/></xsl:template><xsl:template match="b"><xsl:param name="t" ' +
    'tunnel="yes" select="''none''"/><xsl:value-of select="$t"/></xsl:template>', '<a><b/></a>'), 'a lazy variable');
end;

procedure Register;
begin
  RegisterTest('Xslt40.Output', TestOutput);
  RegisterTest('Xslt40.HtmlOutput', TestHtmlOutput);
  RegisterTest('Xslt40.IncludedTwice', TestIncludedTwice);
  RegisterTest('Xslt40.NamesAndDefaults', TestNamesAndDefaults);
  RegisterTest('Xslt40.MapsAndArrays', TestMapsAndArrays);
  RegisterTest('Xslt40.JNodes', TestJNodes);
  RegisterTest('Xslt40.ItemPatterns', TestItemPatterns);
  RegisterTest('Xslt40.ItemTypes', TestItemTypes);
  RegisterTest('Xslt40.RecordTypes', TestRecordTypes);
  RegisterTest('Xslt40.RecordTypeRules', TestRecordTypeRules);
  RegisterTest('Xslt40.PackageTypes', TestPackageTypes);
  RegisterTest('Xslt40.Resources', TestResources);
  RegisterTest('Xslt40.Trusted', TestTrusted);
  RegisterTest('Xslt40.CatchDetails', TestCatchDetails);
  RegisterTest('Xslt40.DecimalFormat', TestDecimalFormat);
  RegisterTest('Xslt40.Simplified', TestSimplified);
  RegisterTest('Xslt40.PackageLocation', TestPackageLocation);
  RegisterTest('Xslt40.PrefixedNames', TestPrefixedNames);
  RegisterTest('Xslt40.Groups', TestGroups);
  RegisterTest('Xslt40.Keys', TestKeys);
  RegisterTest('Xslt40.SortKeys', TestSortKeys);
  RegisterTest('Xslt40.RegexGroups', TestRegexGroups);
  RegisterTest('Xslt40.NewFunctions', TestNewFunctions);
  RegisterTest('Xslt40.AcceptedMode', TestAcceptedMode);
  RegisterTest('Xslt40.ModeTypes', TestModeTypes);
  RegisterTest('Xslt40.FixedNamespaces', TestFixedNamespaces);
  RegisterTest('Xslt40.Conditions', TestConditions);
  RegisterTest('Xslt40.Instructions', TestInstructions);
  RegisterTest('Xslt40.PackageTemplateCall', TestPackageTemplateCall);
  RegisterTest('Xslt40.TemplateCall', TestTemplateCall);
  RegisterTest('Xslt40.TemplateCallRules', TestTemplateCallRules);
  RegisterTest('Xslt40.PackageFunctions', TestPackageFunctions);
  RegisterTest('Xslt40.Functions', TestFunctions);
  RegisterTest('Xslt40.XsltFunctions', TestXsltFunctions);
  RegisterTest('Xslt40.Priority', TestPriority);
  RegisterTest('Xslt40.EnclosingMode', TestEnclosingMode);
  RegisterTest('Xslt40.PassParams', TestPassParams);
  RegisterTest('Xslt40.NodeConstructors', TestNodeConstructors);
  RegisterTest('Xslt40.Switch', TestSwitch);
  RegisterTest('Xslt40.Types', TestTypes);
  RegisterTest('Xslt40.StringTemplate', TestStringTemplate);
  RegisterTest('Xslt40.Reviewed', TestReviewed);
  RegisterTest('Xslt40.OwnVariable', TestOwnVariable);
  RegisterTest('Xslt40.PackageParameters', TestPackageParameters);
end;

end.
