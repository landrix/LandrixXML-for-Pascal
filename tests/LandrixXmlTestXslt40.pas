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

procedure Register;
begin
  RegisterTest('Xslt40.Switch', TestSwitch);
  RegisterTest('Xslt40.Types', TestTypes);
  RegisterTest('Xslt40.StringTemplate', TestStringTemplate);
end;

end.
