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
  LandrixXmlBase,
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

{ The result of the stylesheet with these declarations on Source, as UTF-8
  without an XML declaration, or 'error CODE'; 'unsupported' for
  xecUnsupported. }
function RunSheet(const Declarations, Source, Version: string; Xslt40: Boolean): string;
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
      Sheet.LoadFromUtf8(U(Prolog + Version + '">' + Declarations + '</xsl:stylesheet>'), U('urn:test:sheet'));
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

procedure Register;
begin
  RegisterTest('Xslt40.Priority', TestPriority);
  RegisterTest('Xslt40.EnclosingMode', TestEnclosingMode);
  RegisterTest('Xslt40.PassParams', TestPassParams);
  RegisterTest('Xslt40.Switch', TestSwitch);
  RegisterTest('Xslt40.Types', TestTypes);
  RegisterTest('Xslt40.StringTemplate', TestStringTemplate);
end;

end.
