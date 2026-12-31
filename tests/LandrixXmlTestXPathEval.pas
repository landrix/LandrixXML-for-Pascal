{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Tests for the XPath evaluator: the cases in tests/data/xpath (expected
  results from Saxon HE, tools/gen-xpath-testdata.py) evaluated on the
  tree of each folder's document, plus variables and user functions. }

unit LandrixXmlTestXPathEval;

{$I LandrixXml.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlDecimal,
  LandrixXmlXsdTypes,
  LandrixXmlReader,
  LandrixXmlXPathTree,
  LandrixXmlXPath,
  LandrixXmlXPathEval,
  LandrixXmlTestFramework;

function U(const S: string): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(S);
end;

function DataFolder(const Name: string): string;
begin
  Result := IncludeTrailingPathDelimiter(RepositoryRoot) + 'tests' + PathDelim + 'data' + PathDelim + 'xpath' +
    PathDelim + Name + PathDelim;
end;

function FileBytes(const FileName: string): TLandrixXmlUtf8;
var
  Stream: TFileStream;
begin
  Result := '';
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, Integer(Stream.Size));
    if Length(Result) > 0 then
      Stream.ReadBuffer(Result[1], Length(Result));
  finally
    Stream.Free;
  end;
end;

{ The lines of a UTF-8 file, as UTF-8. }
function Lines(const FileName: string): TLandrixXmlUtf8Array;
var
  S: TLandrixXmlUtf8;
  I, Start: Integer;
begin
  Result := nil;
  S := FileBytes(FileName);
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = #10) then
    begin
      if (I > Start) or (I <= Length(S)) then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Copy(S, Start, I - Start);
        if (Length(Result[High(Result)]) > 0) and (Result[High(Result)][Length(Result[High(Result)])] = #13) then
          SetLength(Result[High(Result)], Length(Result[High(Result)]) - 1);
      end;
      Start := I + 1;
    end;
end;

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

function AfterSpace(const S: TLandrixXmlUtf8; out Head: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  P: Integer;
begin
  P := 1;
  while (P <= Length(S)) and (S[P] <> ' ') do
    Inc(P);
  Head := Copy(S, 1, P - 1);
  Result := Copy(S, P + 1, MaxInt);
end;

{ ours.txt of a folder: the cases where this library deliberately
  differs from Saxon (the specification instead), in the form of
  expected.txt ("# EXPRESSION", then the result lines); lines starting
  with ";" and empty lines are skipped. LoadOurs reads it into Exprs and Wants (both
  empty without the file) and fails a check on a result line before the
  first case, a case without a result and a case listed twice; the
  result: the number of cases. }
function LoadOurs(const Folder, Name: string; out Exprs, Wants: TLandrixXmlUtf8Array): Integer;
var
  Rows: TLandrixXmlUtf8Array;
  I, K: Integer;
begin
  Exprs := nil;
  Wants := nil;
  Rows := nil;
  Result := 0;
  if not FileExists(Folder + 'ours.txt') then
    Exit;
  Rows := Lines(Folder + 'ours.txt');
  for I := 0 to Integer(Length(Rows)) - 1 do
    if (Rows[I] = '') or (Copy(Rows[I], 1, 1) = ';') then
      Continue
    else if Copy(Rows[I], 1, 2) = '# ' then
    begin
      for K := 0 to Result - 1 do
        Check(Exprs[K] <> Copy(Rows[I], 3, MaxInt), Name + ': ours.txt lists ' +
          LandrixXmlUtf8ToString(Copy(Rows[I], 3, MaxInt)) + ' twice');
      Check((Result = 0) or (Wants[Result - 1] <> ''), Name + ': a result for every case of ours.txt');
      SetLength(Exprs, Result + 1);
      SetLength(Wants, Result + 1);
      Exprs[Result] := Copy(Rows[I], 3, MaxInt);
      Wants[Result] := '';
      Inc(Result);
    end
    else
    begin
      Check(Result > 0, Name + ': no result line before the first case of ours.txt');
      if Result > 0 then
        Wants[Result - 1] := Wants[Result - 1] + Rows[I] + #10;
    end;
  Check((Result = 0) or (Wants[Result - 1] <> ''), Name + ': a result for every case of ours.txt');
  Check(FileExists(Folder + 'ours.txt') = (Result > 0), Name + ': cases in ours.txt');
end;

{ the index of the parent of the namespace node Index in its tree }
function NamespaceParentOf(R: TLandrixXmlXPathResult; Index: Integer): Integer;
begin
  R.NamespaceParent(Index, Result);
end;

{ The cases of Folder (c.txt, d.xml) in Profile against the results in
  the file ExpectedName, which Source (Saxon, an oracle) computed; a
  case in the folder's ours.txt has the result given there, which must
  differ from Source's. The result: the number of cases of ours.txt
  checked. }
function RunCases(const Folder, Name, ExpectedName, Source: string; Profile: TLandrixXmlXPathProfile): Integer;
var
  Cases, Expected, OursExprs, OursWants: TLandrixXmlUtf8Array;
  OursUsed: array of Boolean;
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  R: TLandrixXmlXPathResult;
  Got, Want: TLandrixXmlUtf8;
  I, K, E, Count, Mismatches, Base, OursCount, O: Integer;
  Head, Rest, Prefix: TLandrixXmlUtf8;
  Report: string;
begin
  Cases := Lines(Folder + 'c.txt');
  Expected := Lines(Folder + ExpectedName);
  Result := 0;
  OursCount := LoadOurs(Folder, Name, OursExprs, OursWants);
  OursUsed := nil;
  SetLength(OursUsed, OursCount);
  for O := 0 to OursCount - 1 do
    OursUsed[O] := False;
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Context.Profile := Profile;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Mismatches := 0;
  Count := 0;
  Report := '';
  E := 0;
  try
    Tree.LoadFromFile(Folder + 'd.xml');
    for I := 0 to Integer(Length(Cases)) - 1 do
    begin
      Rest := AfterSpace(Cases[I], Head);
      if Head = 'ns' then
      begin
        Rest := AfterSpace(Rest, Prefix);
        Context.AddNamespace(Prefix, Rest);
      end
      { XPath 1.0 compatibility mode for the cases that follow }
      else if Head = 'compat' then
        Context.XPath10Compatible := Rest = 'on'
      { a text resource: the URI FILE has the bytes of the file FILE of
        the folder (the oracle resolves FILE against the folder) }
      else if Head = 'resource' then
        Evaluator.AddTextResource(Rest, FileBytes(Folder + LandrixXmlUtf8ToString(Rest)))
      else if Head = 'expr' then
      begin
        Inc(Count);
        Got := '';
        try
          Expr := TLandrixXmlXPathExpression.Create(Rest, Context);
          try
            R := Evaluator.Evaluate(Expr, 0);
            try
              for K := 0 to R.Count - 1 do
                if R.IsNamespaceNode(K) then
                  Got := Got + 'node ' + Esc(R.NamespaceParent(K, Base).LocationPathUtf8(NamespaceParentOf(R, K)) +
                    '/namespace::' + R.NamespacePrefixUtf8(K)) + #10
                else if R.Kind[K] = xikNode then
                  { also the trees the evaluator made (parse-xml) }
                  Got := Got + 'node ' + Esc(Evaluator.TreeOfNode(R.Node[K], Base).LocationPathUtf8(R.Node[K] - Base)) +
                    #10
                else if R.Kind[K] = xikFunction then
                  { the oracle writes no name for a function item }
                  Got := Got + 'function' + #10
                else if R.Kind[K] = xikMap then
                  Got := Got + 'map' + #10
                else if R.Kind[K] = xikArray then
                  Got := Got + 'array' + #10
                else
                  Got := Got + U(R.TypeName(K)) + ' ' + Esc(R.StringValueUtf8(K)) + #10;
            finally
              R.Free;
            end;
          finally
            Expr.Free;
          end;
        except
          on X: ELandrixXmlXPathError do
            Got := Got + U('error ' + X.XPathCode) + #10;
        end;
        { the expected lines of this case }
        { only empty lines before the first header (after a case the
          inner loop below already stops at the next one) }
        while (E < Length(Expected)) and (Copy(Expected[E], 1, 2) <> '# ') do
        begin
          Check(Expected[E] = '', Name + ': no result line outside a case');
          Inc(E);
        end;
        Want := '';
        Check(E < Length(Expected), Name + ': an expected result for every case');
        if E < Length(Expected) then
        begin
          Check(Copy(Expected[E], 3, MaxInt) = Rest, Name + ': cases and expected results in the same order');
          Inc(E);
          while (E < Length(Expected)) and (Copy(Expected[E], 1, 2) <> '# ') do
          begin
            if Expected[E] <> '' then
              Want := Want + Expected[E] + #10;
            Inc(E);
          end;
        end;
        for O := 0 to OursCount - 1 do
          if OursExprs[O] = Rest then
          begin
            Check(OursWants[O] <> Want, Name + ': ' + LandrixXmlUtf8ToString(Rest) + ' differs from ' + Source +
              ' (ours.txt)');
            Want := OursWants[O];
            if not OursUsed[O] then
              Inc(Result);
            OursUsed[O] := True;
          end;
        if Got <> Want then
        begin
          Inc(Mismatches);
          if Mismatches <= 10 then
            Report := Report + #10 + '  ' + LandrixXmlUtf8ToString(Rest) + #10 + '  ' + Source + ': ' +
              LandrixXmlUtf8ToString(Want) + '  got:   ' + LandrixXmlUtf8ToString(Got);
        end;
      end;
    end;
    Check(Count > 0, Name + ': cases present');
    for O := 0 to OursCount - 1 do
      Check(OursUsed[O], Name + ': ' + LandrixXmlUtf8ToString(OursExprs[O]) + ' of ours.txt is a case of c.txt');
    { no expected results without a case }
    while (E < Length(Expected)) and (Copy(Expected[E], 1, 2) <> '# ') do
      Inc(E);
    Check(E >= Length(Expected), Name + ': no surplus expected results');
    Check(Mismatches = 0, Name + ': ' + IntToStr(Mismatches) + ' of ' + IntToStr(Count) + ' cases differ from ' +
      Source + ':' + Report);
  finally
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ a folder of tests/data/xpath: the expected results come from Saxon }
function RunFolder(const Name: string): Integer;
begin
  Result := RunCases(DataFolder(Name), Name, 'expected.txt', 'saxon', xppXPath31);
end;

procedure TestSaxonCases;
var
  SR: TSearchRec;
  Names: TStringList;
  I, Checked, CheckedMaps, CheckedArrays, CheckedJson, CheckedSerialize, CheckedParams: Integer;
  CheckedAdaptive, CheckedSuppress, CheckedValues, CheckedCase, CheckedIetf, CheckedHof: Integer;
begin
  CheckedHof := 0;
  CheckedValues := 0;
  CheckedCase := 0;
  CheckedIetf := 0;
  CheckedMaps := 0;
  CheckedSerialize := 0;
  CheckedParams := 0;
  CheckedAdaptive := 0;
  CheckedSuppress := 0;
  CheckedArrays := 0;
  CheckedJson := 0;
  Names := TStringList.Create;
  try
    if FindFirst(DataFolder('') + '*', faDirectory, SR) = 0 then
    try
      repeat
        if ((SR.Attr and faDirectory) <> 0) and (SR.Name <> '.') and (SR.Name <> '..') and
          FileExists(DataFolder(SR.Name) + 'c.txt') then
          Names.Add(SR.Name);
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
    Names.Sort;
    Check(Names.Count > 0, 'XPath test folders present');
    Checked := 0;
    for I := 0 to Names.Count - 1 do
      if Names[I] = 'partialapply' then
        Checked := RunFolder(Names[I])
      else if Names[I] = 'maps' then
        CheckedMaps := RunFolder(Names[I])
      else if Names[I] = 'arrays' then
        CheckedArrays := RunFolder(Names[I])
      else if Names[I] = 'json' then
        CheckedJson := RunFolder(Names[I])
      else if Names[I] = 'serializejson' then
        CheckedSerialize := RunFolder(Names[I])
      else if Names[I] = 'serialize' then
        CheckedParams := RunFolder(Names[I])
      else if Names[I] = 'serializeadaptive' then
        CheckedAdaptive := RunFolder(Names[I])
      else if Names[I] = 'suppressindent' then
        CheckedSuppress := RunFolder(Names[I])
      else if Names[I] = 'exactvalues' then
        CheckedValues := RunFolder(Names[I])
      else if Names[I] = 'regexcase' then
        CheckedCase := RunFolder(Names[I])
      else if Names[I] = 'functions31' then
        CheckedIetf := RunFolder(Names[I])
      else if Names[I] = 'hof' then
        CheckedHof := RunFolder(Names[I])
      else
        RunFolder(Names[I]);
    { the deliberate differences from Saxon were checked (a missing
      ours.txt or c.txt would let a return to Saxon's result pass) }
    CheckEquals(2, Checked, 'partialapply: the cases of ours.txt checked (mark ' +
      'partial-application-focus)');
    CheckEquals(12, CheckedMaps, 'maps: the cases of ours.txt checked (marks map-key-zone, ' +
      'array-function-subtype, map-merge-option-code)');
    CheckEquals(6, CheckedArrays, 'arrays: the cases of ours.txt checked (marks sort-key-function, ' +
      'arith-atomized-array)');
    CheckEquals(44, CheckedJson, 'json: the cases of ours.txt checked (marks json-escape-supplementary, ' +
      'json-doc-encoding, unparsed-text-zero-bytes, xml-to-json-node-kind, xml-to-json-schema, ' +
      'xml-to-json-key-escapes, json-use-first-nested, json-to-xml-signature)');
    CheckEquals(71, CheckedSerialize, 'serializejson: the cases of ours.txt checked (marks ' +
      'serialize-map-empty, serialize-map-codes, serialize-map-indent, json-mapped-encoding, ' +
      'json-encoding-check, serialize-map-html-version, serialize-params-schema; the json layout ' +
      'with indent)');
    CheckEquals(2, CheckedParams, 'serialize: the cases of ours.txt checked (mark serialize-params-schema)');
    CheckEquals(16, CheckedAdaptive, 'serializeadaptive: the cases of ours.txt checked (marks ' +
      'serialize-map-empty, adaptive-attribute, adaptive-normalization, adaptive-byte-order-mark, ' +
      'serialize-item-separator-absent)');
    CheckEquals(4, CheckedSuppress, 'suppressindent: the cases of ours.txt checked (marks ' +
      'suppress-indentation-xhtml, suppress-indentation-comment)');
    CheckEquals(24, CheckedValues, 'exactvalues: the cases of ours.txt checked (marks double-to-integer, ' +
      'float-rounding, seconds-component)');
    CheckEquals(12, CheckedCase, 'regexcase: the cases of ours.txt checked (mark regex-class-case)');
    CheckEquals(9, CheckedIetf, 'functions31: the cases of ours.txt checked (marks ietf-date-fraction, ' +
      'ietf-date-year-zero)');
    CheckEquals(8, CheckedHof, 'hof: the cases of ours.txt checked (marks sort-key-function, ' +
      'function-lookup-arity, function-lookup-current, function-lookup-focus, function-item-argument, ' +
      'untyped-numeric-argument)');
  finally
    Names.Free;
  end;
end;

{ tests/data/xpath-oracle/durations and dates: generated cases with the
  results of independent oracles (tools/gen-duration-testdata.py,
  tools/gen-date-testdata.py) for both profiles; the dates have one
  expected.txt, as the profiles do not differ there. }
procedure TestOracleCases;
var
  Folder: string;
begin
  Folder := IncludeTrailingPathDelimiter(RepositoryRoot) + 'tests' + PathDelim + 'data' + PathDelim +
    'xpath-oracle' + PathDelim + 'durations' + PathDelim;
  RunCases(Folder, 'durations', 'expected.txt', 'oracle', xppXPath20);
  RunCases(Folder, 'durations (Saxon)', 'expected-saxon.txt', 'oracle', xppXPath31);
  Folder := IncludeTrailingPathDelimiter(RepositoryRoot) + 'tests' + PathDelim + 'data' + PathDelim +
    'xpath-oracle' + PathDelim + 'dates' + PathDelim;
  RunCases(Folder, 'dates', 'expected.txt', 'oracle', xppXPath20);
  RunCases(Folder, 'dates (Saxon profile)', 'expected.txt', 'oracle', xppXPath31);
end;

{ variables declared on the static context as EQNames (Q, the namespace
  URI in braces, the local name), found by an EQName or a prefixed name
  in the Saxon profile }
procedure TestEQNameVariables;
var
  Context: TLandrixXmlXPathStaticContext;
  X, Y, Z: Integer;

  function Compiles(const Text: string): Boolean;
  var
    Expr: TLandrixXmlXPathExpression;
  begin
    Result := True;
    Expr := nil;
    try
      try
        Expr := TLandrixXmlXPathExpression.Create(U(Text), Context);
      except
        on ELandrixXmlXPathError do
          Result := False;
      end;
    finally
      Expr.Free;
    end;
  end;

begin
  Context := TLandrixXmlXPathStaticContext.Create;
  try
    Context.Profile := xppXPath31;
    Context.AddNamespace(U('v'), U('urn:v'));
    X := Context.DeclareVariable(U('Q{urn:v}x'));
    Y := Context.DeclareVariable(U('Q{}y'));
    Z := Context.DeclareVariable(U('v:z'));
    CheckEquals(X, Context.FindVariable(U('urn:v'), U('x')), 'an EQName in a namespace');
    CheckEquals(Y, Context.FindVariable(U(''), U('y')), 'an EQName in no namespace');
    CheckEquals(Z, Context.FindVariable(U('urn:v'), U('z')), 'a prefixed name');
    Check(Compiles('$Q{urn:v}x + $v:x + $y + $Q{}y + $Q{urn:v}z'), 'the variables by EQName and prefix');
    Check(not Compiles('$Q{urn:w}x'), 'another namespace: XPST0008');
    { the URI of a declared EQName is read as the lexer reads it: white space
      collapsed }
    Context.DeclareVariable(U('Q{  urn:w  }s'));
    Check(Compiles('$Q{urn:w}s + $Q{ urn:w }s'), 'a declared URI with white space');
    CheckEquals(Context.DeclareVariable(U('Q{urn:w}s')), Context.DeclareVariable(U('Q{ urn:w }s')),
      'the same EQName with other white space: one slot');
  finally
    Context.Free;
  end;
end;

{ SetVariable and its forms: values by name, for expressions compiled
  before and after more variables are declared. }
procedure TestNamedVariables;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator, Other: TLandrixXmlXPathEvaluator;
  First, Expr: TLandrixXmlXPathExpression;
  Value: TLandrixXmlXPathResult;

  function Eval(const Text: string): string;
  begin
    try
      Expr := TLandrixXmlXPathExpression.Create(U(Text), Context);
      Result := Evaluator.EvaluateString(Expr, 0);
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
    FreeAndNil(Expr);
  end;

  procedure CheckRefused(Ctx: TLandrixXmlXPathStaticContext; const Name: string; Node: Integer; Res:
    TLandrixXmlXPathResult; const What: string);
  begin
    try
      if Res <> nil then
        Evaluator.SetVariableResult(Ctx, U(Name), Res)
      else
        Evaluator.SetVariableNode(Ctx, U(Name), Node);
      FailNotRaised(What);
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecInvalidArgument), Ord(E.Code), What);
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Other := TLandrixXmlXPathEvaluator.Create(Tree);
  First := nil;
  Expr := nil;
  Value := nil;
  try
    Tree.LoadFromUtf8(U('<r><a n="x">2</a><a n="y">3</a></r>'));
    Context.AddNamespace(U('p'), U('urn:p'));
    CheckEquals(-1, Context.VariableSlot(U('n')), 'no slot yet');
    Context.DeclareVariable(U('n'));
    { with a variable of its own, whose slot follows that of $n }
    First := TLandrixXmlXPathExpression.Create(U('for $i in //a[@n = $n] return string($i)'), Context);
    Evaluator.SetVariable(Context, U('n'), 'x');
    CheckEqualsStr('2', Evaluator.EvaluateString(First, 0), 'the first value');
    Evaluator.SetVariableUtf8(Context, U('n'), U('y'));
    CheckEqualsStr('3', Evaluator.EvaluateString(First, 0), 'another value');
    Context.DeclareVariable(U('Q{urn:p}m'));
    Evaluator.SetVariableW(Context, U('Q{ urn:p }m'), LandrixXmlUtf8ToWide(U('w')));
    CheckEqualsStr('yw', Eval('concat($n, $p:m)'), 'a second variable, the first keeps its value');
    CheckEqualsStr('3', Evaluator.EvaluateString(First, 0), 'an expression compiled before');
    CheckEqualsStr('yw', Eval('concat($n, $p:m)'), 'its own variable has not changed $p:m');
    CheckEqualsStr('true', Eval('$n instance of xs:string'), 'an xs:string');
    { nodes and other results }
    Evaluator.SetVariableNode(Context, U('n'), Tree.DocumentElement);
    CheckEqualsStr('2 3', Eval('$n/a/string()'), 'a node');
    Expr := TLandrixXmlXPathExpression.Create(U('(xs:date("2027-01-01"), 7)'), Context);
    Value := Other.Evaluate(Expr, 0);
    FreeAndNil(Expr);
    Evaluator.SetVariableResult(Context, U('n'), Value);
    FreeAndNil(Value);
    CheckEqualsStr('2027-01-02 8', Eval('$n[1] + xs:dayTimeDuration("P1D"), $n[2] + 1'),
      'atomic values of another evaluator, freed');
    Expr := TLandrixXmlXPathExpression.Create(U('//a'), Context);
    Value := Evaluator.Evaluate(Expr, 0);
    Evaluator.SetVariableResult(Context, U('n'), Value);
    FreeAndNil(Expr);
    CheckEqualsStr('2', Eval('count($n)'), 'the nodes of a result');
    FreeAndNil(Value);
    Expr := TLandrixXmlXPathExpression.Create(U('//a'), Context);
    Value := Other.Evaluate(Expr, 0);
    FreeAndNil(Expr);
    CheckRefused(Context, 'n', 0, Value, 'nodes of another evaluator');
    CheckRefused(Context, 'n', 999, nil, 'no such node');
    CheckRefused(Context, 'n', -1, nil, 'not a node');
    CheckRefused(Context, 'q', 0, nil, 'a name that is not declared');
    CheckRefused(nil, 'n', 0, nil, 'no context');
    { declared, but without a value }
    Context.DeclareVariable(U('late'));
    CheckEqualsStr('error XPDY0002', Eval('$late'), 'no value');
  finally
    Value.Free;
    Expr.Free;
    First.Free;
    Other.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ An evaluator without a tree }
procedure TestNoDocument;
var
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;

  function Eval(const Text: string): string;
  var
    Expr: TLandrixXmlXPathExpression;
  begin
    Expr := nil;
    try
      try
        Expr := TLandrixXmlXPathExpression.Create(U(Text), Context);
        Result := Evaluator.EvaluateString(Expr, -1);
      except
        on E: ELandrixXmlXPathError do
          Result := 'error ' + E.XPathCode;
      end;
    finally
      Expr.Free;
    end;
  end;

begin
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(nil);
  try
    Context.Profile := xppXPath31;
    CheckEqualsStr('3', Eval('1 + 2'), 'no document needed');
    CheckEqualsStr('1', Eval('parse-xml(''<a x="1">t<b/></a>'')/a/@x/string()'), 'a tree of the expression');
    CheckEqualsStr('error XPDY0002', Eval('/a'), 'no context item');
  finally
    Evaluator.Free;
    Context.Free;
  end;
end;

{ An untyped value compared with a list of numbers is converted once,
  integers are compared as they are }
procedure TestNumberLists;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  P: TLandrixXmlXPathProfile;

  function Eval(const Text: string): string;
  var
    Expr: TLandrixXmlXPathExpression;
  begin
    Expr := nil;
    try
      try
        Expr := TLandrixXmlXPathExpression.Create(U(Text), Context);
        Result := Evaluator.EvaluateString(Expr, 0);
      except
        on E: ELandrixXmlXPathError do
          Result := 'error ' + E.XPathCode;
      end;
    finally
      Expr.Free;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  try
    Tree.LoadFromUtf8(U('<r><l n="5"/><l n="05.0"/><l n="7"/><k n="x"/></r>'));
    for P := Low(P) to High(P) do
    begin
      Context.Profile := P;
      CheckEqualsStr('2', Eval('count(//l[@n = (1, 5, 9)])'), 'untyped = integers');
      CheckEqualsStr('2', Eval('count(//l[(1, 5.0, 9e0) = @n])'), 'numbers of all types = untyped');
      CheckEqualsStr('1', Eval('count(//l[@n > (6, 8)])'), 'greater than');
      CheckEqualsStr('error FORG0001', Eval('//k/@n = (1, 2)'), 'no number');
      CheckEqualsStr('false', Eval('//k/@n = ()'), 'nothing to compare with');
      CheckEqualsStr('false true true', Eval('9223372036854775807 lt -9223372036854775807, ' +
        '-5 lt 3, 9223372036854775808 gt 9223372036854775807'), 'the ends of the range');
    end;
  finally
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ Variables bound by value and lazily, globals and frames, user functions
  with typed parameters. }
procedure TestVariables;
var
  Tree: TLandrixXmlXPathTree;
  Context, FnContext: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  G, L, P: Integer;
  GlobalExpr, LetExpr, Expr, Body: TLandrixXmlXPathExpression;
  Def: TLandrixXmlXPathFunctionDef;
  Functions: TList;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  FnContext := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Functions := TList.Create;
  Def := TLandrixXmlXPathFunctionDef.Create;
  GlobalExpr := nil;
  LetExpr := nil;
  Expr := nil;
  Body := nil;
  try
    Tree.LoadFromUtf8(U('<r><a>2</a><a>3</a></r>'));
    G := Context.DeclareVariable(U('total'));
    L := Context.DeclareVariable(U('first'));
    { the function's context: the same globals first, then its parameter }
    FnContext.DeclareVariable(U('total'));
    P := FnContext.DeclareVariable(U('x'));
    FnContext.DeclareFunction(U('urn:f'), U('twice'), 1);
    Context.AddNamespace(U('f'), U('urn:f'));
    Context.DeclareFunction(U('urn:f'), U('twice'), 1);
    Body := TLandrixXmlXPathExpression.Create(U('$x * 2 + $total'), FnContext);
    SetLength(Def.ParamSlots, 1);
    SetLength(Def.ParamTypes, 1);
    Def.ParamSlots[0] := P;
    Def.ParamTypes[0].Declared := True;
    Def.ParamTypes[0].Kind := xtkAtomic;
    Def.ParamTypes[0].AtomicType := xikDecimal;
    Def.ParamTypes[0].Occurrence := xocOne;
    Def.Body := Body;
    Def.FrameSize := FnContext.VariableCount;
    Def.Name := 'f:twice';
    Functions.Add(Def);
    Evaluator.Functions := Functions;
    GlobalExpr := TLandrixXmlXPathExpression.Create(U('sum(//a)'), Context);
    LetExpr := TLandrixXmlXPathExpression.Create(U('for $i in a[1] return $i'), Context);
    Evaluator.SetGlobalCount(1);
    Evaluator.SetFrameSize(Context.VariableCount);
    Evaluator.BindLazy(G, GlobalExpr, 0);
    Evaluator.BindLazy(L, LetExpr, Tree.DocumentElement);
    Expr := TLandrixXmlXPathExpression.Create(U('f:twice($first) = 9 and $total = 5'), Context);
    Check(Evaluator.EvaluateBoolean(Expr, Tree.DocumentElement), 'user function with a global and a lazy let');
    Expr.Free;
    Expr := TLandrixXmlXPathExpression.Create(U('f:twice(1.5)'), Context);
    CheckEqualsUtf8(U('8'), Evaluator.EvaluateStringUtf8(Expr, Tree.DocumentElement), 'decimal argument plus a double global');
    Expr.Free;
    Expr := TLandrixXmlXPathExpression.Create(U('f:twice(''a'')'), Context);
    try
      Evaluator.EvaluateStringUtf8(Expr, Tree.DocumentElement);
      FailNotRaised('XPTY0004 for a string argument');
    except
      on X: ELandrixXmlXPathError do
        CheckEqualsStr('XPTY0004', X.XPathCode, 'string for an xs:decimal parameter');
    end;
  finally
    Expr.Free;
    LetExpr.Free;
    GlobalExpr.Free;
    Body.Free;
    Def.Free;
    Functions.Free;
    Evaluator.Free;
    FnContext.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ MaxStackBytes: a recursive user function f:down($n) (n levels) against
  the stack budget; 0 turns it off, the count limit MaxDepth stays. }
procedure TestStackBudget;
var
  Tree: TLandrixXmlXPathTree;
  Context, FnContext: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Body, Lazy, LazyOr: TLandrixXmlXPathExpression;
  Def: TLandrixXmlXPathFunctionDef;
  Functions: TList;
  P, G, H: Integer;
  Down: TLandrixXmlXPathSequence;
  RefExpr: TLandrixXmlXPathExpression;

  function Run(const Text: string): string;
  var
    Expr: TLandrixXmlXPathExpression;
  begin
    Expr := TLandrixXmlXPathExpression.Create(U(Text), Context);
    try
      try
        Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0));
      except
        on E: ELandrixXmlXPathError do
          Result := E.XPathCode + ' ' + IntToStr(Ord(E.Code));
      end;
    finally
      Expr.Free;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  FnContext := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Functions := TList.Create;
  Def := TLandrixXmlXPathFunctionDef.Create;
  Body := nil;
  Lazy := nil;
  LazyOr := nil;
  try
    Tree.LoadFromUtf8(U('<r/>'));
    { slots 0 and 1 stay free for the globals $g and $h below }
    FnContext.DeclareVariable(U('unused'));
    FnContext.DeclareVariable(U('unused2'));
    P := FnContext.DeclareVariable(U('n'));
    FnContext.AddNamespace(U('f'), U('urn:f'));
    FnContext.DeclareFunction(U('urn:f'), U('down'), 1);
    Context.AddNamespace(U('f'), U('urn:f'));
    Context.DeclareFunction(U('urn:f'), U('down'), 1);
    Body := TLandrixXmlXPathExpression.Create(U('if ($n le 0) then 0 else f:down($n - 1) + 1'), FnContext);
    SetLength(Def.ParamSlots, 1);
    SetLength(Def.ParamTypes, 1);
    Def.ParamSlots[0] := P;
    Def.ParamTypes[0].Declared := True;
    Def.ParamTypes[0].Kind := xtkAtomic;
    Def.ParamTypes[0].AtomicType := xikInteger;
    Def.ParamTypes[0].Occurrence := xocOne;
    Def.Body := Body;
    Def.FrameSize := FnContext.VariableCount;
    Def.Name := 'f:down';
    Functions.Add(Def);
    Evaluator.Functions := Functions;
    CheckEquals(LandrixXmlDefaultMaxStackBytes, Evaluator.MaxStackBytes, 'the default budget');
{$IFDEF MSWINDOWS}
    { 3/4 of the stack of the test program (Delphi and FPC: 1 MB or more) }
    Check(LandrixXmlDefaultMaxStackBytes >= 768 * 1024, 'the budget from the program''s stack size');
{$ELSE}
    CheckEquals(0, LandrixXmlDefaultMaxStackBytes, 'no budget');
{$ENDIF}
    CheckEqualsStr('100', Run('f:down(100)'), '100 levels within the default budget');
    Evaluator.MaxDepth := 100000;
    Evaluator.MaxStackBytes := 16384;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run('f:down(100000)'), 'beyond 16 KB of stack');
    { the budget counts from the start of each evaluation (64 KB: the
      whole evaluation, not only the function calls, with the larger
      frames of checked builds) }
    Evaluator.MaxStackBytes := 65536;
    CheckEqualsStr('3', Run('f:down(3)'), 'the next evaluation starts again');
    Evaluator.MaxStackBytes := 1;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run('f:down(3)'), 'a budget of one byte');
    Evaluator.MaxStackBytes := 0;
    CheckEqualsStr('3', Run('f:down(3)'), 'no budget');
{$IFDEF MSWINDOWS}
    { the default budget alone stops a recursion that MaxDepth lets run
      (without it the stack would overflow) }
    Evaluator.MaxStackBytes := LandrixXmlDefaultMaxStackBytes;
    Evaluator.MaxDepth := MaxInt;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run('f:down(100000000)'), 'the default budget');
    Evaluator.MaxStackBytes := 0;
{$ENDIF}
    Evaluator.MaxDepth := 10;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run('f:down(20)'), 'MaxDepth still counts');
    { a lazy variable that hits MaxDepth keeps no error: read again with
      a higher limit, it has its value }
    G := Context.DeclareVariable(U('g'));
    Evaluator.SetGlobalCount(Context.VariableCount);
    Lazy := TLandrixXmlXPathExpression.Create(U('f:down(20)'), Context);
    Evaluator.BindLazy(G, Lazy, 0);
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run('$g'), 'the lazy variable at MaxDepth 10');
    Evaluator.MaxDepth := 100;
    CheckEqualsStr('20', Run('$g'), 'the lazy variable evaluated again');
    { a limit in the left operand of "or" is raised at once, not replaced
      by the error of the right operand (which the variable would keep) }
    H := Context.DeclareVariable(U('h'));
    Evaluator.SetGlobalCount(Context.VariableCount);
    LazyOr := TLandrixXmlXPathExpression.Create(U('f:down(20) or error()'), Context);
    Evaluator.BindLazy(H, LazyOr, 0);
    Evaluator.MaxDepth := 10;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run('$h'), 'or: the limit of the left operand');
    Evaluator.MaxDepth := 100;
    CheckEqualsStr('true', Run('string($h)'), 'or: evaluated again after the limit');
    { a dynamic call of the user function counts as a static one }
    Context.Profile := xppXPath31;
    CheckEqualsStr('20', Run('f:down#1(20)'), 'a dynamic call within MaxDepth');
    Evaluator.MaxDepth := 10;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run('f:down#1(20)'), 'a dynamic call beyond MaxDepth');
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run('let $f := f:down#1 return $f(9) + $f(20)'),
      'the second dynamic call beyond MaxDepth');
    Evaluator.MaxDepth := 100000;
    Evaluator.MaxStackBytes := 16384;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run('f:down#1(100000)'),
      'a dynamic call beyond 16 KB of stack');
    { an inline function applied to itself: each call counts as a level }
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)),
      Run('let $f := function($f, $k) { if ($k = 0) then 0 else $f($f, $k - 1) } return $f($f, 100000)'),
      'an inline function applied to itself beyond 16 KB of stack');
{$IFDEF MSWINDOWS}
    Evaluator.MaxStackBytes := LandrixXmlDefaultMaxStackBytes;
    Evaluator.MaxDepth := MaxInt;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)),
      Run('let $f := function($f, $k) { if ($k = 0) then 0 else $f($f, $k - 1) } return $f($f, 100000)'),
      'an inline function applied to itself: the default budget');
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)),
      Run('let $f := function($f, $k) { if ($k = 0) then 0 else f:down#1(1) + $f($f, $k - 1) } ' +
      'return $f($f, 100000)'), 'an inline function and a user function: the default budget');
{$ENDIF}
    Evaluator.MaxStackBytes := 0;
    Evaluator.MaxDepth := 100;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)),
      Run('let $f := function($f, $k) { if ($k = 0) then 0 else $f($f, $k - 1) } return $f($f, 200)'),
      'an inline function applied to itself beyond MaxDepth');
    CheckEqualsStr('50',
      Run('let $f := function($f, $k) { if ($k = 0) then 0 else $f($f, $k - 1) + 1 } return $f($f, 50)'),
      'an inline function applied to itself within the limits');
    Evaluator.MaxDepth := 100000;
    Evaluator.MaxStackBytes := 16384;
    Evaluator.MaxStackBytes := 0;
    Evaluator.MaxDepth := 100;
    CheckEqualsStr('3', Run('f:down#1(3)'), 'a dynamic call after the limits');
    { an item of a definition that was freed and replaced (perhaps at the
      same address, with no parameter): FOER0000, never the new one }
    { in the global $g (a new global would take the slot of $n) }
    RefExpr := TLandrixXmlXPathExpression.Create(U('f:down#1'), Context);
    try
      Down := Evaluator.EvaluateSequence(RefExpr, 0);
    finally
      RefExpr.Free;
    end;
    Evaluator.BindValue(G, Down);
    CheckEqualsStr('4', Run('$g(4)'), 'the item of the definition');
    { the same definition with its parameters taken away: no access past
      them }
    SetLength(Def.ParamSlots, 0);
    SetLength(Def.ParamTypes, 0);
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecXPath)), Run('$g(4)'), 'a definition without the parameter');
    { the only definition }
    Functions.Delete(0);
    Def.Free;
    Def := TLandrixXmlXPathFunctionDef.Create;
    Def.Body := Body;
    Def.FrameSize := FnContext.VariableCount;
    Def.Name := 'f:other';
    Functions.Add(Def);
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecXPath)), Run('$g(4)'), 'a freed and replaced definition');
    Evaluator.BindValue(G, LandrixXmlXPathEmpty);
  finally
    LazyOr.Free;
    Lazy.Free;
    Body.Free;
    Def.Free;
    Functions.Free;
    Evaluator.Free;
    FnContext.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ The kind tests of sequence types on a parameter: f:id($x) with $x of
  the declared type, called with an argument; XPTY0004 if it does not
  match. }
procedure TestSequenceTypeMatching;
var
  Tree: TLandrixXmlXPathTree;
  Context, FnContext: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Body: TLandrixXmlXPathExpression;
  Def: TLandrixXmlXPathFunctionDef;
  Functions: TList;

  procedure CheckMatch(const TypeText, Arg: string; Matches: Boolean);
  var
    Expr: TLandrixXmlXPathExpression;
    Ok: Boolean;
    Msg: string;
  begin
    Def.ParamTypes[0] := LandrixXmlXPathParseSequenceType(U(TypeText), FnContext);
    Expr := TLandrixXmlXPathExpression.Create(U('count(f:id(' + Arg + '))'), Context);
    try
      Ok := False;
      Msg := '';
      try
        Evaluator.EvaluateStringUtf8(Expr, 0);
        Ok := True;
      except
        on X: ELandrixXmlXPathError do
        begin
          Msg := X.Message;
          CheckEqualsStr('XPTY0004', X.XPathCode, TypeText + ' for ' + Arg + ': ' + Msg);
        end;
      end;
      CheckEquals(Ord(Matches), Ord(Ok), TypeText + ' for ' + Arg + ' ' + Msg);
    finally
      Expr.Free;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  FnContext := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Functions := TList.Create;
  Def := TLandrixXmlXPathFunctionDef.Create;
  Body := nil;
  try
    Tree.LoadFromUtf8(U('<r xmlns:p="urn:p"><a k="1" p:k="2">t<!--c--><?pi x?></a><p:b/></r>'));
    FnContext.AddNamespace(U('p'), U('urn:p'));
    SetLength(Def.ParamSlots, 1);
    SetLength(Def.ParamTypes, 1);
    Def.ParamSlots[0] := FnContext.DeclareVariable(U('x'));
    Body := TLandrixXmlXPathExpression.Create(U('$x'), FnContext);
    Def.Body := Body;
    Def.FrameSize := FnContext.VariableCount;
    Def.Name := 'f:id';
    Functions.Add(Def);
    Context.AddNamespace(U('f'), U('urn:f'));
    Context.DeclareFunction(U('urn:f'), U('id'), 1);
    Evaluator.Functions := Functions;
    Evaluator.SetFrameSize(Context.VariableCount);
    CheckMatch('node()', '/r/a/@k', True);
    CheckMatch('xs:gYear', 'xs:gYear(''2024'')', True);
    CheckMatch('xs:gYear', 'xs:untypedAtomic(''2024'')', True);
    CheckMatch('xs:gYear', 'xs:gMonth(''--01'')', False);
    CheckMatch('xs:gYear', '''2024''', False);
    CheckMatch('xs:gMonthDay*', '(xs:gMonthDay(''--02-29''), xs:gMonthDay(''--03-01''))', True);
    CheckMatch('xs:float', 'xs:float(1)', True);
    CheckMatch('xs:float', '1.5', True);
    CheckMatch('xs:float', 'xs:double(1)', False);
    CheckMatch('xs:QName', 'xs:QName(''xml:lang'')', True);
    CheckMatch('xs:QName', 'xs:untypedAtomic(''a'')', False);
    CheckMatch('xs:QName', '''xml:lang''', False);
    CheckMatch('element()', '/r/a', True);
    CheckMatch('element()', '/r/a/text()', False);
    CheckMatch('element()', '/r/a/@k', False);
    CheckMatch('element(a)', '/r/a', True);
    CheckMatch('element(a)', '/r/*[2]', False);
    CheckMatch('element(p:b)', '/r/*[2]', True);
    CheckMatch('element(b)', '/r/*[2]', False);
    CheckMatch('element(*, xs:untyped)', '/r/a', True);
    CheckMatch('element(*, xs:anyType)', '/r/a', True);
    CheckMatch('element(a, xs:string)', '/r/a', False);
    CheckMatch('element(a, xs:untypedAtomic)', '/r/a', False);
    CheckMatch('attribute()', '/r/a/@k', True);
    CheckMatch('attribute()', '/r/a', False);
    CheckMatch('attribute(k)', '/r/a/@k', True);
    CheckMatch('attribute(p:k)', '/r/a/@*[2]', True);
    CheckMatch('attribute(k)', '/r/a/@*[2]', False);
    CheckMatch('attribute(*, xs:untypedAtomic)', '/r/a/@k', True);
    CheckMatch('attribute(*, xs:anyAtomicType)', '/r/a/@k', True);
    CheckMatch('attribute(*, xs:anySimpleType)', '/r/a/@k', True);
    CheckMatch('attribute(*, xs:anyType)', '/r/a/@k', True);
    CheckMatch('attribute(*, xs:untyped)', '/r/a/@k', False);
    CheckMatch('attribute(*, xs:string)', '/r/a/@k', False);
    CheckMatch('text()', '/r/a/text()', True);
    CheckMatch('text()', '/r/a/comment()', False);
    CheckMatch('comment()', '/r/a/comment()', True);
    CheckMatch('processing-instruction()', '/r/a/processing-instruction()', True);
    CheckMatch('processing-instruction(pi)', '/r/a/processing-instruction()', True);
    CheckMatch('processing-instruction(''pi'')', '/r/a/processing-instruction()', True);
    CheckMatch('processing-instruction(other)', '/r/a/processing-instruction()', False);
    CheckMatch('document-node()', '/', True);
    CheckMatch('document-node()', '/r', False);
    CheckMatch('document-node(element(r))', '/', True);
    CheckMatch('document-node(element())', '/', True);
    CheckMatch('document-node(element(a))', '/', False);
    CheckMatch('document-node(element(r, xs:untyped))', '/', True);
    CheckMatch('node()*', '/r/a/node()', True);
    CheckMatch('element()', '/r/*', False);
    CheckMatch('element()+', '()', False);
    CheckMatch('element()?', '()', True);
    CheckMatch('empty-sequence()', '()', True);
    CheckMatch('empty-sequence()', '/r', False);
    CheckMatch('empty-sequence()', '1', False);
    CheckMatch('element()', '1', False);
  finally
    Body.Free;
    Def.Free;
    Functions.Free;
    Evaluator.Free;
    FnContext.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ Results must not share storage with variables: a union, min() and
  max() once changed the value of the variable they read. }
procedure TestNoAliasing;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  V, W, I: Integer;
  Bound, Data, Expr: TLandrixXmlXPathExpression;

  function RunU(const S: TLandrixXmlUtf8): string;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(S, Context);
    Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0));
  end;

  function Run(const S: string): string;
  begin
    Result := RunU(U(S));
  end;

  { a Cyrillic letter U+04xx as UTF-8 bytes }
  function Cyr(Second: Byte): TLandrixXmlUtf8;
  begin
    Result := '';
    SetLength(Result, 2);
    Result[1] := AnsiChar($D0);
    Result[2] := AnsiChar(Second);
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Bound := nil;
  Data := nil;
  Expr := nil;
  try
    Tree.LoadFromUtf8(U('<r><a>2</a><a>3</a></r>'));
    V := Context.DeclareVariable(U('v'));
    W := Context.DeclareVariable(U('w'));
    Bound := TLandrixXmlXPathExpression.Create(U('//a'), Context);
    Data := TLandrixXmlXPathExpression.Create(U('data(//a)'), Context);
    Evaluator.SetFrameSize(Context.VariableCount);
    Evaluator.BindLazy(V, Bound, 0);
    Evaluator.BindLazy(W, Data, 0);
    for I := 1 to 2 do
    begin
      CheckEqualsStr('3', Run('count($v | /r)'), 'union, round ' + IntToStr(I));
      CheckEqualsStr('2 3', Run('$v'), 'the variable after the union, round ' + IntToStr(I));
      CheckEqualsStr('2', Run('min($w)'), 'min, round ' + IntToStr(I));
      CheckEqualsStr('3', Run('max($w)'), 'max, round ' + IntToStr(I));
      CheckEqualsStr('true', Run('$w = ''3'''), 'the variable stays untypedAtomic, round ' + IntToStr(I));
    end;
    { the regex cache keys by UTF-8 bytes (U+0416 and U+0428 share one
      byte and are no ANSI characters) }
    CheckEqualsStr('true', RunU(U('matches(''') + Cyr($96) + U(''', ''[') + Cyr($96) + U(']'')')),
      'first pattern');
    CheckEqualsStr('false', RunU(U('matches(''') + Cyr($96) + U(''', ''[') + Cyr($A8) + U(']'')')),
      'second pattern, differing only in a non-ANSI letter');
  finally
    Expr.Free;
    Data.Free;
    Bound.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ The values kept for context-free subexpressions, and "//" evaluated as
  descendant: positional predicates keep their meaning, the focus,
  current() and rebound globals are not kept. }
{ The URI of a file name: ASCII characters a path may not contain are
  percent-encoded, the other characters stay. }
procedure TestFileUriNames;
var
  Utf8, Uri, Tail: TLandrixXmlUtf8;
  Name: string;
begin
  Uri := LandrixXmlFileUri('a b#c[1].xml');
  Tail := U('a%20b%23c%5B1%5D.xml');
  Check(Copy(Uri, 1, 6) = 'file:/', 'a file URI');
  CheckEqualsUtf8(Tail, Copy(Uri, Length(Uri) - Length(Tail) + 1, MaxInt), 'ASCII characters are percent-encoded');
  { u with diaeresis, sharp s }
  Utf8 := U('M') + Utf8Bytes([$C3, $BC]) + U('ller Stra') + Utf8Bytes([$C3, $9F]) + U('e.xml');
  Name := LandrixXmlUtf8ToString(Utf8);
  { only where the strings of this platform can hold the name }
  if LandrixXmlStringToUtf8(Name) = Utf8 then
  begin
    Uri := LandrixXmlFileUri(Name);
    Tail := U('M') + Utf8Bytes([$C3, $BC]) + U('ller%20Stra') + Utf8Bytes([$C3, $9F]) + U('e.xml');
    CheckEqualsUtf8(Tail, Copy(Uri, Length(Uri) - Length(Tail) + 1, MaxInt), 'other characters stay as they are');
  end;
  { no-break spaces and a narrow one: no characters of a URI, so
    percent-encoded }
  Utf8 := U('A') + Utf8Bytes([$C2, $A0, $C2, $A0]) + U('1') + Utf8Bytes([$E2, $80, $AF]) + U('.xml');
  Name := LandrixXmlUtf8ToString(Utf8);
  if LandrixXmlStringToUtf8(Name) = Utf8 then
  begin
    Uri := LandrixXmlFileUri(Name);
    Tail := U('A%C2%A0%C2%A01%E2%80%AF.xml');
    CheckEqualsUtf8(Tail, Copy(Uri, Length(Uri) - Length(Tail) + 1, MaxInt), 'spaces outside ASCII');
  end;
end;

procedure TestKeptValues;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  N, B, A: Integer;
  Expr, One, Two: TLandrixXmlXPathExpression;
  S: TLandrixXmlXPathSequence;

  function Run(const S: string; Node: Integer): string;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(S), Context);
    Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, Node));
  end;

  function Again(Node: Integer): string;
  begin
    Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, Node));
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Expr := nil;
  One := nil;
  S := LandrixXmlXPathEmpty;
  Two := nil;
  try
    Tree.LoadFromUtf8(U('<r><a k="1"><a k="2"/></a><b><a k="3"/><a k="4"/></b></r>'));
    N := Context.DeclareVariable(U('n'));
    One := TLandrixXmlXPathExpression.Create(U('1'), nil);
    Two := TLandrixXmlXPathExpression.Create(U('2'), nil);
    Evaluator.SetGlobalCount(1);
    CheckEqualsStr('1 2 3', Run('//a[1]/@k', 0), '//a[1] is the first a of each parent');
    CheckEqualsStr('1 2 4', Run('//a[last()]/@k', 0), '//a[last()]');
    CheckEqualsStr('4', Run('//a[position() = 2]/@k', 0), '//a[position() = 2]');
    CheckEqualsStr('2 3 4', Run('//a[@k > 1]/@k', 0), 'a predicate without position');
    CheckEqualsStr('3', Run('(//a)[3]/@k', 0), '(//a)[3]');
    CheckEqualsStr('2 4', Run('/r//a[2]/@k | //b/a[2]/@k | //a/a/@k', 0), 'a relative //');
    { a global used as a position, kept until it is bound again }
    Evaluator.BindValue(N, LandrixXmlXPathStringItem(U('2')));
    CheckEqualsStr('1 2 3 4', Run('//a[$n]/@k', 0), 'a string predicate is true');
    Evaluator.BindLazy(N, Two, 0);
    CheckEqualsStr('4', Again(0), 'the number 2, after binding the global again');
    Evaluator.BindLazy(N, One, 0);
    CheckEqualsStr('1 2 3', Again(0), 'the number 1');
    { a predicate of variables and numbers only is evaluated once }
    CheckEqualsStr('2', Run('(//a)[$n + 1]/@k', 0), 'a variable plus a number');
    CheckEqualsStr('3', Run('(//a)[$n + 2e0]/@k', 0), 'a double position');
    CheckEqualsStr('4', Run('(//a)[2 * ($n + $n)]/@k', 0), 'arithmetic on variables');
    CheckEqualsStr('', Run('(//a)[$n + 0.5]/@k', 0), 'a fraction is no position');
    CheckEqualsStr('', Run('(//a)[$n * 5]/@k', 0), 'a position after the last item');
    CheckEqualsStr('', Run('(//a)[-$n]/@k', 0), 'a negative position');
    CheckEqualsStr('', Run('(//a)[$n - 1]/@k', 0), 'the position 0');
    CheckEqualsStr('', Run('(//a)[$n + 0e0 div 0e0]/@k', 0), 'NaN is no position');
    CheckEqualsStr('', Run('(//a)[$n * 1e300 * 1e300]/@k', 0), 'INF is no position');
    CheckEqualsStr('1 2 3', Run('//a[+$n]/@k', 0), 'on a step, per parent');
    CheckEqualsStr('1 2 3 4', Run('for $i in 0 to 3 return (//a)[$i + 1]/@k', 0), 'a loop over the positions');
    CheckEqualsStr('4 3 2 1', Run('for $i in 1 to 4 return (//a)[5 - $i]/@k', 0), 'the positions backwards');
    CheckEqualsStr('0', Run('count(()[$n div 0])', 0), 'not evaluated for an empty input');
    { an operand of the condition of some or every that is the same for
      every item is evaluated once for the loop, not once for all loops }
    CheckEqualsStr('true', Run('every $x in (1, 2, 3) satisfies $x > 0 and count(//a) = 4', 0), 'every, and');
    CheckEqualsStr('false', Run('every $x in (1, 2, 3) satisfies $x > 0 and count(//a) = 5', 0), 'every, false');
    CheckEqualsStr('true', Run('some $x in (1, 2, 3) satisfies count(//a) = 5 or $x = 3', 0), 'some, or');
    CheckEqualsStr('false', Run('some $x in (1, 2, 3) satisfies count(//a) = 4 and $x = 4', 0), 'some, and');
    CheckEqualsStr('3 4', Run('//a[every $x in (1, 2) satisfies $x > 0 and @k > 2]/@k', 0),
      'the operand has the focus of each item of the predicate');
    CheckEqualsStr('1 2', Run('//a[some $x in (1, 2) satisfies @k < 3 and $x = 2]/@k', 0), 'the left operand too');
    CheckEqualsStr('true', Run('every $x in //a satisfies (some $y in //a satisfies $y is $x and count(//b) = 1) ' +
      'and count(//a) = 4', 0), 'a loop in the operand of a loop');
    CheckEqualsStr('false', Run('some $x in //a satisfies (some $y in //a satisfies $y is $x and count(//b) = 1) ' +
      'and count(//a) = 5', 0), 'the loop inside does not leave its value to the loop around');
    CheckEqualsStr('false', Run('every $x in (1, 2) satisfies $x > 0 and (some $y in //a satisfies $y/@k = 4 and ' +
      'count(//a) = 5)', 0), 'a loop inside the operand that is kept');
    CheckEqualsStr('2 3', Run('for $k in (2, 3) return //a[every $x in (1, 2) satisfies $x > 0 and @k = $k]/@k', 0),
      'an operand with a variable of a loop around is evaluated every time');
    CheckEqualsStr('false', Run('every $x in (1, 2) satisfies $x > 5 and //a[1]/@k idiv 0 = 1', 0),
      'the failing operand is not needed');
    CheckEqualsStr('false', Run('some $x in () satisfies $x and //a[1]/@k idiv 0 = 1', 0), 'no item');
    { distinct-values of texts with a common tail: order and number }
    CheckEqualsStr('b.00|a.00||c.00', Run('string-join(distinct-values((''b.00'', ''a.00'', ''b.00'', '''', ' +
      '''a.00'', '''', ''c.00'')), ''|'')', 0), 'the first of equal texts, in their order');
    CheckEqualsStr('501', Run('count(distinct-values(for $i in 1 to 2000 return (concat($i mod 500, ''.00''), ' +
      ''''')))', 0), 'many texts with one tail');
    { the focus and current() are never kept }
    B := Tree.NextSibling[Tree.FirstChild(Tree.DocumentElement)];
    A := Tree.FirstChild(B);
    CheckEqualsStr('1', Run('count(a)', Tree.DocumentElement), 'count(a) on r');
    CheckEqualsStr('2', Again(B), 'count(a) on b');
    CheckEqualsStr('r', Run('name()', Tree.DocumentElement), 'name() on r');
    CheckEqualsStr('b', Again(B), 'name() on b');
    Evaluator.CurrentNode := A;
    CheckEqualsStr('3', Run('string(current()/@k)', 0), 'current() on the first a of b');
    Evaluator.CurrentNode := Tree.NextSibling[A];
    CheckEqualsStr('4', Again(0), 'current() on the second');
    { the variables of for, some and every are never global, even when
      their slots are below GlobalCount (no static context) }
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('for $i in a return string($i/@k)'), nil);
    CheckEqualsStr('3 4', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, B)), 'for over two a');
    { a caller changing a result does not change what is kept }
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('concat(''a'', ''b'')'), nil);
    S := Evaluator.EvaluateSequence(Expr, 0);
    S.Items[0].Text := U('changed');
    CheckEqualsStr('ab', Again(0), 'the kept value after the caller changed its copy');
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('(1 + 1, xs:time(''10:00:30''))'), nil);
    S := Evaluator.EvaluateSequence(Expr, 0);
    S.Items[0].Bits := 9;
    S.Items[1].Text := U('11:00:00');
    CheckEqualsStr('2 10:00:30', Again(0), 'kept numbers and dates after the caller changed its items');
    { a kept value belongs to the tree as it was }
    CheckEqualsStr('4', Run('count(//a)', 0), 'four a');
    Tree.LoadFromUtf8(U('<r><a/></r>'));
    Evaluator.ClearCache;
    CheckEqualsStr('1', Again(0), 'one a after loading again and ClearCache');
  finally
    Expr.Free;
    Two.Free;
    One.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ The component functions of dates, times and durations give numbers:
  after an error on an earlier sibling the positions are unknown, so a
  later predicate with such a number matches nothing (Saxon 12.9:
  match="a[xs:integer(@k) gt 0][day-from-date(xs:date(@d))]" on
  <a k="bad" d="2000-01-01"/><a k="5" d="2000-01-01"/> matches
  neither). }
procedure TestPatternNumericComponents;
const
  Components: array[0..3] of string = ('day-from-date(xs:date(@d))',
    'day-from-dateTime(xs:dateTime(''2000-01-01T00:00:00''))',
    'hours-from-time(xs:time(''01:00:00''))', 'years-from-duration(xs:yearMonthDuration(''P1Y''))');
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  I: Integer;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  Expr := nil;
  try
    Tree.LoadFromUtf8(U('<r><a k="bad" d="2000-01-01"/><a k="5" d="2000-01-01"/></r>'));
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    for I := 0 to High(Components) do
    begin
      Expr.Free;
      Expr := nil;
      Expr := TLandrixXmlXPathExpression.Create(U('//a[xs:integer(@k) gt 0][' + Components[I] + ']'), nil);
      CheckEquals(0, Evaluator.EvaluatePattern(Expr, 0).Count, Components[I]);
      { the second a: document 0, r 1, a 2 with two attributes, a 5 }
      Check(not Evaluator.MatchesPattern(Expr, 5, True), Components[I] + ' (MatchesPattern)');
    end;
  finally
    Expr.Free;
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ EvaluatePattern: an error in a predicate of the pattern's steps drops
  the item; errors further inside are not caught there. }
procedure TestPatterns;
var
  Tree, Other: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr, Bound: TLandrixXmlXPathExpression;
  Context: TLandrixXmlXPathStaticContext;
  Raised: string;
  Base: Integer;

  function CountAt(const S: string; Node: Integer): Integer;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(S), nil);
    Result := Evaluator.EvaluatePattern(Expr, Node).Count;
  end;

  function Count(const S: string): Integer;
  begin
    Result := CountAt(S, 0);
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Other := TLandrixXmlXPathTree.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Context := TLandrixXmlXPathStaticContext.Create;
  Expr := nil;
  Bound := nil;
  try
    Context.DeclareVariable(U('v'));
    Tree.LoadFromUtf8(U('<r><a><v>1</v></a><a><v>1</v><v>2</v></a><a><v>x</v></a></r>'));
    CheckEquals(1, Count('//a[normalize-space(v) = ''1'']'), 'the a with two v does not match');
    CheckEquals(3, Count('//a[xs:integer(v[1]) > 0]/v'), 'the steps after a dropped item');
    CheckEquals(3, Count('//a[normalize-space(v[1]) = ''1''] | //a[v = ''x'']'), 'both branches');
    CheckEquals(1, Count('//a[normalize-space(v) = ''1''] | //a[xs:integer(v[1]) > 0]'), 'each fails on one a');
    { as Saxon: a node the first branch failed on does not match the second }
    CheckEquals(2, Count('//a[xs:integer(v[1]) > 0] | //a[normalize-space(v) = ''x'']'), 'failed in the first branch');
    { the same in a second tree (document(), a parameter tree), also
      through a nested union }
    Other.LoadFromUtf8(U('<r><a><v>1</v></a><a><v>1</v><v>2</v></a><a><v>x</v></a><b/></r>'));
    Base := Evaluator.AddTree(Other);
    CheckEquals(2, CountAt('//a[xs:integer(v[1]) > 0] | //a[normalize-space(v) = ''x'']', Base),
      'failed in the first branch, second tree');
    CheckEquals(3, CountAt('(//a[xs:integer(v[1]) > 0] | //b) | //a[normalize-space(v) = ''x'']', Base),
      'failed in a nested union, second tree');
    CheckEquals(1, CountAt('//a[normalize-space(v) = ''1''] | //a[xs:integer(v[1]) > 0]', Base),
      'each fails on one a, second tree');
    CheckEquals(0, Count('//r[count(a[xs:integer(v[1]) > 0]) = 2]'), 'an error in a nested predicate drops r');
    { a position counts the failed item: as Saxon, nothing matches }
    CheckEquals(0, Count('//a[xs:integer(v[1]) > 0][last()]'), 'last() after an error');
    CheckEquals(1, Count('//a[xs:integer(v[1]) = position()]'), 'a position in the failing predicate itself');
    CheckEquals(2, Count('//a[xs:integer(v[1]) > 0][v[last()]]'), 'last() of a nested focus');
    CheckEquals(2, Count('//a[xs:integer(v[1]) > 0][if (v) then true() else false()]'), 'a boolean if');
    CheckEquals(0, Count('//(a[xs:integer(v[1]) > 0])[last()]'), 'a filter on a failed path');
    CheckEquals(2, Count('//a[xs:integer(v[1]) > 0][xs:boolean(''true'')]'), 'a boolean constructor');
    CheckEquals(2, Count('//a[xs:integer(v[1]) > 0][(v)[last()]]'), 'a filter of nodes');
    CheckEquals(2, Count('//a[xs:integer(v[1]) > 0][substring(v[1], 1)]'), 'a string function');
    CheckEquals(1, Count('//a[xs:integer(v[1]) > 0][string-length(v[1])]'), 'a number: items before the error');
    CheckEquals(1, Count('//a[xs:integer(v[1]) > 0][1]'), 'the first item comes before the error');
    CheckEquals(1, Count('//a[xs:integer(v[1]) > 0][2]'), 'the second item comes before the error');
    CheckEquals(0, Count('//a[xs:integer(v[1]) > 0][3]'), 'the third item is the failed one');
    CheckEquals(1, Count('//a[xs:integer(v[1]) > 0][1][last()]'), 'last() after a [1] before the error');
    CheckEquals(2, Count('//a[normalize-space(v) != ''z''][reverse(v)]'), 'reverse() of nodes');
    CheckEquals(2, Count('//a[xs:integer(v[1]) > 0][.]'), 'the context node');
    CheckEquals(1, Count('//a[xs:integer(v[1]) > 0][xs:integer(1)][last()]'), 'xs:integer(1) as [1]');
    CheckEquals(1, Count('//a[xs:integer(v[1]) > 0][1 treat as xs:integer][last()]'), 'treat as around [1]');
    CheckEquals(1, Count('//(a[xs:integer(v[1]) > 0][1])[last()]'), 'a filter after a resolved [1]');
    CheckEquals(1, Count('//((a[xs:integer(v[1]) > 0])[1])[last()]'), 'a nested filter after a resolved [1]');
    CheckEquals(1, Count('//(a[xs:integer(v[1]) > 0])[1]'), 'a filter: the first item comes before the error');
    { fn:error is an error of the rules: no match, also with FOER0000 }
    CheckEquals(0, Count('//a[error()]'), 'error() in a predicate');
    CheckEquals(0, Count('//a[error() or false()]'), 'error() before or');
    CheckEquals(0, Count('//a[error() and true()]'), 'error() before and');
    CheckEquals(1, Count('//a[if (v = ''x'') then error(QName(''urn:e'', ''E'')) else v = 2]'), 'error(QName) for one a');
    { what is beyond the limits is not "no match" }
    Raised := '';
    try
      Count('//a[matches(v[1], ''(ab){100000}'')]');
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('FOER0000', Raised, 'a regular expression beyond the limits');
    { the step limit of a back-reference search in replace: a limit, not
      an error in the replacement string (FORX0004) }
    Raised := '';
    try
      Count('//a[replace(''aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaab'', ''^(a|a)*\1c$'', ''X'') = '''']');
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('FOER0000', Raised, 'replace beyond the backtracking limit');
    Raised := '';
    try
      Count('//a except //a[xs:integer(v[1]) > 0]');
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('FOER0000', Raised, 'except in a pattern');
    { inside a predicate the operators are ordinary expressions }
    CheckEquals(1, Count('//a[v intersect v[2]]'), 'intersect in a predicate');
    Count('//r[count(a[xs:integer(v[1]) > 0]) = 2]');
    Raised := '';
    try
      Evaluator.EvaluateSequence(Expr, 0);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('FORG0001', Raised, 'the same path as an expression');
    { a variable read in a pattern keeps its value as an expression }
    Evaluator.SetGlobalCount(1);
    Bound := TLandrixXmlXPathExpression.Create(U('//a[xs:integer(v[1]) > 0]'), nil);
    Evaluator.BindLazy(0, Bound, 0);
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('$v'), Context);
    Raised := '';
    try
      Evaluator.EvaluatePattern(Expr, 0);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('FORG0001', Raised, 'the variable in a pattern');
    { fn:error in a variable: no match on every node, also when the
      stored error is raised again }
    Bound.Free;
    Bound := nil;
    Bound := TLandrixXmlXPathExpression.Create(U('error()'), nil);
    Evaluator.BindLazy(0, Bound, 0);
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('//a[$v]'), Context);
    CheckEquals(0, Evaluator.EvaluatePattern(Expr, 0).Count, 'error() in a variable');
    { a nested filter whose error is caught keeps the failure seen before }
    Tree.LoadFromUtf8(U('<r><a k="bad"/><a k="1"/><a k="2"/></r>'));
    Evaluator.ClearCache;
    CheckEquals(0, Count('//(a[if (@k = ''bad'') then xs:integer(@k) > 0 else ' +
      '(((xs:integer(concat(@k, ''x'')))[1] = 0) or true())])[1]'), 'the failure before a caught error');
  finally
    Expr.Free;
    Bound.Free;
    Context.Free;
    Evaluator.Free;
    Other.Free;
    Tree.Free;
  end;
end;

{ AddDocument and document(): one numbering over two trees, the names,
  roots and kept values of each tree. }
procedure TestDocuments;
var
  Tree, Codes: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  R: TLandrixXmlXPathResult;
  Raised: string;

  function Run(const S: string; Node: Integer): string;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(S), nil);
    Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, Node));
  end;

  function Again(Node: Integer): string;
  begin
    Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, Node));
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Codes := TLandrixXmlXPathTree.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Expr := nil;
  R := nil;
  try
    Tree.LoadFromUtf8(U('<r><a k="1"/><a k="2"/></r>'));
    { other names first: the expanded-name ids of the two trees differ }
    Codes.LoadFromUtf8(U('<codes><c v="1"/><c v="3"/><a k="x"/></codes>'));
    Evaluator.AddDocument(U('codes.xml'), Codes);
    CheckEqualsStr('2', Run('count(document(''codes.xml'')/codes/c)', 0), 'the code list');
    CheckEqualsStr('x', Run('string(document(''codes.xml'')//a/@k)', 0), 'a name of both trees');
    CheckEqualsStr('1', Run('//a[@k = document(''codes.xml'')/codes/c/@v]/@k', 0), 'a comparison across trees');
    CheckEqualsStr('codes', Run('name(document(''codes.xml'')/codes/c[1]/root()/*)', 0), 'root() of a code');
    CheckEqualsStr('2', Run('count(document(''codes.xml'')/codes/c[/codes])', 0), '"/" on a code');
    CheckEqualsStr('0', Run('count(//a[/codes])', 0), '"/" in the document');
    CheckEqualsStr('r codes', Run('for $n in (document(''codes.xml'')/codes | /r) return name($n)', 0),
      'document order: the document first');
    { a rooted path is kept for the document's root only }
    CheckEqualsStr('1', Run('count(/r)', 0), '/r from the document');
    CheckEqualsStr('0', Again(Tree.Count), '/r from the root of the code list');
    CheckEqualsStr('1', Again(1), '/r from the document again');
    CheckEqualsStr('3', Run('string(document(''codes.xml'')/codes/c[2]/@v)', 0), 'the string of a code');
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('document(''codes.xml'')/codes/c[2]/@v'), nil);
    R := Evaluator.Evaluate(Expr, 0);
    CheckEquals(1, R.Count, 'one attribute');
    CheckEqualsStr('3', LandrixXmlUtf8ToString(R.StringValueUtf8(0)), 'its string in the result');
    Check(R.Node[0] >= Tree.Count, 'a node number after the document''s');
    Raised := '';
    try
      Run('document(''other.xml'')', 0);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('FODC0002', Raised, 'an unknown document');
  finally
    R.Free;
    Expr.Free;
    Evaluator.Free;
    Codes.Free;
    Tree.Free;
  end;
end;

{ Steps "name[@attribute = value]" go through an index of the children
  (more than a few of them, a value that does not depend on the focus):
  each result is checked against the same predicate with "and true()",
  which the evaluator does not index. }
procedure TestKeyedSteps;
var
  Tree, Codes: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Context: TLandrixXmlXPathStaticContext;
  Expr: TLandrixXmlXPathExpression;
  Xml: string;
  I, S: Integer;

  function Run(const X: string): string;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(X), Context);
    Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0));
  end;

  { the error code, '' if none }
  function Code(const X: string): string;
  begin
    Result := '';
    try
      Run(X);
    except
      on E: ELandrixXmlXPathError do
        Result := E.XPathCode;
    end;
  end;

  { Path is "...[@v = Value]..." with the placeholder # for the predicate's
    end: once as it is, once with "and true()" }
  procedure Same(const Path, Expected: string);
  var
    P: Integer;
    Plain, Keyed: string;
  begin
    P := Pos('#', Path);
    Keyed := Copy(Path, 1, P - 1) + Copy(Path, P + 1, MaxInt);
    Plain := Copy(Path, 1, P - 1) + ' and true()' + Copy(Path, P + 1, MaxInt);
    CheckEqualsStr(Expected, Run(Keyed), Keyed);
    CheckEqualsStr(Expected, Run(Plain), Plain);
  end;

  procedure SameCode(const Path, Expected: string);
  var
    P: Integer;
  begin
    P := Pos('#', Path);
    CheckEqualsStr(Expected, Code(Copy(Path, 1, P - 1) + Copy(Path, P + 1, MaxInt)), Path);
    CheckEqualsStr(Expected, Code(Copy(Path, 1, P - 1) + ' and true()' + Copy(Path, P + 1, MaxInt)),
      Path + ' and true()');
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Codes := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Expr := nil;
  try
    { e1 .. e20 with v = a b c d e a b ... (e7 without v, e3 with a child
      e of its own), then an empty v, a v in a namespace and other names }
    Xml := '<r xmlns:p="urn:p">';
    for I := 1 to 20 do
      if I = 7 then
        Xml := Xml + '<e n="7"/><f v="a" n="f7"/>'
      else if I = 3 then
        Xml := Xml + '<e v="c" n="3"><e v="c" n="99"/></e>'
      else
        Xml := Xml + '<e v="' + Chr(Ord('a') + (I - 1) mod 5) + '" n="' + IntToStr(I) + '"/>';
    Xml := Xml + '<e v="" n="21"/><e p:v="a" n="22"/><e v="12" n="23"/></r>';
    Tree.LoadFromUtf8(U(Xml));
    S := Context.DeclareVariable(U('s'));
    Evaluator.SetGlobalCount(1);
    Evaluator.BindString(S, U('b'));

    Same('/r/e[@v = ''a''#]/@n', '1 6 11 16');
    Same('/r/e[''a'' = @v#]/@n', '1 6 11 16');
    Same('/r/e[@v = ''none''#]/@n', '');
    Same('/r/e[@v = ''''#]/@n', '21');
    Same('/r/e[@v = ()#]/@n', '');
    Same('/r/e[@v = (''c'', ''a'', ''c'')#]/@n', '1 3 6 8 11 13 16 18');
    Same('/r/e[@v = $s#]/@n', '2 12 17');
    Evaluator.BindString(S, U('d'));
    Same('/r/e[@v = $s#]/@n', '4 9 14 19');
    Evaluator.BindString(S, U('b'));
    Same('/r/e[@v = xs:untypedAtomic(''d'')#]/@n', '4 9 14 19');
    Same('/r/e[@v = xs:anyURI(''e'')#]/@n', '5 10 15 20');
    Same('for $x in (''d'', ''b'') return string-join(/r/e[@v = $x#]/@n, '','')', '4,9,14,19 2,12,17');
    { later predicates count among the matches }
    Same('/r/e[@v = ''a''#][2]/@n', '6');
    Same('/r/e[@v = ''a''#][last()]/@n', '16');
    Same('/r/e[@v = (''a'', ''b'')#][position() > 5]/@n', '16 17');
    Same('/r/e[@v = ''c''#]/e/@n', '99');
    { a few children: as usual }
    Same('/r/e/e[@v = ''c''#]/@n', '99');
    { a value of the focus or of the root: as usual }
    Same('/r/e[@v = /r/f/@v#]/@n', '1 6 11 16');
    Same('/r/e[@v = @n#]/@n', '');
    Same('/r/e[@v = ../f/@v#]/@n', '1 6 11 16');
    { numbers compare as numbers: an error for the letters }
    SameCode('/r/e[@v = 12#]/@n', 'FORG0001');
    SameCode('/r/e[@v = error()#]/@n', 'FOER0000');
    { no child of that name: the value is not evaluated }
    SameCode('/r/none[@v = error()#]/@n', '');
    { a document added to the evaluator }
    Xml := '<codes>';
    for I := 1 to 30 do
      Xml := Xml + '<c v="k' + IntToStr(I mod 10) + '" n="' + IntToStr(I) + '"/>';
    Xml := Xml + '</codes>';
    Codes.LoadFromUtf8(U(Xml));
    Evaluator.AddDocument(U('codes.xml'), Codes);
    Same('document(''codes.xml'')/codes/c[@v = ''k3''#]/@n', '3 13 23');
    Same('document(''codes.xml'')/codes/c[@v = /r/e[@n = ''4'']/@n#]/@n', '');
    Same('/r/e[@v = ''a''#]/@n', '1 6 11 16');
    { more parents than the evaluator keeps indexes for }
    Xml := '<codes><g>';
    for I := 1 to 20 do
      Xml := Xml + '<c v="' + Chr(Ord('a') + I mod 2) + '"/>';
    Xml := Xml + '</g>';
    for I := 1 to 4100 do
      Xml := Xml + '<g><c v="a"/></g>';
    Xml := Xml + '</codes>';
    Codes.LoadFromUtf8(U(Xml));
    Evaluator.ClearCache;
    Same('count(document(''codes.xml'')/codes/g/c[@v = ''a''#])', '4110');
    Same('count(document(''codes.xml'')/codes/g[1]/c[@v = ''b''#])', '10');
    { the index belongs to the tree as it was }
    Xml := '<r>';
    for I := 1 to 20 do
      Xml := Xml + '<e v="x" n="' + IntToStr(I) + '"/>';
    Xml := Xml + '<e v="a" n="21"/></r>';
    Tree.LoadFromUtf8(U(Xml));
    Evaluator.ClearCache;
    Same('/r/e[@v = ''a''#]/@n', '21');
  finally
    Expr.Free;
    Evaluator.Free;
    Context.Free;
    Codes.Free;
    Tree.Free;
  end;
end;

{ xml:id is trimmed when the tree is built, as Saxon does (spaces inside
  stay; other attributes keep their value) }
procedure TestXmlIdTrimmed;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;

  function Eval(const Text: string): string;
  var
    E: TLandrixXmlXPathExpression;
  begin
    E := TLandrixXmlXPathExpression.Create(U(Text), Context);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(E, 0));
    finally
      E.Free;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  try
    Tree.LoadFromUtf8(U('<r><e xml:id="  a  b  "/><e xml:id="&#9;c&#10;"/><e id=" d "/></r>'));
    CheckEqualsStr('[a  b]', Eval('concat(''['', /r/e[1]/@xml:id, '']'')'), 'spaces around');
    CheckEqualsStr('[c]', Eval('concat(''['', /r/e[2]/@xml:id, '']'')'), 'a tab and a line feed');
    CheckEqualsStr('[ d ]', Eval('concat(''['', /r/e[3]/@id, '']'')'), 'another attribute');
    CheckEqualsStr('true', Eval('string(/r/e[2]/@xml:id = ''c'')'), 'compared');
  finally
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ deep-equal across two trees and on documents nested deeper than the
  stack would allow for one call per level. }
{ The short cuts of axis steps: a first predicate [k] stops the axis
  after its k-th node (preceding-sibling walks backwards), and a step
  without predicates skips contexts whose result another one contains;
  the results as without them. Many siblings: linear, not quadratic. }
procedure TestAxisShortCuts;
var
  Tree, Wide: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  Text: TLandrixXmlUtf8;
  I: Integer;
  Raised: string;

  function Run(const S: string): string;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(S), nil);
    Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0));
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Wide := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  Expr := nil;
  try
    Tree.LoadFromUtf8(U('<r a="1"><a><b/><c/></a>t<d><e/></d><!--x--><f/><g/></r>'));
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    CheckEqualsStr('d', Run('name(/r/f/preceding-sibling::*[1])'), 'preceding-sibling::*[1]');
    CheckEqualsStr('a', Run('name(/r/f/preceding-sibling::*[2])'), 'preceding-sibling::*[2]');
    CheckEqualsStr('d', Run('name(/r/f/preceding-sibling::node()[2])'), 'after the comment');
    CheckEqualsStr('t', Run('string(/r/f/preceding-sibling::node()[3])'), 'the text');
    CheckEqualsStr('a', Run('name(/r/f/preceding-sibling::node()[4])'), 'over a subtree');
    CheckEqualsStr('0', Run('count(/r/f/preceding-sibling::node()[5])'), 'none before the first');
    CheckEqualsStr('0', Run('count(/r/a/preceding-sibling::node()[1])'), 'no attribute as a sibling');
    CheckEqualsStr('f', Run('name(/r/a/following-sibling::*[2])'), 'following-sibling::*[2]');
    CheckEqualsStr('0', Run('count(/r/g/following-sibling::*[1])'), 'none after the last');
    CheckEqualsStr('d', Run('name(/r/f/preceding::*[2])'), 'preceding::*[2]');
    CheckEqualsStr('e', Run('name(/r/a/c/following::*[2])'), 'following::*[2]');
    CheckEqualsStr('r', Run('name(/r/d/e/ancestor::*[2])'), 'ancestor::*[2]');
    CheckEqualsStr('c', Run('name(/r/descendant::*[3])'), 'descendant::*[3]');
    CheckEqualsStr('3', Run('count(/r/*/preceding-sibling::*[1])'), 'per context');
    CheckEqualsStr('a', Run('name(/r/@*[1])'), 'attribute::*[1]');
    CheckEqualsStr('b', Run('name(/r/a/*[1][self::b])'), 'a later predicate on the k-th');
    CheckEqualsStr('5', Run('count(/r/(@a|*)/following-sibling::node())'), 'an attribute covers no sibling');
    CheckEqualsStr('5', Run('count(/r/*/preceding-sibling::node())'), 'preceding siblings once');
    CheckEqualsStr('6', Run('count(/r/(@a|a|d)/descendant-or-self::node())'), 'an attribute is its own');
    CheckEqualsStr('3', Run('count(/r/(a|a/b|d)/descendant::node())'), 'descendants once');
    { [last()] and position() as a first predicate }
    CheckEqualsStr('g', Run('name(/r/*[last()])'), 'child::*[last()]');
    CheckEqualsStr('g', Run('name(/r/node()[last()])'), 'child::node()[last()]');
    CheckEqualsStr('g', Run('name(/r/a/following-sibling::*[last()])'), 'following-sibling::*[last()]');
    CheckEqualsStr('0', Run('count(/r/g/following-sibling::*[last()])'), 'no following sibling');
    CheckEqualsStr('a', Run('name(/r/f/preceding-sibling::*[last()])'), 'preceding-sibling::*[last()]');
    CheckEqualsStr('a', Run('name(/r/f/preceding-sibling::*[position() = last()])'), 'position() = last()');
    CheckEqualsStr('0', Run('count(/r/a/b/*[last()])'), 'no child');
    CheckEqualsStr('g', Run('name(/r/*[last()][self::g])'), 'a later predicate after last()');
    CheckEqualsStr('0', Run('count(/r/*[last()][self::f])'), 'a later predicate that fails');
    CheckEqualsStr('d', Run('name(/r/*[position() = 2])'), 'position() = 2');
    CheckEqualsStr('2', Run('count(/r/*[position() < 3])'), 'position() < 3');
    CheckEqualsStr('3', Run('count(/r/*[position() le 3])'), 'position() le 3');
    CheckEqualsStr('2', Run('count(/r/*[3 > position()])'), '3 > position()');
    CheckEqualsStr('4', Run('count(/r/*[position() > 0])'), 'position() > 0 (no limit)');
    CheckEqualsStr('7', Run('count(/r/(a|d|f)/preceding::node())'), 'preceding once');
    CheckEqualsStr('7', Run('count(/r/(a/b|d|f)/following::node())'), 'following once');
    CheckEqualsStr('9', Run('count(/r/(@a|f)/following::node())'), 'following of an attribute');
    CheckEqualsStr('7', Run('count(/r/(@a|f)/preceding::node())'), 'preceding of an attribute');
    CheckEqualsStr('2', Run('count(/r/(a/b|a)/following::d/descendant-or-self::node())'), 'nested contexts');
    CheckEqualsStr('a', Run('name(/r/a[last()])'), 'a[last()] over other elements');
    { 20,000 siblings }
    Text := U('<r>');
    for I := 1 to 20000 do
      Text := Text + U('<i/>');
    Text := Text + U('</r>');
    Wide.LoadFromUtf8(Text);
    Expr.Free;
    Expr := nil;
    Evaluator.Free;
    Evaluator := TLandrixXmlXPathEvaluator.Create(Wide);
    CheckEqualsStr('19999 19999 19998', Run('string-join((string(count(/r/i/preceding-sibling::*[1])), ' +
      'string(count(/r/i/following-sibling::i)), string(count(/r/i/following-sibling::*[2]))), '' '')'),
      'many siblings');
    CheckEqualsStr('1 1 19999 19999', Run('string-join((string(count(/r/i/following-sibling::*[last()])), ' +
      'string(count(/r/i/preceding-sibling::*[last()])), string(count(/r/i/following::i)), ' +
      'string(count(/r/i/preceding::i))), '' '')'), 'many siblings: last() and following/preceding');
    { the same parent 20,000 times: duplicates removed on the way }
    CheckEqualsStr('1', Run('count(/r/i/parent::r)'), 'one parent');
    { an atomic value after the nodes sorted on the way }
    Raised := '';
    try
      Run('count(/r/i/(if (. is /r/i[last()]) then 0 else .))');
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('XPTY0018', Raised, 'nodes and an atomic value');
  finally
    Expr.Free;
    Evaluator.Free;
    Wide.Free;
    Tree.Free;
  end;
end;

procedure TestDeepEqual;
const
  Levels = 17;
var
  Tree, Other: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  Reader: TLandrixXmlReader;
  Open, Close: TLandrixXmlUtf8;
  I: Integer;

  function Run(const S: string): string;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(S), nil);
    Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0));
  end;

  procedure Load(T: TLandrixXmlXPathTree; const Text: TLandrixXmlUtf8);
  begin
    Reader := TLandrixXmlReader.Create;
    try
      Reader.MaxDepth := 1 shl (Levels + 1);
      Reader.LoadFromUtf8(Text);
      T.LoadFromReader(Reader);
    finally
      Reader.Free;
      Reader := nil;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Other := TLandrixXmlXPathTree.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Expr := nil;
  Reader := nil;
  try
    { 2^17 nested elements }
    Open := U('<a>');
    Close := U('</a>');
    for I := 1 to Levels do
    begin
      Open := Open + Open;
      Close := Close + Close;
    end;
    Load(Tree, Open + U('x') + Close);
    Load(Other, Open + U('y') + Close);
    Evaluator.AddDocument(U('other.xml'), Other);
    CheckEqualsStr('true', Run('deep-equal(/, /)'), 'a deep document equals itself');
    CheckEqualsStr('false', Run('deep-equal(/, document(''other.xml''))'), 'the innermost text differs');
    CheckEqualsStr('false', Run('deep-equal(/a/a, document(''other.xml'')/a/a/a)'), 'one level less');
  finally
    Expr.Free;
    Evaluator.Free;
    Other.Free;
    Tree.Free;
  end;
end;

const
  { RFC 3986 5.4: the examples of resolution against http://a/b/c/d;p?q
    (Saxon uses java.net.URI, which differs for ?y, "..." beyond the
    root and g..) }
  RfcExamples: array[0..41, 0..1] of string = (
    ('g:h', 'g:h'),
    ('g', 'http://a/b/c/g'),
    ('./g', 'http://a/b/c/g'),
    ('g/', 'http://a/b/c/g/'),
    ('/g', 'http://a/g'),
    ('//g', 'http://g'),
    ('?y', 'http://a/b/c/d;p?y'),
    ('g?y', 'http://a/b/c/g?y'),
    ('#s', 'http://a/b/c/d;p?q#s'),
    ('g#s', 'http://a/b/c/g#s'),
    ('g?y#s', 'http://a/b/c/g?y#s'),
    (';x', 'http://a/b/c/;x'),
    ('g;x', 'http://a/b/c/g;x'),
    ('g;x?y#s', 'http://a/b/c/g;x?y#s'),
    ('', 'http://a/b/c/d;p?q'),
    ('.', 'http://a/b/c/'),
    ('./', 'http://a/b/c/'),
    ('..', 'http://a/b/'),
    ('../', 'http://a/b/'),
    ('../g', 'http://a/b/g'),
    ('../..', 'http://a/'),
    ('../../', 'http://a/'),
    ('../../g', 'http://a/g'),
    ('../../../g', 'http://a/g'),
    ('../../../../g', 'http://a/g'),
    ('/./g', 'http://a/g'),
    ('/../g', 'http://a/g'),
    ('g.', 'http://a/b/c/g.'),
    ('.g', 'http://a/b/c/.g'),
    ('g..', 'http://a/b/c/g..'),
    ('..g', 'http://a/b/c/..g'),
    ('./../g', 'http://a/b/g'),
    ('./g/.', 'http://a/b/c/g/'),
    ('g/./h', 'http://a/b/c/g/h'),
    ('g/../h', 'http://a/b/c/h'),
    ('g;x=1/./y', 'http://a/b/c/g;x=1/y'),
    ('g;x=1/../y', 'http://a/b/c/y'),
    ('g?y/./x', 'http://a/b/c/g?y/./x'),
    ('g?y/../x', 'http://a/b/c/g?y/../x'),
    ('g#s/./x', 'http://a/b/c/g#s/./x'),
    ('g#s/../x', 'http://a/b/c/g#s/../x'),
    ('http:g', 'http:g'));

procedure TestResolveUri;
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  I: Integer;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Expr := nil;
  try
    Tree.LoadFromUtf8(U('<r/>'));
    for I := 0 to High(RfcExamples) do
    begin
      Expr.Free;
      Expr := nil;
      Expr := TLandrixXmlXPathExpression.Create(U('string(resolve-uri(''' + RfcExamples[I][0] +
        ''', ''http://a/b/c/d;p?q''))'), nil);
      CheckEqualsStr(RfcExamples[I][1], LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)),
        'resolve-uri ''' + RfcExamples[I][0] + '''');
    end;
    { no static base URI }
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('string(empty(static-base-uri()))'), nil);
    CheckEqualsStr('true', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'static-base-uri()');
  finally
    Expr.Free;
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ base-uri where the Saxon test data cannot show it (they load files):
  no BaseUri (Saxon gives the same for a document without a system ID,
  except where java.net.URI differs from RFC 3986: "?q", ".." beyond
  the root, file:///), and a BaseUri set by the caller. }
procedure TestBaseUri;
const
  Doc = '<r xml:base="rel/x"><a xml:base="b/c"><d xml:base="../e"/><f xml:base="/g"/><h xml:base="#k"/>' +
    '<i xml:base="?q"/></a><j xml:base="http://e.com/a/b/c/d"><k xml:base="?q=1"/><l xml:base="../../../../up"/>' +
    '</j><m xml:base="file:///C:/dir/"><n xml:base="sub/"/></m><o2 xml:base="//h.org"><o xml:base="p/x"/></o2>' +
    '<p2 xml:base="../../e"/><q2 xml:base="../e"/><s2 xml:base="./"/><u2 xml:base="..//e"/>' +
    '<v2 xml:base="../a:b"><w2 xml:base="#f"/></v2></r>';
  Cases: array[0..19] of array[0..1] of string = (
    ('base-uri(/)', ''),
    ('base-uri(/r)', 'rel/x'),
    ('base-uri(//a)', 'rel/b/c'),
    ('base-uri(//d)', 'rel/e'),
    ('base-uri(//f)', '/g'),
    ('base-uri(//h)', 'rel/b/c#k'),
    ('base-uri(//i)', 'rel/b/c?q'),
    ('base-uri(//a/@xml:base)', 'rel/b/c'),
    ('base-uri(//k)', 'http://e.com/a/b/c/d?q=1'),
    ('base-uri(//l)', 'http://e.com/up'),
    ('base-uri(//n)', 'file:///C:/dir/sub/'),
    ('count(base-uri(/))', '0'),
    ('base-uri(//o)', '//h.org/p/x'),
    ('base-uri(//p2)', '../e'),
    ('base-uri(//q2)', 'e'),
    ('base-uri(//s2)', 'rel/'),
    ('base-uri(//u2)', 'e'),
    ('base-uri(//v2)', './a:b'),
    ('base-uri(//w2)', './a:b#f'),
    ('count(document-uri(/))', '0'));
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  I: Integer;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  Expr := nil;
  try
    Tree.LoadFromUtf8(U(Doc));
    CheckEqualsStr('', LandrixXmlUtf8ToString(Tree.BaseUri), 'LoadFromUtf8: no base URI');
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    for I := 0 to High(Cases) do
    begin
      Expr.Free;
      Expr := nil;
      Expr := TLandrixXmlXPathExpression.Create(U('string(' + Cases[I][0] + ')'), nil);
      CheckEqualsStr(Cases[I][1], LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), Cases[I][0]);
    end;
    Evaluator.Free;
    Evaluator := nil;
    { the outermost relative value is normalised }
    Tree.LoadFromUtf8(U('<r xml:base="./a/../x"><c xml:base="#f"/></r>'));
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('concat(base-uri(/r), '' '', base-uri(//c))'), nil);
    CheckEqualsStr('x x#f', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'outermost normalised');
    Evaluator.Free;
    Evaluator := nil;
    Tree.LoadFromUtf8(U(Doc));
    { a base URI set by the caller; relative values resolve against it }
    Tree.BaseUri := U('http://h.org/p/q.xml');
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('concat(base-uri(/), '' '', base-uri(//d))'), nil);
    CheckEqualsStr('http://h.org/p/q.xml http://h.org/p/rel/e',
      LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'BaseUri set');
    { it is the document URI too, and doc() finds the document by it }
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('concat(document-uri(/), '' '', count(document-uri(/r)), '' '', ' +
      'doc(''http://h.org/p/q.xml'') is /, '' '', doc-available(''http://h.org/p/q.xml''), '' '', ' +
      'doc-available(''http://h.org/p/x.xml''), '' '', document(''http://h.org/p/q.xml'') is /)'), nil);
    CheckEqualsStr('http://h.org/p/q.xml 0 true true false true',
      LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'document URI');
    Evaluator.Free;
    Evaluator := nil;
    Tree.LoadFromFile(DataFolder('baseuri') + 'd.xml');
    Check(Copy(Tree.BaseUri, 1, 6) = 'file:/', 'LoadFromFile: a file URI');
    Tree.LoadFromUtf8(U('<r/>'));
    CheckEqualsStr('', LandrixXmlUtf8ToString(Tree.BaseUri), 'a later load resets the base URI');
  finally
    Expr.Free;
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ The fields of a line separated by tabs. }
function Fields(const S: TLandrixXmlUtf8): TLandrixXmlUtf8Array;
var
  I, Start: Integer;
begin
  Result := nil;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = #9) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Copy(S, Start, I - Start);
      Start := I + 1;
    end;
end;

{ The result of Text in a profile, with or without XPath 1.0
  compatibility mode: "TYPE VALUE" per item (" | " between items) or
  "error CODE". }
function ModeResult(const Text: TLandrixXmlUtf8; Profile: TLandrixXmlXPathProfile; Compatible: Boolean;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlUtf8;
var
  Context: TLandrixXmlXPathStaticContext;
  Expr: TLandrixXmlXPathExpression;
  R: TLandrixXmlXPathResult;
  K: Integer;
begin
  Result := '';
  Context := TLandrixXmlXPathStaticContext.Create;
  Expr := nil;
  try
    Context.Profile := Profile;
    Context.XPath10Compatible := Compatible;
    try
      Expr := TLandrixXmlXPathExpression.Create(Text, Context);
      Check(Expr.XPath10Compatible = Compatible, LandrixXmlUtf8ToString(Text) + ': mode kept by the expression');
      R := Evaluator.Evaluate(Expr, 0);
      try
        for K := 0 to R.Count - 1 do
        begin
          if K > 0 then
            Result := Result + ' | ';
          Result := Result + U(R.TypeName(K)) + ' ' + R.StringValueUtf8(K);
        end;
      finally
        R.Free;
      end;
    except
      on X: ELandrixXmlXPathError do
        Result := U('error ' + X.XPathCode);
    end;
  finally
    Expr.Free;
    Context.Free;
  end;
end;

function ProfileResult(const Text: TLandrixXmlUtf8; Profile: TLandrixXmlXPathProfile;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlUtf8;
begin
  Result := ModeResult(Text, Profile, False, Evaluator);
end;

{ 'ok', 'limit' (xecLimit) or the error code of Text in the Saxon profile }
function NestingOutcome(const Text: string; Evaluator: TLandrixXmlXPathEvaluator): string;
var
  Context: TLandrixXmlXPathStaticContext;
  Expr: TLandrixXmlXPathExpression;
begin
  Context := TLandrixXmlXPathStaticContext.Create;
  Expr := nil;
  try
    Context.Profile := xppXPath31;
    try
      Expr := TLandrixXmlXPathExpression.Create(LandrixXmlStringToUtf8(Text), Context);
      Evaluator.EvaluateStringUtf8(Expr, 0);
      Result := 'ok';
    except
      on X: ELandrixXmlXPathError do
        if (X.Code = xecLimit) and (X.XPathCode = 'FOER0000') then
          Result := 'limit'
        else
          Result := X.XPathCode;
    end;
  finally
    Expr.Free;
    Context.Free;
  end;
end;

{ The math functions round correctly (checked with 120 digits); Saxon
  (Java's Math) is one unit in the last place off for these, so the Saxon
  cases in tests/data/xpath/math leave them out; also results exactly
  halfway between two doubles, which round to even (Saxon agrees for
  pow(2, -1075), not for 43291044225^1.5 = 208065^3 and
  (7^16 * 2^-800)^(19/16) = 7^19 * 2^-950) }
procedure TestMathCorrectlyRounded;
const
  Exprs: array[0..8] of string = ('math:sin(2.5)', 'math:tan(700)', 'math:atan2(3, -2)',
    'math:atan2(1e300, -1)', 'math:atan(19 div 7)', 'math:atan2(-7.5, 2)', 'math:pow(2, -1075)',
    'math:pow(43291044225, 1.5)', 'math:pow(4.9839320091645336e-228, 1.1875)');
  Values: array[0..8] of string = ('0.5984721441039565', '-0.6482751984294827', '2.158798930342464',
    '1.5707963267948966', '1.217805938967986', '-1.3101939350475555', '0', '9.007351116674624E15',
    '1.1977519304321778E-270');
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Context: TLandrixXmlXPathStaticContext;
  Expr: TLandrixXmlXPathExpression;
  I: Integer;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  Context := TLandrixXmlXPathStaticContext.Create;
  try
    Tree.LoadFromUtf8('<r/>');
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Context.Profile := xppXPath31;
    Context.AddNamespace('math', 'http://www.w3.org/2005/xpath-functions/math');
    for I := 0 to High(Exprs) do
    begin
      Expr := TLandrixXmlXPathExpression.Create(LandrixXmlStringToUtf8(Exprs[I]), Context);
      try
        CheckEqualsUtf8(LandrixXmlStringToUtf8(Values[I]), Evaluator.EvaluateStringUtf8(Expr, 0), Exprs[I]);
      finally
        Expr.Free;
      end;
    end;
  finally
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ format-integer(): the format tokens Saxon has sequences of its own for
  (letters below U+1100 but the Greek alpha, the first kana, kanji, circled numbers) are not
  supported; another character gives digits; z and Z beyond 9999 too }
procedure TestFormatIntegerUnsupported;
const
  Unsupported: array[0..17] of Integer = (65799, 69216, 127234, 946, 1072, 1488, 228, 9312, 9332, 9352, 9461, 10102, 10112,
    10122, 12832, 12928, 12354, 19968);
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Context: TLandrixXmlXPathStaticContext;
  Expr: TLandrixXmlXPathExpression;
  I: Integer;
  Outcome: string;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  Context := TLandrixXmlXPathStaticContext.Create;
  try
    Tree.LoadFromUtf8('<r/>');
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Context.Profile := xppXPath31;
    for I := 0 to High(Unsupported) do
    begin
      Expr := TLandrixXmlXPathExpression.Create(LandrixXmlStringToUtf8('format-integer(5, codepoints-to-string(' +
        IntToStr(Unsupported[I]) + '))'), Context);
      try
        try
          Evaluator.EvaluateStringUtf8(Expr, 0);
          Outcome := 'ok';
        except
          on X: ELandrixXmlXPathError do
            if X.Code = xecUnsupported then
              Outcome := 'unsupported'
            else
              Outcome := X.XPathCode;
        end;
      finally
        Expr.Free;
      end;
      CheckEqualsStr('unsupported', Outcome, 'format token ' + IntToStr(Unsupported[I]));
    end;
    Expr := TLandrixXmlXPathExpression.Create(U('format-integer(1234, codepoints-to-string(64500))'), Context);
    try
      CheckEqualsUtf8(U('1234'), Evaluator.EvaluateStringUtf8(Expr, 0), 'a letter above U+1100');
    finally
      Expr.Free;
    end;
    { z repeats itself: digits beyond 9999 (Saxon would write the letter
      that many times) }
    Expr := TLandrixXmlXPathExpression.Create(U('format-integer(9223372036854775807, ''z'') || ' +
      'format-integer(-10000, ''Z'') || format-integer(4, ''z'')'), Context);
    try
      CheckEqualsUtf8(U('9223372036854775807-10000zzzz'), Evaluator.EvaluateStringUtf8(Expr, 0), 'z beyond 9999');
    finally
      Expr.Free;
    end;
  finally
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ nesting limits instead of a stack overflow: parentheses and unary signs
  (parser), a long chain (depth of the expression tree), a chain of lazily
  evaluated variables (evaluator) }
procedure TestNestingLimits;
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  S: string;
  I: Integer;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  try
    Tree.LoadFromUtf8('<r/>');
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    { the parser stops by the stack it used: about 125 levels with
      Delphi 6, 3000 levels with the other compilers }
    CheckEqualsStr('ok', NestingOutcome(StringOfChar('(', 50) + '1' + StringOfChar(')', 50), Evaluator),
      '50 parentheses');
    CheckEqualsStr('limit', NestingOutcome(StringOfChar('(', 3100) + '1' + StringOfChar(')', 3100), Evaluator),
      '3100 parentheses');
    CheckEqualsStr('limit', NestingOutcome(StringOfChar('-', 3100) + '1', Evaluator), '3100 signs');
    CheckEqualsStr('limit', NestingOutcome(StringOfChar('(', 100000) + '1' + StringOfChar(')', 100000), Evaluator),
      '100000 parentheses');
    { the parser limits the depth of the tree to 1000 (the evaluator's
      MaxStackBytes may stop it earlier) }
    S := '1';
    for I := 1 to 500 do
      S := S + '+1';
    CheckEqualsStr('ok', NestingOutcome(S, Evaluator), '500 additions');
    for I := 1 to 600 do
      S := S + '+1';
    CheckEqualsStr('limit', NestingOutcome(S, Evaluator), '1100 additions');
    S := 'for $a in 1';
    for I := 1 to 1100 do
      S := S + ', $a' + IntToStr(I) + ' in 1';
    CheckEqualsStr('limit', NestingOutcome(S + ' return 1', Evaluator), '1100 for bindings');
    S := 'let $v0 := 1';
    for I := 1 to 3100 do
      S := S + ', $v' + IntToStr(I) + ' := $v' + IntToStr(I - 1);
    CheckEqualsStr('limit', NestingOutcome(S + ' return $v3100', Evaluator), 'a chain of 3100 variables');
    CheckEqualsStr('ok', NestingOutcome(S + ' return $v500', Evaluator), 'a chain of 500 variables');
  finally
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ fn:lang in both profiles: XPath 2.0 folds case as Unicode's caseless
  match (the sharp s is ss), Saxon as Java's equalsIgnoreCase (dotless i
  equals dotted capital I). A document added later is available at once
  (no kept value of doc-available). }
procedure TestLangAndDocuments;
const
  Cases: array[0..7, 0..2] of string = (
    ('lang(''it'', /r/b)', 'xs:boolean false', 'xs:boolean true'),
    ('lang(codepoints-to-string(7838), /r)', 'xs:boolean true', 'xs:boolean true'),
    ('lang(''ss'', /r)', 'xs:boolean true', 'xs:boolean false'),
    ('lang(''SS-X'', /r)', 'xs:boolean true', 'xs:boolean false'),
    ('lang(codepoints-to-string(223), /r)', 'xs:boolean true', 'xs:boolean true'),
    ('lang(codepoints-to-string((305, 116)), /r/a)', 'xs:boolean false', 'xs:boolean true'),
    ('lang(''it'', /r/a)', 'xs:boolean false', 'xs:boolean true'),
    ('lang(''de'', /r/a)', 'xs:boolean false', 'xs:boolean false'));
var
  Tree, Late, Later: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr, Bound: TLandrixXmlXPathExpression;
  Context: TLandrixXmlXPathStaticContext;
  I: Integer;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Late := TLandrixXmlXPathTree.Create;
  Later := TLandrixXmlXPathTree.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Context := TLandrixXmlXPathStaticContext.Create;
  Expr := nil;
  Bound := nil;
  try
    { the sharp s and the dotted capital I }
    Tree.LoadFromUtf8(U('<r xml:lang="&#223;-x"><a xml:lang="&#304;t"/><b xml:lang="&#305;t"/></r>'));
    for I := 0 to High(Cases) do
    begin
      CheckEqualsUtf8(U(Cases[I][1]), ProfileResult(U(Cases[I][0]), xppXPath20, Evaluator), 'XPath 2.0: ' + Cases[I][0]);
      CheckEqualsUtf8(U(Cases[I][2]), ProfileResult(U(Cases[I][0]), xppXPath31, Evaluator), 'Saxon: ' + Cases[I][0]);
    end;
    Expr := TLandrixXmlXPathExpression.Create(U('doc-available(''late.xml'')'), nil);
    CheckEqualsStr('false', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'not added yet');
    Late.LoadFromUtf8(U('<late/>'));
    Evaluator.AddDocument(U('late.xml'), Late);
    CheckEqualsStr('true', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'added afterwards');
    { a lazy variable read before is evaluated again }
    Evaluator.SetGlobalCount(1);
    Bound := TLandrixXmlXPathExpression.Create(U('doc-available(''later.xml'')'), nil);
    Evaluator.BindLazy(0, Bound, 0);
    Context.DeclareVariable(U('v'));
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('$v'), Context);
    CheckEqualsStr('false', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'variable: not added yet');
    Later.LoadFromUtf8(U('<later/>'));
    Evaluator.AddDocument(U('later.xml'), Later);
    CheckEqualsStr('true', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'variable: added afterwards');
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('document-uri(doc(''late.xml''))'), nil);
    CheckEqualsStr('late.xml', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'its URI');
  finally
    Expr.Free;
    Bound.Free;
    Context.Free;
    Evaluator.Free;
    Later.Free;
    Late.Free;
    Tree.Free;
  end;
end;

{ The implicit time zone and the current dateTime: defaults, changes
  after a first evaluation (kept values and lazy variables are dropped),
  a set and a cleared clock; years before 1 in XPath 2.0. }
procedure TestDateContext;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Lazy, Expr: TLandrixXmlXPathExpression;
  Slot: Integer;
  D: TLandrixXmlXsdDateTime;
  Raised: Boolean;

  function Eval(const Text: string): string;
  var
    E: TLandrixXmlXPathExpression;
  begin
    E := TLandrixXmlXPathExpression.Create(U(Text), Context);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(E, 0));
    finally
      E.Free;
    end;
  end;

  { the XPath error code of Text, '' if there is none }
  function ErrorOf(const Text: string): string;
  begin
    Result := '';
    try
      Eval(Text);
    except
      on E: ELandrixXmlXPathError do
        Result := E.XPathCode;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Context.Profile := xppXPath20;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Lazy := nil;
  Expr := nil;
  try
    Tree.LoadFromUtf8(U('<r/>'));
    Slot := Context.DeclareVariable(U('zone'));
    Lazy := TLandrixXmlXPathExpression.Create(U('implicit-timezone()'), Context);
    Evaluator.SetGlobalCount(1);
    Evaluator.SetFrameSize(Context.VariableCount);
    Evaluator.BindLazy(Slot, Lazy, 0);
    CheckEquals(0, Evaluator.ImplicitTimeZone, 'default UTC');
    CheckEqualsStr('PT0S', Eval('implicit-timezone()'), 'implicit-timezone()');
    CheckEqualsStr('PT0S', Eval('$zone'), 'a lazy variable');
    CheckEqualsStr('true', Eval('xs:dateTime(''2024-01-01T10:00:00'') eq xs:dateTime(''2024-01-01T10:00:00Z'')'),
      'no time zone is UTC');
    Evaluator.ImplicitTimeZone := 60;
    CheckEqualsStr('PT1H', Eval('implicit-timezone()'), 'the kept value is dropped');
    CheckEqualsStr('PT1H', Eval('$zone'), 'the lazy variable is evaluated again');
    CheckEqualsStr('true', Eval('xs:dateTime(''2024-01-01T10:00:00'') eq xs:dateTime(''2024-01-01T09:00:00Z'')'),
      'compared in +01:00');
    CheckEqualsStr('PT1H', Eval('xs:dateTime(''2024-01-01T10:00:00'') - xs:dateTime(''2024-01-01T08:00:00Z'')'),
      'subtracted in +01:00');
    CheckEqualsStr('2024-01-01T10:00:00+01:00', Eval('adjust-dateTime-to-timezone(xs:dateTime(''2024-01-01T10:00:00''))'),
      'adjusted to the implicit time zone');
    Raised := False;
    try
      Evaluator.ImplicitTimeZone := 841;
    except
      on ELandrixXmlError do
        Raised := True;
    end;
    Check(Raised, 'more than 14 hours');
    D.Year := 2024;
    D.Month := 2;
    D.Day := 30;
    D.Hour := 0;
    D.Minute := 0;
    D.Second := LandrixXmlDecimalZero;
    D.HasTimeZone := False;
    D.TimeZone := 0;
    Raised := False;
    try
      Evaluator.CurrentDateTime := D;
    except
      on ELandrixXmlError do
        Raised := True;
    end;
    Check(Raised, 'February 30 is no clock');
    CheckEquals(60, Evaluator.ImplicitTimeZone, 'unchanged after the error');
    { a set clock, with its time zone adjusted to the implicit one }
    D.Year := 2024;
    D.Month := 12;
    D.Day := 31;
    D.Hour := 23;
    D.Minute := 30;
    D.Second := LandrixXmlParseDecimal(U('15.5'));
    D.HasTimeZone := True;
    D.TimeZone := 0;
    Evaluator.CurrentDateTime := D;
    CheckEqualsStr('2025-01-01T00:30:15.5+01:00', Eval('current-dateTime()'), 'the set clock');
    CheckEqualsStr('2025-01-01+01:00', Eval('current-date()'), 'its date');
    CheckEqualsStr('00:30:15.5+01:00', Eval('current-time()'), 'its time');
    CheckEqualsStr('true', Eval('current-dateTime() eq current-dateTime()'), 'stable');
    D := Evaluator.CurrentDateTime;
    CheckEquals(2025, D.Year, 'read back in the implicit time zone');
    Evaluator.ImplicitTimeZone := -300;
    CheckEqualsStr('2024-12-31T18:30:15.5-05:00', Eval('current-dateTime()'), 'the same instant in -05:00');
    D.HasTimeZone := False;
    D.Year := 2030;
    Evaluator.CurrentDateTime := D;
    CheckEqualsStr('2030-01-01T00:30:15.5-05:00', Eval('current-dateTime()'), 'a clock without time zone gets it');
    Evaluator.ClearCurrentDateTime;
    Check(StrToInt(Eval('year-from-date(current-date())')) >= 2026, 'the system clock after clearing');
    CheckEqualsStr('-PT5H', Eval('timezone-from-dateTime(current-dateTime())'), 'with the implicit time zone');
    { XML Schema 1.0 years: no year 0 }
    CheckEqualsStr('-0001-12-31', Eval('xs:date(''0001-01-01'') - xs:dayTimeDuration(''P1D'')'), 'before year 1');
    CheckEqualsStr('0001-01-01', Eval('xs:date(''-0001-12-31'') + xs:dayTimeDuration(''P1D'')'), 'after year -1');
    CheckEqualsStr('0001-01-01', Eval('xs:date(''-0001-01-01'') + xs:yearMonthDuration(''P1Y'')'), 'a year after -1');
    CheckEqualsStr('-0001-03-01', Eval('xs:date(''-0001-02-28'') + xs:dayTimeDuration(''P1D'')'),
      '-0001 is no leap year (the rule on the signed year, as the parser)');
    CheckEqualsStr('-0004-02-29', Eval('xs:date(''-0004-02-28'') + xs:dayTimeDuration(''P1D'')'), '-0004 is one');
    CheckEqualsStr('-0004-02-29', Eval('xs:date(''-0004-02-29'') + xs:yearMonthDuration(''P0M'')'), 'and stays');
    CheckEqualsStr('P1D', Eval('xs:date(''-0004-03-01'') - xs:date(''-0004-02-29'')'), 'a day apart');
    CheckEqualsStr('P365D', Eval('xs:date(''0001-01-01'') - xs:date(''-0001-01-01'')'), 'the year -1 has 365 days');
    CheckEqualsStr('-0002-12-31', Eval('xs:date(''-0001-01-01'') - xs:dayTimeDuration(''P1D'')'), 'the year before -1');
    CheckEqualsStr('true', Eval('xs:dateTime(''-0004-02-28T24:00:00'') eq ' +
      'xs:dateTime(''-0004-02-28T23:59:59'') + xs:dayTimeDuration(''PT1S'')'), '24:00:00 agrees with the arithmetic');
    CheckEqualsStr('0001-01-01T00:00:00', Eval('xs:dateTime(''-0001-12-31T24:00:00'')'), 'no year 0 after 24:00:00');
    CheckEqualsStr('15:30:07', Eval('xs:time(''00:00:00'') + xs:dayTimeDuration(''PT1S'') * 9223372036854775807'),
      'a huge duration on a time');
    CheckEqualsStr('FODT0001', ErrorOf('xs:date(''1970-01-01'') - xs:dayTimeDuration(''PT1S'') * 9223372036854775807'),
      'far before the first year');
    CheckEqualsStr('FODT0001', ErrorOf('xs:date(''-2147483648-06-01'')'), 'the year -2^31');
    CheckEqualsStr('FODT0001', ErrorOf('xs:dateTime(''2147483647-12-31T24:00:00'')'), 'the last year ends');
    CheckEqualsStr('FORG0001', ErrorOf('xs:date(''02147483648-01-01'')'), 'a leading zero');
    CheckEqualsStr('FODT0001', ErrorOf('xs:date(''-99999999996-02-29'')'), 'a large leap year');
    CheckEqualsStr('-0044', Eval('substring(string(xs:date(''-0044-03-15'')), 1, 5)'), 'negative years keep their text');
    Expr := TLandrixXmlXPathExpression.Create(U('xs:date(''2147483647-12-31'') + xs:dayTimeDuration(''P1D'')'), Context);
    Raised := False;
    try
      Evaluator.EvaluateStringUtf8(Expr, 0);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode = 'FODT0001';
    end;
    Check(Raised, 'year overflow FODT0001');
  finally
    Expr.Free;
    Lazy.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ The limits of durations where Saxon's own results are wrong (its
  canonical form overflows), in both profiles. }
procedure TestDurationLimits;
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Profile: TLandrixXmlXPathProfile;

  procedure Expect(const Expr, Want: string);
  begin
    Check(ProfileResult(U(Expr), Profile, Evaluator) = U(Want), Expr + ': ' +
      LandrixXmlUtf8ToString(ProfileResult(U(Expr), Profile, Evaluator)));
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  try
    Tree.LoadFromUtf8(U('<r/>'));
    for Profile := Low(TLandrixXmlXPathProfile) to High(TLandrixXmlXPathProfile) do
    begin
      Expect('xs:dayTimeDuration(''PT1S'') * -9223372036854775807',
        'xs:dayTimeDuration -P106751991167300DT15H30M7S');
      Expect('xs:dayTimeDuration(''PT1S'') * -9223372036854775808', 'error FODT0002');
      Expect('xs:dayTimeDuration(''-PT1S'') * 9223372036854775808', 'error FODT0002');
      Expect('days-from-duration(xs:dayTimeDuration(''PT1S'') * 9223372036854775807)', 'xs:integer 106751991167300');
      Expect('xs:dayTimeDuration(''P2147483647D'') + xs:dayTimeDuration(''P2147483647D'')',
        'xs:dayTimeDuration P4294967294D');
      Expect('xs:yearMonthDuration(''P2147483647M'') + xs:yearMonthDuration(''P1M'')', 'error FODT0002');
      Expect('xs:yearMonthDuration(''-P2147483647M'') - xs:yearMonthDuration(''P1M'')', 'error FODT0002');
      Expect('xs:date(''2000-01-01'') + xs:dayTimeDuration(''P1D'')', 'xs:date 2000-01-02');
    end;
  finally
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ round-half-to-even and round with a precision beyond Integer or far
  below the digits of a large value (Saxon crashes on these). }
procedure TestPrecisionLimits;
const
  { 10^100001 }
  Big = 'xs:integer(concat(''1'', string-join(for $i in 1 to 100001 return ''0'', '''')))';
  { 10^1000000, the largest exponent of a decimal }
  Huge = 'xs:integer(concat(''1'', string-join(for $i in 1 to 1000000 return ''0'', '''')))';
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Profile: TLandrixXmlXPathProfile;

  procedure Expect(const Expr, Want: string);
  begin
    Check(ProfileResult(U(Expr), Profile, Evaluator) = U(Want), Expr + ': ' +
      LandrixXmlUtf8ToString(ProfileResult(U(Expr), Profile, Evaluator)));
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  try
    Tree.LoadFromUtf8(U('<r/>'));
    for Profile := Low(TLandrixXmlXPathProfile) to High(TLandrixXmlXPathProfile) do
    begin
      Expect('round-half-to-even(' + Big + ', -100002) eq 0', 'xs:boolean true');
      Expect('round-half-to-even(' + Big + ', -2147483649) eq 0', 'xs:boolean true');
      Expect('round-half-to-even(' + Big + ', -100001) eq ' + Big, 'xs:boolean true');
      Expect('round-half-to-even(' + Huge + ', -2147483649) eq 0', 'xs:boolean true');
      Expect('round-half-to-even(' + Huge + ', -1000001) eq 0', 'xs:boolean true');
      Expect('round-half-to-even(' + Huge + ', -1000002) eq 0', 'xs:boolean true');
      Expect('round-half-to-even(0.4, -1) eq 0', 'xs:boolean true');
      Expect('round-half-to-even(65, -2)', 'xs:integer 100');
      Expect('round-half-to-even(-65, -3)', 'xs:integer 0');
      Expect('round-half-to-even(3.5, -99999999999999999999)', 'xs:decimal 0');
      Expect('round-half-to-even(-35, -9223372036854775808)', 'xs:integer 0');
      Expect('round-half-to-even(3.5E0, -4294967296)', 'xs:double 0');
      Expect('round-half-to-even(2.5, 9223372036854775808)', 'xs:decimal 2.5');
    end;
  finally
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ tests/data/xpath/profiles.txt: each row in both profiles; a row that
  does not differ is an error of the table. }
procedure TestProfiles;
var
  Rows, F: TLandrixXmlUtf8Array;
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  I, Count: Integer;
  Where: string;
begin
  F := nil;
  Rows := Lines(IncludeTrailingPathDelimiter(RepositoryRoot) + 'tests' + PathDelim + 'data' + PathDelim + 'xpath' +
    PathDelim + 'profiles.txt');
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  Count := 0;
  try
    Tree.LoadFromUtf8('<r/>');
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    for I := 0 to Integer(Length(Rows)) - 1 do
      if (Rows[I] <> '') and (Rows[I][1] <> '#') then
      begin
        F := Fields(Rows[I]);
        Where := LandrixXmlUtf8ToString(F[0]);
        Check(Length(F) = 4, Where + ': four fields');
        if Length(F) <> 4 then
          Continue;
        Inc(Count);
        Check(F[1] <> F[2], Where + ': the profiles differ');
        CheckEqualsUtf8(F[1], ProfileResult(F[0], xppXPath20, Evaluator), Where + ' (XPath 2.0)');
        CheckEqualsUtf8(F[2], ProfileResult(F[0], xppXPath31, Evaluator), Where + ' (Saxon)');
      end;
    Check(Count >= 10, 'rows present');
  finally
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ Values the profiles agree on although Saxon has others (the marks
  double-to-integer, float-rounding, seconds-component and
  regex-class-case; tests/data/xpath/exactvalues and regexcase check the
  Saxon profile against Saxon) }
procedure TestSameInBothProfiles;
const
  Cases: array[0..8, 0..1] of string = (
    ('xs:integer(xs:double(''9.223372036854775808E18''))', 'xs:integer 9223372036854775808'),
    ('xs:double(''9.223372036854775808E18'') idiv 1', 'xs:integer 9223372036854775808'),
    ('xs:integer(xs:float(''1e20''))', 'xs:integer 100000002004087734272'),
    ('xs:float(''1.00000005960464477539062500000001'')', 'xs:float 1.0000001'),
    ('xs:float(1.00000005960464477539062500000001)', 'xs:float 1.0000001'),
    ('xs:float(''1.0000001'') eq 1.00000005960464477539062500000001', 'xs:boolean true'),
    ('seconds-from-time(xs:time(''10:00:00.0000005''))', 'xs:decimal 0.0000005'),
    ('matches(''A'', ''^[a-]$'', ''i'')', 'xs:boolean true'),
    ('matches(''A'', ''^[a-[x]]$'', ''i'')', 'xs:boolean true'));
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  I: Integer;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  try
    Tree.LoadFromUtf8('<r/>');
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    for I := 0 to High(Cases) do
    begin
      CheckEqualsUtf8(U(Cases[I][1]), ProfileResult(U(Cases[I][0]), xppXPath20, Evaluator),
        Cases[I][0] + ' (XPath 2.0)');
      CheckEqualsUtf8(U(Cases[I][1]), ProfileResult(U(Cases[I][0]), xppXPath31, Evaluator),
        Cases[I][0] + ' (Saxon profile)');
    end;
  finally
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ The XPath 3.1 functions whose results are implementation-defined or
  where this library has a limit of its own (tests/data/xpath/functions31
  holds the cases checked with Saxon): the default language is always
  'en', no environment variable is shown, the fractional seconds of
  parse-ietf-date() are kept as those of xs:dateTime, and the context
  item forms are evaluated again for every context node. }
procedure TestFunctions31;
const
  Cases: array[0..15, 0..1] of string = (
    ('default-language()', 'xs:language en'),
    ('default-language#0()', 'xs:language en'),
    ('function-lookup(QName("http://www.w3.org/2005/xpath-functions", "default-language"), 0)()', 'xs:language en'),
    ('count(environment-variable("PATH"))', 'xs:integer 0'),
    ('count(environment-variable("Path"))', 'xs:integer 0'),
    ('count(environment-variable#1("PATH"))', 'xs:integer 0'),
    ('environment-variable(())', 'error XPTY0004'),
    ('count(available-environment-variables())', 'xs:integer 0'),
    ('count(available-environment-variables#0())', 'xs:integer 0'),
    ('parse-ietf-date("1 feb 2024 10:00:00.1234567890123 GMT")', 'xs:dateTime 2024-02-01T10:00:00.1234567890123Z'),
    ('parse-ietf-date("29 feb 0000 10:00")', 'xs:dateTime 0000-02-29T10:00:00Z'),
    ('collation-key("a", "http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive")',
    'xs:base64Binary QQ=='),
    ('uri-collection("http://example.com/c")', 'error FODC0002'),
    ('count(//*[nilled() = false()])', 'xs:integer 3'),
    ('for $n in //* return count($n/element-with-id("x"))', 'xs:integer 1 | xs:integer 1 | xs:integer 1'),
    ('apply(function($x) { $x }, [.]) is /', 'xs:boolean true'));
  NewForms: array[0..9] of string = ('nilled()', 'document-uri()', 'apply(1, 2)', 'default-language()',
    'environment-variable("a")', 'available-environment-variables()', 'element-with-id("x")',
    'collation-key("a")', 'parse-ietf-date("1 feb 2024 10:00")', 'uri-collection()');
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  I: Integer;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := nil;
  Expr := nil;
  try
    Tree.LoadFromUtf8('<r xml:id="r"><a xml:id="x"/><b/></r>');
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    for I := 0 to High(Cases) do
      CheckEqualsUtf8(U(Cases[I][1]), ProfileResult(U(Cases[I][0]), xppXPath31, Evaluator), Cases[I][0]);
    { XPath 3.0 and 3.1 only }
    for I := 0 to High(NewForms) do
      CheckEqualsUtf8('error XPST0017', ProfileResult(U(NewForms[I]), xppXPath20, Evaluator), NewForms[I] + ' (XPath 2.0)');
    { one expression on the document node (0) and on r (1): no value of
      the first evaluation is kept for the second }
    Context.Profile := xppXPath31;
    Expr := TLandrixXmlXPathExpression.Create('count(nilled()), count(element-with-id("x")/..[. is root()/*])',
      Context);
    CheckEqualsStr('0 1', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'nilled() of the document node');
    CheckEqualsStr('1 1', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 1)), 'nilled() of an element');
    CheckEqualsStr('0 1', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'nilled() of the document again');
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create('let $f := nilled#0 return count($f())', Context);
    CheckEqualsStr('0', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0)), 'nilled#0 of the document node');
    CheckEqualsStr('1', LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 1)), 'nilled#0 of an element');
  finally
    Expr.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ tests/data/xpath/compat10.txt: each row without and with XPath 1.0
  compatibility mode (Saxon profile) }
procedure TestXPath10Compatible;
var
  Rows, F: TLandrixXmlUtf8Array;
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  I, Count: Integer;
  Where: string;
begin
  F := nil;
  Rows := Lines(IncludeTrailingPathDelimiter(RepositoryRoot) + 'tests' + PathDelim + 'data' + PathDelim + 'xpath' +
    PathDelim + 'compat10.txt');
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  Count := 0;
  try
    Tree.LoadFromUtf8('<d><x>1</x><x>2</x><e/></d>');
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    for I := 0 to Integer(Length(Rows)) - 1 do
      if (Rows[I] <> '') and (Rows[I][1] <> '#') then
      begin
        F := Fields(Rows[I]);
        Where := LandrixXmlUtf8ToString(F[0]);
        Check(Length(F) = 3, Where + ': three fields');
        if Length(F) <> 3 then
          Continue;
        Inc(Count);
        CheckEqualsUtf8(F[1], ModeResult(F[0], xppXPath31, False, Evaluator), Where + ' (XPath 2.0)');
        CheckEqualsUtf8(F[2], ModeResult(F[0], xppXPath31, True, Evaluator), Where + ' (XPath 1.0 compatible)');
      end;
    Check(Count >= 50, 'rows present');
    { compatibility mode: an error in the left operand of and/or is raised
      (XPath 2.0, 3.6); without it the other operand may decide }
    CheckEqualsUtf8(U('error FOER0000'), ModeResult(U('error() or true()'), xppXPath20, True, Evaluator),
      'compatible: error() or true()');
    CheckEqualsUtf8(U('error FOER0000'), ModeResult(U('error() and false()'), xppXPath20, True, Evaluator),
      'compatible: error() and false()');
    CheckEqualsUtf8(U('xs:boolean true'), ModeResult(U('error() or true()'), xppXPath20, False, Evaluator),
      'not compatible: error() or true()');
    CheckEqualsUtf8(U('xs:boolean true'), ModeResult(U('error() or true()'), xppXPath31, True, Evaluator),
      'Saxon, compatible: error() or true() (Saxon HE 12.9)');
    { "/" with an atomic context item is a type error }
    CheckEqualsUtf8(U('error XPTY0020'), ModeResult(U('(1)[/]'), xppXPath31, False, Evaluator), '(1)[/]');
    CheckEqualsUtf8(U('error XPTY0020'), ModeResult(U('(1)[//x]'), xppXPath31, False, Evaluator), '(1)[//x]');
  finally
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ Lazily bound variables after ClearCache, a slot of an unknown variable,
  the regular expression cache beyond its size. }
procedure TestEvaluatorReviewEdges;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  CountA, Expr: TLandrixXmlXPathExpression;
  N, I: Integer;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  CountA := nil;
  Expr := nil;
  try
    Tree.LoadFromUtf8(U('<r><a/></r>'));
    N := Context.DeclareVariable(U('n'));
    Evaluator.SetGlobalCount(1);
    CountA := TLandrixXmlXPathExpression.Create(U('count(//a)'), nil);
    Evaluator.BindLazy(N, CountA, 0);
    Expr := TLandrixXmlXPathExpression.Create(U('$n'), Context);
    CheckEqualsUtf8(U('1'), Evaluator.EvaluateStringUtf8(Expr, 0), 'lazy $n');
    Tree.LoadFromUtf8(U('<r><a/><a/></r>'));
    Evaluator.ClearCache;
    Evaluator.BindLazy(N, CountA, 0);
    CheckEqualsUtf8(U('2'), Evaluator.EvaluateStringUtf8(Expr, 0), 'lazy $n bound again after ClearCache');
    { a regex in the replacement of replace: the regex of replace itself
      stays valid even if the cache starts over meanwhile }
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('replace(''ab'', ''a'', ' +
      'string(count(for $i in 1 to 1100 return matches(''x'', concat(''x|'', $i)))))'), nil);
    CheckEqualsUtf8(U('1100b'), Evaluator.EvaluateStringUtf8(Expr, 0), 'regex calls inside the replacement');
    try
      Evaluator.BindString(Context.FindVariable(U(''), U('unknown')), U('x'));
      FailNotRaised('ELandrixXmlError for slot -1');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecInvalidArgument), Ord(E.Code), 'slot -1');
    end;
    Expr.Free;
    Expr := nil;
    for I := 0 to 1100 do
    begin
      Expr := TLandrixXmlXPathExpression.Create(U('matches(''a' + IntToStr(I) + ''', ''^a' + IntToStr(I) + '$'')'),
        nil);
      Check(Evaluator.EvaluateBoolean(Expr, 0), 'pattern ' + IntToStr(I));
      Expr.Free;
      Expr := nil;
    end;
    Expr := TLandrixXmlXPathExpression.Create(U('matches(''a5'', ''^a5$'') and not(matches(''a5'', ''^a6$''))'), nil);
    Check(Evaluator.EvaluateBoolean(Expr, 0), 'patterns compiled again after the cache started over');
  finally
    Expr.Free;
    CountA.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ Function edge cases from the review (Saxon HE 12.9 where the profiles
  agree with it): the zero of sum is checked for any input, a literal ()
  as precision of the rounding functions is an error, sum promotes all
  values before adding in the
  XPath 2.0 profile, a literal () in XPath 1.0 compatibility mode and dot
  segments of resolve-uri (RFC 3986 5.4) and an untypedAtomic compared
  with an xs:anyURI (cast to it, which collapses white space). }
procedure TestFunctionReviewEdges;
const
  Cases: array[0..31, 0..3] of string = (
    ('s', '0', 'sum(1, (2, 3))', 'XPTY0004'),
    ('s', '0', 'sum((), (2, 3))', 'XPTY0004'),
    ('s', '0', 'sum((), 5)', '5'),
    ('s', '0', 'count(avg(()))', '0'),
    ('s', '0', 'round-half-to-even((), ())', 'XPTY0004'),
    ('s', '0', 'round((), ())', 'XPTY0004'),
    ('2', '0', 'round-half-to-even((), ())', 'XPTY0004'),
    ('2', '0', 'sum((xs:float(''3e38''), xs:float(''3e38''), 0e0)) lt 1e39', 'true'),
    ('2', '0', 'avg((xs:float(''3e38''), xs:float(''3e38''), 0e0)) lt 1e39', 'true'),
    ('s', '0', 'string(sum((xs:float(''3e38''), xs:float(''3e38''), 0e0)))', 'INF'),
    ('2', '1', 'count(compare((), ''a''))', '0'),
    ('2', '1', 'compare(//none, ''a'')', '-1'),
    ('2', '1', 'replace(''abc'', ''b'', ())', 'XPTY0004'),
    ('s', '0', 'resolve-uri(''../../../g'', ''http://a/b/c/d;p?q'')', 'http://a/g'),
    ('s', '0', 'resolve-uri(''./g/.'', ''http://a/b/c/d;p?q'')', 'http://a/b/c/g/'),
    ('s', '0', 'resolve-uri(''g;x=1/../y'', ''http://a/b/c/d;p?q'')', 'http://a/b/c/y'),
    ('s', '0', 'resolve-uri(''/./g/..'', ''http://a/b/c/d;p?q'')', 'http://a/'),
    ('2', '0', 'sum((16777217, -16777216, xs:float(0)))', '0'),
    ('s', '0', 'count(round-half-to-even(//none, //none))', '0'),
    ('2', '0', 'count(round-half-to-even(//none, //none))', 'XPTY0004'),
    ('2', '0', 'count(round-half-to-even(//none, 2))', '0'),
    ('s', '0', 'xs:untypedAtomic('' urn:test '') = xs:anyURI(''urn:test'')', 'true'),
    ('2', '0', 'xs:anyURI(''a b'') != xs:untypedAtomic(''a  b'')', 'false'),
    ('s', '0', 'xs:untypedAtomic('' urn:test '') = '' urn:test ''', 'true'),
    ('2', '0', 'xs:untypedAtomic(''%zz'') = xs:anyURI(''urn:a'')', 'FORG0001'),
    ('s', '0', 'count(/r/e[@u = xs:anyURI(''urn:a'')])', '16'),
    ('s', '0', 'count(/r/e[@u = xs:anyURI(''urn:a'') and true()])', '16'),
    ('s', '0', 'format-date(xs:date(''6000000-01-01''), ''[F]'')', 'Saturday'),
    ('s', '0', 'format-date(xs:date(''2024-05-21''), ''[Y01,2-4]'')', '2024'),
    ('s', '0', 'format-date(xs:date(''6000000-12-31''), ''[W]/[d]'')', '52/366'),
    ('s', '0', 'format-date(xs:date(''-6000001-01-01''), ''[F]'')', 'Friday'),
    { an ordinary error whose message has the words of a limit stop: the
      other operand still decides }
    ('s', '0', 'format-date(xs:date(''2026-01-01''), ''[Y]'', (), ''user functions nested'', ()) or true()',
      'true'));
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  I: Integer;
  Xml: string;

  function Run(const Profile, Compatible, Text: string): string;
  var
    Context: TLandrixXmlXPathStaticContext;
    Expr: TLandrixXmlXPathExpression;
  begin
    Context := TLandrixXmlXPathStaticContext.Create;
    Expr := nil;
    try
      if Profile = '2' then
        Context.Profile := xppXPath20
      else
        Context.Profile := xppXPath31;
      Context.XPath10Compatible := Compatible = '1';
      try
        Expr := TLandrixXmlXPathExpression.Create(U(Text), Context);
        Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0));
      except
        on X: ELandrixXmlXPathError do
          Result := X.XPathCode;
      end;
    finally
      Expr.Free;
      Context.Free;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  try
    { 16 elements: enough for the attribute index of a keyed step }
    Xml := '<r>';
    for I := 1 to 16 do
      Xml := Xml + '<e u=" urn:a "/>';
    Tree.LoadFromUtf8(U(Xml + '</r>'));
    for I := Low(Cases) to High(Cases) do
      CheckEqualsStr(Cases[I, 3], Run(Cases[I, 0], Cases[I, 1], Cases[I, 2]), Cases[I, 2]);
  finally
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ Arguments of a user function f:id($x) (an identity) in XPath 1.0
  compatibility mode, as Saxon converts them: the caller's mode decides,
  not that of the function body; results checked with Saxon HE 12.9. }
procedure TestUserFunction10;
const
  Cases: array[0..19, 0..2] of string = (
    ('xs:double', 'f:id(''7'') instance of xs:double', 'true'),
    ('xs:double', 'f:id(//x)', '1'),
    ('xs:double', 'f:id(true())', '1'),
    ('xs:double', 'f:id(''abc'')', 'NaN'),
    ('xs:double', 'f:id(xs:date(''2020-01-01''))', 'NaN'),
    ('xs:double?', 'f:id(//none)', 'NaN'),
    ('xs:float', 'f:id(''7'')', 'XPTY0004'),
    ('xs:integer', 'f:id(''7'')', 'XPTY0004'),
    ('xs:decimal', 'f:id(''7'')', 'XPTY0004'),
    ('xs:integer', 'f:id(//x)', '1'),
    ('xs:decimal?', 'f:id(//x)', '1'),
    ('xs:string', 'f:id(xs:token(''abc'')) instance of xs:token', 'true'),
    ('xs:string', 'f:id(5)', '5'),
    ('xs:string?', 'f:id(())', ''),
    ('xs:string', 'f:id(xs:anyURI(''u'')) instance of xs:anyURI', 'false'),
    ('xs:anyAtomicType', 'f:id(//x) instance of xs:untypedAtomic', 'true'),
    ('node()', 'count(f:id(//x))', '1'),
    ('xs:string*', 'count(f:id(//x))', '2'),
    ('xs:string', 'f:id(//none)', ''),
    ('xs:string?', 'count(f:id(//none))', '1'));
var
  Tree: TLandrixXmlXPathTree;
  Context, Context20, FnContext: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Body: TLandrixXmlXPathExpression;
  Def: TLandrixXmlXPathFunctionDef;
  Functions: TList;
  I: Integer;

  function Run(C: TLandrixXmlXPathStaticContext; const Text: string): string;
  var
    Expr: TLandrixXmlXPathExpression;
  begin
    Expr := TLandrixXmlXPathExpression.Create(U(Text), C);
    try
      try
        Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0));
      except
        on X: ELandrixXmlXPathError do
          Result := X.XPathCode;
      end;
    finally
      Expr.Free;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Context20 := TLandrixXmlXPathStaticContext.Create;
  FnContext := TLandrixXmlXPathStaticContext.Create;
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Functions := TList.Create;
  Def := TLandrixXmlXPathFunctionDef.Create;
  Body := nil;
  try
    Tree.LoadFromUtf8(U('<d><x>1</x><x>2</x></d>'));
    SetLength(Def.ParamSlots, 1);
    SetLength(Def.ParamTypes, 1);
    Def.ParamSlots[0] := FnContext.DeclareVariable(U('x'));
    { the body without compatibility mode: the caller's mode counts }
    Body := TLandrixXmlXPathExpression.Create(U('$x'), FnContext);
    Def.Body := Body;
    Def.FrameSize := FnContext.VariableCount;
    Def.Name := 'f:id';
    Functions.Add(Def);
    Context.Profile := xppXPath31;
    Context.XPath10Compatible := True;
    Context.AddNamespace(U('f'), U('urn:f'));
    Context.DeclareFunction(U('urn:f'), U('id'), 1);
    Context20.Profile := xppXPath31;
    Context20.AddNamespace(U('f'), U('urn:f'));
    Context20.DeclareFunction(U('urn:f'), U('id'), 1);
    Evaluator.Functions := Functions;
    Evaluator.SetFrameSize(Context.VariableCount);
    for I := 0 to High(Cases) do
    begin
      Def.ParamTypes[0] := LandrixXmlXPathParseSequenceType(U(Cases[I, 0]), FnContext);
      CheckEqualsStr(Cases[I, 2], Run(Context, Cases[I, 1]), Cases[I, 0] + ': ' + Cases[I, 1]);
    end;
    { a caller without the mode: no conversion }
    Def.ParamTypes[0] := LandrixXmlXPathParseSequenceType(U('xs:double'), FnContext);
    CheckEqualsStr('XPTY0004', Run(Context20, 'f:id(''7'')'), 'XPath 2.0 caller');
    Def.ParamTypes[0] := LandrixXmlXPathParseSequenceType(U('xs:string'), FnContext);
    CheckEqualsStr('XPTY0004', Run(Context20, 'f:id(//x)'), 'XPath 2.0 caller, two items');
  finally
    Body.Free;
    Def.Free;
    Functions.Free;
    Evaluator.Free;
    FnContext.Free;
    Context20.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ DefaultElementNamespace: unprefixed element names in name tests and
  element() tests and atomic type names are in it; attribute names,
  variables and a string cast to xs:QName are not; the expression keeps
  it. }
procedure TestDefaultElementNamespace;

  function Run(const Text, Default: TLandrixXmlUtf8; Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlUtf8;
  var
    Context: TLandrixXmlXPathStaticContext;
    Expr: TLandrixXmlXPathExpression;
    R: TLandrixXmlXPathResult;
  begin
    Result := '';
    Context := TLandrixXmlXPathStaticContext.Create;
    Expr := nil;
    try
      Context.Profile := xppXPath31;
      Context.DefaultElementNamespace := Default;
      try
        Expr := TLandrixXmlXPathExpression.Create(Text, Context);
        Check(Expr.DefaultElementNamespace = Default, LandrixXmlUtf8ToString(Text) + ': kept by the expression');
        R := Evaluator.Evaluate(Expr, 0);
        try
          if R.Count > 0 then
            Result := R.StringValueUtf8(0);
        finally
          R.Free;
        end;
      except
        on E: ELandrixXmlXPathError do
          Result := LandrixXmlStringToUtf8(E.XPathCode);
      end;
    finally
      Expr.Free;
      Context.Free;
    end;
  end;

var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  try
    Tree.LoadFromUtf8('<r xmlns="urn:d" a="1"><e>x</e></r>');
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    CheckEqualsUtf8('0', Run('count(/r/e)', '', Evaluator), 'no default');
    CheckEqualsUtf8('1', Run('count(/r/e)', 'urn:d', Evaluator), 'child axis');
    CheckEqualsUtf8('1', Run('count(//e)', 'urn:d', Evaluator), 'descendants');
    CheckEqualsUtf8('1', Run('count(/r/@a)', 'urn:d', Evaluator), 'attribute axis unaffected');
    CheckEqualsUtf8('1', Run('count(/r/attribute::a)', 'urn:d', Evaluator), 'attribute:: unaffected');
    CheckEqualsUtf8('1', Run('count(/r/element(e))', 'urn:d', Evaluator), 'element() test');
    CheckEqualsUtf8('true', Run('/r instance of element(r)', 'urn:d', Evaluator), 'element() type');
    CheckEqualsUtf8('', Run('namespace-uri-from-QName(xs:QName(''q''))', 'urn:d', Evaluator),
      'QName cast unaffected (Saxon)');
    CheckEqualsUtf8('2', Run('for $e in 1 return $e + 1', 'urn:d', Evaluator), 'variables unaffected');
    CheckEqualsUtf8('5', Run('''5'' cast as integer', LandrixXmlXPathSchemaNamespace, Evaluator),
      'type name in the default namespace');
    CheckEqualsUtf8('XQST0052', Run('''5'' cast as integer', 'urn:d', Evaluator), 'unknown type');
    CheckEqualsUtf8('x', Run('string(/r/e)', 'urn:d', Evaluator), 'string()');
  finally
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ The declared types of a user function convert in the function's
  profile, not in the caller's: f:inf() returns xs:untypedAtomic('+INF')
  as an xs:double, f:id($x as xs:double) returns $x; an xs:anyURI made in
  the Saxon profile stays as it is when cast to xs:anyURI in XPath 2.0
  (f:uri() returns xs:anyURI('%gg')). }
procedure TestMixedProfiles;

  procedure Run(FnProfile, CallerProfile: TLandrixXmlXPathProfile; const Call, Want: string);
  var
    Tree: TLandrixXmlXPathTree;
    Context, FnContext: TLandrixXmlXPathStaticContext;
    Evaluator: TLandrixXmlXPathEvaluator;
    Body, IdBody, UriBody, Expr: TLandrixXmlXPathExpression;
    Def, IdDef, UriDef: TLandrixXmlXPathFunctionDef;
    Functions: TList;
    Got: string;
    P: Integer;
  begin
    Tree := TLandrixXmlXPathTree.Create;
    Context := TLandrixXmlXPathStaticContext.Create;
    FnContext := TLandrixXmlXPathStaticContext.Create;
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Functions := TList.Create;
    Def := TLandrixXmlXPathFunctionDef.Create;
    IdDef := TLandrixXmlXPathFunctionDef.Create;
    UriDef := TLandrixXmlXPathFunctionDef.Create;
    Body := nil;
    IdBody := nil;
    UriBody := nil;
    Expr := nil;
    try
      Tree.LoadFromUtf8(U('<r/>'));
      FnContext.Profile := FnProfile;
      Context.Profile := CallerProfile;
      P := FnContext.DeclareVariable(U('x'));
      Context.AddNamespace(U('f'), U('urn:f'));
      Context.DeclareFunction(U('urn:f'), U('inf'), 0);
      Context.DeclareFunction(U('urn:f'), U('id'), 1);
      Context.DeclareFunction(U('urn:f'), U('uri'), 0);
      Body := TLandrixXmlXPathExpression.Create(U('xs:untypedAtomic(''+INF'')'), FnContext);
      IdBody := TLandrixXmlXPathExpression.Create(U('$x'), FnContext);
      UriBody := TLandrixXmlXPathExpression.Create(U('xs:anyURI(''%gg'')'), FnContext);
      UriDef.Body := UriBody;
      UriDef.FrameSize := FnContext.VariableCount;
      UriDef.Name := 'f:uri';
      Def.Body := Body;
      Def.ResultType.Declared := True;
      Def.ResultType.Kind := xtkAtomic;
      Def.ResultType.AtomicType := xikDouble;
      Def.ResultType.Occurrence := xocOne;
      Def.FrameSize := FnContext.VariableCount;
      Def.Name := 'f:inf';
      SetLength(IdDef.ParamSlots, 1);
      SetLength(IdDef.ParamTypes, 1);
      IdDef.ParamSlots[0] := P;
      IdDef.ParamTypes[0] := Def.ResultType;
      IdDef.Body := IdBody;
      IdDef.FrameSize := FnContext.VariableCount;
      IdDef.Name := 'f:id';
      Functions.Add(Def);
      Functions.Add(IdDef);
      Functions.Add(UriDef);
      Evaluator.Functions := Functions;
      Evaluator.SetFrameSize(Context.VariableCount);
      try
        Expr := TLandrixXmlXPathExpression.Create(U(Call), Context);
        Got := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0));
      except
        on X: ELandrixXmlXPathError do
          Got := 'error ' + X.XPathCode;
      end;
      CheckEqualsStr(Want, Got, Call + ', function ' + IntToStr(Ord(FnProfile)) + ', caller ' +
        IntToStr(Ord(CallerProfile)));
    finally
      Expr.Free;
      UriBody.Free;
      IdBody.Free;
      Body.Free;
      UriDef.Free;
      IdDef.Free;
      Def.Free;
      Functions.Free;
      Evaluator.Free;
      FnContext.Free;
      Context.Free;
      Tree.Free;
    end;
  end;

begin
  Run(xppXPath31, xppXPath20, 'string(f:inf())', 'INF');
  Run(xppXPath20, xppXPath31, 'string(f:inf())', 'error FORG0001');
  Run(xppXPath31, xppXPath20, 'string(f:id(xs:untypedAtomic(''+INF'')))', 'INF');
  Run(xppXPath20, xppXPath31, 'string(f:id(xs:untypedAtomic(''+INF'')))', 'error FORG0001');
  Run(xppXPath31, xppXPath20, 'string(xs:anyURI(f:uri()))', '%gg');
  Run(xppXPath31, xppXPath20, 'string(f:uri() castable as xs:anyURI)', 'true');
  Run(xppXPath20, xppXPath31, 'string(f:uri())', 'error FORG0001');
end;

{ A tree without a document node (as XSLT builds a parentless element):
  "/" raises XPDY0050, root() is the element, also in an added tree. }
procedure TestTreeWithoutDocument;
var
  Tree, Other: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;

  function Run(const S: string; Node: Integer): string;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(S), nil);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, Node));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Other := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  Expr := nil;
  try
    Tree.BeginBuild(False);
    Tree.BuildStartElement(U(''), U(''), U('e'));
    Tree.BuildNamespace(U('p'), U('urn:p'));
    Tree.BuildAttribute(U(''), U(''), U('a'), U('1'));
    Tree.BuildAttribute(LandrixXmlNamespaceXml, U('xml'), U('base'), U('http://example.org/d/'));
    Tree.BuildAttribute(LandrixXmlNamespaceXml, U('xml'), U('lang'), U('de'));
    Tree.BuildStartElement(U(''), U(''), U('f'));
    Tree.BuildText(U('x'));
    Tree.BuildEndElement;
    Tree.BuildEndElement;
    Tree.EndBuild;
    Tree.BaseUri := U('urn:test');
    Other.BeginBuild(False);
    Other.BuildStartElement(U(''), U(''), U('g'));
    Other.BuildEndElement;
    Other.EndBuild;
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    try
      Evaluator.AddDocument(U('other'), Other);
      FailNotRaised('a tree without document node added as a document');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecInvalidArgument), Ord(E.Code), 'AddDocument: no document node');
    end;
    CheckEqualsStr('error XPDY0050', Run('/', 0), '"/" on the element');
    CheckEqualsStr('error XPDY0050', Run('//f', 4), '"//" below the element');
    CheckEqualsStr('e', Run('name(root())', 4), 'root() is the element');
    CheckEqualsStr('e', Run('name(root(..))', 1), 'root() of the attribute''s element');
    CheckEqualsStr('0', Run('count(ancestor::node())', 0), 'no ancestors');
    CheckEqualsStr('1', Run('count(ancestor::node())', 4), 'one ancestor');
    CheckEqualsStr('0', Run('count(following::node() | preceding::node())', 0), 'nothing before or after');
    CheckEqualsStr('x', Run('string(.)', 0), 'string value');
    CheckEqualsStr('false', Run('. instance of document-node()', 0), 'no document node');
    CheckEqualsStr('', Run('string(document-uri(.))', 0), 'no document URI');
    CheckEqualsStr('false', Run('doc-available(''urn:test'')', 0), 'not available as a document');
    CheckEqualsStr('error FODC0002', Run('doc(''urn:test'')', 0), 'doc() needs a document node');
    CheckEqualsStr('error FODC0001', Run('id(''x'')', 0), 'id() needs a document node');
    CheckEqualsStr('urn:p', Run('string(namespace-uri-for-prefix(''p'', .))', 4),
      'a namespace declared on the top');
    CheckEqualsStr('2 true', Run('concat(count(in-scope-prefixes(.)), '' '', in-scope-prefixes(.) = ''p'')', 4),
      'in-scope prefixes from the top');
    CheckEqualsStr('http://example.org/d/', Run('string(base-uri(.))', 4), 'xml:base on the top');
    CheckEqualsStr('true', Run('lang(''de'')', 4), 'xml:lang on the top');
    CheckEqualsStr('error FODC0001', Run('idref(''x'')', 4), 'idref() needs a document node');
  finally
    Expr.Free;
    Evaluator.Free;
    Other.Free;
    Tree.Free;
  end;
end;

{ AddTree: trees without URI get the next node numbers; the numbers given
  before stay, document() and doc() do not find them, a result keeps the
  trees it was computed with; many trees (the lookup of a node's tree). }
procedure TestTemporaryTrees;
const
  Many = 1000;
var
  Tree, Codes, Added: TLandrixXmlXPathTree;
  Temps: array of TLandrixXmlXPathTree;
  Bases: array of Integer;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  R: TLandrixXmlXPathResult;
  I, CodeNode, Base: Integer;
  Raised: Boolean;

  function Run(const S: string; Node: Integer): string;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(S), nil);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, Node));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Codes := TLandrixXmlXPathTree.Create;
  Added := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  Expr := nil;
  R := nil;
  Temps := nil;
  Bases := nil;
  SetLength(Temps, Many);
  for I := 0 to Many - 1 do
    Temps[I] := nil;
  SetLength(Bases, Many);
  try
    Tree.LoadFromUtf8(U('<r><a/></r>'));
    Codes.LoadFromUtf8(U('<codes><c v="1"/></codes>'));
    Added.LoadFromUtf8(U('<x/>'));
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Evaluator.AddDocument(U('codes.xml'), Codes);
    Expr := TLandrixXmlXPathExpression.Create(U('document(''codes.xml'')/codes/c/@v'), nil);
    R := Evaluator.Evaluate(Expr, 0);
    CodeNode := R.Node[0] - 1;
    CheckEquals(Tree.Count + 2, CodeNode, 'the code after the document''s nodes');
    for I := 0 to Many - 1 do
    begin
      Temps[I] := TLandrixXmlXPathTree.Create;
      Temps[I].BeginBuild(I mod 2 = 0);
      Temps[I].BuildStartElement(U(''), U(''), U('t' + IntToStr(I)));
      Temps[I].BuildText(U(IntToStr(I)));
      Temps[I].BuildEndElement;
      Temps[I].EndBuild;
      Bases[I] := Evaluator.AddTree(Temps[I]);
      if I = 0 then
        CheckEquals(Tree.Count + Codes.Count, Bases[0], 'the first temporary tree after the document')
      else
        CheckEquals(Bases[I - 1] + Temps[I - 1].Count, Bases[I], 'the next free numbers ' + IntToStr(I));
    end;
    { the result computed before still finds its tree }
    CheckEqualsStr('1', LandrixXmlUtf8ToString(R.StringValueUtf8(0)), 'the result after AddTree');
    CheckEqualsStr('1', Run('string(document(''codes.xml'')/codes/c/@v)', 0), 'the document still found');
    CheckEqualsStr('c', Run('name(.)', CodeNode), 'the number of the code is the same');
    for I := 0 to Many - 1 do
    begin
      if I mod 2 = 0 then
        Base := Bases[I] + 1
      else
        Base := Bases[I];
      CheckEqualsStr('t' + IntToStr(I) + ' ' + IntToStr(I), Run('concat(name(.), '' '', .)', Base),
        'a node of temporary tree ' + IntToStr(I));
    end;
    CheckEqualsStr('t7', Run('name(root(.))', Bases[7] + 1), 'root() in a tree without document node');
    CheckEqualsStr('t6', Run('name(/*)', Bases[6] + 2), '"/" in a tree with document node');
    CheckEqualsStr('error XPDY0050', Run('/', Bases[7]), '"/" in a tree without document node');
    CheckEqualsStr('', Run('string(document-uri(/))', Bases[6]), 'no document URI');
    CheckEqualsStr('false', Run('doc-available('''')', 0), 'not found by an empty URI');
    CheckEqualsStr('true', Run('document(''codes.xml'')/codes << root(.)', Bases[Many - 1]),
      'document order: an added document before a later temporary tree');
    { released trees: the numbers of the others stay, also when the trees
      are numbered again }
    for I := 0 to Many - 1 do
      if I mod 3 <> 0 then
      begin
        Evaluator.ReleaseTree(Bases[I]);
        FreeAndNil(Temps[I]);
      end;
    for Base := 1 to 2 do
    begin
      for I := 0 to Many - 1 do
        if I mod 3 = 0 then
          CheckEqualsStr(IntToStr(I), Run('string(.)', Bases[I]), 'after ReleaseTree: temporary tree ' + IntToStr(I));
      Evaluator.ClearCache;
    end;
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('string(.)'), nil);
    Raised := False;
    try
      Evaluator.EvaluateStringUtf8(Expr, Bases[1]);
    except
      on E: ELandrixXmlError do
        Raised := True;
    end;
    Check(Raised, 'a node of a released tree is an error');
    Raised := False;
    try
      Evaluator.ReleaseTree(Bases[0] + 1);
    except
      on E: ELandrixXmlError do
        Raised := True;
    end;
    Check(Raised, 'ReleaseTree: not the first node of a tree');
    { the last tree released: the next one gets the numbers after it }
    Base := Bases[Many - 1] + Temps[Many - 1].Count;
    Evaluator.ReleaseTree(Bases[Many - 1]);
    FreeAndNil(Temps[Many - 1]);
    CheckEquals(Base, Evaluator.AddTree(Added), 'the numbers of a released tree are not given again');
    CheckEqualsStr('x', Run('name(*)', Base), 'a tree added after a release');
  finally
    R.Free;
    Expr.Free;
    Evaluator.Free;
    for I := 0 to Many - 1 do
      Temps[I].Free;
    Added.Free;
    Codes.Free;
    Tree.Free;
  end;
end;

type
  { functions the test implements (TLandrixXmlXPathHostFunction) }
  THostFunctions = class
  public
    Calls: Integer;
    DoubleExpr: TLandrixXmlXPathExpression;
    NestedExpr: TLandrixXmlXPathExpression;
    NameExpr: TLandrixXmlXPathExpression;
    InterExpr: TLandrixXmlXPathExpression;
    ParseExpr: TLandrixXmlXPathExpression;
    NewTree: TLandrixXmlXPathTree;
    function Call(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
      const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
  end;

{ Tag 0: the position of the focus; 1: a counter; 2: twice the argument,
  evaluated as ". * 2" with the argument as atomic context item; 3: the
  name of the context node (from the focus); 4: h:double(1); 5: the
  local name of the focus, evaluated in the focus passed on; 6: an
  intersection (not allowed in a pattern); 7: the root of a tree added
  with AddTree during the call; 8: ParseExpr (a new document at every
  call); 9: the string "d2"; 10: ParseExpr evaluated, then "d" and
  Calls + 1; 11: the argument }
function THostFunctions.Call(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
  const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  F: TLandrixXmlXPathFocus;
begin
  Inc(Calls);
  case Def.Tag of
    0: Result := LandrixXmlXPathStringItem(U(IntToStr(Focus.Position)));
    1: Result := LandrixXmlXPathStringItem(U(IntToStr(Calls)));
    2:
      begin
        F.Node := -1;
        F.Item := LandrixXmlXPathEmpty;
        if High(Args) >= 0 then
          F.Item := Args[0];
        F.Position := 1;
        F.Size := 1;
        Result := Evaluator.EvaluateInFocus(DoubleExpr, F);
      end;
    4: Result := Evaluator.EvaluateSequence(NestedExpr, -1);
    5: Result := Evaluator.EvaluateInFocus(NameExpr, Focus);
    6: Result := Evaluator.EvaluateSequence(InterExpr, 0);
    8: Result := Evaluator.EvaluateSequence(ParseExpr, -1);
    9: Result := LandrixXmlXPathStringItem(U('d2'));
    10:
      begin
        Evaluator.EvaluateSequence(ParseExpr, -1);
        Result := LandrixXmlXPathStringItem(U('d' + IntToStr(Calls + 1)));
      end;
    11: Result := Args[0];
    7:
      begin
        NewTree := TLandrixXmlXPathTree.Create;
        NewTree.LoadFromUtf8(U('<x>new</x>'));
        Result := LandrixXmlXPathNodeItem(Evaluator.AddTree(NewTree));
      end;
  else
    Result := LandrixXmlXPathStringItem(Evaluator.Tree.LocalNameUtf8(Focus.Node));
  end;
end;

{ User functions the caller implements: arguments, the caller's focus, the
  flags that keep the evaluator from keeping their values, nested
  evaluation; EvaluateInFocus. }
procedure TestHostFunctions;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Host: THostFunctions;
  Functions: TList;
  Expr: TLandrixXmlXPathExpression;
  F: TLandrixXmlXPathFocus;
  R: TLandrixXmlXPathResult;
  I, K: Integer;
  Raised: Boolean;
  S: string;

  function Run(const S: string; Node: Integer): string;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(S), Context);
    Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, Node));
  end;

  function Again(Node: Integer): string;
  begin
    Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, Node));
  end;

  function InFocus(const S: string): string;
  var
    R: TLandrixXmlXPathSequence;
    J: Integer;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(S), Context);
    R := Evaluator.EvaluateInFocus(Expr, F);
    Result := '';
    for J := 0 to R.Count - 1 do
    begin
      if J > 0 then
        Result := Result + ' ';
      if R.Items[J].Kind = xikNode then
        Result := Result + 'node ' + IntToStr(R.Items[J].Node)
      else
        Result := Result + LandrixXmlUtf8ToString(R.Items[J].Text);
    end;
  end;

  procedure Declare(const Name: string; Arity, Tag: Integer; Flags: TLandrixXmlXPathFunctionFlags);
  var
    Def: TLandrixXmlXPathFunctionDef;
  begin
    K := Context.DeclareFunction(U('urn:h'), U(Name), Arity);
    Context.SetFunctionFlags(K, Flags);
    Def := TLandrixXmlXPathFunctionDef.Create;
    Def.Name := 'h:' + Name;
    Def.Host := Host.Call;
    Def.Tag := Tag;
    Functions.Add(Def);
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Host := THostFunctions.Create;
  Functions := TList.Create;
  Evaluator := nil;
  Expr := nil;
  R := nil;
  try
    S := '<r><a/><b/><c>';
    for I := 1 to 20 do
      S := S + '<d k="' + IntToStr(I) + '"/>';
    Tree.LoadFromUtf8(U(S + '</c></r>'));
    Context.AddNamespace(U('h'), U('urn:h'));
    Context.Profile := xppXPath31;
    Host.DoubleExpr := TLandrixXmlXPathExpression.Create(U('. * 2'), nil);
    Declare('position', 0, 0, [xffFocus]);
    Declare('counter', 0, 1, [xffVolatile]);
    Declare('double', 1, 2, []);
    Declare('name', 0, 3, [xffFocus]);
    Declare('stale-counter', 0, 1, []);
    Declare('nested', 0, 4, [xffVolatile]);
    Declare('refocus', 0, 5, [xffFocus]);
    Host.NameExpr := TLandrixXmlXPathExpression.Create(U('local-name()'), nil);
    Declare('inter', 0, 6, []);
    Host.InterExpr := TLandrixXmlXPathExpression.Create(U('/r/a intersect /r/*'), nil);
    Host.NestedExpr := TLandrixXmlXPathExpression.Create(U('h:double(1)'), Context);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Evaluator.Functions := Functions;
    CheckEqualsStr('20', Run('string((10, 20, 30)[h:position() = ''2''])', 0), 'the position of the caller');
    CheckEqualsStr('a b c', Run('string-join(for $e in /r/* return $e/h:name(), '' '')', 0), 'the context node');
    CheckEqualsStr('a', Run('h:name()', 2), 'focus on a node');
    CheckEqualsStr('b', Again(3), 'not kept: depends on the focus');
    { the position among the children of each parent, not among all
      descendants }
    CheckEqualsStr('b d', Run('string-join(for $e in /r//*[h:position() = ''2''] return name($e), '' '')', 0),
      'a descendant step with a call that reads the position');
    { a key value that calls a volatile function is not indexed: it is
      evaluated per child }
    Host.Calls := 0;
    CheckEqualsStr('20', Run('count(/r/c/d[@k = h:counter()])', 0), 'a key value calling a volatile function');
    CheckEquals(20, Host.Calls, 'called once per child');
    { what a function evaluates inside a pattern is no pattern }
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('h:inter()'), Context);
    CheckEquals(1, Evaluator.EvaluatePattern(Expr, 0).Count, 'intersect inside a function of a pattern');
    { a pattern step whose later predicate reads the position: after the
      failure on b the positions are unknown, nothing matches (as with
      position()) }
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(
      U('/r/*[if (self::b) then error() else true()][h:position() = ''1'']'), Context);
    CheckEquals(0, Evaluator.EvaluatePattern(Expr, 0).Count, 'a position read by a function in a pattern');
    { the focus a predicate passes is valid for EvaluateInFocus }
    CheckEqualsStr('d', Run('string(/r/c/d[h:refocus() = ''d''][1]/h:refocus())', 0), 'the focus passed on');
    Host.Calls := 0;
    CheckEqualsStr('1', Run('h:counter()', 0), 'volatile: first call');
    CheckEqualsStr('2', Again(0), 'volatile: not kept');
    { without a flag a call with constant arguments is context-free }
    Host.Calls := 0;
    CheckEqualsStr('1', Run('h:stale-counter()', 0), 'kept: first call');
    CheckEqualsStr('1', Again(0), 'kept: the value of the first call');
    CheckEqualsStr('84', Run('string(h:double(42))', 0), 'nested evaluation with an atomic focus');
    CheckEqualsStr('12', Run('string(h:double(h:double(3)))', 0), 'nested calls');
    { MaxDepth counts the caller's functions }
    CheckEqualsStr('2', Run('string(h:nested())', 0), 'a call inside a call');
    Evaluator.MaxDepth := 1;
    Raised := False;
    try
      Run('h:nested()', 0);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode = 'FOER0000';
    end;
    Check(Raised, 'MaxDepth counts the nested call');
    Evaluator.MaxDepth := 500;
    { EvaluateInFocus }
    F.Node := -1;
    F.Item := LandrixXmlXPathStringItem(U('x'));
    F.Position := 2;
    F.Size := 3;
    CheckEqualsStr('2/3:x', InFocus('concat(position(), ''/'', last(), '':'', .)'), 'atomic focus');
    F.Item := LandrixXmlXPathEmpty;
    F.Node := 3;
    CheckEqualsStr('b 2', InFocus('name(), string(h:position())'), 'node focus');
    CheckEqualsStr('node 1', InFocus('..'), 'the parent of the focus node');
    F.Node := -1;
    F.Position := 0;
    F.Size := 0;
    Raised := False;
    try
      InFocus('.');
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode = 'XPDY0002';
    end;
    Check(Raised, 'no focus');
    for I := 0 to 7 do
    begin
      F.Node := -1;
      F.Item := LandrixXmlXPathEmpty;
      F.Position := 1;
      F.Size := 1;
      case I of
        0: F.Position := 0;
        1: begin F.Node := 1; F.Position := 2; end;
        2: begin F.Item := LandrixXmlXPathStringItem(U('x')); F.Node := 1; end;
        3: F.Item := LandrixXmlXPathNodeItem(1);
        4: F.Node := Tree.Count;
        5: begin F.Node := -2; F.Position := 0; F.Size := 0; end;
        6: begin F.Item := LandrixXmlXPathStringItem(U('x')); F.Item.Count := 2; end;
      else
        begin
          F.Item := LandrixXmlXPathStringItem(U('x'));
          F.Item.Items[0].Kind := xikNone;
        end;
      end;
      if I = 0 then
        F.Node := 1;
      Raised := False;
      try
        InFocus('.');
      except
        on E: ELandrixXmlError do
          Raised := E.Code = xecInvalidArgument;
      end;
      Check(Raised, 'invalid focus ' + IntToStr(I));
    end;
    { a tree the host function adds while Evaluate runs: the result
      knows it }
    Declare('new-tree', 0, 7, [xffVolatile]);
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('h:new-tree()/x'), Context);
    R := Evaluator.Evaluate(Expr, 0);
    CheckEquals(1, R.Count, 'a node of the added tree');
    CheckEqualsStr('new', LandrixXmlUtf8ToString(R.StringValueUtf8(0)), 'the string value from the added tree');
  finally
    R.Free;
    Expr.Free;
    Evaluator.Free;
    for I := 0 to Integer(Functions.Count) - 1 do
      TObject(Functions[I]).Free;
    Functions.Free;
    Host.DoubleExpr.Free;
    Host.NestedExpr.Free;
    Host.NameExpr.Free;
    Host.InterExpr.Free;
    Host.NewTree.Free;
    Host.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ Function items (profile xppXPath31): what TLandrixXmlXPathResult does
  with them; a reference to a built-in outlives its expression and its
  evaluator and works in another evaluator; one that took the focus or
  the dynamic context or refers to a user function belongs to the
  evaluator that made it (FOER0000 elsewhere). }
procedure TestFunctionItems;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  First, Second: TLandrixXmlXPathEvaluator;
  Host: THostFunctions;
  Functions: TList;
  Def: TLandrixXmlXPathFunctionDef;
  Expr, Call: TLandrixXmlXPathExpression;
  R: TLandrixXmlXPathResult;
  Pure, Focused, User, Clock, Absent, QName, Contains, Current: TLandrixXmlXPathSequence;
  F, K: Integer;
  Raised: Boolean;
  Other: TLandrixXmlXPathFunctionDef;
  Focus: TLandrixXmlXPathFocus;

  { the error code of ConvertSequence of Value to the type Text, '' if
    it passes, 'unsupported' for xecUnsupported }
  function Convert(const Value: TLandrixXmlXPathSequence; const Text: string): string;
  begin
    Result := '';
    try
      First.ConvertSequence(Value, LandrixXmlXPathParseSequenceType(U(Text), Context), 'test');
    except
      on E: ELandrixXmlXPathError do
        if E.Code = xecUnsupported then
          Result := 'unsupported'
        else
          Result := E.XPathCode;
    end;
  end;

  function ErrorIn(const Text: string): string;
  var
    E: TLandrixXmlXPathExpression;
  begin
    Result := '';
    E := TLandrixXmlXPathExpression.Create(U(Text), Context);
    try
      try
        First.EvaluateSequence(E, 0);
      except
        on X: ELandrixXmlXPathError do
          if X.Code = xecUnsupported then
            Result := 'unsupported'
          else
            Result := X.XPathCode;
      end;
    finally
      E.Free;
    end;
  end;

  function Item(const S: string; Node: Integer): TLandrixXmlXPathSequence;
  var
    E: TLandrixXmlXPathExpression;
  begin
    E := TLandrixXmlXPathExpression.Create(U(S), Context);
    try
      Result := First.EvaluateSequence(E, Node);
    finally
      E.Free;
    end;
  end;

  function CallIn(Evaluator: TLandrixXmlXPathEvaluator; const Value: TLandrixXmlXPathSequence): string;
  begin
    Evaluator.BindValue(F, Value);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Call, 0));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Host := THostFunctions.Create;
  Functions := TList.Create;
  First := nil;
  Second := nil;
  Expr := nil;
  Call := nil;
  R := nil;
  try
    Tree.LoadFromUtf8(U('<r><a/><b/></r>'));
    Context.Profile := xppXPath31;
    Context.AddNamespace(U('h'), U('urn:h'));
    K := Context.DeclareFunction(U('urn:h'), U('name'), 0);
    Context.SetFunctionFlags(K, [xffFocus]);
    Def := TLandrixXmlXPathFunctionDef.Create;
    Def.Name := 'h:name';
    Def.Host := Host.Call;
    Def.Tag := 3;
    Functions.Add(Def);
    F := Context.DeclareVariable(U('f'));
    First := TLandrixXmlXPathEvaluator.Create(Tree);
    First.Functions := Functions;
    First.SetGlobalCount(Context.VariableCount);
    { the result }
    Expr := TLandrixXmlXPathExpression.Create(U('abs#1'), Context);
    R := First.Evaluate(Expr, 0);
    CheckEquals(1, R.Count, 'one function item');
    Check(R.Kind[0] = xikFunction, 'the kind of a function item');
    Check(xikFunction in LandrixXmlXPathFunctionItemKinds, 'a function item is no atomic value');
    CheckEqualsStr('function(*)', R.TypeName(0), 'the type name of a function item');
    CheckEquals(-1, R.Node[0], 'a function item is no node');
    Raised := False;
    try
      R.StringValueUtf8(0);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode = 'FOTY0014';
    end;
    Check(Raised, 'a function item has no string value');
    Raised := False;
    try
      R.AsBoolean;
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode = 'FORG0006';
    end;
    Check(Raised, 'a function item has no effective boolean value');
    { simple content atomizes (as xsl:value-of) }
    Raised := False;
    try
      First.EvaluateStringUtf8(Expr, 0);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode = 'FOTY0013';
    end;
    Check(Raised, 'EvaluateStringUtf8 of a function item');
    R.Free;
    R := nil;
    Expr.Free;
    Expr := nil;
    { the items, their expressions freed }
    Pure := Item('abs#1', 0);
    Focused := Item('/r/b ! local-name#0', 0);
    User := Item('/r/a ! h:name#0', 0);
    Call := TLandrixXmlXPathExpression.Create(U('$f(-3)'), Context);
    CheckEqualsStr('3', CallIn(First, Pure), 'a reference after its expression is freed');
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U('$f()'), Context);
    CheckEqualsStr('b', CallIn(First, Focused), 'the focus taken by the reference');
    CheckEqualsStr('a', CallIn(First, User), 'a reference to a host function, its focus taken');
    { another evaluator }
    Second := TLandrixXmlXPathEvaluator.Create(Tree);
    Second.Functions := Functions;
    Second.SetGlobalCount(Context.VariableCount);
    CheckEqualsStr('error FOER0000', CallIn(Second, Focused), 'captured nodes belong to the first evaluator');
    CheckEqualsStr('error FOER0000', CallIn(Second, User), 'a user function belongs to the first evaluator');
    { function items as values of a declared type: function(*) takes any,
      another arity fails, a typed test of the same arity takes an item
      whose signature is within it (or coerces it); maps and arrays are
      no function items here }
    CheckEqualsStr('', Convert(Pure, 'function(*)'), 'function(*) takes a function item');
    CheckEqualsStr('', Convert(Pure, 'item()+'), 'item()+ takes a function item');
    CheckEqualsStr('XPTY0004', Convert(Pure, 'function() as item()*'), 'another arity');
    CheckEqualsStr('', Convert(Pure, 'function(xs:numeric?) as xs:numeric?'),
      'a typed function test of the same arity');
    CheckEqualsStr('XPTY0004', Convert(Pure, 'map(*)'), 'a function item is no map');
    CheckEqualsStr('XPTY0004', Convert(Pure, 'array(*)'), 'a function item is no array');
    CheckEqualsStr('FOTY0013', Convert(Pure, 'xs:string'), 'an atomic type atomizes (as in Saxon)');
    CheckEqualsStr('', ErrorIn('abs#1 instance of function(xs:numeric?) as xs:numeric?'),
      'instance of a typed function test of the same arity');
    CheckEqualsStr('', ErrorIn('abs#1 instance of function() as item()'), 'instance of another arity');
    { an error inside a dynamic call leaves no state behind: more failing
      calls than MaxDepth, then a call that works }
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U('$f(''x'')'), Context);
    First.MaxDepth := 20;
    for K := 1 to 50 do
      CheckEqualsStr('error XPTY0004', CallIn(First, Pure), 'a failing dynamic call');
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U('$f(-3) + (let $a := 2 return $a)'), Context);
    CheckEqualsStr('5', CallIn(First, Pure), 'after the failing calls');
    First.MaxDepth := 500;
    { a context-dependent built-in, an absent focus }
    Clock := Item('current-dateTime#0', 0);
    QName := Item('xs:QName#1', 0);
    Contains := Item('contains#2', 0);
    { current#0 can be referred to, but has no current item when called
      (as current#0 of XSLT) }
    CheckEqualsStr('', ErrorIn('count(current#0)'), 'a reference to current#0');
    CheckEqualsStr('XTDE1360', ErrorIn('current#0()'), 'current#0 called');
    Current := Item('current#0', 0);
    Focus.Node := -1;
    Focus.Item := LandrixXmlXPathEmpty;
    Focus.Position := 0;
    Focus.Size := 0;
    Expr := TLandrixXmlXPathExpression.Create(U('position#0'), Context);
    Absent := First.EvaluateInFocus(Expr, Focus);
    Expr.Free;
    Expr := nil;
    CheckEquals(1, Absent.Count, 'a focus-dependent reference without a focus');
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U('$f()'), Context);
    CheckEqualsStr('error XPDY0002', CallIn(First, Absent), 'the absent focus fails when the item is called');
    Check(Copy(CallIn(First, Clock), 1, 6) <> 'error ', 'current-dateTime#0 in its evaluator');
    CheckEqualsStr('error FOER0000', CallIn(Second, Clock), 'current-dateTime#0 in another evaluator');
    { the dynamic context changes: the items that took it fail }
    First.ImplicitTimeZone := 60;
    CheckEqualsStr('error FOER0000', CallIn(First, Clock), 'current-dateTime#0 after a new time zone');
    CheckEqualsStr('error FOER0000', CallIn(First, Focused), 'a captured focus after a new time zone');
    { the static context only: not bound to the evaluator }
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U('$f(''fn:abs'')'), Context);
    CheckEqualsStr('fn:abs', CallIn(First, QName), 'xs:QName#1 after a new time zone');
    CheckEqualsStr('fn:abs', CallIn(Second, QName), 'xs:QName#1 in another evaluator');
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U('$f(''abc'', ''b'')'), Context);
    CheckEqualsStr('true', CallIn(First, Contains), 'contains#2 after a new time zone');
    CheckEqualsStr('true', CallIn(Second, Contains), 'contains#2 in another evaluator');
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U('$f()'), Context);
    User := Item('/r/a ! h:name#0', 0);
    CheckEqualsStr('a', CallIn(First, User), 'a host function item made again');
    First.ClearCache;
    CheckEqualsStr('error FOER0000', CallIn(First, User), 'a captured focus after ClearCache');
    CheckEqualsStr('error XTDE1360', CallIn(First, Current), 'current#0 after ClearCache');
    CheckEqualsStr('error XTDE1360', CallIn(Second, Current), 'current#0 in another evaluator');
    { the user function list changes: an item of a definition that is no
      longer there fails }
    User := Item('/r/a ! h:name#0', 0);
    Other := TLandrixXmlXPathFunctionDef.Create;
    try
      Other.Name := 'h:other';
      Other.Host := Host.Call;
      Other.Tag := 5;
      Functions[0] := Other;
      CheckEqualsStr('error FOER0000', CallIn(First, User), 'the definition was replaced');
      Functions[0] := Def;
      CheckEqualsStr('a', CallIn(First, User), 'the definition is back');
      First.Functions := nil;
      CheckEqualsStr('error FOER0000', CallIn(First, User), 'no user functions');
      First.Functions := Functions;
      { an entry cleared to keep the other indexes: as a missing one }
      Functions[0] := nil;
      CheckEqualsStr('error FOER0000', CallIn(First, User), 'a cleared entry');
      CheckEqualsStr('XPST0017', ErrorIn('h:name#0'), 'a reference to a cleared entry');
      CheckEqualsStr('XPST0017', ErrorIn('h:name()'), 'a call of a cleared entry');
    finally
      Functions[0] := Def;
      Other.Free;
    end;
    First.Free;
    First := nil;
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U('$f(-4)'), Context);
    CheckEqualsStr('4', CallIn(Second, Pure), 'a built-in reference outlives its evaluator');
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U('function-name($f)'), Context);
    CheckEqualsStr('fn:local-name', CallIn(Second, Focused), 'its name, without a call, in the second evaluator');
    Second.BindValue(F, LandrixXmlXPathEmpty);
  finally
    R.Free;
    Expr.Free;
    Call.Free;
    First.Free;
    Second.Free;
    for K := 0 to Integer(Functions.Count) - 1 do
      TObject(Functions[K]).Free;
    Functions.Free;
    Host.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ Inline functions (XPath 3.0, Saxon profile): closures that outlive
  their expression, the captured values, the evaluator they are bound to,
  the state after errors in their bodies. }
procedure TestInlineFunctions;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  First, Second: TLandrixXmlXPathEvaluator;
  Host: THostFunctions;
  Functions: TList;
  Def: TLandrixXmlXPathFunctionDef;
  Call: TLandrixXmlXPathExpression;
  Plain, Nodes, Loop, Nested, Recursive, Failing, Typed, UsesUser, Empty: TLandrixXmlXPathSequence;
  Bound, Captured, Zone: TLandrixXmlXPathSequence;
  F, K, V: Integer;

  { UTF-8 bytes (the sources are ASCII) }
  function Bytes(const B: array of Byte): TLandrixXmlUtf8;
  var
    I: Integer;
  begin
    Result := '';
    SetLength(Result, Length(B));
    for I := 0 to Integer(High(B)) do
      Result[I + 1] := AnsiChar(B[I]);
  end;

  function ValueOf(const Text: TLandrixXmlUtf8): string;
  var
    E: TLandrixXmlXPathExpression;
  begin
    E := TLandrixXmlXPathExpression.Create(Text, Context);
    try
      try
        Result := LandrixXmlUtf8ToString(First.EvaluateStringUtf8(E, 0));
      except
        on X: ELandrixXmlXPathError do
          if X.Code = xecUnsupported then
            Result := 'unsupported'
          else
            Result := X.XPathCode;
      end;
    finally
      E.Free;
    end;
  end;

  function ErrorIn(const Text: string): string;
  var
    E: TLandrixXmlXPathExpression;
  begin
    Result := '';
    E := TLandrixXmlXPathExpression.Create(U(Text), Context);
    try
      try
        First.EvaluateSequence(E, 0);
      except
        on X: ELandrixXmlXPathError do
          if X.Code = xecUnsupported then
            Result := 'unsupported'
          else
            Result := X.XPathCode;
      end;
    finally
      E.Free;
    end;
  end;

  function Item(const S: string): TLandrixXmlXPathSequence;
  var
    E: TLandrixXmlXPathExpression;
  begin
    E := TLandrixXmlXPathExpression.Create(U(S), Context);
    try
      Result := First.EvaluateSequence(E, 0);
    finally
      E.Free;
    end;
  end;

  procedure UseCall(const S: string);
  begin
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U(S), Context);
  end;

  function CallIn(Evaluator: TLandrixXmlXPathEvaluator; const Value: TLandrixXmlXPathSequence): string;
  begin
    Evaluator.BindValue(F, Value);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Call, 0));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Host := THostFunctions.Create;
  Functions := TList.Create;
  First := nil;
  Second := nil;
  Call := nil;
  try
    Tree.LoadFromUtf8(U('<r><a/><b/></r>'));
    Context.Profile := xppXPath31;
    Context.AddNamespace(U('h'), U('urn:h'));
    K := Context.DeclareFunction(U('urn:h'), U('name'), 0);
    Context.SetFunctionFlags(K, [xffFocus]);
    Def := TLandrixXmlXPathFunctionDef.Create;
    Def.Name := 'h:name';
    Def.Host := Host.Call;
    Def.Tag := 3;
    Functions.Add(Def);
    K := Context.DeclareFunction(U('urn:h'), U('pos'), 0);
    Context.SetFunctionFlags(K, [xffFocus]);
    Def := TLandrixXmlXPathFunctionDef.Create;
    Def.Name := 'h:pos';
    Def.Host := Host.Call;
    Def.Tag := 0;
    Functions.Add(Def);
    F := Context.DeclareVariable(U('f'));
    V := Context.DeclareVariable(U('v'));
    First := TLandrixXmlXPathEvaluator.Create(Tree);
    First.Functions := Functions;
    First.SetGlobalCount(Context.VariableCount);
    Second := TLandrixXmlXPathEvaluator.Create(Tree);
    Second.Functions := Functions;
    Second.SetGlobalCount(Context.VariableCount);
    { the closures, their expressions freed }
    Plain := Item('let $n := 5 return function($x as xs:integer) as xs:integer { $x + $n }');
    Nodes := Item('let $a := /r/a return function() { local-name($a) }');
    Loop := Item('for $i in (1, 2) return let $j := $i * 10 return function() { $i + $j }');
    Nested := Item('let $k := 100 return function($a) { function($b) { $a + $b + $k } }');
    Recursive := Item('function($f, $k) { if ($k = 0) then 0 else $f($f, $k - 1) + 1 }');
    Failing := Item('function($x) { $x div 0 }');
    Typed := Item('function($x as xs:integer) as xs:integer { $x }');
    UsesUser := Item('function() { count(h:name#0) }');
    Empty := Item('function() {}');
    CheckEquals(2, Loop.Count, 'two closures from one loop body');
    UseCall('$f(1)');
    CheckEqualsStr('6', CallIn(First, Plain), 'a closure after its expression is freed');
    CheckEqualsStr('6', CallIn(Second, Plain), 'a closure without nodes in another evaluator');
    UseCall('$f()');
    CheckEqualsStr('a', CallIn(First, Nodes), 'a captured node');
    CheckEqualsStr('error FOER0000', CallIn(Second, Nodes), 'captured nodes belong to the first evaluator');
    CheckEqualsStr('1', CallIn(First, UsesUser), 'a body that refers to a user function');
    CheckEqualsStr('error FOER0000', CallIn(Second, UsesUser), 'a user function belongs to the first evaluator');
    CheckEqualsStr('', CallIn(Second, Empty), 'an empty body');
    UseCall('string-join(for $g in $f return string($g()), '' '')');
    CheckEqualsStr('11 22', CallIn(First, Loop), 'each closure keeps the values of its iteration');
    CheckEqualsStr('11 22', CallIn(Second, Loop), 'the same in another evaluator');
    UseCall('$f(1)(2)');
    CheckEqualsStr('103', CallIn(First, Nested), 'a nested closure');
    UseCall('let $g := $f(1) return ($g(2), $f(10)(2), $g(3))');
    CheckEqualsStr('103 112 104', CallIn(First, Nested), 'nested closures keep their own values');
    UseCall('$f($f, 20)');
    CheckEqualsStr('20', CallIn(First, Recursive), 'recursion through a parameter');
    CheckEqualsStr('20', CallIn(Second, Recursive), 'the same in another evaluator');
    { the parameter and result types }
    UseCall('$f(2.5)');
    CheckEqualsStr('error XPTY0004', CallIn(First, Typed), 'an argument of another type');
    UseCall('$f(''1'')');
    CheckEqualsStr('error XPTY0004', CallIn(First, Typed), 'a string for an integer parameter');
    { errors inside the body leave no state behind: more failing calls
      than MaxDepth, then calls that work }
    First.MaxDepth := 20;
    UseCall('$f(1)');
    for K := 1 to 50 do
      CheckEqualsStr('error FOAR0001', CallIn(First, Failing), 'a failing body');
    UseCall('let $a := 2 return $f($a) + (for $b in 3 return $b)');
    CheckEqualsStr('10', CallIn(First, Plain), 'after the failing bodies');
    First.MaxDepth := 500;
    { the focus is absent in the body }
    CheckEqualsStr('XPDY0002', ErrorIn('/r/a ! function() { . }()'), 'the context item in a body');
    CheckEqualsStr('XPDY0002', ErrorIn('/r/a ! function() { position() }()'), 'position() in a body');
    UseCall('(/r/a, /r/b) ! function() { h:pos() }()');
    CheckEqualsStr('0 0', CallIn(First, Empty), 'a focus-dependent host function gets no focus');
    CheckEqualsStr('', ErrorIn('/r/a ! function($n) { local-name($n) }(.)'), 'the focus as an argument');
    { a typed function parameter coerces the argument; a function test of
      other parameter types; one with map types }
    CheckEqualsStr('5', ValueOf(U('function($a as function() as xs:integer) { $a() }(function() {5})')),
      'a typed function parameter');
    CheckEqualsStr('false',
      ValueOf(U('function($a as xs:integer) {$a} instance of function(xs:decimal) as item()*')),
      'a function test of other parameter types');
    CheckEqualsStr('true', ValueOf(U('function($a as map(xs:string, item()*)) {1} instance of ' +
      'function(map(xs:string, item()*)) as item()*')), 'a function test with typed map tests');
    { decided from the declared types }
    UseCall('$f instance of function(xs:integer) as xs:integer');
    CheckEqualsStr('true', CallIn(First, Typed), 'a function test of the same types');
    UseCall('$f instance of function(xs:integer) as item()*');
    CheckEqualsStr('true', CallIn(First, Typed), 'a function test of a wider result type');
    UseCall('$f instance of function(xs:integer, xs:integer) as xs:integer');
    CheckEqualsStr('false', CallIn(First, Typed), 'a function test of another arity');
    UseCall('function-name($f), function-arity($f)');
    CheckEqualsStr('1', CallIn(First, Typed), 'no name and the arity');
    { a captured value is the item's own: the host changes the sequence
      it bound after binding another one }
    Bound := LandrixXmlXPathStringItem(U('before'));
    First.BindValue(V, Bound);
    Captured := Item('function() { $v }');
    First.BindValue(V, LandrixXmlXPathEmpty);
    Bound.Items[0].Text := U('after');
    UseCall('$f()');
    CheckEqualsStr('before', CallIn(First, Captured), 'the value when the item was made');
    { a captured function item keeps its own binding }
    Zone := Item('let $g := implicit-timezone#0 return function() { $g() }');
    CheckEqualsStr('PT0S', CallIn(First, Zone), 'a captured implicit-timezone#0');
    CheckEqualsStr('error FOER0000', CallIn(Second, Zone), 'a captured implicit-timezone#0 in another evaluator');
    { a body that reads the implicit time zone or the clock (a call or a
      reference) belongs to the evaluator that made it }
    Zone := Item('let $z := implicit-timezone() return function() { $z eq implicit-timezone() }');
    CheckEqualsStr('true', CallIn(First, Zone), 'a body that calls implicit-timezone()');
    CheckEqualsStr('error FOER0000', CallIn(Second, Zone), 'a body that calls implicit-timezone() in another evaluator');
    Zone := Item('function() { current-dateTime#0() instance of xs:dateTime }');
    CheckEqualsStr('true', CallIn(First, Zone), 'a body that refers to current-dateTime#0');
    CheckEqualsStr('error FOER0000', CallIn(Second, Zone), 'a body that refers to current-dateTime#0 in another evaluator');
    Zone := Item('function() { current-date() instance of xs:date and current-time() instance of xs:time }');
    CheckEqualsStr('error FOER0000', CallIn(Second, Zone), 'a body that calls current-date() in another evaluator');
    { names compared as they are, not through a code page }
    CheckEqualsStr('false', ValueOf(U('function($x as element(') + Bytes([$E7, $94, $B2]) +
      U(')) {1} instance of function(element(') + Bytes([$E4, $B9, $99]) + U(')) as item()*')),
      'element names that differ outside ASCII');
    CheckEqualsStr('true', ValueOf(U('function($x as element(') + Bytes([$E7, $94, $B2]) +
      U(')) {1} instance of function(element(') + Bytes([$E7, $94, $B2]) + U(')) as item()*')),
      'the same element name outside ASCII');
    { a closure with captured nodes after ClearCache }
    UseCall('$f()');
    First.ClearCache;
    CheckEqualsStr('error FOER0000', CallIn(First, Nodes), 'captured nodes after ClearCache');
    { the second evaluator outlives the first }
    First.Free;
    First := nil;
    UseCall('$f(1)');
    CheckEqualsStr('6', CallIn(Second, Plain), 'a closure outlives its evaluator');
    Second.BindValue(F, LandrixXmlXPathEmpty);
  finally
    Call.Free;
    First.Free;
    Second.Free;
    for K := 0 to Integer(Functions.Count) - 1 do
      TObject(Functions[K]).Free;
    Functions.Free;
    Host.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ Function coercion (XPath 3.1 section 3.1.5.3, Saxon profile): a
  function item converted to a typed function test whose signature is not
  within it gets a wrapper that converts the arguments and the result at
  the call; one whose signature is within it stays as it is (as Saxon),
  so a wrapper coerced again to the same type does not grow a chain. The
  wrapper outlives its expression and keeps the evaluator the original is
  bound to. }
procedure TestFunctionCoercion;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  First, Second: TLandrixXmlXPathEvaluator;
  Call: TLandrixXmlXPathExpression;
  Pure, Plain, Nodes, Coerced, Again, Narrow, Value, Chain: TLandrixXmlXPathSequence;
  F, G, K: Integer;
  Raised: Boolean;
  Lazy: TLandrixXmlXPathExpression;
  Kinds: string;

  function SeqType(const Text: string): TLandrixXmlXPathSequenceType;
  begin
    Result := LandrixXmlXPathParseSequenceType(U(Text), Context);
  end;

  function Item(const S: string): TLandrixXmlXPathSequence;
  var
    E: TLandrixXmlXPathExpression;
  begin
    E := TLandrixXmlXPathExpression.Create(U(S), Context);
    try
      Result := First.EvaluateSequence(E, 0);
    finally
      E.Free;
    end;
  end;

  procedure UseCall(const Text: string);
  begin
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U(Text), Context);
  end;

  function CallIn(Evaluator: TLandrixXmlXPathEvaluator; const Value: TLandrixXmlXPathSequence): string;
  begin
    Evaluator.BindValue(F, Value);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Call, 0));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  First := nil;
  Second := nil;
  Call := nil;
  try
    Tree.LoadFromUtf8(U('<r><a/></r>'));
    Context.Profile := xppXPath31;
    F := Context.DeclareVariable(U('f'));
    First := TLandrixXmlXPathEvaluator.Create(Tree);
    First.SetGlobalCount(Context.VariableCount);
    Second := TLandrixXmlXPathEvaluator.Create(Tree);
    Second.SetGlobalCount(Context.VariableCount);
    Pure := Item('abs#1');
    Plain := Item('let $n := 5 return function($x) { $x + $n }');
    Nodes := Item('let $a := /r/a return function($x) { concat(local-name($a), $x) }');
    { within the type: not wrapped }
    Value := First.ConvertSequence(Pure, SeqType('function(xs:integer) as xs:numeric?'), 'test');
    Check(Value.Items[0].Payload = Pure.Items[0].Payload, 'abs#1 is within the type');
    Value := First.ConvertSequence(Plain, SeqType('function(xs:integer) as item()*'), 'test');
    Check(Value.Items[0].Payload = Plain.Items[0].Payload, 'an untyped inline function is within the type');
    { a wrapper: the expected signature, the original's name and arity }
    Coerced := First.ConvertSequence(Plain, SeqType('function(xs:integer) as xs:integer'), 'test');
    Check(Coerced.Items[0].Payload <> Plain.Items[0].Payload, 'a result type that is narrower: a wrapper');
    Plain := LandrixXmlXPathEmpty;
    UseCall('$f(1)');
    CheckEqualsStr('6', CallIn(First, Coerced), 'the wrapper after the original''s variable is gone');
    CheckEqualsStr('6', CallIn(Second, Coerced), 'a wrapper without nodes in another evaluator');
    UseCall('$f(''x'')');
    CheckEqualsStr('error XPTY0004', CallIn(First, Coerced), 'the argument converted at the call');
    UseCall('function-arity($f), empty(function-name($f)), $f instance of function(xs:integer) as xs:integer, ' +
      '$f instance of function(item()*) as item()*');
    CheckEqualsStr('1 true true false', CallIn(First, Coerced), 'the arity, name and signature of the wrapper');
    { the result converted at the call }
    Value := First.ConvertSequence(Nodes, SeqType('function(xs:string) as xs:integer'), 'test');
    UseCall('$f(''b'')');
    CheckEqualsStr('error XPTY0004', CallIn(First, Value), 'the result converted at the call');
    Value := First.ConvertSequence(Nodes, SeqType('function(xs:string) as xs:string'), 'test');
    CheckEqualsStr('ab', CallIn(First, Value), 'a wrapper of a closure with nodes');
    CheckEqualsStr('error FOER0000', CallIn(Second, Value), 'its nodes belong to the first evaluator');
    { coerced again: the same type or a wider one keeps the wrapper, a
      narrower one wraps it once more }
    Again := Coerced;
    for K := 1 to 1000 do
      Again := First.ConvertSequence(Again, SeqType('function(xs:integer) as xs:integer'), 'test');
    Check(Again.Items[0].Payload = Coerced.Items[0].Payload, 'the same type: no chain');
    Again := First.ConvertSequence(Coerced, SeqType('function(xs:integer) as xs:decimal'), 'test');
    Check(Again.Items[0].Payload = Coerced.Items[0].Payload, 'a wider type: no chain');
    Again := First.ConvertSequence(Coerced, SeqType('function(xs:short) as xs:integer'), 'test');
    Check(Again.Items[0].Payload = Coerced.Items[0].Payload, 'a narrower parameter: no chain');
    Narrow := First.ConvertSequence(Coerced, SeqType('function(xs:integer) as xs:double'), 'test');
    Check(Narrow.Items[0].Payload <> Coerced.Items[0].Payload, 'another result type: a new wrapper');
    UseCall('$f(2) instance of xs:double');
    CheckEqualsStr('true', CallIn(First, Narrow), 'the wrapper of a wrapper promotes the result');
    Narrow := First.ConvertSequence(Coerced, SeqType('function(xs:integer) as xs:short'), 'test');
    UseCall('$f(2)');
    CheckEqualsStr('error XPTY0004', CallIn(First, Narrow), 'an xs:integer result is no xs:short');
    { another arity: XPTY0004 of function coercion }
    Raised := False;
    try
      First.ConvertSequence(Pure, SeqType('function(xs:integer, xs:integer) as item()*'), 'test');
    except
      on E: ELandrixXmlXPathCoercionError do
        Raised := E.XPathCode = 'XPTY0004';
    end;
    Check(Raised, 'another arity');
    Raised := False;
    try
      First.ConvertSequence(LandrixXmlXPathStringItem(U('x')), SeqType('function(xs:integer) as item()*'), 'test');
    except
      on E: ELandrixXmlXPathError do
        Raised := (E.XPathCode = 'XPTY0004') and not (E is ELandrixXmlXPathCoercionError);
    end;
    Check(Raised, 'a string is no function item (no coercion error)');
    { wrapper calls are no level of MaxDepth, but no more than twice
      MaxDepth of them may be nested: two function types neither of which
      is within the other wrap again and again }
    Chain := Item('function($a as xs:integer, $b as xs:integer?) { $a + $b }');
    for K := 1 to 150 do
    begin
      Chain := First.ConvertSequence(Chain, SeqType('function(xs:integer?, xs:integer) as item()*'), 'test');
      Chain := First.ConvertSequence(Chain, SeqType('function(xs:integer, xs:integer?) as item()*'), 'test');
    end;
    UseCall('$f(1, 2)');
    First.MaxDepth := 149;
    CheckEqualsStr('error FOER0000', CallIn(First, Chain), 'a chain of 300 wrappers stops at twice MaxDepth');
    First.MaxDepth := 150;
    CheckEqualsStr('3', CallIn(First, Chain), 'the same chain within a larger MaxDepth');
    First.MaxDepth := 0;
    UseCall('$f(-1)');
    Value := First.ConvertSequence(Pure, SeqType('function(xs:integer) as xs:integer'), 'test');
    CheckEqualsStr('error FOER0000', CallIn(First, Value), 'a wrapper with MaxDepth 0');
    First.MaxDepth := 1;
    CheckEqualsStr('1', CallIn(First, Value), 'a wrapper and abs#1 are no levels of MaxDepth');
    First.MaxDepth := 500;
    Chain := LandrixXmlXPathEmpty;
    First.BindValue(F, LandrixXmlXPathEmpty);
    { a lazy variable keeps the class of a coercion error for every read }
    G := Context.DeclareVariable(U('g'));
    First.SetGlobalCount(Context.VariableCount);
    Lazy := TLandrixXmlXPathExpression.Create(U('concat#2'), Context);
    try
      First.BindLazyAs(G, Lazy, 0, SeqType('function(xs:integer) as item()*'), 'XTTE0570');
      UseCall('$g');
      Kinds := '';
      for K := 1 to 2 do
        try
          First.EvaluateSequence(Call, 0);
          Kinds := Kinds + 'none ';
        except
          on E: ELandrixXmlXPathCoercionError do
            Kinds := Kinds + E.XPathCode + ' ';
          on E: ELandrixXmlXPathError do
            Kinds := Kinds + 'other ' + E.XPathCode + ' ';
        end;
      CheckEqualsStr('XPTY0004 XPTY0004 ', Kinds, 'a coercion error read twice');
    finally
      First.BindValue(G, LandrixXmlXPathEmpty);
      Lazy.Free;
    end;
    { the same when the error is the left operand of "or", which the
      right one does not decide }
    Lazy := TLandrixXmlXPathExpression.Create(
      U('function($f as function() as item()*) { true() }(abs#1) or false()'), Context);
    try
      First.BindLazy(G, Lazy, 0);
      Kinds := '';
      for K := 1 to 2 do
        try
          First.EvaluateSequence(Call, 0);
          Kinds := Kinds + 'none ';
        except
          on E: ELandrixXmlXPathCoercionError do
            Kinds := Kinds + E.XPathCode + ' ';
          on E: ELandrixXmlXPathError do
            Kinds := Kinds + 'other ' + E.XPathCode + ' ';
        end;
      CheckEqualsStr('XPTY0004 XPTY0004 ', Kinds, 'a coercion error of the left operand of or');
    finally
      First.BindValue(G, LandrixXmlXPathEmpty);
      Lazy.Free;
    end;
    { a long chain is freed without recursion }
    Chain := Item('function($a as xs:integer, $b as xs:integer?) { $a + $b }');
    for K := 1 to 50000 do
    begin
      Chain := First.ConvertSequence(Chain, SeqType('function(xs:integer?, xs:integer) as item()*'), 'test');
      Chain := First.ConvertSequence(Chain, SeqType('function(xs:integer, xs:integer?) as item()*'), 'test');
    end;
    UseCall('$f(1, 2)');
    CheckEqualsStr('error FOER0000', CallIn(First, Chain), 'a chain of 100,000 wrappers stops at MaxDepth');
    First.BindValue(F, LandrixXmlXPathEmpty);
    Chain := LandrixXmlXPathEmpty;
    Check(True, 'a chain of 100,000 wrappers freed');
    First.Free;
    First := nil;
    UseCall('$f(-1)');
    Value := Second.ConvertSequence(Pure, SeqType('function(xs:integer) as xs:string'), 'test');
    CheckEqualsStr('error XPTY0004', CallIn(Second, Value), 'abs#1 returns no xs:string');
    Value := Second.ConvertSequence(Pure, SeqType('function(xs:integer) as xs:integer'), 'test');
    CheckEqualsStr('1', CallIn(Second, Value), 'a built-in wrapper outlives the first evaluator');
    Second.BindValue(F, LandrixXmlXPathEmpty);
  finally
    Call.Free;
    First.Free;
    Second.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ Partial function application (XPath 3.0, Saxon profile): the items
  outlive their expression, keep the evaluator of their target or of the
  nodes among their fixed arguments, count towards MaxDepth when called,
  and a long chain of them is freed without recursion. }
procedure TestPartialApplication;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  First, Second: TLandrixXmlXPathEvaluator;
  Host: THostFunctions;
  Functions: TList;
  Def: TLandrixXmlXPathFunctionDef;
  Call, Step, Step2: TLandrixXmlXPathExpression;
  Pure, Nodes, Hosted, Closure, Chain: TLandrixXmlXPathSequence;
  Coerce: TLandrixXmlXPathSequenceType;
  F, K: Integer;

  function Item(const S: string): TLandrixXmlXPathSequence;
  var
    E: TLandrixXmlXPathExpression;
  begin
    E := TLandrixXmlXPathExpression.Create(U(S), Context);
    try
      Result := First.EvaluateSequence(E, 0);
    finally
      E.Free;
    end;
  end;

  procedure UseCall(const Text: string);
  begin
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U(Text), Context);
  end;

  { the item made by evaluating Text 100,000 times, $f bound to the item
    before (first Pure) }
  procedure BuildChain(const Text: string);
  var
    I: Integer;
  begin
    Step.Free;
    Step := nil;
    Step := TLandrixXmlXPathExpression.Create(U(Text), Context);
    Chain := Pure;
    for I := 1 to 100000 do
    begin
      First.BindValue(F, Chain);
      Chain := First.EvaluateSequence(Step, 0);
    end;
    First.BindValue(F, LandrixXmlXPathEmpty);
  end;

  { the error code of parsing S in a profile, or '' }
  function ParseCode(const S: string; Profile: TLandrixXmlXPathProfile): string;
  var
    E: TLandrixXmlXPathExpression;
  begin
    Result := '';
    Context.Profile := Profile;
    try
      try
        E := TLandrixXmlXPathExpression.Create(U(S), Context);
        E.Free;
      except
        on X: ELandrixXmlXPathError do
          Result := X.XPathCode;
      end;
    finally
      Context.Profile := xppXPath31;
    end;
  end;

  function CallIn(Evaluator: TLandrixXmlXPathEvaluator; const Value: TLandrixXmlXPathSequence): string;
  begin
    Evaluator.BindValue(F, Value);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Call, 0));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Host := THostFunctions.Create;
  Functions := TList.Create;
  First := nil;
  Second := nil;
  Call := nil;
  Step := nil;
  Step2 := nil;
  try
    Tree.LoadFromUtf8(U('<r><a>x</a><b/></r>'));
    Context.Profile := xppXPath31;
    Context.AddNamespace(U('h'), U('urn:h'));
    K := Context.DeclareFunction(U('urn:h'), U('double'), 1);
    Context.SetFunctionFlags(K, []);
    Def := TLandrixXmlXPathFunctionDef.Create;
    Def.Name := 'h:double';
    Def.Host := Host.Call;
    Def.Tag := 2;
    Functions.Add(Def);
    Host.DoubleExpr := TLandrixXmlXPathExpression.Create(U('. * 2'), nil);
    F := Context.DeclareVariable(U('f'));
    First := TLandrixXmlXPathEvaluator.Create(Tree);
    First.Functions := Functions;
    First.SetGlobalCount(Context.VariableCount);
    Second := TLandrixXmlXPathEvaluator.Create(Tree);
    Second.Functions := Functions;
    Second.SetGlobalCount(Context.VariableCount);
    { the items, their expressions freed }
    Pure := Item('substring(?, 2, ?)');
    Nodes := Item('function($n, $s) { concat($n, $s) }(/r/a, ?)');
    Hosted := Item('h:double(?)');
    Closure := Item('let $k := 10 return function($a, $b) { $a * $k + $b }(?, 5)');
    UseCall('$f(''abcd'', 2)');
    CheckEqualsStr('bc', CallIn(First, Pure), 'a partial application after its expression is freed');
    CheckEqualsStr('bc', CallIn(Second, Pure), 'a built-in without nodes in another evaluator');
    UseCall('$f(''y'')');
    CheckEqualsStr('xy', CallIn(First, Nodes), 'a fixed node argument');
    CheckEqualsStr('error FOER0000', CallIn(Second, Nodes), 'its nodes belong to the first evaluator');
    UseCall('$f(4)');
    CheckEqualsStr('8', CallIn(First, Hosted), 'a host function');
    CheckEqualsStr('error FOER0000', CallIn(Second, Hosted), 'a user function belongs to the first evaluator');
    CheckEqualsStr('45', CallIn(First, Closure), 'an inline function with a captured value');
    CheckEqualsStr('45', CallIn(Second, Closure), 'the same in another evaluator');
    UseCall('function-arity($f), empty(function-name($f))');
    CheckEqualsStr('2 true', CallIn(First, Pure), 'the arity and the name of a partial application');
    { neither the partial application nor abs is a level of MaxDepth }
    UseCall('$f(-1)');
    Pure := Item('abs(?)');
    First.MaxDepth := 0;
    CheckEqualsStr('error FOER0000', CallIn(First, Pure), 'a partial application with MaxDepth 0');
    First.MaxDepth := 1;
    CheckEqualsStr('1', CallIn(First, Pure), 'a partial application and abs#1 within MaxDepth 1');
    First.MaxDepth := 500;
    { a question mark that is no placeholder is the unary lookup operator;
      neither placeholders, lookups nor the arrow operator exist in the
      XPath 2.0 profile }
    CheckEqualsStr('', ParseCode('abs(?x)', xppXPath31), 'a lookup in an argument');
    CheckEqualsStr('', ParseCode('abs(? (: c :) 1)', xppXPath31), 'a numeric lookup in an argument');
    CheckEqualsStr('', ParseCode('abs(? (: c :) )', xppXPath31), 'a placeholder before a comment');
    CheckEqualsStr('XPST0003', ParseCode('abs(?x)', xppXPath20), 'a lookup in XPath 2.0');
    CheckEqualsStr('XPST0003', ParseCode('map { 1 : 2 }', xppXPath20), 'a map in XPath 2.0');
    CheckEqualsStr('XPST0003', ParseCode('[1]', xppXPath20), 'an array in XPath 2.0');
    CheckEqualsStr('XPST0017', ParseCode('map(1)', xppXPath20), 'map is no reserved name in XPath 2.0');
    CheckEqualsStr('', ParseCode('abs(?)', xppXPath31), 'a placeholder');
    CheckEqualsStr('XPST0003', ParseCode('abs(?)', xppXPath20), 'a placeholder in XPath 2.0');
    CheckEqualsStr('XPST0003', ParseCode('1 => abs()', xppXPath20), 'the arrow operator in XPath 2.0');
    { a chain of partial applications: stops at MaxDepth when called, and
      is freed without recursion }
    Step := TLandrixXmlXPathExpression.Create(U('$f(?)'), Context);
    Chain := Pure;
    for K := 1 to 100000 do
    begin
      First.BindValue(F, Chain);
      Chain := First.EvaluateSequence(Step, 0);
    end;
    CheckEqualsStr('error FOER0000', CallIn(First, Chain), 'a chain of 100,000 partial applications');
    First.BindValue(F, LandrixXmlXPathEmpty);
    Chain := LandrixXmlXPathEmpty;
    Check(True, 'a chain of 100,000 partial applications freed');
    { chains through captured values: each item holds the one before as a
      fixed argument or as a captured variable; freed without recursion }
    Step.Free;
    Step := nil;
    Step := TLandrixXmlXPathExpression.Create(U('function($p, $x) { $x }($f, ?)'), Context);
    Chain := Pure;
    for K := 1 to 100000 do
    begin
      First.BindValue(F, Chain);
      Chain := First.EvaluateSequence(Step, 0);
    end;
    UseCall('$f(7)');
    CheckEqualsStr('7', CallIn(First, Chain), 'the last of 100,000 items holding the one before as an argument');
    First.BindValue(F, LandrixXmlXPathEmpty);
    Chain := LandrixXmlXPathEmpty;
    Check(True, 'a chain of 100,000 fixed arguments freed');
    Step.Free;
    Step := nil;
    Step := TLandrixXmlXPathExpression.Create(U('let $g := $f return function() { count($g) }'), Context);
    Chain := Pure;
    for K := 1 to 100000 do
    begin
      First.BindValue(F, Chain);
      Chain := First.EvaluateSequence(Step, 0);
    end;
    UseCall('$f()');
    CheckEqualsStr('1', CallIn(First, Chain), 'the last of 100,000 closures holding the one before');
    First.BindValue(F, LandrixXmlXPathEmpty);
    Chain := LandrixXmlXPathEmpty;
    Check(True, 'a chain of 100,000 closures freed');
    { the item before held twice }
    BuildChain('function($p, $q, $x) { $x }($f, $f, ?)');
    UseCall('$f(7)');
    CheckEqualsStr('7', CallIn(First, Chain), 'the last of 100,000 items holding the one before twice');
    First.BindValue(F, LandrixXmlXPathEmpty);
    Chain := LandrixXmlXPathEmpty;
    Check(True, 'a chain of 100,000 items holding the one before twice freed');
    { the item before held as the focus of a reference }
    BuildChain('$f ! lang(?)');
    UseCall('function-arity($f)');
    CheckEqualsStr('1', CallIn(First, Chain), 'the last of 100,000 items holding the one before as a focus');
    First.BindValue(F, LandrixXmlXPathEmpty);
    Chain := LandrixXmlXPathEmpty;
    Check(True, 'a chain of 100,000 items holding the one before as a focus freed');
    { coerced items, partial applications and closures in turn }
    Step.Free;
    Step := nil;
    Step := TLandrixXmlXPathExpression.Create(U('function($p, $x) { $x }($f, ?)'), Context);
    Step2 := TLandrixXmlXPathExpression.Create(U('let $g := $f return function($x) { if (empty($g)) then 0 else $x }'),
      Context);
    Coerce := LandrixXmlXPathParseSequenceType(U('function(xs:integer) as xs:integer'), Context);
    Chain := Item('abs#1');
    for K := 1 to 100000 do
    begin
      First.BindValue(F, Chain);
      case K mod 3 of
        0: Chain := First.EvaluateSequence(Step, 0);
        1: Chain := First.EvaluateSequence(Step2, 0);
      else
        Chain := First.ConvertSequence(Chain, Coerce, 'test');
      end;
    end;
    First.BindValue(F, LandrixXmlXPathEmpty);
    UseCall('$f(7)');
    CheckEqualsStr('7', CallIn(First, Chain), 'the last of a mixed chain of 100,000 (its closures do not call the item before)');
    First.BindValue(F, LandrixXmlXPathEmpty);
    Chain := LandrixXmlXPathEmpty;
    Check(True, 'a mixed chain of 100,000 freed');
    Second.BindValue(F, LandrixXmlXPathEmpty);
  finally
    Step.Free;
    Step2.Free;
    Call.Free;
    First.Free;
    Second.Free;
    for K := 0 to Integer(Functions.Count) - 1 do
      TObject(Functions[K]).Free;
    Functions.Free;
    Host.DoubleExpr.Free;
    Host.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ The higher-order functions: a callback that fails in the middle of the
  loop, a host function as callback, a callback that belongs to another
  evaluator, long folds without stack per item, and the result of
  function-lookup in another evaluator. }
procedure TestHigherOrderFunctions;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  First, Second: TLandrixXmlXPathEvaluator;
  Host: THostFunctions;
  Functions: TList;
  Def: TLandrixXmlXPathFunctionDef;
  Call: TLandrixXmlXPathExpression;
  Nodes, Lookup: TLandrixXmlXPathSequence;
  F, K: Integer;
  Source: string;

  function Run(Evaluator: TLandrixXmlXPathEvaluator; const Text: string): string;
  var
    E: TLandrixXmlXPathExpression;
  begin
    E := TLandrixXmlXPathExpression.Create(U(Text), Context);
    try
      try
        Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(E, 0));
      except
        on X: ELandrixXmlXPathError do
          Result := 'error ' + X.XPathCode;
      end;
    finally
      E.Free;
    end;
  end;

  function Item(const Text: string): TLandrixXmlXPathSequence;
  var
    E: TLandrixXmlXPathExpression;
  begin
    E := TLandrixXmlXPathExpression.Create(U(Text), Context);
    try
      Result := First.EvaluateSequence(E, 0);
    finally
      E.Free;
    end;
  end;

  function CallIn(Evaluator: TLandrixXmlXPathEvaluator; const Value: TLandrixXmlXPathSequence;
    const Text: string): string;
  begin
    Call.Free;
    Call := nil;
    Call := TLandrixXmlXPathExpression.Create(U(Text), Context);
    Evaluator.BindValue(F, Value);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Call, 0));
    except
      on X: ELandrixXmlXPathError do
        Result := 'error ' + X.XPathCode;
    end;
    Evaluator.BindValue(F, LandrixXmlXPathEmpty);
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Host := THostFunctions.Create;
  Functions := TList.Create;
  First := nil;
  Second := nil;
  Call := nil;
  try
    Tree.LoadFromUtf8(U('<r><a>x</a><a>y</a></r>'));
    Context.Profile := xppXPath31;
    Context.AddNamespace(U('h'), U('urn:h'));
    K := Context.DeclareFunction(U('urn:h'), U('count'), 1);
    Context.SetFunctionFlags(K, []);
    Def := TLandrixXmlXPathFunctionDef.Create;
    Def.Name := 'h:count';
    Def.Host := Host.Call;
    Def.Tag := 1;
    Functions.Add(Def);
    F := Context.DeclareVariable(U('f'));
    First := TLandrixXmlXPathEvaluator.Create(Tree);
    First.Functions := Functions;
    First.SetGlobalCount(Context.VariableCount);
    Second := TLandrixXmlXPathEvaluator.Create(Tree);
    Second.Functions := Functions;
    Second.SetGlobalCount(Context.VariableCount);
    { an error of the callback in the middle of the loop ends the call }
    Host.Calls := 0;
    CheckEqualsStr('error FOER0000', Run(First, 'for-each(1 to 5, function($x) { if ($x = 3) then error() ' +
      'else h:count($x) })'), 'an error in the third call');
    CheckEquals(2, Host.Calls, 'two calls before the error');
    CheckEqualsStr('error XPTY0004', Run(First, 'filter(1 to 5, function($x) { if ($x = 4) then 1 ' +
      'else true() })'), 'filter: a callback result that is no xs:boolean');
    { a host function as callback, through a reference and through
      function-lookup }
    Host.Calls := 0;
    CheckEqualsStr('1 2 3', Run(First, 'for-each(1 to 3, h:count#1)'), 'a host function as callback');
    CheckEqualsStr('4', Run(First, 'function-lookup(QName(''urn:h'', ''count''), 1)(())'),
      'a host function through function-lookup');
    CheckEqualsStr('true', Run(First, 'empty(function-lookup(QName(''urn:h'', ''count''), 2))'),
      'function-lookup of another arity');
    { a callback that holds nodes of the first evaluator }
    Nodes := Item('let $a := /r/a return function($x) { $a[$x] }');
    CheckEqualsStr('x y', CallIn(First, Nodes, 'for-each(1 to 2, $f)'), 'a callback with nodes');
    CheckEqualsStr('error FOER0000', CallIn(Second, Nodes, 'for-each(1 to 2, $f)'),
      'its nodes belong to the first evaluator');
    CheckEqualsStr('error FOER0000', CallIn(Second, Nodes, 'sort(1 to 2, (), $f)'),
      'also as a sort key');
    { function-lookup of a host function belongs to the evaluator that
      made it }
    Lookup := Item('function-lookup(QName(''urn:h'', ''count''), 1)');
    CheckEqualsStr('error FOER0000', CallIn(Second, Lookup, '$f(1)'), 'function-lookup in another evaluator');
    { an inline function whose body calls function-lookup (which may find
      a function of the evaluator) belongs to the evaluator that made it }
    Lookup := Item('function() { function-lookup(QName(''urn:h'', ''count''), 1)(()) }');
    Host.Calls := 0;
    CheckEqualsStr('1', CallIn(First, Lookup, '$f()'), 'a closure with function-lookup');
    CheckEqualsStr('error FOER0000', CallIn(Second, Lookup, '$f()'),
      'a closure with function-lookup in another evaluator');
    Lookup := Item('function() { function-lookup#2(QName(''urn:h'', ''count''), 1)(()) }');
    CheckEqualsStr('error FOER0000', CallIn(Second, Lookup, '$f()'),
      'a closure with a reference function-lookup#2 in another evaluator');
    { long loops: no stack per item }
    CheckEqualsStr('500000500000', Run(First, 'fold-left(1 to 1000000, 0, function($a, $b) { $a + $b })'),
      'fold-left over a million items');
    CheckEqualsStr('500000500000', Run(First, 'fold-right(1 to 1000000, 0, function($a, $b) { $a + $b })'),
      'fold-right over a million items');
    CheckEqualsStr('1000000', Run(First, 'count(sort(reverse(1 to 1000000)))'), 'sort of a million items');
    CheckEqualsStr('1 2 3', Run(First, 'sort(reverse(1 to 1000000))[position() <= 3]'), 'in order');
    { a callback that calls a higher-order function in turn stops at
      MaxDepth }
    First.MaxDepth := 50;
    CheckEqualsStr('error FOER0000', Run(First, 'let $g := function($g, $n) { for-each($n, function($x) ' +
      '{ $g($g, $x + 1) }) } return $g($g, 1)'), 'nested callbacks stop at MaxDepth');
    { the recursion through a built-in, a partial application or a coerced
      callback counts the user function only }
    for K := 0 to 3 do
    begin
      case K of
        0: Source := 'for-each($n - 1, $g($g, ?))';
        1: Source := 'for-each#2($n - 1, $g($g, ?))';
        2: Source := 'fold-left($n - 1, $g, $g)';
      else
        Source := 'sort(($n - 1, 0), (), $g($g, ?))[1] * 0 + $n - 1';
      end;
      Source := 'let $g := function($g, $n) { if ($n = 0) then 0 else 1 + ' + Source + ' } return $g($g, ';
      CheckEqualsStr('49', Run(First, Source + '49)'), 'recursion through built-in functions ' + IntToStr(K));
      CheckEqualsStr('error FOER0000', Run(First, Source + '50)'),
        'recursion through built-in functions beyond MaxDepth ' + IntToStr(K));
    end;
    First.MaxDepth := 500;
    Nodes := LandrixXmlXPathEmpty;
    Lookup := LandrixXmlXPathEmpty;
  finally
    Call.Free;
    First.Free;
    Second.Free;
    for K := 0 to Integer(Functions.Count) - 1 do
      TObject(Functions[K]).Free;
    Functions.Free;
    Host.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ The stack budget in MatchesPattern (one level per step) and StackBase
  (the budget counted from a frame further out). }
procedure TestPatternStackBudget;
const
  Depth = 2000;
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  R: TLandrixXmlXPathResult;
  Text: string;
  I, Leaf: Integer;
  Raised: string;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  Expr := nil;
  R := nil;
  try
    { a tree built through the API has no depth limit }
    Tree.BeginBuild(True);
    for I := 1 to Depth do
      Tree.BuildStartElement(U(''), U(''), U('a'));
    for I := 1 to Depth do
      Tree.BuildEndElement;
    Tree.EndBuild;
    Leaf := Depth;
    Text := '/';
    for I := 1 to Depth do
    begin
      if I > 1 then
        Text := Text + '/';
      Text := Text + 'a';
    end;
    Expr := TLandrixXmlXPathExpression.Create(U(Text), nil);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Check(Evaluator.MatchesPattern(Expr, Leaf, False), 'the deepest a, within the default budget');
    Evaluator.MaxStackBytes := 4096;
    Raised := '';
    try
      Evaluator.MatchesPattern(Expr, Leaf, False);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode + ' ' + IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Raised, 'a step per level beyond 4 KB of stack');
    { StackBase: 64 KB are enough for "1" counted from the start of the
      evaluation, not from a base 512 KB further out (an address that is
      only compared, never read) }
    Evaluator.MaxStackBytes := 65536;
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('1'), nil);
    R := Evaluator.Evaluate(Expr, 0);
    CheckEquals(1, R.Count, '"1" within 64 KB');
    R.Free;
    R := nil;
    Evaluator.StackBase := PAnsiChar(@Raised) + 524288;
    Raised := '';
    try
      R := Evaluator.Evaluate(Expr, 0);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode + ' ' + IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Raised, 'the budget from StackBase');
    Evaluator.StackBase := nil;
    Evaluator.MaxStackBytes := 0;
  finally
    R.Free;
    Expr.Free;
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ MatchesPattern decides for every node what EvaluatePattern returns,
  for paths it walks from the node upwards and for those it hands to
  EvaluatePattern (a function at the start, a dynamic error in a
  predicate); a node without parent matches the first step of a relative
  pattern only. }
procedure TestMatchesPattern;
const
  Patterns: array[0..25] of string = (
    '//a', '//a/b', '//b[1]', '//b[@k]', '//b[last()]', '/r', '/r/a', '//a//b', '//text()', '//@k',
    '//b[@k = ''2'']', '//*[2]', '//node()', '//a[b]/b[2]', '//comment()', '//c/@k',
    '//b[position() mod 2 = 0]', '//b[xs:integer(@k) = 2]', '//b[xs:integer(@k) = 2][1]',
    '//*[@k][1]', '/', '//processing-instruction()', '//a[1]//b[2]', '/r/a[2]/b',
    '/r/descendant-or-self::node()', '//b[@k][xs:integer(@k) > 0]');
var
  Tree, Top, Second, Attr: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  V: TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr: TLandrixXmlXPathExpression;
  S: TLandrixXmlXPathSequence;
  I, J, N, Base: Integer;
  Expected, Rel: Boolean;
  Raised: string;

  function Compile(const Text: string): TLandrixXmlXPathExpression;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(Text), nil);
    Result := Expr;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Top := TLandrixXmlXPathTree.Create;
  Second := TLandrixXmlXPathTree.Create;
  Attr := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := nil;
  Expr := nil;
  try
    Tree.LoadFromUtf8(U('<r><!--c--><a><b k="1"/><b/><b k="x">t</b><b k="2"/></a><a><b k="2"/><c k="3"><b/></c></a>' +
      '<?p d?>u</r>'));
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    for I := 0 to High(Patterns) do
    begin
      Compile(Patterns[I]);
      S := Evaluator.EvaluatePattern(Expr, 0);
      for N := 0 to Tree.Count - 1 do
      begin
        Expected := False;
        for J := 0 to S.Count - 1 do
          if S.Items[J].Node = N then
            Expected := True;
        for J := 0 to 1 do
        begin
          Rel := J = 1;
          if Rel and ((Patterns[I] = '/') or (Copy(Patterns[I], 1, 2) <> '//')) then
            Continue;
          Check(Evaluator.MatchesPattern(Expr, N, Rel) = Expected, Patterns[I] + ' on node ' + IntToStr(N) +
            ' relative ' + IntToStr(J));
        end;
      end;
    end;
    { a pattern starting with a function goes through EvaluatePattern }
    Compile('id(''none'')/b');
    Check(not Evaluator.MatchesPattern(Expr, 3, False), 'a function at the start');
    { trees without document node }
    Top.BeginBuild(False);
    Top.BuildStartElement(U(''), U(''), U('a'));
    Top.BuildStartElement(U(''), U(''), U('b'));
    Top.BuildEndElement;
    Top.BuildEndElement;
    Top.EndBuild;
    Base := Evaluator.AddTree(Top);
    Check(Evaluator.MatchesPattern(Compile('//a'), Base, True), 'a top element: relative pattern');
    Check(not Evaluator.MatchesPattern(Expr, Base, False), 'a top element: "//a" needs a document node');
    Check(Evaluator.MatchesPattern(Compile('//a[1]'), Base, True), 'a top element: its own position');
    Check(not Evaluator.MatchesPattern(Compile('//a[2]'), Base, True), 'a top element: no second');
    Check(Evaluator.MatchesPattern(Compile('//a/b'), Base + 1, True), 'below a top element');
    Check(not Evaluator.MatchesPattern(Expr, Base + 1, False), 'below a top element: "//a/b" absolute');
    Check(not Evaluator.MatchesPattern(Compile('//x/a'), Base, True), 'a top element has no parent x');
    { a dynamic error on a sibling does not matter (the predicate cannot
      read the position) }
    Second.BeginBuild(False);
    Second.BuildStartElement(U(''), U(''), U('a'));
    Second.BuildStartElement(U(''), U(''), U('b'));
    Second.BuildAttribute(U(''), U(''), U('k'), U('1'));
    Second.BuildEndElement;
    Second.BuildStartElement(U(''), U(''), U('b'));
    Second.BuildAttribute(U(''), U(''), U('k'), U('x'));
    Second.BuildEndElement;
    Second.BuildEndElement;
    Second.EndBuild;
    Base := Evaluator.AddTree(Second);
    Compile('//b[xs:integer(@k) = 1]');
    Check(Evaluator.MatchesPattern(Expr, Base + 1, True), 'the b before the failing one');
    Check(not Evaluator.MatchesPattern(Expr, Base + 3, True), 'the failing b');
    { with a positional predicate the siblings count: the error on one
      concerns only that one and those after it (as in Saxon, case
      tests/data/xslt/pattern-error-parts) }
    Check(Evaluator.MatchesPattern(Compile('//b[xs:integer(@k) = 1][1]'), Base + 1, True),
      'a positional predicate and an error on a later sibling without document node');
    Check(not Evaluator.MatchesPattern(Expr, Base + 3, True),
      'a positional predicate and the failing node without document node');
    { an implementation limit stays an error, as in EvaluatePattern }
    for J := 0 to 1 do
    begin
      if J = 0 then
        Compile('//b[matches(@k, ''(ab){100000}'')]')
      else
        Compile('//b[matches(@k, ''(ab){100000}'')][1]');
      Raised := '';
      try
        Evaluator.MatchesPattern(Expr, 4, False);
      except
        on E: ELandrixXmlXPathError do
          Raised := E.XPathCode;
      end;
      Expected := False;
      try
        Evaluator.EvaluatePattern(Expr, 0);
      except
        on E: ELandrixXmlXPathError do
          Expected := E.XPathCode = Raised;
      end;
      Check((Raised <> '') and Expected, 'the same error as EvaluatePattern ' + IntToStr(J) + ': ' + Raised);
    end;
    { an attribute without parent }
    Attr.BeginBuild(False);
    Attr.BuildAttribute(U(''), U(''), U('k'), U('1'));
    Attr.EndBuild;
    Base := Evaluator.AddTree(Attr);
    Check(Evaluator.MatchesPattern(Compile('//@k'), Base, True), 'an attribute at the top: relative pattern');
    Check(not Evaluator.MatchesPattern(Expr, Base, False), 'an attribute at the top: absolute pattern');
    Check(not Evaluator.MatchesPattern(Compile('//@j'), Base, True), 'an attribute at the top: another name');
    { the fallback does not assume document order: a variable's nodes }
    Context.DeclareVariable(U('v'));
    Evaluator.SetGlobalCount(1);
    V := LandrixXmlXPathNodeItem(4);
    LandrixXmlXPathAppend(V, LandrixXmlXPathNodeItem(3).Items[0]);
    Evaluator.BindValue(0, V);
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U('$v'), Context);
    Check(Evaluator.MatchesPattern(Expr, 3, False), 'a variable: the second node');
    Check(Evaluator.MatchesPattern(Expr, 4, False), 'a variable: the first node');
    Check(not Evaluator.MatchesPattern(Expr, 5, False), 'a variable: another node');
  finally
    Expr.Free;
    Evaluator.Free;
    Top.Free;
    Second.Free;
    Attr.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ A step or filter of a pattern with a predicate that reads the position
  is evaluated once for the siblings, and a pattern that goes through
  EvaluatePattern (a filter with a position at the start, a dynamic error
  in a predicate before a position) once for the tree; the nodes are kept
  for the next candidates. MatchesPattern still decides for every node
  what EvaluatePattern returns, and nothing is kept that depends on more
  than the context node. }
procedure TestPatternPositions;
const
  Patterns: array[0..14] of string = (
    '//b[position() mod 2 = 0]', '//b[position() mod 2 = 1]', '//b[position() > 1]',
    '//b[position() != last()]', '//b[@j][position() mod 2 = 0]', '/r/a/b[last() - 1]',
    '/r/a/(b)[position() mod 2 = 0]', '/r/descendant::b[position() mod 2 = 0]', '//a/(b | c)[position() > 20]',
    '//b[xs:integer(@k) > 0][position() mod 2 = 0]', '//b[position() mod 2 = 0][xs:integer(@k) > 0]',
    '(//b)[position() mod 2 = 0]', '(//b)[position() mod 2 = 1]',
    '/r/descendant::b[xs:integer(@k) > 0][position() mod 2 = 0]', '//b[position() > last() - 3]');
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr, Zero, One: TLandrixXmlXPathExpression;
  S: TLandrixXmlXPathSequence;
  Text: string;
  I, G, L, FirstA, B: Integer;

  procedure Compile(const Text: string);
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(Text), Context);
  end;

  { every pattern on every node, twice: the second time the nodes kept
    for another pattern or parent are there }
  procedure Compare(const Note: string);
  var
    I, J, N, Pass: Integer;
    Expected, Rel: Boolean;
  begin
    for Pass := 0 to 1 do
      for I := 0 to High(Patterns) do
      begin
        Compile(Patterns[I]);
        S := Evaluator.EvaluatePattern(Expr, 0);
        for N := 0 to Tree.Count - 1 do
        begin
          Expected := False;
          for J := 0 to S.Count - 1 do
            if S.Items[J].Node = N then
              Expected := True;
          for J := 0 to 1 do
          begin
            Rel := J = 1;
            if Rel and (Copy(Patterns[I], 1, 2) <> '//') then
              Continue;
            Check(Evaluator.MatchesPattern(Expr, N, Rel) = Expected, Note + Patterns[I] + ' on node ' + IntToStr(N) +
              ' relative ' + IntToStr(J) + ' pass ' + IntToStr(Pass));
          end;
        end;
      end;
  end;

  { the children b of the first a that the pattern matches, as their
    positions; current() is the node being matched, as in XSLT }
  function Matched: string;
  var
    N, Position: Integer;
  begin
    Result := '';
    Position := 0;
    N := Tree.FirstChild(FirstA);
    while N >= 0 do
    begin
      Inc(Position);
      Evaluator.CurrentNode := N;
      if (Position <= 6) and Evaluator.MatchesPattern(Expr, N, False) then
        Result := Result + IntToStr(Position) + ' ';
      N := Tree.NextSibling[N];
    end;
    Evaluator.CurrentNode := -1;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := nil;
  Expr := nil;
  Zero := nil;
  One := nil;
  try
    { 40 and 21 children b (enough for their steps to be kept), one of
      the second parent's with a k that is no integer }
    Text := '<r><a>';
    for I := 1 to 40 do
      if I mod 3 = 0 then
        Text := Text + '<b k="' + IntToStr(I) + '" j="1"/>'
      else
        Text := Text + '<b k="' + IntToStr(I) + '"/>';
    Text := Text + '</a><a>';
    for I := 1 to 20 do
      if I = 7 then
        Text := Text + '<b k="x" j="1"/><c><b k="1"/><b k="2"/></c>'
      else
        Text := Text + '<b k="' + IntToStr(I) + '" j="1"/>';
    Text := Text + '<b k="21"/></a></r>';
    Tree.LoadFromUtf8(U(Text));
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    G := Context.DeclareVariable(U('g'));
    L := Context.DeclareVariable(U('n'));
    Evaluator.SetGlobalCount(1);
    Evaluator.SetFrameSize(Context.VariableCount);
    Zero := TLandrixXmlXPathExpression.Create(U('0'), nil);
    One := TLandrixXmlXPathExpression.Create(U('1'), nil);
    Compare('');
    FirstA := Tree.FirstChild(Tree.DocumentElement);
    { current() is the node being matched: each b is at its own position }
    Compile('/r/a/b[position() = count(current()/preceding-sibling::b) + 1]');
    CheckEqualsStr('1 2 3 4 5 6 ', Matched, 'current() in the predicate');
    { a local variable: another value, other nodes }
    Compile('/r/a/b[position() mod 2 = $n]');
    Evaluator.BindLazy(L, Zero, 0);
    CheckEqualsStr('2 4 6 ', Matched, 'a local variable, 0');
    Evaluator.BindLazy(L, One, 0);
    CheckEqualsStr('1 3 5 ', Matched, 'a local variable, 1');
    { a global variable: binding it again forgets the nodes }
    Compile('/r/a/b[position() mod 2 = $g]');
    Evaluator.BindLazy(G, Zero, 0);
    CheckEqualsStr('2 4 6 ', Matched, 'a global variable, 0');
    CheckEqualsStr('2 4 6 ', Matched, 'a global variable, 0 again');
    Evaluator.BindLazy(G, One, 0);
    CheckEqualsStr('1 3 5 ', Matched, 'a global variable, 1');
    { the same for a pattern that goes through EvaluatePattern }
    Compile('(/r/a/b)[position() = count(current()/preceding-sibling::b) + 1]');
    CheckEqualsStr('1 2 3 4 5 6 ', Matched, 'the whole pattern: current()');
    Compile('(/r/a/b)[position() mod 2 = $n]');
    Evaluator.BindLazy(L, Zero, 0);
    CheckEqualsStr('2 4 6 ', Matched, 'the whole pattern: a local variable, 0');
    Evaluator.BindLazy(L, One, 0);
    CheckEqualsStr('1 3 5 ', Matched, 'the whole pattern: a local variable, 1');
    Compile('(/r/a/b)[position() mod 2 = $g]');
    CheckEqualsStr('1 3 5 ', Matched, 'the whole pattern: a global variable, 1');
    Evaluator.BindLazy(G, Zero, 0);
    CheckEqualsStr('2 4 6 ', Matched, 'the whole pattern: a global variable, 0');
    { the kept nodes belong to the tree as it was }
    Compile('/r/a/b[position() mod 2 = 0]');
    CheckEqualsStr('2 4 6 ', Matched, 'before loading again');
    B := Tree.NextSibling[Tree.FirstChild(FirstA)];
    Text := '<r><a><z/><z/>';
    for I := 1 to 40 do
      Text := Text + '<b/>';
    Tree.LoadFromUtf8(U(Text + '</a></r>'));
    Evaluator.ClearCache;
    FirstA := Tree.FirstChild(Tree.DocumentElement);
    Check(not Evaluator.MatchesPattern(Expr, B, False), 'the node with that number is the first b now');
    CheckEqualsStr('4 6 ', Matched, 'after loading again and ClearCache');
    Compare('loaded again: ');
  finally
    Expr.Free;
    Zero.Free;
    One.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ PushFrame and PopFrame: each call has its own slots; lazy variables are
  evaluated in their frame; popping without a push raises. }
procedure TestFrames;
var
  Tree: TLandrixXmlXPathTree;
  Context: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Expr, Lazy: TLandrixXmlXPathExpression;
  G, X, Y: Integer;
  Raised: Boolean;

  function Run(const S: string): string;
  begin
    Expr.Free;
    Expr := nil;
    Expr := TLandrixXmlXPathExpression.Create(U(S), Context);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Evaluator := nil;
  Expr := nil;
  Lazy := nil;
  try
    Tree.LoadFromUtf8(U('<r/>'));
    G := Context.DeclareVariable(U('g'));
    X := Context.DeclareVariable(U('x'));
    Y := Context.DeclareVariable(U('y'));
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Evaluator.SetGlobalCount(1);
    Evaluator.BindString(G, U('global'));
    Evaluator.SetFrameSize(3);
    Evaluator.BindString(X, U('outer'));
    Evaluator.PushFrame(3);
    CheckEqualsStr('error XPDY0002', Run('$x'), 'a new frame: unbound');
    CheckEqualsStr('global', Run('$g'), 'globals stay');
    Evaluator.BindString(X, U('inner'));
    Lazy := TLandrixXmlXPathExpression.Create(U('concat($x, ''!'')'), Context);
    Evaluator.BindLazy(Y, Lazy, -1);
    Evaluator.PushFrame(3);
    Evaluator.BindString(X, U('third'));
    CheckEqualsStr('third', Run('$x'), 'the third frame');
    Evaluator.PopFrame;
    CheckEqualsStr('inner! inner', Run('concat($y, '' '', $x)'), 'a lazy variable in its frame');
    Evaluator.PopFrame;
    CheckEqualsStr('outer', Run('$x'), 'back to the first frame');
    Raised := False;
    try
      Evaluator.PopFrame;
    except
      on E: ELandrixXmlError do
        Raised := E.Code = xecInvalidOperation;
    end;
    Check(Raised, 'PopFrame without PushFrame');
    { a lazy variable of a frame below the current one is evaluated again
      after the dynamic context changed }
    Lazy.Free;
    Lazy := nil;
    Lazy := TLandrixXmlXPathExpression.Create(U('string(implicit-timezone())'), Context);
    Evaluator.BindLazy(Y, Lazy, -1);
    CheckEqualsStr('PT0S', Run('$y'), 'the implicit time zone');
    Evaluator.PushFrame(3);
    Evaluator.ImplicitTimeZone := 60;
    Evaluator.PopFrame;
    CheckEqualsStr('PT1H', Run('$y'), 'evaluated again after the change');
  finally
    Expr.Free;
    Lazy.Free;
    Evaluator.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ Node identity: every call that makes nodes makes new ones (as Saxon),
  also when the evaluator keeps the values of context-free parts or
  indexes a step "a[@id = value]": a nondeterministic built-in (its
  signature, xfpNondeterministic) is never kept; a user function or a
  host function without flags that makes a tree is found when it is
  evaluated (no value kept; a key value that made one is that of the
  first child, the others evaluate it as usual). A variable keeps its
  value; a call that makes no tree is still kept, a plain key still
  indexed (also one that made a tree once, through a lazy variable). The
  repeated calls have a node as context item: the evaluator keeps values
  only there. }
procedure TestNodeIdentity;
const
  Creators: array[0..3] of string = ('parse-xml(''<x/>'')', 'parse-xml-fragment(''x'')', 'json-to-xml(''1'')',
    'analyze-string(''a'', ''a'')');
  Wrappers: array[0..3] of string = ('f:doc()', 'f:frag()', 'f:json()', 'f:ind()');
var
  Tree: TLandrixXmlXPathTree;
  Context, FnContext, SigContext: TLandrixXmlXPathStaticContext;
  Evaluator: TLandrixXmlXPathEvaluator;
  Host: THostFunctions;
  Functions, Bodies: TList;
  Expr: TLandrixXmlXPathExpression;
  Def: TLandrixXmlXPathFunctionDef;
  S1, S2: TLandrixXmlXPathSequence;
  Sig: TLandrixXmlXPathSignature;
  P: TLandrixXmlXPathProfile;
  Counts: array[0 .. 11] of Integer;
  I, J, K: Integer;
  Text: string;
  Compiled: Boolean;

  procedure DeclareBody(const Name, Body: string);
  var
    Def: TLandrixXmlXPathFunctionDef;
  begin
    Context.DeclareFunction(U('urn:f'), U(Name), 0);
    FnContext.DeclareFunction(U('urn:f'), U(Name), 0);
    Def := TLandrixXmlXPathFunctionDef.Create;
    Functions.Add(Def);
    Def.Body := TLandrixXmlXPathExpression.Create(U(Body), FnContext);
    Bodies.Add(Def.Body);
    Def.FrameSize := FnContext.VariableCount;
    Def.Name := 'f:' + Name;
  end;

  procedure DeclareHost(const Name: string; Tag, Arity: Integer; Flags: TLandrixXmlXPathFunctionFlags);
  var
    Def: TLandrixXmlXPathFunctionDef;
  begin
    Context.SetFunctionFlags(Context.DeclareFunction(U('urn:h'), U(Name), Arity), Flags);
    FnContext.SetFunctionFlags(FnContext.DeclareFunction(U('urn:h'), U(Name), Arity), Flags);
    Def := TLandrixXmlXPathFunctionDef.Create;
    Functions.Add(Def);
    Def.Host := Host.Call;
    Def.Tag := Tag;
    Def.Name := 'h:' + Name;
  end;

  function Run(const S: string): string;
  var
    X: TLandrixXmlXPathExpression;
  begin
    X := TLandrixXmlXPathExpression.Create(U(S), Context);
    try
      Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(X, 0));
    finally
      X.Free;
    end;
  end;

begin
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  FnContext := TLandrixXmlXPathStaticContext.Create;
  SigContext := TLandrixXmlXPathStaticContext.Create;
  Host := THostFunctions.Create;
  Functions := TList.Create;
  Bodies := TList.Create;
  Evaluator := nil;
  Expr := nil;
  try
    { the evaluator's functions are declared in the same order in both
      contexts }
    Context.Profile := xppXPath31;
    FnContext.Profile := xppXPath31;
    Context.AddNamespace(U('f'), U('urn:f'));
    Context.AddNamespace(U('h'), U('urn:h'));
    FnContext.AddNamespace(U('f'), U('urn:f'));
    FnContext.AddNamespace(U('h'), U('urn:h'));
    Text := '<r>';
    for I := 1 to 20 do
      Text := Text + '<a id="d2"/>';
    for I := 1 to 20 do
      Text := Text + '<b k="' + IntToStr(I) + '"/>';
    Tree.LoadFromUtf8(U(Text + '</r>'));
    Host.ParseExpr := TLandrixXmlXPathExpression.Create(U('parse-xml(''<x/>'')'), FnContext);
    DeclareBody('doc', 'parse-xml(''<x/>'')');
    DeclareBody('frag', 'parse-xml-fragment(''x'')');
    DeclareBody('json', 'json-to-xml(''1'')');
    DeclareBody('ind', 'f:doc()');
    DeclareHost('parse', 8, 0, []);
    DeclareHost('id', 9, 0, []);
    DeclareHost('mkid', 10, 0, []);
    DeclareBody('mkid', 'h:mkid()');
    DeclareHost('echo', 11, 1, []);
    DeclareHost('counter', 1, 0, [xffVolatile]);
    { f:apply($fn): $fn() }
    Context.DeclareFunction(U('urn:f'), U('apply'), 1);
    FnContext.DeclareFunction(U('urn:f'), U('apply'), 1);
    Def := TLandrixXmlXPathFunctionDef.Create;
    Functions.Add(Def);
    SetLength(Def.ParamSlots, 1);
    Def.ParamSlots[0] := FnContext.DeclareVariable(U('fn'));
    SetLength(Def.ParamTypes, 1);
    Def.ParamTypes[0].Declared := False;
    Def.Body := TLandrixXmlXPathExpression.Create(U('$fn()'), FnContext);
    Bodies.Add(Def.Body);
    Def.FrameSize := FnContext.VariableCount;
    Def.Name := 'f:apply';

    { the calls the parser marks are exactly the nondeterministic forms of
      the signature table: fn:error (no value to keep), analyze-string,
      parse-xml, parse-xml-fragment, json-to-xml, message (empty),
      unparsed-binary, csv-to-xml, map-to-element, update, jtree }
    SigContext.AddNamespace(U('math'), U('http://www.w3.org/2005/xpath-functions/math'));
    SigContext.AddNamespace(U('map'), U('http://www.w3.org/2005/xpath-functions/map'));
    SigContext.AddNamespace(U('array'), U('http://www.w3.org/2005/xpath-functions/array'));
    for I := 0 to 11 do
      Counts[I] := 0;
    for I := 0 to LandrixXmlXPathSignatureCount - 1 do
    begin
      Sig := LandrixXmlXPathSignatureAt(I);
      if xfpNondeterministic in Sig.Properties then
        case Sig.Id of
          xfnError: Inc(Counts[0]);
          xfnAnalyzeString: Inc(Counts[1]);
          xfnParseXml: Inc(Counts[2]);
          xfnParseXmlFragment: Inc(Counts[3]);
          xfnJsonToXml: Inc(Counts[4]);
          xfnMessage: Inc(Counts[5]);
          xfnUnparsedBinary: Inc(Counts[6]);
          xfnCsvToXml: Inc(Counts[7]);
          xfnElementFromMap: Inc(Counts[8]);
          xfnUpdate: Inc(Counts[9]);
          xfnJTree: Inc(Counts[10]);
          xfnArrayMembers: Inc(Counts[11]);
        else
          Fail('another nondeterministic function: ' + LandrixXmlXPathFunctionName(Sig.Id));
        end;
      for P := Low(TLandrixXmlXPathProfile) to High(TLandrixXmlXPathProfile) do
        if P in Sig.Profiles then
        begin
          SigContext.Profile := P;
          Text := LandrixXmlXPathFunctionName(Sig.Id) + '(';
          for J := 1 to Sig.Arity do
          begin
            if J > 1 then
              Text := Text + ', ';
            Text := Text + '()';
          end;
          Text := Text + ')';
          Compiled := True;
          try
            Expr := TLandrixXmlXPathExpression.Create(U(Text), SigContext);
          except
            on ELandrixXmlXPathError do
              Compiled := False;
          end;
          if Compiled then
          begin
            { a constructor function may compile to a cast }
            K := Expr.Root;
            if Expr.Nodes[K].Kind = xakFunction then
              Check((xffVolatile in Expr.Nodes[K].FunctionFlags) = (xfpNondeterministic in Sig.Properties),
                'the flag of the call ' + Text)
            else
              Check(not (xfpNondeterministic in Sig.Properties), Text + ' is a call');
            Expr.Free;
            Expr := nil;
          end
          else
            Check(not (xfpNondeterministic in Sig.Properties), Text + ' compiles');
        end;
    end;
    for I := 0 to 11 do
      Check(Counts[I] > 0, 'nondeterministic forms ' + IntToStr(I));
    { a reference is no call: it makes no node }
    SigContext.Profile := xppXPath31;
    Expr := TLandrixXmlXPathExpression.Create(U('parse-xml#1'), SigContext);
    Check(not (xffVolatile in Expr.Nodes[Expr.Root].FunctionFlags), 'a reference to parse-xml');
    Expr.Free;
    Expr := nil;

    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    Evaluator.Functions := Functions;
    { a nondeterministic built-in called twice at the same place, directly
      and through a user function without flags (also one that calls
      another) and a host function }
    for I := 0 to 3 do
    begin
      CheckEqualsStr('false', Run('let $d := (., .) ! ' + Creators[I] + ' return $d[1] is $d[2]'),
        Creators[I] + ' twice');
      CheckEqualsStr('false', Run('let $d := (., .) ! ' + Wrappers[I] + ' return $d[1] is $d[2]'),
        Wrappers[I] + ' twice');
      CheckEqualsStr('false', Run('let $f := function() { ' + Wrappers[I] + ' } return $f() is $f()'),
        Wrappers[I] + ' in an inline function');
    end;
    Host.Calls := 0;
    CheckEqualsStr('false', Run('let $d := (., .) ! h:parse() return $d[1] is $d[2]'), 'a host function');
    CheckEquals(2, Host.Calls, 'the host function called twice');
    { the same compiled expression evaluated twice, no ClearCache between }
    for I := 0 to 1 do
    begin
      if I = 0 then
        Expr := TLandrixXmlXPathExpression.Create(U(Creators[0]), Context)
      else
        Expr := TLandrixXmlXPathExpression.Create(U(Wrappers[0]), Context);
      S1 := Evaluator.EvaluateSequence(Expr, 0);
      S2 := Evaluator.EvaluateSequence(Expr, 0);
      Check((S1.Count = 1) and (S2.Count = 1) and (S1.Items[0].Node <> S2.Items[0].Node),
        'two evaluations of ' + LandrixXmlUtf8ToString(Expr.Text));
      Expr.Free;
      Expr := nil;
    end;
    { a variable keeps its value }
    CheckEqualsStr('true', Run('let $d := parse-xml(''<x/>'') return $d is $d'), 'a let binding');
    CheckEqualsStr('true', Run('let $d := f:ind() return $d is $d'), 'a let binding of a user function');
    { a call that makes no tree is still kept }
    Host.Calls := 0;
    Expr := TLandrixXmlXPathExpression.Create(U('h:id()'), Context);
    CheckEqualsUtf8(U('d2'), Evaluator.EvaluateStringUtf8(Expr, 0), 'a host function without flags');
    CheckEqualsUtf8(U('d2'), Evaluator.EvaluateStringUtf8(Expr, 0), 'again');
    CheckEquals(1, Host.Calls, 'its value kept');
    Expr.Free;
    Expr := nil;

    { the index of a step "a[@id = value]" (20 children, from 16 on):
      h:mkid makes a tree and returns "d" and the number of its calls
      plus one, "d2" at the first call, which every child has: a value
      evaluated once for all children would select all 20; evaluated
      per child, once each, only the first matches }
    Host.Calls := 0;
    Expr := TLandrixXmlXPathExpression.Create(U('count(/r/a[@id = h:mkid()])'), Context);
    CheckEqualsUtf8(U('1'), Evaluator.EvaluateStringUtf8(Expr, 0), 'a host function as key');
    CheckEquals(20, Host.Calls, 'the host function once per child');
    Host.Calls := 0;
    CheckEqualsUtf8(U('1'), Evaluator.EvaluateStringUtf8(Expr, 0), 'the same step again');
    CheckEquals(20, Host.Calls, 'again once per child');
    Expr.Free;
    Expr := nil;
    Host.Calls := 0;
    CheckEqualsStr('1', Run('count(/r/a[@id = f:mkid()])'), 'a user function as key');
    CheckEquals(20, Host.Calls, 'the user function once per child');
    Host.Calls := 0;
    CheckEqualsStr('1', Run('count(/r/a[@id = f:mkid() and true()])'), 'not indexed');
    CheckEquals(20, Host.Calls, 'not indexed: once per child');
    { a function item whose body calls a volatile function, applied by a
      user function without flags: once per child }
    Host.Calls := 0;
    CheckEqualsStr('20', Run('count(/r/b[@k = f:apply(function() { h:counter() })])'),
      'a volatile call in an inline function');
    CheckEquals(20, Host.Calls, 'the inline function once per child');
    { the same function item through a variable (seen only when it is
      called) }
    Host.Calls := 0;
    CheckEqualsStr('20', Run('let $fn := function() { h:counter() } return count(/r/b[@k = f:apply($fn)])'),
      'a volatile function item in a variable');
    CheckEquals(20, Host.Calls, 'the variable''s function once per child');
    { the volatile function itself as a function item: the call through
      the item is the event }
    Host.Calls := 0;
    CheckEqualsStr('20', Run('let $fn := h:counter#0 return count(/r/b[@k = f:apply($fn)])'),
      'a volatile function reference');
    CheckEquals(20, Host.Calls, 'the function reference once per child');
    Host.Calls := 0;
    CheckEqualsStr('20', Run('let $fn := function-lookup(QName(''urn:h'', ''counter''), 0) ' +
      'return count(/r/b[@k = f:apply($fn)])'), 'a volatile function from function-lookup');
    CheckEquals(20, Host.Calls, 'the function from function-lookup once per child');
    { a key the index cannot answer (a number): evaluated for the first
      child and once more for all the others }
    Host.Calls := 0;
    CheckEqualsStr('1', Run('for $i in 1 return count(/r/b[@k = h:echo($i)])'), 'a numeric key');
    CheckEquals(2, Host.Calls, 'a numeric key: not once per child');
    { a key that makes no tree is indexed: evaluated once per step (h:echo
      of a local variable is kept by nothing else) }
    Host.Calls := 0;
    CheckEqualsStr('20 0', Run('string-join(for $i in (''d2'', ''d3'') return ' +
      'string(count(/r/a[@id = h:echo($i)])), '' '')'), 'a plain key');
    CheckEquals(2, Host.Calls, 'indexed');
    { one that made a tree once (a lazy variable read first there): the
      first step without the index (as for a numeric key), the next one
      indexed }
    Host.Calls := 0;
    CheckEqualsStr('20 0', Run('let $p := parse-xml(''<p>d</p>'')/p return string-join(for $i in (2, 3) return ' +
      'string(count(/r/a[@id = h:echo(concat($p, $i))])), '' '')'), 'a key that made a tree once');
    CheckEquals(3, Host.Calls, 'indexed from the second step on');
  finally
    Expr.Free;
    Evaluator.Free;
    for I := 0 to Integer(Functions.Count) - 1 do
      TObject(Functions[I]).Free;
    Functions.Free;
    for I := 0 to Integer(Bodies.Count) - 1 do
      TObject(Bodies[I]).Free;
    Bodies.Free;
    Host.ParseExpr.Free;
    Host.Free;
    SigContext.Free;
    FnContext.Free;
    Context.Free;
    Tree.Free;
  end;
end;

{ XPathCode: the local name of a W3C code, the EQName of any other; its
  two parts; Message is XPathCode + ': ' + the text }
procedure TestErrorCodes;

  procedure CheckError(const Expression, Code, Uri, Local, Text: string);
  var
    Expr: TLandrixXmlXPathExpression;
    Evaluator: TLandrixXmlXPathEvaluator;
    Tree: TLandrixXmlXPathTree;
    Raised: Boolean;
  begin
    Raised := False;
    Expr := nil;
    Evaluator := nil;
    Tree := TLandrixXmlXPathTree.Create;
    try
      Tree.LoadFromUtf8(U('<r/>'));
      Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
      try
        Expr := TLandrixXmlXPathExpression.Create(U(Expression), nil);
        Evaluator.EvaluateSequence(Expr, 0);
      except
        on E: ELandrixXmlXPathError do
        begin
          Raised := True;
          CheckEqualsStr(Code, E.XPathCode, Expression + ': XPathCode');
          CheckEqualsStr(Uri, E.XPathCodeNamespace, Expression + ': XPathCodeNamespace');
          CheckEqualsStr(Local, E.XPathCodeLocalName, Expression + ': XPathCodeLocalName');
          if Text <> '' then
            CheckEqualsStr(Code + ': ' + Text, E.Message, Expression + ': Message')
          else
            CheckEqualsStr(Code + ': ', Copy(E.Message, 1, Length(Code) + 2), Expression + ': Message');
          CheckEqualsStr(Code, LandrixXmlXPathErrorCodeName(E.XPathCodeNamespace, E.XPathCodeLocalName),
            Expression + ': the two parts together');
        end;
      end;
    finally
      Evaluator.Free;
      Expr.Free;
      Tree.Free;
    end;
    Check(Raised, Expression + ': an error');
  end;

var
  E: ELandrixXmlXPathError;
begin
  CheckError('error(QName(''urn:my'', ''my:E1''), ''text'')', 'Q{urn:my}E1', 'urn:my', 'E1', 'text');
  CheckError('error(QName('''', ''E1''), ''text'')', 'Q{}E1', '', 'E1', 'text');
  CheckError('error(QName('''', ''XPTY0004''), ''text'')', 'Q{}XPTY0004', '', 'XPTY0004', 'text');
  CheckError('error(QName(''urn:{a}b'', ''my:E1''), ''text'')', 'Q{urn:{a}b}E1', 'urn:{a}b', 'E1', 'text');
  CheckError('error(QName(''' + LandrixXmlXPathErrorNamespace + ''', ''e:FOAR0001''), ''text'')', 'FOAR0001',
    LandrixXmlXPathErrorNamespace, 'FOAR0001', 'text');
  CheckError('error()', 'FOER0000', LandrixXmlXPathErrorNamespace, 'FOER0000', '');
  CheckError('1 idiv 0', 'FOAR0001', LandrixXmlXPathErrorNamespace, 'FOAR0001', '');
  CheckError('1 +', 'XPST0003', LandrixXmlXPathErrorNamespace, 'XPST0003', '');
  CheckEqualsStr('', LandrixXmlXPathErrorCodeName('urn:my', ''), 'no local name');
  E := ELandrixXmlXPathError.CreateXPath('', 'text');
  try
    CheckEqualsStr('||: text', E.XPathCodeNamespace + '|' + E.XPathCodeLocalName + '|' + E.Message, 'no code');
  finally
    E.Free;
  end;
end;

{ Namespace nodes in both profiles: the axis, node identity and document
  order, the accessors of the result, namespace nodes without a parent
  (AddNamespaceNode), a namespace node as the context node, what stays
  valid after ClearCache, and the error of what does not know them }
procedure TestNamespaceNodes;
const
  Xml = '<r xmlns="urn:d" xmlns:b="urn:b" xmlns:a="urn:a"><b:x xmlns:b="urn:b2" b:k="1" n="2"><c xmlns=""/></b:x></r>';
  { expression, result in both profiles }
  Cases: array[0..33, 0..1] of string = (
    ('/*/namespace::*/name()', ' a b xml'),
    ('/*/namespace::node()/string(.)', 'urn:d urn:a urn:b http://www.w3.org/XML/1998/namespace'),
    ('count(/*/*/namespace::namespace-node())', '4'),
    ('count(/*/*/*/namespace-node())', '3'),
    ('/*/*/namespace::b', 'urn:b2'),
    ('count(/*/*/namespace::nope)', '0'),
    ('count(/*/*/@*/namespace::*)', '0'),
    ('/*/*/namespace::b/../local-name()', 'x'),
    ('/*/*/namespace::b/ancestor::node()/count(node())', '1 1 1'),
    ('/*/*/namespace::b/ancestor-or-self::node()[1]/local-name()', 'b'),
    ('/*/*/namespace::b/ancestor-or-self::node()[last()]/count(self::document-node())', '1'),
    ('/*/*/namespace::b/following::*/local-name()', 'c'),
    ('count(/*/*/namespace::b/following::*[2])', '0'),
    ('count(/*/*/*/namespace::b/preceding::node())', '0'),
    ('count(/*/*/namespace::b/(child::node() | descendant::node() | @* | namespace::*))', '0'),
    ('count(/*/*/namespace::b/(following-sibling::node() | preceding-sibling::node()))', '0'),
    ('count(/*/*/namespace::b/self::*)', '0'),
    ('count(/*/*/namespace::b/self::namespace-node())', '1'),
    ('count(/*/*/namespace::b | /*/*/namespace::b)', '1'),
    ('/*/*/namespace::b is /*/*/namespace::b', 'true'),
    ('/*/namespace::b is /*/*/namespace::b', 'false'),
    ('count(//namespace::*)', '11'),
    ('count(//namespace::* intersect /*/*/namespace::*)', '4'),
    ('count(//namespace::* except /*/*/namespace::*)', '7'),
    ('/* << /*/namespace::a and /*/namespace::a << /*/namespace::b and /*/namespace::xml << /*/*', 'true'),
    ('/*/*/@n >> /*/*/namespace::xml and /*/*/@n << /*/*/*/namespace::a', 'true'),
    ('(/*/*/@n | /*/*/namespace::b | /*/* | /*/namespace::xml)/name()', 'xml b:x b n'),
    ('data(/*/*/namespace::b) instance of xs:string', 'true'),
    ('/*/namespace::b instance of namespace-node()', 'true'),
    ('/* instance of namespace-node()', 'false'),
    ('/*/namespace::b instance of element()', 'false'),
    ('count(root(/*/namespace::b)/*)', '1'),
    ('deep-equal(/*/namespace::a, /*/*/namespace::a)', 'true'),
    ('deep-equal(/*/namespace::b, /*/*/namespace::b)', 'false'));
var
  Tree, Added, T: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  P: TLandrixXmlXPathProfile;
  R, Old: TLandrixXmlXPathResult;
  Focus: TLandrixXmlXPathFocus;
  I, Node, Other, Local, Base: Integer;

  function Evaluate(const S: string; Context: Integer): TLandrixXmlXPathResult;
  var
    C: TLandrixXmlXPathStaticContext;
    X: TLandrixXmlXPathExpression;
  begin
    C := TLandrixXmlXPathStaticContext.Create;
    X := nil;
    try
      C.Profile := P;
      C.AddNamespace('xs', LandrixXmlStringToUtf8('http://www.w3.org/2001/XMLSchema'));
      X := TLandrixXmlXPathExpression.Create(LandrixXmlStringToUtf8(S), C);
      Result := Evaluator.Evaluate(X, Context);
    finally
      X.Free;
      C.Free;
    end;
  end;

  function Text(const S: string; Context: Integer): string;
  var
    Items: TLandrixXmlXPathResult;
    K: Integer;
  begin
    Result := '';
    Items := Evaluate(S, Context);
    try
      for K := 0 to Items.Count - 1 do
      begin
        if K > 0 then
          Result := Result + ' ';
        Result := Result + LandrixXmlUtf8ToString(Items.StringValueUtf8(K));
      end;
    finally
      Items.Free;
    end;
  end;

  { the code of the error of a call with the node Context }
  function ErrorOf(What, Context: Integer): string;
  var
    C: TLandrixXmlXPathStaticContext;
    X: TLandrixXmlXPathExpression;
    B: Integer;
  begin
    Result := 'none';
    C := TLandrixXmlXPathStaticContext.Create;
    X := nil;
    try
      X := TLandrixXmlXPathExpression.Create('.', C);
      try
        case What of
          0: Evaluator.TreeOfNode(Context, B);
          1: Evaluator.TreeNumber(Context);
          2: Evaluator.MatchesPattern(X, Context, False);
          3: Evaluator.NamespaceUri(Context);
        else
          Evaluator.EvaluateInFocus(X, Focus);
        end;
      except
        on E: ELandrixXmlError do
          if E.Code = xecUnsupported then
            Result := 'unsupported'
          else if E.Code = xecInvalidOperation then
            Result := 'invalid operation'
          else if E.Code = xecInvalidArgument then
            Result := 'invalid argument'
          else
            Result := E.Message;
      end;
    finally
      X.Free;
      C.Free;
    end;
  end;

begin
  for P := Low(P) to High(P) do
  begin
    Tree := TLandrixXmlXPathTree.Create;
    Added := TLandrixXmlXPathTree.Create;
    Evaluator := nil;
    R := nil;
    Old := nil;
    try
      Tree.LoadFromUtf8(LandrixXmlStringToUtf8(Xml));
      Added.LoadFromUtf8('<q xmlns:z="urn:z"/>');
      Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
      Evaluator.AddDocument('urn:added', Added);
      for I := 0 to High(Cases) do
        CheckEqualsStr(Cases[I, 1], Text(Cases[I, 0], 0), Cases[I, 0]);
      { the accessors of the result }
      R := Evaluate('/*/*/namespace::b, /*/*, doc(''urn:added'')/*/namespace::z, ''s'', ' +
        '/*/namespace::*[name() = '''']', 0);
      Check(R.IsNamespaceNode(0) and not R.IsNamespaceNode(1) and R.IsNamespaceNode(2) and
        not R.IsNamespaceNode(3), 'IsNamespaceNode');
      Check(R.Kind[0] = xikNode, 'the kind of a namespace node');
      CheckEqualsStr('node()', R.TypeName(0), 'its type name');
      Check(R.NodeTree(0, Local) = nil, 'it is in no tree');
      CheckEquals(-1, Local, 'its index in no tree');
      CheckEqualsUtf8('b', R.NamespacePrefixUtf8(0), 'its prefix');
      CheckEqualsUtf8('urn:b2', R.NamespaceUriUtf8(0), 'its URI');
      CheckEqualsUtf8('urn:b2', R.StringValueUtf8(0), 'its string value');
      Check(R.NamespaceParent(0, Local) = Tree, 'the tree of its parent');
      CheckEquals(R.Node[1], Local, 'its parent');
      Check(R.NamespaceParent(2, Local) = Added, 'the parent in an added document');
      CheckEqualsUtf8('q', Added.LocalNameUtf8(Local), 'the parent in an added document: its name');
      CheckEqualsUtf8('', R.NamespacePrefixUtf8(4), 'the default namespace');
      CheckEqualsUtf8('urn:d', R.NamespaceUriUtf8(4), 'the default namespace: its URI');
      for I := 1 to 3 do
        if I <> 2 then
        try
          R.NamespacePrefixUtf8(I);
          Check(False, 'no namespace node: an error');
        except
          on E: ELandrixXmlError do
            Check(E.Code = xecInvalidArgument, 'no namespace node: invalid argument');
        end;
      { the context node; the numbers do not depend on who asks first }
      Node := R.Node[0];
      CheckEqualsStr('b urn:b2 x', Text('name(.), string(.), local-name(..)', Node),
        'a namespace node as the context node');
      CheckEquals(R.Node[1], Evaluator.NamespaceParent(Node), 'NamespaceParent');
      CheckEquals(2, Evaluator.NamespacePosition(Node), 'NamespacePosition');
      { without a parent }
      Node := Evaluator.AddNamespaceNode('b', 'urn:b2');
      Other := Evaluator.AddNamespaceNode('a', 'urn:a');
      Check(Evaluator.AddNamespaceNode('b', 'urn:b2') <> Node, 'another node with every call');
      CheckEquals(-1, Evaluator.NamespaceParent(Node), 'no parent');
      Check((Evaluator.CompareNodes(Node, Other) < 0) and (Evaluator.CompareNodes(Other, R.Node[2]) > 0) and
        (Evaluator.CompareNodes(R.Node[1], Node) < 0) and (Evaluator.CompareNodes(Node, Node) = 0),
        'without a parent: after all other nodes, in the order made');
      CheckEqualsStr('b urn:b2 0 1 1 0', Text('name(.), string(.), count(..), count(ancestor-or-self::node()), ' +
        'count(root(.)), count(following::node() | preceding::node() | ancestor::node())', Node),
        'without a parent: the axes');
      CheckEqualsStr('false', Text('lang(''en'', .)', Node), 'without a parent: no language');
      Old := Evaluate('.', Node);
      Check(Old.NamespaceParent(0, Local) = nil, 'without a parent: no tree');
      CheckEquals(-1, Local, 'without a parent: -1');
      if P <> xppXPath20 then
        CheckEqualsStr('Q{http://www.w3.org/2005/xpath-functions}root()', Text('path(.)', Node),
          'without a parent: the path');
      { code that does not know namespace nodes stops }
      CheckEqualsStr('unsupported', ErrorOf(0, Node), 'TreeOfNode');
      CheckEqualsStr('unsupported', ErrorOf(1, Node), 'TreeNumber');
      CheckEqualsStr('none', ErrorOf(2, Node), 'MatchesPattern');
      { after ClearCache a number from before is no node, a result keeps
        its own }
      Evaluator.ClearCache;
      CheckEqualsStr('invalid operation', ErrorOf(3, Node), 'a number from before ClearCache');
      Focus.Node := Node;
      Focus.Item := LandrixXmlXPathEmpty;
      Focus.Position := 1;
      Focus.Size := 1;
      CheckEqualsStr('invalid argument', ErrorOf(4, Node), 'a number from before ClearCache as the context');
      CheckEqualsStr('urn:d', Text('/*/namespace::*[1]', 0), 'the axis after ClearCache');
      CheckEqualsUtf8('urn:b2', R.StringValueUtf8(0), 'a result from before ClearCache');
      CheckEqualsUtf8('b', Old.NamespacePrefixUtf8(0), 'a result from before ClearCache, no parent');
      T := R.NamespaceParent(0, Local);
      Check(T = Tree, 'a result from before ClearCache: the parent');
      Focus.Node := $7FFFFFFF;
      CheckEqualsStr('invalid argument', ErrorOf(4, 0), 'a number no node has');
      Check(Evaluator.TreeOfNode(0, Base) = Tree, 'the tree');
    finally
      Old.Free;
      R.Free;
      Evaluator.Free;
      Added.Free;
      Tree.Free;
    end;
  end;
end;

{ Many namespace nodes: every element of a document has its own }
procedure TestNamespaceNodesMany;
const
  Count = 3000;
var
  Tree: TLandrixXmlXPathTree;
  Evaluator: TLandrixXmlXPathEvaluator;
  S: TLandrixXmlUtf8;
  I: Integer;
begin
  S := '<r xmlns:a="urn:a" xmlns:b="urn:b">';
  for I := 1 to Count do
    S := S + '<e/>';
  S := S + '</r>';
  Tree := TLandrixXmlXPathTree.Create;
  Evaluator := nil;
  try
    Tree.LoadFromUtf8(S);
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    CheckEqualsUtf8(LandrixXmlStringToUtf8('xs:integer ' + IntToStr(3 * Count + 3)),
      ProfileResult('count(//namespace::*)', xppXPath31, Evaluator), 'the namespace nodes');
    CheckEqualsUtf8(LandrixXmlStringToUtf8('xs:integer ' + IntToStr(3 * Count + 3)),
      ProfileResult('count(reverse(//namespace::*) | //namespace::*)', xppXPath31, Evaluator), 'each once');
    CheckEqualsUtf8(LandrixXmlStringToUtf8('xs:integer ' + IntToStr(Count)),
      ProfileResult('count((//namespace::b | //e/namespace::a)/..[not(self::r)])', xppXPath31, Evaluator),
      'their parents');
  finally
    Evaluator.Free;
    Tree.Free;
  end;
end;

{ expressions known only by their prefixes, on any document }
procedure TestNamespacesFromTree;
var
  Context: TLandrixXmlXPathStaticContext;
  Tree: TLandrixXmlXPathTree;

  function Eval(const Text: string): string;
  var
    Expr: TLandrixXmlXPathExpression;
    Evaluator: TLandrixXmlXPathEvaluator;
  begin
    Expr := nil;
    Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
    try
      try
        Expr := TLandrixXmlXPathExpression.Create(U(Text), Context);
        Result := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(Expr, 0));
      except
        on E: ELandrixXmlXPathError do
          Result := E.XPathCode;
      end;
    finally
      Expr.Free;
      Evaluator.Free;
    end;
  end;

  procedure Load(const Xml: string);
  begin
    Tree.LoadFromUtf8(U(Xml));
    Context.AddNamespacesFrom(Tree);
  end;

begin
  Context := TLandrixXmlXPathStaticContext.Create;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Context.Profile := xppXPath31;
    Tree.AutoDeclareNamespaces := True;
    Tree.LoadFromUtf8(U('<Invoice><cbc:ID>1</cbc:ID></Invoice>'));
    CheckEqualsStr('XPST0081', Eval('/Invoice/cbc:ID'), 'before AddNamespacesFrom');
    { declared nowhere, on the root element with a default namespace, not
      in the document at all }
    Load('<Invoice><cbc:ID>1</cbc:ID></Invoice>');
    CheckEqualsStr('1', Eval('/Invoice/cbc:ID'), 'undeclared');
    CheckEqualsStr('urn:undeclared-prefix:cbc', Eval('namespace-uri(/Invoice/cbc:ID)'), 'its namespace');
    CheckEqualsStr('', Eval('/Invoice/cac:Party'), 'a prefix the document does not use');
    CheckEqualsStr('urn:undeclared-prefix:z', Eval('namespace-uri-from-QName(xs:QName(string(''z:a'')))'), 'at run time');
    Load('<Invoice xmlns="urn:i" xmlns:cbc="urn:c"><cbc:ID>2</cbc:ID></Invoice>');
    CheckEqualsStr('2', Eval('/Invoice/cbc:ID'), 'declared');
    CheckEqualsStr('urn:c', Eval('namespace-uri(/Invoice/cbc:ID)'), 'the namespace of the document');
    { nothing is left of the document before }
    Load('<Invoice><cbc:ID>3</cbc:ID></Invoice>');
    CheckEqualsStr('3', Eval('/Invoice/cbc:ID'), 'undeclared again');
    { a tree without an element }
    Tree.Clear;
    Context.AddNamespacesFrom(Tree);
    CheckEqualsStr('', Eval('/Invoice/cbc:ID'), 'an empty tree');
    { the element itself is the top of the tree }
    Tree.BeginBuild(False);
    Tree.BuildStartElement(U('urn:c'), U('cbc'), U('ID'));
    Tree.BuildEndElement;
    Tree.EndBuild;
    Context.AddNamespacesFrom(Tree);
    CheckEqualsStr('true', Eval('boolean(self::cbc:ID)'), 'an element without a document');
    Load('<Invoice><cbc:ID>3</cbc:ID></Invoice>');
    { a namespace the caller gave wins }
    Context.AddNamespace('cbc', 'urn:mine');
    CheckEqualsStr('', Eval('/Invoice/cbc:ID'), 'AddNamespace wins');
    CheckEqualsStr('XPST0017', Eval('cbc:f(1)'), 'an unknown function');
  finally
    Tree.Free;
    Context.Free;
  end;
end;

procedure Register;
begin
  RegisterTest('XPathEval.NamespacesFromTree', TestNamespacesFromTree);
  RegisterTest('XPathEval.SaxonCases', TestSaxonCases);
  RegisterTest('XPathEval.OracleCases', TestOracleCases);
  RegisterTest('XPathEval.DurationLimits', TestDurationLimits);
  RegisterTest('XPathEval.PrecisionLimits', TestPrecisionLimits);
  RegisterTest('XPathEval.DateContext', TestDateContext);
  RegisterTest('XPathEval.MixedProfiles', TestMixedProfiles);
  RegisterTest('XPathEval.Profiles', TestProfiles);
  RegisterTest('XPathEval.SameInBothProfiles', TestSameInBothProfiles);
  RegisterTest('XPathEval.Functions31', TestFunctions31);
  RegisterTest('XPathEval.XPath10Compatible', TestXPath10Compatible);
  RegisterTest('XPathEval.ReviewEdges', TestEvaluatorReviewEdges);
  RegisterTest('XPathEval.FunctionReviewEdges', TestFunctionReviewEdges);
  RegisterTest('XPathEval.UserFunction10', TestUserFunction10);
  RegisterTest('XPathEval.Variables', TestVariables);
  RegisterTest('XPathEval.NamedVariables', TestNamedVariables);
  RegisterTest('XPathEval.NoDocument', TestNoDocument);
  RegisterTest('XPathEval.NumberLists', TestNumberLists);
  RegisterTest('XPathEval.EQNameVariables', TestEQNameVariables);
  RegisterTest('XPathEval.SequenceTypeMatching', TestSequenceTypeMatching);
  RegisterTest('XPathEval.NoAliasing', TestNoAliasing);
  RegisterTest('XPathEval.KeptValues', TestKeptValues);
  RegisterTest('XPathEval.FileUriNames', TestFileUriNames);
  RegisterTest('XPathEval.Patterns', TestPatterns);
  RegisterTest('XPathEval.Documents', TestDocuments);
  RegisterTest('XPathEval.KeyedSteps', TestKeyedSteps);
  RegisterTest('XPathEval.DeepEqual', TestDeepEqual);
  RegisterTest('XPathEval.XmlIdTrimmed', TestXmlIdTrimmed);
  RegisterTest('XPathEval.ResolveUri', TestResolveUri);
  RegisterTest('XPathEval.BaseUri', TestBaseUri);
  RegisterTest('XPathEval.LangAndDocuments', TestLangAndDocuments);
  RegisterTest('XPathEval.TreeWithoutDocument', TestTreeWithoutDocument);
  RegisterTest('XPathEval.TemporaryTrees', TestTemporaryTrees);
  RegisterTest('XPathEval.HostFunctions', TestHostFunctions);
  RegisterTest('XPathEval.FunctionItems', TestFunctionItems);
  RegisterTest('XPathEval.InlineFunctions', TestInlineFunctions);
  RegisterTest('XPathEval.FunctionCoercion', TestFunctionCoercion);
  RegisterTest('XPathEval.PartialApplication', TestPartialApplication);
  RegisterTest('XPathEval.HigherOrderFunctions', TestHigherOrderFunctions);
  RegisterTest('XPathEval.MatchesPattern', TestMatchesPattern);
  RegisterTest('XPathEval.PatternPositions', TestPatternPositions);
  RegisterTest('XPathEval.PatternNumericComponents', TestPatternNumericComponents);
  RegisterTest('XPathEval.AxisShortCuts', TestAxisShortCuts);
  RegisterTest('XPathEval.PatternStackBudget', TestPatternStackBudget);
  RegisterTest('XPathEval.Frames', TestFrames);
  RegisterTest('XPathEval.StackBudget', TestStackBudget);
  RegisterTest('XPathEval.NestingLimits', TestNestingLimits);
  RegisterTest('XPathEval.FormatIntegerUnsupported', TestFormatIntegerUnsupported);
  RegisterTest('XPathEval.MathCorrectlyRounded', TestMathCorrectlyRounded);
  RegisterTest('XPathEval.DefaultElementNamespace', TestDefaultElementNamespace);
  RegisterTest('XPathEval.NodeIdentity', TestNodeIdentity);
  RegisterTest('XPathEval.NamespaceNodes', TestNamespaceNodes);
  RegisterTest('XPathEval.NamespaceNodesMany', TestNamespaceNodesMany);
  RegisterTest('XPathEval.ErrorCodes', TestErrorCodes);
end;

end.
