{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the functions of the math namespace
  (F&O 3.1 section 4.8). The native floating point functions would give
  different last digits on the x87 (Delphi 6 and 7, FPC i386) and on
  SSE or ARM; so every function works on the exact decimal value of its
  argument with MathDigits significant digits (series after an argument
  reduction) and rounds once to the nearest double. The result is the
  same on every toolchain and, but for an argument extremely close to a
  rounding boundary, the correctly rounded value. The integral powers of
  math:pow with few digits (and of powers of two) are exact before that
  rounding; a square root is exact or marked inexact by a last digit, so
  it is rounded correctly too. }

const
  MathDigits = 60;

  { pi with 420 fraction digits: enough for the reduction of the largest
    double (309 integer digits) with MathDigits digits left }
  MathPiText =
    '3.1415926535897932384626433832795028841971693993751058209749' +
    '445923078164062862089986280348253421170679821480865132823066' +
    '470938446095505822317253594081284811174502841027019385211055' +
    '596446229489549303819644288109756659334461284756482337867831' +
    '652712019091456485669234603486104543266482133936072602491412' +
    '737245870066063155881748815209209628292540917153643678925903' +
    '600113305305488204665213841469519415116094330572703657595919' +
    '53';
  MathLn2Text =
    '0.6931471805599453094172321214581765680755001343602552541206' +
    '80009493393621969694715605863326';
  MathLn10Text =
    '2.3025850929940456840179914546843642076011014886287729760333' +
    '27900967572609677352480235997205';

  { e with 80 fraction digits }
  MathEText =
    '2.7182818284590452353602874713526624977572470936999595749669' +
    '6762772407663035354759';

  { arctan(k/8), k = 1 .. 8 }
  MathAtanEighths: array[1..8] of string = (
      '0.1243549945467614350313548491638710255731701917698040899151' +
      '1411911572226742756675',
      '0.2449786631268641541720824812112758109141440983811840671273' +
      '7591466735511958764209',
      '0.3587706702705722203959200639264604997769756558809157796403' +
      '9886675470318422112932',
      '0.4636476090008061162142562314612144020285370542861202638109' +
      '3308872019786416574170',
      '0.5585993153435624359715082164016612703464475825340148061336' +
      '3603814174823602697657',
      '0.6435011087932843868028092287173226380415105911153123828656' +
      '0611871351247481162108',
      '0.7188299996216245054170141515259046539514191200183170855427' +
      '7968286112000910302446',
      '0.7853981633974483096156608458198757210492923498437764552437' +
      '3614807695410157155224'
  );

function MathConst(const Text: string; Digits: Integer): TLandrixXmlDecimal;
begin
  if Digits + 2 < Length(Text) then
    Result := LandrixXmlParseDecimal(LandrixXmlStringToUtf8(Copy(Text, 1, Digits + 2)))
  else
    Result := LandrixXmlParseDecimal(LandrixXmlStringToUtf8(Text));
end;

function MathInt(Value: Int64): TLandrixXmlDecimal;
begin
  Result := LandrixXmlDecimalFromInt64(Value);
end;

{ the number of digits of the coefficient }
function MathCoefficientDigits(const A: TLandrixXmlDecimal): Integer;
var
  N, Top: Integer;
begin
  N := Integer(Length(A.Limbs));
  Result := 0;
  if N = 0 then
    Exit;
  Result := 4 * (N - 1);
  Top := A.Limbs[N - 1];
  while Top > 0 do
  begin
    Inc(Result);
    Top := Top div 10;
  end;
end;

{ the exponent of the leading digit (10^E <= |A| < 10^(E + 1)); A is not
  zero }
function MathMagnitude(const A: TLandrixXmlDecimal): Integer;
begin
  Result := MathCoefficientDigits(A) - 1 + A.Exponent;
end;

{ A rounded to Digits significant digits }
function MathRound(const A: TLandrixXmlDecimal; Digits: Integer): TLandrixXmlDecimal;
begin
  if LandrixXmlDecimalIsZero(A) or (MathCoefficientDigits(A) <= Digits) then
    Result := A
  else
    Result := LandrixXmlDecimalRound(A, Digits - 1 - MathMagnitude(A), xdrHalfEven);
end;

function MathMul(const A, B: TLandrixXmlDecimal): TLandrixXmlDecimal;
begin
  Result := MathRound(LandrixXmlDecimalMultiply(A, B), MathDigits);
end;

function MathAdd(const A, B: TLandrixXmlDecimal): TLandrixXmlDecimal;
begin
  Result := MathRound(LandrixXmlDecimalAdd(A, B), MathDigits);
end;

function MathSub(const A, B: TLandrixXmlDecimal): TLandrixXmlDecimal;
begin
  Result := MathRound(LandrixXmlDecimalSubtract(A, B), MathDigits);
end;

{ A / B with Digits significant digits; B is not zero }
function MathDivDigits(const A, B: TLandrixXmlDecimal; Digits: Integer): TLandrixXmlDecimal;
var
  Scale: Integer;
begin
  if LandrixXmlDecimalIsZero(A) then
  begin
    Result := A;
    Exit;
  end;
  { the fraction digits the quotient needs, one more for the rounding;
    the scale of A is only the means to ask for them }
  Scale := Digits + 1 - (MathMagnitude(A) - MathMagnitude(B));
  Result := MathRound(LandrixXmlDecimalDivideScaled(A, B,
    Scale - LandrixXmlDecimalDividePrecision, 0), Digits);
end;

function MathDiv(const A, B: TLandrixXmlDecimal): TLandrixXmlDecimal;
begin
  Result := MathDivDigits(A, B, MathDigits);
end;

{ whether a series term is too small to change Sum }
function MathNegligible(const Term, Sum: TLandrixXmlDecimal): Boolean;
begin
  Result := LandrixXmlDecimalIsZero(Term) or
    (not LandrixXmlDecimalIsZero(Sum) and (MathMagnitude(Term) < MathMagnitude(Sum) - MathDigits - 2));
end;

{ B^N exactly, N >= 0 }
function MathPower(const B: TLandrixXmlDecimal; N: Integer): TLandrixXmlDecimal;
var
  P: TLandrixXmlDecimal;
begin
  Result := MathInt(1);
  P := B;
  while N > 0 do
  begin
    if Odd(N) then
      Result := LandrixXmlDecimalMultiply(Result, P);
    N := N shr 1;
    if N > 0 then
      P := LandrixXmlDecimalMultiply(P, P);
  end;
end;

{ 2^K exactly }
function MathPowerOfTwo(K: Integer): TLandrixXmlDecimal;
begin
  if K >= 0 then
    Result := MathPower(MathInt(2), K)
  else
    Result := LandrixXmlDecimalMultiplyPow10(MathPower(MathInt(5), -K), K);
end;

{ the largest integer whose square is at most N (an integer above 0) }
function MathIntegerRoot(const N: TLandrixXmlDecimal): TLandrixXmlDecimal;
var
  Y: TLandrixXmlDecimal;
  Shift: Integer;
  Lead: Int64;
  G: Double;
begin
  { Newton's iteration from above; the start is the native root of the
    leading digits (an even number of digits dropped), a little enlarged.
    It only saves iterations: the result does not depend on it, as one
    step from any start gives a value not below the root }
  Shift := MathMagnitude(N) - 15;
  if Shift < 0 then
    Shift := 0;
  if Odd(Shift) then
    Dec(Shift);
  if not LandrixXmlDecimalTryToInt64(LandrixXmlDecimalRound(LandrixXmlDecimalMultiplyPow10(N, -Shift), 0, xdrDown),
    Lead) then
    Lead := 0;
  G := Lead;
  G := Sqrt(G + 1);
  { a margin far beyond the rounding of any floating point type }
  G := G + G / 1000 + 2;
  Result := LandrixXmlDecimalMultiplyPow10(MathInt(Trunc(G)), Shift div 2);
  Result := LandrixXmlDecimalIntegerQuotient(
    LandrixXmlDecimalAdd(Result, LandrixXmlDecimalIntegerQuotient(N, Result)), MathInt(2));
  while True do
  begin
    Y := LandrixXmlDecimalIntegerQuotient(
      LandrixXmlDecimalAdd(Result, LandrixXmlDecimalIntegerQuotient(N, Result)), MathInt(2));
    if LandrixXmlDecimalCompare(Y, Result) >= 0 then
      Exit;
    Result := Y;
  end;
end;

{ the square root of A > 0 with at least Digits digits; an inexact root
  gets a last digit 1, so that it never looks like an exact one or a
  rounding boundary of a double }
function MathSqrtDigits(const A: TLandrixXmlDecimal; Digits: Integer): TLandrixXmlDecimal;
var
  P: Integer;
  Scaled, N, R: TLandrixXmlDecimal;
  Exact: Boolean;
begin
  P := Digits + 1 - MathMagnitude(A) div 2;
  Scaled := LandrixXmlDecimalMultiplyPow10(A, 2 * P);
  N := LandrixXmlDecimalRound(Scaled, 0, xdrDown);
  Exact := LandrixXmlDecimalCompare(N, Scaled) = 0;
  R := MathIntegerRoot(N);
  if Exact then
    Exact := LandrixXmlDecimalCompare(LandrixXmlDecimalMultiply(R, R), N) = 0;
  R := LandrixXmlDecimalMultiplyPow10(R, 1);
  if not Exact then
    R := LandrixXmlDecimalAdd(R, MathInt(1));
  Result := LandrixXmlDecimalMultiplyPow10(R, -(P + 1));
end;

function MathSqrt(const A: TLandrixXmlDecimal): TLandrixXmlDecimal;
begin
  Result := MathRound(MathSqrtDigits(A, MathDigits + 2), MathDigits);
end;

{ e^X, |X| <= 746 }
function MathExpDecimal(const X: TLandrixXmlDecimal): TLandrixXmlDecimal;
var
  Ln2, K, R, Sum, Term: TLandrixXmlDecimal;
  KV: Int64;
  N: Integer;
begin
  { X = K * ln 2 + R, |R| <= ln 2 / 2 }
  Ln2 := MathConst(MathLn2Text, MathDigits + 20);
  K := LandrixXmlDecimalRound(MathDivDigits(X, Ln2, 20), 0, xdrHalfEven);
  if not LandrixXmlDecimalTryToInt64(K, KV) then
    KV := 0;
  R := MathRound(LandrixXmlDecimalSubtract(X, LandrixXmlDecimalMultiply(K, Ln2)), MathDigits);
  Sum := MathInt(1);
  Term := Sum;
  N := 1;
  repeat
    Term := MathDiv(MathMul(Term, R), MathInt(N));
    Sum := MathAdd(Sum, Term);
    Inc(N);
  until MathNegligible(Term, Sum);
  Result := MathRound(LandrixXmlDecimalMultiply(Sum, MathPowerOfTwo(Integer(KV))), MathDigits);
end;

{ |X| = M * 2^E with 2^52 <= M < 2^53, X finite and not zero }
procedure MathSplit(const X: TLandrixXmlDouble; out M: Int64; out E: Integer);
begin
  M := X.Bits and ((Int64(1) shl 52) - 1);
  E := Integer((X.Bits shr 52) and $7FF);
  if E = 0 then
  begin
    E := -1074;
    while M < Int64(1) shl 52 do
    begin
      M := M shl 1;
      Dec(E);
    end;
  end
  else
  begin
    M := M or (Int64(1) shl 52);
    Dec(E, 1075);
  end;
end;

{ ln X of a finite double X > 0 }
function MathLnDecimal(const X: TLandrixXmlDouble): TLandrixXmlDecimal;
var
  M: Int64;
  E, N: Integer;
  Mantissa, S, S2, Power, Term, Sum: TLandrixXmlDecimal;
begin
  MathSplit(X, M, E);
  { X = Mantissa * 2^E with Mantissa in [sqrt(2) / 2, sqrt(2)) }
  if M > 6369051672525772 then
  begin
    Inc(E, 53);
    Mantissa := LandrixXmlDecimalMultiply(MathInt(M), MathPowerOfTwo(-53));
  end
  else
  begin
    Inc(E, 52);
    Mantissa := LandrixXmlDecimalMultiply(MathInt(M), MathPowerOfTwo(-52));
  end;
  { ln Mantissa = 2 artanh S, S = (Mantissa - 1) / (Mantissa + 1) }
  S := MathDiv(LandrixXmlDecimalSubtract(Mantissa, MathInt(1)), LandrixXmlDecimalAdd(Mantissa, MathInt(1)));
  Sum := S;
  if not LandrixXmlDecimalIsZero(S) then
  begin
    S2 := MathMul(S, S);
    Power := S;
    N := 3;
    repeat
      Power := MathMul(Power, S2);
      Term := MathDiv(Power, MathInt(N));
      Sum := MathAdd(Sum, Term);
      Inc(N, 2);
    until MathNegligible(Term, Sum);
  end;
  Result := MathRound(LandrixXmlDecimalAdd(
    LandrixXmlDecimalMultiply(MathInt(E), MathConst(MathLn2Text, MathDigits + 20)),
    LandrixXmlDecimalMultiply(Sum, MathInt(2))), MathDigits);
end;

function MathHalfPi(Digits: Integer): TLandrixXmlDecimal;
begin
  Result := LandrixXmlDecimalMultiply(MathConst(MathPiText, Digits),
    LandrixXmlParseDecimal('0.5'));
end;

{ arctan A }
function MathAtanDecimal(const A: TLandrixXmlDecimal): TLandrixXmlDecimal;
var
  X, X2, C, Base, Power, Term, Sum: TLandrixXmlDecimal;
  Inverted, Minus: Boolean;
  N: Integer;
  K: Int64;
begin
  if LandrixXmlDecimalIsZero(A) then
  begin
    Result := A;
    Exit;
  end;
  X := MathRound(LandrixXmlDecimalAbs(A), MathDigits + 2);
  { arctan x = pi/2 - arctan(1/x) }
  Inverted := LandrixXmlDecimalCompare(X, MathInt(1)) > 0;
  if Inverted then
    X := MathDiv(MathInt(1), X);
  { arctan x = arctan c + arctan((x - c) / (1 + x c)), c = k/8 the
    nearest eighth: |x| <= 1/16 then }
  K := 0;
  if not LandrixXmlDecimalTryToInt64(LandrixXmlDecimalRound(LandrixXmlDecimalMultiply(X, MathInt(8)), 0, xdrHalfEven),
    K) then
    K := 0;
  Base := LandrixXmlDecimalZero;
  if K > 0 then
  begin
    C := LandrixXmlDecimalMultiply(MathInt(K), LandrixXmlParseDecimal('0.125'));
    X := MathDiv(LandrixXmlDecimalSubtract(X, C), LandrixXmlDecimalAdd(MathInt(1), LandrixXmlDecimalMultiply(X, C)));
    Base := MathConst(MathAtanEighths[K], MathDigits + 5);
  end;
  Sum := X;
  X2 := MathMul(X, X);
  Power := X;
  N := 3;
  Minus := True;
  repeat
    Power := MathMul(Power, X2);
    Term := MathDiv(Power, MathInt(N));
    if Minus then
      Sum := MathSub(Sum, Term)
    else
      Sum := MathAdd(Sum, Term);
    Minus := not Minus;
    Inc(N, 2);
  until MathNegligible(Term, Sum);
  Result := MathAdd(Base, Sum);
  if Inverted then
    Result := MathSub(MathHalfPi(MathDigits + 5), Result);
  if A.Negative then
    Result := LandrixXmlDecimalNegate(Result);
end;

{ sin R (Cosine False) or cos R (Cosine True), |R| about pi/4 at most }
function MathSinCosDecimal(const R: TLandrixXmlDecimal; Cosine: Boolean): TLandrixXmlDecimal;
var
  R2, Term, Sum: TLandrixXmlDecimal;
  N: Integer;
  Minus: Boolean;
begin
  if Cosine then
  begin
    Sum := MathInt(1);
    N := 1;
  end
  else
  begin
    Sum := R;
    N := 2;
  end;
  if LandrixXmlDecimalIsZero(R) then
  begin
    Result := Sum;
    Exit;
  end;
  R2 := MathMul(R, R);
  Term := Sum;
  Minus := True;
  repeat
    { the next term: times R^2 / (N (N + 1)) }
    Term := MathDiv(MathMul(Term, R2), MathInt(Int64(N) * (Int64(N) + 1)));
    if Minus then
      Sum := MathSub(Sum, Term)
    else
      Sum := MathAdd(Sum, Term);
    Minus := not Minus;
    Inc(N, 2);
  until MathNegligible(Term, Sum);
  Result := Sum;
end;

{ X = K * pi/2 + R with |R| <= pi/4 (about); returns K mod 4 }
function MathReduce(const X: TLandrixXmlDecimal; out R: TLandrixXmlDecimal): Integer;
var
  HalfPi, K: TLandrixXmlDecimal;
  Digits: Integer;
  KV: Int64;
begin
  Result := 0;
  if LandrixXmlDecimalCompare(LandrixXmlDecimalAbs(X), LandrixXmlParseDecimal('0.78')) < 0 then
  begin
    R := MathRound(X, MathDigits + 2);
    Exit;
  end;
  Digits := MathMagnitude(X);
  if Digits < 0 then
    Digits := 0;
  HalfPi := MathHalfPi(Digits + MathDigits + 10);
  K := LandrixXmlDecimalRound(MathDivDigits(X, HalfPi, Digits + 10), 0, xdrHalfEven);
  R := MathRound(LandrixXmlDecimalSubtract(X, LandrixXmlDecimalMultiply(K, HalfPi)), MathDigits + 2);
  if LandrixXmlDecimalTryToInt64(LandrixXmlDecimalModulo(K, MathInt(4)), KV) then
    Result := Integer(KV);
  if Result < 0 then
    Inc(Result, 4);
end;

function MathNaN: TLandrixXmlDouble;
begin
  Result := LandrixXmlDoubleNaN;
end;

function MathOne: TLandrixXmlDouble;
begin
  Result := LandrixXmlDoubleFromInt64(1);
end;

function MathPositive(const A: TLandrixXmlDouble): Boolean;
begin
  Result := not LandrixXmlDoubleSignBit(A);
end;

{ the double nearest to D }
function MathToDouble(const D: TLandrixXmlDecimal): TLandrixXmlDouble;
begin
  Result := LandrixXmlDoubleFromDecimal(D);
end;

function MathPiDouble(Quarters: Integer): TLandrixXmlDouble;
begin
  Result := MathToDouble(LandrixXmlDecimalMultiply(MathConst(MathPiText, MathDigits),
    MathDiv(MathInt(Quarters), MathInt(4))));
end;

function MathExp(const X: TLandrixXmlDouble): TLandrixXmlDouble;
var
  D: TLandrixXmlDecimal;
begin
  if LandrixXmlDoubleIsNaN(X) then
    Result := X
  else if LandrixXmlDoubleIsInfinite(X) then
  begin
    if MathPositive(X) then
      Result := X
    else
      Result := LandrixXmlDoubleZero(False);
  end
  else
  begin
    D := LandrixXmlDoubleToDecimal(X);
    if LandrixXmlDecimalCompare(D, MathInt(710)) > 0 then
      Result := LandrixXmlDoubleInfinity(False)
    else if LandrixXmlDecimalCompare(D, MathInt(-746)) < 0 then
      Result := LandrixXmlDoubleZero(False)
    else
      Result := MathToDouble(MathExpDecimal(D));
  end;
end;

{ ln X (Base10 False) or log10 X (Base10 True) }
function MathLog(const X: TLandrixXmlDouble; Base10: Boolean): TLandrixXmlDouble;
var
  D: TLandrixXmlDecimal;
begin
  if LandrixXmlDoubleIsNaN(X) then
    Result := X
  else if LandrixXmlDoubleIsZero(X) then
    Result := LandrixXmlDoubleInfinity(True)
  else if not MathPositive(X) then
    Result := MathNaN
  else if LandrixXmlDoubleIsInfinite(X) then
    Result := X
  else
  begin
    D := MathLnDecimal(X);
    if Base10 then
      D := MathDiv(D, MathConst(MathLn10Text, MathDigits + 20));
    Result := MathToDouble(D);
  end;
end;

function MathExp10(const X: TLandrixXmlDouble): TLandrixXmlDouble;
var
  D, P: TLandrixXmlDecimal;
  K: Int64;
begin
  if LandrixXmlDoubleIsNaN(X) or LandrixXmlDoubleIsInfinite(X) then
  begin
    Result := MathExp(X);
    Exit;
  end;
  D := LandrixXmlDoubleToDecimal(X);
  { an integral power of ten exactly }
  if LandrixXmlDecimalTryToInt64(D, K) and (K >= -400) and (K <= 400) then
  begin
    Result := MathToDouble(LandrixXmlDecimalMultiplyPow10(MathInt(1), Integer(K)));
    Exit;
  end;
  P := MathRound(LandrixXmlDecimalMultiply(D, MathConst(MathLn10Text, MathDigits + 20)), MathDigits);
  if LandrixXmlDecimalCompare(P, MathInt(710)) > 0 then
    Result := LandrixXmlDoubleInfinity(False)
  else if LandrixXmlDecimalCompare(P, MathInt(-746)) < 0 then
    Result := LandrixXmlDoubleZero(False)
  else
    Result := MathToDouble(MathExpDecimal(P));
end;

function MathSqrtDouble(const X: TLandrixXmlDouble): TLandrixXmlDouble;
begin
  if LandrixXmlDoubleIsNaN(X) or LandrixXmlDoubleIsZero(X) then
    Result := X
  else if not MathPositive(X) then
    Result := MathNaN
  else if LandrixXmlDoubleIsInfinite(X) then
    Result := X
  else
    Result := MathToDouble(MathSqrtDigits(LandrixXmlDoubleToDecimal(X), MathDigits));
end;

{ math:sin (Kind 0), math:cos (1) or math:tan (2) }
function MathTrig(const X: TLandrixXmlDouble; Kind: Integer): TLandrixXmlDouble;
var
  R, S, C, D: TLandrixXmlDecimal;
  Q: Integer;
begin
  if LandrixXmlDoubleIsNaN(X) or LandrixXmlDoubleIsInfinite(X) then
  begin
    Result := MathNaN;
    Exit;
  end;
  if LandrixXmlDoubleIsZero(X) then
  begin
    if Kind = 1 then
      Result := MathOne
    else
      Result := X;
    Exit;
  end;
  Q := MathReduce(LandrixXmlDoubleToDecimal(X), R);
  { the cosine first: one quadrant on }
  if Kind = 1 then
    Q := (Q + 1) mod 4;
  if Kind = 2 then
  begin
    S := MathSinCosDecimal(R, False);
    C := MathSinCosDecimal(R, True);
    if Odd(Q) then
      D := LandrixXmlDecimalNegate(MathDiv(C, S))
    else
      D := MathDiv(S, C);
  end
  else
  begin
    D := MathSinCosDecimal(R, Odd(Q));
    if Q >= 2 then
      D := LandrixXmlDecimalNegate(D);
  end;
  Result := MathToDouble(D);
end;

{ math:asin (Cosine False) or math:acos (True) }
function MathArcSinCos(const X: TLandrixXmlDouble; Cosine: Boolean): TLandrixXmlDouble;
var
  D, One, A: TLandrixXmlDecimal;
  C: Integer;
begin
  if LandrixXmlDoubleIsNaN(X) or LandrixXmlDoubleIsInfinite(X) then
  begin
    Result := MathNaN;
    Exit;
  end;
  if LandrixXmlDoubleIsZero(X) and not Cosine then
  begin
    Result := X;
    Exit;
  end;
  D := LandrixXmlDoubleToDecimal(X);
  One := MathInt(1);
  C := LandrixXmlDecimalCompare(LandrixXmlDecimalAbs(D), One);
  if C > 0 then
  begin
    Result := MathNaN;
    Exit;
  end;
  if C = 0 then
    A := MathHalfPi(MathDigits + 5)
  else if LandrixXmlDecimalIsZero(D) then
    A := D
  else
    A := MathAtanDecimal(MathDiv(D, MathSqrt(LandrixXmlDecimalSubtract(One,
      LandrixXmlDecimalMultiply(D, D)))));
  if (C = 0) and D.Negative then
    A := LandrixXmlDecimalNegate(A);
  if Cosine then
    A := LandrixXmlDecimalSubtract(MathHalfPi(MathDigits + 5), A);
  Result := MathToDouble(A);
end;

function MathAtan(const X: TLandrixXmlDouble): TLandrixXmlDouble;
begin
  if LandrixXmlDoubleIsNaN(X) or LandrixXmlDoubleIsZero(X) then
    Result := X
  else if LandrixXmlDoubleIsInfinite(X) then
  begin
    if MathPositive(X) then
      Result := MathPiDouble(2)
    else
      Result := MathPiDouble(-2);
  end
  else
    Result := MathToDouble(MathAtanDecimal(LandrixXmlDoubleToDecimal(X)));
end;

{ math:atan2(Y, X), the special values as in IEEE 754 }
function MathAtan2(const Y, X: TLandrixXmlDouble): TLandrixXmlDouble;
var
  A, DY, DX: TLandrixXmlDecimal;
  Sign: Integer;
begin
  if LandrixXmlDoubleIsNaN(Y) or LandrixXmlDoubleIsNaN(X) then
  begin
    Result := MathNaN;
    Exit;
  end;
  if MathPositive(Y) then
    Sign := 1
  else
    Sign := -1;
  if LandrixXmlDoubleIsZero(Y) then
  begin
    if MathPositive(X) then
      Result := Y
    else
      Result := MathPiDouble(4 * Sign);
  end
  else if LandrixXmlDoubleIsInfinite(Y) then
  begin
    if not LandrixXmlDoubleIsInfinite(X) then
      Result := MathPiDouble(2 * Sign)
    else if MathPositive(X) then
      Result := MathPiDouble(Sign)
    else
      Result := MathPiDouble(3 * Sign);
  end
  else if LandrixXmlDoubleIsZero(X) then
    Result := MathPiDouble(2 * Sign)
  else if LandrixXmlDoubleIsInfinite(X) then
  begin
    if MathPositive(X) then
      Result := LandrixXmlDoubleZero(Sign < 0)
    else
      Result := MathPiDouble(4 * Sign);
  end
  else
  begin
    DY := LandrixXmlDoubleToDecimal(Y);
    DX := LandrixXmlDoubleToDecimal(X);
    A := MathDiv(DY, DX);
    if MathMagnitude(A) < -30 then
    begin
      { arctan q = q (1 - q^2/3 ...): below q in magnitude by far less
        than the digits kept; a quotient that is itself halfway between
        two doubles (atan2(5e-324, 2)) must still round towards zero }
      A := MathDivDigits(DY, DX, 800);
      A := LandrixXmlDecimalSubtract(A, LandrixXmlDecimalMultiplyPow10(A, -70));
    end
    else
      A := MathAtanDecimal(A);
    if not MathPositive(X) then
    begin
      if Sign > 0 then
        A := LandrixXmlDecimalAdd(A, MathConst(MathPiText, MathDigits + 5))
      else
        A := LandrixXmlDecimalSubtract(A, MathConst(MathPiText, MathDigits + 5));
    end;
    Result := MathToDouble(A);
    { an underflow towards zero keeps the sign of Y }
    if LandrixXmlDoubleIsZero(Result) and (Sign < 0) then
      Result := LandrixXmlDoubleZero(True);
  end;
end;

{ P (> 0, MathDigits digits) approximates |X|^DY for a non-integral DY:
  if P lies next to a midpoint between two doubles and |X|^DY is that
  midpoint exactly (43291044225^1.5 = 208065^3), returns True and the
  midpoint, which then rounds to even. With DY = Num / 2^B the midpoint
  (2m + 1) * 2^F is exact if (2m + 1)^(2^B) = Odd^Num and F * 2^B =
  EX * Num for |X| = Odd * 2^EX, Odd odd; a negative Num cannot give
  one (the odd parts would have to be 1: powers of two, done before) }
function MathPowTie(const P, DY: TLandrixXmlDecimal; const X: TLandrixXmlDouble;
  out Mid: TLandrixXmlDecimal): Boolean;
var
  D: TLandrixXmlDouble;
  Num, L: TLandrixXmlDecimal;
  B, EX, F: Integer;
  NV, MX, LoBits, MLo: Int64;
begin
  Result := False;
  D := MathToDouble(P);
  if LandrixXmlDoubleIsInfinite(D) then
    Exit;
  { the double below P: Lo = MLo * 2^F, the next one (MLo + 1) * 2^F }
  LoBits := D.Bits;
  if LandrixXmlDecimalCompare(LandrixXmlDoubleToDecimal(D), P) > 0 then
  begin
    if LoBits = 0 then
      Exit;
    Dec(LoBits);
  end;
  MLo := LoBits and ((Int64(1) shl 52) - 1);
  F := Integer((LoBits shr 52) and $7FF);
  if F = 0 then
    F := -1074
  else
  begin
    MLo := MLo or (Int64(1) shl 52);
    Dec(F, 1075);
  end;
  { the midpoint (2 MLo + 1) * 2^(F - 1) }
  Mid := LandrixXmlDecimalMultiply(MathInt(2 * MLo + 1), MathPowerOfTwo(F - 1));
  L := LandrixXmlDecimalAbs(LandrixXmlDecimalSubtract(P, Mid));
  if not LandrixXmlDecimalIsZero(L) and (MathMagnitude(L) > MathMagnitude(Mid) - 45) then
    Exit;
  Num := DY;
  B := 0;
  while not LandrixXmlDecimalIsInteger(Num) do
  begin
    if B = 6 then
      Exit;
    Num := LandrixXmlDecimalMultiply(Num, MathInt(2));
    Inc(B);
  end;
  if not LandrixXmlDecimalTryToInt64(Num, NV) or (NV <= 0) or (NV > 4000) then
    Exit;
  MathSplit(X, MX, EX);
  while not Odd(MX) do
  begin
    MX := MX shr 1;
    Inc(EX);
  end;
  { the powers of two first, then the odd parts (at most 54 * 64 bits on
    the left: a right side of more digits cannot be equal) }
  if (Int64(F) - 1) * (Int64(1) shl B) <> Int64(EX) * NV then
    Exit;
  L := MathPower(MathInt(2 * MLo + 1), 1 shl B);
  if Int64(MathCoefficientDigits(MathInt(MX))) - 1 > (Int64(MathCoefficientDigits(L)) + 1) div NV then
    Exit;
  Result := LandrixXmlDecimalCompare(L, MathPower(MathInt(MX), Integer(NV))) = 0;
end;

{ math:pow(X, Y), the special values as F&O 3.1 4.8.7 lists them }
function MathPow(const X, Y: TLandrixXmlDouble): TLandrixXmlDouble;
var
  DX, DY, P, KD, Mid: TLandrixXmlDecimal;
  YInteger, YOdd, Negative: Boolean;
  N, M, K: Int64;
  C, E: Integer;
begin
  if LandrixXmlDoubleIsZero(Y) or (LandrixXmlDoubleCompare(X, MathOne) = 0) then
  begin
    Result := MathOne;
    Exit;
  end;
  if LandrixXmlDoubleIsNaN(X) or LandrixXmlDoubleIsNaN(Y) then
  begin
    Result := MathNaN;
    Exit;
  end;
  if LandrixXmlDoubleIsInfinite(Y) then
  begin
    C := LandrixXmlDoubleCompare(LandrixXmlDoubleAbs(X), MathOne);
    if C = 0 then
      Result := MathOne
    else if (C < 0) = MathPositive(Y) then
      Result := LandrixXmlDoubleZero(False)
    else
      Result := LandrixXmlDoubleInfinity(False);
    Exit;
  end;
  DY := LandrixXmlDoubleToDecimal(Y);
  YInteger := LandrixXmlDecimalIsInteger(DY);
  YOdd := YInteger and not LandrixXmlDecimalIsZero(LandrixXmlDecimalModulo(DY, MathInt(2)));
  Negative := not MathPositive(X) and YOdd;
  if LandrixXmlDoubleIsZero(X) or LandrixXmlDoubleIsInfinite(X) then
  begin
    { 0^y and inf^y: zero or infinity, negative for a negative base and
      an odd y }
    if MathPositive(Y) = LandrixXmlDoubleIsZero(X) then
      Result := LandrixXmlDoubleZero(Negative)
    else
      Result := LandrixXmlDoubleInfinity(Negative);
    Exit;
  end;
  if not MathPositive(X) and not YInteger then
  begin
    Result := MathNaN;
    Exit;
  end;
  YInteger := YInteger and LandrixXmlDecimalTryToInt64(DY, N);
  if not YInteger then
    N := 0;
  MathSplit(X, M, E);
  KD := LandrixXmlDecimalMultiply(MathInt(Int64(E) + 52), DY);
  if (M = Int64(1) shl 52) and LandrixXmlDecimalIsInteger(KD) then
  begin
    { a power of two whose power is a power of two (4^-537.5 = 2^-1075):
      exactly, so that a result halfway between two subnormals is
      rounded right }
    if not LandrixXmlDecimalTryToInt64(KD, K) then
      K := Int64(100000) * LandrixXmlDecimalSign(KD);
    if K > 1100 then
      Result := LandrixXmlDoubleInfinity(Negative)
    else if K < -1100 then
      Result := LandrixXmlDoubleZero(Negative)
    else
    begin
      P := MathPowerOfTwo(Integer(K));
      if Negative then
        P := LandrixXmlDecimalNegate(P);
      Result := MathToDouble(P);
      if Negative and LandrixXmlDoubleIsZero(Result) then
        Result := LandrixXmlDoubleZero(True);
    end;
    Exit;
  end;
  DX := LandrixXmlDecimalAbs(LandrixXmlDoubleToDecimal(X));
  if YInteger and (N >= -64) and (N <= 64) and
    (MathCoefficientDigits(DX) * Abs(N) <= 4000) and (Abs((Int64(MathMagnitude(DX)) + 1) * N) <= 400) then
  begin
    { a small integral power exactly }
    P := MathPower(DX, Integer(Abs(N)));
    if N < 0 then
      P := MathDivDigits(MathInt(1), P, MathDigits);
  end
  else
  begin
    P := MathRound(LandrixXmlDecimalMultiply(MathLnDecimal(LandrixXmlDoubleAbs(X)), DY), MathDigits);
    if LandrixXmlDecimalCompare(P, MathInt(710)) > 0 then
    begin
      Result := LandrixXmlDoubleInfinity(Negative);
      Exit;
    end;
    if LandrixXmlDecimalCompare(P, MathInt(-746)) < 0 then
    begin
      Result := LandrixXmlDoubleZero(Negative);
      Exit;
    end;
    P := MathExpDecimal(P);
    if not YInteger and MathPowTie(P, DY, X, Mid) then
      P := Mid;
  end;
  if Negative then
    P := LandrixXmlDecimalNegate(P);
  Result := MathToDouble(P);
  if Negative and LandrixXmlDoubleIsZero(Result) then
    Result := LandrixXmlDoubleZero(True);
end;

{ math:e }
function MathEDouble: TLandrixXmlDouble;
begin
  Result := MathToDouble(MathConst(MathEText, MathDigits));
end;

{ sinh X by its series, |X| <= 1: from the exponential function the digits
  of a small X would be lost }
function MathSinhSeries(const X: TLandrixXmlDecimal): TLandrixXmlDecimal;
var
  Square, Term: TLandrixXmlDecimal;
  N: Integer;
begin
  Square := MathMul(X, X);
  Term := X;
  Result := X;
  N := 1;
  repeat
    Term := MathDiv(MathMul(Term, Square), MathInt((Int64(N) + 1) * (Int64(N) + 2)));
    Result := MathAdd(Result, Term);
    Inc(N, 2);
  until MathNegligible(Term, Result);
end;

{ math:cosh (Kind 0), math:sinh (1) or math:tanh (2) }
function MathHyperbolic(const X: TLandrixXmlDouble; Kind: Integer): TLandrixXmlDouble;
var
  D, E, S, C: TLandrixXmlDecimal;
begin
  if LandrixXmlDoubleIsNaN(X) then
  begin
    Result := X;
    Exit;
  end;
  if LandrixXmlDoubleIsZero(X) then
  begin
    Result := X;
    if Kind = 0 then
      Result := MathOne;
    Exit;
  end;
  { the limits, also where the nearest double is already the limit }
  Result := MathOne;
  if Kind < 2 then
    Result := LandrixXmlDoubleInfinity(False);
  if (Kind > 0) and not MathPositive(X) then
    Result := LandrixXmlDoubleNegate(Result);
  if LandrixXmlDoubleIsInfinite(X) then
    Exit;
  D := MathRound(LandrixXmlDoubleToDecimal(X), MathDigits);
  E := D;
  if LandrixXmlDecimalSign(E) < 0 then
    E := LandrixXmlDecimalNegate(E);
  if LandrixXmlDecimalCompare(E, MathInt(711)) > 0 then
    Exit;
  if (Kind = 2) and (LandrixXmlDecimalCompare(E, MathInt(30)) > 0) then
    Exit;
  C := MathExpDecimal(D);
  S := MathDiv(MathInt(1), C);
  if LandrixXmlDecimalCompare(E, MathInt(1)) <= 0 then
    E := MathSinhSeries(D)
  else
    E := MathDiv(MathSub(C, S), MathInt(2));
  C := MathDiv(MathAdd(C, S), MathInt(2));
  case Kind of
    0: Result := MathToDouble(C);
    1: Result := MathToDouble(E);
  else
    Result := MathToDouble(MathDiv(E, C));
  end;
end;
