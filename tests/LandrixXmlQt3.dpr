{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Helper of tools/run-qt3.py (the W3C XPath test suite QT3): evaluates the
  cases of a job file and writes their results; the driver checks the
  assertions. Usage: LandrixXmlQt3 <job-file> <result-file> [first-case]

  Job file (UTF-8, one item per line, "\xHH" for control characters and
  the backslash):
    case NAME
    source FILE        the context item is the document node of FILE
    var NAME FILE      $NAME is the document node of FILE
    doc URI FILE       document(URI) returns FILE
    resource URI ENC FILE  the text resource URI has the bytes of FILE
                       (ENC its encoding, - for none)
    ns PREFIX URI
    assertns PREFIX URI  a namespace of the checks and values only
    profile saxon      the Saxon profile (else XPath 2.0); xpath40: the
                       experimental XPath 4.0 profile
    serialize          write the content of the nodes in the values
    param NAME EXPR    $NAME is the value of EXPR
    expr EXPR          the expression under test
    check EXPR         evaluated with $result bound to its value
    value EXPR         evaluated on its own (the expected value of assert-eq)
    run
  Result file: "case NAME", then per value (R the expression, C1.. the
  checks, V1.. the values) "X count N" and one line per item ("X TYPE
  VALUE", "X node KIND NAME VALUE"; NAME as in LocationPathUtf8 or -) or
  "X error CODE MESSAGE" (an XPath error) or "X exception CLASS MESSAGE"
  (any other exception); "done" after the case. A map or an array is
  one line, "X map(*) FORM" or "X array(*) FORM": FORM the normal form
  of its content that tools/xdmform.py defines (map entries sorted by
  the UTF-8 bytes of the form of their key, values and members as
  sequences of items in the same notation). With serialize, every
  node line is followed by the nodes of its subtree in document order (a
  document node only by its children): "X tree start PREFIX NAME", one
  "X tree attr PREFIX NAME VALUE" per attribute, the children, "X tree
  end"; "X tree text VALUE", "X tree comment VALUE", "X tree pi TARGET
  VALUE" (PREFIX "-" for none, NAME as in the node lines); an array
  line by "X tree member N" and the subtree lines of each node among
  its flattened members (N its position there, from 0). Every line
  is written at once, so a crash leaves the cases before it complete.
  Only the context item, variables and params are set; everything else
  is the default static and dynamic context. }

program LandrixXmlQt3;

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
  LandrixXmlXPathEval;

const
  ResultName = 'result';
  { bound to a value while it is written; not a name QT3 uses }
  ItemsName = 'landrixxml-qt3-items';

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

{ \xHH for control characters and the backslash, and for spaces when the
  text is not the last field of a line }
function Esc(const S: TLandrixXmlUtf8; Spaces: Boolean): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if (Ord(S[I]) < 32) or (S[I] = '\') or (Spaces and (S[I] = ' ')) then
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

{ the bytes of a file }
function FileBytes(const FileName: string): TLandrixXmlUtf8;
var
  F: TFileStream;
begin
  F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    Result := '';
    SetLength(Result, Integer(F.Size));
    if Length(Result) > 0 then
      F.ReadBuffer(PAnsiChar(Result)^, Length(Result));
  finally
    F.Free;
  end;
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

const
  KindNames: array[TLandrixXmlXPathItemKind] of string = ('node', 'xs:untypedAtomic', 'xs:string', 'xs:anyURI',
    'xs:boolean', 'xs:integer', 'xs:decimal', 'xs:double', 'xs:date', 'xs:dateTime', 'xs:time', 'xs:float', 'xs:anyAtomicType', 'none',
    'xs:nonPositiveInteger', 'xs:negativeInteger', 'xs:long', 'xs:int', 'xs:short', 'xs:byte',
    'xs:nonNegativeInteger', 'xs:unsignedLong', 'xs:unsignedInt', 'xs:unsignedShort', 'xs:unsignedByte',
    'xs:positiveInteger',
    'xs:normalizedString', 'xs:token', 'xs:language', 'xs:NMTOKEN', 'xs:Name', 'xs:NCName', 'xs:ID',
    'xs:IDREF', 'xs:ENTITY', 'xs:duration', 'xs:yearMonthDuration', 'xs:dayTimeDuration',
    'xs:gYearMonth', 'xs:gYear', 'xs:gMonthDay', 'xs:gDay', 'xs:gMonth', 'xs:hexBinary', 'xs:base64Binary',
    'xs:QName', 'xs:numeric', 'function(*)', 'map(*)', 'array(*)', 'xs:dateTimeStamp', 'xs:error', 'xs:NMTOKENS',
    'xs:IDREFS', 'xs:ENTITIES',
    'jnode');
  NodeKindNames: array[TLandrixXmlXPathNodeKind] of string = ('document-node', 'element', 'attribute', 'text',
    'comment', 'processing-instruction');

type
  { The positions of pointers added once each (a hash table on the bytes
    of the pointer). }
  TPointerIndex = class
  private
    FKeys: array of Pointer;
    FSlots: array of Integer;
    FCount: Integer;
    function Slot(P: Pointer): Integer;
  public
    constructor Create;
    { the position of P, -1 if it was not added }
    function IndexOf(P: Pointer): Integer;
    procedure Add(P: Pointer);
  end;

constructor TPointerIndex.Create;
var
  I: Integer;
begin
  inherited Create;
  SetLength(FSlots, 64);
  for I := 0 to 63 do
    FSlots[I] := -1;
end;

{ the slot of P or the free slot where it goes }
function TPointerIndex.Slot(P: Pointer): Integer;
var
  B: array[0..15] of Byte;
  H: Cardinal;
  I, Mask: Integer;
begin
  for I := 0 to 15 do
    B[I] := 0;
  Move(P, B, SizeOf(Pointer));
  H := 0;
  for I := 0 to SizeOf(Pointer) - 1 do
    H := (H * 31 + B[I]) and $FFFFFF;
  Mask := Integer(Length(FSlots)) - 1;
  Result := Integer(H and Cardinal(Mask));
  while (FSlots[Result] >= 0) and (FKeys[FSlots[Result]] <> P) do
    Result := (Result + 1) and Mask;
end;

function TPointerIndex.IndexOf(P: Pointer): Integer;
begin
  Result := FSlots[Slot(P)];
end;

procedure TPointerIndex.Add(P: Pointer);
var
  I: Integer;
begin
  if FCount = Integer(Length(FKeys)) then
    SetLength(FKeys, 2 * FCount + 16);
  FKeys[FCount] := P;
  Inc(FCount);
  if 2 * FCount > Integer(Length(FSlots)) then
  begin
    { a larger table, every pointer placed again }
    SetLength(FSlots, 2 * Integer(Length(FSlots)));
    for I := 0 to Integer(Length(FSlots)) - 1 do
      FSlots[I] := -1;
    for I := 0 to FCount - 1 do
      FSlots[Slot(FKeys[I])] := I;
  end
  else
    FSlots[Slot(P)] := FCount - 1;
end;

type
  { One case of the job file. }
  TCase = class
  public
    Name: TLandrixXmlUtf8;
    Source: string;
    VarNames: TLandrixXmlUtf8Array;
    VarFiles: array of string;
    DocUris: TLandrixXmlUtf8Array;
    DocFiles: array of string;
    ResourceUris: TLandrixXmlUtf8Array;
    ResourceEncodings: TLandrixXmlUtf8Array;
    ResourceFiles: array of string;
    NsPrefixes: TLandrixXmlUtf8Array;
    NsUris: TLandrixXmlUtf8Array;
    { declared after the expression is compiled (assertns) }
    AssertNsPrefixes: TLandrixXmlUtf8Array;
    AssertNsUris: TLandrixXmlUtf8Array;
    { the static base URI ('' none) }
    BaseUri: TLandrixXmlUtf8;
    ParamNames: TLandrixXmlUtf8Array;
    ParamExprs: TLandrixXmlUtf8Array;
    Expr: TLandrixXmlUtf8;
    Checks: TLandrixXmlUtf8Array;
    Values: TLandrixXmlUtf8Array;
    Profile: TLandrixXmlXPathProfile;
    Serialize: Boolean;
  end;

  { The trees and the evaluator of a case. }
  TRun = class
  public
    Main: TLandrixXmlXPathTree;
    Trees: TList;
    { the URI document() finds each tree by }
    TreeUris: TLandrixXmlUtf8Array;
    Context: TLandrixXmlXPathStaticContext;
    Evaluator: TLandrixXmlXPathEvaluator;
    Expressions: TList;
    ItemsSlot: Integer;
    ItemStrings: TLandrixXmlXPathExpression;
    ItemNames: TLandrixXmlXPathExpression;
    { the expanded name (- for none) and the arity of function items
      (compiled at the first one: XPath 2.0 does not have them) }
    ItemFunctions: TLandrixXmlXPathExpression;
    Serialize: Boolean;
    constructor Create;
    destructor Destroy; override;
    function AddTree(const FileName: string; const Uri: TLandrixXmlUtf8): Integer;
    function Compile(const Text: TLandrixXmlUtf8): TLandrixXmlXPathExpression;
    procedure PutTree(const Tag: TLandrixXmlUtf8; T: TLandrixXmlXPathTree; Node: Integer);
    procedure PutValue(const Tag: TLandrixXmlUtf8; const Value: TLandrixXmlXPathSequence);
    function LeafForm(const Item: TLandrixXmlXPathItem; Functions, Names: TLandrixXmlXPathResult;
      FunctionPayloads, QNamePayloads: TPointerIndex): TLandrixXmlUtf8;
    function ContainerForm(const Item: TLandrixXmlXPathItem; Functions, Names: TLandrixXmlXPathResult;
      FunctionPayloads, QNamePayloads: TPointerIndex): TLandrixXmlUtf8;
  end;

procedure Add(var A: TLandrixXmlUtf8Array; const S: TLandrixXmlUtf8);
begin
  SetLength(A, Length(A) + 1);
  A[High(A)] := S;
end;

constructor TRun.Create;
begin
  inherited Create;
  Main := TLandrixXmlXPathTree.Create;
  Trees := TList.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Expressions := TList.Create;
end;

destructor TRun.Destroy;
var
  I: Integer;
begin
  Evaluator.Free;
  for I := 0 to Integer(Expressions.Count) - 1 do
    TObject(Expressions[I]).Free;
  Expressions.Free;
  Context.Free;
  for I := 0 to Integer(Trees.Count) - 1 do
    TObject(Trees[I]).Free;
  Trees.Free;
  Main.Free;
  inherited Destroy;
end;

{ a further document (TLandrixXmlXPathEvaluator.AddDocument numbers its
  nodes after those of the trees before it): its document node }
function TRun.AddTree(const FileName: string; const Uri: TLandrixXmlUtf8): Integer;
var
  T: TLandrixXmlXPathTree;
  I: Integer;
begin
  T := TLandrixXmlXPathTree.Create;
  try
    T.LoadFromFile(FileName);
  except
    T.Free;
    raise;
  end;
  Trees.Add(T);
  Add(TreeUris, Uri);
  Result := Main.Count;
  for I := 0 to Integer(Trees.Count) - 2 do
    Inc(Result, TLandrixXmlXPathTree(Trees[I]).Count);
end;

function TRun.Compile(const Text: TLandrixXmlUtf8): TLandrixXmlXPathExpression;
begin
  Result := TLandrixXmlXPathExpression.Create(Text, Context);
  Expressions.Add(Result);
end;

{ PREFIX NAME of an element or attribute }
function TreeName(T: TLandrixXmlXPathTree; Node: Integer): TLandrixXmlUtf8;
begin
  Result := T.PrefixUtf8(Node);
  if Result = '' then
    Result := '-';
  Result := Esc(Result, True) + ' ' + Esc(U('Q{') + T.NamespaceUriUtf8(Node) + U('}') + T.LocalNameUtf8(Node),
    True);
end;

{ the serialize lines of the subtree of Node }
procedure TRun.PutTree(const Tag: TLandrixXmlUtf8; T: TLandrixXmlXPathTree; Node: Integer);
var
  I, Child: Integer;
begin
  case T.Kind[Node] of
    xnkDocument, xnkElement:
      begin
        if T.Kind[Node] = xnkElement then
        begin
          Put(Tag + U(' tree start ') + TreeName(T, Node));
          for I := Node + 1 to Node + T.AttributeCount[Node] do
            Put(Tag + U(' tree attr ') + TreeName(T, I) + ' ' + Esc(T.ValueUtf8(I), False));
        end;
        Child := T.FirstChild(Node);
        while Child >= 0 do
        begin
          PutTree(Tag, T, Child);
          Child := T.NextSibling[Child];
        end;
        if T.Kind[Node] = xnkElement then
          Put(Tag + U(' tree end'));
      end;
    xnkAttribute:
      Put(Tag + U(' tree attr ') + TreeName(T, Node) + ' ' + Esc(T.ValueUtf8(Node), False));
    xnkText:
      Put(Tag + U(' tree text ') + Esc(T.ValueUtf8(Node), False));
    xnkComment:
      Put(Tag + U(' tree comment ') + Esc(T.ValueUtf8(Node), False));
    xnkProcessingInstruction:
      Put(Tag + U(' tree pi ') + Esc(T.LocalNameUtf8(Node), True) + ' ' + Esc(T.ValueUtf8(Node), False));
  end;
end;

function Quote(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '"';
  for I := 1 to Length(S) do
    if S[I] = '"' then
      Result := Result + '""'
    else
      Result := Result + Copy(S, I, 1);
  Result := Result + '"';
end;

{ the order of two strings by their bytes }
function CompareBytes(const A, B: TLandrixXmlUtf8): Integer;
var
  I, N: Integer;
begin
  N := Length(A);
  if Length(B) < N then
    N := Length(B);
  for I := 1 to N do
    if A[I] <> B[I] then
    begin
      Result := Ord(A[I]) - Ord(B[I]);
      Exit;
    end;
  Result := Length(A) - Length(B);
end;

{ the indexes of Keys in the byte order of the keys (a merge sort) }
function SortedIndexes(const Keys: TLandrixXmlUtf8Array): TLandrixXmlXPathIntArray;
var
  Temp: TLandrixXmlXPathIntArray;
  Count, Width, Lo, Mid, Hi, I, J, K: Integer;
begin
  Count := Integer(Length(Keys));
  Result := nil;
  Temp := nil;
  SetLength(Result, Count);
  SetLength(Temp, Count);
  for I := 0 to Count - 1 do
    Result[I] := I;
  Width := 1;
  while Width < Count do
  begin
    Lo := 0;
    while Lo < Count do
    begin
      Mid := Lo + Width;
      if Mid > Count then
        Mid := Count;
      Hi := Mid + Width;
      if Hi > Count then
        Hi := Count;
      I := Lo;
      J := Mid;
      K := Lo;
      while K < Hi do
      begin
        if (J >= Hi) or ((I < Mid) and (CompareBytes(Keys[Result[I]], Keys[Result[J]]) <= 0)) then
        begin
          Temp[K] := Result[I];
          Inc(I);
        end
        else
        begin
          Temp[K] := Result[J];
          Inc(J);
        end;
        Inc(K);
      end;
      Lo := Hi;
    end;
    for I := 0 to Count - 1 do
      Result[I] := Temp[I];
    Width := Width * 2;
  end;
end;

{ the normal form of an item that is no map or array (tools/xdmform.py):
  a function item's name and arity from Functions (two strings per
  function item, by its payload in FunctionPayloads), the expanded name
  of an xs:QName from Names (by its payload in QNamePayloads) }
function TRun.LeafForm(const Item: TLandrixXmlXPathItem; Functions, Names: TLandrixXmlXPathResult;
  FunctionPayloads, QNamePayloads: TPointerIndex): TLandrixXmlUtf8;
var
  T: TLandrixXmlXPathTree;
  Node, Base, K: Integer;
  Name: TLandrixXmlUtf8;
begin
  case Item.Kind of
    xikNode:
      if Evaluator.IsNamespaceNode(Item.Node) then
      begin
        Name := '-';
        if Evaluator.NamespacePrefix(Item.Node) <> '' then
          Name := Quote(U('Q{}') + Evaluator.NamespacePrefix(Item.Node));
        Result := U('node namespace ') + Name + ' ' + Quote(Evaluator.NamespaceUri(Item.Node));
      end
      else
      begin
        T := Evaluator.TreeOfNode(Item.Node, Base);
        Node := Item.Node - Base;
        if T.Kind[Node] in [xnkElement, xnkAttribute, xnkProcessingInstruction] then
          Name := Quote(U('Q{') + T.NamespaceUriUtf8(Node) + U('}') + T.LocalNameUtf8(Node))
        else
          Name := '-';
        Result := U('node ' + NodeKindNames[T.Kind[Node]] + ' ') + Name + ' ' + Quote(T.StringValueUtf8(Node));
      end;
    xikFunction:
      begin
        K := FunctionPayloads.IndexOf(Pointer(Item.Payload));
        Name := Functions.StringValueUtf8(2 * K);
        if Name <> '-' then
          Name := Quote(Name);
        Result := U('function(*) ') + Name + ' ' + Functions.StringValueUtf8(2 * K + 1);
      end;
    xikQName:
      Result := U('xs:QName ') + Quote(Names.StringValueUtf8(QNamePayloads.IndexOf(Pointer(Item.Payload)))) + ' ' +
        Quote(Item.Text);
  else if Item.Kind = xikJNode then
    Result := U(KindNames[xikJNode])
  else
    Result := U(KindNames[Item.Kind] + ' ') + Quote(Evaluator.ItemStringValue(Item));
  end;
end;

type
  { a map or array whose form is being written: the members, or the
    values with the forms of their keys; the sequence and item being
    written and the forms so far }
  TFormFrame = record
    IsMap: Boolean;
    Seqs: TLandrixXmlXPathSequences;
    KeyForms: TLandrixXmlUtf8Array;
    SeqForms: TLandrixXmlUtf8Array;
    Seq: Integer;
    Next: Integer;
    Current: TLandrixXmlUtf8;
  end;

{ the normal form of a map or array (tools/xdmform.py), nested ones
  without recursion }
function TRun.ContainerForm(const Item: TLandrixXmlXPathItem; Functions, Names: TLandrixXmlXPathResult;
  FunctionPayloads, QNamePayloads: TPointerIndex): TLandrixXmlUtf8;
var
  Stack: array of TFormFrame;
  Top, I: Integer;
  It: TLandrixXmlXPathItem;
  Form: TLandrixXmlUtf8;
  Keys: TLandrixXmlXPathItems;
  Order: TLandrixXmlXPathIntArray;

  procedure Push(const C: TLandrixXmlXPathItem);
  var
    K: Integer;
  begin
    Inc(Top);
    if Top = Length(Stack) then
      SetLength(Stack, 2 * Top + 4);
    Stack[Top].IsMap := C.Kind = xikMap;
    Stack[Top].Seqs := nil;
    Stack[Top].KeyForms := nil;
    Stack[Top].Seq := 0;
    Stack[Top].Next := 0;
    Stack[Top].Current := '';
    if C.Kind = xikMap then
    begin
      LandrixXmlXPathMapEntries(Evaluator, C, Keys, Stack[Top].Seqs);
      SetLength(Stack[Top].KeyForms, Length(Keys));
      for K := 0 to Integer(Length(Keys)) - 1 do
        Stack[Top].KeyForms[K] := LeafForm(Keys[K], Functions, Names, FunctionPayloads, QNamePayloads);
    end
    else
      Stack[Top].Seqs := LandrixXmlXPathArrayMembers(Evaluator, C);
    Stack[Top].SeqForms := nil;
    SetLength(Stack[Top].SeqForms, Length(Stack[Top].Seqs));
  end;

begin
  Result := '';
  Stack := nil;
  Order := nil;
  Top := -1;
  Push(Item);
  while Top >= 0 do
  begin
    if Stack[Top].Seq >= Length(Stack[Top].Seqs) then
    begin
      { the map or array is complete }
      if Stack[Top].IsMap then
      begin
        Order := SortedIndexes(Stack[Top].KeyForms);
        Form := 'map{';
        for I := 0 to Integer(Length(Order)) - 1 do
        begin
          if I > 0 then
            Form := Form + ', ';
          Form := Form + Stack[Top].KeyForms[Order[I]] + ':' + Stack[Top].SeqForms[Order[I]];
        end;
        Form := Form + '}';
      end
      else
      begin
        Form := 'array[';
        for I := 0 to Integer(Length(Stack[Top].SeqForms)) - 1 do
        begin
          if I > 0 then
            Form := Form + ', ';
          Form := Form + Stack[Top].SeqForms[I];
        end;
        Form := Form + ']';
      end;
      Stack[Top].Seqs := nil;
      Stack[Top].SeqForms := nil;
      Stack[Top].KeyForms := nil;
      Dec(Top);
      if Top < 0 then
        Result := Form
      else
      begin
        if Stack[Top].Next > 0 then
          Stack[Top].Current := Stack[Top].Current + ', ';
        Stack[Top].Current := Stack[Top].Current + Form;
        Inc(Stack[Top].Next);
      end;
      Continue;
    end;
    if Stack[Top].Next >= Stack[Top].Seqs[Stack[Top].Seq].Count then
    begin
      { the sequence is complete }
      Stack[Top].SeqForms[Stack[Top].Seq] := '(' + Stack[Top].Current + ')';
      Stack[Top].Current := '';
      Stack[Top].Next := 0;
      Inc(Stack[Top].Seq);
      Continue;
    end;
    It := Stack[Top].Seqs[Stack[Top].Seq].Items[Stack[Top].Next];
    if It.Kind in [xikMap, xikArray] then
      Push(It)
    else
    begin
      if Stack[Top].Next > 0 then
        Stack[Top].Current := Stack[Top].Current + ', ';
      Stack[Top].Current := Stack[Top].Current + LeafForm(It, Functions, Names, FunctionPayloads, QNamePayloads);
      Inc(Stack[Top].Next);
    end;
  end;
end;

procedure TRun.PutValue(const Tag: TLandrixXmlUtf8; const Value: TLandrixXmlXPathSequence);
var
  Strings, Names, Functions: TLandrixXmlXPathResult;
  QItems, FItems, Plain, Flat: TLandrixXmlXPathSequence;
  I, J, K, N, Node: Integer;
  T: TLandrixXmlXPathTree;
  Name: TLandrixXmlUtf8;
  FunctionPayloads, QNamePayloads: TPointerIndex;
  Pending: TLandrixXmlXPathSequences;
  Keys: TLandrixXmlXPathItems;
  Values: TLandrixXmlXPathSequences;
  S: TLandrixXmlXPathSequence;
begin
  QItems := LandrixXmlXPathEmpty;
  FItems := LandrixXmlXPathEmpty;
  { function items, maps and arrays have no string value: an empty
    string in their place, and in that of a JNode }
  Plain := LandrixXmlXPathEmpty;
  for I := 0 to Value.Count - 1 do
  begin
    if Value.Items[I].Kind in LandrixXmlXPathFunctionItemKinds + [xikJNode] then
      LandrixXmlXPathAppend(Plain, LandrixXmlXPathStringItem('').Items[0])
    else
      LandrixXmlXPathAppend(Plain, Value.Items[I]);
  end;
  Names := nil;
  Functions := nil;
  Strings := nil;
  QNamePayloads := nil;
  FunctionPayloads := TPointerIndex.Create;
  try
    QNamePayloads := TPointerIndex.Create;
    { the function items and xs:QName values, also those in maps and
      arrays (each payload once) }
    Pending := nil;
    SetLength(Pending, 1);
    Pending[0] := Value;
    K := 1;
    while K > 0 do
    begin
      Dec(K);
      S := Pending[K];
      for I := 0 to S.Count - 1 do
        case S.Items[I].Kind of
          xikQName:
            if QNamePayloads.IndexOf(Pointer(S.Items[I].Payload)) < 0 then
            begin
              QNamePayloads.Add(Pointer(S.Items[I].Payload));
              LandrixXmlXPathAppend(QItems, S.Items[I]);
            end;
          xikFunction:
            if FunctionPayloads.IndexOf(Pointer(S.Items[I].Payload)) < 0 then
            begin
              FunctionPayloads.Add(Pointer(S.Items[I].Payload));
              LandrixXmlXPathAppend(FItems, S.Items[I]);
            end;
          xikMap:
            begin
              LandrixXmlXPathMapEntries(Evaluator, S.Items[I], Keys, Values);
              for J := 0 to Integer(Length(Keys)) - 1 do
                if (Keys[J].Kind = xikQName) and (QNamePayloads.IndexOf(Pointer(Keys[J].Payload)) < 0) then
                begin
                  QNamePayloads.Add(Pointer(Keys[J].Payload));
                  LandrixXmlXPathAppend(QItems, Keys[J]);
                end;
              if K + Length(Values) > Length(Pending) then
                SetLength(Pending, 2 * (K + Length(Values)));
              for J := 0 to Integer(Length(Values)) - 1 do
              begin
                Pending[K] := Values[J];
                Inc(K);
              end;
            end;
          xikArray:
            begin
              Values := LandrixXmlXPathArrayMembers(Evaluator, S.Items[I]);
              N := Integer(Length(Values));
              if K + N > Length(Pending) then
                SetLength(Pending, 2 * (K + N));
              for J := 0 to N - 1 do
              begin
                Pending[K] := Values[J];
                Inc(K);
              end;
            end;
        end;
    end;
    Pending := nil;
    if QItems.Count > 0 then
    begin
      Evaluator.BindValue(ItemsSlot, QItems);
      Names := Evaluator.Evaluate(ItemNames, -1);
    end;
    if FItems.Count > 0 then
    begin
      if ItemFunctions = nil then
        ItemFunctions := Compile(U('for $i in $' + ItemsName + ' return (if (empty(function-name($i))) then ' +
          '''-'' else concat(''Q{'', namespace-uri-from-QName(function-name($i)), ''}'', ' +
          'local-name-from-QName(function-name($i))), string(function-arity($i)))'));
      Evaluator.BindValue(ItemsSlot, FItems);
      Functions := Evaluator.Evaluate(ItemFunctions, -1);
    end;
    Evaluator.BindValue(ItemsSlot, Plain);
    Strings := Evaluator.Evaluate(ItemStrings, -1);
    Put(Tag + U(' count ' + IntToStr(Value.Count)));
    for I := 0 to Value.Count - 1 do
      if (Value.Items[I].Kind = xikNode) and Evaluator.IsNamespaceNode(Value.Items[I].Node) then
      begin
        Name := '-';
        if Evaluator.NamespacePrefix(Value.Items[I].Node) <> '' then
          Name := U('Q{}') + Evaluator.NamespacePrefix(Value.Items[I].Node);
        Put(Tag + U(' node namespace ') + Esc(Name, True) + ' ' + Esc(Strings.StringValueUtf8(I), False));
      end
      else if Value.Items[I].Kind = xikNode then
      begin
        { also the trees the evaluator made (fn:analyze-string) }
        T := Evaluator.TreeOfNode(Value.Items[I].Node, K);
        Node := Value.Items[I].Node - K;
        if T.Kind[Node] in [xnkElement, xnkAttribute, xnkProcessingInstruction] then
          Name := U('Q{') + T.NamespaceUriUtf8(Node) + U('}') + T.LocalNameUtf8(Node)
        else
          Name := '-';
        Put(Tag + U(' node ' + NodeKindNames[T.Kind[Node]] + ' ') + Esc(Name, True) + ' ' +
          Esc(Strings.StringValueUtf8(I), False));
        if Serialize then
          PutTree(Tag, T, Node);
      end
      else if Value.Items[I].Kind = xikQName then
        Put(Tag + U(' ' + KindNames[xikQName] + ' ') +
          Esc(Names.StringValueUtf8(QNamePayloads.IndexOf(Pointer(Value.Items[I].Payload))), True) + ' ' +
          Esc(Strings.StringValueUtf8(I), False))
      else if Value.Items[I].Kind = xikFunction then
      begin
        K := FunctionPayloads.IndexOf(Pointer(Value.Items[I].Payload));
        Put(Tag + U(' ' + KindNames[xikFunction] + ' ') + Esc(Functions.StringValueUtf8(2 * K), True) + ' ' +
          Functions.StringValueUtf8(2 * K + 1));
      end
      else if Value.Items[I].Kind in [xikMap, xikArray] then
      begin
        Put(Tag + U(' ' + KindNames[Value.Items[I].Kind] + ' ') +
          Esc(ContainerForm(Value.Items[I], Functions, Names, FunctionPayloads, QNamePayloads), False));
        { the subtrees of the nodes among the flattened members }
        if Serialize and (Value.Items[I].Kind = xikArray) then
        begin
          Flat := LandrixXmlXPathEmpty;
          LandrixXmlXPathAppend(Flat, Value.Items[I]);
          Flat := LandrixXmlXPathFlattenArrays(Evaluator, Flat);
          for J := 0 to Flat.Count - 1 do
            if Flat.Items[J].Kind = xikNode then
            begin
              Put(Tag + U(' tree member ' + IntToStr(J)));
              { a namespace node has no subtree }
              if Evaluator.IsNamespaceNode(Flat.Items[J].Node) then
                Continue;
              T := Evaluator.TreeOfNode(Flat.Items[J].Node, K);
              PutTree(Tag, T, Flat.Items[J].Node - K);
            end;
        end;
      end
      else
        Put(Tag + U(' ' + KindNames[Value.Items[I].Kind] + ' ') + Esc(Strings.StringValueUtf8(I), False));
  finally
    QNamePayloads.Free;
    FunctionPayloads.Free;
    Strings.Free;
    Names.Free;
    Functions.Free;
  end;
end;

{ an XPath error, or another exception (a defect, never an expected error) }
procedure PutError(const Tag: TLandrixXmlUtf8; E: Exception);
begin
  if E is ELandrixXmlXPathError then
    Put(Tag + U(' error ' + ELandrixXmlXPathError(E).XPathCode + ' ') + Esc(U(E.Message), False))
  else
    Put(Tag + U(' exception ' + E.ClassName + ' ') + Esc(U(E.Message), False));
end;

procedure RunCase(C: TCase);
var
  R: TRun;
  I, ContextNode, ResultSlot: Integer;
  Slots: array of Integer;
  Expr: TLandrixXmlXPathExpression;
  Value: TLandrixXmlXPathSequence;
  Ok: Boolean;

  { the URI the evaluator looks for: a relative one against the static
    base URI }
  function Known(const Uri: TLandrixXmlUtf8): TLandrixXmlUtf8;
  begin
    Result := Uri;
    if C.BaseUri <> '' then
      Result := LandrixXmlXPathResolveUri(Uri, C.BaseUri);
  end;

begin
  Slots := nil;
  ContextNode := -1;
  ResultSlot := -1;
  Put(U('case ') + Esc(C.Name, True));
  R := TRun.Create;
  try
    R.Serialize := C.Serialize;
    Ok := False;
    try
      if C.Source <> '' then
      begin
        R.Main.LoadFromFile(C.Source);
        ContextNode := 0;
      end;
      SetLength(Slots, Length(C.VarNames));
      for I := 0 to Integer(Length(C.VarNames)) - 1 do
        Slots[I] := R.AddTree(C.VarFiles[I], U('landrixxml-qt3-var:') + C.VarNames[I]);
      { a document only document() reads may be malformed: the error belongs
        to the call (FODC0002), so it is left out }
      for I := 0 to Integer(Length(C.DocUris)) - 1 do
        try
          R.AddTree(C.DocFiles[I], C.DocUris[I]);
        except
          on ELandrixXmlError do
            ;
        end;
      R.Context.Profile := C.Profile;
      R.Context.BaseUri := C.BaseUri;
      for I := 0 to Integer(Length(C.NsPrefixes)) - 1 do
        if C.NsPrefixes[I] = '' then
          R.Context.DefaultElementNamespace := C.NsUris[I]
        else
          R.Context.AddNamespace(C.NsPrefixes[I], C.NsUris[I]);
      for I := 0 to Integer(Length(C.VarNames)) - 1 do
        R.Context.DeclareVariable(C.VarNames[I]);
      for I := 0 to Integer(Length(C.ParamNames)) - 1 do
        R.Context.DeclareVariable(C.ParamNames[I]);
      ResultSlot := R.Context.DeclareVariable(ResultName);
      R.ItemsSlot := R.Context.DeclareVariable(ItemsName);
      R.ItemStrings := R.Compile(U('for $i in $' + ItemsName + ' return string($i)'));
      { the expanded names of xs:QName items (the driver compares QNames by
        them); no type test, the case may bind the prefix xs to another URI }
      R.ItemNames := R.Compile(U('for $i in $' + ItemsName + ' return concat(''Q{'', ' +
        'namespace-uri-from-QName($i), ''}'', local-name-from-QName($i))'));
      R.Evaluator := TLandrixXmlXPathEvaluator.Create(R.Main);
      for I := 0 to Integer(R.Trees.Count) - 1 do
        R.Evaluator.AddDocument(Known(R.TreeUris[I]), TLandrixXmlXPathTree(R.Trees[I]));
      for I := 0 to Integer(Length(C.ResourceUris)) - 1 do
        R.Evaluator.AddTextResource(Known(C.ResourceUris[I]), FileBytes(C.ResourceFiles[I]),
          C.ResourceEncodings[I]);
      R.Evaluator.SetGlobalCount(R.Context.VariableCount);
      for I := 0 to Integer(Length(C.VarNames)) - 1 do
        R.Evaluator.BindValue(R.Context.DeclareVariable(C.VarNames[I]), LandrixXmlXPathNodeItem(Slots[I]));
      for I := 0 to Integer(Length(C.ParamNames)) - 1 do
        R.Evaluator.BindValue(R.Context.DeclareVariable(C.ParamNames[I]),
          R.Evaluator.EvaluateSequence(R.Compile(C.ParamExprs[I]), -1));
      Ok := True;
    except
      on E: Exception do
        Put(U('setup error ') + Esc(U(E.ClassName + ': ' + E.Message), False));
    end;
    if Ok then
    begin
      Ok := False;
      try
        Expr := R.Compile(C.Expr);
        Value := R.Evaluator.EvaluateSequence(Expr, ContextNode);
        R.PutValue('R', Value);
        R.Evaluator.BindValue(ResultSlot, Value);
        Ok := True;
      except
        on E: Exception do
          PutError('R', E);
      end;
      { the namespaces of the checks and values only }
      for I := 0 to Integer(Length(C.AssertNsPrefixes)) - 1 do
        R.Context.AddNamespace(C.AssertNsPrefixes[I], C.AssertNsUris[I]);
      if Ok then
        for I := 0 to Integer(Length(C.Checks)) - 1 do
          try
            R.PutValue(U('C' + IntToStr(I + 1)), R.Evaluator.EvaluateSequence(R.Compile(C.Checks[I]), -1));
          except
            on E: Exception do
              PutError(U('C' + IntToStr(I + 1)), E);
          end;
      for I := 0 to Integer(Length(C.Values)) - 1 do
        try
          R.PutValue(U('V' + IntToStr(I + 1)), R.Evaluator.EvaluateSequence(R.Compile(C.Values[I]), -1));
        except
          on E: Exception do
            PutError(U('V' + IntToStr(I + 1)), E);
        end;
    end;
  finally
    R.Free;
  end;
  Put('done');
end;

var
  Lines: TLandrixXmlUtf8Array;
  C: TCase;
  I, Index, First: Integer;
  Head, Rest, Name: TLandrixXmlUtf8;

begin
  Lines := nil;
  if (ParamCount < 2) or (ParamCount > 3) then
  begin
    WriteLn('Usage: LandrixXmlQt3 <job-file> <result-file> [first-case]');
    ExitCode := 2;
    Exit;
  end;
  First := 0;
  if ParamCount = 3 then
    First := StrToInt(ParamStr(3));
  Lines := FileLines(ParamStr(1));
  Output := TFileStream.Create(ParamStr(2), fmCreate);
  C := nil;
  Index := -1;
  try
    for I := 0 to Integer(Length(Lines)) - 1 do
    begin
      Rest := Split(Lines[I], Head);
      if Head = 'case' then
      begin
        C.Free;
        C := TCase.Create;
        C.Name := Unesc(Rest);
        Inc(Index);
      end
      else if C = nil then
        Continue
      else if Head = 'source' then
        C.Source := LandrixXmlUtf8ToString(Unesc(Rest))
      else if Head = 'var' then
      begin
        Rest := Split(Rest, Name);
        Add(C.VarNames, Unesc(Name));
        SetLength(C.VarFiles, Length(C.VarFiles) + 1);
        C.VarFiles[High(C.VarFiles)] := LandrixXmlUtf8ToString(Unesc(Rest));
      end
      else if Head = 'doc' then
      begin
        Rest := Split(Rest, Name);
        Add(C.DocUris, Unesc(Name));
        SetLength(C.DocFiles, Length(C.DocFiles) + 1);
        C.DocFiles[High(C.DocFiles)] := LandrixXmlUtf8ToString(Unesc(Rest));
      end
      else if Head = 'resource' then
      begin
        Rest := Split(Rest, Name);
        Add(C.ResourceUris, Unesc(Name));
        Rest := Split(Rest, Name);
        if Name = '-' then
          Add(C.ResourceEncodings, '')
        else
          Add(C.ResourceEncodings, Unesc(Name));
        SetLength(C.ResourceFiles, Length(C.ResourceFiles) + 1);
        C.ResourceFiles[High(C.ResourceFiles)] := LandrixXmlUtf8ToString(Unesc(Rest));
      end
      else if Head = 'ns' then
      begin
        Rest := Split(Rest, Name);
        Add(C.NsPrefixes, Unesc(Name));
        Add(C.NsUris, Unesc(Rest));
      end
      else if Head = 'assertns' then
      begin
        Rest := Split(Rest, Name);
        Add(C.AssertNsPrefixes, Unesc(Name));
        Add(C.AssertNsUris, Unesc(Rest));
      end
      else if Head = 'base' then
        C.BaseUri := Unesc(Rest)
      else if Head = 'param' then
      begin
        Rest := Split(Rest, Name);
        Add(C.ParamNames, Unesc(Name));
        Add(C.ParamExprs, Unesc(Rest));
      end
      else if Head = 'profile' then
      begin
        if Rest = 'saxon' then
          C.Profile := xppXPath31
        else if Rest = 'xpath40' then
          C.Profile := xppXPath40;
      end
      else if Head = 'serialize' then
        C.Serialize := True
      else if Head = 'expr' then
        C.Expr := Unesc(Rest)
      else if Head = 'check' then
        Add(C.Checks, Unesc(Rest))
      else if Head = 'value' then
        Add(C.Values, Unesc(Rest))
      else if Head = 'run' then
      begin
        if Index >= First then
          RunCase(C);
        C.Free;
        C := nil;
      end;
    end;
  finally
    C.Free;
    Output.Free;
  end;
  { Delphi 6 and 7 do not finalize the variables of the program: cleared
    for the leak check (LandrixXmlLeakCheck) }
  Lines := nil; Head := ''; Rest := ''; Name := '';
end.
