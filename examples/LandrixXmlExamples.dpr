{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  The examples from README.md as one program, so they stay compilable.
  Exit code 0 = every example produced the expected result. }

program LandrixXmlExamples;

{$I LandrixXml.inc}

{$IFDEF MSWINDOWS}
  {$APPTYPE CONSOLE}
{$ENDIF}

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlReader,
  LandrixXmlWriter,
  LandrixXmlDom,
  LandrixXmlConvert,
  LandrixXmlSchematron,
  LandrixXmlXsdSchema,
  LandrixXmlXsdSchemaLoader,
  LandrixXmlXsdValidator,
  LandrixXmlXPathTree,
  LandrixXmlXPath,
  LandrixXmlXPathEval,
  LandrixXmlXslt;

const
  NsInvoice = 'urn:oasis:names:specification:ubl:schema:xsd:Invoice-2';
  NsCbc = 'urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2';
  NsCac = 'urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2';
  NsGaeb = 'http://www.gaeb.de/GAEB_DA_XML/DA86/3.3';

var
  Failures: Integer;

procedure Expect(Ok: Boolean; const Name: string);
begin
  if not Ok then
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

{ --- writing an invoice with the streaming writer ------------------------ }

function WriteInvoice: TLandrixXmlUtf8;
var
  Writer: TLandrixXmlWriter;
begin
  Writer := TLandrixXmlWriter.Create;   { or CreateFile('invoice.xml'), then without AsUtf8 }
  try
    Writer.Indent := True;
    Writer.StartElementNs(NsInvoice, '', 'Invoice');
    Writer.DeclareNamespace('cac', NsCac);
    Writer.DeclareNamespace('cbc', NsCbc);
    Writer.ElementUtf8('cbc:ID', 'R-2026-0042');
    Writer.ElementUtf8('cbc:IssueDate', LandrixXmlFormatDate(EncodeDate(2026, 10, 15)));
    Writer.StartElement('cac:LegalMonetaryTotal');
    Writer.StartElement('cbc:PayableAmount');
    Writer.AttributeUtf8('currencyID', 'EUR');
    Writer.TextUtf8(LandrixXmlFormatCurrency(119, 2));
    Writer.EndElement;
    Writer.EndElement;
    Writer.StartElement('cac:InvoiceLine');
    Writer.ElementUtf8('cbc:ID', '1');      { the line has an ID of its own }
    Writer.EndElement;
    Writer.EndElement;
    Writer.EndDocument;
    Result := Writer.AsUtf8;
  finally
    Writer.Free;
  end;
end;

{ --- reading it back with the pull reader ------------------------------- }

procedure ReadInvoice(const Xml: TLandrixXmlUtf8);
var
  Reader: TLandrixXmlReader;
  InTotal: Boolean;
  Number: string;
  Amount: Currency;
  Issued: TDateTime;
begin
  Number := '';
  Amount := 0;
  Issued := 0;
  InTotal := False;
  Reader := TLandrixXmlReader.Create;
  try
    Reader.LoadFromUtf8(Xml);         { or LoadFromFile('invoice.xml') }
    while Reader.Read do
      case Reader.TokenType of
        xttStartElement:
          if Reader.NamespaceUriUtf8 = NsCbc then
          begin
            { Depth = 1: of the invoice itself, not of a line or a referenced
              invoice }
            if (Reader.LocalNameUtf8 = 'ID') and (Reader.Depth = 1) then
              Number := Reader.ReadElementText
            else if (Reader.LocalNameUtf8 = 'IssueDate') and (Reader.Depth = 1) then
              Issued := LandrixXmlParseDate(Reader.ReadElementTextUtf8)
            else if InTotal and (Reader.LocalNameUtf8 = 'PayableAmount') then
              Amount := LandrixXmlParseCurrency(Reader.ReadElementTextUtf8);
          end
          else if (Reader.NamespaceUriUtf8 = NsCac) and
            (Reader.LocalNameUtf8 = 'LegalMonetaryTotal') then
            InTotal := True;
        xttEndElement:
          if Reader.LocalNameUtf8 = 'LegalMonetaryTotal' then
            InTotal := False;
        else
          { text, comments, ...: nothing to do }
      end;
  finally
    Reader.Free;
  end;
  Expect(Number = 'R-2026-0042', 'invoice number');
  Expect(Amount = 119, 'payable amount');
  Expect(Issued = EncodeDate(2026, 10, 15), 'issue date');
end;

{ --- reading GAEB long texts (mixed content) with the DOM --------------- }

{ the items below Parent: a BoQBody holds categories (BoQCtgy), each with
  a BoQBody of its own, or an Itemlist. Ns: the namespace of the file, which
  differs between the phases and versions of GAEB }
procedure ReadItems(Parent: TLandrixXmlNode; const Ns: TLandrixXmlUtf8; var Count: Integer);
var
  Node, Text: TLandrixXmlNode;
  Qty: Double;
  LongText: string;
begin
  Node := Parent.FirstChildElement;
  while Node <> nil do
  begin
    if Node.LocalNameUtf8 = 'Item' then
    begin
      Qty := 0;
      if Node.FindChild(Ns, 'Qty') <> nil then
        Qty := LandrixXmlParseDouble(Node.ChildTextUtf8(Ns, 'Qty'));
      LongText := '';
      Text := Node.FindDescendant(Ns, 'Text');
      if Text <> nil then
        LongText := Text.Text;        { all text of the paragraphs and spans }
      Inc(Count);
      Expect(Node.AttributeValue('', 'ID') = '1', 'item ID');
      Expect(Qty = 12.5, 'quantity');
      Expect(LongText = 'Mauerwerk KS 24 cm', 'long text');
    end
    else if (Node.LocalNameUtf8 = 'BoQCtgy') or (Node.LocalNameUtf8 = 'BoQBody') or
      (Node.LocalNameUtf8 = 'Itemlist') then
      ReadItems(Node, Ns, Count);
    Node := Node.NextSiblingElement;
  end;
end;

procedure ReadLongTexts;
const
  Xml = '<GAEB xmlns="' + NsGaeb + '"><Award><BoQ><BoQBody><Remark/>' +
    '<BoQCtgy ID="c"><BoQBody><Itemlist><Item ID="1"><Qty>12.500</Qty><Description><CompleteText><DetailTxt><Text>' +
    '<p>Mauerwerk <span style="font-weight:bold">KS</span> 24 cm</p>' +
    '</Text></DetailTxt></CompleteText></Description></Item>' +
    '</Itemlist></BoQBody></BoQCtgy></BoQBody></BoQ></Award></GAEB>';
var
  Doc: TLandrixXmlDocument;
  Ns: TLandrixXmlUtf8;
  Count: Integer;
begin
  Count := 0;
  Doc := TLandrixXmlDocument.Create;
  try
    Doc.LoadFromString(Xml);            { or LoadFromFile('bill.x86') }
    Ns := Doc.Root.NamespaceUriUtf8;
    ReadItems(Doc.Root.FindChild(Ns, 'Award').FindChild(Ns, 'BoQ'), Ns, Count);
    Expect(Count = 1, 'one item');
  finally
    Doc.Free;
  end;
end;

{ --- building and saving a document with the DOM ------------------------ }

function BuildDocument: TLandrixXmlUtf8;
var
  Doc: TLandrixXmlDocument;
  Root, Item: TLandrixXmlNode;
begin
  Doc := TLandrixXmlDocument.Create;
  try
    Doc.Indent := True;
    Doc.LineBreak := xlbCRLF;
    Root := Doc.AddElement(NsGaeb, '', 'GAEB');
    Item := Root.AddElement('Award').AddElement('Item');
    Item.SetAttribute('ID', '1');
    Item.AddElement('Qty').TextUtf8 := LandrixXmlFormatDouble(12.5, 3);
    Result := Doc.SaveToUtf8;           { or SaveToFile('bill.x86') }
  finally
    Doc.Free;
  end;
end;

{ --- Schematron validation ---------------------------------------------- }

const
  InvoiceSchematron =
    '<schema xmlns="http://purl.oclc.org/dsdl/schematron" queryBinding="xslt2">' +
    '<ns prefix="inv" uri="' + NsInvoice + '"/><ns prefix="cbc" uri="' + NsCbc + '"/>' +
    '<pattern id="dates"><rule context="/inv:Invoice">' +
    '<assert id="R-1" flag="fatal" test="cbc:DueDate">The due date is missing.</assert>' +
    '<report id="R-2" flag="warning" test="cbc:IssueDate &gt; ''2026-06-30''">' +
    'Issued on <value-of select="cbc:IssueDate"/>.</report>' +
    '</rule></pattern></schema>';

procedure SaveText(const FileName: string; const Text: TLandrixXmlUtf8);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(FileName, fmCreate);
  try
    Stream.WriteBuffer(Text[1], Length(Text));
  finally
    Stream.Free;
  end;
end;

procedure ValidateInvoice(const Xml: TLandrixXmlUtf8);
const
  SchFile = 'landrixxml-example-invoice.sch';
var
  Rules: TLandrixXmlSchematronRules;
  Validator: TLandrixXmlSchematronValidator;
  Doc: TLandrixXmlDocument;
  Valid: Boolean;
begin
  { never overwrite a file of the same name }
  if FileExists(SchFile) then
  begin
    Expect(False, SchFile + ' exists already');
    Exit;
  end;
  Rules := TLandrixXmlSchematronRules.Create;
  Validator := nil;
  Doc := TLandrixXmlDocument.Create;
  try
    SaveText(SchFile, LandrixXmlStringToUtf8(InvoiceSchematron));
    Rules.LoadFromSchematronFile(SchFile);   { e.g. 'invoice.sch' }
    Validator := TLandrixXmlSchematronValidator.Create(Rules);
    Doc.LoadFromUtf8(Xml);              { or Validator.ValidateFile('invoice.xml') }
    Valid := Validator.ValidateDocument(Doc);
    { not valid, not incomplete: the fatal R-1 failed; R-2 is only a warning }
    Expect(not Valid and not Validator.Incomplete, 'invalid invoice');
    Expect(Validator.ResultCount = 2, 'two results');
    Expect((Validator.Results[0].Kind = xsrFailedAssert) and (Validator.Results[0].Id = 'R-1') and
      (Validator.Results[0].Flag = 'fatal') and (Validator.Results[0].Location = '/Q{' + NsInvoice + '}Invoice[1]'),
      'failed assert');
    Expect((Validator.Results[1].Kind = xsrSuccessfulReport) and
      (Validator.Results[1].Message = 'Issued on 2026-10-15.'), 'report');
  finally
    Doc.Free;
    Validator.Free;
    Rules.Free;
    DeleteFile(SchFile);
  end;
end;

{ --- validating with an XML Schema --------------------------------------- }

const
  NsOrder = 'urn:example:order';

  OrderSchema =
    '<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema" targetNamespace="' + NsOrder + '"' +
    ' xmlns="' + NsOrder + '" elementFormDefault="qualified">' +
    '<xs:element name="Order"><xs:complexType><xs:sequence>' +
    '<xs:element name="ID" type="xs:string"/>' +
    '<xs:element name="Date" type="xs:date"/>' +
    '<xs:element name="Item" maxOccurs="unbounded"><xs:complexType><xs:sequence>' +
    '<xs:element name="Name" type="xs:string"/>' +
    '<xs:element name="Qty" type="xs:decimal"/>' +
    '</xs:sequence></xs:complexType></xs:element>' +
    '</xs:sequence></xs:complexType></xs:element></xs:schema>';

  { 30 February does not exist, and "two" is no decimal }
  WrongOrder =
    '<Order xmlns="' + NsOrder + '">'#10 +
    '  <ID>A-17</ID>'#10 +
    '  <Date>2026-02-30</Date>'#10 +
    '  <Item><Name>Screws</Name><Qty>two</Qty></Item>'#10 +
    '</Order>';

  GoodOrder =
    '<Order xmlns="' + NsOrder + '">' +
    '<ID>A-18</ID><Date>2026-03-02</Date>' +
    '<Item><Name>Screws</Name><Qty>12.5</Qty></Item>' +
    '<Item><Name>Nuts</Name><Qty>3</Qty></Item>' +
    '</Order>';

procedure ValidateOrder;
const
  XsdFile = 'landrixxml-example-order.xsd';
var
  Schema: TLandrixXmlXsdSchemaSet;
  Validator: TLandrixXmlXsdValidator;
  Doc: TLandrixXmlDocument;
  Valid: Boolean;
  I: Integer;
  Codes: string;
begin
  { never overwrite a file of the same name }
  if FileExists(XsdFile) then
  begin
    Expect(False, XsdFile + ' exists already');
    Exit;
  end;
  Schema := nil;
  Validator := nil;
  Doc := TLandrixXmlDocument.Create;
  try
    SaveText(XsdFile, LandrixXmlStringToUtf8(OrderSchema));
    { an invalid schema raises ELandrixXmlXsdSchemaError (ConstraintCode,
      SchemaFile, Line, Column) }
    Schema := LandrixXmlXsdLoadSchema(XsdFile);   { e.g. 'order.xsd' }
    Validator := TLandrixXmlXsdValidator.Create(Schema);
    Doc.LoadFromString(WrongOrder);
    Valid := Validator.ValidateDocument(Doc);   { or ValidateFile('order.xml') }
    Codes := '';
    for I := 0 to Validator.ErrorCount - 1 do
    begin
      { Line 3, Column 3 (DOM: where the element starts),
        cvc-datatype-valid.1.2.1, "'2026-02-30' is not a valid value for
        'date'." }
      Codes := Codes + IntToStr(Validator.Errors[I].Line) + ':' + Validator.Errors[I].Code + ' ';
    end;
    Expect(not Valid and (Codes = '3:cvc-datatype-valid.1.2.1 3:cvc-type.3.1.3 ' +
      '4:cvc-datatype-valid.1.2.1 4:cvc-type.3.1.3 '), 'schema errors');
    Doc.LoadFromString(GoodOrder);
    Expect(Validator.ValidateDocument(Doc) and (Validator.ErrorCount = 0), 'valid order');
  finally
    Doc.Free;
    Validator.Free;
    Schema.Free;
    DeleteFile(XsdFile);
  end;
end;

{ --- schema and rules from memory, one validator for several schemas ------ }

procedure ValidateFromMemory;
const
  XsHead = '<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema">';
  MainXsd = XsHead + '<xs:include schemaLocation="../common/types.xsd"/>' +
    '<xs:element name="Qty" type="Quantity"/></xs:schema>';
  TypesXsd = XsHead + '<xs:simpleType name="Quantity"><xs:restriction base="xs:int">' +
    '<xs:minInclusive value="1"/></xs:restriction></xs:simpleType></xs:schema>';
var
  Resolver: TLandrixXmlXsdResolver;
  Schema: TLandrixXmlXsdSchemaSet;
  Validator: TLandrixXmlXsdValidator;
  Rules: TLandrixXmlSchematronRules;
  RuleValidator: TLandrixXmlSchematronValidator;
  Doc: TLandrixXmlDocument;
begin
  Resolver := TLandrixXmlXsdResolver.Create;
  Validator := TLandrixXmlXsdValidator.Create;            { the schema comes later }
  Rules := TLandrixXmlSchematronRules.Create;
  RuleValidator := TLandrixXmlSchematronValidator.Create; { the rules too }
  Doc := TLandrixXmlDocument.Create;
  Schema := nil;
  try
    Doc.LoadFromString('<Qty>0</Qty>');
    { the texts may come from a database or a resource }
    Resolver.AddUtf8('common/types.xsd', LandrixXmlStringToUtf8(TypesXsd));
    Schema := LandrixXmlXsdLoadSchemaFromUtf8(LandrixXmlStringToUtf8(MainXsd), 'main/qty.xsd', Resolver);
    Expect(Schema.Warnings.Count = 0, 'every include found');
    Validator.Schema := Schema;                           { not owned }
    Expect(not Validator.ValidateDocument(Doc), 'schema from memory');

    Rules.LoadFromSchematronUtf8(LandrixXmlStringToUtf8(InvoiceSchematron));
    RuleValidator.Rules := Rules;                         { not owned }
    Expect(RuleValidator.ValidateDocument(Doc), 'rules from memory (none applies)');
  finally
    Doc.Free;
    RuleValidator.Free;
    Rules.Free;
    Validator.Free;
    Schema.Free;
    Resolver.Free;
  end;
end;

{ --- querying with XPath ------------------------------------------------- }

{ a value from outside: a variable, never part of the expression's text }
procedure QueryWithVariable;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Expr: TLandrixXmlXPathExpression;
  Evaluator: TLandrixXmlXPathEvaluator;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Expr := nil;
  Evaluator := nil;
  try
    Tree.LoadFromUtf8(LandrixXmlStringToUtf8(GoodOrder));
    Context.AddNamespace('o', NsOrder);
    Context.DeclareVariable('name');
    Expr := TLandrixXmlXPathExpression.Create('sum(/o:Order/o:Item[o:Name = $name]/o:Qty)', Context);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Evaluator.SetVariable(Context, 'name', 'Screws');
    Expect(Evaluator.EvaluateString(Expr, 0) = '12.5', 'XPath variable');
    Evaluator.SetVariable(Context, 'name', 'Nuts');
    Expect(Evaluator.EvaluateString(Expr, 0) = '3', 'XPath variable, another value');
  finally
    Evaluator.Free;
    Expr.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ a document without the declaration of its prefix }
procedure ReadUndeclaredPrefix;
const
  Bad = '<Invoice><cbc:ID>1</cbc:ID></Invoice>';
var
  Doc: TLandrixXmlDocument;
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Expr: TLandrixXmlXPathExpression;
  Evaluator: TLandrixXmlXPathEvaluator;
begin
  Tree := nil;
  Context := nil;
  Expr := nil;
  Evaluator := nil;
  Doc := TLandrixXmlDocument.Create;
  try
    { the namespace is known }
    Doc.AddFallbackNamespace('cbc', NsCbc);
    Doc.LoadFromString(Bad);
    Expect(Doc.Root.FirstChildElement.NamespaceUriUtf8 = NsCbc, 'fallback namespace');
    { it is not: every prefix gets one }
    Tree := TLandrixXmlXPathTree.Create;
    Context := TLandrixXmlXPathStaticContext.Create;
    Tree.AutoDeclareNamespaces := True;
    Tree.LoadFromUtf8(LandrixXmlStringToUtf8(Bad));
    Context.AddNamespacesFrom(Tree);
    Expr := TLandrixXmlXPathExpression.Create('/Invoice/cbc:ID', Context);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Expect(Evaluator.EvaluateString(Expr, 0) = '1', 'prefixes declared by the library');
  finally
    Evaluator.Free;
    Expr.Free;
    Context.Free;
    Tree.Free;
    Doc.Free;
  end;
end;

procedure QueryOrder;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Total, Names: TLandrixXmlXPathExpression;
  Evaluator: TLandrixXmlXPathEvaluator;
  Found: TLandrixXmlXPathResult;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Total := nil;
  Names := nil;
  Evaluator := nil;
  Found := nil;
  try
    Tree.LoadFromUtf8(LandrixXmlStringToUtf8(GoodOrder));   { or LoadFromFile, LoadFromDocument }
    Context.AddNamespace('o', NsOrder);
    { compiled once, evaluated as often as needed; errors raise
      ELandrixXmlXPathError with the XPath error code }
    Total := TLandrixXmlXPathExpression.Create('sum(/o:Order/o:Item/o:Qty)', Context);
    Names := TLandrixXmlXPathExpression.Create('/o:Order/o:Item[o:Qty > 5]/o:Name', Context);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    { node 0 is the document node }
    Expect(Evaluator.EvaluateString(Total, 0) = '15.5', 'XPath sum');
    Found := Evaluator.Evaluate(Names, 0);
    Expect((Found.Count = 1) and (Found.StringValueUtf8(0) = 'Screws'), 'XPath nodes');
  finally
    Found.Free;
    Evaluator.Free;
    Names.Free;
    Total.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ --- transforming with XSLT ---------------------------------------------- }

const
  ReportXsl =
    '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
    ' xmlns:o="' + NsOrder + '">' +
    '<xsl:output method="text"/>' +
    '<xsl:param name="lang" select="''en''"/>' +
    '<xsl:template match="/">' +
    '<xsl:value-of select="$lang, count(o:Order/o:Item)"/>' +
    '</xsl:template>' +
    '</xsl:stylesheet>';

procedure TransformOrder;
var
  Sheet: TLandrixXmlXsltStylesheet;
  Source: TLandrixXmlXPathTree;
  T: TLandrixXmlXsltTransformer;
  Output: TMemoryStream;
  Report: TLandrixXmlUtf8;
begin
  Report := '';
  Sheet := TLandrixXmlXsltStylesheet.Create;   { compiled once, shareable }
  Source := nil;
  Output := nil;
  try
    Source := TLandrixXmlXPathTree.Create;
    Output := TMemoryStream.Create;
    Sheet.LoadFromUtf8(LandrixXmlStringToUtf8(ReportXsl), '');   { or LoadFromFile('report.xsl') }
    Source.LoadFromUtf8(LandrixXmlStringToUtf8(GoodOrder));       { or LoadFromFile('order.xml') }
    T := TLandrixXmlXsltTransformer.Create(Sheet);   { one run at a time }
    try
      T.SetParameter('lang', 'de');                 { xs:untypedAtomic }
      T.Transform(Source, Output);                  { the result, as xsl:output says }
    finally
      T.Free;
    end;
    { a small result read back from the stream }
    if Output.Size = 4 then
    begin
      SetLength(Report, 4);
      Move(Output.Memory^, Report[1], 4);
    end;
    Expect(Report = 'de 2', 'XSLT report');
  finally
    Output.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ --- the raw result of an XSLT function --------------------------------- }

const
  TotalsXsl =
    '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:t="urn:totals">' +
    '<xsl:function name="t:totals" visibility="public"><xsl:param name="order"/>' +
    '<xsl:sequence select="map { ''count'': count($order//Item), ''sum'': sum($order//Qty/xs:decimal(.)) }" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema"/></xsl:function></xsl:stylesheet>';

procedure SumOrder;
var
  Sheet: TLandrixXmlXsltStylesheet;
  Source: TLandrixXmlXPathTree;
  T: TLandrixXmlXsltTransformer;
  Raw, Key, Value: TLandrixXmlXPathResult;
  I: Integer;
  Lines: string;
begin
  Lines := '';
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := nil;
  T := nil;
  try
    Source := TLandrixXmlXPathTree.Create;
    Sheet.LoadFromUtf8(LandrixXmlStringToUtf8(TotalsXsl), '');
    Source.LoadFromUtf8(LandrixXmlStringToUtf8(
      '<Order><Item><Qty>2</Qty></Item><Item><Qty>1.5</Qty></Item></Order>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.InitialFunction := '{urn:totals}totals';
    T.AddFunctionArgumentTree(Source);
    Raw := T.TransformToRaw(nil);               { a TLandrixXmlXPathResult, one item: the map }
    try
      for I := 0 to Raw.MapSize(0) - 1 do
      begin
        Key := Raw.MapKey(0, I);
        Value := Raw.MapValue(0, I);
        try
          Lines := Lines + LandrixXmlUtf8ToString(Key.StringValueUtf8(0)) + ': ' +
            LandrixXmlUtf8ToString(Value.StringValueUtf8(0)) + ' ' + Value.TypeName(0) + ';';
        finally
          Value.Free;
          Key.Free;
        end;
      end;
    finally
      Raw.Free;
    end;                                        { count: 2 xs:integer;sum: 3.5 xs:decimal; }
    Expect(Lines = 'count: 2 xs:integer;sum: 3.5 xs:decimal;', 'raw result');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ --- errors ------------------------------------------------------------- }

procedure HandleErrors;
var
  Doc: TLandrixXmlDocument;
  Seen: Boolean;
begin
  Seen := False;
  Doc := TLandrixXmlDocument.Create;
  try
    try
      Doc.LoadFromString('<Invoice><ID>1</Invoice>');
    except
      on E: ELandrixXmlError do
      begin
        { E.Code = xecSyntax, E.Line = 1, E.Column = 17 (the wrong end tag name) }
        Seen := (E.Code = xecSyntax) and (E.Line = 1) and (E.Column = 17);
      end;
    end;
  finally
    Doc.Free;
  end;
  Expect(Seen, 'error with position');
end;

var
  Xml: TLandrixXmlUtf8;

begin
  Failures := 0;
  Xml := WriteInvoice;
  ReadInvoice(Xml);
  ReadLongTexts;
  Xml := BuildDocument;
  Expect(Pos('<Qty>12.500</Qty>', LandrixXmlUtf8ToString(Xml)) > 0, 'built document');
  ValidateInvoice(WriteInvoice);
  ValidateOrder;
  ValidateFromMemory;
  QueryOrder;
  QueryWithVariable;
  ReadUndeclaredPrefix;
  TransformOrder;
  SumOrder;
  HandleErrors;
  if Failures = 0 then
    WriteLn('all examples ok');
  ExitCode := Failures;
end.
