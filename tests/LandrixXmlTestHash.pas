{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Tests for LandrixXmlHash: the examples of the specifications, and the
  sizes around the borders of blocks and chunks. The bytes of a case are
  0, 1, ..., 250, 0, 1, ... as in the official test vectors of BLAKE3
  (github.com/BLAKE3-team/BLAKE3, test_vectors/test_vectors.json, CC0 1.0
  or Apache 2.0), which the BLAKE3 values here come from; the other values
  are those of Python (hashlib, zlib). }

unit LandrixXmlTestHash;

{$I LandrixXml.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  LandrixXmlBase,
  LandrixXmlHash,
  LandrixXmlTestFramework;

type
  TCase = record
    Size: Integer;
    Crc32: string;
    Md5: string;
    Sha1: string;
    { '' for a size the test vectors do not have }
    Blake3: string;
  end;

  THashFunction = function(const Data; Size: Integer): string;

const
  Cases: array[0..20] of TCase = (
    (Size: 0; Crc32: '00000000'; Md5: 'd41d8cd98f00b204e9800998ecf8427e';
      Sha1: 'da39a3ee5e6b4b0d3255bfef95601890afd80709';
      Blake3: 'af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262'),
    (Size: 1; Crc32: 'd202ef8d'; Md5: '93b885adfe0da089cdf634904fd59f71';
      Sha1: '5ba93c9db0cff93f52b521d7420e43f6eda2784f';
      Blake3: '2d3adedff11b61f14c886e35afa036736dcd87a74d27b5c1510225d0f592e213'),
    (Size: 55; Crc32: 'fd4fdad4'; Md5: '6912ee65fff2d9f9ce2508cddf8bcda0';
      Sha1: '8ae2d46729cfe68ff927af5eec9c7d1b66d65ac2';
      Blake3: ''),
    (Size: 56; Crc32: 'ebfc1395'; Md5: '51fdd1acda72405dfdfa03fcb85896d7';
      Sha1: '636e2ec698dac903498e648bd2f3af641d3c88cb';
      Blake3: ''),
    (Size: 63; Crc32: 'dbdea683'; Md5: '48a6295221902e8e0938f773a7185e72';
      Sha1: '6d942da0c4392b123528f2905c713a3ce28364bd';
      Blake3: 'e9bc37a594daad83be9470df7f7b3798297c3d834ce80ba85d6e207627b7db7b'),
    (Size: 64; Crc32: '100ece8c'; Md5: 'b2d3f56bc197fd985d5965079b5e7148';
      Sha1: 'c6138d514ffa2135bfce0ed0b8fac65669917ec7';
      Blake3: '4eed7141ea4a5cd4b788606bd23f46e212af9cacebacdc7d1f4c6dc7f2511b98'),
    (Size: 65; Crc32: '40c06fd8'; Md5: '8bd7053801c768420faf816fadba971c';
      Sha1: '69bd728ad6e13cd76ff19751fde427b00e395746';
      Blake3: 'de1e5fa0be70df6d2be8fffd0e99ceaa8eb6e8c93a63f2d8d1c30ecb6b263dee'),
    (Size: 119; Crc32: '9353a1a6'; Md5: '1c772251899a7ff007400b888d6b2042';
      Sha1: '41c89d06001bab4ab78736b44efe7ce18ce6ae08';
      Blake3: ''),
    (Size: 120; Crc32: '23455e6e'; Md5: 'b7ba1efc6022e9ed272f00b8831e26e6';
      Sha1: 'd3dbd653bd8597b7475321b60a36891278e6a04a';
      Blake3: ''),
    (Size: 127; Crc32: 'dec481aa'; Md5: '8402b21e7bc7906493bae0dac017f1f9';
      Sha1: '89d7312a903f65cd2b3e34a975e55dbea9033353';
      Blake3: 'd81293fda863f008c09e92fc382a81f5a0b4a1251cba1634016a0f86a6bd640d'),
    (Size: 128; Crc32: '24650d57'; Md5: '37eff01866ba3f538421b30b7cbefcac';
      Sha1: 'e6434bc401f98603d7eda504790c98c67385d535';
      Blake3: 'f17e570564b26578c33bb7f44643f539624b05df1a76c81f30acd548c44b45ef'),
    (Size: 1023; Crc32: '5a9e0eff'; Md5: '7437d7a881387db7c41cf6930ab5e35d';
      Sha1: '1d58257e7e9cecee00473911023732e408e9bee3';
      Blake3: '10108970eeda3eb932baac1428c7a2163b0e924c9a9e25b35bba72b28f70bd11'),
    (Size: 1024; Crc32: '7be4dfd0'; Md5: '9ee0a0e0c0bc0f1ff29d663d1fdf0743';
      Sha1: '0ac28084ff74933d05123496dafd3791684d9b53';
      Blake3: '42214739f095a406f3fc83deb889744ac00df831c10daa55189b5d121c855af7'),
    (Size: 1025; Crc32: '4e700dfb'; Md5: '3f3789452b88cb32b8cbfbafe715e29a';
      Sha1: 'ca9fdc040579afc74c0e6314fee7af12bd5c4284';
      Blake3: 'd00278ae47eb27b34faecf67b4fe263f82d5412916c1ffd97c8cb7fb814b8444'),
    (Size: 2048; Crc32: 'dd34ad61'; Md5: '1544ef7a46131a30cf328f55979db73d';
      Sha1: 'b473a1c7d3ec7fa9036b3158a979dc0c65ab6d98';
      Blake3: 'e776b6028c7cd22a4d0ba182a8bf62205d2ef576467e838ed6f2529b85fba24a'),
    (Size: 2049; Crc32: 'dddf2214'; Md5: 'cb7fabac9ac9fd2cb4e79a6d12c8308e';
      Sha1: '08f4013d7a63d68a95db3d9ac6d6e29e932f2808';
      Blake3: '5f4d72f40d7a5f82b15ca2b2e44b1de3c2ef86c426c95c1af0b6879522563030'),
    (Size: 3072; Crc32: '3eb7fb7d'; Md5: '9fbab1246f634b8947f77fcc0f880856';
      Sha1: '75cfc01b8d827c264b86ab897a6c731e2902f69e';
      Blake3: 'b98cb0ff3623be03326b373de6b9095218513e64f1ee2edd2525c7ad1e5cffd2'),
    (Size: 4097; Crc32: '27d94e23'; Md5: 'e4df5b23488e51a7998f218196a6ef6d';
      Sha1: '199b39f39620b41326652dea09d98b57b0381329';
      Blake3: '9b4052b38f1c5fc8b1f9ff7ac7b27cd242487b3d890d15c96a1c25b8aa0fb995'),
    (Size: 7169; Crc32: '1002a324'; Md5: '3f086b1d4610ca6fc82c7d4a63fba9c3';
      Sha1: '148edba2703c67e68507dacb7df0604b0b494cd3';
      Blake3: 'a003fc7a51754a9b3c7fae0367ab3d782dccf28855a03d435f8cfe74605e7817'),
    (Size: 31744; Crc32: '7dfb41c3'; Md5: '479ffce5ddbbbf1b728c1edb4e8fea34';
      Sha1: '58a1076d68ea10c83709bb2b51e42bf081594a37';
      Blake3: '62b6960e1a44bcc1eb1a611a8d6235b6b4b78f32e7abc4fb4c6cdcce94895c47'),
    (Size: 102400; Crc32: '5cc1ce13'; Md5: '1a0f81547e5ba2e9c4a4b94a74731993';
      Sha1: 'f18b928d893ae172a000efa19b80e1c04fb36414';
      Blake3: 'bc3e3d41a1146b069abffad3c0d44860cf664390afce4d9661f7902e7943e085'));

function HashOf(Hash: THashFunction; const S: AnsiString): string;
begin
  if S = '' then
    Result := Hash(Pointer(nil)^, 0)
  else
    Result := Hash(S[1], Length(S));
end;

procedure TestExamples;
var
  S: AnsiString;
begin
  { RFC 1321, section A.5 }
  CheckEqualsStr('d41d8cd98f00b204e9800998ecf8427e', HashOf(LandrixXmlMd5Hex, ''), 'MD5 of nothing');
  CheckEqualsStr('900150983cd24fb0d6963f7d28e17f72', HashOf(LandrixXmlMd5Hex, 'abc'), 'MD5 of abc');
  CheckEqualsStr('57edf4a22be3c955ac49da2e2107b67a', HashOf(LandrixXmlMd5Hex,
    '12345678901234567890123456789012345678901234567890123456789012345678901234567890'), 'MD5 of 80 digits');
  { the SHA-1 examples of NIST }
  CheckEqualsStr('a9993e364706816aba3e25717850c26c9cd0d89d', HashOf(LandrixXmlSha1Hex, 'abc'), 'SHA-1 of abc');
  CheckEqualsStr('84983e441c3bd26ebaae4aa1f95129e5e54670f1', HashOf(LandrixXmlSha1Hex,
    'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'), 'SHA-1 of two blocks');
  S := '';
  SetLength(S, 1000000);
  FillChar(S[1], Length(S), Ord('a'));
  CheckEqualsStr('34aa973cd4c4daa4f61eeb2bdbad27316534016f', HashOf(LandrixXmlSha1Hex, S), 'SHA-1 of a million a');
  { the check value of CRC-32 }
  CheckEqualsStr('cbf43926', HashOf(LandrixXmlCrc32Hex, '123456789'), 'CRC-32 of 123456789');
end;

procedure TestSizes;
var
  I, J: Integer;
  S: AnsiString;
begin
  for I := 0 to Integer(High(Cases)) do
  begin
    S := '';
    SetLength(S, Cases[I].Size);
    for J := 1 to Cases[I].Size do
      S[J] := AnsiChar((J - 1) mod 251);
    CheckEqualsStr(Cases[I].Crc32, HashOf(LandrixXmlCrc32Hex, S), 'CRC-32 of bytes: ' + IntToStr(Cases[I].Size));
    CheckEqualsStr(Cases[I].Md5, HashOf(LandrixXmlMd5Hex, S), 'MD5 of bytes: ' + IntToStr(Cases[I].Size));
    CheckEqualsStr(Cases[I].Sha1, HashOf(LandrixXmlSha1Hex, S), 'SHA-1 of bytes: ' + IntToStr(Cases[I].Size));
    if Cases[I].Blake3 <> '' then
      CheckEqualsStr(Cases[I].Blake3, HashOf(LandrixXmlBlake3Hex, S), 'BLAKE3 of bytes: ' +
        IntToStr(Cases[I].Size));
  end;
end;

procedure CheckNegative(Hash: THashFunction; const Name: string);
var
  Code: TLandrixXmlErrorCode;
begin
  Code := xecNone;
  try
    Hash(Pointer(nil)^, -1);
  except
    on E: ELandrixXmlError do
      Code := E.Code;
  end;
  Check(Code = xecInvalidArgument, Name + ' of a negative size');
end;

procedure TestNegativeSize;
begin
  CheckNegative(LandrixXmlMd5Hex, 'MD5');
  CheckNegative(LandrixXmlSha1Hex, 'SHA-1');
  CheckNegative(LandrixXmlBlake3Hex, 'BLAKE3');
  CheckNegative(LandrixXmlCrc32Hex, 'CRC-32');
end;

procedure Register;
begin
  RegisterTest('Hash.Examples', TestExamples);
  RegisterTest('Hash.Sizes', TestSizes);
  RegisterTest('Hash.NegativeSize', TestNegativeSize);
end;

end.
