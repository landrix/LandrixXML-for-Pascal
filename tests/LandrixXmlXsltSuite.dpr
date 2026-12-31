{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Helper of tools/run-xslt-tests.py (the W3C XSLT test suite): runs one
  test case of a job file and writes what the driver needs to check its
  assertions. Usage: LandrixXmlXsltSuite <job-file> <result-file>

  Job file (UTF-8, one item per line, "\xHH" for control characters, the
  backslash and, in all fields but the last of a line, spaces):
    stylesheet FILE
    package FILE       a library package (xsl:use-package): added to the
                       package library of the stylesheet
    source FILE        the initial context is the document node of FILE
    template CLARK     the initial template
    mode CLARK         the initial mode
    function CLARK     the initial function
    arg EXPR           its next argument, the value of EXPR
    tparam CLARK EXPR  a parameter of the initial template or mode
    tunnel CLARK EXPR  a tunnel parameter of it
    select EXPR        the initial match selection
    ns PREFIX URI      for the param and check expressions
    param CLARK EXPR   the stylesheet parameter is the value of EXPR
    staticparam CLARK EXPR  the static parameter is the value of EXPR
                       (supplied before the stylesheet is loaded)
    serialize FILE     the principal result as the stylesheet serializes it
    xml FILE           the principal result as XML (no indentation, no XML
                       declaration, whatever the stylesheet says)
    check EXPR         evaluated on the principal result (a document node:
                       the context item and $result)
    rawcheck EXPR      evaluated on the raw principal result
                       (TransformToRaw: $result, no context item)
    output URI         the base output URI
    assertions         xsl:assert is evaluated (EnableAssertions)
    xslt40             XSLT 4.0 (TLandrixXmlXsltStylesheet.Xslt40), the checks
                       in XPath 4.0
    noevaluate         xsl:evaluate is not allowed (AllowEvaluate False; it
                       is allowed otherwise)
    rdoc URI           a result document (xsl:result-document) by its
                       absolute URI; then for it:
    rserialize FILE    serialized as its output properties say
    rxml FILE          as plain XML
    rcheck EXPR        a check on it
  Result file: "serialized" (the file was written) or "error CODE
  MESSAGE" (an XPath or XSLT error), "unsupported MESSAGE" (xecUnsupported)
  or "exception CLASS MESSAGE"; with checks or xml, "tree" or the error of
  that run, with xml then "xml" (the file was written) or its error, with
  checks "string VALUE" (the string value of the result) and per check
  "check N true", "check N false" or "check N error CODE MESSAGE"; with
  raw checks "raw" or the error of that run, then per check "rawcheck N"
  with true, false or an error as above; per
  result document (after the last run, if it succeeded) "rdoc N found"
  or "rdoc N missing", then "rserialized N", "rxml N", "rstring N VALUE"
  and "rcheck N M VALUE"; "rerror N" and an error line if serializing
  it failed. }

program LandrixXmlXsltSuite;

{$I LandrixXml.inc}

{$IFDEF MSWINDOWS}
  {$APPTYPE CONSOLE}
{$ENDIF}

uses
  LandrixXmlLeakCheck,
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlXPathTree,
  LandrixXmlXPath,
  LandrixXmlXPathEval,
  LandrixXmlXslt,
  LandrixXmlXPathSerialize;

const
  ResultName = 'result';

var
  Output: TFileStream;

procedure Put(const Line: TLandrixXmlUtf8);
var
  S: TLandrixXmlUtf8;
begin
  S := Line + #10;
  Output.WriteBuffer(PAnsiChar(S)^, Length(S));
end;

function U(const S: string): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(S);
end;

{ \xHH for control characters and the backslash }
function Esc(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if (Ord(S[I]) < 32) or (S[I] = '\') then
      Result := Result + U('\x' + IntToHex(Ord(S[I]), 2))
    else
      Result := Result + Copy(S, I, 1);
end;

function HexDigit(C: AnsiChar): Integer;
begin
  case C of
    '0'..'9': Result := Ord(C) - Ord('0');
    'A'..'F': Result := Ord(C) - Ord('A') + 10;
    'a'..'f': Result := Ord(C) - Ord('a') + 10;
  else
    Result := -1;
  end;
end;

function Unesc(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, N: Integer;
begin
  Result := '';
  SetLength(Result, Length(S));
  N := 0;
  I := 1;
  while I <= Length(S) do
  begin
    Inc(N);
    if (S[I] = '\') and (I + 3 <= Length(S)) and (S[I + 1] = 'x') and (HexDigit(S[I + 2]) >= 0) and
      (HexDigit(S[I + 3]) >= 0) then
    begin
      Result[N] := AnsiChar(16 * HexDigit(S[I + 2]) + HexDigit(S[I + 3]));
      Inc(I, 4);
    end
    else
    begin
      Result[N] := S[I];
      Inc(I);
    end;
  end;
  SetLength(Result, N);
end;

function FileLines(const FileName: string): TLandrixXmlUtf8Array;
var
  F: TFileStream;
  Data: TLandrixXmlUtf8;
  I, Start, N: Integer;
begin
  Result := nil;
  F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    Data := '';
    SetLength(Data, Integer(F.Size));
    if Length(Data) > 0 then
      F.ReadBuffer(PAnsiChar(Data)^, Length(Data));
  finally
    F.Free;
  end;
  N := 0;
  Start := 1;
  for I := 1 to Length(Data) + 1 do
    if (I > Length(Data)) or (Data[I] = #10) then
    begin
      if I > Start then
      begin
        if N = Length(Result) then
          SetLength(Result, 2 * N + 64);
        Result[N] := Copy(Data, Start, I - Start);
        Inc(N);
      end;
      Start := I + 1;
    end;
  SetLength(Result, N);
end;

{ the text before the first space (Head) and after it (the result) }
function Split(const S: TLandrixXmlUtf8; out Head: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  P: Integer;
begin
  P := 1;
  while (P <= Length(S)) and (S[P] <> ' ') do
    Inc(P);
  Head := Copy(S, 1, P - 1);
  Result := Copy(S, P + 1, MaxInt);
end;

procedure Add(var A: TLandrixXmlUtf8Array; const S: TLandrixXmlUtf8);
begin
  SetLength(A, Length(A) + 1);
  A[High(A)] := S;
end;

{ the line of an exception: error, unsupported or exception }
function ErrorLine(E: Exception): TLandrixXmlUtf8;
begin
  if (E is ELandrixXmlError) and (ELandrixXmlError(E).Code = xecUnsupported) then
    Result := U('unsupported ') + Esc(U(E.Message))
  else if E is ELandrixXmlXPathError then
    Result := U('error ' + ELandrixXmlXPathError(E).XPathCode + ' ') + Esc(U(E.Message))
  else
    Result := U('exception ' + E.ClassName + ' ') + Esc(U(E.Message));
end;

var
  { the profile of the checks (the job line xslt40) }
  CheckProfile: TLandrixXmlXPathProfile;
  NsPrefixes, NsUris: TLandrixXmlUtf8Array;

{ the result as plain XML (no indentation, no XML declaration) }
procedure WritePlainXml(Tree: TLandrixXmlXPathTree; const FileName: string; const Done, ErrorPrefix: TLandrixXmlUtf8);
var
  Stream: TFileStream;
  Props: TXPathOutputProperties;
begin
  Stream := nil;
  Props := TXPathOutputProperties.Create;
  try
    try
      Props.SetValue('method', 'xml');
      Props.SetValue('indent', 'no');
      Props.SetValue('omit-xml-declaration', 'yes');
      Stream := TFileStream.Create(FileName, fmCreate);
      XPathSerialize(Tree, Props, Stream, True);
      Put(Done);
    finally
      Stream.Free;
      Props.Free;
    end;
  except
    on E: Exception do
      Put(ErrorPrefix + ErrorLine(E));
  end;
end;

{ the string value of Tree and the checks on it (Prefix: "" for the
  principal result, "r" plus the number of a result document) }
procedure RunChecks(Tree: TLandrixXmlXPathTree; const Checks: TLandrixXmlUtf8Array; const Prefix,
  Number: TLandrixXmlUtf8);
var
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expressions: TList;
  Expr: TLandrixXmlXPathExpression;
  Value: TLandrixXmlXPathSequence;
  I, Slot: Integer;
begin
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := nil;
  Expressions := TList.Create;
  try
    Context.Profile := CheckProfile;
    for I := 0 to Integer(Length(NsPrefixes)) - 1 do
      Context.AddNamespace(NsPrefixes[I], NsUris[I]);
    Slot := Context.DeclareVariable(ResultName);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Evaluator.SetGlobalCount(Context.VariableCount);
    Evaluator.BindValue(Slot, LandrixXmlXPathNodeItem(0));
    try
      Expr := TLandrixXmlXPathExpression.Create(U('string(/)'), Context);
      Expressions.Add(Expr);
      Value := Evaluator.EvaluateSequence(Expr, 0);
      Put(Prefix + U('string ') + Number + Esc(Evaluator.ItemString(Value.Items[0])));
    except
      on E: Exception do
        Put(Prefix + U('string-') + ErrorLine(E));
    end;
    for I := 0 to Integer(Length(Checks)) - 1 do
      try
        Expr := TLandrixXmlXPathExpression.Create(U('boolean((') + Checks[I] + U('))'), Context);
        Expressions.Add(Expr);
        Value := Evaluator.EvaluateSequence(Expr, 0);
        Put(Prefix + U('check ') + Number + U(IntToStr(I + 1) + ' ') + Evaluator.ItemString(Value.Items[0]));
      except
        on E: Exception do
          Put(Prefix + U('check ') + Number + U(IntToStr(I + 1) + ' ') + ErrorLine(E));
      end;
  finally
    for I := 0 to Integer(Expressions.Count) - 1 do
      TObject(Expressions[I]).Free;
    Expressions.Free;
    Evaluator.Free;
    Context.Free;
  end;
end;

{ the checks on the raw result Raw: $result is bound to its items. Its
  nodes belong to the evaluator of the run, which is not accessible: a
  result with nodes cannot be checked (an error line per check). }
procedure RunRawChecks(Raw: TLandrixXmlXPathResult; const Checks: TLandrixXmlUtf8Array);
var
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Empty: TLandrixXmlXPathTree;
  Expr: TLandrixXmlXPathExpression;
  I, K, Slot: Integer;
begin
  Context := TLandrixXmlXPathStaticContext.Create;
  Empty := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  try
    Context.Profile := CheckProfile;
    for I := 0 to Integer(Length(NsPrefixes)) - 1 do
      Context.AddNamespace(NsPrefixes[I], NsUris[I]);
    Slot := Context.DeclareVariable(ResultName);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Empty);
    Evaluator.SetGlobalCount(Context.VariableCount);
    for I := 0 to Integer(Length(Checks)) - 1 do
      try
        for K := 0 to Raw.Count - 1 do
          if Raw.Kind[K] = xikNode then
            raise Exception.Create('a raw result with a node cannot be checked');
        Evaluator.BindValue(Slot, LandrixXmlXPathResultItems(Raw));
        Expr := TLandrixXmlXPathExpression.Create(U('boolean((') + Checks[I] + U('))'), Context);
        try
          if Evaluator.EvaluateBoolean(Expr, -1) then
            Put(U('rawcheck ' + IntToStr(I + 1) + ' true'))
          else
            Put(U('rawcheck ' + IntToStr(I + 1) + ' false'));
        finally
          Expr.Free;
        end;
      except
        on E: Exception do
          Put(U('rawcheck ' + IntToStr(I + 1) + ' ') + ErrorLine(E));
      end;
  finally
    Evaluator.Free;
    Empty.Free;
    Context.Free;
  end;
end;

var
  RawChecks: TLandrixXmlUtf8Array;
  Raw: TLandrixXmlXPathResult;
  Lines, PackageFiles, ParamNames, ParamExprs, StaticNames, StaticExprs, Checks, DocUris, DocSerialize, DocXml, DocChecks: TLandrixXmlUtf8Array;
  Args, TParamNames, TParamExprs: TLandrixXmlUtf8Array;
  TParamTunnels: array of Boolean;
  DocCheckOwners: array of Integer;
  StylesheetFile, SourceFile, SerializeFile, XmlFile: string;
  Template, Mode, Head, Rest, Name, BaseOutput, Number, SourceBase, InitialFunction, Selection: TLandrixXmlUtf8;
  Sheet: TLandrixXmlXsltStylesheet;
  PackageLib: TLandrixXmlXsltPackageLibrary;
  Transformer: TLandrixXmlXsltTransformer;
  Source, Target: TLandrixXmlXPathTree;
  Stream: TFileStream;
  Doc: TLandrixXmlXsltResultDocument;
  OneChecks: TLandrixXmlUtf8Array;
  I, J, N: Integer;
  Ok, LastRunOk, Assertions, NoEvaluate, HasSelection: Boolean;

begin
  if ParamCount <> 2 then
  begin
    WriteLn('Usage: LandrixXmlXsltSuite <job-file> <result-file>');
    Halt(2);
  end;
  Lines := FileLines(ParamStr(1));
  NsPrefixes := nil;
  NsUris := nil;
  PackageFiles := nil;
  ParamNames := nil;
  ParamExprs := nil;
  StaticNames := nil;
  StaticExprs := nil;
  Checks := nil;
  RawChecks := nil;
  DocUris := nil;
  DocSerialize := nil;
  DocXml := nil;
  DocChecks := nil;
  DocCheckOwners := nil;
  OneChecks := nil;
  StylesheetFile := '';
  SourceFile := '';
  SourceBase := '';
  SerializeFile := '';
  XmlFile := '';
  Template := '';
  Mode := '';
  BaseOutput := '';
  Assertions := False;
  NoEvaluate := False;
  CheckProfile := xppXPath31;
  Args := nil;
  TParamNames := nil;
  TParamExprs := nil;
  TParamTunnels := nil;
  InitialFunction := '';
  Selection := '';
  HasSelection := False;
  for I := 0 to Integer(Length(Lines)) - 1 do
  begin
    Rest := Split(Lines[I], Head);
    if Head = 'stylesheet' then
      StylesheetFile := LandrixXmlUtf8ToString(Unesc(Rest))
    else if Head = 'package' then
      Add(PackageFiles, Unesc(Rest))
    else if Head = 'source' then
      SourceFile := LandrixXmlUtf8ToString(Unesc(Rest))
    else if Head = 'sourcebase' then
      SourceBase := Unesc(Rest)
    else if Head = 'template' then
      Template := Unesc(Rest)
    else if Head = 'mode' then
      Mode := Unesc(Rest)
    else if Head = 'function' then
      InitialFunction := Unesc(Rest)
    else if Head = 'arg' then
      Add(Args, Unesc(Rest))
    else if (Head = 'tparam') or (Head = 'tunnel') then
    begin
      Rest := Split(Rest, Name);
      Add(TParamNames, Unesc(Name));
      Add(TParamExprs, Unesc(Rest));
      SetLength(TParamTunnels, Length(TParamTunnels) + 1);
      TParamTunnels[High(TParamTunnels)] := Head = 'tunnel';
    end
    else if Head = 'select' then
    begin
      Selection := Unesc(Rest);
      HasSelection := True;
    end
    else if Head = 'ns' then
    begin
      Rest := Split(Rest, Name);
      Add(NsPrefixes, Unesc(Name));
      Add(NsUris, Unesc(Rest));
    end
    else if Head = 'param' then
    begin
      Rest := Split(Rest, Name);
      Add(ParamNames, Unesc(Name));
      Add(ParamExprs, Unesc(Rest));
    end
    else if Head = 'staticparam' then
    begin
      Rest := Split(Rest, Name);
      Add(StaticNames, Unesc(Name));
      Add(StaticExprs, Unesc(Rest));
    end
    else if Head = 'serialize' then
      SerializeFile := LandrixXmlUtf8ToString(Unesc(Rest))
    else if Head = 'xml' then
      XmlFile := LandrixXmlUtf8ToString(Unesc(Rest))
    else if Head = 'check' then
      Add(Checks, Unesc(Rest))
    else if Head = 'rawcheck' then
      Add(RawChecks, Unesc(Rest))
    else if Head = 'output' then
      BaseOutput := Unesc(Rest)
    else if Head = 'assertions' then
      Assertions := True
    else if Head = 'xslt40' then
      CheckProfile := xppXPath40
    else if Head = 'noevaluate' then
      NoEvaluate := True
    else if Head = 'rdoc' then
    begin
      Add(DocUris, Unesc(Rest));
      Add(DocSerialize, '');
      Add(DocXml, '');
    end
    else if (Head = 'rserialize') and (Length(DocUris) > 0) then
      DocSerialize[High(DocSerialize)] := Unesc(Rest)
    else if (Head = 'rxml') and (Length(DocUris) > 0) then
      DocXml[High(DocXml)] := Unesc(Rest)
    else if (Head = 'rcheck') and (Length(DocUris) > 0) then
    begin
      Add(DocChecks, Unesc(Rest));
      SetLength(DocCheckOwners, Length(DocCheckOwners) + 1);
      DocCheckOwners[High(DocCheckOwners)] := Integer(High(DocUris));
    end;
  end;
  Output := TFileStream.Create(ParamStr(2), fmCreate);
  Sheet := TLandrixXmlXsltStylesheet.Create;
  PackageLib := nil;
  Transformer := nil;
  Source := nil;
  Target := nil;
  try
    Ok := False;
    LastRunOk := False;
    try
      Sheet.Xslt40 := CheckProfile = xppXPath40;
      for I := 0 to Integer(Length(StaticNames)) - 1 do
        Sheet.SetStaticParameterXPath(StaticNames[I], StaticExprs[I]);
      if Length(PackageFiles) > 0 then
      begin
        PackageLib := TLandrixXmlXsltPackageLibrary.Create;
        for I := 0 to Integer(Length(PackageFiles)) - 1 do
          PackageLib.AddPackageFile(LandrixXmlUtf8ToString(PackageFiles[I]));
        Sheet.Packages := PackageLib;
      end;
      Sheet.LoadFromFile(StylesheetFile);
      { the stylesheet keeps nothing of the library }
      PackageLib.Free;
      PackageLib := nil;
      if SourceFile <> '' then
      begin
        Source := TLandrixXmlXPathTree.Create;
        Source.LoadFromFile(SourceFile);
        { inline content: the base URI of the file that gives it }
        if SourceBase <> '' then
          Source.BaseUri := SourceBase;
      end;
      Transformer := TLandrixXmlXsltTransformer.Create(Sheet);
      Transformer.InitialTemplate := Template;
      Transformer.InitialMode := Mode;
      Transformer.InitialFunction := InitialFunction;
      for I := 0 to Integer(Length(Args)) - 1 do
        Transformer.AddFunctionArgumentXPath(Args[I]);
      for I := 0 to Integer(Length(TParamNames)) - 1 do
        Transformer.SetInitialTemplateParameterXPath(TParamNames[I], TParamExprs[I], TParamTunnels[I]);
      if HasSelection then
        Transformer.SetInitialMatchSelectionXPath(Selection);
      Transformer.BaseOutputUri := BaseOutput;
      Transformer.EnableAssertions := Assertions;
      Transformer.AllowEvaluate := not NoEvaluate;
      for I := 0 to Integer(Length(ParamNames)) - 1 do
        Transformer.SetParameterXPath(ParamNames[I], ParamExprs[I]);
      Ok := True;
    except
      on E: Exception do
        Put(ErrorLine(E));
    end;
    if Ok and (SerializeFile <> '') then
    begin
      Stream := nil;
      try
        try
          Stream := TFileStream.Create(SerializeFile, fmCreate);
          Transformer.Transform(Source, Stream);
          Put(U('serialized'));
          LastRunOk := True;
        finally
          Stream.Free;
        end;
      except
        on E: Exception do
        begin
          Put(ErrorLine(E));
          Ok := False;
        end;
      end;
    end;
    if Ok and ((Length(Checks) > 0) or (XmlFile <> '')) then
    begin
      Ok := False;
      LastRunOk := False;
      try
        Target := TLandrixXmlXPathTree.Create;
        Transformer.TransformToTree(Source, Target);
        Put(U('tree'));
        Ok := True;
        LastRunOk := True;
      except
        on E: Exception do
          Put(ErrorLine(E));
      end;
      if Ok and (XmlFile <> '') then
        WritePlainXml(Target, XmlFile, U('xml'), U('xml-'));
      if Ok and (Length(Checks) > 0) then
        RunChecks(Target, Checks, '', '');
    end;
    if Ok and (Length(RawChecks) > 0) then
    begin
      LastRunOk := False;
      Raw := nil;
      try
        try
          Raw := Transformer.TransformToRaw(Source);
          Put(U('raw'));
          LastRunOk := True;
        except
          on E: Exception do
            Put(ErrorLine(E));
        end;
        if Raw <> nil then
          RunRawChecks(Raw, RawChecks);
      finally
        Raw.Free;
      end;
    end;
    { the result documents of the last run }
    if LastRunOk then
      for I := 0 to Integer(Length(DocUris)) - 1 do
      begin
        Number := U(IntToStr(I + 1) + ' ');
        Doc := Transformer.FindResultDocument(DocUris[I]);
        if Doc = nil then
        begin
          Put(U('rdoc ') + Number + U('missing'));
          Continue;
        end;
        Put(U('rdoc ') + Number + U('found'));
        if DocSerialize[I] <> '' then
        begin
          Stream := nil;
          try
            try
              Stream := TFileStream.Create(LandrixXmlUtf8ToString(DocSerialize[I]), fmCreate);
              Doc.Serialize(Stream);
              Put(U('rserialized ') + Number);
            finally
              Stream.Free;
            end;
          except
            on E: Exception do
              Put(U('rerror ') + Number + ErrorLine(E));
          end;
        end;
        if DocXml[I] <> '' then
          WritePlainXml(Doc.Tree, LandrixXmlUtf8ToString(DocXml[I]), U('rxml ') + Number, U('rerror ') + Number);
        OneChecks := nil;
        for J := 0 to Integer(Length(DocChecks)) - 1 do
          if DocCheckOwners[J] = I then
            Add(OneChecks, DocChecks[J]);
        N := Integer(Length(OneChecks));
        if N > 0 then
          RunChecks(Doc.Tree, OneChecks, U('r'), Number);
      end;
  finally
    Target.Free;
    Transformer.Free;
    Source.Free;
    Sheet.Free;
    PackageLib.Free;
    Output.Free;
  end;
  { Delphi 6 and 7 do not finalize the variables of the program: cleared
    for the leak check (LandrixXmlLeakCheck) }
  NsPrefixes := nil; NsUris := nil; Lines := nil; PackageFiles := nil; ParamNames := nil; ParamExprs := nil; StaticNames := nil; StaticExprs := nil;
  Checks := nil; RawChecks := nil; DocUris := nil; DocSerialize := nil; DocXml := nil; DocChecks := nil;
  DocCheckOwners := nil; OneChecks := nil; StylesheetFile := ''; SourceFile := '';
  SerializeFile := ''; XmlFile := ''; Template := ''; Mode := ''; Head := ''; Rest := '';
  Name := ''; BaseOutput := ''; Number := ''; SourceBase := '';
  Args := nil; TParamNames := nil; TParamExprs := nil; TParamTunnels := nil; InitialFunction := '';
  Selection := '';
end.
