{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: fn:parse-csv, fn:csv-doc and fn:csv-to-xml of
  XPath 4.0 (profile xppXPath40 only; F&O 4.0, draft of 16 December 2026,
  section 17.5) and the method csv of fn:serialize (Serialization 4.0,
  section 10). fn:csv-doc reads a text resource the host has added
  (AddTextResource; in XSLT one of the resolver), nothing else is opened. }

{ --- reading CSV ------------------------------------------------------------- }

const
  { the empty fields the options select-columns and trim-rows may add to one
    CSV, and those more for each byte of it: with a long first row and many
    short ones their number would grow with the square of its size }
  MinCsvPadding = 1000000;
  CsvPaddingPerByte = 16;

type
  { The rows of a CSV text whose line endings are line feeds, one after the
    other. The separator, the quote character and the comment marker ('' for
    none) are the UTF-8 of one character each. }
  TCsvReader = class
  private
    FText: TLandrixXmlUtf8;
    FLen: Integer;
    FPos: Integer;
    FName: string;
    function At(const Mark: TLandrixXmlUtf8): Boolean;
    function LineEnd(From: Integer): Integer;
    function QuotedField: TLandrixXmlUtf8;
  public
    Separator, Quote, Comment: TLandrixXmlUtf8;
    { white space around unquoted fields is taken off }
    Trim: Boolean;
    constructor Create(const AText: TLandrixXmlUtf8; const AName: string);
    { the fields of the next row, none for a blank one; False at the end }
    function ReadRow(out Fields: TLandrixXmlUtf8Array; out Count: Integer): Boolean;
  end;

constructor TCsvReader.Create(const AText: TLandrixXmlUtf8; const AName: string);
begin
  inherited Create;
  FText := AText;
  FLen := TextLen(AText);
  FPos := 1;
  FName := AName;
  Separator := ',';
  Quote := '"';
end;

{ whether Mark is at the current position }
function TCsvReader.At(const Mark: TLandrixXmlUtf8): Boolean;
var
  I, N: Integer;
begin
  N := TextLen(Mark);
  Result := False;
  if (N = 0) or (FPos + N - 1 > FLen) then
    Exit;
  for I := 1 to N do
    if FText[FPos + I - 1] <> Mark[I] then
      Exit;
  Result := True;
end;

{ the position of the next line feed from From on, or after the text }
function TCsvReader.LineEnd(From: Integer): Integer;
begin
  Result := From;
  while (Result <= FLen) and (FText[Result] <> #10) do
    Inc(Result);
end;

{ The field at the current position, which is at its opening quote character;
  moves after the closing one }
function TCsvReader.QuotedField: TLandrixXmlUtf8;
var
  B: TTextBuffer;
  Start: Integer;
begin
  BufInit(B, MaxInt);
  Inc(FPos, TextLen(Quote));
  Start := FPos;
  while True do
  begin
    if FPos > FLen then
      Fail('FOCV0001', FName + ': a quoted field has no closing quote character');
    if not At(Quote) then
      Inc(FPos)
    else
    begin
      BufAdd(B, PAnsiChar(FText) + Start - 1, FPos - Start);
      Inc(FPos, TextLen(Quote));
      if not At(Quote) then
        Break;
      { doubled: the second one is part of the field }
      Start := FPos;
      Inc(FPos, TextLen(Quote));
    end;
  end;
  if (FPos <= FLen) and (FText[FPos] <> #10) and not At(Separator) then
    Fail('FOCV0001', FName + ': the closing quote character of a field is followed by something else than the ' +
      'separator or the end of the row');
  Result := BufText(B);
end;

function TCsvReader.ReadRow(out Fields: TLandrixXmlUtf8Array; out Count: Integer): Boolean;
var
  Field: TLandrixXmlUtf8;
  Quoted, More: Boolean;
  Start: Integer;
begin
  Fields := nil;
  Count := 0;
  Result := False;
  while At(Comment) do
    FPos := LineEnd(FPos) + 1;
  if FPos > FLen then
    Exit;
  repeat
    Quoted := At(Quote);
    if Quoted then
      Field := QuotedField
    else
    begin
      Start := FPos;
      while (FPos <= FLen) and (FText[FPos] <> #10) and not At(Separator) do
        Inc(FPos);
      Field := Copy(FText, Start, FPos - Start);
      if Trim then
        Field := Trimmed(Field);
    end;
    More := At(Separator);
    if (Count = 0) and not Quoted and not More and (Field = '') then
    begin
      { a blank row, but white space after the last line feed that has been
        taken off is none }
      Result := FPos <= FLen;
      Inc(FPos);
      Exit;
    end;
    if Count > Integer(High(Fields)) then
      SetLength(Fields, Count * 2 + 8);
    Fields[Count] := Field;
    Inc(Count);
    if More then
      Inc(FPos, TextLen(Separator))
    else
      { the line feed }
      Inc(FPos);
  until not More;
  Result := True;
end;

{ An option of one character, Value if it is not given }
procedure TLandrixXmlXPathEvaluator.CsvCharacter40(const Field: TLandrixXmlXPathSequence; const Option, Name: string;
  var Value: TLandrixXmlUtf8);
var
  V: TLandrixXmlXPathSequence;
begin
  if Field.Count = 0 then
    Exit;
  V := ConvertTo(Field, ParsedType('xs:string'), Name, False);
  Value := V.Items[0].Text;
  if (CodePointLength(Value) <> 1) or (Value = #10) then
    Fail('FOCV0002', Name + ': the option ' + Option + ' is not one character other than a line feed');
end;

{ The CSV text Text (F&O 4.0 section 17.5): Columns the names of the columns,
  Rows the rows, each the sequence of its fields as xs:string }
procedure TLandrixXmlXPathEvaluator.ReadCsv40(const Text: TLandrixXmlUtf8; const Options: TLandrixXmlXPathSequence;
  const Name: string; out Columns: TLandrixXmlXPathSequence; out Rows: TLandrixXmlXPathSequences;
  out RowCount: Integer);
var
  Reader: TCsvReader;
  Given: TLandrixXmlXPathSequences;
  V: TLandrixXmlXPathSequence;
  Fields: TLandrixXmlUtf8Array;
  { the columns to select, 0 for one that cannot be }
  Select: array of Integer;
  Header, TrimRows: Boolean;
  { the number of fields of the first row, with trim-rows; -1: not read yet }
  Width: Integer;
  I, Count, Padding: Integer;
  N, MaxPadding: Int64;

  { the fields read as a sequence, columns selected, added and dropped }
  function Row: TLandrixXmlXPathSequence;
  var
    J, K, Size: Integer;
  begin
    Size := Count;
    if Length(Select) > 0 then
      Size := Integer(Length(Select))
    else if TrimRows then
    begin
      if Width < 0 then
        Width := Count;
      Size := Width;
    end;
    Result := LandrixXmlXPathEmpty;
    SetLength(Result.Items, Size);
    Result.Count := Size;
    for J := 0 to Size - 1 do
    begin
      K := J + 1;
      if Length(Select) > 0 then
        K := Select[J];
      if (K >= 1) and (K <= Count) then
        Result.Items[J] := StringItem(xikString, Fields[K - 1])
      else
      begin
        Inc(Padding);
        if Padding > MaxPadding then
          raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', Name + ': more than ' +
            IntToStr(MaxPadding) + ' empty fields to add to the rows', 0, 0);
        Result.Items[J] := StringItem(xikString, '');
      end;
    end;
  end;

begin
  Columns := LandrixXmlXPathEmpty;
  Rows := nil;
  RowCount := 0;
  Select := nil;
  Header := False;
  TrimRows := False;
  Width := -1;
  Padding := 0;
  MaxPadding := Int64(TextLen(Text)) * CsvPaddingPerByte + MinCsvPadding;
  Reader := TCsvReader.Create(UnixLines(Text), Name);
  try
    if Options.Count > 0 then
    begin
      ReadRecord40(Options.Items[0], ['!separator', '!quote-character', 'comment-marker', '!trim-whitespace',
        'header', 'select-columns', '!trim-rows'], Name, Given);
      CsvCharacter40(Given[0], 'separator', Name, Reader.Separator);
      CsvCharacter40(Given[1], 'quote-character', Name, Reader.Quote);
      CsvCharacter40(Given[2], 'comment-marker', Name, Reader.Comment);
      Reader.Trim := OptionFlag40(Given[3], Name);
      V := ConvertTo(Given[4], TypeOfText40('(xs:boolean | xs:string)*'), Name, False);
      if (V.Count = 1) and (V.Items[0].Kind = xikBoolean) then
        Header := ItemBoolean(V.Items[0])
      else
        for I := 0 to V.Count - 1 do
        begin
          if V.Items[I].Kind = xikBoolean then
            Fail('XPTY0004', Name + ': the option header is neither one xs:boolean nor a sequence of xs:string');
          LandrixXmlXPathAppend(Columns, StringItem(xikString, V.Items[I].Text));
        end;
      V := ConvertTo(Given[5], ParsedType('xs:integer*'), Name, False);
      SetLength(Select, V.Count);
      for I := 0 to V.Count - 1 do
      begin
        Select[I] := 0;
        if LandrixXmlDecimalTryToInt64(ItemDecimal(V.Items[I]), N) and (N >= 1) and (N <= MaxInt) then
          Select[I] := Integer(N);
      end;
      TrimRows := OptionFlag40(Given[6], Name);
    end;
    if (Reader.Separator = Reader.Quote) or (Reader.Separator = Reader.Comment) or
      (Reader.Quote = Reader.Comment) then
      Fail('FOCV0002', Name + ': separator, quote-character and comment-marker are not three different characters');
    if Header and Reader.ReadRow(Fields, Count) then
    begin
      Columns := Row;
      for I := 0 to Columns.Count - 1 do
        Columns.Items[I].Text := Trimmed(Columns.Items[I].Text);
    end;
    while Reader.ReadRow(Fields, Count) do
    begin
      if RowCount > Integer(High(Rows)) then
        SetLength(Rows, RowCount * 2 + 16);
      Rows[RowCount] := Row;
      Inc(RowCount);
    end;
  finally
    Reader.Free;
  end;
end;

{ --- the results ------------------------------------------------------------- }

{ The function get of the record for the rows Rows (arrays) and the map
  Index from column names to numbers }
function CsvGetFunction(E: TLandrixXmlXPathEvaluator; const Rows: TLandrixXmlXPathSequence;
  const Index: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
var
  F: TFunctionValue;
begin
  F := TFunctionValue.Create;
  InitItem(Result, xikFunction);
  Result.Payload := F;
  F.Kind := fkCsvGet;
  F.Arity := 2;
  F.FocusNode := -1;
  F.FocusItem := LandrixXmlXPathEmpty;
  F.Signature.Params := nil;
  SetLength(F.Signature.Params, 2);
  F.Signature.Params[0] := E.ParsedType('xs:integer');
  F.Signature.Params[1] := TypeOfText40('(xs:integer | xs:string)');
  F.Signature.ResultType := E.ParsedType('xs:string');
  SetLength(F.Captures, 2);
  F.Captures[0] := Rows;
  F.Captures[1] := SingleSeq(Index);
end;

{ The call get(R, C) of such a function F: a field, '' for one that there is
  not, FOCV0004 for a name that no column has }
function TLandrixXmlXPathEvaluator.CallCsvGet40(F: TObject;
  const R, C: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Rows, Column, Number: TLandrixXmlXPathSequence;
  Line: TArrayValue;
  Y, X: Int64;
begin
  Rows := TFunctionValue(F).Captures[0];
  Number := ConvertTo(C, TFunctionValue(F).Signature.Params[1], 'get()', False);
  if IsStringLike(Number.Items[0].Kind) then
  begin
    Column := Number;
    if not ItemMap(TFunctionValue(F).Captures[1].Items[0]).Get(StringItem(xikString, Column.Items[0].Text),
      Number) then
      Fail('FOCV0004', 'get(): there is no column "' + LandrixXmlEscapeForMessage(Column.Items[0].Text, 60) + '"');
  end;
  Result := LandrixXmlXPathStringItem('');
  if not LandrixXmlDecimalTryToInt64(ItemDecimal(ConvertTo(R, TFunctionValue(F).Signature.Params[0], 'get()',
    False).Items[0]), Y) or not LandrixXmlDecimalTryToInt64(ItemDecimal(Number.Items[0]), X) then
    Exit;
  if (Y < 1) or (Y > Rows.Count) then
    Exit;
  Line := ItemArray(Rows.Items[Integer(Y) - 1]);
  if (X >= 1) and (X <= Line.Count) then
    Result := ArrayMember(Line, Integer(X) - 1);
end;

{ fn:parse-csv: a parsed-csv-structure-record }
function TLandrixXmlXPathEvaluator.ParseCsv40(const Text: TLandrixXmlUtf8; const Options: TLandrixXmlXPathSequence;
  const Name: string): TLandrixXmlXPathItem;
var
  Rows: TLandrixXmlXPathSequences;
  Members: TArrayMembers;
  Fields: array[0..3] of TLandrixXmlXPathSequence;
  Index: TMapBuilder;
  I, J, Count: Integer;
begin
  ReadCsv40(Text, Options, Name, Fields[0], Rows, Count);
  Index := TMapBuilder.Create(Self);
  try
    { the first of the columns with the same name }
    for I := 0 to Fields[0].Count - 1 do
      if Fields[0].Items[I].Text <> '' then
        Index.Add(Fields[0].Items[I], SingleSeq(IntegerItemOf(Int64(I) + 1)), False);
    Fields[1] := SingleSeq(Index.Freeze);
  finally
    Index.Free;
  end;
  Fields[2] := LandrixXmlXPathEmpty;
  SetLength(Fields[2].Items, Count);
  Fields[2].Count := Count;
  for I := 0 to Count - 1 do
  begin
    Members := nil;
    SetLength(Members, Rows[I].Count);
    for J := 0 to Rows[I].Count - 1 do
      Members[J] := SingleSeq(Rows[I].Items[J]);
    Fields[2].Items[I] := ArrayOfMembers(Members, Rows[I].Count, nil, nil);
    Rows[I] := LandrixXmlXPathEmpty;
  end;
  Fields[3] := SingleSeq(CsvGetFunction(Self, Fields[2], Fields[1].Items[0]));
  Result := MakeRecord40(RecordNumber('parsed-csv-structure-record'), Fields);
end;

{ fn:csv-to-xml: a document (section 17.5.9) with the static base URI of the
  expression, kept by the evaluator }
function TLandrixXmlXPathEvaluator.CsvToXml40(const Text: TLandrixXmlUtf8; const Options: TLandrixXmlXPathSequence;
  const Name: string): Integer;
var
  Tree: TLandrixXmlXPathTree;
  Columns: TLandrixXmlXPathSequence;
  Rows: TLandrixXmlXPathSequences;
  I, J, Count, Last: Integer;

  procedure Element(const Local: TLandrixXmlUtf8);
  begin
    Tree.BuildStartElement(LandrixXmlXPathFunctionNamespace, '', Local);
  end;

begin
  ReadCsv40(Text, Options, Name, Columns, Rows, Count);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.BeginBuild(True);
    Element('csv');
    Tree.BuildNamespace('', LandrixXmlXPathFunctionNamespace);
    { up to the last column that has a name }
    Last := Columns.Count - 1;
    while (Last >= 0) and (Columns.Items[Last].Text = '') do
      Dec(Last);
    if Last >= 0 then
    begin
      Element('columns');
      for J := 0 to Last do
      begin
        Element('column');
        Tree.BuildText(Columns.Items[J].Text);
        Tree.BuildEndElement;
      end;
      Tree.BuildEndElement;
    end;
    Element('rows');
    for I := 0 to Count - 1 do
    begin
      Element('row');
      for J := 0 to Rows[I].Count - 1 do
      begin
        Element('field');
        if (J <= Last) and (Columns.Items[J].Text <> '') then
          Tree.BuildAttribute('', '', 'column', Columns.Items[J].Text);
        Tree.BuildText(Rows[I].Items[J].Text);
        Tree.BuildEndElement;
      end;
      Tree.BuildEndElement;
      Rows[I] := LandrixXmlXPathEmpty;
    end;
    Tree.BuildEndElement;
    Tree.BuildEndElement;
    Tree.EndBuild;
  except
    Tree.Free;
    raise;
  end;
  Tree.BaseUri := FExpr.BaseUri;
  Result := KeepTree(Tree);
end;

{ the functions of this file }
function TLandrixXmlXPathEvaluator.CallCsvFunction40(Id: TLandrixXmlXPathFunctionId;
  const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
var
  Name, Code: string;
  Href, Text: TLandrixXmlUtf8;
begin
  Result := LandrixXmlXPathEmpty;
  if Args[0].Count = 0 then
    Exit;
  Name := LandrixXmlXPathFunctionName(Id) + '()';
  Text := Args[0].Items[0].Text;
  if Id = xfnCsvDoc then
  begin
    Href := HrefAgainst(Text, FExpr.BaseUri);
    Code := ReadText(Args[0].Items[0].Text, '', False, False, False, Text, False);
    if Code <> '' then
      FailText(Code, Name, Href);
  end;
  if Id = xfnCsvToXml then
    Result := LandrixXmlXPathNodeItem(CsvToXml40(Text, Args[1], Name))
  else
    Result := SingleSeq(ParseCsv40(Text, Args[1], Name));
end;

{ --- the method csv of fn:serialize ------------------------------------------ }

{ Values (Serialization 4.0 section 10.1: a map with the entries rows and
  columns, or arrays) as CSV; the last row ends with a line ending too }
function TLandrixXmlXPathEvaluator.SerializeCsv40(const Values: TLandrixXmlXPathSequence;
  AProps: TObject): TLandrixXmlUtf8;
var
  Props: TXPathOutputProperties;
  Output: TTextBuffer;
  Rows, Columns: TLandrixXmlXPathSequence;
  Line: TArrayValue;
  CharMap: TSortedCharacterMap;
  Encoding: TLandrixXmlOutputEncoding;
  Form: TLandrixXmlNormalizationForm;
  Normalize: Boolean;
  Separator, Quote: TLandrixXmlUtf8;
  I, J: Integer;

  procedure Invalid(const Msg: string);
  begin
    Fail('SERE0025', 'serialize(): ' + Msg);
  end;

  function Atoms(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
  begin
    Result := LandrixXmlXPathEmpty;
    try
      Result := Atomize(S);
    except
      on E: ELandrixXmlXPathError do
      begin
        if E.XPathCode = 'FOTY0013' then
          Invalid('a map or a function item cannot be a field of CSV');
        raise;
      end;
    end;
  end;

  function IsMark(const S: TLandrixXmlUtf8): Boolean;
  begin
    Result := (CodePointLength(S) = 1) and (S <> #10) and (S <> #13);
  end;

  { S with the character map }
  function Mapped(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
  var
    B: TTextBuffer;
    K, N, M, Start: Integer;
    C: Cardinal;
  begin
    BufInit(B, MaxBufOutput);
    K := 0;
    Start := 0;
    while K < TextLen(S) do
    begin
      N := LandrixXmlDecodeUtf8(PAnsiChar(S) + K, TextLen(S) - K, C);
      M := CharacterMapIndex(CharMap, C);
      if M >= 0 then
      begin
        BufAdd(B, PAnsiChar(S) + Start, K - Start);
        BufAdd(B, PAnsiChar(CharMap.Strings[M]), TextLen(CharMap.Strings[M]));
        Start := K + N;
      end;
      Inc(K, N);
    end;
    BufAdd(B, PAnsiChar(S) + Start, TextLen(S) - Start);
    Result := BufText(B);
  end;

  procedure CheckEncoding(const S: TLandrixXmlUtf8);
  var
    K: Integer;
    C: Cardinal;
    Code: Byte;
  begin
    K := 0;
    while K < TextLen(S) do
    begin
      Inc(K, LandrixXmlDecodeUtf8(PAnsiChar(S) + K, TextLen(S) - K, C));
      if not LandrixXmlOutputEncodingHas(Encoding, C, Code) then
        Fail('SERE0008', 'serialize(): the encoding does not have the character x' + IntToHex(Integer(C), 4));
    end;
  end;

  { whether Mark is at S[K] }
  function MarkAt(const S: TLandrixXmlUtf8; K: Integer; const Mark: TLandrixXmlUtf8): Boolean;
  var
    N: Integer;
  begin
    Result := False;
    if S[K] <> Mark[1] then
      Exit;
    for N := 2 to Length(Mark) do
      if (K + N - 1 > Length(S)) or (S[K + N - 1] <> Mark[N]) then
        Exit;
    Result := True;
  end;

  procedure PutField(const Field: TLandrixXmlUtf8);
  var
    S: TLandrixXmlUtf8;
    K, Start: Integer;
    Quoted: Boolean;
  begin
    { a byte that is no UTF-8 (a string the host bound): U+FFFD }
    S := JsonUtf8Repaired(Field);
    if CharMap.HasMap then
      S := JsonUtf8Repaired(Mapped(S));
    if Normalize then
      S := LandrixXmlNormalizeUtf8(S, Form);
    if Encoding <> xoeUtf8 then
      CheckEncoding(S);
    Quoted := False;
    for K := 1 to TextLen(S) do
      if (S[K] in [#10, #13]) or MarkAt(S, K, Separator) or MarkAt(S, K, Quote) then
      begin
        Quoted := True;
        Break;
      end;
    if not Quoted then
    begin
      BufAdd(Output, PAnsiChar(S), TextLen(S));
      Exit;
    end;
    { its line feeds become line-ending with those of the rows }
    S := UnixLines(S);
    BufAdd(Output, PAnsiChar(Quote), TextLen(Quote));
    Start := 1;
    for K := 1 to TextLen(S) do
      if MarkAt(S, K, Quote) then
      begin
        { what is before it and the first of two, the second one with what
          follows }
        BufAdd(Output, PAnsiChar(S) + Start - 1, K - Start);
        BufAdd(Output, PAnsiChar(Quote), TextLen(Quote));
        Start := K;
      end;
    BufAdd(Output, PAnsiChar(S) + Start - 1, TextLen(S) + 1 - Start);
    BufAdd(Output, PAnsiChar(Quote), TextLen(Quote));
  end;

  procedure PutSeparator(Index: Integer);
  begin
    if Index > 0 then
      BufAdd(Output, PAnsiChar(Separator), TextLen(Separator));
  end;

  procedure PutMember(const Member: TLandrixXmlXPathSequence);
  var
    V: TLandrixXmlXPathSequence;
  begin
    V := Atoms(Member);
    if V.Count <> 1 then
      Invalid('a member of a row of CSV is not one atomic value');
    PutField(ItemString(V.Items[0]));
  end;

begin
  Props := TXPathOutputProperties(AProps);
  { each one character, and not the same one }
  Separator := Props.Value('csv-separator', ',');
  Quote := Props.Value('csv-quote-character', '"');
  if not IsMark(Separator) or not IsMark(Quote) or (Separator = Quote) then
    FailParams('SEPM0016', 'csv-separator or csv-quote-character is not a valid value');
  Encoding := JsonOutputEncoding(Props.Value('encoding', 'UTF-8'));
  Normalize := NormalizationOf(Props, Form);
  SortCharacterMap(Props, CharMap);
  Rows := Values;
  Columns := LandrixXmlXPathEmpty;
  if (Values.Count = 1) and (Values.Items[0].Kind = xikMap) then
  begin
    CheckContainer(Values.Items[0]);
    if not ItemMap(Values.Items[0]).Get(StringItem(xikString, 'rows'), Rows) then
      Rows := LandrixXmlXPathEmpty;
    Rows := JValues(Rows);
    if ItemMap(Values.Items[0]).Get(StringItem(xikString, 'columns'), Columns) then
      Columns := Atoms(Columns)
    else
      Columns := LandrixXmlXPathEmpty;
  end;
  BufInit(Output, MaxBufOutput);
  if (Props.Value('csv-header', 'no') = 'yes') and (Columns.Count > 0) then
  begin
    for J := 0 to Columns.Count - 1 do
    begin
      PutSeparator(J);
      PutField(ItemString(Columns.Items[J]));
    end;
    BufChar(Output, #10);
  end;
  for I := 0 to Rows.Count - 1 do
  begin
    if Rows.Items[I].Kind <> xikArray then
      Invalid('the value is neither a sequence of arrays nor one map with the entry rows');
    CheckContainer(Rows.Items[I]);
    Line := ItemArray(Rows.Items[I]);
    for J := 0 to Line.Count - 1 do
    begin
      PutSeparator(J);
      PutMember(ArrayMember(Line, J));
    end;
    BufChar(Output, #10);
  end;
  Result := LineEndings40(BufText(Output), Props);
end;
