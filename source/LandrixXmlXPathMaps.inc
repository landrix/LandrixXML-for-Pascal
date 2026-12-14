{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the maps and arrays of XPath 3.1 (their
  payloads, op:same-key and its hash, the release of nested values) and
  the evaluator's reading of them (flattening, calls). Included in the
  implementation section after the operations on atomic values. }

const
  { a map of up to this many entries is a flat array }
  MapFlatMax = 16;
  { an array of up to this many members is flat }
  ArrayFlatMax = 32;
  { the shift from which a trie node of a map is a collision bucket (the
    hash has 32 bits, 5 per level) }
  HamtShiftLimit = 32;

  BitCounts: array[0..255] of Byte = (
    0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4, 1, 2, 2, 3, 2, 3, 3, 4, 2, 3, 3, 4, 3, 4, 4, 5,
    1, 2, 2, 3, 2, 3, 3, 4, 2, 3, 3, 4, 3, 4, 4, 5, 2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6,
    1, 2, 2, 3, 2, 3, 3, 4, 2, 3, 3, 4, 3, 4, 4, 5, 2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6,
    2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6, 3, 4, 4, 5, 4, 5, 5, 6, 4, 5, 5, 6, 5, 6, 6, 7,
    1, 2, 2, 3, 2, 3, 3, 4, 2, 3, 3, 4, 3, 4, 4, 5, 2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6,
    2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6, 3, 4, 4, 5, 4, 5, 5, 6, 4, 5, 5, 6, 5, 6, 6, 7,
    2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6, 3, 4, 4, 5, 4, 5, 5, 6, 4, 5, 5, 6, 5, 6, 6, 7,
    3, 4, 4, 5, 4, 5, 5, 6, 4, 5, 5, 6, 5, 6, 6, 7, 4, 5, 5, 6, 5, 6, 6, 7, 5, 6, 6, 7, 6, 7, 7, 8);

type
  { The payloads of map and array items (internal to this unit; read and
    made outside through the unit-level routines LandrixXmlXPathMapEntries
    and the others).
    Both are immutable: every change gives a new value, which shares
    what it does not change with the old one. A value whose content has
    nodes or function items bound to an evaluator is bound to that
    evaluator and its dynamic context too (Owner, ContextOwner; FOER0000
    when another evaluator reads it); one of atomic values only belongs
    to no evaluator. Nodes can only be put in with the evaluator their
    tree belongs to (Evaluator; nil without nodes). }

  { An entry of a map: the key, its form under op:same-key (two keys are
    the same key when their classes and forms are equal) and the hash of
    both, the number of its insertion (the order of the entries), the
    value }
  TMapEntry = record
    Key: TLandrixXmlXPathItem;
    KeyClass: AnsiChar;
    Form: TLandrixXmlUtf8;
    Hash: Cardinal;
    Ordinal: Int64;
    Value: TLandrixXmlXPathSequence;
  end;
  TMapEntries = array of TMapEntry;
  TArrayMembers = TLandrixXmlXPathSequences;

  { The payload of a map (Kind xikMap). Up to MapFlatMax entries it is a
    flat array in insertion order, above a hash array mapped trie (32
    ways, salted hash, buckets for full collisions) whose entries carry
    their insertion number. Replacing the value of a key keeps its
    place, removing it and putting it again puts it at the end. }
  TMapValue = class(TInterfacedObject, ILandrixXmlXPathValue)
  private
    FCount: Integer;
    FFlat: TMapEntries;
    FRoot: ILandrixXmlXPathValue;
    FNextOrdinal: Int64;
    FOwner: IInterface;
    FContextOwner: IInterface;
    { the entries or members bound to FOwner, to FContextOwner }
    FOwnerCount, FContextCount: Integer;
  public
    destructor Destroy; override;
    function Instance: TObject;
    { the empty map }
    class function Empty: TLandrixXmlXPathItem;
    property Count: Integer read FCount;
    { True while the map is a flat array }
    function IsFlat: Boolean;
    function Get(const Key: TLandrixXmlXPathItem; out Value: TLandrixXmlXPathSequence): Boolean;
    function Contains(const Key: TLandrixXmlXPathItem): Boolean;
    { a new map with Key bound to Value }
    function Put(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
      Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
    { a new map without Key (the same map if it has none) }
    function Remove(const Key: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
    { the keys and values in insertion order }
    procedure GetEntries(out Keys: TLandrixXmlXPathItems; out Values: TArrayMembers);
    property Owner: IInterface read FOwner;
    property ContextOwner: IInterface read FContextOwner;
  end;

  { The payload of an array (Kind xikArray). Up to ArrayFlatMax members
    it is flat: the items of all members in one array and the end of
    each member; above a persistent vector (a trie of 32 ways with a
    tail of up to 32 members) of which the array shows Count members
    from Offset on (a subarray shares the vector). Members are numbered
    from 0 here. }
  TArrayValue = class(TInterfacedObject, ILandrixXmlXPathValue)
  private
    FCount: Integer;
    FItems: TLandrixXmlXPathItems;
    FEnds: array of Integer;
    FRoot: ILandrixXmlXPathValue;
    FShift: Integer;
    FTail: TArrayMembers;
    FSize: Integer;
    FOffset: Integer;
    FOwner: IInterface;
    FContextOwner: IInterface;
    { the entries or members bound to FOwner, to FContextOwner }
    FOwnerCount, FContextCount: Integer;
  public
    destructor Destroy; override;
    function Instance: TObject;
    { the empty array }
    class function Empty: TLandrixXmlXPathItem;
    { an array of the members; Evaluator as for TMapValue.Put }
    class function Make(const Members: array of TLandrixXmlXPathSequence;
      Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
    property Count: Integer read FCount;
    function IsFlat: Boolean;
    function Get(Index: Integer): TLandrixXmlXPathSequence;
    function Append(const Member: TLandrixXmlXPathSequence; Evaluator: TLandrixXmlXPathEvaluator):
      TLandrixXmlXPathItem;
    function Put(Index: Integer; const Member: TLandrixXmlXPathSequence; Evaluator: TLandrixXmlXPathEvaluator):
      TLandrixXmlXPathItem;
    { Count members from Start }
    function SubArray(Start, Count: Integer): TLandrixXmlXPathItem;
    { Member before the member Index (Index = Count: at the end) }
    function InsertBefore(Index: Integer; const Member: TLandrixXmlXPathSequence;
      Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
    function Remove(Index: Integer): TLandrixXmlXPathItem;
    { this array followed by the members of Other (an array item) }
    function Join(const Other: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
    property Owner: IInterface read FOwner;
    property ContextOwner: IInterface read FContextOwner;
  end;

  { Builds a map without copies (the constructors of maps); Freeze gives
    the map and empties the builder. }
  TMapBuilder = class
  private
    FEvaluator: TLandrixXmlXPathEvaluator;
    FEntries: TMapEntries;
    FCount: Integer;
    FTable: array of Integer;
    FOwner: IInterface;
    FContextOwner: IInterface;
    { the entries or members bound to FOwner, to FContextOwner }
    FOwnerCount, FContextCount: Integer;
    function Find(KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal): Integer;
  public
    constructor Create(Evaluator: TLandrixXmlXPathEvaluator);
    property Count: Integer read FCount;
    { adds an entry, True; if the key is there: False, and its value
      becomes Value if Replace (the entry keeps its place) }
    function Add(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence; Replace: Boolean): Boolean;
    function Get(const Key: TLandrixXmlXPathItem; out Value: TLandrixXmlXPathSequence): Boolean;
    function Freeze: TLandrixXmlXPathItem;
  end;

  { Builds an array without copies; Freeze gives the array and empties
    the builder. }
  TArrayBuilder = class
  private
    FEvaluator: TLandrixXmlXPathEvaluator;
    FMembers: TArrayMembers;
    FCount: Integer;
    FOwner: IInterface;
    FContextOwner: IInterface;
  public
    constructor Create(Evaluator: TLandrixXmlXPathEvaluator);
    property Count: Integer read FCount;
    procedure Add(const Member: TLandrixXmlXPathSequence);
    function Freeze: TLandrixXmlXPathItem;
  end;

  TValueRefs = array of ILandrixXmlXPathValue;

  { A node of the trie of a map: the entries and the child nodes of its
    32 slots, each compacted by its bitmap (DataMap, NodeMap); a
    collision bucket (keys of the same hash) has its entries only. }
  THamtNode = class(TInterfacedObject, ILandrixXmlXPathValue)
  public
    DataMap: Cardinal;
    NodeMap: Cardinal;
    Collision: Boolean;
    Entries: TMapEntries;
    Children: TValueRefs;
    function Instance: TObject;
  end;

  { A node of the vector of an array: the members of a leaf, the child
    nodes of an inner node }
  TVecNode = class(TInterfacedObject, ILandrixXmlXPathValue)
  public
    Children: TValueRefs;
    Members: TArrayMembers;
    function Instance: TObject;
  end;

  { the fields of a map or array moved out of one freed inside the
    release of another value (see TMapValue.Destroy) }
  TContainerFields = class
  public
    Entries: TMapEntries;
    Items: TLandrixXmlXPathItems;
    Tail: TArrayMembers;
    Root: ILandrixXmlXPathValue;
  end;

threadvar
  { the entries and members copied by changes of maps and arrays }
  CopiedCount: Int64;

function THamtNode.Instance: TObject;
begin
  Result := Self;
end;

function TVecNode.Instance: TObject;
begin
  Result := Self;
end;

function BitCount(X: Cardinal): Integer;
begin
  Result := BitCounts[X and $FF] + BitCounts[(X shr 8) and $FF] + BitCounts[(X shr 16) and $FF] +
    BitCounts[(X shr 24) and $FF];
end;

procedure CountCopies(N: Integer);
begin
  CopiedCount := CopiedCount + N;
end;

{ --- the release of nested values ----------------------------------------- }

{ queues Fields (an object whose Free releases what it holds) for the
  outermost release of the thread }
procedure EnqueueRelease(Fields: TObject);
begin
  try
    if ReleaseQueue = nil then
      ReleaseQueue := TList.Create;
    TList(ReleaseQueue).Add(Fields);
  except
    Fields.Free;
    raise;
  end;
end;

{ the end of the outermost release: the queued fields freed, the queue
  gone }
procedure EndRelease;
var
  Queue: TList;
begin
  try
    if ReleaseQueue <> nil then
      DrainReleaseQueue(TList(ReleaseQueue));
  finally
    Queue := TList(ReleaseQueue);
    ReleaseQueue := nil;
    ReleaseBusy := False;
    Queue.Free;
  end;
end;

{ A map or array releases what it holds as a function value does (see
  TFunctionValue.Destroy): inside the release of another value it only
  moves its fields to the queue, so a nesting of any depth needs no
  stack. }
destructor TMapValue.Destroy;
var
  Fields: TContainerFields;
begin
  if (FFlat <> nil) or (FRoot <> nil) then
  begin
    if ReleaseBusy then
    begin
      Fields := TContainerFields.Create;
      EnqueueRelease(Fields);
      Fields.Entries := FFlat;
      FFlat := nil;
      Fields.Root := FRoot;
      FRoot := nil;
    end
    else
    begin
      ReleaseBusy := True;
      try
        FFlat := nil;
        FRoot := nil;
      finally
        EndRelease;
      end;
    end;
  end;
  inherited Destroy;
end;

destructor TArrayValue.Destroy;
var
  Fields: TContainerFields;
begin
  if (FItems <> nil) or (FRoot <> nil) or (FTail <> nil) then
  begin
    if ReleaseBusy then
    begin
      Fields := TContainerFields.Create;
      EnqueueRelease(Fields);
      Fields.Items := FItems;
      FItems := nil;
      Fields.Tail := FTail;
      FTail := nil;
      Fields.Root := FRoot;
      FRoot := nil;
    end
    else
    begin
      ReleaseBusy := True;
      try
        FItems := nil;
        FTail := nil;
        FRoot := nil;
      finally
        EndRelease;
      end;
    end;
  end;
  inherited Destroy;
end;

function TMapValue.Instance: TObject;
begin
  Result := Self;
end;

function TArrayValue.Instance: TObject;
begin
  Result := Self;
end;

function MapItemOf(M: TMapValue): TLandrixXmlXPathItem;
begin
  InitItem(Result, xikMap);
  Result.Payload := M;
end;

function ArrayItemOf(A: TArrayValue): TLandrixXmlXPathItem;
begin
  InitItem(Result, xikArray);
  Result.Payload := A;
end;

function ItemMap(const Item: TLandrixXmlXPathItem): TMapValue;
begin
  Result := TMapValue(Item.Payload.Instance);
end;

function ItemArray(const Item: TLandrixXmlXPathItem): TArrayValue;
begin
  Result := TArrayValue(Item.Payload.Instance);
end;

{ --- owners ------------------------------------------------------------- }

procedure MergeOwner(var Owner, ContextOwner: IInterface; const NewOwner, NewContext: IInterface);
begin
  if NewOwner <> nil then
  begin
    if Owner = nil then
      Owner := NewOwner
    else if Owner <> NewOwner then
      Fail('FOER0000', 'a map or array cannot hold items that depend on two evaluators');
  end;
  if NewContext <> nil then
  begin
    if ContextOwner = nil then
      ContextOwner := NewContext
    else if ContextOwner <> NewContext then
      Fail('FOER0000', 'a map or array cannot hold items of two dynamic contexts or trees of an evaluator');
  end;
end;

{ the evaluator and dynamic context the items of S depend on merged into
  Owner and ContextOwner: nodes those of Evaluator, function items, maps
  and arrays their own }
procedure MergeOwners(const S: TLandrixXmlXPathSequence; Evaluator: TLandrixXmlXPathEvaluator;
  var Owner, ContextOwner: IInterface);
var
  I: Integer;
  F: TFunctionValue;
begin
  for I := 0 to S.Count - 1 do
    case S.Items[I].Kind of
      xikNode:
        begin
          if Evaluator = nil then
            raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'a node in a map or array needs the evaluator ' +
              'of its tree');
          MergeOwner(Owner, ContextOwner, Evaluator.FIdentity, Evaluator.FContextIdentity);
        end;
      xikFunction:
        begin
          F := ItemFunction(S.Items[I]);
          MergeOwner(Owner, ContextOwner, F.Owner, F.ContextOwner);
        end;
      xikMap:
        MergeOwner(Owner, ContextOwner, ItemMap(S.Items[I]).FOwner, ItemMap(S.Items[I]).FContextOwner);
      xikArray:
        MergeOwner(Owner, ContextOwner, ItemArray(S.Items[I]).FOwner, ItemArray(S.Items[I]).FContextOwner);
    end;
end;

{ what the items of S are bound to: 1 an evaluator (Owner), 2 a dynamic
  context of it (ContextOwner), 3 both, 0 nothing }
function SequenceBinding(const S: TLandrixXmlXPathSequence): Integer;
var
  I: Integer;
  F: TFunctionValue;
  Owner, ContextOwner: IInterface;
begin
  Result := 0;
  for I := 0 to S.Count - 1 do
  begin
    case S.Items[I].Kind of
      xikNode:
        Result := 3;
      xikFunction:
        begin
          F := ItemFunction(S.Items[I]);
          Owner := F.Owner;
          ContextOwner := F.ContextOwner;
        end;
      xikMap:
        begin
          Owner := ItemMap(S.Items[I]).FOwner;
          ContextOwner := ItemMap(S.Items[I]).FContextOwner;
        end;
      xikArray:
        begin
          Owner := ItemArray(S.Items[I]).FOwner;
          ContextOwner := ItemArray(S.Items[I]).FContextOwner;
        end;
    end;
    if S.Items[I].Kind in LandrixXmlXPathFunctionItemKinds then
    begin
      if Owner <> nil then
        Result := Result or 1;
      if ContextOwner <> nil then
        Result := Result or 2;
    end;
    if Result = 3 then
      Exit;
  end;
end;

{ the counts of bound entries or members changed by Delta for a value
  of the binding B }
procedure CountBinding(B, Delta: Integer; var OwnerCount, ContextCount: Integer);
begin
  if (B and 1) <> 0 then
    Inc(OwnerCount, Delta);
  if (B and 2) <> 0 then
    Inc(ContextCount, Delta);
end;

{ the owners no entry or member is bound to any more cleared }
procedure DropUnbound(var Owner, ContextOwner: IInterface; OwnerCount, ContextCount: Integer);
begin
  if OwnerCount = 0 then
    Owner := nil;
  if ContextCount = 0 then
    ContextOwner := nil;
end;

{ a copy of S whose items array no other sequence shares }
function OwnSequence(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
begin
  Result.Items := Copy(S.Items, 0, S.Count);
  Result.Count := S.Count;
end;

{ --- op:same-key -------------------------------------------------------- }

{ The class and form of a key under op:same-key (F&O 3.1 section 17.1.1):
  two keys are the same key if both are equal. Strings, xs:anyURI and
  xs:untypedAtomic by their code points; numbers by their exact value (an
  xs:double by the decimal it stands for), NaN equal to NaN, -0 to 0, an
  infinity to the one of its sign; dates and times of one type by their
  value on the time line if both have a time zone, by their own clock if
  neither has, never between the two; the Gregorian types likewise from
  their reference dates; durations of the three types by months and
  seconds; xs:hexBinary and xs:base64Binary each by its octets; xs:QName
  by namespace URI and local name; xs:boolean by its value. Anything that
  is no atomic value: XPTY0004. Saxon difference: map-key-zone (dates and
  the Gregorian types with time zones compare on the time line here). }
procedure KeyForm(const Key: TLandrixXmlXPathItem; out KeyClass: AnsiChar; out Form: TLandrixXmlUtf8);
var
  D: TLandrixXmlDouble;
  DT: TLandrixXmlXsdDateTime;
  Seconds, Day: TLandrixXmlDecimal;
  Kind: TLandrixXmlXPathItemKind;
begin
  case BasicKind(Key.Kind) of
    xikString, xikUntypedAtomic, xikAnyUri:
      begin
        KeyClass := 's';
        Form := Key.Text;
      end;
    xikBoolean:
      begin
        KeyClass := 'b';
        if ItemBoolean(Key) then
          Form := '1'
        else
          Form := '0';
      end;
    xikInteger, xikDecimal:
      begin
        KeyClass := 'n';
        if (Key.Payload = nil) and (Key.Bits > -1000000000) and (Key.Bits < 1000000000) then
          Form := LandrixXmlStringToUtf8(IntToStr(Integer(Key.Bits)))
        else
          Form := LandrixXmlFormatDecimal(ItemDecimal(Key));
      end;
    xikDouble, xikFloat:
      begin
        KeyClass := 'n';
        D := ItemDouble(Key);
        if LandrixXmlDoubleIsNaN(D) then
          Form := 'NaN'
        else if LandrixXmlDoubleIsInfinite(D) then
        begin
          if LandrixXmlDoubleSignBit(D) then
            Form := '-INF'
          else
            Form := 'INF';
        end
        else
          Form := LandrixXmlFormatDecimal(LandrixXmlDoubleToDecimal(D));
      end;
    xikDate, xikDateTime, xikTime, xikGYearMonth, xikGYear, xikGMonthDay, xikGDay, xikGMonth:
      begin
        case Key.Kind of
          xikDate: KeyClass := 'a';
          xikDateTime: KeyClass := 'c';
          xikTime: KeyClass := 'e';
          xikGYearMonth: KeyClass := 'f';
          xikGYear: KeyClass := 'g';
          xikGMonthDay: KeyClass := 'h';
          xikGDay: KeyClass := 'i';
        else
          KeyClass := 'j';
        end;
        DT := ItemDateTime(Key);
        Kind := Key.Kind;
        { the Gregorian types as the dateTime that starts them, the
          missing parts from the reference date 1972-12-31 }
        if Kind in GregorianKinds then
        begin
          if Kind in [xikGMonthDay, xikGDay, xikGMonth] then
            DT.Year := 1972;
          if Kind = xikGDay then
            DT.Month := 12;
          if Kind in [xikGYearMonth, xikGYear, xikGMonth] then
            DT.Day := 1;
          if Kind = xikGYear then
            DT.Month := 1;
          DT.Hour := 0;
          DT.Minute := 0;
          DT.Second := LandrixXmlDecimalZero;
          Kind := xikDateTime;
        end;
        Seconds := LocalSeconds(DT, Kind);
        if DT.HasTimeZone then
          Seconds := LandrixXmlDecimalSubtract(Seconds, LandrixXmlDecimalFromInt64(Int64(DT.TimeZone) * 60));
        { a time as its time of day (on UTC if it has a time zone), so
          23:00:00-05:00 is the same key as 04:00:00Z although eq gives
          false for them: deliberate, it is what the reference processor
          of the test data gave in the oracle runs for this; a committed
          oracle case follows with the map syntax }
        if Kind = xikTime then
        begin
          Day := LandrixXmlDecimalFromInt64(86400);
          Seconds := LandrixXmlDecimalSubtract(Seconds, LandrixXmlDecimalFromInt64(DaysFromCivil(1972, 12, 31) * 86400));
          if LandrixXmlDecimalSign(Seconds) < 0 then
            Seconds := LandrixXmlDecimalAdd(Seconds, Day)
          else if LandrixXmlDecimalCompare(Seconds, Day) >= 0 then
            Seconds := LandrixXmlDecimalSubtract(Seconds, Day);
        end;
        if DT.HasTimeZone then
          Form := 'Z' + LandrixXmlFormatDecimal(Seconds)
        else
          Form := 'L' + LandrixXmlFormatDecimal(Seconds);
      end;
    xikDuration, xikYearMonthDuration, xikDayTimeDuration:
      begin
        KeyClass := 'u';
        Form := LandrixXmlStringToUtf8(IntToStr(ItemMonths(Key))) + ' ' + LandrixXmlFormatDecimal(ItemSeconds(Key));
      end;
    xikHexBinary:
      begin
        KeyClass := 'x';
        Form := Key.Text;
      end;
    xikBase64Binary:
      begin
        KeyClass := 'y';
        Form := Base64ToHex(Key.Text);
      end;
    xikQName:
      begin
        KeyClass := 'q';
        Form := LandrixXmlStringToUtf8(IntToStr(Length(ItemQName(Key).NamespaceUri))) + ':' +
          ItemQName(Key).NamespaceUri + ItemQName(Key).LocalName;
      end;
  else
    Fail('XPTY0004', 'a key of a map must be an atomic value, not ' + KindName(Key.Kind));
  end;
end;

function FormHash(KeyClass: AnsiChar; const Form: TLandrixXmlUtf8): Cardinal;
begin
  Result := LandrixXmlHashBytes(@KeyClass, 1, LandrixXmlHashSalt);
  if Form <> '' then
    Result := LandrixXmlHashBytes(PAnsiChar(Form), Length(Form), Result);
  Result := LandrixXmlHashFinish(Result);
end;

{ an entry of Key and Value (a copy no other sequence shares) }
procedure MakeEntry(out E: TMapEntry; const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
  Ordinal: Int64);
begin
  KeyForm(Key, E.KeyClass, E.Form);
  E.Hash := FormHash(E.KeyClass, E.Form);
  E.Key := Key;
  E.Ordinal := Ordinal;
  E.Value := OwnSequence(Value);
end;

function SameEntryKey(const E: TMapEntry; KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal): Boolean;
begin
  Result := (E.Hash = Hash) and (E.KeyClass = KeyClass) and (E.Form = Form);
end;

{ --- the trie of a large map ---------------------------------------------- }

function HamtOf(const V: ILandrixXmlXPathValue): THamtNode;
begin
  Result := THamtNode(V.Instance);
end;

function HamtBit(Hash: Cardinal; Shift: Integer): Cardinal;
begin
  Result := Cardinal(1) shl Integer((Hash shr Shift) and 31);
end;

function HamtIndex(Map, Bit: Cardinal): Integer;
begin
  Result := BitCount(Map and (Bit - 1));
end;

{ a copy of N (its arrays copied). The nodes made here and below are
  objects without a reference until the caller takes them: on an error
  (out of memory) before that each is freed where it was made. }
function HamtCopy(N: THamtNode): THamtNode;
begin
  Result := THamtNode.Create;
  try
    Result.DataMap := N.DataMap;
    Result.NodeMap := N.NodeMap;
    Result.Collision := N.Collision;
    Result.Entries := Copy(N.Entries, 0, Length(N.Entries));
    Result.Children := Copy(N.Children, 0, Length(N.Children));
  except
    Result.Free;
    raise;
  end;
  CountCopies(Integer(Length(N.Entries)) + Integer(Length(N.Children)));
end;

procedure InsertEntry(var Entries: TMapEntries; Index: Integer; const E: TMapEntry);
var
  I: Integer;
begin
  SetLength(Entries, Length(Entries) + 1);
  for I := Integer(Length(Entries)) - 1 downto Index + 1 do
    Entries[I] := Entries[I - 1];
  Entries[Index] := E;
end;

procedure DeleteEntry(var Entries: TMapEntries; Index: Integer);
var
  I: Integer;
begin
  for I := Index to Integer(Length(Entries)) - 2 do
    Entries[I] := Entries[I + 1];
  SetLength(Entries, Length(Entries) - 1);
end;

procedure InsertChild(var Children: array of ILandrixXmlXPathValue; Count, Index: Integer;
  const C: ILandrixXmlXPathValue);
var
  I: Integer;
begin
  for I := Count downto Index + 1 do
    Children[I] := Children[I - 1];
  Children[Index] := C;
end;

{ the node of two entries of other keys from Shift on }
function HamtPair(const A, B: TMapEntry; Shift: Integer): THamtNode;
var
  BitA, BitB: Cardinal;
begin
  Result := THamtNode.Create;
  try
    if Shift >= HamtShiftLimit then
    begin
      Result.Collision := True;
      SetLength(Result.Entries, 2);
      Result.Entries[0] := A;
      Result.Entries[1] := B;
      Exit;
    end;
    BitA := HamtBit(A.Hash, Shift);
    BitB := HamtBit(B.Hash, Shift);
    if BitA = BitB then
    begin
      Result.NodeMap := BitA;
      SetLength(Result.Children, 1);
      Result.Children[0] := HamtPair(A, B, Shift + 5);
    end
    else
    begin
      Result.DataMap := BitA or BitB;
      SetLength(Result.Entries, 2);
      if BitA < BitB then
      begin
        Result.Entries[0] := A;
        Result.Entries[1] := B;
      end
      else
      begin
        Result.Entries[0] := B;
        Result.Entries[1] := A;
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ the value of a key in the trie }
function HamtFind(Node: THamtNode; KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal;
  out Value: TLandrixXmlXPathSequence): Boolean;
var
  Shift, I: Integer;
  Bit: Cardinal;
begin
  Result := False;
  Shift := 0;
  while Node <> nil do
  begin
    if Node.Collision then
    begin
      for I := 0 to Integer(Length(Node.Entries)) - 1 do
        if SameEntryKey(Node.Entries[I], KeyClass, Form, Hash) then
        begin
          Value := Node.Entries[I].Value;
          Result := True;
          Exit;
        end;
      Exit;
    end;
    Bit := HamtBit(Hash, Shift);
    if (Node.DataMap and Bit) <> 0 then
    begin
      I := HamtIndex(Node.DataMap, Bit);
      if SameEntryKey(Node.Entries[I], KeyClass, Form, Hash) then
      begin
        Value := Node.Entries[I].Value;
        Result := True;
      end;
      Exit;
    end;
    if (Node.NodeMap and Bit) = 0 then
      Exit;
    Node := HamtOf(Node.Children[HamtIndex(Node.NodeMap, Bit)]);
    Inc(Shift, 5);
  end;
end;

{ A new trie with E put in Node from Shift on: Added if its key was not
  there; otherwise the entry of the key is replaced and keeps its
  insertion number. Nodes on the path are copied, the rest is shared. }
function HamtPut(Node: THamtNode; const E: TMapEntry; Shift: Integer; out Added: Boolean): THamtNode;
var
  Bit: Cardinal;
  I, K: Integer;
  R: TMapEntry;
  Sub: THamtNode;
  SubRef: ILandrixXmlXPathValue;
begin
  if Node.Collision then
  begin
    Result := HamtCopy(Node);
    for I := 0 to Integer(Length(Node.Entries)) - 1 do
      if SameEntryKey(Node.Entries[I], E.KeyClass, E.Form, E.Hash) then
      begin
        R := E;
        R.Ordinal := Node.Entries[I].Ordinal;
        Result.Entries[I] := R;
        Added := False;
        Exit;
      end;
    try
      InsertEntry(Result.Entries, Integer(Length(Result.Entries)), E);
    except
      Result.Free;
      raise;
    end;
    Added := True;
    Exit;
  end;
  Bit := HamtBit(E.Hash, Shift);
  if (Node.DataMap and Bit) <> 0 then
  begin
    I := HamtIndex(Node.DataMap, Bit);
    if SameEntryKey(Node.Entries[I], E.KeyClass, E.Form, E.Hash) then
    begin
      Result := HamtCopy(Node);
      R := E;
      R.Ordinal := Node.Entries[I].Ordinal;
      Result.Entries[I] := R;
      Added := False;
      Exit;
    end;
    { two keys in one slot: a child node for both }
    Sub := HamtPair(Node.Entries[I], E, Shift + 5);
    SubRef := Sub;
    Result := HamtCopy(Node);
    try
      DeleteEntry(Result.Entries, I);
      Result.DataMap := Result.DataMap and not Bit;
      K := HamtIndex(Node.NodeMap, Bit);
      SetLength(Result.Children, Length(Result.Children) + 1);
      InsertChild(Result.Children, Integer(Length(Result.Children)) - 1, K, SubRef);
      Result.NodeMap := Result.NodeMap or Bit;
    except
      Result.Free;
      raise;
    end;
    Added := True;
    Exit;
  end;
  if (Node.NodeMap and Bit) <> 0 then
  begin
    K := HamtIndex(Node.NodeMap, Bit);
    Sub := HamtPut(HamtOf(Node.Children[K]), E, Shift + 5, Added);
    SubRef := Sub;
    Result := HamtCopy(Node);
    Result.Children[K] := SubRef;
    Exit;
  end;
  Result := HamtCopy(Node);
  try
    InsertEntry(Result.Entries, HamtIndex(Node.DataMap, Bit), E);
  except
    Result.Free;
    raise;
  end;
  Result.DataMap := Result.DataMap or Bit;
  Added := True;
end;

{ A new trie without the key (nil if nothing is left; Node itself, with
  Removed False, if the key is not there) }
function HamtRemove(Node: THamtNode; KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal;
  Shift: Integer; out Removed: Boolean): THamtNode;
var
  Bit: Cardinal;
  I, K: Integer;
  Sub: THamtNode;
  SubRef: ILandrixXmlXPathValue;
begin
  Removed := False;
  Result := Node;
  if Node.Collision then
  begin
    for I := 0 to Integer(Length(Node.Entries)) - 1 do
      if SameEntryKey(Node.Entries[I], KeyClass, Form, Hash) then
      begin
        Removed := True;
        if Length(Node.Entries) = 1 then
          Result := nil
        else
        begin
          Result := HamtCopy(Node);
          try
            DeleteEntry(Result.Entries, I);
          except
            Result.Free;
            raise;
          end;
        end;
        Exit;
      end;
    Exit;
  end;
  Bit := HamtBit(Hash, Shift);
  if (Node.DataMap and Bit) <> 0 then
  begin
    I := HamtIndex(Node.DataMap, Bit);
    if not SameEntryKey(Node.Entries[I], KeyClass, Form, Hash) then
      Exit;
    Removed := True;
    if (Length(Node.Entries) = 1) and (Node.NodeMap = 0) then
      Result := nil
    else
    begin
      Result := HamtCopy(Node);
      try
        DeleteEntry(Result.Entries, I);
      except
        Result.Free;
        raise;
      end;
      Result.DataMap := Result.DataMap and not Bit;
    end;
    Exit;
  end;
  if (Node.NodeMap and Bit) = 0 then
    Exit;
  K := HamtIndex(Node.NodeMap, Bit);
  Sub := HamtRemove(HamtOf(Node.Children[K]), KeyClass, Form, Hash, Shift + 5, Removed);
  if not Removed then
    Exit;
  SubRef := Sub;
  if Sub <> nil then
  begin
    Result := HamtCopy(Node);
    Result.Children[K] := SubRef;
    Exit;
  end;
  if (Length(Node.Children) = 1) and (Node.DataMap = 0) then
  begin
    Result := nil;
    Exit;
  end;
  Result := HamtCopy(Node);
  try
    for I := K to Integer(Length(Result.Children)) - 2 do
      Result.Children[I] := Result.Children[I + 1];
    SetLength(Result.Children, Length(Result.Children) - 1);
  except
    Result.Free;
    raise;
  end;
  Result.NodeMap := Result.NodeMap and not Bit;
end;

{ the entries of the trie appended to Output (Count of them so far) }
procedure HamtCollect(Node: THamtNode; var Output: TMapEntries; var Count: Integer);
var
  I: Integer;
begin
  for I := 0 to Integer(Length(Node.Entries)) - 1 do
  begin
    Output[Count] := Node.Entries[I];
    Inc(Count);
  end;
  for I := 0 to Integer(Length(Node.Children)) - 1 do
    HamtCollect(HamtOf(Node.Children[I]), Output, Count);
end;

{ The trie of the entries E[Index[First]] .. E[Index[First + Count - 1]]
  (Count at least 2) from Shift on, each node made once }
function HamtBuild(const E: TMapEntries; var Index: array of Integer; First, Count, Shift: Integer): THamtNode;
var
  Slots: array[0..31] of Integer;
  Starts: array[0..32] of Integer;
  Sorted: array of Integer;
  I, S, K, N: Integer;
  Bit: Cardinal;
  Child: THamtNode;
  ChildRef: ILandrixXmlXPathValue;
begin
  Result := THamtNode.Create;
  try
    if Shift >= HamtShiftLimit then
    begin
      Result.Collision := True;
      SetLength(Result.Entries, Count);
      for I := 0 to Count - 1 do
        Result.Entries[I] := E[Index[First + I]];
      Exit;
    end;
    { a stable partition by the slot at Shift }
    for S := 0 to 31 do
      Slots[S] := 0;
    for I := First to First + Count - 1 do
      Inc(Slots[(E[Index[I]].Hash shr Shift) and 31]);
    Starts[0] := 0;
    for S := 0 to 31 do
      Starts[S + 1] := Starts[S] + Slots[S];
    Sorted := nil;
    SetLength(Sorted, Count);
    for S := 0 to 31 do
      Slots[S] := Starts[S];
    for I := First to First + Count - 1 do
    begin
      S := Integer((E[Index[I]].Hash shr Shift) and 31);
      Sorted[Slots[S]] := Index[I];
      Inc(Slots[S]);
    end;
    for I := 0 to Count - 1 do
      Index[First + I] := Sorted[I];
    for S := 0 to 31 do
    begin
      N := Starts[S + 1] - Starts[S];
      Bit := Cardinal(1) shl S;
      if N = 1 then
      begin
        Result.DataMap := Result.DataMap or Bit;
        K := Integer(Length(Result.Entries));
        SetLength(Result.Entries, K + 1);
        Result.Entries[K] := E[Index[First + Starts[S]]];
      end
      else if N > 1 then
      begin
        Child := HamtBuild(E, Index, First + Starts[S], N, Shift + 5);
        ChildRef := Child;
        Result.NodeMap := Result.NodeMap or Bit;
        K := Integer(Length(Result.Children));
        SetLength(Result.Children, K + 1);
        Result.Children[K] := ChildRef;
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function HamtFromEntries(const E: TMapEntries; Count: Integer): ILandrixXmlXPathValue;
var
  Index: array of Integer;
  I: Integer;
begin
  Index := nil;
  SetLength(Index, Count);
  for I := 0 to Count - 1 do
    Index[I] := I;
  Result := HamtBuild(E, Index, 0, Count, 0);
end;

{ E[0 .. Count - 1] sorted by their insertion numbers (a merge sort) }
procedure SortByOrdinal(var E: TMapEntries; Count: Integer);
var
  Index, Temp: array of Integer;
  Copied: TMapEntries;
  Width, Lo, Mid, Hi, I, J, K: Integer;
begin
  Index := nil;
  Temp := nil;
  SetLength(Index, Count);
  SetLength(Temp, Count);
  for I := 0 to Count - 1 do
    Index[I] := I;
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
        if (J >= Hi) or ((I < Mid) and (E[Index[I]].Ordinal <= E[Index[J]].Ordinal)) then
        begin
          Temp[K] := Index[I];
          Inc(I);
        end
        else
        begin
          Temp[K] := Index[J];
          Inc(J);
        end;
        Inc(K);
      end;
      Lo := Hi;
    end;
    for I := 0 to Count - 1 do
      Index[I] := Temp[I];
    Width := Width * 2;
  end;
  Copied := nil;
  SetLength(Copied, Count);
  for I := 0 to Count - 1 do
    Copied[I] := E[Index[I]];
  E := Copied;
end;

{ --- maps ------------------------------------------------------------------- }

class function TMapValue.Empty: TLandrixXmlXPathItem;
begin
  Result := MapItemOf(TMapValue.Create);
end;

function TMapValue.IsFlat: Boolean;
begin
  Result := FRoot = nil;
end;

function FlatFind(const Entries: TMapEntries; Count: Integer; KeyClass: AnsiChar; const Form: TLandrixXmlUtf8;
  Hash: Cardinal): Integer;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if SameEntryKey(Entries[I], KeyClass, Form, Hash) then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

function TMapValue.Get(const Key: TLandrixXmlXPathItem; out Value: TLandrixXmlXPathSequence): Boolean;
var
  C: AnsiChar;
  F: TLandrixXmlUtf8;
  H: Cardinal;
  I: Integer;
begin
  KeyForm(Key, C, F);
  H := FormHash(C, F);
  Value := LandrixXmlXPathEmpty;
  if FRoot = nil then
  begin
    I := FlatFind(FFlat, FCount, C, F, H);
    Result := I >= 0;
    if Result then
      Value := FFlat[I].Value;
  end
  else
    Result := HamtFind(HamtOf(FRoot), C, F, H, Value);
end;

function TMapValue.Contains(const Key: TLandrixXmlXPathItem): Boolean;
var
  V: TLandrixXmlXPathSequence;
begin
  Result := Get(Key, V);
end;

function TMapValue.Put(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
var
  M: TMapValue;
  Item: TLandrixXmlXPathItem;
  E: TMapEntry;
  I: Integer;
  Added: Boolean;
  All: TMapEntries;
  Root: ILandrixXmlXPathValue;
  Old: TLandrixXmlXPathSequence;
begin
  M := TMapValue.Create;
  Item := MapItemOf(M);
  { the owners without the value replaced, then with the new one }
  M.FOwner := FOwner;
  M.FContextOwner := FContextOwner;
  M.FOwnerCount := FOwnerCount;
  M.FContextCount := FContextCount;
  if ((FOwner <> nil) or (FContextOwner <> nil)) and Get(Key, Old) then
  begin
    CountBinding(SequenceBinding(Old), -1, M.FOwnerCount, M.FContextCount);
    DropUnbound(M.FOwner, M.FContextOwner, M.FOwnerCount, M.FContextCount);
  end;
  MergeOwners(Value, Evaluator, M.FOwner, M.FContextOwner);
  CountBinding(SequenceBinding(Value), 1, M.FOwnerCount, M.FContextCount);
  MakeEntry(E, Key, Value, FNextOrdinal);
  M.FNextOrdinal := FNextOrdinal + 1;
  if FRoot = nil then
  begin
    I := FlatFind(FFlat, FCount, E.KeyClass, E.Form, E.Hash);
    if I >= 0 then
    begin
      { the place of the key kept }
      M.FFlat := Copy(FFlat, 0, FCount);
      CountCopies(FCount);
      E.Ordinal := FFlat[I].Ordinal;
      M.FFlat[I] := E;
      M.FCount := FCount;
    end
    else if FCount < MapFlatMax then
    begin
      M.FFlat := Copy(FFlat, 0, FCount);
      CountCopies(FCount);
      SetLength(M.FFlat, FCount + 1);
      M.FFlat[FCount] := E;
      M.FCount := FCount + 1;
    end
    else
    begin
      All := Copy(FFlat, 0, FCount);
      CountCopies(FCount);
      SetLength(All, FCount + 1);
      All[FCount] := E;
      M.FRoot := HamtFromEntries(All, FCount + 1);
      M.FCount := FCount + 1;
    end;
  end
  else
  begin
    Root := HamtPut(HamtOf(FRoot), E, 0, Added);
    M.FRoot := Root;
    M.FCount := FCount + Ord(Added);
  end;
  Result := Item;
end;

function TMapValue.Remove(const Key: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
var
  M: TMapValue;
  Item: TLandrixXmlXPathItem;
  C: AnsiChar;
  F: TLandrixXmlUtf8;
  H: Cardinal;
  I, N: Integer;
  Removed: Boolean;
  Root: THamtNode;
  RootRef: ILandrixXmlXPathValue;
  Binding: Integer;
  Old: TLandrixXmlXPathSequence;
begin
  KeyForm(Key, C, F);
  H := FormHash(C, F);
  { what the entry removed was bound to }
  Binding := 0;
  if ((FOwner <> nil) or (FContextOwner <> nil)) and Get(Key, Old) then
    Binding := SequenceBinding(Old);
  Item := MapItemOf(Self);
  if FRoot = nil then
  begin
    I := FlatFind(FFlat, FCount, C, F, H);
    if I < 0 then
    begin
      Result := Item;
      Exit;
    end;
    M := TMapValue.Create;
    Item := MapItemOf(M);
    M.FFlat := Copy(FFlat, 0, FCount);
    CountCopies(FCount);
    DeleteEntry(M.FFlat, I);
    M.FCount := FCount - 1;
  end
  else
  begin
    Root := HamtRemove(HamtOf(FRoot), C, F, H, 0, Removed);
    if not Removed then
    begin
      Result := Item;
      Exit;
    end;
    RootRef := Root;
    M := TMapValue.Create;
    Item := MapItemOf(M);
    M.FCount := FCount - 1;
    if M.FCount <= MapFlatMax then
    begin
      { back to a flat array in insertion order }
      SetLength(M.FFlat, M.FCount);
      N := 0;
      if Root <> nil then
        HamtCollect(Root, M.FFlat, N);
      SortByOrdinal(M.FFlat, N);
    end
    else
      M.FRoot := RootRef;
  end;
  M.FNextOrdinal := FNextOrdinal;
  M.FOwner := FOwner;
  M.FContextOwner := FContextOwner;
  M.FOwnerCount := FOwnerCount;
  M.FContextCount := FContextCount;
  CountBinding(Binding, -1, M.FOwnerCount, M.FContextCount);
  DropUnbound(M.FOwner, M.FContextOwner, M.FOwnerCount, M.FContextCount);
  Result := Item;
end;

procedure TMapValue.GetEntries(out Keys: TLandrixXmlXPathItems; out Values: TArrayMembers);
var
  E: TMapEntries;
  I, N: Integer;
begin
  Keys := nil;
  Values := nil;
  if FRoot = nil then
    E := FFlat
  else
  begin
    E := nil;
    SetLength(E, FCount);
    N := 0;
    HamtCollect(HamtOf(FRoot), E, N);
    SortByOrdinal(E, N);
  end;
  SetLength(Keys, FCount);
  SetLength(Values, FCount);
  for I := 0 to FCount - 1 do
  begin
    Keys[I] := E[I].Key;
    Values[I] := E[I].Value;
  end;
end;

{ --- map builder ------------------------------------------------------------ }

constructor TMapBuilder.Create(Evaluator: TLandrixXmlXPathEvaluator);
begin
  inherited Create;
  FEvaluator := Evaluator;
end;

{ the entry of the key (-1 for none) through the open addressing table
  (index + 1, 0 for a free slot) }
function TMapBuilder.Find(KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal): Integer;
var
  Mask, Slot: Integer;
begin
  Result := -1;
  if FTable = nil then
  begin
    Result := FlatFind(FEntries, FCount, KeyClass, Form, Hash);
    Exit;
  end;
  Mask := Integer(Length(FTable)) - 1;
  Slot := Integer(Hash and Cardinal(Mask));
  while FTable[Slot] <> 0 do
  begin
    if SameEntryKey(FEntries[FTable[Slot] - 1], KeyClass, Form, Hash) then
    begin
      Result := FTable[Slot] - 1;
      Exit;
    end;
    Slot := (Slot + 1) and Mask;
  end;
end;

function TMapBuilder.Add(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
  Replace: Boolean): Boolean;
var
  E: TMapEntry;
  I, Size, Mask, Slot: Integer;
begin
  MakeEntry(E, Key, Value, FCount);
  I := Find(E.KeyClass, E.Form, E.Hash);
  if I >= 0 then
  begin
    Result := False;
    if Replace then
    begin
      CountBinding(SequenceBinding(FEntries[I].Value), -1, FOwnerCount, FContextCount);
      DropUnbound(FOwner, FContextOwner, FOwnerCount, FContextCount);
      MergeOwners(Value, FEvaluator, FOwner, FContextOwner);
      CountBinding(SequenceBinding(Value), 1, FOwnerCount, FContextCount);
      E.Ordinal := FEntries[I].Ordinal;
      FEntries[I] := E;
    end;
    Exit;
  end;
  MergeOwners(Value, FEvaluator, FOwner, FContextOwner);
  CountBinding(SequenceBinding(Value), 1, FOwnerCount, FContextCount);
  if FCount = Length(FEntries) then
    SetLength(FEntries, 2 * FCount + 4);
  FEntries[FCount] := E;
  Inc(FCount);
  Result := True;
  { a table once the entries are more than a flat map holds, kept at
    most half full }
  if (FCount > MapFlatMax) and (2 * FCount > Length(FTable)) then
  begin
    Size := 64;
    while Size < 4 * FCount do
      Size := Size * 2;
    FTable := nil;
    SetLength(FTable, Size);
    Mask := Size - 1;
    for I := 0 to FCount - 1 do
    begin
      Slot := Integer(FEntries[I].Hash and Cardinal(Mask));
      while FTable[Slot] <> 0 do
        Slot := (Slot + 1) and Mask;
      FTable[Slot] := I + 1;
    end;
  end
  else if FTable <> nil then
  begin
    Mask := Integer(Length(FTable)) - 1;
    Slot := Integer(E.Hash and Cardinal(Mask));
    while FTable[Slot] <> 0 do
      Slot := (Slot + 1) and Mask;
    FTable[Slot] := FCount;
  end;
end;

function TMapBuilder.Get(const Key: TLandrixXmlXPathItem; out Value: TLandrixXmlXPathSequence): Boolean;
var
  C: AnsiChar;
  F: TLandrixXmlUtf8;
  I: Integer;
begin
  KeyForm(Key, C, F);
  I := Find(C, F, FormHash(C, F));
  Result := I >= 0;
  if Result then
    Value := FEntries[I].Value
  else
    Value := LandrixXmlXPathEmpty;
end;

function TMapBuilder.Freeze: TLandrixXmlXPathItem;
var
  M: TMapValue;
  Item: TLandrixXmlXPathItem;
begin
  M := TMapValue.Create;
  Item := MapItemOf(M);
  M.FCount := FCount;
  M.FNextOrdinal := FCount;
  M.FOwner := FOwner;
  M.FContextOwner := FContextOwner;
  M.FOwnerCount := FOwnerCount;
  M.FContextCount := FContextCount;
  if FCount <= MapFlatMax then
  begin
    SetLength(FEntries, FCount);
    M.FFlat := FEntries;
  end
  else
    M.FRoot := HamtFromEntries(FEntries, FCount);
  FEntries := nil;
  FTable := nil;
  FCount := 0;
  FOwner := nil;
  FContextOwner := nil;
  FOwnerCount := 0;
  FContextCount := 0;
  Result := Item;
end;

{ --- the vector of a large array -------------------------------------------- }

function VecOf(const V: ILandrixXmlXPathValue): TVecNode;
begin
  Result := TVecNode(V.Instance);
end;

{ the first member of the tail of a vector of Size members }
function VecTailOffset(Size: Integer): Integer;
begin
  if Size < 32 then
    Result := 0
  else
    Result := ((Size - 1) shr 5) shl 5;
end;

{ a copy of N (freed on an error, as HamtCopy) }
function VecCopy(N: TVecNode): TVecNode;
begin
  Result := TVecNode.Create;
  try
    Result.Children := Copy(N.Children, 0, Length(N.Children));
    Result.Members := Copy(N.Members, 0, Length(N.Members));
  except
    Result.Free;
    raise;
  end;
  CountCopies(Integer(Length(N.Children)) + Integer(Length(N.Members)));
end;

{ the member I of the trie (I before the tail) }
function VecGet(Root: TVecNode; Shift, I: Integer): TLandrixXmlXPathSequence;
var
  N: TVecNode;
  Level: Integer;
begin
  N := Root;
  Level := Shift;
  while Level > 0 do
  begin
    N := TVecNode(N.Children[(I shr Level) and 31].Instance);
    Dec(Level, 5);
  end;
  Result := N.Members[I and 31];
end;

{ the path from Level down to the leaf Leaf }
function VecPath(Level: Integer; Leaf: TVecNode): TVecNode;
var
  Sub: ILandrixXmlXPathValue;
begin
  if Level = 0 then
  begin
    Result := Leaf;
    Exit;
  end;
  Sub := VecPath(Level - 5, Leaf);
  Result := TVecNode.Create;
  try
    SetLength(Result.Children, 1);
  except
    Result.Free;
    raise;
  end;
  Result.Children[0] := Sub;
end;

{ Parent (on Level) with the full leaf Leaf added as the last leaf of a
  vector of Size members (its tail the leaf) }
function VecPushLeaf(Size, Level: Integer; Parent, Leaf: TVecNode): TVecNode;
var
  Sub: Integer;
  Insert: ILandrixXmlXPathValue;
begin
  Sub := ((Size - 1) shr Level) and 31;
  if Level = 5 then
    Insert := Leaf
  else if Sub < Integer(Length(Parent.Children)) then
    Insert := VecPushLeaf(Size, Level - 5, TVecNode(Parent.Children[Sub].Instance), Leaf)
  else
    Insert := VecPath(Level - 5, Leaf);
  Result := VecCopy(Parent);
  try
    if Sub >= Integer(Length(Result.Children)) then
      SetLength(Result.Children, Sub + 1);
  except
    Result.Free;
    raise;
  end;
  Result.Children[Sub] := Insert;
end;

{ the trie with member I (before the tail) replaced }
function VecAssoc(Level: Integer; N: TVecNode; I: Integer; const M: TLandrixXmlXPathSequence): TVecNode;
var
  Sub: Integer;
  Child: ILandrixXmlXPathValue;
begin
  if Level = 0 then
  begin
    Result := VecCopy(N);
    Result.Members[I and 31] := M;
    Exit;
  end;
  Sub := (I shr Level) and 31;
  Child := VecAssoc(Level - 5, TVecNode(N.Children[Sub].Instance), I, M);
  Result := VecCopy(N);
  Result.Children[Sub] := Child;
end;

{ the members of a large array, Count from its Offset on (shared) }
procedure VecMembers(A: TArrayValue; var Output: TArrayMembers);
var
  I, U, TailOff: Integer;
  Root: TVecNode;
begin
  TailOff := VecTailOffset(A.FSize);
  Root := VecOf(A.FRoot);
  for I := 0 to A.FCount - 1 do
  begin
    U := A.FOffset + I;
    if U >= TailOff then
      Output[I] := A.FTail[U - TailOff]
    else
      Output[I] := VecGet(Root, A.FShift, U);
  end;
end;

{ A gets the vector of the members M[0 .. Count - 1] (more than 32),
  every node made once }
procedure VecBuild(A: TArrayValue; const M: TArrayMembers; Count: Integer);
var
  TailOff, Leaves, I, K, Groups: Integer;
  Level, Parents: TValueRefs;
  N: TVecNode;
begin
  TailOff := VecTailOffset(Count);
  A.FTail := Copy(M, TailOff, Count - TailOff);
  A.FSize := Count;
  A.FOffset := 0;
  A.FCount := Count;
  A.FShift := 5;
  Leaves := TailOff div 32;
  Level := nil;
  SetLength(Level, Leaves);
  for I := 0 to Leaves - 1 do
  begin
    N := TVecNode.Create;
    Level[I] := N;
    N.Members := Copy(M, 32 * I, 32);
  end;
  if Leaves = 0 then
  begin
    N := TVecNode.Create;
    A.FRoot := N;
    Exit;
  end;
  while True do
  begin
    Groups := (Integer(Length(Level)) + 31) div 32;
    Parents := nil;
    SetLength(Parents, Groups);
    for I := 0 to Groups - 1 do
    begin
      N := TVecNode.Create;
      Parents[I] := N;
      K := Integer(Length(Level)) - 32 * I;
      if K > 32 then
        K := 32;
      N.Children := Copy(Level, 32 * I, K);
    end;
    if Groups = 1 then
    begin
      A.FRoot := Parents[0];
      Exit;
    end;
    Level := Parents;
    Inc(A.FShift, 5);
  end;
end;

{ --- arrays ------------------------------------------------------------------ }

class function TArrayValue.Empty: TLandrixXmlXPathItem;
begin
  Result := ArrayItemOf(TArrayValue.Create);
end;

function TArrayValue.IsFlat: Boolean;
begin
  Result := FRoot = nil;
end;

{ the member Index (in range), sharing its items }
function ArrayMember(A: TArrayValue; Index: Integer): TLandrixXmlXPathSequence;
var
  First, U, TailOff: Integer;
begin
  if A.FRoot = nil then
  begin
    if Index = 0 then
      First := 0
    else
      First := A.FEnds[Index - 1];
    Result.Count := A.FEnds[Index] - First;
    Result.Items := Copy(A.FItems, First, Result.Count);
    Exit;
  end;
  U := A.FOffset + Index;
  TailOff := VecTailOffset(A.FSize);
  if U >= TailOff then
    Result := A.FTail[U - TailOff]
  else
    Result := VecGet(VecOf(A.FRoot), A.FShift, U);
end;

{ all members of A (shared) }
procedure ArrayMembersOf(A: TArrayValue; out M: TArrayMembers);
var
  I: Integer;
begin
  M := nil;
  SetLength(M, A.FCount);
  if A.FRoot = nil then
  begin
    for I := 0 to A.FCount - 1 do
      M[I] := ArrayMember(A, I);
  end
  else
    VecMembers(A, M);
end;

{ An array of the members M[0 .. Count - 1] (their items owned: no
  other sequence shares them), flat or a vector }
function ArrayOfMembers(const M: TArrayMembers; Count: Integer; const Owner, ContextOwner: IInterface):
  TLandrixXmlXPathItem;
var
  A: TArrayValue;
  Item: TLandrixXmlXPathItem;
  I, J, N: Integer;
begin
  A := TArrayValue.Create;
  Item := ArrayItemOf(A);
  A.FOwner := Owner;
  A.FContextOwner := ContextOwner;
  if (Owner <> nil) or (ContextOwner <> nil) then
  begin
    for I := 0 to Count - 1 do
      CountBinding(SequenceBinding(M[I]), 1, A.FOwnerCount, A.FContextCount);
    DropUnbound(A.FOwner, A.FContextOwner, A.FOwnerCount, A.FContextCount);
  end;
  CountCopies(Count);
  if Count <= ArrayFlatMax then
  begin
    A.FCount := Count;
    SetLength(A.FEnds, Count);
    N := 0;
    for I := 0 to Count - 1 do
      Inc(N, M[I].Count);
    SetLength(A.FItems, N);
    N := 0;
    for I := 0 to Count - 1 do
    begin
      for J := 0 to M[I].Count - 1 do
        A.FItems[N + J] := M[I].Items[J];
      Inc(N, M[I].Count);
      A.FEnds[I] := N;
    end;
  end
  else
    VecBuild(A, M, Count);
  Result := Item;
end;

class function TArrayValue.Make(const Members: array of TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
var
  M: TArrayMembers;
  Owner, ContextOwner: IInterface;
  I: Integer;
begin
  M := nil;
  Owner := nil;
  ContextOwner := nil;
  SetLength(M, Length(Members));
  for I := 0 to Integer(Length(Members)) - 1 do
  begin
    MergeOwners(Members[I], Evaluator, Owner, ContextOwner);
    M[I] := OwnSequence(Members[I]);
  end;
  Result := ArrayOfMembers(M, Integer(Length(M)), Owner, ContextOwner);
end;

procedure CheckArrayIndex(A: TArrayValue; Index, Limit: Integer);
begin
  if (Index < 0) or (Index >= Limit) then
    Fail('FOAY0001', 'array index ' + IntToStr(Int64(Index) + 1) + ' out of bounds (1 to ' + IntToStr(A.FCount) +
      ')');
end;

function TArrayValue.Get(Index: Integer): TLandrixXmlXPathSequence;
begin
  CheckArrayIndex(Self, Index, FCount);
  { a member of a flat array is a copy already }
  if FRoot = nil then
    Result := ArrayMember(Self, Index)
  else
    Result := OwnSequence(ArrayMember(Self, Index));
end;

{ a large array sharing the vector of A, its fields copied }
function ArrayLike(A: TArrayValue; out Item: TLandrixXmlXPathItem): TArrayValue;
begin
  Result := TArrayValue.Create;
  Item := ArrayItemOf(Result);
  Result.FRoot := A.FRoot;
  Result.FShift := A.FShift;
  Result.FTail := A.FTail;
  Result.FSize := A.FSize;
  Result.FOffset := A.FOffset;
  Result.FCount := A.FCount;
  Result.FOwner := A.FOwner;
  Result.FContextOwner := A.FContextOwner;
  Result.FOwnerCount := A.FOwnerCount;
  Result.FContextCount := A.FContextCount;
end;

{ the vector of R with its member U (a member of the vector) replaced }
procedure VecPut(R: TArrayValue; U: Integer; const M: TLandrixXmlXPathSequence);
var
  TailOff: Integer;
  Root: ILandrixXmlXPathValue;
begin
  TailOff := VecTailOffset(R.FSize);
  if U >= TailOff then
  begin
    R.FTail := Copy(R.FTail, 0, Length(R.FTail));
    CountCopies(Integer(Length(R.FTail)));
    R.FTail[U - TailOff] := M;
  end
  else
  begin
    Root := VecAssoc(R.FShift, VecOf(R.FRoot), U, M);
    R.FRoot := Root;
  end;
end;

{ the vector of R with M added at its end }
procedure VecPush(R: TArrayValue; const M: TLandrixXmlXPathSequence);
var
  TailLength: Integer;
  Leaf, Root: TVecNode;
  LeafRef, RootRef: ILandrixXmlXPathValue;
begin
  TailLength := R.FSize - VecTailOffset(R.FSize);
  if TailLength < 32 then
  begin
    R.FTail := Copy(R.FTail, 0, TailLength);
    CountCopies(TailLength);
    SetLength(R.FTail, TailLength + 1);
    R.FTail[TailLength] := M;
  end
  else
  begin
    { the full tail becomes a leaf of the trie }
    LeafRef := TVecNode.Create;
    Leaf := TVecNode(LeafRef.Instance);
    Leaf.Members := R.FTail;
    if (R.FSize shr 5) > (1 shl R.FShift) then
    begin
      Root := TVecNode.Create;
      RootRef := Root;
      SetLength(Root.Children, 2);
      Root.Children[0] := R.FRoot;
      Root.Children[1] := VecPath(R.FShift, Leaf);
      Inc(R.FShift, 5);
    end
    else
      RootRef := VecPushLeaf(R.FSize, R.FShift, VecOf(R.FRoot), Leaf);
    R.FRoot := RootRef;
    R.FTail := nil;
    SetLength(R.FTail, 1);
    R.FTail[0] := M;
  end;
  Inc(R.FSize);
end;

{ A with the member M (owned) added at its end, Owner and ContextOwner
  the owners of the result }
function ArrayAppend(A: TArrayValue; const M: TLandrixXmlXPathSequence; const Owner, ContextOwner: IInterface):
  TLandrixXmlXPathItem;
var
  R: TArrayValue;
  Item: TLandrixXmlXPathItem;
  Members: TArrayMembers;
begin
  if A.FRoot = nil then
  begin
    ArrayMembersOf(A, Members);
    SetLength(Members, A.FCount + 1);
    Members[A.FCount] := M;
    Result := ArrayOfMembers(Members, A.FCount + 1, Owner, ContextOwner);
    Exit;
  end;
  R := ArrayLike(A, Item);
  R.FOwner := Owner;
  R.FContextOwner := ContextOwner;
  CountBinding(SequenceBinding(M), 1, R.FOwnerCount, R.FContextCount);
  if A.FOffset + A.FCount = A.FSize then
    VecPush(R, M)
  else
    { a view that ends before its vector: the member after it replaced }
    VecPut(R, A.FOffset + A.FCount, M);
  Inc(R.FCount);
  Result := Item;
end;

function TArrayValue.Append(const Member: TLandrixXmlXPathSequence; Evaluator: TLandrixXmlXPathEvaluator):
  TLandrixXmlXPathItem;
var
  Owner, ContextOwner: IInterface;
begin
  Owner := FOwner;
  ContextOwner := FContextOwner;
  MergeOwners(Member, Evaluator, Owner, ContextOwner);
  Result := ArrayAppend(Self, OwnSequence(Member), Owner, ContextOwner);
end;

function TArrayValue.Put(Index: Integer; const Member: TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
var
  R: TArrayValue;
  Item: TLandrixXmlXPathItem;
  M: TArrayMembers;
  Owner, ContextOwner: IInterface;
  OwnerCount, ContextCount: Integer;
begin
  CheckArrayIndex(Self, Index, FCount);
  { the owners without the member replaced, then with the new one }
  Owner := FOwner;
  ContextOwner := FContextOwner;
  OwnerCount := FOwnerCount;
  ContextCount := FContextCount;
  if (Owner <> nil) or (ContextOwner <> nil) then
  begin
    CountBinding(SequenceBinding(ArrayMember(Self, Index)), -1, OwnerCount, ContextCount);
    DropUnbound(Owner, ContextOwner, OwnerCount, ContextCount);
  end;
  MergeOwners(Member, Evaluator, Owner, ContextOwner);
  CountBinding(SequenceBinding(Member), 1, OwnerCount, ContextCount);
  if FRoot = nil then
  begin
    ArrayMembersOf(Self, M);
    M[Index] := OwnSequence(Member);
    Result := ArrayOfMembers(M, FCount, Owner, ContextOwner);
    Exit;
  end;
  R := ArrayLike(Self, Item);
  R.FOwner := Owner;
  R.FContextOwner := ContextOwner;
  R.FOwnerCount := OwnerCount;
  R.FContextCount := ContextCount;
  VecPut(R, FOffset + Index, OwnSequence(Member));
  Result := Item;
end;

function TArrayValue.SubArray(Start, Count: Integer): TLandrixXmlXPathItem;
var
  R: TArrayValue;
  Item: TLandrixXmlXPathItem;
  M: TArrayMembers;
  I: Integer;
begin
  if (Start < 0) or (Start > FCount) then
    Fail('FOAY0001', 'array index ' + IntToStr(Int64(Start) + 1) + ' out of bounds (1 to ' +
      IntToStr(Int64(FCount) + 1) + ')');
  if Count < 0 then
    Fail('FOAY0002', 'negative array length ' + IntToStr(Count));
  if Count > FCount - Start then
    Fail('FOAY0001', 'array index ' + IntToStr(Int64(Start) + Count) + ' out of bounds (1 to ' + IntToStr(FCount) +
      ')');
  { a small part, or one of less than a quarter of the vector, is copied;
    otherwise the vector is shared }
  if (FRoot = nil) or (Count <= ArrayFlatMax) or (Int64(4) * Count < FSize) then
  begin
    M := nil;
    SetLength(M, Count);
    for I := 0 to Count - 1 do
      M[I] := ArrayMember(Self, Start + I);
    Result := ArrayOfMembers(M, Count, FOwner, FContextOwner);
    Exit;
  end;
  R := ArrayLike(Self, Item);
  R.FOffset := FOffset + Start;
  R.FCount := Count;
  { the owners of the members in the view only (counted for a bound
    array) }
  if (FOwner <> nil) or (FContextOwner <> nil) then
  begin
    R.FOwnerCount := 0;
    R.FContextCount := 0;
    for I := 0 to Count - 1 do
      CountBinding(SequenceBinding(ArrayMember(Self, Start + I)), 1, R.FOwnerCount, R.FContextCount);
    DropUnbound(R.FOwner, R.FContextOwner, R.FOwnerCount, R.FContextCount);
  end;
  Result := Item;
end;

function TArrayValue.InsertBefore(Index: Integer; const Member: TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
var
  M: TArrayMembers;
  Owner, ContextOwner: IInterface;
  I: Integer;
begin
  CheckArrayIndex(Self, Index, FCount + 1);
  if Index = FCount then
  begin
    Result := Append(Member, Evaluator);
    Exit;
  end;
  Owner := FOwner;
  ContextOwner := FContextOwner;
  MergeOwners(Member, Evaluator, Owner, ContextOwner);
  ArrayMembersOf(Self, M);
  SetLength(M, FCount + 1);
  for I := FCount downto Index + 1 do
    M[I] := M[I - 1];
  M[Index] := OwnSequence(Member);
  Result := ArrayOfMembers(M, FCount + 1, Owner, ContextOwner);
end;

function TArrayValue.Remove(Index: Integer): TLandrixXmlXPathItem;
var
  M: TArrayMembers;
  I: Integer;
begin
  CheckArrayIndex(Self, Index, FCount);
  if Index = FCount - 1 then
    Result := SubArray(0, FCount - 1)
  else if Index = 0 then
    Result := SubArray(1, FCount - 1)
  else
  begin
    ArrayMembersOf(Self, M);
    for I := Index to FCount - 2 do
      M[I] := M[I + 1];
    Result := ArrayOfMembers(M, FCount - 1, FOwner, FContextOwner);
  end;
end;

function TArrayValue.Join(const Other: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
var
  B: TArrayValue;
  M, N: TArrayMembers;
  Owner, ContextOwner: IInterface;
  I: Integer;
  Item: TLandrixXmlXPathItem;
begin
  if Other.Kind <> xikArray then
    Fail('XPTY0004', 'only an array can be joined to an array, not ' + KindName(Other.Kind));
  B := ItemArray(Other);
  { an empty array adds no owner }
  if B.FCount = 0 then
  begin
    Result := ArrayItemOf(Self);
    Exit;
  end;
  if FCount = 0 then
  begin
    Result := Other;
    Exit;
  end;
  Owner := FOwner;
  ContextOwner := FContextOwner;
  MergeOwner(Owner, ContextOwner, B.FOwner, B.FContextOwner);
  { a large array gets the few members of the other one appended }
  if (FRoot <> nil) and (FOffset + FCount = FSize) and (B.FCount < FCount) then
  begin
    Item := ArrayItemOf(Self);
    ArrayMembersOf(B, N);
    for I := 0 to B.FCount - 1 do
      Item := ArrayAppend(ItemArray(Item), N[I], Owner, ContextOwner);
    Result := Item;
    Exit;
  end;
  ArrayMembersOf(Self, M);
  ArrayMembersOf(B, N);
  SetLength(M, FCount + B.FCount);
  for I := 0 to B.FCount - 1 do
    M[FCount + I] := N[I];
  Result := ArrayOfMembers(M, FCount + B.FCount, Owner, ContextOwner);
end;

{ --- array builder -------------------------------------------------------- }

constructor TArrayBuilder.Create(Evaluator: TLandrixXmlXPathEvaluator);
begin
  inherited Create;
  FEvaluator := Evaluator;
end;

procedure TArrayBuilder.Add(const Member: TLandrixXmlXPathSequence);
begin
  MergeOwners(Member, FEvaluator, FOwner, FContextOwner);
  if FCount = Length(FMembers) then
    SetLength(FMembers, 2 * FCount + 4);
  FMembers[FCount] := OwnSequence(Member);
  Inc(FCount);
end;

function TArrayBuilder.Freeze: TLandrixXmlXPathItem;
begin
  Result := ArrayOfMembers(FMembers, FCount, FOwner, FContextOwner);
  FMembers := nil;
  FCount := 0;
  FOwner := nil;
  FContextOwner := nil;
end;

{ --- the evaluator and maps and arrays ---------------------------------------- }

procedure TLandrixXmlXPathEvaluator.CheckContainer(const Item: TLandrixXmlXPathItem);
var
  Owner, ContextOwner: IInterface;
  What: string;
begin
  if Item.Kind = xikMap then
  begin
    Owner := ItemMap(Item).FOwner;
    ContextOwner := ItemMap(Item).FContextOwner;
    What := 'map';
  end
  else if Item.Kind = xikArray then
  begin
    Owner := ItemArray(Item).FOwner;
    ContextOwner := ItemArray(Item).FContextOwner;
    What := 'array';
  end
  else
    Exit;
  if (Owner <> nil) and (Owner <> FIdentity) then
    Fail('FOER0000', 'the ' + What + ' holds nodes or function items of another evaluator and cannot be ' +
      'read in this one');
  if (ContextOwner <> nil) and (ContextOwner <> FContextIdentity) then
    Fail('FOER0000', 'the ' + What + ' holds nodes or function items of a dynamic context or tree of the ' +
      'evaluator that has changed since');
end;

type
  { an array being flattened: the member being read and the next item }
  TFlattenFrame = record
    A: TArrayValue;
    Index: Integer;
    Member: TLandrixXmlXPathSequence;
    Next: Integer;
  end;

procedure TLandrixXmlXPathEvaluator.AppendFlattened(var Output: TLandrixXmlXPathSequence;
  const Item: TLandrixXmlXPathItem);
var
  Stack: array of TFlattenFrame;
  Top: Integer;
  It: TLandrixXmlXPathItem;
begin
  if Item.Kind <> xikArray then
  begin
    LandrixXmlXPathAppend(Output, Item);
    Exit;
  end;
  { the outer array answers for the ones it holds (a bound one makes it
    bound) }
  CheckContainer(Item);
  Stack := nil;
  SetLength(Stack, 8);
  Top := 0;
  Stack[0].A := ItemArray(Item);
  Stack[0].Index := -1;
  Stack[0].Member := LandrixXmlXPathEmpty;
  Stack[0].Next := 0;
  while Top >= 0 do
    if Stack[Top].Next < Stack[Top].Member.Count then
    begin
      It := Stack[Top].Member.Items[Stack[Top].Next];
      Inc(Stack[Top].Next);
      if It.Kind = xikArray then
      begin
        Inc(Top);
        if Top = Length(Stack) then
          SetLength(Stack, 2 * Top);
        Stack[Top].A := ItemArray(It);
        Stack[Top].Index := -1;
        Stack[Top].Member := LandrixXmlXPathEmpty;
        Stack[Top].Next := 0;
      end
      else
        LandrixXmlXPathAppend(Output, It);
    end
    else
    begin
      Inc(Stack[Top].Index);
      if Stack[Top].Index >= Stack[Top].A.FCount then
      begin
        Stack[Top].Member := LandrixXmlXPathEmpty;
        Dec(Top);
      end
      else
      begin
        Stack[Top].Member := ArrayMember(Stack[Top].A, Stack[Top].Index);
        Stack[Top].Next := 0;
      end;
    end;
end;

function TLandrixXmlXPathEvaluator.FlattenArrays(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  I: Integer;
  HasArray: Boolean;
begin
  HasArray := False;
  for I := 0 to S.Count - 1 do
    if S.Items[I].Kind = xikArray then
    begin
      HasArray := True;
      Break;
    end;
  if not HasArray then
  begin
    Result := S;
    Exit;
  end;
  Result := LandrixXmlXPathEmpty;
  for I := 0 to S.Count - 1 do
    AppendFlattened(Result, S.Items[I]);
end;

{ A map called with a key: the value of the key (the argument atomized,
  one atomic value, compared as op:same-key, an untypedAtomic as it
  is), the empty sequence if there is none. An array called with a
  position: the member there (one atomic value, an untypedAtomic cast
  to xs:integer, an xs:integer from 1; FOAY0001 outside). }
function TLandrixXmlXPathEvaluator.CallContainer(const Item: TLandrixXmlXPathItem;
  const Args: array of TLandrixXmlXPathSequence; Compatible: Boolean): TLandrixXmlXPathSequence;
var
  A: TLandrixXmlXPathSequence;
  K: TLandrixXmlXPathItem;
  V: Int64;
  What: string;
begin
  if Item.Kind = xikMap then
    What := 'a map'
  else
    What := 'an array';
  if Length(Args) <> 1 then
    Fail('XPTY0004', What + ' is called with ' + IntToStr(Length(Args)) + ' arguments, it takes one');
  CheckContainer(Item);
  { XPath 1.0 compatibility mode: the first item of the argument, then
    atomized (an array there may still give more values), as Saxon }
  if Compatible and (Args[0].Count > 1) then
    A := Atomize(SingleSeq(Args[0].Items[0]))
  else
    A := Atomize(Args[0]);
  if A.Count <> 1 then
    Fail('XPTY0004', What + ' is called with ' + IntToStr(A.Count) + ' items, it takes one atomic value');
  if Item.Kind = xikMap then
  begin
    if not ItemMap(Item).Get(A.Items[0], Result) then
      Result := LandrixXmlXPathEmpty
    else
      Result := OwnSequence(Result);
    Exit;
  end;
  K := A.Items[0];
  if K.Kind = xikUntypedAtomic then
    K := CastTo(K, xikInteger, False);
  if BasicKind(K.Kind) <> xikInteger then
    Fail('XPTY0004', 'an array is called with ' + KindName(K.Kind) + ', it takes an xs:integer');
  if not LandrixXmlDecimalTryToInt64(ItemDecimal(K), V) or (V < 1) or (V > ItemArray(Item).FCount) then
    Fail('FOAY0001', 'array index ' + LandrixXmlUtf8ToString(LandrixXmlFormatDecimal(ItemDecimal(K))) +
      ' out of bounds (1 to ' + IntToStr(ItemArray(Item).FCount) + ')');
  Result := ItemArray(Item).Get(Integer(V) - 1);
end;

{ A map constructor: each key atomized to one atomic value (XPTY0004
  otherwise; in XPath 1.0 compatibility mode the first item of the
  key), the value as it is; a key twice is XQDY0137 (both
  compared as op:same-key). Built without copies. }
procedure TLandrixXmlXPathEvaluator.EvalMapConstructor(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  B: TMapBuilder;
  K, V: TLandrixXmlXPathSequence;
  I: Integer;
begin
  B := TMapBuilder.Create(Self);
  try
    I := 0;
    while I + 1 < Integer(Length(FNodes[Index].Children)) do
    begin
      K := Eval(FNodes[Index].Children[I], Context, Position, Size, ContextItem);
      { XPath 1.0 compatibility mode: the first item, then atomized (as a
        call of a map, CallContainer) }
      if Xp10 and (K.Count > 1) then
        K := SingleSeq(K.Items[0]);
      K := Atomize(K);
      if K.Count <> 1 then
        Fail('XPTY0004', 'a key of a map constructor must be one atomic value, not ' + IntToStr(K.Count) +
          ' items');
      V := Eval(FNodes[Index].Children[I + 1], Context, Position, Size, ContextItem);
      if not B.Add(K.Items[0], V, False) then
        Fail('XQDY0137', 'the key "' + LandrixXmlEscapeForMessage(StringOf(K.Items[0]), 60) + '" occurs twice in a map constructor');
      Inc(I, 2);
    end;
    Output := SingleSeq(B.Freeze);
  finally
    B.Free;
  end;
end;

{ [E, ...]: one member per expression; the curly array constructor: one
  member per item of its expression. Built without copies. }
procedure TLandrixXmlXPathEvaluator.EvalArrayConstructor(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  B: TArrayBuilder;
  S: TLandrixXmlXPathSequence;
  I: Integer;
begin
  B := TArrayBuilder.Create(Self);
  try
    if FNodes[Index].Op = 0 then
      for I := 0 to Integer(High(FNodes[Index].Children)) do
        B.Add(Eval(FNodes[Index].Children[I], Context, Position, Size, ContextItem))
    else if Integer(Length(FNodes[Index].Children)) > 0 then
    begin
      S := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
      for I := 0 to S.Count - 1 do
        B.Add(SingleSeq(S.Items[I]));
    end;
    Output := SingleSeq(B.Freeze);
  finally
    B.Free;
  end;
end;

{ E?K (XPath 3.1 section 3.11.3): for each item of E (a map or an array,
  XPTY0004 otherwise) the values of the keys, in order: of a map the
  value of each key (none for a missing key), of an array the member at
  each position (an xs:integer, an xs:untypedAtomic cast to one; XPTY0004
  for others, FOAY0001 outside), as a call of the map or array with the
  key; "*" all values of a map in its order, all members of an array.
  The key expression is evaluated once, in the focus of the lookup and
  only if E is not empty, and atomized. }
procedure TLandrixXmlXPathEvaluator.EvalLookup(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Base, Keys: TLandrixXmlXPathSequence;
  Item: TLandrixXmlXPathItem;
  MapKeys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  I, J: Integer;
begin
  Output := LandrixXmlXPathEmpty;
  Base := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  if Base.Count = 0 then
    Exit;
  Keys := LandrixXmlXPathEmpty;
  if FNodes[Index].Op = 0 then
    Keys := Atomize(Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem));
  for I := 0 to Base.Count - 1 do
  begin
    Item := Base.Items[I];
    if not (Item.Kind in [xikMap, xikArray]) then
      Fail('XPTY0004', 'the lookup operator "?" needs a map or an array, not ' + KindName(Item.Kind));
    CheckContainer(Item);
    if FNodes[Index].Op = 0 then
    begin
      for J := 0 to Keys.Count - 1 do
        AppendAll(Output, CallContainer(Item, [SingleSeq(Keys.Items[J])], Xp10));
    end
    else if Item.Kind = xikMap then
    begin
      ItemMap(Item).GetEntries(MapKeys, Values);
      for J := 0 to Integer(Length(Values)) - 1 do
        AppendAll(Output, Values[J]);
    end
    else
    begin
      ArrayMembersOf(ItemArray(Item), Values);
      for J := 0 to Integer(Length(Values)) - 1 do
        AppendAll(Output, Values[J]);
    end;
  end;
end;

type
  { a pair being compared by fn:deep-equal: sequences X and Y item by
    item; maps: Keys and Values (of one map, in its order) looked up in
    MapY; arrays: the members of ArrX and ArrY }
  TDeepEqualFrame = record
    X, Y: TLandrixXmlXPathSequence;
    MapY: TMapValue;
    Keys: TLandrixXmlXPathItems;
    Values: TArrayMembers;
    ArrX, ArrY: TArrayValue;
    Index: Integer;
  end;

{ --- checks of the storage, for the tests ---------------------------------- }

type
  { the failures of LandrixXmlXPathContainerSelfCheck }
  TSelfCheck = class
  public
    Failures: string;
    procedure Expect(Condition: Boolean; const Msg: string);
  end;

procedure TSelfCheck.Expect(Condition: Boolean; const Msg: string);
begin
  if not Condition then
    Failures := Failures + Msg + #10;
end;

{ the integer keys of a map in its order, joined with spaces }
function CheckKeys(const M: TLandrixXmlXPathItem): string;
var
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  I: Integer;
begin
  ItemMap(M).GetEntries(Keys, Values);
  Result := '';
  for I := 0 to Integer(Length(Keys)) - 1 do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + IntToStr(Keys[I].Bits);
  end;
end;

{ the integers 1 to N joined with spaces }
function CheckUpto(N: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to N do
  begin
    if I > 1 then
      Result := Result + ' ';
    Result := Result + IntToStr(I);
  end;
end;

{ the integer value of Key in M, -1 if it is absent }
function CheckValue(const M, Key: TLandrixXmlXPathItem): Int64;
var
  V: TLandrixXmlXPathSequence;
begin
  if ItemMap(M).Get(Key, V) and (V.Count = 1) then
    Result := V.Items[0].Bits
  else
    Result := -1;
end;

{ the first item of the member Index of A as an integer }
function CheckMember(const A: TLandrixXmlXPathItem; Index: Integer): Int64;
var
  V: TLandrixXmlXPathSequence;
begin
  V := ItemArray(A).Get(Index);
  if V.Count > 0 then
    Result := V.Items[0].Bits
  else
    Result := -1;
end;

{ the members of A, each in parentheses }
function CheckMembers(const A: TLandrixXmlXPathItem): string;
var
  I, J: Integer;
  V: TLandrixXmlXPathSequence;
begin
  Result := '';
  for I := 0 to ItemArray(A).Count - 1 do
  begin
    V := ItemArray(A).Get(I);
    Result := Result + '(';
    for J := 0 to V.Count - 1 do
    begin
      if J > 0 then
        Result := Result + ' ';
      Result := Result + IntToStr(V.Items[J].Bits);
    end;
    Result := Result + ')';
  end;
end;

function CheckMembersUpto(N: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to N do
    Result := Result + '(' + IntToStr(I) + ')';
end;

{ the XPath error code of Index on A, '' if it is in range }
function CheckGetError(const A: TLandrixXmlXPathItem; Index: Integer): string;
begin
  Result := '';
  try
    ItemArray(A).Get(Index);
  except
    on E: ELandrixXmlXPathError do
      Result := E.XPathCode;
  end;
end;

function CheckSubError(const A: TLandrixXmlXPathItem; Start, Count: Integer): string;
begin
  Result := '';
  try
    ItemArray(A).SubArray(Start, Count);
  except
    on E: ELandrixXmlXPathError do
      Result := E.XPathCode;
  end;
end;

function CheckOne(Value: Int64): TLandrixXmlXPathSequence;
begin
  Result := SingleSeq(IntegerItemOf(Value));
end;

procedure CheckMaps(C: TSelfCheck);
var
  M, Old, Small, R, Key: TLandrixXmlXPathItem;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  I, Size: Integer;
begin
  M := TMapValue.Empty;
  C.Expect((ItemMap(M).Count = 0) and ItemMap(M).IsFlat, 'map: the empty map');
  for I := 1 to 16 do
    M := ItemMap(M).Put(IntegerItemOf(I), CheckOne(Int64(10) * I), nil);
  C.Expect(ItemMap(M).IsFlat and (ItemMap(M).Count = 16), 'map: 16 entries are flat');
  C.Expect(CheckKeys(M) = CheckUpto(16), 'map: the order of the flat map');
  Small := M;
  M := ItemMap(M).Put(IntegerItemOf(17), CheckOne(170), nil);
  C.Expect(not ItemMap(M).IsFlat and (ItemMap(M).Count = 17), 'map: 17 entries are a trie');
  C.Expect(ItemMap(Small).IsFlat and (ItemMap(Small).Count = 16) and not ItemMap(Small).Contains(IntegerItemOf(17)),
    'map: the map before is unchanged');
  C.Expect(CheckKeys(M) = CheckUpto(17), 'map: the order of the trie');
  for I := 1 to 17 do
    C.Expect(CheckValue(M, IntegerItemOf(I)) = Int64(10) * I, 'map: the value of key ' + IntToStr(I));
  C.Expect(not ItemMap(M).Contains(IntegerItemOf(18)), 'map: no key 18');
  { replacing keeps the place; the key becomes the new one }
  Old := M;
  Key := IntegerItemOf(3);
  Key.Kind := xikLong;
  M := ItemMap(M).Put(Key, CheckOne(-3), nil);
  C.Expect(ItemMap(M).Count = 17, 'map: replaced, not added');
  C.Expect(CheckKeys(M) = CheckUpto(17), 'map: a replaced key keeps its place');
  C.Expect(CheckValue(M, IntegerItemOf(3)) = -3, 'map: the new value');
  C.Expect(CheckValue(Old, IntegerItemOf(3)) = 30, 'map: the map before keeps its value');
  ItemMap(M).GetEntries(Keys, Values);
  C.Expect(Keys[2].Kind = xikLong, 'map: the new key is kept');
  R := ItemMap(Small).Put(Key, CheckOne(-3), nil);
  C.Expect(CheckKeys(R) = CheckUpto(16), 'map: a replaced key keeps its place (flat)');
  { removed: flat again at 16, the order kept; put again: at the end }
  M := ItemMap(M).Remove(IntegerItemOf(5));
  C.Expect(ItemMap(M).IsFlat and (ItemMap(M).Count = 16), 'map: 16 entries after a removal are flat');
  C.Expect(CheckKeys(M) = '1 2 3 4 6 7 8 9 10 11 12 13 14 15 16 17', 'map: the order after a removal');
  C.Expect(CheckValue(M, IntegerItemOf(3)) = -3, 'map: the value after the switch');
  M := ItemMap(M).Put(IntegerItemOf(5), CheckOne(50), nil);
  C.Expect(not ItemMap(M).IsFlat, 'map: a trie again');
  C.Expect(CheckKeys(M) = '1 2 3 4 6 7 8 9 10 11 12 13 14 15 16 17 5', 'map: removed and put again: at the end');
  R := ItemMap(M).Remove(IntegerItemOf(99));
  C.Expect(R.Payload = M.Payload, 'map: removing a missing key gives the same map');
  R := ItemMap(Small).Remove(IntegerItemOf(1));
  R := ItemMap(R).Put(IntegerItemOf(1), CheckOne(1), nil);
  C.Expect(CheckKeys(R) = '2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 1', 'map: removed and put again (flat)');
  { from a trie of 200 down to the empty map }
  M := TMapValue.Empty;
  for I := 1 to 200 do
    M := ItemMap(M).Put(IntegerItemOf(I), CheckOne(I), nil);
  for I := 200 downto 1 do
  begin
    M := ItemMap(M).Remove(IntegerItemOf(I));
    Size := ItemMap(M).Count;
    C.Expect(Size = I - 1, 'map: the count after removing ' + IntToStr(I));
    if (Size = 16) or (Size = 17) or (Size = 100) then
      C.Expect(CheckKeys(M) = CheckUpto(Size), 'map: the keys after the removals to ' + IntToStr(Size));
    C.Expect(ItemMap(M).IsFlat = (Size <= 16), 'map: flat at ' + IntToStr(Size));
  end;
end;

procedure CheckLargeMap(C: TSelfCheck);
const
  N = 100000;
var
  M: TLandrixXmlXPathItem;
  Copied: Int64;
  I: Integer;
  Ok: Boolean;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
begin
  Copied := CopiedCount;
  M := TMapValue.Empty;
  for I := 0 to N - 1 do
    M := ItemMap(M).Put(IntegerItemOf(I), CheckOne(Int64(I) + 1), nil);
  Copied := CopiedCount - Copied;
  C.Expect(ItemMap(M).Count = N, 'large map: 100,000 keys by Put');
  C.Expect(Copied < Int64(N) * 200, 'large map: the copies of 100,000 Put: ' + IntToStr(Copied));
  Ok := True;
  for I := 0 to N - 1 do
    if CheckValue(M, IntegerItemOf(I)) <> Int64(I) + 1 then
      Ok := False;
  C.Expect(Ok, 'large map: every key');
  C.Expect(not ItemMap(M).Contains(IntegerItemOf(N)), 'large map: a missing key');
  ItemMap(M).GetEntries(Keys, Values);
  Ok := Length(Keys) = N;
  for I := 0 to Integer(Length(Keys)) - 1 do
    if Keys[I].Bits <> I then
      Ok := False;
  C.Expect(Ok, 'large map: the insertion order');
  { string keys }
  M := TMapValue.Empty;
  for I := 0 to 999 do
    M := ItemMap(M).Put(StringItem(xikString, 'k' + LandrixXmlStringToUtf8(IntToStr(I))), CheckOne(I), nil);
  C.Expect(ItemMap(M).Count = 1000, 'large map: 1,000 string keys');
  C.Expect(CheckValue(M, StringItem(xikUntypedAtomic, 'k517')) = 517, 'large map: a string key');
end;

procedure CheckMapBuilder(C: TSelfCheck);
var
  B: TMapBuilder;
  M: TLandrixXmlXPathItem;
  V: TLandrixXmlXPathSequence;
  I: Integer;
  Key: TLandrixXmlXPathItem;
begin
  B := TMapBuilder.Create(nil);
  try
    for I := 1 to 40 do
      C.Expect(B.Add(IntegerItemOf(I), CheckOne(I), False), 'builder: a new key ' + IntToStr(I));
    Key := IntegerItemOf(3);
    Key.Kind := xikShort;
    C.Expect(not B.Add(Key, CheckOne(-3), False), 'builder: a key that is there');
    C.Expect(B.Get(IntegerItemOf(3), V) and (V.Items[0].Bits = 3), 'builder: not replaced');
    C.Expect(not B.Add(IntegerItemOf(4), CheckOne(-4), True), 'builder: a key that is there, replaced');
    C.Expect(B.Get(IntegerItemOf(4), V) and (V.Items[0].Bits = -4), 'builder: replaced');
    C.Expect(B.Count = 40, 'builder: the count');
    M := B.Freeze;
    C.Expect(B.Count = 0, 'builder: empty after Freeze');
    C.Expect((ItemMap(M).Count = 40) and not ItemMap(M).IsFlat, 'builder: 40 entries are a trie');
    C.Expect(CheckKeys(M) = CheckUpto(40), 'builder: the order');
    C.Expect(CheckValue(M, IntegerItemOf(4)) = -4, 'builder: the replaced value');
    C.Expect(B.Add(IntegerItemOf(1), CheckOne(1), False), 'builder: used again');
    M := B.Freeze;
    C.Expect(ItemMap(M).IsFlat and (ItemMap(M).Count = 1), 'builder: a small map');
  finally
    B.Free;
  end;
end;

procedure CheckArrays(C: TSelfCheck);
var
  A, B, D, Flat: TLandrixXmlXPathItem;
  Two: TLandrixXmlXPathSequence;
  I: Integer;
begin
  Two := CheckOne(2);
  LandrixXmlXPathAppend(Two, IntegerItemOf(3));
  A := TArrayValue.Make([CheckOne(1), LandrixXmlXPathEmpty, Two], nil);
  C.Expect(CheckMembers(A) = '(1)()(2 3)', 'array: the members');
  C.Expect(CheckGetError(A, 3) = 'FOAY0001', 'array: past the end');
  C.Expect(CheckGetError(A, -1) = 'FOAY0001', 'array: before the start');
  { flat up to 32 members, a vector above }
  A := TArrayValue.Empty;
  for I := 1 to 32 do
    A := ItemArray(A).Append(CheckOne(I), nil);
  C.Expect(ItemArray(A).IsFlat, 'array: 32 members are flat');
  Flat := A;
  A := ItemArray(A).Append(CheckOne(33), nil);
  C.Expect(not ItemArray(A).IsFlat, 'array: 33 members are a vector');
  C.Expect(CheckMembers(A) = CheckMembersUpto(33), 'array: the members of the vector');
  C.Expect(CheckMembers(Flat) = CheckMembersUpto(32), 'array: the array before is unchanged');
  B := ItemArray(A).Put(0, Two, nil);
  C.Expect(Copy(CheckMembers(B), 1, 8) = '(2 3)(2)', 'array: Put on the vector');
  C.Expect(Copy(CheckMembers(A), 1, 6) = '(1)(2)', 'array: Put leaves the array before');
  B := ItemArray(A).InsertBefore(1, CheckOne(0), nil);
  C.Expect((Copy(CheckMembers(B), 1, 9) = '(1)(0)(2)') and (ItemArray(B).Count = 34), 'array: InsertBefore');
  B := ItemArray(A).InsertBefore(33, CheckOne(34), nil);
  C.Expect(CheckMembers(B) = CheckMembersUpto(34), 'array: InsertBefore at the end');
  B := ItemArray(A).Remove(32);
  C.Expect(CheckMembers(B) = CheckMembersUpto(32), 'array: Remove of the last member');
  B := ItemArray(A).Remove(1);
  C.Expect((Copy(CheckMembers(B), 1, 9) = '(1)(3)(4)') and (ItemArray(B).Count = 32), 'array: Remove in the middle');
  B := ItemArray(A).Join(TArrayValue.Make([CheckOne(34)], nil));
  C.Expect(CheckMembers(B) = CheckMembersUpto(34), 'array: Join of a small array');
  B := ItemArray(TArrayValue.Make([CheckOne(0)], nil)).Join(A);
  C.Expect(CheckMembers(B) = '(0)' + CheckMembersUpto(33), 'array: Join to a small array');
  B := ItemArray(A).Join(TArrayValue.Empty);
  C.Expect(B.Payload = A.Payload, 'array: Join of the empty array');
  { subarrays }
  A := TArrayValue.Empty;
  for I := 0 to 199 do
    A := ItemArray(A).Append(CheckOne(I), nil);
  B := ItemArray(A).SubArray(50, 100);
  C.Expect((ItemArray(B).Count = 100) and not ItemArray(B).IsFlat, 'subarray: a large part shares the vector');
  C.Expect((CheckMember(B, 0) = 50) and (CheckMember(B, 99) = 149), 'subarray: the members of the view');
  C.Expect(CheckGetError(B, 100) = 'FOAY0001', 'subarray: past the end of the view');
  D := ItemArray(B).Append(CheckOne(1000), nil);
  C.Expect(CheckMember(D, 100) = 1000, 'subarray: appended to the view');
  C.Expect(CheckMember(A, 150) = 150, 'subarray: the array under the view is unchanged');
  C.Expect(ItemArray(B).Count = 100, 'subarray: the view is unchanged');
  D := ItemArray(B).SubArray(10, 20);
  C.Expect(ItemArray(D).IsFlat and (CheckMember(D, 0) = 60), 'subarray: a small part of a view is copied');
  D := ItemArray(A).SubArray(0, 40);
  C.Expect((ItemArray(D).Count = 40) and (CheckMember(D, 39) = 39), 'subarray: a part of less than a quarter');
  D := ItemArray(A).SubArray(200, 0);
  C.Expect(ItemArray(D).Count = 0, 'subarray: an empty part at the end');
  C.Expect(CheckSubError(A, 201, 0) = 'FOAY0001', 'subarray: a start past the end');
  C.Expect(CheckSubError(A, 0, -1) = 'FOAY0002', 'subarray: a negative length');
  C.Expect(CheckSubError(A, 150, 51) = 'FOAY0001', 'subarray: a part past the end');
  D := ItemArray(B).Remove(0);
  C.Expect(CheckMember(D, 0) = 51, 'subarray: Remove of the first member of a view');
  D := ItemArray(B).Put(5, CheckOne(1005), nil);
  C.Expect((CheckMember(D, 5) = 1005) and (CheckMember(A, 55) = 55), 'subarray: Put on a view');
end;

procedure CheckLargeArray(C: TSelfCheck);
const
  N = 100000;
var
  A: TLandrixXmlXPathItem;
  B: TArrayBuilder;
  Copied: Int64;
  I: Integer;
  Ok: Boolean;
begin
  Copied := CopiedCount;
  A := TArrayValue.Empty;
  for I := 0 to N - 1 do
    A := ItemArray(A).Append(CheckOne(I), nil);
  Copied := CopiedCount - Copied;
  C.Expect(ItemArray(A).Count = N, 'large array: 100,000 members by Append');
  C.Expect(Copied < Int64(N) * 64, 'large array: the copies of 100,000 Append: ' + IntToStr(Copied));
  Ok := True;
  for I := 0 to N - 1 do
    if CheckMember(A, I) <> I then
      Ok := False;
  C.Expect(Ok, 'large array: every member');
  A := ItemArray(A).Put(54321, CheckOne(-1), nil);
  C.Expect((CheckMember(A, 54321) = -1) and (CheckMember(A, 54322) = 54322), 'large array: Put');
  B := TArrayBuilder.Create(nil);
  try
    for I := 0 to N - 1 do
      B.Add(CheckOne(I));
    A := B.Freeze;
  finally
    B.Free;
  end;
  C.Expect((ItemArray(A).Count = N) and (CheckMember(A, N - 1) = N - 1), 'large array: by the builder');
end;

{ an empty array bound to Owner and ContextOwner (as one holding nodes
  of an evaluator would be) }
function CheckBoundItem(const Owner, ContextOwner: IInterface): TLandrixXmlXPathItem;
var
  A: TArrayValue;
begin
  A := TArrayValue.Create;
  Result := ArrayItemOf(A);
  A.FOwner := Owner;
  A.FContextOwner := ContextOwner;
end;

function CheckBound(const Item: TLandrixXmlXPathItem): Boolean;
begin
  if Item.Kind = xikMap then
    Result := (ItemMap(Item).FOwner <> nil) or (ItemMap(Item).FContextOwner <> nil)
  else
    Result := (ItemArray(Item).FOwner <> nil) or (ItemArray(Item).FContextOwner <> nil);
end;

{ the owners follow the entries and members that are there }
procedure CheckOwners(C: TSelfCheck);
var
  Owner, Other: IInterface;
  Bound, OtherBound, M, A, B: TLandrixXmlXPathItem;
  I: Integer;
begin
  Owner := TInterfacedObject.Create;
  Other := TInterfacedObject.Create;
  Bound := CheckBoundItem(Owner, Owner);
  OtherBound := CheckBoundItem(Other, nil);
  M := TMapValue.Empty;
  M := ItemMap(M).Put(IntegerItemOf(1), SingleSeq(Bound), nil);
  M := ItemMap(M).Put(IntegerItemOf(2), CheckOne(2), nil);
  C.Expect(CheckBound(M), 'owners: a map with a bound value');
  C.Expect(not CheckBound(ItemMap(M).Remove(IntegerItemOf(1))), 'owners: the bound value removed');
  C.Expect(CheckBound(ItemMap(M).Remove(IntegerItemOf(2))), 'owners: another value removed');
  C.Expect(not CheckBound(ItemMap(M).Put(IntegerItemOf(1), CheckOne(1), nil)), 'owners: the bound value replaced');
  C.Expect(ItemMap(ItemMap(M).Put(IntegerItemOf(1), SingleSeq(OtherBound), nil)).FOwner = Other,
    'owners: the bound value replaced by one of another owner');
  { the trie }
  for I := 3 to 40 do
    M := ItemMap(M).Put(IntegerItemOf(I), CheckOne(I), nil);
  C.Expect(CheckBound(M) and not CheckBound(ItemMap(M).Remove(IntegerItemOf(1))),
    'owners: the bound value removed from a trie');
  { arrays: flat, vector, views }
  A := TArrayValue.Make([SingleSeq(Bound), CheckOne(2)], nil);
  C.Expect(CheckBound(A) and not CheckBound(ItemArray(A).Remove(0)), 'owners: the bound member removed');
  C.Expect(not CheckBound(ItemArray(A).SubArray(1, 1)), 'owners: a part without the bound member');
  C.Expect(not CheckBound(ItemArray(A).Put(0, CheckOne(1), nil)), 'owners: the bound member replaced');
  A := TArrayValue.Empty;
  A := ItemArray(A).Append(SingleSeq(Bound), nil);
  for I := 1 to 199 do
    A := ItemArray(A).Append(CheckOne(I), nil);
  C.Expect(CheckBound(A) and not ItemArray(A).IsFlat, 'owners: a bound vector');
  B := ItemArray(A).SubArray(1, 150);
  C.Expect(not ItemArray(B).IsFlat and not CheckBound(B), 'owners: a view without the bound member');
  C.Expect(CheckBound(ItemArray(A).SubArray(0, 150)), 'owners: a view with the bound member');
  C.Expect(not CheckBound(ItemArray(A).Put(0, CheckOne(0), nil)), 'owners: the bound member of a vector replaced');
  C.Expect(CheckBound(ItemArray(B).Append(SingleSeq(Bound), nil)), 'owners: a bound member appended to a view');
  { an empty array of another owner adds none }
  B := ItemArray(A).Join(CheckBoundItem(Other, Other));
  C.Expect(B.Payload = A.Payload, 'owners: an empty array of another owner joined');
  C.Expect(CheckSubError(A, 1, MaxInt) = 'FOAY0001', 'subarray: a length past the end (overflow)');
  C.Expect(CheckSubError(A, MaxInt, 1) = 'FOAY0001', 'subarray: a start past the end (overflow)');
end;

function LandrixXmlXPathContainerSelfCheck: string;
var
  C: TSelfCheck;
begin
  C := TSelfCheck.Create;
  try
    CheckMaps(C);
    CheckLargeMap(C);
    CheckMapBuilder(C);
    CheckArrays(C);
    CheckLargeArray(C);
    CheckOwners(C);
    Result := C.Failures;
  finally
    C.Free;
  end;
end;
