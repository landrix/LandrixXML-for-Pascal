{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  MD5 (RFC 1321), SHA-1 (FIPS 180-4), BLAKE3 (its specification, hash mode
  with 32 bytes of output) and CRC-32 (IEEE 802.3), for the function
  fn:hash of XPath 4.0; its SHA-256 is that of LandrixXmlSha256. This is
  no security component: nothing here is written to resist an attacker
  (MD5, SHA-1 and CRC-32 cannot), and only fn:hash uses it.
  The 32-bit additions go through Int64 and a mask, the rotations mask
  before they shift, and words are put together from bytes: correct with
  overflow and range checks on, on 64-bit targets and with either byte
  order. }

unit LandrixXmlHash;

{$I LandrixXml.inc}

interface

{ The hash of Size bytes at Data as lowercase hex digits (32, 40, 64 and
  8 of them); a negative Size raises ELandrixXmlError
  (xecInvalidArgument). }
function LandrixXmlMd5Hex(const Data; Size: Integer): string;
function LandrixXmlSha1Hex(const Data; Size: Integer): string;
function LandrixXmlBlake3Hex(const Data; Size: Integer): string;
{ the most significant byte first }
function LandrixXmlCrc32Hex(const Data; Size: Integer): string;

implementation

uses
  LandrixXmlBase;

type
  { a block of 64 bytes, as words }
  TBlock = array[0..15] of Cardinal;
  { a chaining value of BLAKE3 }
  TChain = array[0..7] of Cardinal;

{ --- 32-bit arithmetic --- }

function Add(A, B: Cardinal): Cardinal;
begin
  Result := Cardinal((Int64(A) + Int64(B)) and $FFFFFFFF);
end;

{ X rotated by N bits, 0 < N < 32 }
function RotL(X: Cardinal; N: Integer): Cardinal;
begin
  Result := ((X and (Cardinal($FFFFFFFF) shr N)) shl N) or (X shr (32 - N));
end;

{ --- bytes and words --- }

procedure CheckSize(Size: Integer);
begin
  if Size < 0 then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'the hash of a negative size');
end;

{ the word of the bytes B0 (the least significant one) to B3 }
function WordOf(B0, B1, B2, B3: Byte): Cardinal;
begin
  Result := Cardinal(B0) or (Cardinal(B1) shl 8) or (Cardinal(B2) shl 16) or (Cardinal(B3) shl 24);
end;

{ Count bytes at P (at most 64) and zeros after them as the words of a
  block }
procedure ReadBlock(P: PAnsiChar; Count: Integer; BigEndian: Boolean; out Block: TBlock);
var
  Bytes: array[0..63] of Byte;
  I: Integer;
begin
  for I := 0 to Count - 1 do
    Bytes[I] := Ord(P[I]);
  for I := Count to 63 do
    Bytes[I] := 0;
  for I := 0 to 15 do
    if BigEndian then
      Block[I] := WordOf(Bytes[4 * I + 3], Bytes[4 * I + 2], Bytes[4 * I + 1], Bytes[4 * I])
    else
      Block[I] := WordOf(Bytes[4 * I], Bytes[4 * I + 1], Bytes[4 * I + 2], Bytes[4 * I + 3]);
end;

{ W as hex digits, the bytes in the order of memory }
function HexOf(W: Cardinal; BigEndian: Boolean): string;
const
  Digits: array[0..15] of Char = '0123456789abcdef';
var
  J, Shift, B: Integer;
begin
  Result := '';
  for J := 0 to 3 do
  begin
    Shift := 8 * J;
    if BigEndian then
      Shift := 24 - Shift;
    B := Integer((W shr Shift) and $FF);
    Result := Result + Digits[B shr 4] + Digits[B and 15];
  end;
end;

{ --- MD5 and SHA-1 --- }

{ the number of blocks of a message of Size bytes with its padding: a 1
  bit, zeros and the length in bits (8 bytes) }
function PaddedBlocks(Size: Integer): Integer;
begin
  Result := Size div 64 + 1;
  if Size mod 64 >= 56 then
    Inc(Result);
end;

{ the block Index of that message }
procedure PaddedBlock(P: PAnsiChar; Size, Index: Integer; BigEndian: Boolean; out Block: TBlock);
var
  Rest, Shift: Integer;
  Low, High: Cardinal;
begin
  if Index < Size div 64 then
  begin
    ReadBlock(P + 64 * Index, 64, BigEndian, Block);
    Exit;
  end;
  Rest := 0;
  if Index = Size div 64 then
    Rest := Size mod 64;
  ReadBlock(P + (Size - Rest), Rest, BigEndian, Block);
  if Index = Size div 64 then
  begin
    Shift := 8 * (Rest mod 4);
    if BigEndian then
      Shift := 24 - Shift;
    Block[Rest div 4] := Block[Rest div 4] or (Cardinal($80) shl Shift);
  end;
  if Index = PaddedBlocks(Size) - 1 then
  begin
    Low := Cardinal((Int64(Size) * 8) and $FFFFFFFF);
    High := Cardinal(Size) shr 29;
    if BigEndian then
    begin
      Block[14] := High;
      Block[15] := Low;
    end
    else
    begin
      Block[14] := Low;
      Block[15] := High;
    end;
  end;
end;

const
  { RFC 1321, section 3.4: the integer part of 2^32 * abs(sin(I + 1)) }
  Md5Table: array[0..63] of Cardinal = (
    $D76AA478, $E8C7B756, $242070DB, $C1BDCEEE, $F57C0FAF, $4787C62A, $A8304613, $FD469501,
    $698098D8, $8B44F7AF, $FFFF5BB1, $895CD7BE, $6B901122, $FD987193, $A679438E, $49B40821,
    $F61E2562, $C040B340, $265E5A51, $E9B6C7AA, $D62F105D, $02441453, $D8A1E681, $E7D3FBC8,
    $21E1CDE6, $C33707D6, $F4D50D87, $455A14ED, $A9E3E905, $FCEFA3F8, $676F02D9, $8D2A4C8A,
    $FFFA3942, $8771F681, $6D9D6122, $FDE5380C, $A4BEEA44, $4BDECFA9, $F6BB4B60, $BEBFBC70,
    $289B7EC6, $EAA127FA, $D4EF3085, $04881D05, $D9D4D039, $E6DB99E5, $1FA27CF8, $C4AC5665,
    $F4292244, $432AFF97, $AB9423A7, $FC93A039, $655B59C3, $8F0CCC92, $FFEFF47D, $85845DD1,
    $6FA87E4F, $FE2CE6E0, $A3014314, $4E0811A1, $F7537E82, $BD3AF235, $2AD7D2BB, $EB86D391);
  { the rotations of each round }
  Md5Shifts: array[0..3, 0..3] of Integer = ((7, 12, 17, 22), (5, 9, 14, 20), (4, 11, 16, 23), (6, 10, 15, 21));

function LandrixXmlMd5Hex(const Data; Size: Integer): string;
var
  H: array[0..3] of Cardinal;
  X: TBlock;
  A, B, C, D, F, Next: Cardinal;
  N, I, K: Integer;
begin
  CheckSize(Size);
  H[0] := $67452301;
  H[1] := $EFCDAB89;
  H[2] := $98BADCFE;
  H[3] := $10325476;
  for N := 0 to PaddedBlocks(Size) - 1 do
  begin
    PaddedBlock(PAnsiChar(@Data), Size, N, False, X);
    A := H[0];
    B := H[1];
    C := H[2];
    D := H[3];
    for I := 0 to 63 do
    begin
      case I div 16 of
        0:
          begin
            F := D xor (B and (C xor D));
            K := I;
          end;
        1:
          begin
            F := C xor (D and (B xor C));
            K := (5 * I + 1) mod 16;
          end;
        2:
          begin
            F := B xor C xor D;
            K := (3 * I + 5) mod 16;
          end;
      else
        begin
          F := C xor (B or (D xor $FFFFFFFF));
          K := (7 * I) mod 16;
        end;
      end;
      Next := Add(B, RotL(Add(Add(A, F), Add(X[K], Md5Table[I])), Md5Shifts[I div 16, I mod 4]));
      A := D;
      D := C;
      C := B;
      B := Next;
    end;
    H[0] := Add(H[0], A);
    H[1] := Add(H[1], B);
    H[2] := Add(H[2], C);
    H[3] := Add(H[3], D);
  end;
  Result := HexOf(H[0], False) + HexOf(H[1], False) + HexOf(H[2], False) + HexOf(H[3], False);
end;

function LandrixXmlSha1Hex(const Data; Size: Integer): string;
var
  H: array[0..4] of Cardinal;
  Block: TBlock;
  W: array[0..79] of Cardinal;
  A, B, C, D, E, F, K, Next: Cardinal;
  N, I: Integer;
begin
  CheckSize(Size);
  H[0] := $67452301;
  H[1] := $EFCDAB89;
  H[2] := $98BADCFE;
  H[3] := $10325476;
  H[4] := $C3D2E1F0;
  for N := 0 to PaddedBlocks(Size) - 1 do
  begin
    PaddedBlock(PAnsiChar(@Data), Size, N, True, Block);
    for I := 0 to 15 do
      W[I] := Block[I];
    for I := 16 to 79 do
      W[I] := RotL(W[I - 3] xor W[I - 8] xor W[I - 14] xor W[I - 16], 1);
    A := H[0];
    B := H[1];
    C := H[2];
    D := H[3];
    E := H[4];
    for I := 0 to 79 do
    begin
      case I div 20 of
        0:
          begin
            F := D xor (B and (C xor D));
            K := $5A827999;
          end;
        1:
          begin
            F := B xor C xor D;
            K := $6ED9EBA1;
          end;
        2:
          begin
            F := (B and C) xor (B and D) xor (C and D);
            K := $8F1BBCDC;
          end;
      else
        begin
          F := B xor C xor D;
          K := $CA62C1D6;
        end;
      end;
      Next := Add(Add(RotL(A, 5), F), Add(Add(E, K), W[I]));
      E := D;
      D := C;
      C := RotL(B, 30);
      B := A;
      A := Next;
    end;
    H[0] := Add(H[0], A);
    H[1] := Add(H[1], B);
    H[2] := Add(H[2], C);
    H[3] := Add(H[3], D);
    H[4] := Add(H[4], E);
  end;
  Result := HexOf(H[0], True) + HexOf(H[1], True) + HexOf(H[2], True) + HexOf(H[3], True) + HexOf(H[4], True);
end;

{ --- BLAKE3 --- }

const
  { the first words of the state, and the key words of the hash mode }
  Blake3Start: TChain = ($6A09E667, $BB67AE85, $3C6EF372, $A54FF53A, $510E527F, $9B05688C, $1F83D9AB, $5BE0CD19);
  { the place each word of a block is taken from for the next round }
  Blake3Order: array[0..15] of Integer = (2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8);
  { the flags of the compression function }
  ChunkStart = 1;
  ChunkEnd = 2;
  ParentNode = 4;
  RootNode = 8;
  ChunkSize = 1024;

type
  { the last compression of a chunk or a parent node: done when it is known
    whether the node is the root }
  TBlake3Node = record
    Chain: TChain;
    Block: TBlock;
    { of the chunk; 0 for a parent }
    Counter: Integer;
    { the bytes in Block }
    Count: Integer;
    Flags: Integer;
  end;
  { fewer than 2^21 chunks in Size bytes: at most 21 subtrees wait }
  TBlake3Stack = array[0..31] of TChain;

{ the compression function, the first eight words of its output }
procedure Blake3Compress(const Node: TBlake3Node; out Chain: TChain);
var
  V, M, Old: TBlock;
  Round, I: Integer;

  { the quarter round of the words A, B, C, D of the state with the words
    X and X + 1 of the block }
  procedure Mix(A, B, C, D, X: Integer);
  begin
    V[A] := Add(Add(V[A], V[B]), M[X]);
    V[D] := RotL(V[D] xor V[A], 16);
    V[C] := Add(V[C], V[D]);
    V[B] := RotL(V[B] xor V[C], 20);
    V[A] := Add(Add(V[A], V[B]), M[X + 1]);
    V[D] := RotL(V[D] xor V[A], 24);
    V[C] := Add(V[C], V[D]);
    V[B] := RotL(V[B] xor V[C], 25);
  end;

begin
  M := Node.Block;
  for I := 0 to 7 do
    V[I] := Node.Chain[I];
  for I := 0 to 3 do
    V[8 + I] := Blake3Start[I];
  V[12] := Cardinal(Node.Counter);
  { the high word of the counter: 2^32 chunks are more than Size allows }
  V[13] := 0;
  V[14] := Cardinal(Node.Count);
  V[15] := Cardinal(Node.Flags);
  for Round := 1 to 7 do
  begin
    Mix(0, 4, 8, 12, 0);
    Mix(1, 5, 9, 13, 2);
    Mix(2, 6, 10, 14, 4);
    Mix(3, 7, 11, 15, 6);
    Mix(0, 5, 10, 15, 8);
    Mix(1, 6, 11, 12, 10);
    Mix(2, 7, 8, 13, 12);
    Mix(3, 4, 9, 14, 14);
    Old := M;
    for I := 0 to 15 do
      M[I] := Old[Blake3Order[I]];
  end;
  for I := 0 to 7 do
    Chain[I] := V[I] xor V[8 + I];
end;

{ the chunk Index of the Count bytes at P (at most ChunkSize) }
procedure Blake3Chunk(P: PAnsiChar; Count, Index: Integer; out Node: TBlake3Node);
var
  Done: Integer;
  Chain: TChain;
begin
  Node.Chain := Blake3Start;
  Node.Counter := Index;
  Node.Flags := ChunkStart;
  Done := 0;
  while Count - Done > 64 do
  begin
    ReadBlock(P + Done, 64, False, Node.Block);
    Node.Count := 64;
    Blake3Compress(Node, Chain);
    Node.Chain := Chain;
    Node.Flags := 0;
    Inc(Done, 64);
  end;
  Node.Count := Count - Done;
  ReadBlock(P + Done, Node.Count, False, Node.Block);
  Node.Flags := Node.Flags or ChunkEnd;
end;

{ the parent of two nodes with the chaining values Left and Right }
procedure Blake3Parent(const Left, Right: TChain; out Node: TBlake3Node);
var
  I: Integer;
begin
  Node.Chain := Blake3Start;
  for I := 0 to 7 do
  begin
    Node.Block[I] := Left[I];
    Node.Block[8 + I] := Right[I];
  end;
  Node.Counter := 0;
  Node.Count := 64;
  Node.Flags := ParentNode;
end;

function LandrixXmlBlake3Hex(const Data; Size: Integer): string;
var
  P: PAnsiChar;
  Stack: TBlake3Stack;
  Node: TBlake3Node;
  Chain: TChain;
  Waiting, Index, Chunks, Number: Integer;
begin
  CheckSize(Size);
  P := PAnsiChar(@Data);
  { the chunks before the last one }
  Chunks := 0;
  if Size > 0 then
    Chunks := (Size - 1) div ChunkSize;
  Waiting := 0;
  for Index := 0 to High(Stack) do
    Stack[Index] := Blake3Start;
  for Index := 0 to Chunks - 1 do
  begin
    Blake3Chunk(P + Index * ChunkSize, ChunkSize, Index, Node);
    Blake3Compress(Node, Chain);
    { two complete subtrees of the same size become one: as often as the
      number of chunks so far can be halved }
    Number := Index + 1;
    while not Odd(Number) do
    begin
      Dec(Waiting);
      Blake3Parent(Stack[Waiting], Chain, Node);
      Blake3Compress(Node, Chain);
      Number := Number div 2;
    end;
    Stack[Waiting] := Chain;
    Inc(Waiting);
  end;
  Blake3Chunk(P + Chunks * ChunkSize, Size - Chunks * ChunkSize, Chunks, Node);
  while Waiting > 0 do
  begin
    Blake3Compress(Node, Chain);
    Dec(Waiting);
    Blake3Parent(Stack[Waiting], Chain, Node);
  end;
  { the counter of the first output block is 0 }
  Node.Counter := 0;
  Node.Flags := Node.Flags or RootNode;
  Blake3Compress(Node, Chain);
  Result := '';
  for Index := 0 to 7 do
    Result := Result + HexOf(Chain[Index], False);
end;

{ --- CRC-32 --- }

function LandrixXmlCrc32Hex(const Data; Size: Integer): string;
const
  { the generator polynomial, the bits of each byte in reverse order }
  Polynomial = $EDB88320;
var
  Table: array[0..255] of Cardinal;
  P: PAnsiChar;
  Crc: Cardinal;
  I, J: Integer;
begin
  CheckSize(Size);
  for I := 0 to 255 do
  begin
    Crc := Cardinal(I);
    for J := 1 to 8 do
      if Odd(Crc) then
        Crc := (Crc shr 1) xor Cardinal(Polynomial)
      else
        Crc := Crc shr 1;
    Table[I] := Crc;
  end;
  P := PAnsiChar(@Data);
  Crc := $FFFFFFFF;
  for I := 0 to Size - 1 do
    Crc := (Crc shr 8) xor Table[Integer((Crc xor Cardinal(Ord(P[I]))) and $FF)];
  Result := HexOf(Crc xor $FFFFFFFF, True);
end;

end.
