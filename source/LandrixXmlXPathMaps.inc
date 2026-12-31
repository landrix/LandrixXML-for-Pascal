{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the maps and arrays of XPath 3.1 (their
  payloads, op:same-key and its hash, the release of nested values), the
  evaluator's reading of them (flattening, calls) and the functions of
  the map namespace. Included in the
  implementation section after the operations on atomic values. }

const
  { a map of up to this many entries is a flat array }
  MapFlatMax = 16;
  { an array of up to this many members with up to ArrayFlatItems items
    together is flat }
  ArrayFlatMax = 32;
  ArrayFlatItems = 64;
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
    { what Value is bound to (SequenceBinding), kept with it so that
      replacing or removing the entry does not read the value again }
    Binding: Integer;
  end;
  TMapEntries = array of TMapEntry;
  PMapEntry = ^TMapEntry;
  TArrayMembers = TLandrixXmlXPathSequences;
  { what members are bound to (SequenceBinding), one per member }
  TMemberBindings = array of Integer;
  { positions of members, numbered from 0 }
  TArrayPositions = array of Integer;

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
    { the insertion number of the next entry put at the end, and one
      above that of the next entry put in front }
    FNextOrdinal, FFirstOrdinal: Int64;
    { its keys are compared as XPath 4.0 does (KeyForm): the rules of the
      evaluation that put the first entry in; changed copies keep them }
    FRules40: Boolean;
    { a record of XPath 4.0: the number of its labeled record type
      (LandrixXmlXPathRecordType, TLandrixXmlXPathRecordDef.Number), 0 for
      other maps. A record has an entry for each field, in the order of
      the type; a changed copy has no label }
    FLabel: Int64;
    FOwner: IInterface;
    FContextOwner: IInterface;
    { the entries or members bound to FOwner, to FContextOwner }
    FOwnerCount, FContextCount: Integer;
    function Ordered: TMapEntries;
    function PutAt(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
      Evaluator: TLandrixXmlXPathEvaluator; Front: Boolean): TLandrixXmlXPathItem;
  public
    destructor Destroy; override;
    function Instance: TObject;
    { the empty map }
    class function Empty: TLandrixXmlXPathItem;
    property Count: Integer read FCount;
    { True while the map is a flat array }
    function IsFlat: Boolean;
    function Get(const Key: TLandrixXmlXPathItem; out Value: TLandrixXmlXPathSequence): Boolean;
    { Get with the class, form and hash of the key (KeyForm, FormHash) }
    function GetByForm(KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal;
      out Value: TLandrixXmlXPathSequence): Boolean;
    { the entry of the key (nil for none), valid while the map lives }
    function FindEntry(KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal): PMapEntry;
    function Contains(const Key: TLandrixXmlXPathItem): Boolean;
    { a new map with Key bound to Value }
    function Put(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
      Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
    { a new map with Key, which is not in this one, bound to Value as
      its first entry }
    function PutFront(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
      Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
    { a new map without Key (the same map if it has none) }
    function Remove(const Key: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
    { a map of the same entries without the label }
    function WithoutLabel: TLandrixXmlXPathItem;
    { the keys and values in insertion order }
    procedure GetEntries(out Keys: TLandrixXmlXPathItems; out Values: TArrayMembers);
    { the values in insertion order, that of the entry First (nil for
      none) before the others }
    procedure GetValues(First: PMapEntry; out Values: TArrayMembers);
    { the place of Entry in insertion order, from 0 }
    function PlaceOf(Entry: PMapEntry): Integer;
    property Owner: IInterface read FOwner;
    property ContextOwner: IInterface read FContextOwner;
  end;

  { The payload of an array (Kind xikArray). Up to ArrayFlatMax members
    with up to ArrayFlatItems items together it is flat: the items of all
    members in one array and the end of each member; otherwise a
    persistent vector (a trie of 32 ways with a tail of up to 32
    members) of which the array shows Count members from Offset on (a
    subarray shares the vector). The vector keeps what each member is
    bound to (SequenceBinding) with it and each of its nodes the counts
    of its bound members, so that a change or a part reads no member
    again. Members are numbered from 0 here. }
  TArrayValue = class(TInterfacedObject, ILandrixXmlXPathValue)
  private
    FCount: Integer;
    FItems: TLandrixXmlXPathItems;
    FEnds: array of Integer;
    FRoot: ILandrixXmlXPathValue;
    FShift: Integer;
    FTail: TArrayMembers;
    { what the members of the tail are bound to (nil: none is) }
    FTailBindings: TMemberBindings;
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
    { without the members at Indexes[0 .. Count - 1] (ascending, distinct,
      in range) }
    function RemoveAt(const Indexes: TArrayPositions; Count: Integer): TLandrixXmlXPathItem;
    { the members in the reverse order }
    function Reverse: TLandrixXmlXPathItem;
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
    { some entry has a value replaced by Add whose owners and binding are
      not read yet (its Binding is -1): read once, in Settle, so that a
      value replaced again is never read }
    FPending: Boolean;
    { the evaluator compares the keys as XPath 4.0 does (KeyForm) }
    FRules40: Boolean;
    { how often AddLast has moved an entry: their order is that of Ordinal }
    FMoves: Integer;
    function Find(KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal): Integer;
    procedure Settle(I: Integer);
  public
    constructor Create(Evaluator: TLandrixXmlXPathEvaluator);
    property Count: Integer read FCount;
    { adds an entry, True; if the key is there: False, and its value
      becomes Value if Replace (the entry keeps its place; replacing one
      key many times takes constant time each) }
    function Add(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence; Replace: Boolean): Boolean;
    { Add with Replace, but a replaced entry becomes the last one }
    procedure AddLast(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence);
    { adds an entry; if the key is there, its value becomes the old value
      followed by Value and its key becomes Key (the entry keeps its
      place); appending to one key many times takes linear time }
    procedure Combine(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence);
    function Get(const Key: TLandrixXmlXPathItem; out Value: TLandrixXmlXPathSequence): Boolean;
    function Freeze: TLandrixXmlXPathItem;
  end;

  { Builds an array without copies; Freeze gives the array and empties
    the builder. }
  TArrayBuilder = class
  private
    FEvaluator: TLandrixXmlXPathEvaluator;
    FMembers: TArrayMembers;
    { what each member is bound to, read once when it is added }
    FBindings: TMemberBindings;
    FCount: Integer;
    FOwner: IInterface;
    FContextOwner: IInterface;
    procedure Grow;
  public
    constructor Create(Evaluator: TLandrixXmlXPathEvaluator);
    property Count: Integer read FCount;
    procedure Add(const Member: TLandrixXmlXPathSequence);
    { a member of an array whose owners are Owner and ContextOwner, shared
      (its items are never appended to in place), bound as Binding says }
    procedure AddMember(const Member: TLandrixXmlXPathSequence; Binding: Integer; const Owner, ContextOwner: IInterface);
    { the member Index once more, its items shared, its owners and
      binding taken over (relies on members never being appended to in
      place: each is a copy of exact length, see ArrayOfBoundMembers) }
    procedure AddAgain(Index: Integer);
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

  { A node of the vector of an array: the members of a leaf and what
    they are bound to (nil: none is), the child nodes of an inner node;
    the members of its subtree bound to an owner, to a context owner }
  TVecNode = class(TInterfacedObject, ILandrixXmlXPathValue)
  public
    Children: TValueRefs;
    Members: TArrayMembers;
    Bindings: TMemberBindings;
    OwnerSum, ContextSum: Integer;
    function Instance: TObject;
  end;

  { The payload of a JNode (Kind xikJNode, XPath 4.0): a node of a tree
    of maps and arrays. It refers to its parent, never to its children,
    which are made anew each time an axis reaches them. }
  TJNodeValue = class(TInterfacedObject, ILandrixXmlXPathValue)
  private
    { nil for the root }
    FParent: ILandrixXmlXPathValue;
    { xikNone: none }
    FKey: TLandrixXmlXPathItem;
    FValue: TLandrixXmlXPathSequence;
    { the number of JNodes above it }
    FDepth: Integer;
    { the place among the children of the parent: the Ordinal of a map's
      entry, the position of a member or item }
    FPlace: Int64;
    { of the item axis, no child of its parent }
    FItemAxis: Boolean;
    { without a parent, and the copy of one that was no entry of a map (its
      key is a position) }
    FNoEntry: Boolean;
    { the entries of a large map in order, kept for the sibling axes }
    FEntries: TMapEntries;
    { the number of the tree in the evaluator }
    FTreeNumber: Int64;
    { always the evaluator that made it (the numbers are its own), and the
      dynamic context the value is bound to }
    FOwner: IInterface;
    FContextOwner: IInterface;
  public
    destructor Destroy; override;
    function Instance: TObject;
    property Value: TLandrixXmlXPathSequence read FValue;
  end;

  { the fields of a map, array or JNode moved out of one freed inside the
    release of another value (see TMapValue.Destroy) }
  TContainerFields = class
  public
    Entries: TMapEntries;
    Items: TLandrixXmlXPathItems;
    Tail: TArrayMembers;
    Root: ILandrixXmlXPathValue;
  end;

threadvar
  { the entries and members copied by changes of maps and arrays, the
    items of values copied or read (map entries, map:find) }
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

{ a chain of parents, or of JNodes in the values of others, as long as it
  is, is released without recursion too }
destructor TJNodeValue.Destroy;
var
  Fields: TContainerFields;
begin
  { FValue still holds the map with these values }
  FEntries := nil;
  if (FParent <> nil) or (FValue.Items <> nil) then
  begin
    if ReleaseBusy then
    begin
      Fields := TContainerFields.Create;
      EnqueueRelease(Fields);
      Fields.Items := FValue.Items;
      FValue.Items := nil;
      Fields.Root := FParent;
      FParent := nil;
    end
    else
    begin
      ReleaseBusy := True;
      try
        FValue.Items := nil;
        FParent := nil;
      finally
        EndRelease;
      end;
    end;
  end;
  inherited Destroy;
end;

function TJNodeValue.Instance: TObject;
begin
  Result := Self;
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

function ItemJNode(const Item: TLandrixXmlXPathItem): TJNodeValue;
begin
  Result := TJNodeValue(Item.Payload.Instance);
end;

function HasJNode(const S: TLandrixXmlXPathSequence): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to S.Count - 1 do
    if S.Items[I].Kind = xikJNode then
    begin
      Result := True;
      Break;
    end;
end;

{ the string value of a JNode whose value has Count items }
procedure FailJNodeString(Count: Integer);
begin
  Fail('XPTY0004', 'the value of a JNode has ' + IntToStr(Count) + ' items, its string value needs one at most');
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
  Owner and ContextOwner: nodes those of Evaluator, function items, maps,
  arrays and JNodes their own }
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
      xikJNode:
        MergeOwner(Owner, ContextOwner, ItemJNode(S.Items[I]).FOwner, ItemJNode(S.Items[I]).FContextOwner);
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
  CountCopies(S.Count);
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
      xikJNode:
        begin
          Owner := ItemJNode(S.Items[I]).FOwner;
          ContextOwner := ItemJNode(S.Items[I]).FContextOwner;
        end;
    end;
    if S.Items[I].Kind in LandrixXmlXPathFunctionItemKinds + [xikJNode] then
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
  { a binding read: counted as work }
  CountCopies(1);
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
  CountCopies(S.Count);
  Result.Items := Copy(S.Items, 0, S.Count);
  Result.Count := S.Count;
end;

{ S to be read or kept: its items shared if their array has no spare
  room (an append to S then makes a new array, and nothing changes the
  items of a sequence it did not make: see Combine), else a copy. The
  values of maps and the members of arrays have no spare room (Freeze,
  MakeEntryOf, ArrayOfBoundMembers), so reading one costs no copy. A
  sequence from outside the evaluator is copied where it comes in
  (BindValue, EvaluateInFocus, LandrixXmlXPathMakeMap,
  LandrixXmlXPathMakeArray), so the caller may change its own; a host
  function leaves its result as it is (TLandrixXmlXPathHostFunction). }
function SharedSequence(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
begin
  if Integer(Length(S.Items)) = S.Count then
    Result := S
  else
    Result := OwnSequence(S);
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
  the Gregorian types with time zones compare on the time line here).
  Rules40: fn:atomic-equal of XPath 4.0, where the two binary types are
  one class and a time is not taken modulo 24 hours. }
procedure KeyForm(const Key: TLandrixXmlXPathItem; Rules40: Boolean; out KeyClass: AnsiChar; out Form: TLandrixXmlUtf8);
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
          xikDateTime, xikDateTimeStamp: KeyClass := 'c';
          xikTime: KeyClass := 'e';
          xikGYearMonth: KeyClass := 'f';
          xikGYear: KeyClass := 'g';
          xikGMonthDay: KeyClass := 'h';
          xikGDay: KeyClass := 'i';
        else
          KeyClass := 'j';
        end;
        DT := ItemDateTime(Key);
        Kind := BasicKind(Key.Kind);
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
        Seconds := LocalSeconds(DT, Kind, False);
        if DT.HasTimeZone then
          Seconds := LandrixXmlDecimalSubtract(Seconds, LandrixXmlDecimalFromInt64(Int64(DT.TimeZone) * 60));
        { a time as its time of day (on UTC if it has a time zone), so
          23:00:00-05:00 is the same key as 04:00:00Z although eq gives
          false for them: deliberate, it is what the reference processor
          of the test data gave in the oracle runs for this; a committed
          oracle case follows with the map syntax }
        if (Kind = xikTime) and not Rules40 then
        begin
          Day := LandrixXmlDecimalFromInt64(86400);
          Seconds := LandrixXmlDecimalSubtract(Seconds, LandrixXmlDecimalFromInt64(DaysFromCivil(1972, 12, 31, False) * 86400));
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
        if Rules40 then
          KeyClass := 'x'
        else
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

function TLandrixXmlXPathEvaluator.ExactNumberKey(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
var
  KeyClass: AnsiChar;
begin
  KeyForm(Item, True, KeyClass, Result);
end;

threadvar
  { the bits cleared from the hash of every key in this thread: none,
    except while LandrixXmlXPathContainerSelfCheck makes keys collide in
    its own thread }
  CollisionClear: Cardinal;

function FormHash(KeyClass: AnsiChar; const Form: TLandrixXmlUtf8): Cardinal;
begin
  Result := LandrixXmlHashBytes(@KeyClass, 1, LandrixXmlHashSalt);
  if Form <> '' then
    Result := LandrixXmlHashBytes(PAnsiChar(Form), Length(Form), Result);
  Result := LandrixXmlHashFinish(Result) and not CollisionClear;
end;

{ an entry of Key (of the class, form and hash given) and Value (shared
  if it has no spare room, else a copy: see SharedSequence) }
procedure MakeEntryOf(out E: TMapEntry; const Key: TLandrixXmlXPathItem; KeyClass: AnsiChar;
  const Form: TLandrixXmlUtf8; Hash: Cardinal; const Value: TLandrixXmlXPathSequence; Ordinal: Int64);
begin
  E.KeyClass := KeyClass;
  E.Form := Form;
  E.Hash := Hash;
  E.Key := Key;
  E.Ordinal := Ordinal;
  E.Value := SharedSequence(Value);
  E.Binding := SequenceBinding(E.Value);
end;

{ an entry of Key and Value }
procedure MakeEntry(out E: TMapEntry; const Key: TLandrixXmlXPathItem; Rules40: Boolean;
  const Value: TLandrixXmlXPathSequence; Ordinal: Int64);
var
  C: AnsiChar;
  F: TLandrixXmlUtf8;
begin
  KeyForm(Key, Rules40, C, F);
  MakeEntryOf(E, Key, C, F, FormHash(C, F), Value, Ordinal);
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

{ the entry of a key in the trie (nil for none) }
function HamtFind(Node: THamtNode; KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal): PMapEntry;
var
  Shift, I: Integer;
  Bit: Cardinal;
begin
  Result := nil;
  Shift := 0;
  while Node <> nil do
  begin
    if Node.Collision then
    begin
      for I := 0 to Integer(Length(Node.Entries)) - 1 do
        if SameEntryKey(Node.Entries[I], KeyClass, Form, Hash) then
        begin
          Result := @Node.Entries[I];
          Exit;
        end;
      Exit;
    end;
    Bit := HamtBit(Hash, Shift);
    if (Node.DataMap and Bit) <> 0 then
    begin
      I := HamtIndex(Node.DataMap, Bit);
      if SameEntryKey(Node.Entries[I], KeyClass, Form, Hash) then
        Result := @Node.Entries[I];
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
      { clamped before the sum could pass MaxInt }
      if Width >= Count - Lo then
        Mid := Count
      else
        Mid := Lo + Width;
      if Width >= Count - Mid then
        Hi := Count
      else
        Hi := Mid + Width;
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
    if Width > Count div 2 then
      Width := Count
    else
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
begin
  KeyForm(Key, FRules40, C, F);
  Result := GetByForm(C, F, FormHash(C, F), Value);
end;

function TMapValue.FindEntry(KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal): PMapEntry;
var
  I: Integer;
begin
  Result := nil;
  if FRoot = nil then
  begin
    I := FlatFind(FFlat, FCount, KeyClass, Form, Hash);
    if I >= 0 then
      Result := @FFlat[I];
  end
  else
    Result := HamtFind(HamtOf(FRoot), KeyClass, Form, Hash);
end;

function TMapValue.GetByForm(KeyClass: AnsiChar; const Form: TLandrixXmlUtf8; Hash: Cardinal;
  out Value: TLandrixXmlXPathSequence): Boolean;
var
  P: PMapEntry;
begin
  P := FindEntry(KeyClass, Form, Hash);
  Result := P <> nil;
  if Result then
    Value := P^.Value
  else
    Value := LandrixXmlXPathEmpty;
end;

function TMapValue.Contains(const Key: TLandrixXmlXPathItem): Boolean;
var
  V: TLandrixXmlXPathSequence;
begin
  Result := Get(Key, V);
end;

{ a map built of more than 2^28 entries: a limit error (FOER0000) }
procedure MapTooLarge;
begin
  raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', 'a map of more than ' + IntToStr(1 shl 28) +
    ' entries', 0, 0);
end;

function TMapValue.Put(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
begin
  Result := PutAt(Key, Value, Evaluator, False);
end;

function TMapValue.PutFront(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
begin
  Result := PutAt(Key, Value, Evaluator, True);
end;

{ Put and PutFront: a new key at the end or in front }
function TMapValue.PutAt(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator; Front: Boolean): TLandrixXmlXPathItem;
var
  M: TMapValue;
  Item: TLandrixXmlXPathItem;
  E: TMapEntry;
  I: Integer;
  Added, Rules: Boolean;
  Flat: TMapEntries;
  Root: ILandrixXmlXPathValue;
  Old: PMapEntry;
begin
  Rules := FRules40;
  if FCount = 0 then
    Rules := (Evaluator <> nil) and Evaluator.Xp40;
  if Front then
    MakeEntry(E, Key, Rules, Value, FFirstOrdinal - 1)
  else
    MakeEntry(E, Key, Rules, Value, FNextOrdinal);
  M := TMapValue.Create;
  M.FRules40 := Rules;
  Item := MapItemOf(M);
  { the owners without the value replaced, then with the new one }
  M.FOwner := FOwner;
  M.FContextOwner := FContextOwner;
  M.FOwnerCount := FOwnerCount;
  M.FContextCount := FContextCount;
  if (FOwner <> nil) or (FContextOwner <> nil) then
  begin
    Old := FindEntry(E.KeyClass, E.Form, E.Hash);
    if Old <> nil then
    begin
      CountBinding(Old^.Binding, -1, M.FOwnerCount, M.FContextCount);
      DropUnbound(M.FOwner, M.FContextOwner, M.FOwnerCount, M.FContextCount);
    end;
  end;
  MergeOwners(Value, Evaluator, M.FOwner, M.FContextOwner);
  CountBinding(E.Binding, 1, M.FOwnerCount, M.FContextCount);
  M.FNextOrdinal := FNextOrdinal + 1 - Ord(Front);
  M.FFirstOrdinal := FFirstOrdinal - Ord(Front);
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
    else
    begin
      Flat := Copy(FFlat, 0, FCount);
      CountCopies(FCount);
      if Front then
        InsertEntry(Flat, 0, E)
      else
        InsertEntry(Flat, FCount, E);
      if FCount < MapFlatMax then
        M.FFlat := Flat
      else
        M.FRoot := HamtFromEntries(Flat, FCount + 1);
      M.FCount := FCount + 1;
    end;
  end
  else
  begin
    Root := HamtPut(HamtOf(FRoot), E, 0, Added);
    M.FRoot := Root;
    M.FCount := FCount + Ord(Added);
    if M.FCount > 1 shl 28 then
      MapTooLarge;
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
  Old: PMapEntry;
begin
  KeyForm(Key, FRules40, C, F);
  H := FormHash(C, F);
  { what the entry removed was bound to }
  Binding := 0;
  if (FOwner <> nil) or (FContextOwner <> nil) then
  begin
    Old := FindEntry(C, F, H);
    if Old <> nil then
      Binding := Old^.Binding;
  end;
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
    M.FRules40 := FRules40;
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
    M.FRules40 := FRules40;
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
  M.FFirstOrdinal := FFirstOrdinal;
  M.FOwner := FOwner;
  M.FContextOwner := FContextOwner;
  M.FOwnerCount := FOwnerCount;
  M.FContextCount := FContextCount;
  CountBinding(Binding, -1, M.FOwnerCount, M.FContextCount);
  DropUnbound(M.FOwner, M.FContextOwner, M.FOwnerCount, M.FContextCount);
  Result := Item;
end;

function TMapValue.WithoutLabel: TLandrixXmlXPathItem;
var
  M: TMapValue;
begin
  M := TMapValue.Create;
  Result := MapItemOf(M);
  M.FCount := FCount;
  { shared: entries are never changed in place }
  M.FFlat := FFlat;
  M.FRoot := FRoot;
  M.FNextOrdinal := FNextOrdinal;
  M.FFirstOrdinal := FFirstOrdinal;
  M.FRules40 := FRules40;
  M.FOwner := FOwner;
  M.FContextOwner := FContextOwner;
  M.FOwnerCount := FOwnerCount;
  M.FContextCount := FContextCount;
end;

{ Item, a map, without the label of a record }
function Unlabeled(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
begin
  if ItemMap(Item).FLabel <> 0 then
    Result := ItemMap(Item).WithoutLabel
  else
    Result := Item;
end;

{ the entries in insertion order }
function TMapValue.Ordered: TMapEntries;
var
  N: Integer;
begin
  if FRoot = nil then
  begin
    Result := FFlat;
    Exit;
  end;
  Result := nil;
  SetLength(Result, FCount);
  N := 0;
  HamtCollect(HamtOf(FRoot), Result, N);
  SortByOrdinal(Result, N);
end;

procedure TMapValue.GetEntries(out Keys: TLandrixXmlXPathItems; out Values: TArrayMembers);
var
  E: TMapEntries;
  I: Integer;
begin
  Keys := nil;
  Values := nil;
  E := Ordered;
  SetLength(Keys, FCount);
  SetLength(Values, FCount);
  for I := 0 to FCount - 1 do
  begin
    Keys[I] := E[I].Key;
    Values[I] := E[I].Value;
  end;
end;

procedure TMapValue.GetValues(First: PMapEntry; out Values: TArrayMembers);
var
  E: TMapEntries;
  I, N: Integer;
begin
  Values := nil;
  E := Ordered;
  SetLength(Values, FCount);
  N := 0;
  if First <> nil then
  begin
    Values[0] := First^.Value;
    N := 1;
  end;
  for I := 0 to FCount - 1 do
    if (First = nil) or (E[I].Ordinal <> First^.Ordinal) then
    begin
      Values[N] := E[I].Value;
      Inc(N);
    end;
end;

function TMapValue.PlaceOf(Entry: PMapEntry): Integer;
var
  E: TMapEntries;
begin
  E := Ordered;
  Result := 0;
  while (Result < FCount) and (E[Result].Ordinal <> Entry^.Ordinal) do
    Inc(Result);
end;

{ --- map builder ------------------------------------------------------------ }

constructor TMapBuilder.Create(Evaluator: TLandrixXmlXPathEvaluator);
begin
  inherited Create;
  FEvaluator := Evaluator;
  FRules40 := (Evaluator <> nil) and (Evaluator.Xp40 or (Evaluator.FExpr = nil) and
    (Evaluator.FHostExpression <> nil) and (Evaluator.FHostExpression.Profile = xppXPath40));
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

{ the owners and the binding of the value of entry I read, if a
  replacement left them for later }
procedure TMapBuilder.Settle(I: Integer);
begin
  if FEntries[I].Binding >= 0 then
    Exit;
  MergeOwners(FEntries[I].Value, FEvaluator, FOwner, FContextOwner);
  FEntries[I].Binding := SequenceBinding(FEntries[I].Value);
  CountBinding(FEntries[I].Binding, 1, FOwnerCount, FContextCount);
end;

function TMapBuilder.Add(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence;
  Replace: Boolean): Boolean;
var
  E: TMapEntry;
  I, Size, Mask, Slot: Integer;
  C: AnsiChar;
  F: TLandrixXmlUtf8;
  H: Cardinal;
begin
  { the key looked up first: a value not taken is not copied }
  KeyForm(Key, FRules40, C, F);
  H := FormHash(C, F);
  I := Find(C, F, H);
  if I >= 0 then
  begin
    Result := False;
    if Replace then
    begin
      { the old value no longer counted; the new one read in Settle
        (map:merge with use-last may replace one large shared value
        many times) }
      if FEntries[I].Binding >= 0 then
      begin
        CountBinding(FEntries[I].Binding, -1, FOwnerCount, FContextCount);
        DropUnbound(FOwner, FContextOwner, FOwnerCount, FContextCount);
      end;
      FEntries[I].Key := Key;
      FEntries[I].Value := SharedSequence(Value);
      FEntries[I].Binding := -1;
      FPending := True;
    end;
    Exit;
  end;
  MakeEntryOf(E, Key, C, F, H, Value, Int64(FCount) + FMoves);
  MergeOwners(Value, FEvaluator, FOwner, FContextOwner);
  CountBinding(E.Binding, 1, FOwnerCount, FContextCount);
  if FCount = Length(FEntries) then
    SetLength(FEntries, 2 * FCount + 4);
  FEntries[FCount] := E;
  Inc(FCount);
  Result := True;
  { at most 2^28 entries (so at most 2^30 slots below: Size stays an
    Integer) }
  if FCount > 1 shl 28 then
    MapTooLarge;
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

procedure TMapBuilder.AddLast(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence);
var
  C: AnsiChar;
  F: TLandrixXmlUtf8;
begin
  if Add(Key, Value, True) then
    Exit;
  KeyForm(Key, FRules40, C, F);
  FEntries[Find(C, F, FormHash(C, F))].Ordinal := Int64(FCount) + FMoves;
  Inc(FMoves);
end;

procedure TMapBuilder.Combine(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence);
var
  C: AnsiChar;
  F: TLandrixXmlUtf8;
  I, Binding: Integer;
  S: TLandrixXmlXPathSequence;
begin
  KeyForm(Key, FRules40, C, F);
  I := Find(C, F, FormHash(C, F));
  if I < 0 then
  begin
    Add(Key, Value, False);
    Exit;
  end;
  Settle(I);
  MergeOwners(Value, FEvaluator, FOwner, FContextOwner);
  { the binding of the combined value: that of the old one (kept with
    it) and of Value, so appending many times reads each part once }
  Binding := FEntries[I].Binding;
  CountBinding(Binding, -1, FOwnerCount, FContextCount);
  Binding := Binding or SequenceBinding(Value);
  CountBinding(Binding, 1, FOwnerCount, FContextCount);
  FEntries[I].Binding := Binding;
  { the items of the entry: taken out, appended to (the array grows by
    doubling; one shared with another sequence has no spare room, so the
    first append copies it) and put back; Freeze cuts the spare room }
  S := FEntries[I].Value;
  FEntries[I].Value := LandrixXmlXPathEmpty;
  AppendAll(S, Value);
  FEntries[I].Value := S;
  FEntries[I].Key := Key;
end;

function TMapBuilder.Get(const Key: TLandrixXmlXPathItem; out Value: TLandrixXmlXPathSequence): Boolean;
var
  C: AnsiChar;
  F: TLandrixXmlUtf8;
  I: Integer;
begin
  KeyForm(Key, FRules40, C, F);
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
  I: Integer;
begin
  if FPending then
  begin
    for I := 0 to FCount - 1 do
      Settle(I);
    FPending := False;
  end;
  if FMoves > 0 then
  begin
    SortByOrdinal(FEntries, FCount);
    for I := 0 to FCount - 1 do
      FEntries[I].Ordinal := I;
    FMoves := 0;
  end;
  M := TMapValue.Create;
  Item := MapItemOf(M);
  M.FRules40 := FRules40;
  M.FCount := FCount;
  M.FNextOrdinal := FCount;
  M.FOwner := FOwner;
  M.FContextOwner := FContextOwner;
  M.FOwnerCount := FOwnerCount;
  M.FContextCount := FContextCount;
  { a value no other sequence may append to (see Combine) }
  for I := 0 to FCount - 1 do
    if Integer(Length(FEntries[I].Value.Items)) <> FEntries[I].Value.Count then
      SetLength(FEntries[I].Value.Items, FEntries[I].Value.Count);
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

{ what the member I of the bindings B is bound to (nil: no member is) }
function BindingAt(const B: TMemberBindings; I: Integer): Integer;
begin
  CountCopies(1);
  if B = nil then
    Result := 0
  else
    Result := B[I];
end;

{ the binding of the member I of B (of Count members) set to Value; B is
  made when a member is bound for the first time }
procedure SetBinding(var B: TMemberBindings; Count, I, Value: Integer);
var
  J: Integer;
begin
  if B = nil then
  begin
    if Value = 0 then
      Exit;
    SetLength(B, Count);
    for J := 0 to Count - 1 do
      B[J] := 0;
  end;
  B[I] := Value;
end;

{ the counts of the bound members of N from its children or its members }
procedure VecSums(N: TVecNode);
var
  I: Integer;
  C: TVecNode;
begin
  N.OwnerSum := 0;
  N.ContextSum := 0;
  if N.Children <> nil then
    for I := 0 to Integer(Length(N.Children)) - 1 do
    begin
      C := VecOf(N.Children[I]);
      Inc(N.OwnerSum, C.OwnerSum);
      Inc(N.ContextSum, C.ContextSum);
    end
  else if N.Bindings <> nil then
    for I := 0 to Integer(Length(N.Bindings)) - 1 do
      CountBinding(N.Bindings[I], 1, N.OwnerSum, N.ContextSum);
end;

{ a copy of N (freed on an error, as HamtCopy) }
function VecCopy(N: TVecNode): TVecNode;
begin
  Result := TVecNode.Create;
  try
    Result.Children := Copy(N.Children, 0, Length(N.Children));
    Result.Members := Copy(N.Members, 0, Length(N.Members));
    Result.Bindings := Copy(N.Bindings, 0, Length(N.Bindings));
  except
    Result.Free;
    raise;
  end;
  Result.OwnerSum := N.OwnerSum;
  Result.ContextSum := N.ContextSum;
  CountCopies(Integer(Length(N.Children)) + Integer(Length(N.Members)));
end;

{ the leaf of the trie that holds the member I (I before the tail) }
function VecLeaf(Root: TVecNode; Shift, I: Integer): TVecNode;
var
  Level: Integer;
begin
  Result := Root;
  Level := Shift;
  while Level > 0 do
  begin
    Result := TVecNode(Result.Children[(I shr Level) and 31].Instance);
    Dec(Level, 5);
  end;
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
  Result.OwnerSum := Leaf.OwnerSum;
  Result.ContextSum := Leaf.ContextSum;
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
  VecSums(Result);
end;

{ the trie with the member I (before the tail) replaced by M, bound as
  Binding says }
function VecAssoc(Level: Integer; N: TVecNode; I: Integer; const M: TLandrixXmlXPathSequence;
  Binding: Integer): TVecNode;
var
  Sub: Integer;
  Child: ILandrixXmlXPathValue;
begin
  if Level = 0 then
  begin
    Result := VecCopy(N);
    try
      Result.Members[I and 31] := M;
      SetBinding(Result.Bindings, Integer(Length(Result.Members)), I and 31, Binding);
    except
      Result.Free;
      raise;
    end;
    VecSums(Result);
    Exit;
  end;
  Sub := (I shr Level) and 31;
  Child := VecAssoc(Level - 5, TVecNode(N.Children[Sub].Instance), I, M, Binding);
  Result := VecCopy(N);
  Result.Children[Sub] := Child;
  VecSums(Result);
end;

{ the members Lo to Hi - 1 of the subtree N (on Level; Base its first
  member) that are bound to the owner, to the context owner, added to
  OwnerCount and ContextCount: a child inside the range by its counts,
  one across a bound of it member by member (at most two per level) }
procedure VecCountRange(N: TVecNode; Level: Integer; Base, Lo, Hi: Int64; var OwnerCount, ContextCount: Integer);
var
  J, First, Last: Integer;
  Width, ChildBase: Int64;
  C: TVecNode;
begin
  if Level = 0 then
  begin
    if N.Bindings = nil then
      Exit;
    First := 0;
    if Lo > Base then
      First := Integer(Lo - Base);
    Last := Integer(Length(N.Bindings));
    if Hi - Base < Last then
      Last := Integer(Hi - Base);
    for J := First to Last - 1 do
      CountBinding(N.Bindings[J], 1, OwnerCount, ContextCount);
    CountCopies(Last - First);
    Exit;
  end;
  CountCopies(Integer(Length(N.Children)));
  Width := Int64(1) shl Level;
  for J := 0 to Integer(Length(N.Children)) - 1 do
  begin
    ChildBase := Base + J * Width;
    if (ChildBase >= Hi) or (ChildBase + Width <= Lo) then
      Continue;
    C := VecOf(N.Children[J]);
    if (ChildBase >= Lo) and (ChildBase + Width <= Hi) then
    begin
      Inc(OwnerCount, C.OwnerSum);
      Inc(ContextCount, C.ContextSum);
    end
    else
      VecCountRange(C, Level - 5, ChildBase, Lo, Hi, OwnerCount, ContextCount);
  end;
end;

{ the members From to From + Count - 1 of the vector of A that are bound
  to its owner, to its context owner }
procedure VecCount(A: TArrayValue; From, Count: Integer; out OwnerCount, ContextCount: Integer);
var
  TailOff, I, Lo, Hi: Integer;
begin
  OwnerCount := 0;
  ContextCount := 0;
  TailOff := VecTailOffset(A.FSize);
  Lo := From;
  Hi := From + Count;
  if Lo < TailOff then
  begin
    if Hi < TailOff then
      VecCountRange(VecOf(A.FRoot), A.FShift, 0, Lo, Hi, OwnerCount, ContextCount)
    else
      VecCountRange(VecOf(A.FRoot), A.FShift, 0, Lo, TailOff, OwnerCount, ContextCount);
    Lo := TailOff;
  end;
  if A.FTailBindings <> nil then
    for I := Lo to Hi - 1 do
      CountBinding(A.FTailBindings[I - TailOff], 1, OwnerCount, ContextCount);
end;

{ A gets the vector of the members M[0 .. Count - 1] (more than fit a
  flat array), bound as Bindings says (nil: none is), every node made
  once }
procedure VecBuild(A: TArrayValue; const M: TArrayMembers; const Bindings: TMemberBindings; Count: Integer);
var
  TailOff, Leaves, I, K, Groups: Integer;
  Level, Parents: TValueRefs;
  N: TVecNode;
begin
  TailOff := VecTailOffset(Count);
  A.FTail := Copy(M, TailOff, Count - TailOff);
  if Bindings <> nil then
    A.FTailBindings := Copy(Bindings, TailOff, Count - TailOff);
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
    if Bindings <> nil then
      N.Bindings := Copy(Bindings, 32 * I, 32);
    VecSums(N);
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
      VecSums(N);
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

{ the full tail of R (32 members; R.FSize counts them) made the last leaf
  of the trie; the tail is empty then }
procedure VecPushTail(R: TArrayValue);
var
  Leaf, Root: TVecNode;
  LeafRef, RootRef: ILandrixXmlXPathValue;
begin
  LeafRef := TVecNode.Create;
  Leaf := TVecNode(LeafRef.Instance);
  Leaf.Members := R.FTail;
  Leaf.Bindings := R.FTailBindings;
  VecSums(Leaf);
  if (R.FSize shr 5) > (1 shl R.FShift) then
  begin
    Root := TVecNode.Create;
    RootRef := Root;
    SetLength(Root.Children, 2);
    Root.Children[0] := R.FRoot;
    Root.Children[1] := VecPath(R.FShift, Leaf);
    VecSums(Root);
    Inc(R.FShift, 5);
  end
  else
    RootRef := VecPushLeaf(R.FSize, R.FShift, VecOf(R.FRoot), Leaf);
  R.FRoot := RootRef;
  R.FTail := nil;
  R.FTailBindings := nil;
end;

{ the vector of R with its member U (a member of the vector) replaced by
  M, bound as Binding says }
procedure VecPut(R: TArrayValue; U: Integer; const M: TLandrixXmlXPathSequence; Binding: Integer);
var
  TailOff: Integer;
  Root: ILandrixXmlXPathValue;
begin
  TailOff := VecTailOffset(R.FSize);
  if U >= TailOff then
  begin
    R.FTail := Copy(R.FTail, 0, Length(R.FTail));
    R.FTailBindings := Copy(R.FTailBindings, 0, Length(R.FTailBindings));
    CountCopies(Integer(Length(R.FTail)));
    R.FTail[U - TailOff] := M;
    SetBinding(R.FTailBindings, Integer(Length(R.FTail)), U - TailOff, Binding);
  end
  else
  begin
    Root := VecAssoc(R.FShift, VecOf(R.FRoot), U, M, Binding);
    R.FRoot := Root;
  end;
end;

{ the vector of R with M added at its end, bound as Binding says }
procedure VecPush(R: TArrayValue; const M: TLandrixXmlXPathSequence; Binding: Integer);
var
  TailLength: Integer;
begin
  TailLength := R.FSize - VecTailOffset(R.FSize);
  if TailLength = 32 then
  begin
    VecPushTail(R);
    TailLength := 0;
  end;
  R.FTail := Copy(R.FTail, 0, TailLength);
  CountCopies(TailLength);
  SetLength(R.FTail, TailLength + 1);
  R.FTail[TailLength] := M;
  if R.FTailBindings <> nil then
  begin
    R.FTailBindings := Copy(R.FTailBindings, 0, TailLength);
    SetLength(R.FTailBindings, TailLength + 1);
    R.FTailBindings[TailLength] := 0;
  end;
  SetBinding(R.FTailBindings, TailLength + 1, TailLength, Binding);
  Inc(R.FSize);
end;

{ the members M[0 .. Count - 1], bound as Bindings says (nil: none is),
  added at the end of the vector of R, which ends with the vector and
  belongs to the caller alone: the tail is copied once and filled in
  place, each full tail becomes a leaf (a constant amount of work per
  member) }
procedure VecPushMany(R: TArrayValue; const M: TArrayMembers; const Bindings: TMemberBindings; Count: Integer);
var
  TailLength, I, J: Integer;
  Tail: TArrayMembers;
  TailBindings: TMemberBindings;
begin
  TailLength := R.FSize - VecTailOffset(R.FSize);
  Tail := Copy(R.FTail, 0, TailLength);
  SetLength(Tail, 32);
  TailBindings := nil;
  if R.FTailBindings <> nil then
  begin
    TailBindings := Copy(R.FTailBindings, 0, TailLength);
    SetLength(TailBindings, 32);
    for J := TailLength to 31 do
      TailBindings[J] := 0;
  end;
  CountCopies(TailLength);
  for I := 0 to Count - 1 do
  begin
    if TailLength = 32 then
    begin
      R.FTail := Tail;
      R.FTailBindings := TailBindings;
      VecPushTail(R);
      Tail := nil;
      SetLength(Tail, 32);
      TailBindings := nil;
      TailLength := 0;
    end;
    Tail[TailLength] := M[I];
    if BindingAt(Bindings, I) <> 0 then
    begin
      if TailBindings = nil then
      begin
        SetLength(TailBindings, 32);
        for J := 0 to 31 do
          TailBindings[J] := 0;
      end;
      TailBindings[TailLength] := Bindings[I];
      CountBinding(Bindings[I], 1, R.FOwnerCount, R.FContextCount);
    end;
    Inc(TailLength);
    Inc(R.FSize);
    Inc(R.FCount);
  end;
  CountCopies(Count);
  SetLength(Tail, TailLength);
  if TailBindings <> nil then
    SetLength(TailBindings, TailLength);
  R.FTail := Tail;
  R.FTailBindings := TailBindings;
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

{ the member Index (in range), sharing its items (of a flat array a copy
  of them) }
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
    CountCopies(Result.Count);
    Exit;
  end;
  U := A.FOffset + Index;
  TailOff := VecTailOffset(A.FSize);
  if U >= TailOff then
    Result := A.FTail[U - TailOff]
  else
    Result := VecLeaf(VecOf(A.FRoot), A.FShift, U).Members[U and 31];
end;

{ what the member Index (in range) is bound to: kept with the members of
  a vector; a member of a flat array (at most ArrayFlatItems items for
  all) read }
function MemberBinding(A: TArrayValue; Index: Integer): Integer;
var
  U, TailOff: Integer;
begin
  if A.FRoot = nil then
  begin
    Result := SequenceBinding(ArrayMember(A, Index));
    Exit;
  end;
  U := A.FOffset + Index;
  TailOff := VecTailOffset(A.FSize);
  if U >= TailOff then
    Result := BindingAt(A.FTailBindings, U - TailOff)
  else
    Result := BindingAt(VecLeaf(VecOf(A.FRoot), A.FShift, U).Bindings, U and 31);
end;

{ the members Start to Start + Count - 1 of A put into M from At on
  (shared; of a flat array copies of their items), and if Bindings is
  not nil what they are bound to into Bindings from At on (MemberBinding) }
procedure GetMembers(A: TArrayValue; Start, Count: Integer; var M: TArrayMembers; var Bindings: TMemberBindings;
  At: Integer);
var
  I, U, TailOff: Integer;
  Leaf: TVecNode;
begin
  if A.FRoot = nil then
  begin
    for I := 0 to Count - 1 do
    begin
      M[At + I] := ArrayMember(A, Start + I);
      if Bindings <> nil then
        Bindings[At + I] := SequenceBinding(M[At + I]);
    end;
    Exit;
  end;
  CountCopies(Count);
  TailOff := VecTailOffset(A.FSize);
  Leaf := nil;
  for I := 0 to Count - 1 do
  begin
    U := A.FOffset + Start + I;
    if U >= TailOff then
    begin
      M[At + I] := A.FTail[U - TailOff];
      if Bindings <> nil then
        Bindings[At + I] := BindingAt(A.FTailBindings, U - TailOff);
    end
    else
    begin
      if (Leaf = nil) or ((U and 31) = 0) then
        Leaf := VecLeaf(VecOf(A.FRoot), A.FShift, U);
      M[At + I] := Leaf.Members[U and 31];
      if Bindings <> nil then
        Bindings[At + I] := BindingAt(Leaf.Bindings, U and 31);
    end;
  end;
end;

{ all members of A (shared) }
procedure ArrayMembersOf(A: TArrayValue; out M: TArrayMembers);
var
  NoBindings: TMemberBindings;
begin
  M := nil;
  NoBindings := nil;
  SetLength(M, A.FCount);
  GetMembers(A, 0, A.FCount, M, NoBindings, 0);
end;

{ the members of A and, if A is bound, what each is bound to (nil
  otherwise) }
procedure ArrayMembersAndBindings(A: TArrayValue; out M: TArrayMembers; out Bindings: TMemberBindings);
begin
  M := nil;
  Bindings := nil;
  SetLength(M, A.FCount);
  if (A.FOwner <> nil) or (A.FContextOwner <> nil) then
    SetLength(Bindings, A.FCount);
  GetMembers(A, 0, A.FCount, M, Bindings, 0);
end;

{ True if the members M[0 .. Count - 1] make a flat array: at most
  ArrayFlatMax members with at most ArrayFlatItems items together (so
  that a change of a flat array copies little) }
function FitsFlat(const M: TArrayMembers; Count: Integer): Boolean;
var
  I, N: Integer;
begin
  Result := False;
  if Count > ArrayFlatMax then
    Exit;
  N := 0;
  for I := 0 to Count - 1 do
  begin
    if M[I].Count > ArrayFlatItems - N then
      Exit;
    Inc(N, M[I].Count);
  end;
  Result := True;
end;

{ An array of the members M[0 .. Count - 1], flat or a vector. Their
  items are never appended to in place (each member is a copy of exact
  length, so an append makes a new array of items); members may share
  them with each other and with other arrays. Bindings: what each member
  is bound to (SequenceBinding), nil to read the members if the array
  is bound (Owner or ContextOwner) }
function ArrayOfBoundMembers(const M: TArrayMembers; const Bindings: TMemberBindings; Count: Integer;
  const Owner, ContextOwner: IInterface): TLandrixXmlXPathItem;
var
  A: TArrayValue;
  Item: TLandrixXmlXPathItem;
  I, J, N: Integer;
  B: TMemberBindings;
begin
  A := TArrayValue.Create;
  Item := ArrayItemOf(A);
  A.FOwner := Owner;
  A.FContextOwner := ContextOwner;
  B := nil;
  if (Owner <> nil) or (ContextOwner <> nil) then
  begin
    B := Bindings;
    if B = nil then
    begin
      SetLength(B, Count);
      for I := 0 to Count - 1 do
        B[I] := SequenceBinding(M[I]);
    end;
    for I := 0 to Count - 1 do
      CountBinding(B[I], 1, A.FOwnerCount, A.FContextCount);
    DropUnbound(A.FOwner, A.FContextOwner, A.FOwnerCount, A.FContextCount);
  end;
  CountCopies(Count);
  if FitsFlat(M, Count) then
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
    VecBuild(A, M, B, Count);
  Result := Item;
end;

function ArrayOfMembers(const M: TArrayMembers; Count: Integer; const Owner, ContextOwner: IInterface):
  TLandrixXmlXPathItem;
begin
  Result := ArrayOfBoundMembers(M, nil, Count, Owner, ContextOwner);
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

{ an array of more than MaxInt members: a limit error (FOER0000) }
procedure ArrayTooLarge;
begin
  raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', 'an array of more than ' + IntToStr(MaxInt) +
    ' members', 0, 0);
end;

procedure CheckArrayIndex(Index: Integer; Limit: Int64);
begin
  if (Index < 0) or (Index >= Limit) then
    Fail('FOAY0001', 'array index ' + IntToStr(Int64(Index) + 1) + ' out of bounds (1 to ' + IntToStr(Limit) + ')');
end;

function TArrayValue.Get(Index: Integer): TLandrixXmlXPathSequence;
begin
  CheckArrayIndex(Index, FCount);
  { a member of a flat array is a copy already, one of a vector is
    shared }
  if FRoot = nil then
    Result := ArrayMember(Self, Index)
  else
    Result := SharedSequence(ArrayMember(Self, Index));
end;

{ a large array sharing the vector of A, its fields copied }
function ArrayLike(A: TArrayValue; out Item: TLandrixXmlXPathItem): TArrayValue;
begin
  Result := TArrayValue.Create;
  Item := ArrayItemOf(Result);
  Result.FRoot := A.FRoot;
  Result.FShift := A.FShift;
  Result.FTail := A.FTail;
  Result.FTailBindings := A.FTailBindings;
  Result.FSize := A.FSize;
  Result.FOffset := A.FOffset;
  Result.FCount := A.FCount;
  Result.FOwner := A.FOwner;
  Result.FContextOwner := A.FContextOwner;
  Result.FOwnerCount := A.FOwnerCount;
  Result.FContextCount := A.FContextCount;
end;

{ the members Start to Start + Count - 1 of the large array A as a view
  of its vector, bound only as far as those members are (their counts
  read from the vector) }
function ArrayView(A: TArrayValue; Start, Count: Integer): TLandrixXmlXPathItem;
var
  R: TArrayValue;
begin
  R := ArrayLike(A, Result);
  R.FOffset := A.FOffset + Start;
  R.FCount := Count;
  if (A.FOwner <> nil) or (A.FContextOwner <> nil) then
  begin
    VecCount(A, R.FOffset, Count, R.FOwnerCount, R.FContextCount);
    DropUnbound(R.FOwner, R.FContextOwner, R.FOwnerCount, R.FContextCount);
  end;
end;

{ A with the member M (owned) added at its end, bound as Binding says;
  Owner and ContextOwner the owners of the result (A's merged with
  those of M) }
function ArrayAppend(A: TArrayValue; const M: TLandrixXmlXPathSequence; Binding: Integer;
  const Owner, ContextOwner: IInterface): TLandrixXmlXPathItem;
var
  R: TArrayValue;
  Item, Own: TLandrixXmlXPathItem;
  Members: TArrayMembers;
  Bindings: TMemberBindings;
begin
  if A.FCount = MaxInt then
    ArrayTooLarge;
  if (A.FRoot <> nil) and (A.FSize = MaxInt) and (A.FOffset + A.FCount = A.FSize) then
  begin
    { a view at the end of a vector that cannot grow: its members first
      put into a vector of their own }
    Members := nil;
    Bindings := nil;
    SetLength(Members, A.FCount);
    if (A.FOwner <> nil) or (A.FContextOwner <> nil) then
      SetLength(Bindings, A.FCount);
    GetMembers(A, 0, A.FCount, Members, Bindings, 0);
    Own := ArrayOfBoundMembers(Members, Bindings, A.FCount, A.FOwner, A.FContextOwner);
    A := ItemArray(Own);
  end;
  if A.FRoot = nil then
  begin
    Members := nil;
    Bindings := nil;
    SetLength(Members, A.FCount + 1);
    if (Owner <> nil) or (ContextOwner <> nil) then
      SetLength(Bindings, A.FCount + 1);
    GetMembers(A, 0, A.FCount, Members, Bindings, 0);
    Members[A.FCount] := M;
    if Bindings <> nil then
      Bindings[A.FCount] := Binding;
    Result := ArrayOfBoundMembers(Members, Bindings, A.FCount + 1, Owner, ContextOwner);
    Exit;
  end;
  R := ArrayLike(A, Item);
  R.FOwner := Owner;
  R.FContextOwner := ContextOwner;
  CountBinding(Binding, 1, R.FOwnerCount, R.FContextCount);
  if A.FOffset + A.FCount = A.FSize then
    VecPush(R, M, Binding)
  else
    { a view that ends before its vector: the member after it replaced }
    VecPut(R, A.FOffset + A.FCount, M, Binding);
  Inc(R.FCount);
  Result := Item;
end;

{ the owners no member of the new array A is bound to any more cleared }
procedure DropArrayOwners(const Item: TLandrixXmlXPathItem);
var
  A: TArrayValue;
begin
  A := ItemArray(Item);
  DropUnbound(A.FOwner, A.FContextOwner, A.FOwnerCount, A.FContextCount);
end;

{ the new array Item copied (the members shared) when it uses less than
  a quarter of its vector or is small, as SubArray decides for a part:
  so that a series of changes that shrinks an array does not keep the
  whole vector alive }
procedure CompactArray(var Item: TLandrixXmlXPathItem);
var
  A: TArrayValue;
begin
  A := ItemArray(Item);
  if (A.FRoot <> nil) and ((A.FCount <= ArrayFlatMax) or (Int64(4) * A.FCount < A.FSize)) then
    Item := A.SubArray(0, A.FCount);
end;

{ the members of A from Start on appended one by one to the new array
  Item (owners Owner and ContextOwner; Item is replaced) }
procedure AppendRest(var Item: TLandrixXmlXPathItem; A: TArrayValue; Start: Integer;
  const Owner, ContextOwner: IInterface);
var
  I: Integer;
begin
  for I := Start to A.FCount - 1 do
    Item := ArrayAppend(ItemArray(Item), ArrayMember(A, I), MemberBinding(A, I), Owner, ContextOwner);
end;

function TArrayValue.Append(const Member: TLandrixXmlXPathSequence; Evaluator: TLandrixXmlXPathEvaluator):
  TLandrixXmlXPathItem;
var
  Owner, ContextOwner: IInterface;
  Own: TLandrixXmlXPathSequence;
  Binding: Integer;
begin
  Owner := FOwner;
  ContextOwner := FContextOwner;
  MergeOwners(Member, Evaluator, Owner, ContextOwner);
  Own := OwnSequence(Member);
  Binding := 0;
  if (Owner <> nil) or (ContextOwner <> nil) then
    Binding := SequenceBinding(Own);
  Result := ArrayAppend(Self, Own, Binding, Owner, ContextOwner);
end;

function TArrayValue.Put(Index: Integer; const Member: TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
var
  R: TArrayValue;
  Item: TLandrixXmlXPathItem;
  M: TArrayMembers;
  Owner, ContextOwner: IInterface;
  OwnerCount, ContextCount, Binding: Integer;
  Own: TLandrixXmlXPathSequence;
begin
  CheckArrayIndex(Index, FCount);
  { the owners without the member replaced (its binding kept with it in a
    vector), then with the new one }
  Owner := FOwner;
  ContextOwner := FContextOwner;
  OwnerCount := FOwnerCount;
  ContextCount := FContextCount;
  if (Owner <> nil) or (ContextOwner <> nil) then
  begin
    CountBinding(MemberBinding(Self, Index), -1, OwnerCount, ContextCount);
    DropUnbound(Owner, ContextOwner, OwnerCount, ContextCount);
  end;
  MergeOwners(Member, Evaluator, Owner, ContextOwner);
  Own := OwnSequence(Member);
  Binding := 0;
  if (Owner <> nil) or (ContextOwner <> nil) then
    Binding := SequenceBinding(Own);
  CountBinding(Binding, 1, OwnerCount, ContextCount);
  if FRoot = nil then
  begin
    ArrayMembersOf(Self, M);
    M[Index] := Own;
    Result := ArrayOfMembers(M, FCount, Owner, ContextOwner);
    Exit;
  end;
  R := ArrayLike(Self, Item);
  R.FOwner := Owner;
  R.FContextOwner := ContextOwner;
  R.FOwnerCount := OwnerCount;
  R.FContextCount := ContextCount;
  VecPut(R, FOffset + Index, Own, Binding);
  Result := Item;
end;

function TArrayValue.SubArray(Start, Count: Integer): TLandrixXmlXPathItem;
var
  M: TArrayMembers;
  B: TMemberBindings;
begin
  if (Start < 0) or (Start > FCount) then
    Fail('FOAY0001', 'array index ' + IntToStr(Int64(Start) + 1) + ' out of bounds (1 to ' +
      IntToStr(Int64(FCount) + 1) + ')');
  if Count < 0 then
    Fail('FOAY0002', 'negative array length ' + IntToStr(Count));
  if Count > FCount - Start then
    Fail('FOAY0001', 'array index ' + IntToStr(Int64(Start) + Count) + ' out of bounds (1 to ' + IntToStr(FCount) +
      ')');
  { a small part, or one of less than a quarter of the vector, is copied
    (the members shared); otherwise the vector is shared }
  if (FRoot = nil) or (Count <= ArrayFlatMax) or (Int64(4) * Count < FSize) then
  begin
    M := nil;
    B := nil;
    SetLength(M, Count);
    if (FOwner <> nil) or (FContextOwner <> nil) then
      SetLength(B, Count);
    GetMembers(Self, Start, Count, M, B, 0);
    Result := ArrayOfBoundMembers(M, B, Count, FOwner, FContextOwner);
    Exit;
  end;
  Result := ArrayView(Self, Start, Count);
end;

function TArrayValue.InsertBefore(Index: Integer; const Member: TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
var
  M: TArrayMembers;
  B: TMemberBindings;
  Owner, ContextOwner: IInterface;
  Own: TLandrixXmlXPathSequence;
  Binding: Integer;
  Item: TLandrixXmlXPathItem;
begin
  CheckArrayIndex(Index, Int64(FCount) + 1);
  if FCount = MaxInt then
    ArrayTooLarge;
  if Index = FCount then
  begin
    Result := Append(Member, Evaluator);
    Exit;
  end;
  Owner := FOwner;
  ContextOwner := FContextOwner;
  MergeOwners(Member, Evaluator, Owner, ContextOwner);
  Own := OwnSequence(Member);
  Binding := 0;
  if (Owner <> nil) or (ContextOwner <> nil) then
    Binding := SequenceBinding(Own);
  if (FRoot <> nil) and (FCount - Index <= ArrayFlatMax) then
  begin
    { near the end: the members before Index shared, the member and the
      few after it appended }
    Item := ArrayView(Self, 0, Index);
    Item := ArrayAppend(ItemArray(Item), Own, Binding, Owner, ContextOwner);
    AppendRest(Item, Self, Index, Owner, ContextOwner);
    DropArrayOwners(Item);
    CompactArray(Item);
    Result := Item;
    Exit;
  end;
  { otherwise every member once (the vector has no room in the middle) }
  M := nil;
  B := nil;
  SetLength(M, FCount + 1);
  if (Owner <> nil) or (ContextOwner <> nil) then
    SetLength(B, FCount + 1);
  GetMembers(Self, 0, Index, M, B, 0);
  M[Index] := Own;
  if B <> nil then
    B[Index] := Binding;
  GetMembers(Self, Index, FCount - Index, M, B, Index + 1);
  Result := ArrayOfBoundMembers(M, B, FCount + 1, Owner, ContextOwner);
end;

function TArrayValue.RemoveAt(const Indexes: TArrayPositions; Count: Integer): TLandrixXmlXPathItem;
var
  M: TArrayMembers;
  B, Kept: TMemberBindings;
  I, J, N: Integer;
  Item: TLandrixXmlXPathItem;
begin
  if Count = 0 then
  begin
    Result := ArrayItemOf(Self);
    Exit;
  end;
  { a part at the start or the end: the rest as a part }
  if Indexes[Count - 1] = Count - 1 then
  begin
    Result := SubArray(Count, FCount - Count);
    Exit;
  end;
  if Indexes[0] = FCount - Count then
  begin
    Result := SubArray(0, FCount - Count);
    Exit;
  end;
  if (FRoot <> nil) and (FCount - Indexes[0] <= 2 * ArrayFlatMax) then
  begin
    { near the end: the members before the first removed one shared, the
      few others kept appended }
    Item := ArrayView(Self, 0, Indexes[0]);
    J := 0;
    for I := Indexes[0] to FCount - 1 do
      if (J < Count) and (Indexes[J] = I) then
        Inc(J)
      else
        Item := ArrayAppend(ItemArray(Item), ArrayMember(Self, I), MemberBinding(Self, I), FOwner, FContextOwner);
    DropArrayOwners(Item);
    CompactArray(Item);
    Result := Item;
    Exit;
  end;
  { otherwise every member kept once }
  M := nil;
  B := nil;
  Kept := nil;
  SetLength(M, FCount);
  if (FOwner <> nil) or (FContextOwner <> nil) then
  begin
    SetLength(B, FCount);
    SetLength(Kept, FCount - Count);
  end;
  GetMembers(Self, 0, FCount, M, B, 0);
  J := 0;
  N := 0;
  for I := 0 to FCount - 1 do
    if (J < Count) and (Indexes[J] = I) then
      Inc(J)
    else
    begin
      M[N] := M[I];
      if Kept <> nil then
        Kept[N] := B[I];
      Inc(N);
    end;
  Result := ArrayOfBoundMembers(M, Kept, N, FOwner, FContextOwner);
end;

function TArrayValue.Reverse: TLandrixXmlXPathItem;
var
  M, R: TArrayMembers;
  B, RB: TMemberBindings;
  I: Integer;
begin
  ArrayMembersAndBindings(Self, M, B);
  R := nil;
  RB := nil;
  SetLength(R, FCount);
  if B <> nil then
    SetLength(RB, FCount);
  for I := 0 to FCount - 1 do
  begin
    R[I] := M[FCount - 1 - I];
    if B <> nil then
      RB[I] := B[FCount - 1 - I];
  end;
  Result := ArrayOfBoundMembers(R, RB, FCount, FOwner, FContextOwner);
end;

{ The members of the arrays of Arrays one after the other (array:join).
  The first array that is not empty is kept when the others add at most
  ArrayFlatMax members or its vector ends where it ends (their members
  appended, a constant amount of work each); otherwise every member is
  put into a new array once. }
function JoinArrays(const Arrays: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
var
  I, First, N: Integer;
  Total: Int64;
  Owner, ContextOwner: IInterface;
  A, R: TArrayValue;
  Item: TLandrixXmlXPathItem;
  M: TArrayMembers;
  B: TMemberBindings;
  At: Integer;
begin
  First := -1;
  N := 0;
  Total := 0;
  Owner := nil;
  ContextOwner := nil;
  for I := 0 to Arrays.Count - 1 do
  begin
    A := ItemArray(Arrays.Items[I]);
    { an empty array adds no owner }
    if A.FCount = 0 then
      Continue;
    if First < 0 then
      First := I;
    Inc(N);
    Inc(Total, A.FCount);
    MergeOwner(Owner, ContextOwner, A.FOwner, A.FContextOwner);
  end;
  if Total > MaxInt then
    raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', 'array:join(): more than ' + IntToStr(MaxInt) +
      ' members', 0, 0);
  if N = 0 then
  begin
    Result := TArrayValue.Empty;
    Exit;
  end;
  if N = 1 then
  begin
    Result := Arrays.Items[First];
    Exit;
  end;
  A := ItemArray(Arrays.Items[First]);
  if (A.FRoot <> nil) and (A.FOffset + A.FCount = A.FSize) and (Int64(A.FOffset) + Total <= MaxInt) then
  begin
    R := ArrayLike(A, Item);
    R.FOwner := Owner;
    R.FContextOwner := ContextOwner;
    for I := First + 1 to Arrays.Count - 1 do
      if ItemArray(Arrays.Items[I]).FCount > 0 then
      begin
        ArrayMembersAndBindings(ItemArray(Arrays.Items[I]), M, B);
        VecPushMany(R, M, B, Integer(Length(M)));
      end;
    Result := Item;
    Exit;
  end;
  if Total - A.FCount <= ArrayFlatMax then
  begin
    Item := Arrays.Items[First];
    for I := First + 1 to Arrays.Count - 1 do
      AppendRest(Item, ItemArray(Arrays.Items[I]), 0, Owner, ContextOwner);
    Result := Item;
    Exit;
  end;
  M := nil;
  B := nil;
  SetLength(M, Total);
  if (Owner <> nil) or (ContextOwner <> nil) then
    SetLength(B, Total);
  At := 0;
  for I := First to Arrays.Count - 1 do
  begin
    A := ItemArray(Arrays.Items[I]);
    GetMembers(A, 0, A.FCount, M, B, At);
    Inc(At, A.FCount);
  end;
  Result := ArrayOfBoundMembers(M, B, Integer(Total), Owner, ContextOwner);
end;

{ --- array builder -------------------------------------------------------- }

constructor TArrayBuilder.Create(Evaluator: TLandrixXmlXPathEvaluator);
begin
  inherited Create;
  FEvaluator := Evaluator;
end;

procedure TArrayBuilder.Grow;
var
  Size: Int64;
begin
  if FCount = Length(FMembers) then
  begin
    { twice the size, at most MaxInt members }
    if FCount = MaxInt then
      ArrayTooLarge;
    Size := Int64(2) * FCount + 4;
    if Size > MaxInt then
      Size := MaxInt;
    SetLength(FMembers, Integer(Size));
    SetLength(FBindings, Length(FMembers));
  end;
end;

procedure TArrayBuilder.Add(const Member: TLandrixXmlXPathSequence);
begin
  MergeOwners(Member, FEvaluator, FOwner, FContextOwner);
  Grow;
  FMembers[FCount] := OwnSequence(Member);
  FBindings[FCount] := SequenceBinding(FMembers[FCount]);
  Inc(FCount);
end;

procedure TArrayBuilder.AddMember(const Member: TLandrixXmlXPathSequence; Binding: Integer;
  const Owner, ContextOwner: IInterface);
begin
  if (Binding and 1) <> 0 then
    MergeOwner(FOwner, FContextOwner, Owner, nil);
  if (Binding and 2) <> 0 then
    MergeOwner(FOwner, FContextOwner, nil, ContextOwner);
  CountCopies(1);
  Grow;
  FMembers[FCount] := Member;
  FBindings[FCount] := Binding;
  Inc(FCount);
end;

procedure TArrayBuilder.AddAgain(Index: Integer);
var
  M: TLandrixXmlXPathSequence;
begin
  CountCopies(1);
  M := FMembers[Index];
  Grow;
  FMembers[FCount] := M;
  FBindings[FCount] := FBindings[Index];
  Inc(FCount);
end;

function TArrayBuilder.Freeze: TLandrixXmlXPathItem;
begin
  Result := ArrayOfBoundMembers(FMembers, FBindings, FCount, FOwner, FContextOwner);
  FMembers := nil;
  FBindings := nil;
  FCount := 0;
  FOwner := nil;
  FContextOwner := nil;
end;

{ --- the evaluator and maps and arrays ---------------------------------------- }

{ Item, if it is a map, array or JNode, is bound to nothing else than the
  evaluator Identity and its dynamic context ContextIdentity (FOER0000) }
procedure CheckContainerOwner(const Item: TLandrixXmlXPathItem; const Identity, ContextIdentity: IInterface);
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
  else if Item.Kind = xikJNode then
  begin
    Owner := ItemJNode(Item).FOwner;
    ContextOwner := ItemJNode(Item).FContextOwner;
    if Owner <> Identity then
      Fail('FOER0000', 'the JNode was made by another evaluator and cannot be read in this one');
    What := 'JNode';
  end
  else
    Exit;
  if (Owner <> nil) and (Owner <> Identity) then
    Fail('FOER0000', 'the ' + What + ' holds nodes or function items of another evaluator and cannot be ' +
      'read in this one');
  if (ContextOwner <> nil) and (ContextOwner <> ContextIdentity) then
    Fail('FOER0000', 'the ' + What + ' holds nodes or function items of a dynamic context or tree of the ' +
      'evaluator that has changed since');
end;

procedure TLandrixXmlXPathEvaluator.CheckContainer(const Item: TLandrixXmlXPathItem);
begin
  CheckContainerOwner(Item, FIdentity, FContextIdentity);
end;

type
  { map:find: the containers searched so far (their payloads, an open
    addressing table, nil for a free slot) and the members of the result
    each gave (Starts to Stops) }
  TFindPointers = array of Pointer;
  TFindIntegers = array of Integer;
  { map:find: the values of the containers being searched }
  TFindFrames = array of TArrayMembers;
  TFindMemo = record
    Keys: TFindPointers;
    Starts, Stops: TFindIntegers;
    Count: Integer;
  end;
  PFindMemo = ^TFindMemo;

{ a table of a memo that cannot grow further (2^30 slots): a limit error
  (FOER0000) }
procedure MemoTooLarge;
begin
  raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', 'more than ' + IntToStr(1 shl 29) +
    ' values remembered', 0, 0);
end;

function MemoSlot(const Memo: TFindMemo; Key: Pointer): Integer;
var
  H: Cardinal;
  Mask: Integer;
begin
  H := 0;
  Move(Key, H, SizeOf(Cardinal));
  Mask := Integer(Length(Memo.Keys) - 1);
  Result := Integer(LandrixXmlHashFinish(H) and Cardinal(Mask));
  while (Memo.Keys[Result] <> nil) and (Memo.Keys[Result] <> Key) do
    Result := (Result + 1) and Mask;
end;

procedure MemoPut(var Memo: TFindMemo; Key: Pointer; Start, Stop: Integer);
var
  OldKeys: TFindPointers;
  OldStarts, OldStops: TFindIntegers;
  I, Slot: Integer;
begin
  OldKeys := nil;
  OldStarts := nil;
  OldStops := nil;
  if Int64(2) * (Int64(Memo.Count) + 1) > Length(Memo.Keys) then
  begin
    if Length(Memo.Keys) >= 1 shl 30 then
      MemoTooLarge;
    OldKeys := Memo.Keys;
    OldStarts := Memo.Starts;
    OldStops := Memo.Stops;
    Memo.Keys := nil;
    Memo.Starts := nil;
    Memo.Stops := nil;
    { a power of two (the slot is the hash and the size - 1) }
    if OldKeys = nil then
      SetLength(Memo.Keys, 64)
    else
      SetLength(Memo.Keys, 2 * Length(OldKeys));
    SetLength(Memo.Starts, Length(Memo.Keys));
    SetLength(Memo.Stops, Length(Memo.Keys));
    for I := 0 to Integer(Length(OldKeys) - 1) do
      if OldKeys[I] <> nil then
      begin
        Slot := MemoSlot(Memo, OldKeys[I]);
        Memo.Keys[Slot] := OldKeys[I];
        Memo.Starts[Slot] := OldStarts[I];
        Memo.Stops[Slot] := OldStops[I];
      end;
  end;
  Slot := MemoSlot(Memo, Key);
  if Memo.Keys[Slot] = nil then
    Inc(Memo.Count);
  Memo.Keys[Slot] := Key;
  Memo.Starts[Slot] := Start;
  Memo.Stops[Slot] := Stop;
end;

type
  { an array being flattened: the member being read, the next item and
    where its items start in the output }
  TFlattenFrame = record
    A: TArrayValue;
    Index: Integer;
    Member: TLandrixXmlXPathSequence;
    Next: Integer;
    Start: Integer;
  end;

{ Without recursion: a stack of the arrays being read. An array met again
  (one shared within the call, by its payload; Memo, made at the first
  array) gives the items it gave the first time, copied, without being
  read again (none for one that gave none), so the work is bounded by the
  distinct arrays and the size of the result, also for [$a, $a] nested
  many times. The ranges of Memo refer to Output: one Output per Memo.
  Atomized: each item atomized as it is reached (AtomizeItem), so an item
  that cannot be atomized stops the call before later members are read. }
procedure TLandrixXmlXPathEvaluator.AppendFlattened(var Output: TLandrixXmlXPathSequence;
  const Item: TLandrixXmlXPathItem; var Memo: Pointer; Atomized: Boolean);
var
  Stack: array of TFlattenFrame;
  M: PFindMemo;
  Top, J, Slot: Integer;
  It, Copied: TLandrixXmlXPathItem;
  Again: Boolean;
begin
  if Item.Kind <> xikArray then
  begin
    if Atomized then
      AtomizeItem(Item, Output)
    else
      LandrixXmlXPathAppend(Output, Item);
    Exit;
  end;
  { the array answers for the ones it holds (a bound one makes it bound) }
  CheckContainer(Item);
  if Memo = nil then
  begin
    New(M);
    M^.Keys := nil;
    M^.Starts := nil;
    M^.Stops := nil;
    M^.Count := 0;
    Memo := M;
  end;
  M := PFindMemo(Memo);
  Stack := nil;
  SetLength(Stack, 8);
  Top := -1;
  It := Item;
  while True do
  begin
    if It.Kind = xikArray then
    begin
      { an array: its items again if it was flattened before, else read
        from its first member }
      Again := False;
      if M^.Count > 0 then
      begin
        Slot := MemoSlot(M^, Pointer(ItemArray(It)));
        if M^.Keys[Slot] = Pointer(ItemArray(It)) then
        begin
          Again := True;
          CountCopies(M^.Stops[Slot] - M^.Starts[Slot] + 1);
          for J := M^.Starts[Slot] to M^.Stops[Slot] - 1 do
          begin
            { a copy: appending may move the items }
            Copied := Output.Items[J];
            LandrixXmlXPathAppend(Output, Copied);
          end;
        end;
      end;
      if not Again then
      begin
        Inc(Top);
        if Top = Length(Stack) then
          SetLength(Stack, 2 * Top);
        Stack[Top].A := ItemArray(It);
        Stack[Top].Index := -1;
        Stack[Top].Member := LandrixXmlXPathEmpty;
        Stack[Top].Next := 0;
        Stack[Top].Start := Output.Count;
      end;
    end
    else if Atomized then
      AtomizeItem(It, Output)
    else
      LandrixXmlXPathAppend(Output, It);
    { the next item: of the member being read, else of the next member,
      else the array is done (remembered) and its parent goes on }
    while Top >= 0 do
      if Stack[Top].Next < Stack[Top].Member.Count then
      begin
        It := Stack[Top].Member.Items[Stack[Top].Next];
        Inc(Stack[Top].Next);
        Break;
      end
      else
      begin
        Inc(Stack[Top].Index);
        if Stack[Top].Index >= Stack[Top].A.FCount then
        begin
          MemoPut(M^, Pointer(Stack[Top].A), Stack[Top].Start, Output.Count);
          Stack[Top].Member := LandrixXmlXPathEmpty;
          Stack[Top].A := nil;
          Dec(Top);
        end
        else
        begin
          CountCopies(1);
          Stack[Top].Member := ArrayMember(Stack[Top].A, Stack[Top].Index);
          Stack[Top].Next := 0;
        end;
      end;
    if Top < 0 then
      Break;
  end;
end;

{ the memo of AppendFlattened released }
procedure FreeFlattenMemo(var Memo: Pointer);
begin
  if Memo <> nil then
    Dispose(PFindMemo(Memo));
  Memo := nil;
end;

function TLandrixXmlXPathEvaluator.FlattenArrays(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Memo: Pointer;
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
  Memo := nil;
  try
    for I := 0 to S.Count - 1 do
      AppendFlattened(Result, S.Items[I], Memo, False);
  finally
    FreeFlattenMemo(Memo);
  end;
end;

function TLandrixXmlXPathEvaluator.FirstValue(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Memo: Pointer;
  Values: TLandrixXmlXPathSequence;
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  Values := LandrixXmlXPathEmpty;
  Memo := nil;
  try
    for I := 0 to S.Count - 1 do
    begin
      if S.Items[I].Kind <> xikArray then
      begin
        LandrixXmlXPathAppend(Result, S.Items[I]);
        Exit;
      end;
      AppendFlattened(Values, S.Items[I], Memo, True);
      if Values.Count > 0 then
      begin
        LandrixXmlXPathAppend(Result, Values.Items[0]);
        Exit;
      end;
    end;
  finally
    FreeFlattenMemo(Memo);
  end;
end;

{ The call or lookup in XPath 4.0 of the record Map with the key Key, which
  is no field of its type (section 4.15.1.3) }
procedure FailNoField(E: TLandrixXmlXPathEvaluator; const Map, Key: TLandrixXmlXPathItem);
var
  LocalName, Fields: string;
begin
  if not LandrixXmlXPathRecordType(E.LabelOf(Map), LocalName, Fields) then
    LocalName := LandrixXmlXPathSequenceTypeName(E.LabeledType(E.LabelOf(Map)))
  else
    LocalName := 'fn:' + LocalName;
  Fail('XPTY0004', 'the key "' + LandrixXmlEscapeForMessage(AtomicString(Key), 60) + '" is no field of ' +
    LocalName);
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
    begin
      if Xp40 and (LabelOf(Item) <> 0) then
        FailNoField(Self, Item, A.Items[0]);
      Result := LandrixXmlXPathEmpty;
    end
    else
      Result := SharedSequence(Result);
    Exit;
  end;
  K := A.Items[0];
  if K.Kind = xikUntypedAtomic then
    K := CastTo(K, xikInteger, False);
  { XPath 4.0: 1.0 too }
  if (K.Kind = xikDecimal) and Xp40 then
    K := CoerceValue(A, SingleAtomicType(xikInteger), 'the call of an array').Items[0];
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
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  I, J, L: Integer;

  procedure AddEntry(const Key: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence);
  begin
    if not B.Add(Key, Value, False) then
      Fail('XQDY0137', 'the key "' + LandrixXmlEscapeForMessage(StringOf(Key), 60) +
        '" occurs twice in a map constructor');
  end;

  procedure AddEntries(const Item: TLandrixXmlXPathItem);
  var
    E: Integer;
  begin
    if Item.Kind <> xikMap then
      Fail('XPTY0004', 'an entry of a map constructor without a key must be a map, not ' + KindName(Item.Kind));
    CheckContainer(Item);
    ItemMap(Item).GetEntries(Keys, Values);
    for E := 0 to Integer(Length(Values)) - 1 do
      AddEntry(Keys[E], Values[E]);
  end;

begin
  B := TMapBuilder.Create(Self);
  try
    I := 0;
    while I + 1 < Integer(Length(FNodes[Index].Children)) do
    begin
      if (FNodes[FNodes[Index].Children[I]].Kind = xakEmpty) and (FNodes[FNodes[Index].Children[I]].Op = 1) then
      begin
        { an expression without a key (XPath 4.0): maps, their entries; a
          JNode with a key is an entry, one without gives its value }
        V := Eval(FNodes[Index].Children[I + 1], Context, Position, Size, ContextItem);
        for J := 0 to V.Count - 1 do
          if V.Items[J].Kind <> xikJNode then
            AddEntries(V.Items[J])
          else
          begin
            CheckContainer(V.Items[J]);
            K := ItemJNode(V.Items[J]).Value;
            if ItemJNode(V.Items[J]).FKey.Kind <> xikNone then
              AddEntry(ItemJNode(V.Items[J]).FKey, K)
            else
              for L := 0 to K.Count - 1 do
                AddEntries(K.Items[L]);
          end;
        Inc(I, 2);
        Continue;
      end;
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
      AddEntry(K.Items[0], V);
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

{ the value S of a map or member of an array after Output: handed over
  if it is the first and has no spare room (an append to Output then
  makes a new array of items, see SharedSequence), else its items copied
  (counted) }
procedure AppendValue(var Output: TLandrixXmlXPathSequence; const S: TLandrixXmlXPathSequence);
begin
  if (Output.Count = 0) and (Integer(Length(S.Items)) = S.Count) then
    Output := S
  else
  begin
    CountCopies(S.Count);
    AppendAll(Output, S);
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
  if Xp40 then
    Base := JValues(Base);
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
        AppendValue(Output, CallContainer(Item, [SingleSeq(Keys.Items[J])], Xp10));
    end
    else if Item.Kind = xikMap then
    begin
      ItemMap(Item).GetEntries(MapKeys, Values);
      for J := 0 to Integer(Length(Values)) - 1 do
        AppendValue(Output, Values[J]);
    end
    else
    begin
      ArrayMembersOf(ItemArray(Item), Values);
      for J := 0 to Integer(Length(Values)) - 1 do
        AppendValue(Output, Values[J]);
    end;
  end;
end;

{ --- the functions of the map namespace ----------------------------------- }

type
  { map:merge: what a key in more than one map gives (option duplicates;
    use-any as use-first) }
  TMergeDuplicates = (mdReject, mdUseFirst, mdUseLast, mdCombine);

{ xs:string, exactly one: the type of the option duplicates }
function OptionStringType: TLandrixXmlXPathSequenceType;
begin
  Result.Kind := xtkAtomic;
  Result.AtomicType := xikString;
  Result.KindTest := xktAnyNode;
  Result.NamespaceUri := '';
  Result.LocalName := '';
  Result.ContentType := '';
  Result.Nilled := False;
  Result.ElementTest := False;
  Result.Occurrence := xocOne;
  Result.Declared := True;
  Result.Parts := nil;
end;

{ map:merge in XPath 4.0 with a function as the option duplicates: the
  value of a repeated key is what Combine makes of the values so far and
  the next one }
function TLandrixXmlXPathEvaluator.MergeWith40(const Maps: TLandrixXmlXPathSequence;
  const Combine: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
var
  B: TMapBuilder;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  Old: TLandrixXmlXPathSequence;
  I, J: Integer;
begin
  B := TMapBuilder.Create(Self);
  try
    for I := 0 to Maps.Count - 1 do
    begin
      CheckContainer(Maps.Items[I]);
      ItemMap(Maps.Items[I]).GetEntries(Keys, Values);
      for J := 0 to Integer(High(Keys)) do
        if B.Get(Keys[J], Old) then
          B.Add(Keys[J], CallFunctionItem(Combine, [Old, SharedSequence(Values[J])]), True)
        else
          B.Add(Keys[J], SharedSequence(Values[J]), False);
    end;
    Result := B.Freeze;
  finally
    B.Free;
  end;
end;

{ map:merge (F&O 3.1 section 17.1.1): the maps in order, a key in more
  than one map as the option duplicates says (its value converted to one
  xs:string by the function conversion rules, XPTY0004 otherwise;
  FOJS0005 for a value it does not know, also when no key repeats;
  other options are ignored): reject FOJS0003, use-first and use-any the
  first entry, use-last the last one, combine the values one after the
  other. The entries keep the place of the first occurrence of their key;
  use-last and combine take the key of the last occurrence (as map:put
  in the definition of the function). A first map much larger than the
  others gets the entries of the others put in (shared, not copied; the
  values combined for a key are collected first and put in once), a
  last map much larger than the others (map:merge((map:entry($k, $v),
  $m)) in a fold) the merged entries of the others in front;
  otherwise the result is built once. A map or function item as the
  value of duplicates is atomized (FOTY0013). Saxon difference:
  map-merge-option-code (Saxon reports XPTY0117 there). }
function TLandrixXmlXPathEvaluator.MergeMaps(const Maps, Options: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
var
  Policy: TMergeDuplicates;
  V, Old: TLandrixXmlXPathSequence;
  Text: TLandrixXmlUtf8;
  B, P: TMapBuilder;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  I, J: Integer;
  Rest: Int64;
  Exists: Boolean;
  Cur, Last: TLandrixXmlXPathItem;
  E: PMapEntry;
  Fields: TLandrixXmlXPathSequences;

  procedure Repeated(const K: TLandrixXmlXPathItem);
  begin
    Fail('FOJS0003', 'map:merge(): the key "' + LandrixXmlEscapeForMessage(StringOf(K), 60) +
      '" is in more than one map');
  end;

  { the entries of Map merged into B as the option says }
  procedure MergeInto(const Map: TLandrixXmlXPathItem);
  var
    K: TLandrixXmlXPathItems;
    S: TArrayMembers;
    N: Integer;
  begin
    ItemMap(Map).GetEntries(K, S);
    for N := 0 to Integer(Length(K)) - 1 do
      case Policy of
        mdReject:
          if not B.Add(K[N], S[N], False) then
            Repeated(K[N]);
        mdUseFirst:
          B.Add(K[N], S[N], False);
        mdUseLast:
          B.Add(K[N], S[N], True);
      else
        B.Combine(K[N], S[N]);
      end;
  end;

begin
  Policy := mdUseFirst;
  if Options.Count > 0 then
  begin
    CheckContainer(Options.Items[0]);
    { an option of another name is an error }
    if Xp40 then
      ReadRecord40(Options.Items[0], ['duplicates'], 'map:merge()', Fields);
    if ItemMap(Options.Items[0]).Get(StringItem(xikString, 'duplicates'), V) and not (Xp40 and (V.Count = 0)) then
    begin
      { XPath 4.0: a function that combines two values }
      if Xp40 and (V.Count = 1) and (V.Items[0].Kind in [xikFunction, xikMap]) then
      begin
        Result := MergeWith40(Maps, ConvertTo(V, ParsedType('function(item()*, item()*) as item()*'), 'map:merge()',
          False).Items[0]);
        Exit;
      end;
      { Saxon difference: map-merge-option-code (a map or function item
        is atomized here, FOTY0013) }
      V := ConvertTo(V, OptionStringType, 'map:merge()', False);
      Text := V.Items[0].Text;
      if Text = 'reject' then
        Policy := mdReject
      else if (Text = 'use-first') or (Text = 'use-any') then
        Policy := mdUseFirst
      else if Text = 'use-last' then
        Policy := mdUseLast
      else if Text = 'combine' then
        Policy := mdCombine
      else
        Fail('FOJS0005', 'map:merge(): the option duplicates cannot be "' + LandrixXmlEscapeForMessage(Text, 60) +
          '"');
    end;
  end;
  for I := 0 to Maps.Count - 1 do
    CheckContainer(Maps.Items[I]);
  if Maps.Count = 0 then
  begin
    Result := TMapValue.Empty;
    Exit;
  end;
  if Maps.Count = 1 then
  begin
    Result := Maps.Items[0];
    Exit;
  end;
  { the entries after the first map, counted only as far as the choice
    needs }
  Rest := 0;
  for I := 1 to Maps.Count - 1 do
  begin
    Inc(Rest, ItemMap(Maps.Items[I]).Count);
    if Rest * 32 > ItemMap(Maps.Items[0]).Count then
      Break;
  end;
  if Rest * 32 <= ItemMap(Maps.Items[0]).Count then
  begin
    { the first map persistent, the few other entries put in; with
      combine and use-last collected first (a value replaced there is
      not read: see TMapBuilder.Add), each key put in once }
    Cur := Maps.Items[0];
    P := nil;
    if Policy in [mdCombine, mdUseLast] then
      P := TMapBuilder.Create(Self);
    try
      for I := 1 to Maps.Count - 1 do
      begin
        ItemMap(Maps.Items[I]).GetEntries(Keys, Values);
        for J := 0 to Integer(Length(Keys)) - 1 do
          if Policy = mdUseLast then
            P.Add(Keys[J], Values[J], True)
          else if P <> nil then
          begin
            { combined in the builder, starting from the value in the
              first map }
            if not P.Get(Keys[J], V) and ItemMap(Cur).Get(Keys[J], Old) then
              P.Add(Keys[J], Old, False);
            P.Combine(Keys[J], Values[J]);
          end
          else
          begin
            Exists := ItemMap(Cur).Get(Keys[J], Old);
            if Exists and (Policy = mdReject) then
              Repeated(Keys[J]);
            if not Exists then
              Cur := ItemMap(Cur).Put(Keys[J], Values[J], Self);
          end;
      end;
      if P <> nil then
        for J := 0 to P.FCount - 1 do
          Cur := ItemMap(Cur).Put(P.FEntries[J].Key, P.FEntries[J].Value, Self);
    finally
      P.Free;
    end;
    Result := Cur;
    Exit;
  end;
  { the same for the last map }
  Last := Maps.Items[Maps.Count - 1];
  Rest := 0;
  for I := 0 to Maps.Count - 2 do
  begin
    Inc(Rest, ItemMap(Maps.Items[I]).Count);
    if Rest * 32 > ItemMap(Last).Count then
      Break;
  end;
  B := TMapBuilder.Create(Self);
  try
    if Rest * 32 <= ItemMap(Last).Count then
    begin
      { the others merged, then put in front of the last map, which
        stays persistent, from the last entry to the first }
      for I := 0 to Maps.Count - 2 do
        MergeInto(Maps.Items[I]);
      Cur := Last;
      for J := B.Count - 1 downto 0 do
      begin
        E := ItemMap(Last).FindEntry(B.FEntries[J].KeyClass, B.FEntries[J].Form, B.FEntries[J].Hash);
        if E <> nil then
        begin
          case Policy of
            mdReject:
              Repeated(E^.Key);
            mdUseLast:
              B.Add(E^.Key, E^.Value, True);
            mdCombine:
              B.Combine(E^.Key, E^.Value);
          end;
          Cur := ItemMap(Cur).Remove(E^.Key);
        end;
        Cur := ItemMap(Cur).PutFront(B.FEntries[J].Key, B.FEntries[J].Value, Self);
      end;
      Result := Cur;
      Exit;
    end;
    for I := 0 to Maps.Count - 1 do
      MergeInto(Maps.Items[I]);
    Result := B.Freeze;
  finally
    B.Free;
  end;
end;

{ map:find (F&O 3.1 section 17.1.7): an array of the values of the key in
  every map within Input, at any depth (in the values of maps and the
  members of arrays): Input in order, of a map the value of the key and
  what it holds first, then what the other values in their order hold
  (the definition of the function completes one entry before the next). Without recursion:
  a stack of the values of the containers being searched, each read in
  place (the value and the item reached; the items of a flat array as
  one value). A container met again (a
  value shared within Input) gives the members it gave the first time,
  shared, without being searched again, so the work is bounded by the
  distinct containers and the size of the result. }
function TLandrixXmlXPathEvaluator.FindInMaps(const Input: TLandrixXmlXPathSequence;
  const Key: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
var
  B: TArrayBuilder;
  Frames: TFindFrames;
  ValueAt, ItemAt, Starts, HitAt: TFindIntegers;
  Containers: TFindPointers;
  Memo: TFindMemo;
  Top, I, Slot, Start, Hit: Integer;
  It: TLandrixXmlXPathItem;
  E: PMapEntry;
  Values: TArrayMembers;
  KeyClass: AnsiChar;
  Form: TLandrixXmlUtf8;
  Hash: Cardinal;
  Id: Pointer;
begin
  KeyForm(Key, Xp40, KeyClass, Form);
  Hash := FormHash(KeyClass, Form);
  Frames := nil;
  ValueAt := nil;
  ItemAt := nil;
  Starts := nil;
  HitAt := nil;
  Containers := nil;
  Memo.Keys := nil;
  Memo.Starts := nil;
  Memo.Stops := nil;
  Memo.Count := 0;
  SetLength(Frames, 8);
  SetLength(ValueAt, 8);
  SetLength(ItemAt, 8);
  SetLength(Starts, 8);
  SetLength(HitAt, 8);
  SetLength(Containers, 8);
  Top := 0;
  SetLength(Frames[0], 1);
  Frames[0][0] := Input;
  ValueAt[0] := 0;
  ItemAt[0] := 0;
  HitAt[0] := -1;
  Containers[0] := nil;
  B := TArrayBuilder.Create(Self);
  try
    while Top >= 0 do
    begin
      if ValueAt[Top] >= Length(Frames[Top]) then
      begin
        { a container searched: what it gave remembered }
        if Containers[Top] <> nil then
          MemoPut(Memo, Containers[Top], Starts[Top], B.Count);
        Frames[Top] := nil;
        Dec(Top);
        Continue;
      end;
      { XPath 4.0: the value of the key, reached in entry order }
      if ValueAt[Top] = HitAt[Top] then
      begin
        B.Add(Frames[Top][ValueAt[Top]]);
        HitAt[Top] := -1;
      end;
      if ItemAt[Top] >= Frames[Top][ValueAt[Top]].Count then
      begin
        { a value read to its end: its items counted as work }
        CountCopies(Frames[Top][ValueAt[Top]].Count);
        Inc(ValueAt[Top]);
        ItemAt[Top] := 0;
        Continue;
      end;
      It := Frames[Top][ValueAt[Top]].Items[ItemAt[Top]];
      Inc(ItemAt[Top]);
      if not (It.Kind in [xikMap, xikArray]) then
        Continue;
      CheckContainer(It);
      Id := Pointer(It.Payload);
      if Memo.Count > 0 then
      begin
        Slot := MemoSlot(Memo, Id);
        if Memo.Keys[Slot] = Id then
        begin
          for I := Memo.Starts[Slot] to Memo.Stops[Slot] - 1 do
            B.AddAgain(I);
          Continue;
        end;
      end;
      Start := B.Count;
      Hit := -1;
      { what to search next: the values of the map, the members of the
        array, read where they are }
      if It.Kind = xikMap then
      begin
        E := ItemMap(It).FindEntry(KeyClass, Form, Hash);
        if Xp40 then
        begin
          if E <> nil then
            Hit := ItemMap(It).PlaceOf(E);
          E := nil;
        end;
        { XPath 3.1, as Saxon: the value of the key first }
        if E <> nil then
          B.Add(E^.Value);
        ItemMap(It).GetValues(E, Values);
      end
      else if (ItemArray(It).FRoot = nil) and (ItemArray(It).FCount > 0) then
      begin
        { the items of a flat array read where they are, as one value }
        Values := nil;
        SetLength(Values, 1);
        Values[0].Items := ItemArray(It).FItems;
        Values[0].Count := ItemArray(It).FEnds[ItemArray(It).FCount - 1];
      end
      else
        ArrayMembersOf(ItemArray(It), Values);
      CountCopies(Integer(Length(Values)));
      if Length(Values) > 0 then
      begin
        Inc(Top);
        if Top = Length(Frames) then
        begin
          SetLength(Frames, 2 * Top);
          SetLength(ValueAt, 2 * Top);
          SetLength(ItemAt, 2 * Top);
          SetLength(Starts, 2 * Top);
          SetLength(HitAt, 2 * Top);
          SetLength(Containers, 2 * Top);
        end;
        Frames[Top] := Values;
        ValueAt[Top] := 0;
        ItemAt[Top] := 0;
        Starts[Top] := Start;
        HitAt[Top] := Hit;
        Containers[Top] := Id;
      end
      else
        MemoPut(Memo, Id, Start, B.Count);
    end;
    Result := B.Freeze;
  finally
    B.Free;
  end;
end;

{ The functions of the map namespace (F&O 3.1 section 17.1), the
  arguments converted to their declared types; maps read by this
  evaluator only (FOER0000), made with it (nodes and function items
  among the values bind the result to it). }
function TLandrixXmlXPathEvaluator.CallMapFunction(Id: TLandrixXmlXPathFunctionId;
  const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  M: TMapValue;
  Item, Next: TLandrixXmlXPathItem;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  CallArgs: array of TLandrixXmlXPathSequence;
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  M := nil;
  if not (Id in [xfnMapMerge, xfnMapFind, xfnMapEntry]) then
  begin
    CheckContainer(Args[0].Items[0]);
    M := ItemMap(Args[0].Items[0]);
  end;
  case Id of
    xfnMapMerge:
      begin
        if Length(Args) > 1 then
          Item := MergeMaps(Args[0], Args[1])
        else
          Item := MergeMaps(Args[0], LandrixXmlXPathEmpty);
        { one of the maps as it is, if the others are empty }
        Result := SingleSeq(Unlabeled(Item));
      end;
    xfnMapSize:
      Result := SingleSeq(IntegerItemOf(M.Count));
    xfnMapKeys:
      begin
        M.GetEntries(Keys, Values);
        Result.Items := Keys;
        Result.Count := Integer(Length(Keys));
      end;
    xfnMapContains:
      Result := SingleSeq(BooleanItem(M.Contains(Args[1].Items[0])));
    xfnMapGet:
      if M.Get(Args[1].Items[0], Result) then
        Result := SharedSequence(Result)
      { XPath 4.0: a default }
      else if Length(Args) > 2 then
        Result := Args[2];
    xfnMapFind:
      Result := SingleSeq(FindInMaps(Args[0], Args[1].Items[0]));
    xfnMapPut:
      Result := SingleSeq(M.Put(Args[1].Items[0], Args[2], Self));
    xfnMapEntry:
      begin
        Item := TMapValue.Empty;
        Result := SingleSeq(ItemMap(Item).Put(Args[0].Items[0], Args[1], Self));
      end;
    xfnMapRemove:
      begin
        Item := Args[0].Items[0];
        for I := 0 to Args[1].Count - 1 do
        begin
          Next := ItemMap(Item).Remove(Args[1].Items[I]);
          Item := Next;
        end;
        Result := SingleSeq(Unlabeled(Item));
      end;
  else
    { map:for-each: the coerced action on each entry in order }
    CallArgs := nil;
    SetLength(CallArgs, 2);
    { the position too in XPath 4.0 }
    if Xp40 then
      SetLength(CallArgs, 3);
    M.GetEntries(Keys, Values);
    for I := 0 to Integer(Length(Keys)) - 1 do
    begin
      CallArgs[0] := SingleSeq(Keys[I]);
      CallArgs[1] := OwnSequence(Values[I]);
      if Length(CallArgs) > 2 then
        CallArgs[2] := SingleSeq(IntegerItemOf(Int64(I) + 1));
      AppendAll(Result, CallFunctionItem(Args[1].Items[0], CallArgs));
    end;
  end;
end;

{ --- the functions of the array namespace --------------------------------- }

{ the xs:integer Item as a position of an array from 1 to Limit, numbered from 0
  (FOAY0001 outside, also beyond Int64) }
function ArrayPosition(const Item: TLandrixXmlXPathItem; Limit: Int64): Integer;
var
  V: Int64;
begin
  if not LandrixXmlDecimalTryToInt64(ItemDecimal(Item), V) or (V < 1) or (V > Limit) then
    Fail('FOAY0001', 'array index ' + LandrixXmlUtf8ToString(LandrixXmlFormatDecimal(ItemDecimal(Item))) +
      ' out of bounds (1 to ' + IntToStr(Limit) + ')');
  Result := Integer(V - 1);
end;

{ P[0 .. Count - 1] in ascending order without repetitions (a merge sort
  from the bottom up, without recursion); Count becomes their number }
procedure SortPositions(var P: TArrayPositions; var Count: Integer);
var
  Work, Swap: TArrayPositions;
  Width, Lo, Mid, Hi, L, R, K, I, N: Integer;
begin
  Work := nil;
  Swap := nil;
  SetLength(Work, Count);
  Width := 1;
  while Width < Count do
  begin
    Lo := 0;
    while Lo < Count do
    begin
      { clamped before the sum could pass MaxInt }
      if Width >= Count - Lo then
        Mid := Count
      else
        Mid := Lo + Width;
      if Width >= Count - Mid then
        Hi := Count
      else
        Hi := Mid + Width;
      L := Lo;
      R := Mid;
      K := Lo;
      while (L < Mid) and (R < Hi) do
      begin
        if P[R] < P[L] then
        begin
          Work[K] := P[R];
          Inc(R);
        end
        else
        begin
          Work[K] := P[L];
          Inc(L);
        end;
        Inc(K);
      end;
      while L < Mid do
      begin
        Work[K] := P[L];
        Inc(L);
        Inc(K);
      end;
      while R < Hi do
      begin
        Work[K] := P[R];
        Inc(R);
        Inc(K);
      end;
      Lo := Hi;
    end;
    Swap := P;
    P := Work;
    Work := Swap;
    if Width > Count div 2 then
      Width := Count
    else
      Width := Width * 2;
  end;
  N := 0;
  for I := 0 to Count - 1 do
    if (N = 0) or (P[I] <> P[N - 1]) then
    begin
      P[N] := P[I];
      Inc(N);
    end;
  Count := N;
end;

{ The functions of the array namespace (F&O 3.1 section 17.3), the
  arguments converted to their declared types; arrays read by this
  evaluator only (FOER0000), made with it (nodes and function items in
  new members bind the result to it). Members are shared, not copied,
  where they go into the result unchanged; callbacks get a copy. }
function TLandrixXmlXPathEvaluator.CallArrayFunction(Id: TLandrixXmlXPathFunctionId;
  const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  A, A2: TArrayValue;
  M, M2: TArrayMembers;
  Bindings: TMemberBindings;
  Positions: TArrayPositions;
  CallArgs, Keys: TLandrixXmlXPathSequences;
  Coll: TLandrixXmlXPathCollation;
  Order: TLandrixXmlXPathIntArray;
  Builder: TArrayBuilder;
  R, Acc, Key: TLandrixXmlXPathSequence;
  I, Start, Count, N: Integer;
  Length64: Int64;
begin
  Result := LandrixXmlXPathEmpty;
  Order := nil;
  if Id = xfnArrayJoin then
  begin
    for I := 0 to Args[0].Count - 1 do
      CheckContainer(Args[0].Items[I]);
    Result := SingleSeq(JoinArrays(Args[0]));
    Exit;
  end;
  if Id = xfnArrayFlatten then
  begin
    { the arrays at any depth, without recursion (FlattenArrays) }
    Result := FlattenArrays(Args[0]);
    Exit;
  end;
  CheckContainer(Args[0].Items[0]);
  A := ItemArray(Args[0].Items[0]);
  case Id of
    xfnArraySize:
      Result := SingleSeq(IntegerItemOf(A.Count));
    xfnArrayGet:
      { XPath 4.0: a default for a position that is not there }
      if (Length(Args) > 2) and (not LandrixXmlDecimalTryToInt64(ItemDecimal(Args[1].Items[0]), Length64) or
        (Length64 < 1) or (Length64 > A.Count)) then
        Result := Args[2]
      else
        Result := A.Get(ArrayPosition(Args[1].Items[0], A.Count));
    xfnArrayPut:
      Result := SingleSeq(A.Put(ArrayPosition(Args[1].Items[0], A.Count), Args[2], Self));
    xfnArrayAppend:
      Result := SingleSeq(A.Append(Args[1], Self));
    xfnArraySubarray:
      begin
        { the start from 1 to the size + 1; the length not negative
          (FOAY0002) and not past the end (FOAY0001), as the start }
        Start := ArrayPosition(Args[1].Items[0], Int64(A.Count) + 1);
        Count := A.Count - Start;
        { () only in XPath 4.0 }
        if (Length(Args) > 2) and (Args[2].Count > 0) then
        begin
          if LandrixXmlDecimalSign(ItemDecimal(Args[2].Items[0])) < 0 then
            Fail('FOAY0002', 'array:subarray(): the length ' +
              LandrixXmlUtf8ToString(LandrixXmlFormatDecimal(ItemDecimal(Args[2].Items[0]))) + ' is negative');
          if not LandrixXmlDecimalTryToInt64(ItemDecimal(Args[2].Items[0]), Length64) or
            (Length64 > Int64(A.Count) - Start) then
            Fail('FOAY0001', 'array:subarray(): the length ' +
              LandrixXmlUtf8ToString(LandrixXmlFormatDecimal(ItemDecimal(Args[2].Items[0]))) +
              ' goes past the end of the array (size ' + IntToStr(A.Count) + ')');
          Count := Integer(Length64);
        end;
        Result := SingleSeq(A.SubArray(Start, Count));
      end;
    xfnArrayRemove:
      begin
        Positions := nil;
        SetLength(Positions, Args[1].Count);
        for I := 0 to Args[1].Count - 1 do
          Positions[I] := ArrayPosition(Args[1].Items[I], A.Count);
        N := Args[1].Count;
        SortPositions(Positions, N);
        Result := SingleSeq(A.RemoveAt(Positions, N));
      end;
    xfnArrayInsertBefore:
      Result := SingleSeq(A.InsertBefore(ArrayPosition(Args[1].Items[0], Int64(A.Count) + 1), Args[2], Self));
    xfnArrayHead:
      begin
        if A.Count = 0 then
          Fail('FOAY0001', 'array:head(): the array is empty');
        Result := A.Get(0);
      end;
    xfnArrayTail:
      begin
        if A.Count = 0 then
          Fail('FOAY0001', 'array:tail(): the array is empty');
        Result := SingleSeq(A.SubArray(1, A.Count - 1));
      end;
    xfnArrayReverse:
      Result := SingleSeq(A.Reverse);
    xfnArrayFoldLeft, xfnArrayFoldRight:
      begin
        { the callback on each member in order (from the end for
          fold-right), in a loop }
        ArrayMembersOf(A, M);
        CallArgs := nil;
        SetLength(CallArgs, 2);
        Acc := Args[1];
        for I := 0 to A.Count - 1 do
        begin
          if Id = xfnArrayFoldLeft then
          begin
            CallArgs[0] := Acc;
            CallArgs[1] := OwnSequence(M[I]);
          end
          else
          begin
            CallArgs[0] := OwnSequence(M[A.Count - 1 - I]);
            CallArgs[1] := Acc;
          end;
          Acc := CallFunctionItem(Args[2].Items[0], CallArgs);
        end;
        Result := Acc;
      end;
  else
    { the functions that make an array of members or of the results of a
      callback }
    if Id = xfnArrayForEachPair then
    begin
      { only the members of both arrays up to the end of the shorter one }
      CheckContainer(Args[1].Items[0]);
      A2 := ItemArray(Args[1].Items[0]);
      N := A.Count;
      if A2.Count < N then
        N := A2.Count;
      M := nil;
      M2 := nil;
      Bindings := nil;
      SetLength(M, N);
      SetLength(M2, N);
      GetMembers(A, 0, N, M, Bindings, 0);
      GetMembers(A2, 0, N, M2, Bindings, 0);
    end
    else
      ArrayMembersAndBindings(A, M, Bindings);
    Builder := TArrayBuilder.Create(Self);
    try
      CallArgs := nil;
      case Id of
        xfnArrayForEach:
          begin
            { the position too in XPath 4.0 (also below) }
            SetLength(CallArgs, 1 + Ord(Xp40));
            for I := 0 to A.Count - 1 do
            begin
              CallArgs[0] := OwnSequence(M[I]);
              if Length(CallArgs) > 1 then
                CallArgs[1] := SingleSeq(IntegerItemOf(Int64(I) + 1));
              Builder.Add(CallFunctionItem(Args[1].Items[0], CallArgs));
            end;
          end;
        xfnArrayFilter:
          begin
            SetLength(CallArgs, 1 + Ord(Xp40));
            for I := 0 to A.Count - 1 do
            begin
              CallArgs[0] := OwnSequence(M[I]);
              if Length(CallArgs) > 1 then
                CallArgs[1] := SingleSeq(IntegerItemOf(Int64(I) + 1));
              R := CallFunctionItem(Args[1].Items[0], CallArgs);
              { the callback's result type is xs:boolean (coerced), in
                XPath 4.0 xs:boolean? }
              if (R.Count = 0) and Xp40 then
                Continue;
              if (R.Count <> 1) or (R.Items[0].Kind <> xikBoolean) then
                Fail('XPTY0004', 'array:filter(): the function must return one xs:boolean');
              if ItemBoolean(R.Items[0]) then
                Builder.AddMember(M[I], BindingAt(Bindings, I), A.Owner, A.ContextOwner);
            end;
          end;
        xfnArrayForEachPair:
          begin
            { up to the end of the shorter array (N) }
            SetLength(CallArgs, 2 + Ord(Xp40));
            for I := 0 to N - 1 do
            begin
              CallArgs[0] := OwnSequence(M[I]);
              CallArgs[1] := OwnSequence(M2[I]);
              if Length(CallArgs) > 2 then
                CallArgs[2] := SingleSeq(IntegerItemOf(Int64(I) + 1));
              Builder.Add(CallFunctionItem(Args[2].Items[0], CallArgs));
            end;
          end;
      else
        { array:sort: the members in the order of their keys (as
          fn:sort), the members shared }
        Coll := FExpr.Collation;
        if Length(Args) > 1 then
          Coll := SortCollation(Args[1], 'array:sort()');
        Key := LandrixXmlXPathEmpty;
        if Length(Args) > 2 then
          Key := Args[2];
        Keys := nil;
        SetLength(Keys, A.Count);
        for I := 0 to A.Count - 1 do
          Keys[I] := SortKey(SharedSequence(M[I]), Key, Coll);
        Order := SortOrder(Keys);
        for I := 0 to A.Count - 1 do
          Builder.AddMember(M[Order[I]], BindingAt(Bindings, Order[I]), A.Owner, A.ContextOwner);
      end;
      Result := SingleSeq(Builder.Freeze);
    finally
      Builder.Free;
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

{ What the tests cannot see through XPath: the form of a map or array
  (flat, trie, vector, view), keys whose hashes collide (forced in this
  thread), and the work of the functions of the map and array
  namespaces (CopiedCount). Everything else about maps and arrays is
  tested through XPath (tests/LandrixXmlTestXPathMaps.pas). }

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

function CheckOne(Value: Int64): TLandrixXmlXPathSequence;
begin
  Result := SingleSeq(IntegerItemOf(Value));
end;

{ maps whose keys share their hash (in this thread only: all bits of
  the hash cleared, one hash for every key, then all but two, four
  hashes), so that the trie has buckets of colliding keys: put,
  replaced, looked up, removed down to a flat map, built }
procedure CheckCollisions(C: TSelfCheck);
var
  M, Old: TLandrixXmlXPathItem;
  B: TMapBuilder;
  V: TLandrixXmlXPathSequence;
  I, Round, Size: Integer;
  Ok: Boolean;
  What: string;
  Saved: Cardinal;
begin
  Saved := CollisionClear;
  try
    for Round := 0 to 1 do
    begin
      if Round = 0 then
        CollisionClear := $FFFFFFFF
      else
        CollisionClear := $FFFFFFFC;
      What := 'collisions (round ' + IntToStr(Round) + '): ';
      M := TMapValue.Empty;
      for I := 1 to 40 do
        M := ItemMap(M).Put(IntegerItemOf(I), CheckOne(I), nil);
      C.Expect((ItemMap(M).Count = 40) and not ItemMap(M).IsFlat, What + '40 keys are a trie');
      C.Expect(CheckKeys(M) = CheckUpto(40), What + 'the order');
      Ok := True;
      for I := 1 to 40 do
        if CheckValue(M, IntegerItemOf(I)) <> I then
          Ok := False;
      C.Expect(Ok, What + 'every key');
      C.Expect(not ItemMap(M).Contains(IntegerItemOf(41)), What + 'a missing key');
      Old := M;
      M := ItemMap(M).Put(IntegerItemOf(7), CheckOne(-7), nil);
      C.Expect((ItemMap(M).Count = 40) and (CheckKeys(M) = CheckUpto(40)), What + 'a replaced key keeps its place');
      C.Expect((CheckValue(M, IntegerItemOf(7)) = -7) and (CheckValue(Old, IntegerItemOf(7)) = 7),
        What + 'the new value, the map before unchanged');
      C.Expect(ItemMap(M).Remove(IntegerItemOf(99)).Payload = M.Payload, What + 'removing a missing key');
      for I := 40 downto 1 do
      begin
        M := ItemMap(M).Remove(IntegerItemOf(I));
        Size := ItemMap(M).Count;
        C.Expect(Size = I - 1, What + 'the count after removing ' + IntToStr(I));
        C.Expect(ItemMap(M).IsFlat = (Size <= 16), What + 'flat at ' + IntToStr(Size));
        if (Size = 16) or (Size = 17) or (Size = 30) then
          C.Expect(CheckKeys(M) = CheckUpto(Size), What + 'the keys after the removals to ' + IntToStr(Size));
      end;
      B := TMapBuilder.Create(nil);
      try
        for I := 1 to 40 do
          B.Add(IntegerItemOf(I), CheckOne(I), False);
        C.Expect(not B.Add(IntegerItemOf(5), CheckOne(-5), False), What + 'the builder finds a key');
        B.Combine(IntegerItemOf(6), CheckOne(-6));
        C.Expect(B.Get(IntegerItemOf(6), V) and (V.Count = 2), What + 'the builder combines');
        M := B.Freeze;
      finally
        B.Free;
      end;
      C.Expect((CheckKeys(M) = CheckUpto(40)) and (CheckValue(M, IntegerItemOf(40)) = 40),
        What + 'a map of the builder');
    end;
  finally
    CollisionClear := Saved;
  end;
end;

{ a tree, a static context of the Saxon profile with the prefixes map
  and array and the variable $a, an evaluator }
type
  TCheckXPath = class
  public
    C: TSelfCheck;
    Tree: TLandrixXmlXPathTree;
    Context: TLandrixXmlXPathStaticContext;
    Evaluator: TLandrixXmlXPathEvaluator;
    SlotA: Integer;
    constructor Create(Check: TSelfCheck);
    destructor Destroy; override;
    { the value of Expr ('' and a failure on an error) }
    function Value(const Expr: string): TLandrixXmlXPathSequence;
    { the one map or array Expr gives (an empty array on an error) }
    function Container(const Expr: string): TLandrixXmlXPathItem;
    { Expr gives Want and copies at most Limit (CopiedCount) }
    procedure Run(const Expr, Want: string; Limit: Int64);
    { Expr gives the items of Value themselves, not a copy of them }
    procedure Shares(const Expr: string; const Value: TLandrixXmlXPathSequence);
  end;

constructor TCheckXPath.Create(Check: TSelfCheck);
begin
  inherited Create;
  C := Check;
  Tree := TLandrixXmlXPathTree.Create;
  Context := TLandrixXmlXPathStaticContext.Create;
  Tree.LoadFromUtf8('<r/>');
  Context.Profile := xppXPath31;
  Context.AddNamespace('map', 'http://www.w3.org/2005/xpath-functions/map');
  Context.AddNamespace('array', 'http://www.w3.org/2005/xpath-functions/array');
  SlotA := Context.DeclareVariable('a');
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  Evaluator.SetGlobalCount(Context.VariableCount);
end;

destructor TCheckXPath.Destroy;
begin
  Evaluator.Free;
  Context.Free;
  Tree.Free;
  inherited Destroy;
end;

function TCheckXPath.Value(const Expr: string): TLandrixXmlXPathSequence;
var
  X: TLandrixXmlXPathExpression;
begin
  Result := LandrixXmlXPathEmpty;
  try
    X := TLandrixXmlXPathExpression.Create(LandrixXmlStringToUtf8(Expr), Context);
    try
      Result := Evaluator.EvaluateSequence(X, 0);
    finally
      X.Free;
    end;
  except
    on E: Exception do
      C.Expect(False, Expr + ': ' + E.Message);
  end;
end;

function TCheckXPath.Container(const Expr: string): TLandrixXmlXPathItem;
var
  S: TLandrixXmlXPathSequence;
begin
  S := Value(Expr);
  if (S.Count = 1) and (S.Items[0].Kind in [xikMap, xikArray]) then
    Result := S.Items[0]
  else
  begin
    C.Expect(False, Expr + ': no map or array');
    Result := TArrayValue.Empty;
  end;
end;

procedure TCheckXPath.Shares(const Expr: string; const Value: TLandrixXmlXPathSequence);
var
  X: TLandrixXmlXPathExpression;
  Got: TLandrixXmlXPathSequence;
begin
  Got := LandrixXmlXPathEmpty;
  try
    X := TLandrixXmlXPathExpression.Create(LandrixXmlStringToUtf8(Expr), Context);
    try
      Got := Evaluator.EvaluateShared(X, 0);
    finally
      X.Free;
    end;
  except
    on E: Exception do
      C.Expect(False, Expr + ': ' + E.Message);
  end;
  C.Expect((Got.Count = Value.Count) and (Pointer(Got.Items) = Pointer(Value.Items)), 'work: ' + Expr +
    ' shares the value');
end;

procedure TCheckXPath.Run(const Expr, Want: string; Limit: Int64);
var
  X: TLandrixXmlXPathExpression;
  Copied: Int64;
  Got: string;
begin
  Copied := CopiedCount;
  try
    X := TLandrixXmlXPathExpression.Create(LandrixXmlStringToUtf8(Expr), Context);
    try
      Got := LandrixXmlUtf8ToString(Evaluator.EvaluateStringUtf8(X, 0));
    finally
      X.Free;
    end;
  except
    on E: Exception do
      Got := 'error ' + E.Message;
  end;
  Copied := CopiedCount - Copied;
  { "error CODE": an error whose message names the code }
  C.Expect((Got = Want) or ((Copy(Want, 1, 6) = 'error ') and (Copy(Got, 1, 6) = 'error ') and
    (Pos(Copy(Want, 7, MaxInt), Got) > 0)), 'work: ' + Expr + ' gives ' + Got);
  C.Expect(Copied <= Limit, 'work: ' + Expr + ' copies ' + IntToStr(Copied));
end;

{ the form of maps and arrays made through XPath: a map flat up to 16
  entries, a trie above and flat again below; an array flat up to 32
  members of up to 64 items together, a vector above, a large part of a
  vector a view of it, a small one copied }
procedure CheckForms(C: TSelfCheck);
var
  X: TCheckXPath;
  M: TLandrixXmlXPathItem;

  function MapFlat(const Expr: string): Boolean;
  begin
    M := X.Container(Expr);
    Result := (M.Kind = xikMap) and ItemMap(M).IsFlat;
  end;

  function ArrayFlat(const Expr: string): Boolean;
  begin
    M := X.Container(Expr);
    Result := (M.Kind = xikArray) and ItemArray(M).IsFlat;
  end;

  function IsView(const Expr: string): Boolean;
  begin
    M := X.Container(Expr);
    Result := (M.Kind = xikArray) and not ItemArray(M).IsFlat and
      ((ItemArray(M).FOffset > 0) or (ItemArray(M).FCount < ItemArray(M).FSize));
  end;

begin
  X := TCheckXPath.Create(C);
  try
    X.Evaluator.BindValue(X.SlotA, SingleSeq(X.Container('map:merge((1 to 17) ! map{.: .})')));
    C.Expect(MapFlat('map:remove($a, 17)'), 'forms: 16 entries are flat');
    C.Expect(not MapFlat('$a'), 'forms: 17 entries are a trie');
    C.Expect(MapFlat('map:remove($a, 5)'), 'forms: a trie of 16 entries after a removal is flat');
    C.Expect(not MapFlat('map:put(map:remove($a, 5), 5, 5)'), 'forms: a trie again');
    C.Expect(MapFlat('fold-left(1 to 16, map{}, function($m, $i) { map:put($m, $i, $i) })'), 'forms: 16 puts');
    C.Expect(not MapFlat('fold-left(1 to 17, map{}, function($m, $i) { map:put($m, $i, $i) })'), 'forms: 17 puts');
    C.Expect(ArrayFlat('array{1 to 32}'), 'forms: 32 members are flat');
    C.Expect(not ArrayFlat('array{1 to 33}'), 'forms: 33 members are a vector');
    C.Expect(not ArrayFlat('array:append(array{1 to 32}, 33)'), 'forms: 32 members and one appended');
    C.Expect(ArrayFlat('[1 to 64]'), 'forms: 64 items are flat');
    C.Expect(not ArrayFlat('[1 to 65]'), 'forms: 65 items are a vector');
    C.Expect(not ArrayFlat('array:append([1 to 60], 1 to 5)'), 'forms: 65 items after an append');
    C.Expect(ArrayFlat('array:remove(array{1 to 33}, 1)'), 'forms: 32 members after a removal are flat');
    X.Evaluator.BindValue(X.SlotA, SingleSeq(X.Container('array{1 to 1000}')));
    C.Expect(IsView('array:subarray($a, 2, 900)'), 'forms: a large part is a view');
    C.Expect(IsView('array:tail($a)'), 'forms: the tail is a view');
    C.Expect(IsView('array:remove($a, 1000)'), 'forms: without the last member: a view');
    C.Expect(IsView('array:remove($a, 999 to 1000)'), 'forms: without the last members: a view');
    C.Expect(IsView('array:tail(array:tail($a))'), 'forms: a view of a view');
    C.Expect(not IsView('array:subarray($a, 2, 200)'), 'forms: a part of less than a quarter is copied');
    C.Expect(ArrayFlat('array:subarray($a, 2, 20)'), 'forms: a small part is copied');
    C.Expect(not IsView('array:join(($a, [1]))'), 'forms: an array joined to the vector');
    C.Expect(IsView('array:insert-before(array:subarray($a, 1, 900), 900, 0)'),
      'forms: inserted near the end of a view: the start shared');
    C.Expect(IsView('array:remove($a, 999)'), 'forms: without the member before the last: the start shared');
    M := X.Container('fold-left(1 to 800, $a, function($a, $i) { array:remove($a, array:size($a) - 1) })');
    C.Expect((M.Kind = xikArray) and (ItemArray(M).FCount = 200) and (ItemArray(M).FSize < 4 * 200),
      'forms: removals before the last member that shrink the array copy it');
    C.Expect(ArrayFlat('fold-left(1 to 990, $a, function($a, $i) { array:remove($a, array:size($a) - 1) })'),
      'forms: down to 10 members by removals before the last member: flat');
    X.Evaluator.BindValue(X.SlotA, LandrixXmlXPathEmpty);
    { the last position of an array of MaxInt members (subarray and
      insert-before take the size + 1) }
    C.Expect(ArrayPosition(X.Value('2147483648').Items[0], Int64(MaxInt) + 1) = MaxInt,
      'positions: the size + 1 of an array of MaxInt members');
    C.Expect(ArrayPosition(X.Value('2147483647').Items[0], MaxInt) = MaxInt - 1,
      'positions: the last member of an array of MaxInt members');
  finally
    X.Free;
  end;
end;

{ the work of the functions of the map and array namespaces through
  XPath stays linear: CopiedCount (entries, members and items copied,
  values read, counts of bound members read) of each expression below
  a bound far under what a copy per step would give }
procedure CheckXPathWork(C: TSelfCheck);
var
  X: TCheckXPath;
  Item: TLandrixXmlXPathItem;
  V: TLandrixXmlXPathSequence;
  Copied: Int64;
begin
  X := TCheckXPath.Create(C);
  try
    { 100,000 map:put, map:merge of 100,000 maps, then 100,000 map:remove }
    X.Run('map:size(fold-left(1 to 100000, map{}, function($m, $i) { map:put($m, $i, $i) }))', '100000',
      Int64(100000) * 200);
    X.Run('map:size(fold-left(1 to 100000, map:merge((1 to 100000) ! map{.:.}), ' +
      'function($m, $i) { map:remove($m, $i) }))', '0', Int64(100000) * 300);
    { combined into one key 100,000 times (a copy or a read of the value
      each time: 5 * 10^9) }
    X.Run('count(map:merge((1 to 100000) ! map{1:.}, map{''duplicates'':''combine''})?1)', '100000',
      Int64(100000) * 20);
    { use-first: the values not taken are not copied (10^6) }
    X.Run('let $m := map{''k'': 1 to 1000} return count(map:merge((1 to 1000) ! $m)?k)', '1000', 100000);
    { a large first map and 3,000 small ones: the values of one key
      collected and put in once (4.5 * 10^6) }
    X.Run('let $big := map:merge((1 to 100000) ! map{.:.}) return count(map:merge(($big, (1 to 3000) ! map{7:.}), ' +
      'map{''duplicates'':''combine''})(7))', '3001', 1000000);
    { map:find in a value shared 2^30 times (each part searched once; ?*
      copies the 65,536 values found) }
    X.Run('count(map:find(fold-left(1 to 30, map{}, function($a, $i) { [$a, $a] }), ''k'')?*)', '0', 10000);
    X.Run('count(map:find(fold-left(1 to 16, map{''k'': 1}, function($a, $i) { [$a, $a] }), ''k'')?*)', '65536',
      300000);
    { map:find reads every item of the values once (counted as work: here
      the 200 * 1,000 items of the pads, which it does not copy), and a
      member it gives again is shared with its binding (a copy each time,
      or a read of it in the result: 10^6) }
    X.Run('let $m := fold-left(1 to 200, map{''pad'': 1 to 1000}, function($m, $i) { map:put($m, ''next'', $m) }) ' +
      'return count(map:find($m, ''none'')?*)', '0', 250000);
    X.Run('let $m := map{''k'': 1 to 1000} return map:find((1 to 1000) ! $m, ''k'')(1000)[1000]', '1000', 20000);
    X.Run('let $m := map{''k'': (1 to 1000, /r)} return count(map:find((1 to 1000) ! $m, ''k'')(1000))', '1001',
      20000);
    { a flat array read where it is, its items as one value (made, its
      binding read and searched: 3 * 10^5; a copy of its member: 10^5
      more) }
    X.Run('count(map:find([1 to 100000], ''k'')?*)', '0', 350000);
    { arrays: 100,000 appends (a copy of the whole array each time: 5 *
      10^9), puts, tails, removals and insertions at the end, joins of a
      large and a small array }
    X.Run('array:size(fold-left(1 to 100000, [], function($a, $i) { array:append($a, $i) }))', '100000',
      Int64(100000) * 40);
    X.Run('let $a := array{1 to 100000} return array:get(fold-left(1 to 100000, $a, ' +
      'function($a, $i) { array:put($a, $i, -$i) }), 54321)', '-54321', Int64(100000) * 200);
    X.Run('array:size(fold-left(1 to 99999, array{1 to 100000}, function($a, $i) { array:tail($a) }))', '1',
      Int64(100000) * 10);
    X.Run('array:size(fold-left(1 to 99999, array{1 to 100000}, ' +
      'function($a, $i) { array:remove($a, array:size($a)) }))', '1', Int64(100000) * 10);
    X.Run('array:size(fold-left(1 to 100000, [0], function($a, $i) { array:insert-before($a, array:size($a), $i) }))',
      '100001', Int64(100000) * 400);
    X.Run('array:size(fold-left(1 to 100000, [], function($a, $i) { array:join(($a, [$i, $i])) }))', '200000',
      Int64(100000) * 100);
    { the parts of an array bound to the evaluator (a node in every
      1,000th member): the bound members of a view counted from the
      counts of the vector, not member by member (75,000 * 50,000) }
    X.Run('let $r := /r, $a := array{(1 to 100000) ! (if (. mod 1000 = 0) then $r else .)} return ' +
      'array:size(fold-left(1 to 50000, $a, function($a, $i) { array:tail($a) }))', '50000', Int64(50000) * 400);
    X.Run('let $r := /r, $a := array{(1 to 100000) ! (if (. mod 1000 = 0) then $r else .)} return ' +
      'array:size(fold-left(1 to 50000, $a, function($a, $i) { array:put($a, $i, $i) }))', '100000',
      Int64(50000) * 300);
    { a member of 100,000 items of a bound array, replaced 10,000 times:
      what it is bound to is kept with it, not read again each time }
    X.Run('let $a := [1 to 100000, /r] return sum((1 to 10000) ! array:size(array:put($a, 1, .)))', '20000',
      Int64(100000) * 5);
    { filter, sort and reverse share the members; for-each and the folds
      copy each member once for the callback }
    X.Run('array:size(array:filter(array{1 to 100000}, function($m) { $m mod 2 = 0 }))', '50000',
      Int64(100000) * 10);
    X.Run('array:get(array:sort(array{(1 to 100000) ! (-.)}), 1)', '-100000', Int64(100000) * 20);
    X.Run('array:get(array:reverse(array{1 to 100000}), 1)', '100000', Int64(100000) * 10);
    X.Run('array:fold-left(array{1 to 100000}, 0, function($a, $m) { $a + $m })', '5000050000',
      Int64(100000) * 10);
    X.Run('array:size(array:join((1 to 1000) ! array{1 to 100}))', '100000', Int64(100000) * 20);
    { array:flatten and atomization read an array shared within their
      argument once (2^40 visits of the empty array otherwise) }
    X.Run('count(array:flatten(fold-left(1 to 40, [], function($a, $i) { [$a, $a] })))', '0', 10000);
    X.Run('count(data(fold-left(1 to 40, [], function($a, $i) { [$a, $a] })))', '0', 10000);
    X.Run('count(array:flatten(fold-left(1 to 16, [1], function($a, $i) { [$a, $a] })))', '65536', 300000);
    X.Run('array:size(array:sort(array{(1 to 100) ! fold-left(1 to 40, [], function($a, $i) { [$a, $a] })}))',
      '100', 100000);
    { a value of a map or a member of an array read is shared, not copied
      (300 reads of 100,000 items: 3 * 10^7) }
    X.Run('let $m := map{''k'': 1 to 100000} return sum(for $i in 1 to 300 return $m?k[1])', '300',
      1000000);
    X.Run('let $m := map{''k'': 1 to 100000} return sum(for $i in 1 to 300 return map:get($m, ''k'')[1])',
      '300', 1000000);
    X.Run('let $a := [1 to 100000] return sum(for $i in 1 to 300 return $a(1)[1])', '300', 1000000);
    X.Run('let $a := [1 to 100000] return sum(for $i in 1 to 300 return array:get($a, 1)[1])', '300',
      1000000);
    X.Run('let $a := [1 to 100000] return sum(for $i in 1 to 300 return $a?1[1])', '300', 1000000);
    { (each read gives the very items the map or the vector holds) }
    Item := X.Container('map{''k'': 1 to 100000}');
    ItemMap(Item).Get(StringItem(xikString, 'k'), V);
    X.Evaluator.BindValue(X.SlotA, SingleSeq(Item));
    X.Shares('$a?k', V);
    X.Shares('map:get($a, ''k'')', V);
    X.Shares('$a(''k'')', V);
    Item := X.Container('[1 to 100000]');
    V := ArrayMember(ItemArray(Item), 0);
    X.Evaluator.BindValue(X.SlotA, SingleSeq(Item));
    X.Shares('$a?1', V);
    X.Shares('array:get($a, 1)', V);
    X.Shares('$a(1)', V);
    X.Evaluator.BindValue(X.SlotA, LandrixXmlXPathEmpty);
    { the first value of 10,000 arrays that hold one empty array 1,000
      levels deep: that array read once (10^7 otherwise) }
    V := X.Value('let $d := fold-left(1 to 1000, [], function($a, $i) { [$a] }) return ((1 to 10000) ! [$d], ' +
      '[7])');
    Copied := CopiedCount;
    V := X.Evaluator.FirstValue(V);
    Copied := CopiedCount - Copied;
    C.Expect((V.Count = 1) and (V.Items[0].Bits = 7), 'work: FirstValue gives 7');
    C.Expect(Copied <= 100000, 'work: FirstValue copies ' + IntToStr(Copied));
    { array:sort without a key function: the keys share the members (a
      copy of each: 1,000 * 200) }
    X.Run('let $m := map{''k'': 1 to 200}, $a := map:find((1 to 1000) ! $m, ''k'') return ' +
      'array:size(array:sort($a))', '1000', 50000);
    { map:merge with use-last: a value replaced is not read again (a copy
      and a read of it each time: 2 * 10^8) }
    X.Run('let $m := map{''k'': 1 to 10000} return map:size(map:merge((1 to 10000) ! $m, ' +
      'map{''duplicates'': ''use-last''}))', '1', 200000);
    X.Run('let $m := map{''k'': 1 to 10000} return string-join(map:for-each(map:merge(((1 to 10000) ! $m, ' +
      'map{''j'': 0}, map{''k'': ''z''}), map{''duplicates'': ''use-last''}), function($k, $v) { $k || ''='' || ' +
      '$v[last()] }), '' '')', 'k=z j=0', 200000);
    { the same with a first map much larger than the others, whose entries
      are put in (making the first map counts 128,000; a read of the value
      each time: 10^6 more) }
    X.Run('let $f := map:merge((1 to 32000) ! map{.: 0}), $m := map{1: 1 to 1000} return ' +
      'count(map:merge(($f, (1 to 1000) ! $m), map{''duplicates'': ''use-last''})(1))', '1000', 150000);
    { array:for-each-pair reads the members of both arrays only up to the
      end of the shorter one }
    X.Evaluator.BindValue(X.SlotA, SingleSeq(X.Container('array{1 to 100000}')));
    X.Run('array:size(array:for-each-pair([1], $a, function($x, $y) { $x }))', '1', 1000);
    X.Run('array:size(array:for-each-pair($a, [], function($x, $y) { $x }))', '0', 1000);
    { atomization stops at a map before the members after it are read }
    X.Run('count(data([map{}, $a]))', 'error FOTY0013', 1000);
    X.Run('count(data([[map{}], $a, $a]))', 'error FOTY0013', 1000);
    X.Run('count(data((map{}, $a)))', 'error FOTY0013', 1000);
    X.Evaluator.BindValue(X.SlotA, LandrixXmlXPathEmpty);
  finally
    X.Free;
  end;
end;

function LandrixXmlXPathCopiedCount: Int64;
begin
  Result := CopiedCount;
end;

function LandrixXmlXPathContainerSelfCheck: string;
var
  C: TSelfCheck;
begin
  C := TSelfCheck.Create;
  try
    CheckForms(C);
    CheckCollisions(C);
    CheckXPathWork(C);
    Result := C.Failures;
  finally
    C.Free;
  end;
end;
