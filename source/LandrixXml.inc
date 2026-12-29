{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Central compiler switches. Included at the top of every unit, directly
  after the unit header. }

{$IFDEF FPC}
  {$MODE DELPHI}
  {$H+}
  { FPC 3.3.1 computes Double in extended precision by default in this
    mode on x86_64 Linux (FPC 3.2 does not): the scaling in
    LandrixXmlConvert would round twice }
  {$EXCESSPRECISION OFF}
  { Note 6058 "call to subroutine marked as inline is not inlined" is about
    RTL routines (Move, CompareMem) on some targets, not about our code. }
  {$WARN 6058 OFF}
  { Warning 6060 "case statement does not handle all possible cases"
    (known from FPC 3.2.4 on, reported by 3.3.1 since 2026-11): the case
    statements on enumerations handle the values they mean, the others
    fall through on purpose. }
  { not $IF: Delphi 6 evaluates it inside IFDEF FPC; not 3.2.2 and the
    3.2.3 snapshots, which do not know the number }
  {$IFNDEF VER3_2_2}
    {$IFNDEF VER3_2_3}
      {$WARN 6060 OFF}
    {$ENDIF}
  {$ENDIF}
{$ENDIF}

{$B-} { short-circuit boolean evaluation }
{$H+} { long strings }
{$J-} { typed constants are read-only }
{$T-} { untyped @ operator, as in default Delphi projects }
{$X+} { extended syntax }

{$IFNDEF FPC}
  {$IF CompilerVersion >= 20.0}
    { Delphi 2009+: string = UnicodeString, Char = WideChar }
    {$DEFINE LANDRIXXML_UNICODE}
  {$IFEND}
  {$IF CompilerVersion >= 15.0}
    { Delphi 7+: the byte-level tokenizer uses pointers on purpose }
    {$WARN UNSAFE_TYPE OFF}
    {$WARN UNSAFE_CODE OFF}
    {$WARN UNSAFE_CAST OFF}
  {$IFEND}
{$ENDIF}
