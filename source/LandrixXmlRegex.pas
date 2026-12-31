{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Regular expressions in the dialects of XML Schema (pattern facet) and
  XPath (fn:matches, fn:replace, fn:tokenize), for the validation units.

  Matching works on Unicode code points with a Pike VM (a Thompson NFA
  simulation that keeps the priority of alternatives and greedy
  quantifiers), so one match takes time linear in the input for every
  pattern without back-references and lookahead: untrusted documents cannot
  trigger catastrophic backtracking. Patterns with back-references (XPath
  modes) or lookahead (xrmXPath40) run on a backtracking matcher over the same program instead, limited
  to BacktrackSteps steps per call of Matches, Replace or Tokenize
  (ELandrixXmlError with xecLimit beyond, never a silent mismatch). In
  both matchers an iteration of a loop that consumes nothing ends the
  loop, keeping its captures (as Saxon: "(a*)+b" on "aaab" gives an
  empty group 1). Every character a back-reference compares counts
  as a step; a search that is quadratic in the input (such as
  <([a-z]+)>.*</\1> without a match) reaches the limit at a few thousand
  characters, and so does one with .* in a lookahead that is tried at
  every place. Its undo trail grows with the steps (a few hundred MB at
  the limit) and is freed after the call.
  Replace and Tokenize search again after every match, so a pattern whose
  match attempts run to the end of the input can take quadratic time
  there, as with Saxon. Matches are leftmost-first, as with a backtracking
  engine such as Saxon's. Compiled programs are limited to about 100000
  instructions and groups and class subtractions to a nesting depth of
  1000 and, on Windows, to 64 KB of stack while parsing (ELandrixXmlError
  with xecLimit); a single character counted
  2147483647 or more times never matches (no string is that long), and
  one counted at least less than 50000 times and up to a number too
  large for the program (1 to 6826666, say) is compiled without an upper
  limit: the same for every string of at most that many characters, and
  xecLimit for a longer one.

  Supported: alternation, groups (xrmXPath31 also non-capturing (?:...)),
  the quantifiers ? * + and counted repetitions (n; n or more; n to m),
  '.', character class expressions with ranges, negation and subtraction,
  the escapes \n \r \t, \\ and the other single-character escapes,
  \s \S \i \I \c \C \d \D \w \W, the category escapes \p and \P with a
  category name such as L or Lu (Unicode 6.2.0, as Saxon; in xrmXsd the
  classes of Xerces: categories of Unicode 15.0.0 in the Basic
  Multilingual Plane, \d the digits of Unicode 3.1.0, \i and \c from XML
  1.0 Fourth Edition, Appendix B, '.' not U+2028 and U+2029, see
  SetFromXsdCategories); in XPath mode
  ^ and $
  (start and end of the string), the reluctant quantifiers ?? *? +? and
  the counted ones followed by ? (the shortest match first), and the flags s ('.' also matches
  LF and CR), m (^ and $ also at line ends: ^ after every LF that is not
  the last character, $ before every LF, as Saxon), x (white space
  removed outside character class expressions before parsing), i (a
  character or range also matches its case variants, those of Saxon
  (LandrixXmlCaseVariantsData.inc), added before negation and
  subtraction; \p, \P and the multi-character escapes are unchanged)
  and, in xrmXPath31 and xrmXPath40, q (every character literal; Replace then takes
  the replacement literally). XSD patterns match the whole string, take
  no flags, and ^ and $ are ordinary characters there.
  Back-references \N (XPath modes): a first digit 1-9, further digits
  as long as the number does not exceed the groups opened so far; the
  group must exist and be closed before the reference, and a reference
  inside a character class is invalid. A group that took part in no
  match matches the empty string; with the flag i characters compare
  case-blind.
  Block escapes (\p or \P with Is and a block name; xrmXPath31 and
  xrmXPath20 ignore spaces, underscores, tabs and line ends after Is, as Saxon;
  xrmXsd also takes the plain block name with its spaces, as Xerces):
  the XPath modes know the blocks as Saxon (Unicode up to 6.0, old names
  such as IsGreek kept), xrmXsd those of the Java runtime's Xerces
  (Unicode 3.1, no surrogate blocks; Xerces deviation: reM77, reN75,
  HighSurrogates); LandrixXmlBlockData.inc. An unknown block name makes
  the pattern invalid. Invalid patterns and
  flags raise xecRegex.

  The mode xrmXPath40 (XPath 4.0) is xrmXPath31 and more:
  - the lookaheads (?=...) and (?!...) and the lookbehinds (?<=...) and
    (?<!...), also written (*positive_lookahead:...),
    (*negative_lookahead:...), (*positive_lookbehind:...) and
    (*negative_lookbehind:...). A lookahead is decided by the first way
    it matches: its groups are not tried again. A group in a positive one
    captures, one in a negative one never does. A lookbehind consists of
    alternatives of single-character items (characters, escapes, classes and
    '.'), without groups, quantifiers, ^ and $
  - named groups (?<name>...), numbered as the others, and \k<name>; at
    most 1000 names (xecLimit). A back-reference to a group in a
    lookahead matches only where that group ended or further on
  - \b and \B, where a word (characters of \w) starts or ends, or not
  - \# and the flag c: comments, from a # outside a class to the next one
    or the end of the pattern
  - \p and \P with Script= or Script_Extensions= and a script name or
    alias of Unicode 15.0.0 (LandrixXmlScriptData.inc); the categories
    are those of xrmXPath31
  - with the flag m, $ at the end of the string only if the last
    character is not an LF
  - with the flag i the case variants are the characters with the same
    lower-case or upper-case form
  - no quantifier after ^, $ and the other assertions, and no spaces or
    underscores in a block name.

  A hyphen in a character class follows XML Schema 1.0 in the modes XSD
  (as Xerces) and XPath 2.0: a literal hyphen only at the start or end of
  the class (or before a subtraction). In xrmXPath31 and xrmXPath40 it follows
  XML Schema 1.1 and XPath 3.1, as Saxon: a hyphen after a range or a class escape, or
  before ']' or '-[', is a literal, but two unescaped hyphens in a row
  are only allowed before '['. In both modes a range cannot start or end
  with an unescaped hyphen.

  Known differences from Saxon: a reluctant repetition whose body can
  match nothing reluctantly, as "(?:a*?)+?b" or "(b*?)*?c", may match
  further left: in "ab" and "abc" these find "ab" and "bc", Saxon only
  "b" and "c" (it gives up a body after an empty iteration); and the
  category Cs is not
  known in the XPath modes (Saxon has no table for it either, and UTF-8
  input never contains surrogates; xrmXsd takes it, as Xerces). }

unit LandrixXmlRegex;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  LandrixXmlBase,
  LandrixXmlUnicode;

type
  TLandrixXmlRegexMode = (
    xrmXsd,    { XML Schema pattern facet: the whole string must match
                 (Matches only; Replace, Tokenize and Analyze are meant
                 for the XPath modes and anchor only the end here) }
    xrmXPath31,  { fn:matches and friends as Saxon (XPath 3.1): a match
                 anywhere, ^ and $ anchors, (?:...) groups, the
                 character classes of XML Schema 1.1 }
    xrmXPath20,{ XPath 2.0: as xrmXPath31, but no (?:...) groups and the
                 character classes of XML Schema 1.0 }
    xrmXPath40 { XPath 4.0 (a draft): as xrmXPath31, with lookahead,
                 lookbehind, named groups, word boundaries, comments and
                 scripts. Matches and Analyze give what the functions of
                 XPath 4.0 are defined on; Replace and Tokenize keep the
                 rules of XPath 3.1 (no $<name>, no zero-length match) }
  );

const
  { the name of xrmXPath31 before 1.0 }
  xrmXPath = xrmXPath31;

type
  { Internal compiled forms, public only because Delphi 6 has no nested
    types. }
  TLandrixXmlRegexOp = (xroSet, xroSplit, xroJump, xroSave, xroStart, xroEnd, xroMatch,
    xroBackRef, xroLineEnd, xroWord, xroBehind, xroLook, xroLookEnd, xroAfterGroup,
    xroBlindRef);
  TLandrixXmlRegexInstr = record
    Op: TLandrixXmlRegexOp;
    A: Integer; { set index, save slot, relative target (of xroBehind
                  and xroLook what follows the assertion) or group }
    B: Integer; { second relative target of xroSplit; 1 for a
                  case-blind back-reference (xroBlindRef is one with the case
                  variants of xrmXPath40); 1 for a negated assertion }
  end;
  TLandrixXmlRegexCode = array of TLandrixXmlRegexInstr;
  { Sorted disjoint code point ranges: Lo0, Hi0, Lo1, Hi1, ... }
  TLandrixXmlRegexSet = array of Integer;

  TLandrixXmlRegex = class
  private
    FMode: TLandrixXmlRegexMode;
    FPattern: TLandrixXmlCodePoints;
    FPos: Integer;
    FSets: array of TLandrixXmlRegexSet;
    FSetCount: Integer;
    FCode: TLandrixXmlRegexCode;
    FGroupCount: Integer;
    FMatchesEmpty: Boolean;
    FSource: TLandrixXmlUtf8;
    FDepth: Integer;
    { the stack at the start of the constructor (MaxParseStack) }
    FStackBase: Pointer;
    FDotAll: Boolean;
    FMultiLine: Boolean;
    FLiteral: Boolean;
    FCaseless: Boolean;
    FGroupClosed: array of Boolean;
    { the capturing group each group is written in (0: none) and the one
      being parsed }
    FGroupParent: array of Integer;
    FOpenGroup: Integer;
    { back-references or lookaheads: the pattern needs the backtracking
      matcher }
    FBacktracks: Boolean;
    { the longest string the program decides: the smallest upper limit
      ParsePiece left out, MaxInt if none }
    FMaxText: Integer;
    FLoopHead: array of Boolean;
    { the number of loop bodies around each PC (for a loop head the depth
      of its loop), and where the marks of the Pike VM start for each PC
      (FLoopDepth[PC] + 1 of them, see AddThread; one for a set or match,
      and for every PC of a pattern that FBacktracks, which the Pike VM
      does not run); one entry more at the end }
    FLoopDepth: array of Integer;
    FMarkBase: array of Integer;
    { xrmXPath40: the names of the groups ('' for none), whether a group is
      written in a lookahead, the lookaheads around the place being
      parsed, whether the atom parsed last is an assertion, and the set
      of \w once it is needed (else -1) }
    FGroupNames: array of string;
    FNameCount: Integer;
    FGroupInLook: array of Boolean;
    FLookDepth: Integer;
    FAssertion: Boolean;
    FWordSet: Integer;
    procedure Error(const Msg: string);
    function CharSet(Lo, Hi: Integer): TLandrixXmlRegexSet;
    procedure Nest;
    function AtEnd: Boolean;
    function Peek: Integer;
    function PeekAt(Offset: Integer): Integer;
    function AddSet(const S: TLandrixXmlRegexSet): Integer;
    function ParseRegExp: TLandrixXmlRegexCode;
    function ParseBranch: TLandrixXmlRegexCode;
    function ParsePiece: TLandrixXmlRegexCode;
    function ParseAtom: TLandrixXmlRegexCode;
    function ParseQuantity(out Min, Max: Integer): Boolean;
    function ParseClassExpr: TLandrixXmlRegexSet;
    function ParseEscape(out CodePoint: Integer): TLandrixXmlRegexSet;
    function ParseCategory(Negated: Boolean): TLandrixXmlRegexSet;
    function ParseBackReference: TLandrixXmlRegexCode;
    function BackReference(Group: Integer): TLandrixXmlRegexCode;
    function ParseGroupStart(out Name: string): Integer;
    function ParseName: string;
    function ParseBehind(Negated: Boolean): TLandrixXmlRegexCode;
    function ParseWordOrName: TLandrixXmlRegexCode;
  protected
    { for the XPath evaluator: the name of Group (1 .. GroupCount) in
      xrmXPath40, '' for none, and whether it is written in a lookahead }
    function GroupName(Group: Integer): string;
    function GroupInLookahead(Group: Integer): Boolean;
  public
    { Compiles Pattern with Flags (see LandrixXmlRegexFlagsValid; xecRegex
      for invalid flags). }
    constructor Create(const Pattern: TLandrixXmlUtf8; Mode: TLandrixXmlRegexMode;
      const Flags: TLandrixXmlUtf8 = '');
    { XSD mode: True if the whole of S matches. XPath mode: True if the
      pattern matches somewhere in S (fn:matches). }
    function Matches(const S: TLandrixXmlUtf8): Boolean;
    { fn:replace: every non-overlapping match, leftmost first, replaced by
      Replacement, in which $N stands for group N (the longest number not
      above GroupCount, a single digit if GroupCount is below 10 as with
      Saxon; an unmatched group gives '') and \$ and \\ for $
      and \ (with the flag q the replacement is literal). Raises xecRegex
      if the pattern matches the empty string or the replacement is
      invalid. }
    function Replace(const S, Replacement: TLandrixXmlUtf8): TLandrixXmlUtf8;
    { fn:tokenize: the parts of S between matches (an empty S gives no
      part). Raises xecRegex if S is not empty and the pattern matches the
      empty string. }
    function Tokenize(const S: TLandrixXmlUtf8): TLandrixXmlUtf8Array;
    { xsl:analyze-string: S as code points (Text) and its matches from
      left to right, per match 2 * (GroupCount + 1) code point positions
      (start and end of the match, then of each group, -1 for a group that
      did not take part). A zero-length match is a match too; the next one
      is searched from the code point after it (XSLT 3.0 17.1), after any
      other match at its end. }
    function Analyze(const S: TLandrixXmlUtf8; out Text: TLandrixXmlCodePoints): TLandrixXmlCodePoints;
    property GroupCount: Integer read FGroupCount;
    { the capturing group that Group (1 .. GroupCount) is written in, 0
      if none (fn:analyze-string nests the groups by it) }
    function GroupParent(Group: Integer): Integer;
    { True if the pattern matches the empty string (fn:replace,
      fn:tokenize and fn:analyze-string then raise FORX0003, but not in
      XPath 4.0). }
    property MatchesEmptyString: Boolean read FMatchesEmpty;
    property Mode: TLandrixXmlRegexMode read FMode;
    property Source: TLandrixXmlUtf8 read FSource;
  end;

{ True if Flags is valid for Mode: no flag in xrmXsd; s, m, i, x in
  xrmXPath20; also q in xrmXPath31, q and c in xrmXPath40. Letters may
  repeat. }
function LandrixXmlRegexFlagsValid(const Flags: TLandrixXmlUtf8; Mode: TLandrixXmlRegexMode): Boolean;

implementation

{$I LandrixXmlCaseVariantsData.inc}
{$I LandrixXmlBlockData.inc}
{$I LandrixXmlXsdClassData.inc}
{$I LandrixXmlNameData4.inc}
{$I LandrixXmlScriptData.inc}

const
  MaxCodePoint = $10FFFF;
  { Limit of the compiled program; counted repetitions are written out. }
  MaxInstructions = 100000;
  { the marks of the Pike VM: instructions times enclosing loops }
  MaxMarks = 4000000;
  { Limit of nested groups and class subtractions (recursive parser). }
  MaxDepth = 1000;
  { The stack the recursive parser may use: on Windows a pattern may be
    compiled at run time near the end of the stack budget of an XPath or
    XSLT run (LandrixXmlDefaultMaxStackBytes), which leaves a quarter of
    the stack (256 KB of 1 MB). A group level takes about 0.5 KB with
    Delphi Win64, so 1000 levels would not fit there; 64 KB hold about
    120 nested groups with Win64 and 230 to 300 with Win32 (class
    subtractions take less). Elsewhere there is no
    default budget and the stack is 8 MB: only MaxDepth counts there in
    practice. }
{$IFDEF MSWINDOWS}
  MaxParseStack = 64 * 1024;
{$ELSE}
  MaxParseStack = 4 * 1024 * 1024;
{$ENDIF}
  { Steps of the backtracking matcher per call of Matches, Replace or
    Tokenize (patterns with back-references or lookahead). }
  BacktrackSteps = 10000000;
  { Limit of the named groups (each new name is compared with the others) }
  MaxNames = 1000;
  Unbounded = -1;

  CharTab = 9;
  CharLf = 10;
  CharCr = 13;

{ ---------------------------------------------------------------------- }
{ Code point sets                                                        }
{ ---------------------------------------------------------------------- }

function SetRange(Lo, Hi: Integer): TLandrixXmlRegexSet;
begin
  Result := nil;
  SetLength(Result, 2);
  Result[0] := Lo;
  Result[1] := Hi;
end;

{ Sorts the ranges by Lo and merges overlapping or adjacent ones. }
procedure SetNormalize(var S: TLandrixXmlRegexSet);
var
  I, J, N, Lo, Hi: Integer;
begin
  N := Integer(Length(S)) div 2;
  { insertion sort: the sets are small or already sorted }
  for I := 1 to N - 1 do
  begin
    Lo := S[2 * I];
    Hi := S[2 * I + 1];
    J := I - 1;
    while (J >= 0) and (S[2 * J] > Lo) do
    begin
      S[2 * J + 2] := S[2 * J];
      S[2 * J + 3] := S[2 * J + 1];
      Dec(J);
    end;
    S[2 * J + 2] := Lo;
    S[2 * J + 3] := Hi;
  end;
  J := -1;
  for I := 0 to N - 1 do
  begin
    if (J >= 0) and (S[2 * I] <= S[2 * J + 1] + 1) then
    begin
      if S[2 * I + 1] > S[2 * J + 1] then
        S[2 * J + 1] := S[2 * I + 1];
    end
    else
    begin
      Inc(J);
      S[2 * J] := S[2 * I];
      S[2 * J + 1] := S[2 * I + 1];
    end;
  end;
  SetLength(S, 2 * (J + 1));
end;

function SetUnion(const A, B: TLandrixXmlRegexSet): TLandrixXmlRegexSet;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(A) + Length(B));
  for I := 0 to Integer(Length(A)) - 1 do
    Result[I] := A[I];
  for I := 0 to Integer(Length(B)) - 1 do
    Result[Integer(Length(A)) + I] := B[I];
  SetNormalize(Result);
end;

{ Complement within 0 .. U+10FFFF; S must be normalized. }
function SetComplement(const S: TLandrixXmlRegexSet): TLandrixXmlRegexSet;
var
  I, N, Next: Integer;
begin
  Result := nil;
  SetLength(Result, Length(S) + 2);
  N := 0;
  Next := 0;
  I := 0;
  while I < Length(S) do
  begin
    if S[I] > Next then
    begin
      Result[N] := Next;
      Result[N + 1] := S[I] - 1;
      Inc(N, 2);
    end;
    Next := S[I + 1] + 1;
    Inc(I, 2);
  end;
  if Next <= MaxCodePoint then
  begin
    Result[N] := Next;
    Result[N + 1] := MaxCodePoint;
    Inc(N, 2);
  end;
  SetLength(Result, N);
end;

{ A without B; both normalized. }
function SetSubtract(const A, B: TLandrixXmlRegexSet): TLandrixXmlRegexSet;
var
  C: TLandrixXmlRegexSet;
  I, J, N, Lo, Hi: Integer;
begin
  { A and (not B) by a merge of the two sorted range lists }
  C := SetComplement(B);
  Result := nil;
  SetLength(Result, Length(A) + Length(C));
  N := 0;
  I := 0;
  J := 0;
  while (I < Length(A)) and (J < Length(C)) do
  begin
    if A[I] > C[J] then
      Lo := A[I]
    else
      Lo := C[J];
    if A[I + 1] < C[J + 1] then
      Hi := A[I + 1]
    else
      Hi := C[J + 1];
    if Lo <= Hi then
    begin
      Result[N] := Lo;
      Result[N + 1] := Hi;
      Inc(N, 2);
    end;
    if A[I + 1] < C[J + 1] then
      Inc(I, 2)
    else
      Inc(J, 2);
  end;
  SetLength(Result, N);
end;

function SetContains(const S: TLandrixXmlRegexSet; CodePoint: Integer): Boolean;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := Integer(Length(S)) div 2 - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if CodePoint < S[2 * Mid] then
      Hi := Mid - 1
    else if CodePoint > S[2 * Mid + 1] then
      Lo := Mid + 1
    else
    begin
      Result := True;
      Exit;
    end;
  end;
  Result := False;
end;

function SetFromCategories(Categories: TLandrixXmlUnicodeCategories): TLandrixXmlRegexSet;
var
  I, N, Lo, Hi: Integer;
  Category: TLandrixXmlUnicodeCategory;
  AssignedSet: TLandrixXmlRegexSet;
begin
  { Delphi 6 warns about managed locals assigned in one branch only }
  AssignedSet := nil;
  Result := nil;
  SetLength(Result, 2 * LandrixXmlUnicodeRangeCount);
  N := 0;
  for I := 0 to LandrixXmlUnicodeRangeCount - 1 do
  begin
    LandrixXmlUnicodeRange(I, Lo, Hi, Category);
    if Category in Categories then
    begin
      Result[N] := Lo;
      Result[N + 1] := Hi;
      Inc(N, 2);
    end;
  end;
  SetLength(Result, N);
  SetNormalize(Result);
  if xucCn in Categories then
  begin
    { unassigned code points are the gaps of the table }
    AssignedSet := SetFromCategories([Low(TLandrixXmlUnicodeCategory)..High(TLandrixXmlUnicodeCategory)] -
      [xucCn]);
    Result := SetUnion(Result, SetComplement(AssignedSet));
  end;
end;

{ The XPath modes: XML 1.0 fifth edition NameStartChar (\i) and NameChar (\c), as
  LandrixXmlIsNameStartChar and LandrixXmlIsNameChar. }
function SetNameStart: TLandrixXmlRegexSet;
const
  R: array[0..31] of Integer = (Ord(':'), Ord(':'), Ord('A'), Ord('Z'), Ord('_'), Ord('_'),
    Ord('a'), Ord('z'), $C0, $D6, $D8, $F6, $F8, $2FF, $370, $37D, $37F, $1FFF, $200C, $200D,
    $2070, $218F, $2C00, $2FEF, $3001, $D7FF, $F900, $FDCF, $FDF0, $FFFD, $10000, $EFFFF);
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(R));
  for I := 0 to High(R) do
    Result[I] := R[I];
  SetNormalize(Result);
end;

function SetNameChar: TLandrixXmlRegexSet;
const
  R: array[0..9] of Integer = (Ord('-'), Ord('.'), Ord('0'), Ord('9'), $B7, $B7,
    $300, $36F, $203F, $2040);
var
  Extra: TLandrixXmlRegexSet;
  I: Integer;
begin
  Extra := nil;
  SetLength(Extra, Length(R));
  for I := 0 to High(R) do
    Extra[I] := R[I];
  SetNormalize(Extra);
  Result := SetUnion(SetNameStart, Extra);
end;

{ The sorted ranges Lo, Hi, Lo, Hi ... of a generated table as a set. }
function SetFromRanges(const R: array of Integer): TLandrixXmlRegexSet;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(R));
  for I := 0 to Integer(High(R)) do
    Result[I] := R[I];
  SetNormalize(Result);
end;

{ The XML Schema mode follows the Java runtime's Xerces (checked against it
  in tests/data/regex/xsd-classes.txt): the general categories of Unicode
  15.0.0 in the Basic Multilingual Plane (LandrixXmlXsdClassData.inc). A
  character above U+FFFF is in no category; it counts as unassigned for
  the category Cn itself (AllCn), not for C or \w. Xerces deviation, not
  in the test suite. }
function SetFromXsdCategories(Categories: TLandrixXmlUnicodeCategories; AllCn: Boolean): TLandrixXmlRegexSet;
var
  I, N: Integer;
  AssignedSet: TLandrixXmlRegexSet;
begin
  AssignedSet := nil;
  Result := nil;
  SetLength(Result, 2 * XsdCategoryCount);
  N := 0;
  for I := 0 to XsdCategoryCount - 1 do
    if TLandrixXmlUnicodeCategory(XsdCategoryOf[I]) in Categories then
    begin
      Result[N] := XsdCategoryLo[I];
      Result[N + 1] := XsdCategoryHi[I];
      Inc(N, 2);
    end;
  SetLength(Result, N);
  SetNormalize(Result);
  if xucCn in Categories then
  begin
    { the unassigned code points of the plane are the gaps of the table }
    AssignedSet := SetFromXsdCategories([Low(TLandrixXmlUnicodeCategory)..High(TLandrixXmlUnicodeCategory)] -
      [xucCn], False);
    Result := SetUnion(Result, SetComplement(SetUnion(AssignedSet, SetRange($10000, MaxCodePoint))));
    if AllCn then
      Result := SetUnion(Result, SetRange($10000, MaxCodePoint));
  end;
end;

{ \i and \c of the XML Schema mode, as Xerces: the classes of XML 1.0
  Fourth Edition, Appendix B (LandrixXmlNameData4.inc; Letter, '_' and ':'
  for \i, NameChar for \c), where Xerces' \i also takes the
  characters of these ranges (asked from Xerces; the Fourth Edition
  has none of them in Letter). The suite expects the name characters of
  XML 1.0 Fifth Edition (Xerces deviation: xv005, xv006, xv100i). }
function SetXsdNameStart: TLandrixXmlRegexSet;
const
  Extra: array[0..15] of Integer = (Ord(':'), Ord(':'), Ord('_'), Ord('_'), $1C4, $1CC, $2B0, $2BA,
    $2C2, $2D1, $FF66, $FF9F, $1D790, $1D7A8, $1D7AA, $1D7C9);
begin
  Result := SetUnion(SetUnion(SetFromRanges(XmlLetter4Ranges), SetFromRanges(Extra)),
    SetRange($2FA1B, $2FA1D));
end;

{ The characters of the block Name ('IsBasicLatin'): from the XPath table
  (Saxon) or, for XSD, the Xerces table; False for an unknown name. }
function FindBlock(const Name: string; Xsd: Boolean; out S: TLandrixXmlRegexSet): Boolean;
var
  I, J, N: Integer;
begin
  S := nil;
  Result := False;
  if Xsd then
  begin
    I := 0;
    while (I < XsdBlockCount) and (XsdBlockNames[I] <> Name) do
      Inc(I);
    if I = XsdBlockCount then
      Exit;
    SetLength(S, 2 * (XsdBlockFirst[I + 1] - XsdBlockFirst[I]));
    N := 0;
    for J := XsdBlockFirst[I] to XsdBlockFirst[I + 1] - 1 do
    begin
      S[N] := XsdBlockLo[J];
      S[N + 1] := XsdBlockHi[J];
      Inc(N, 2);
    end;
  end
  else
  begin
    I := 0;
    while (I < XPathBlockCount) and (XPathBlockNames[I] <> Name) do
      Inc(I);
    if I = XPathBlockCount then
      Exit;
    SetLength(S, 2 * (XPathBlockFirst[I + 1] - XPathBlockFirst[I]));
    N := 0;
    for J := XPathBlockFirst[I] to XPathBlockFirst[I + 1] - 1 do
    begin
      S[N] := XPathBlockLo[J];
      S[N + 1] := XPathBlockHi[J];
      Inc(N, 2);
    end;
  end;
  Result := True;
end;

{ The characters Lo .. Hi and their case variants (flag i): the variants
  of the table keys within the range. }
function SetWithCaseVariants(Lo, Hi: Integer): TLandrixXmlRegexSet;
var
  First, Last, Mid, I, J, N: Integer;
begin
  Result := nil;
  { the first key >= Lo }
  First := 0;
  Last := CaseVariantCount;
  while First < Last do
  begin
    Mid := (First + Last) div 2;
    if CaseVariantKeys[Mid] < Lo then
      First := Mid + 1
    else
      Last := Mid;
  end;
  N := 0;
  I := First;
  while (I < CaseVariantCount) and (CaseVariantKeys[I] <= Hi) do
  begin
    Inc(N, CaseVariantStarts[I + 1] - CaseVariantStarts[I]);
    Inc(I);
  end;
  SetLength(Result, 2 * N + 2);
  Result[0] := Lo;
  Result[1] := Hi;
  N := 2;
  I := First;
  while (I < CaseVariantCount) and (CaseVariantKeys[I] <= Hi) do
  begin
    for J := CaseVariantStarts[I] to CaseVariantStarts[I + 1] - 1 do
    begin
      Result[N] := CaseVariantPool[J];
      Result[N + 1] := CaseVariantPool[J];
      Inc(N, 2);
    end;
    Inc(I);
  end;
  SetNormalize(Result);
end;

const
  { xrmXPath40: the characters with one lower-case or one upper-case form
    that the table of case variants does not have; U+0130, which it has,
    shares its forms with no other character }
  MoreVariants: array[0..7] of Integer = ($DF, $1E9E, $390, $1FD3, $3B0, $1FE3, $FB05, $FB06);
  CapitalIWithDot = $130;

{ SetWithCaseVariants for xrmXPath40 }
function SetWithCaseVariants40(Lo, Hi: Integer): TLandrixXmlRegexSet;
var
  I: Integer;
begin
  if (Lo <= CapitalIWithDot) and (Hi >= CapitalIWithDot) then
  begin
    Result := SetRange(CapitalIWithDot, CapitalIWithDot);
    if Lo < CapitalIWithDot then
      Result := SetUnion(Result, SetWithCaseVariants40(Lo, CapitalIWithDot - 1));
    if Hi > CapitalIWithDot then
      Result := SetUnion(Result, SetWithCaseVariants40(CapitalIWithDot + 1, Hi));
    Exit;
  end;
  Result := SetWithCaseVariants(Lo, Hi);
  if SetContains(Result, CapitalIWithDot) then
    Result := SetSubtract(Result, SetRange(CapitalIWithDot, CapitalIWithDot));
  for I := 0 to High(MoreVariants) do
    if (MoreVariants[I] >= Lo) and (MoreVariants[I] <= Hi) then
      { the other one of the pair }
      Result := SetUnion(Result, SetRange(MoreVariants[I xor 1], MoreVariants[I xor 1]));
end;

{ The characters of the script Name (Extensions: by Script_Extensions);
  False for an unknown name. }
function FindScript(const Name: string; Extensions: Boolean; out S: TLandrixXmlRegexSet): Boolean;
var
  I, Index: Integer;
  Less: TLandrixXmlRegexSet;

  procedure Add(var T: TLandrixXmlRegexSet; First, Last: Integer);
  begin
    SetLength(T, Length(T) + 2);
    T[Length(T) - 2] := First;
    T[Length(T) - 1] := Last;
  end;

begin
  S := nil;
  Less := nil;
  I := 0;
  while (I <= High(ScriptNames)) and (ScriptNames[I] <> Name) do
    Inc(I);
  Result := I <= High(ScriptNames);
  if not Result then
    Exit;
  Index := ScriptOfName[I];
  if Index = ScriptUnknown then
  begin
    { what no script has }
    for I := 0 to High(ScriptLo) do
      Add(S, ScriptLo[I], ScriptHi[I]);
    SetNormalize(S);
    S := SetComplement(S);
    Exit;
  end;
  for I := ScriptFirst[Index] to ScriptFirst[Index + 1] - 1 do
    Add(S, ScriptLo[I], ScriptHi[I]);
  if Extensions then
  begin
    for I := ScriptMoreFirst[Index] to ScriptMoreFirst[Index + 1] - 1 do
      Add(S, ScriptMoreLo[I], ScriptMoreHi[I]);
    for I := ScriptLessFirst[Index] to ScriptLessFirst[Index + 1] - 1 do
      Add(Less, ScriptLessLo[I], ScriptLessHi[I]);
  end;
  SetNormalize(S);
  S := SetSubtract(S, Less);
end;

{ ---------------------------------------------------------------------- }
{ Code fragments (relative jumps, so they can be copied)                 }
{ ---------------------------------------------------------------------- }

type
  TLandrixXmlRegexCodeList = array of TLandrixXmlRegexCode;

function Instr(Op: TLandrixXmlRegexOp; A, B: Integer): TLandrixXmlRegexCode;
begin
  Result := nil;
  SetLength(Result, 1);
  Result[0].Op := Op;
  Result[0].A := A;
  Result[0].B := B;
end;

procedure RaiseTooLarge;
begin
  raise ELandrixXmlError.CreateCode(xecLimit, 'Regular expression too large');
end;

{ Makes room for Extra more instructions after Dest[0 .. Count - 1],
  growing Dest geometrically so that appending stays linear. }
procedure Reserve(var Dest: TLandrixXmlRegexCode; Count, Extra: Integer);
begin
  if Int64(Count) + Extra > MaxInstructions then
    RaiseTooLarge;
  if Count + Extra > Length(Dest) then
    SetLength(Dest, 2 * (Count + Extra));
end;

procedure AppendInstr(var Dest: TLandrixXmlRegexCode; var Count: Integer; Op: TLandrixXmlRegexOp;
  A, B: Integer);
begin
  Reserve(Dest, Count, 1);
  Dest[Count].Op := Op;
  Dest[Count].A := A;
  Dest[Count].B := B;
  Inc(Count);
end;

procedure AppendCode(var Dest: TLandrixXmlRegexCode; var Count: Integer; const Src: TLandrixXmlRegexCode);
var
  I: Integer;
begin
  Reserve(Dest, Count, Integer(Length(Src)));
  for I := 0 to Integer(Length(Src)) - 1 do
    Dest[Count + I] := Src[I];
  Inc(Count, Integer(Length(Src)));
end;

{ A repeated Min to Max times, Max = Unbounded for no upper limit;
  Reluctant prefers fewer repetitions. The size is known in advance, so
  an oversized repetition fails before any copy. }
function Repeated(const A: TLandrixXmlRegexCode; Min, Max: Integer;
  Reluctant: Boolean): TLandrixXmlRegexCode;
var
  I, Len, Count, TailEnd, Skip: Integer;
  Total: Int64;
begin
  Result := nil;
  Len := Integer(Length(A));
  if Max = Unbounded then
    Total := Int64(Min) * Len + Len + 2
  else
    Total := Int64(Min) * Len + (Int64(Max) - Min) * (Int64(Len) + 1);
  if Total > MaxInstructions then
    RaiseTooLarge;
  SetLength(Result, Integer(Total));
  Count := 0;
  for I := 1 to Min do
    AppendCode(Result, Count, A);
  if Max = Unbounded then
  begin
    { A*: split, A, jump back to the split; the split prefers A unless
      reluctant }
    if Reluctant then
      AppendInstr(Result, Count, xroSplit, Len + 2, 1)
    else
      AppendInstr(Result, Count, xroSplit, 1, Len + 2);
    AppendCode(Result, Count, A);
    AppendInstr(Result, Count, xroJump, -(Len + 1), 0);
  end
  else
  begin
    { optional copies, nested so that each one is only tried after the
      previous one matched: (A(A(A)?)?)?; every split skips to the end }
    TailEnd := Count + (Max - Min) * (Len + 1);
    for I := Min + 1 to Max do
    begin
      Skip := TailEnd - Count;
      if Reluctant then
        AppendInstr(Result, Count, xroSplit, Skip, 1)
      else
        AppendInstr(Result, Count, xroSplit, 1, Skip);
      AppendCode(Result, Count, A);
    end;
  end;
end;

{ ---------------------------------------------------------------------- }
{ Pike VM                                                                }
{ ---------------------------------------------------------------------- }

type
  TThread = record
    PC: Integer;
    Captures: TLandrixXmlCodePoints;
    { AddThread: the outermost loop enclosing PC whose current iteration
      started at this position (its depth), -1 for none }
    Ctx: Integer;
  end;
  { Kind 0: a choice point (A = PC, B = position); 1: undo a capture
    (A = slot, B = old value); 2: undo a loop entry (A = PC, B = old
    position); 3: the start of a lookahead (A = PC, B = position), above
    a 4 with the entry of the one around it (A, -1 for none). }
  TBacktrackEntry = record
    Kind: Integer;
    A: Integer;
    B: Integer;
  end;
  TThreadArray = array of TThread;
  TThreadList = record
    Items: TThreadArray;
    Count: Integer;
  end;
  { The working memory of a run; Replace and Tokenize keep it for all
    their runs, so the marks are allocated once per call. Each run and
    each step uses a new Generation, so old marks never need clearing. }
  TVmState = record
    Marks: array of Integer;
    Generation: Integer;
    Stack: TThreadArray;
    StackCount: Integer;
    Current, Next: TThreadList;
    WantCaptures: Boolean;
    { the backtracking matcher: steps used in this call, choice points
      and undo entries, the captures and the loop entry positions }
    Steps: Integer;
    Trail: array of TBacktrackEntry;
    TrailCount: Integer;
    BtCaptures: TLandrixXmlCodePoints;
    LoopPos: array of Integer;
    { the entry (Kind 3) of the innermost lookahead being matched }
    Look: Integer;
  end;

procedure InitVm(R: TLandrixXmlRegex; out State: TVmState; WantCaptures: Boolean);
var
  I: Integer;
begin
  State.Marks := nil;
  SetLength(State.Marks, R.FMarkBase[Length(R.FCode)]);
  for I := 0 to Integer(Length(State.Marks)) - 1 do
    State.Marks[I] := -1;
  State.Generation := 0;
  State.Stack := nil;
  State.StackCount := 0;
  State.Current.Items := nil;
  State.Current.Count := 0;
  State.Next.Items := nil;
  State.Next.Count := 0;
  State.WantCaptures := WantCaptures;
  State.Steps := 0;
  State.Trail := nil;
  State.TrailCount := 0;
  State.BtCaptures := nil;
  State.LoopPos := nil;
  State.Look := -1;
  if R.FBacktracks then
  begin
    SetLength(State.BtCaptures, 2 * R.FGroupCount + 2);
    SetLength(State.LoopPos, Length(R.FCode));
    for I := 0 to Integer(Length(State.LoopPos)) - 1 do
      State.LoopPos[I] := -1;
  end;
end;

procedure Push(var State: TVmState; PC: Integer; const Captures: TLandrixXmlCodePoints; Ctx: Integer);
begin
  if State.StackCount = Length(State.Stack) then
    SetLength(State.Stack, 2 * State.StackCount + 16);
  State.Stack[State.StackCount].PC := PC;
  State.Stack[State.StackCount].Captures := Captures;
  State.Stack[State.StackCount].Ctx := Ctx;
  Inc(State.StackCount);
end;

{ xrmXPath40: whether the assertion xroLineEnd, xroWord or xroBehind at PC
  holds at Position. Not inlined into the matchers: they stay as they are
  for the other patterns. }
function AssertionHolds(R: TLandrixXmlRegex; PC: Integer; const Text: TLandrixXmlCodePoints;
  Position: Integer): Boolean;
var
  I, N, Last: Integer;
begin
  case R.FCode[PC].Op of
    xroLineEnd:
      { with the flag m: before an LF, and at the end unless an LF is the
        last character }
      if Position = Length(Text) then
        Result := (Position = 0) or (Text[Position - 1] <> CharLf)
      else
        Result := Text[Position] = CharLf;
    xroWord:
      begin
        { \b: a character of \w on one side only }
        Result := (Position > 0) and SetContains(R.FSets[R.FCode[PC].A], Text[Position - 1]);
        if (Position < Length(Text)) and SetContains(R.FSets[R.FCode[PC].A], Text[Position]) then
          Result := not Result;
        if R.FCode[PC].B = 1 then
          Result := not Result;
      end;
  else
    { xroBehind: the alternatives follow, each as its sets and xroMatch }
    Result := False;
    Last := PC + R.FCode[PC].A;
    I := PC + 1;
    while not Result and (I < Last) do
    begin
      N := I;
      while R.FCode[N].Op = xroSet do
        Inc(N);
      if N - I <= Position then
      begin
        Dec(Position, N - I);
        Result := True;
        while Result and (I < N) do
        begin
          Result := SetContains(R.FSets[R.FCode[I].A], Text[Position]);
          Inc(Position);
          Inc(I);
        end;
        Inc(Position, N - I);
      end;
      I := N + 1;
    end;
    if R.FCode[PC].B = 1 then
      Result := not Result;
  end;
end;

{ Follows the jumps, splits, saves and assertions from PC and adds the
  threads that wait for a character (or match) to List, in priority
  order. Depth first with an explicit stack: a recursive walk would need
  stack space in proportion to the program.
  An iteration of a loop that consumes nothing ends the loop with its
  captures, as in the backtracking matcher (and Saxon), so a state is the
  PC together with Ctx, the outermost enclosing loop whose current
  iteration started at this position (the loops inside it did too): a
  PC is taken once per Ctx, a waiting thread (set, match) once. }
procedure AddThread(R: TLandrixXmlRegex; var State: TVmState; var List: TThreadList;
  StartPC: Integer; const StartCaptures: TLandrixXmlCodePoints; const Text: TLandrixXmlCodePoints;
  Position: Integer);
var
  PC, I, G, Ctx, Slot, ExitPC, Depth: Integer;
  Captures, Copied: TLandrixXmlCodePoints;
  Code: TLandrixXmlRegexCode;
begin
  Code := R.FCode;
  Copied := nil;
  Captures := nil;
  Push(State, StartPC, StartCaptures, -1);
  while State.StackCount > 0 do
  begin
    Dec(State.StackCount);
    PC := State.Stack[State.StackCount].PC;
    Captures := State.Stack[State.StackCount].Captures;
    Ctx := State.Stack[State.StackCount].Ctx;
    State.Stack[State.StackCount].Captures := nil;
    if Code[PC].Op in [xroSet, xroMatch] then
      Slot := R.FMarkBase[PC]
    else
      Slot := R.FMarkBase[PC] + Ctx + 1;
    if State.Marks[Slot] = State.Generation then
      Continue;
    State.Marks[Slot] := State.Generation;
    case Code[PC].Op of
      xroJump:
        begin
          G := PC + Code[PC].A;
          Depth := R.FLoopDepth[G];
          if (Code[PC].A < 0) and R.FLoopHead[G] and (Ctx >= 0) then
          begin
            { the iteration consumed nothing: the loop ends here }
            if Code[G].A = 1 then
              ExitPC := G + Code[G].B
            else
              ExitPC := G + Code[G].A;
            if Ctx >= Depth then
              Push(State, ExitPC, Captures, -1)
            else
              Push(State, ExitPC, Captures, Ctx);
          end
          else
            Push(State, G, Captures, Ctx);
        end;
      xroSplit:
        begin
          { the preferred target is taken from the stack first; at a loop
            head the body (PC + 1) starts an iteration at this position }
          if R.FLoopHead[PC] and (Ctx < 0) then
          begin
            if Code[PC].A = 1 then
            begin
              Push(State, PC + Code[PC].B, Captures, Ctx);
              Push(State, PC + 1, Captures, R.FLoopDepth[PC]);
            end
            else
            begin
              Push(State, PC + 1, Captures, R.FLoopDepth[PC]);
              Push(State, PC + Code[PC].A, Captures, Ctx);
            end;
          end
          else
          begin
            Push(State, PC + Code[PC].B, Captures, Ctx);
            Push(State, PC + Code[PC].A, Captures, Ctx);
          end;
        end;
      xroSave:
        if State.WantCaptures then
        begin
          Copied := nil;
          SetLength(Copied, Length(Captures));
          for I := 0 to Integer(Length(Captures)) - 1 do
            Copied[I] := Captures[I];
          Copied[Code[PC].A] := Position;
          Push(State, PC + 1, Copied, Ctx);
        end
        else
          Push(State, PC + 1, Captures, Ctx);
      xroStart:
        { A = 1: multi-line, also after an LF that is not the last character }
        if (Position = 0) or ((Code[PC].A = 1) and (Text[Position - 1] = CharLf) and
          (Position < Length(Text))) then
          Push(State, PC + 1, Captures, Ctx);
      xroEnd:
        { A = 1: multi-line, also before an LF }
        if (Position = Length(Text)) or ((Code[PC].A = 1) and (Text[Position] = CharLf)) then
          Push(State, PC + 1, Captures, Ctx);
      xroLineEnd, xroWord:
        if AssertionHolds(R, PC, Text, Position) then
          Push(State, PC + 1, Captures, Ctx);
      xroBehind:
        if AssertionHolds(R, PC, Text, Position) then
          Push(State, PC + Code[PC].A, Captures, Ctx);
    else
      { xroSet, xroMatch: wait for the next step }
      if List.Count = Length(List.Items) then
        SetLength(List.Items, 2 * List.Count + 8);
      List.Items[List.Count].PC := PC;
      List.Items[List.Count].Captures := Captures;
      Inc(List.Count);
    end;
  end;
end;

function RunVm(R: TLandrixXmlRegex; var State: TVmState; const Text: TLandrixXmlCodePoints;
  StartPos: Integer; Search: Boolean; out Captures: TLandrixXmlCodePoints): Boolean;
var
  Swap: TThreadList;
  Position, TextLength, I, J: Integer;
  Initial: TLandrixXmlCodePoints;
begin
  Result := False;
  Captures := nil;
  TextLength := Integer(Length(Text));
  Initial := nil;
  if State.WantCaptures then
  begin
    SetLength(Initial, 2 * R.FGroupCount + 2);
    for I := 0 to Integer(Length(Initial)) - 1 do
      Initial[I] := -1;
  end;
  State.Current.Count := 0;
  State.Next.Count := 0;
  Inc(State.Generation);
  Position := StartPos;
  while True do
  begin
    { a new attempt at Position has the lowest priority; none once a
      match is known, because matches are leftmost }
    if (Position = StartPos) or (Search and not Result) then
      AddThread(R, State, State.Current, 0, Initial, Text, Position);
    { no thread left: done, unless a search can still start further on }
    if (State.Current.Count = 0) and (Result or not Search) then
      Break;
    Inc(State.Generation);
    State.Next.Count := 0;
    for I := 0 to State.Current.Count - 1 do
    begin
      J := State.Current.Items[I].PC;
      if R.FCode[J].Op = xroMatch then
      begin
        Result := True;
        Captures := State.Current.Items[I].Captures;
        if not State.WantCaptures then
          Exit;
        { threads of lower priority are dropped }
        Break;
      end;
      { xroSet }
      if (Position < TextLength) and SetContains(R.FSets[R.FCode[J].A], Text[Position]) then
        AddThread(R, State, State.Next, J + 1, State.Current.Items[I].Captures, Text,
          Position + 1);
    end;
    if Position >= TextLength then
      Break;
    Swap := State.Current;
    State.Current := State.Next;
    State.Next := Swap;
    Inc(Position);
    if (State.Current.Count = 0) and (Result or not Search) then
      Break;
  end;
end;

{ ---------------------------------------------------------------------- }
{ Backtracking matcher (patterns with back-references or lookahead)      }
{ ---------------------------------------------------------------------- }

{ True if the input character C matches the character P of an earlier
  match without regard to case (flag i). }
function SameCaseBlind(P, C: Integer): Boolean;
var
  Lo, Hi, Mid, J: Integer;
begin
  Result := P = C;
  if Result then
    Exit;
  Lo := 0;
  Hi := CaseVariantCount - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if CaseVariantKeys[Mid] < P then
      Lo := Mid + 1
    else if CaseVariantKeys[Mid] > P then
      Hi := Mid - 1
    else
    begin
      for J := CaseVariantStarts[Mid] to CaseVariantStarts[Mid + 1] - 1 do
        if CaseVariantPool[J] = C then
          Result := True;
      Exit;
    end;
  end;
end;

procedure PushEntry(var State: TVmState; Kind, A, B: Integer);
begin
  if State.TrailCount = Length(State.Trail) then
    SetLength(State.Trail, 2 * State.TrailCount + 64);
  State.Trail[State.TrailCount].Kind := Kind;
  State.Trail[State.TrailCount].A := A;
  State.Trail[State.TrailCount].B := B;
  Inc(State.TrailCount);
end;

{ xroBlindRef: whether the text of group Group, matched before, stands at
  Position without regard to case, by the case variants of xrmXPath40;
  Position is then behind it. }
function BlindReference(var State: TVmState; Group: Integer; const Text: TLandrixXmlCodePoints;
  var Position: Integer): Boolean;
var
  I, J, Start, Len, P, C: Integer;
begin
  Start := State.BtCaptures[2 * Group];
  Len := State.BtCaptures[2 * Group + 1] - Start;
  Result := True;
  if (Start < 0) or (Len < 0) then
    Exit;
  Result := Position + Len <= Length(Text);
  I := 0;
  while Result and (I < Len) do
  begin
    P := Text[Start + I];
    C := Text[Position + I];
    if P <> C then
    begin
      Result := (P <> CapitalIWithDot) and (C <> CapitalIWithDot) and SameCaseBlind(P, C);
      for J := 0 to High(MoreVariants) do
        if (P = MoreVariants[J]) and (C = MoreVariants[J xor 1]) then
          Result := True;
    end;
    Inc(I);
  end;
  Inc(State.Steps, I);
  if Result then
    Inc(Position, Len);
end;

{ xroLook: notes where the lookahead at PC started. }
procedure EnterLook(var State: TVmState; PC, Position: Integer);
begin
  PushEntry(State, 4, State.Look, 0);
  PushEntry(State, 3, PC, Position);
  State.Look := State.TrailCount - 1;
end;

{ xroLookEnd: what the innermost lookahead looks for has matched. True for
  a positive one: PC and Position are where the match goes on, its choice
  points are gone (no other way to match it is tried) and its captures
  stay. False for a negative one, after undoing what it did. }
function LeaveLook(R: TLandrixXmlRegex; var State: TVmState; out PC, Position: Integer): Boolean;
var
  I, Start: Integer;
begin
  Start := State.Look;
  PC := State.Trail[Start].A;
  Position := State.Trail[Start].B;
  State.Look := State.Trail[Start - 1].A;
  Result := R.FCode[PC].B = 0;
  Inc(State.Steps, State.TrailCount - Start);
  if Result then
  begin
    { the loops need no undo: their heads note the position anew }
    Inc(PC, R.FCode[PC].A);
    I := Start + 1;
    Dec(Start);
    while I < State.TrailCount do
    begin
      if State.Trail[I].Kind = 1 then
      begin
        State.Trail[Start] := State.Trail[I];
        Inc(Start);
      end;
      Inc(I);
    end;
    State.TrailCount := Start;
    Exit;
  end;
  for I := State.TrailCount - 1 downto Start + 1 do
    if State.Trail[I].Kind = 1 then
      State.BtCaptures[State.Trail[I].A] := State.Trail[I].B;
  State.TrailCount := Start - 1;
end;

{ One attempt at Start, alternatives in priority order (the order the
  Pike VM keeps), so the result is the leftmost-first match. }
function BacktrackAt(R: TLandrixXmlRegex; var State: TVmState; const Text: TLandrixXmlCodePoints;
  Start: Integer): Boolean;
var
  PC, Position, I, G, Len: Integer;
  Ok: Boolean;
begin
  { LoopPos needs no reset: a backward jump reaches a loop head only after
    the head set it in this attempt. The captures are reset per attempt,
    and that counts as work. }
  for I := 0 to Integer(Length(State.BtCaptures)) - 1 do
    State.BtCaptures[I] := -1;
  Inc(State.Steps, Length(State.BtCaptures));
  State.TrailCount := 0;
  State.Look := -1;
  PC := 0;
  Position := Start;
  while True do
  begin
    Inc(State.Steps);
    if State.Steps > BacktrackSteps then
      raise ELandrixXmlError.CreateCode(xecLimit, 'Regular expression "' +
        LandrixXmlEscapeForMessage(R.FSource, 60) + '": more than ' + IntToStr(BacktrackSteps) +
        ' backtracking steps');
    Ok := True;
    case R.FCode[PC].Op of
      xroSet:
        if (Position < Length(Text)) and SetContains(R.FSets[R.FCode[PC].A], Text[Position]) then
        begin
          Inc(Position);
          Inc(PC);
        end
        else
          Ok := False;
      xroSplit:
        begin
          { a loop head notes where this iteration starts }
          if R.FLoopHead[PC] then
          begin
            PushEntry(State, 2, PC, State.LoopPos[PC]);
            State.LoopPos[PC] := Position;
          end;
          PushEntry(State, 0, PC + R.FCode[PC].B, Position);
          PC := PC + R.FCode[PC].A;
        end;
      xroJump:
        begin
          G := PC + R.FCode[PC].A;
          { the end of an iteration that consumed nothing: the loop ends
            here, with the captures of that iteration (as Saxon) }
          if (R.FCode[PC].A < 0) and R.FLoopHead[G] and (State.LoopPos[G] = Position) then
          begin
            if R.FCode[G].A = 1 then
              PC := G + R.FCode[G].B
            else
              PC := G + R.FCode[G].A;
          end
          else
            PC := G;
        end;
      xroSave:
        begin
          PushEntry(State, 1, R.FCode[PC].A, State.BtCaptures[R.FCode[PC].A]);
          State.BtCaptures[R.FCode[PC].A] := Position;
          Inc(PC);
        end;
      xroStart:
        if (Position = 0) or ((R.FCode[PC].A = 1) and (Text[Position - 1] = CharLf) and
          (Position < Length(Text))) then
          Inc(PC)
        else
          Ok := False;
      xroEnd:
        if (Position = Length(Text)) or ((R.FCode[PC].A = 1) and (Text[Position] = CharLf)) then
          Inc(PC)
        else
          Ok := False;
      xroBackRef:
        begin
          G := R.FCode[PC].A;
          if (State.BtCaptures[2 * G] >= 0) and (State.BtCaptures[2 * G + 1] >= 0) then
          begin
            Len := State.BtCaptures[2 * G + 1] - State.BtCaptures[2 * G];
            if Position + Len > Length(Text) then
              Ok := False
            else
            begin
              { every character compared counts as a step }
              I := 0;
              while Ok and (I < Len) do
              begin
                if (Text[State.BtCaptures[2 * G] + I] <> Text[Position + I]) and
                  ((R.FCode[PC].B = 0) or not SameCaseBlind(Text[State.BtCaptures[2 * G] + I],
                  Text[Position + I])) then
                  Ok := False;
                Inc(I);
              end;
              Inc(State.Steps, I);
            end;
            if Ok then
              Inc(Position, Len);
          end;
          if Ok then
            Inc(PC);
        end;
      xroLineEnd, xroWord:
        begin
          Ok := AssertionHolds(R, PC, Text, Position);
          Inc(PC);
        end;
      xroBehind:
        begin
          Ok := AssertionHolds(R, PC, Text, Position);
          { every character it may compare counts as a step }
          Inc(State.Steps, R.FCode[PC].A);
          Inc(PC, R.FCode[PC].A);
        end;
      xroLook:
        begin
          EnterLook(State, PC, Position);
          Inc(PC);
        end;
      xroLookEnd:
        Ok := LeaveLook(R, State, PC, Position);
      xroAfterGroup:
        begin
          Ok := Position >= State.BtCaptures[2 * R.FCode[PC].A + 1];
          Inc(PC);
        end;
      xroBlindRef:
        begin
          Ok := BlindReference(State, R.FCode[PC].A, Text, Position);
          Inc(PC);
        end;
    else
      { xroMatch }
      Result := True;
      Exit;
    end;
    if not Ok then
    begin
      { undo to the last choice point and take its other branch }
      while (State.TrailCount > 0) and (State.Trail[State.TrailCount - 1].Kind <> 0) do
      begin
        Dec(State.TrailCount);
        I := State.TrailCount;
        case State.Trail[I].Kind of
          1: State.BtCaptures[State.Trail[I].A] := State.Trail[I].B;
          2: State.LoopPos[State.Trail[I].A] := State.Trail[I].B;
          4: State.Look := State.Trail[I].A;
        else
          { 3: nothing matches what the lookahead looks for; a negative one
            holds: on behind it, as from a choice point }
          G := State.Trail[I].A;
          if R.FCode[G].B = 1 then
          begin
            State.Look := State.Trail[I - 1].A;
            State.Trail[I - 1].Kind := 0;
            State.Trail[I - 1].A := G + R.FCode[G].A;
            State.Trail[I - 1].B := State.Trail[I].B;
          end;
        end;
      end;
      if State.TrailCount = 0 then
      begin
        Result := False;
        Exit;
      end;
      Dec(State.TrailCount);
      PC := State.Trail[State.TrailCount].A;
      Position := State.Trail[State.TrailCount].B;
    end;
  end;
end;

{ The leftmost-first match from StartPos (Search) or at StartPos, with
  the matcher the pattern needs. }
function RunMatch(R: TLandrixXmlRegex; var State: TVmState; const Text: TLandrixXmlCodePoints;
  StartPos: Integer; Search: Boolean; out Captures: TLandrixXmlCodePoints): Boolean;
var
  Start, I: Integer;
begin
  if Length(Text) > R.FMaxText then
    raise ELandrixXmlError.CreateCode(xecLimit, 'Regular expression quantifier too large for a string of ' +
      IntToStr(Length(Text)) + ' characters');
  if not R.FBacktracks then
  begin
    Result := RunVm(R, State, Text, StartPos, Search, Captures);
    Exit;
  end;
  Captures := nil;
  Start := StartPos;
  repeat
    Result := BacktrackAt(R, State, Text, Start);
    Inc(Start);
  until Result or not Search or (Start > Length(Text));
  if Result then
  begin
    SetLength(Captures, Length(State.BtCaptures));
    for I := 0 to Integer(Length(Captures)) - 1 do
      Captures[I] := State.BtCaptures[I];
  end;
end;

{ ---------------------------------------------------------------------- }
{ Parser                                                                 }
{ ---------------------------------------------------------------------- }

function LandrixXmlRegexFlagsValid(const Flags: TLandrixXmlUtf8; Mode: TLandrixXmlRegexMode): Boolean;
var
  I: Integer;
begin
  Result := (Mode <> xrmXsd) or (Flags = '');
  for I := 1 to Length(Flags) do
    if not ((Flags[I] in ['s', 'm', 'i', 'x']) or ((Flags[I] = 'q') and (Mode in [xrmXPath31, xrmXPath40])) or
      ((Flags[I] = 'c') and (Mode = xrmXPath40))) then
      Result := False;
end;

{ Pattern without the white space (TAB, LF, CR, SPACE) outside character
  class expressions, for the flag x, as Saxon strips it before parsing:
  also between a backslash and the character it escapes. Comments (the
  flag c, then Spaces says whether there is an x): also without what
  stands between two "#", or a "#" and the end. }
function StripPattern(const Pattern: TLandrixXmlCodePoints; Spaces, Comments: Boolean): TLandrixXmlCodePoints;
var
  I, N, Depth: Integer;

  function IsSpace(C: Integer): Boolean;
  begin
    Result := Spaces and ((C = CharTab) or (C = CharLf) or (C = CharCr) or (C = Ord(' ')));
  end;

begin
  Result := nil;
  SetLength(Result, Length(Pattern));
  N := 0;
  Depth := 0;
  I := 0;
  while I < Length(Pattern) do
  begin
    if (Depth = 0) and IsSpace(Pattern[I]) then
    begin
      Inc(I);
      Continue;
    end;
    if Comments and (Depth = 0) and (Pattern[I] = Ord('#')) then
    begin
      repeat
        Inc(I);
      until (I >= Length(Pattern)) or (Pattern[I] = Ord('#'));
      Inc(I);
      Continue;
    end;
    Result[N] := Pattern[I];
    Inc(N);
    if Pattern[I] = Ord('\') then
    begin
      { the escaped character, never a bracket of a class }
      Inc(I);
      while (Depth = 0) and (I < Length(Pattern)) and IsSpace(Pattern[I]) do
        Inc(I);
      if I < Length(Pattern) then
      begin
        Result[N] := Pattern[I];
        Inc(N);
      end;
    end
    else if Pattern[I] = Ord('[') then
      Inc(Depth)
    else if (Pattern[I] = Ord(']')) and (Depth > 0) then
      Dec(Depth);
    Inc(I);
  end;
  SetLength(Result, N);
end;

constructor TLandrixXmlRegex.Create(const Pattern: TLandrixXmlUtf8; Mode: TLandrixXmlRegexMode;
  const Flags: TLandrixXmlUtf8 = '');
var
  Body: TLandrixXmlRegexCode;
  Empty: TLandrixXmlCodePoints;
  Captures: TLandrixXmlCodePoints;
  Count, I: Integer;
  Marks: Int64;
  Spaces, Comments: Boolean;
  State: TVmState;
begin
  inherited Create;
  FStackBase := @Body;
  FMaxText := MaxInt;
  FMode := Mode;
  FWordSet := -1;
  FSource := Pattern;
  if not LandrixXmlRegexFlagsValid(Flags, Mode) then
    raise ELandrixXmlError.CreateCode(xecRegex, 'Invalid regular expression flags "' +
      LandrixXmlEscapeForMessage(Flags, 20) + '"');
  Spaces := False;
  Comments := False;
  for I := 1 to Length(Flags) do
    case Flags[I] of
      'x': Spaces := True;
      'c': Comments := True;
      's': FDotAll := True;
      'm': FMultiLine := True;
      'q': FLiteral := True;
      'i': FCaseless := True;
    end;
  FPattern := LandrixXmlUtf8ToCodePoints(Pattern);
  Body := nil;
  if FLiteral then
  begin
    { q: every character stands for itself }
    Count := 0;
    for I := 0 to Integer(Length(FPattern)) - 1 do
      AppendCode(Body, Count, Instr(xroSet, AddSet(CharSet(FPattern[I], FPattern[I])), 0));
    SetLength(Body, Count);
  end
  else
  begin
    if Spaces or Comments then
      FPattern := StripPattern(FPattern, Spaces, Comments);
    FPos := 0;
    Body := ParseRegExp;
    if not AtEnd then
      Error('unmatched ")"');
  end;
  { group 0 spans the whole match; an XSD pattern is anchored at the end }
  FCode := nil;
  Count := 0;
  AppendInstr(FCode, Count, xroSave, 0, 0);
  AppendCode(FCode, Count, Body);
  if FMode = xrmXsd then
    AppendInstr(FCode, Count, xroEnd, 0, 0);
  AppendInstr(FCode, Count, xroSave, 1, 0);
  AppendInstr(FCode, Count, xroMatch, 0, 0);
  SetLength(FCode, Count);
  Empty := nil;
  { the loop heads (both matchers): splits that a backward jump returns to }
  SetLength(FLoopHead, Count);
  for I := 0 to Count - 1 do
    FLoopHead[I] := False;
  for I := 0 to Count - 1 do
    if (FCode[I].Op = xroJump) and (FCode[I].A < 0) and (FCode[I + FCode[I].A].Op = xroSplit) then
      FLoopHead[I + FCode[I].A] := True;
  { a loop's body runs from its head + 1 to the backward jump }
  SetLength(FLoopDepth, Count + 1);
  for I := 0 to Count do
    FLoopDepth[I] := 0;
  for I := 0 to Count - 1 do
    if (FCode[I].Op = xroJump) and (FCode[I].A < 0) and FLoopHead[I + FCode[I].A] then
    begin
      Inc(FLoopDepth[I + FCode[I].A + 1]);
      Dec(FLoopDepth[I + 1]);
    end;
  for I := 1 to Count do
    FLoopDepth[I] := FLoopDepth[I] + FLoopDepth[I - 1];
  { the marks of the Pike VM (the backtracking matcher has none): one per
    waiting instruction, one per enclosing loop and one more for the
    others }
  SetLength(FMarkBase, Count + 1);
  Marks := 0;
  for I := 0 to Count - 1 do
  begin
    FMarkBase[I] := Integer(Marks);
    if FBacktracks or (FCode[I].Op in [xroSet, xroMatch]) then
      Marks := Marks + 1
    else
      Marks := Marks + FLoopDepth[I] + 1;
    { deeply nested loops around many instructions }
    if Marks > MaxMarks then
      RaiseTooLarge;
  end;
  FMarkBase[Count] := Integer(Marks);
  InitVm(Self, State, False);
  FMatchesEmpty := RunMatch(Self, State, Empty, 0, False, Captures);
end;

procedure TLandrixXmlRegex.Error(const Msg: string);
begin
  raise ELandrixXmlError.CreateCode(xecRegex, 'Invalid regular expression "' +
    LandrixXmlEscapeForMessage(FSource, 60) + '": ' + Msg + ' at character ' + IntToStr(FPos + 1));
end;

{ Called on entering a group or a class subtraction; the parser is
  recursive, so the depth (MaxDepth) and the stack it uses (MaxParseStack)
  are limited. }
procedure TLandrixXmlRegex.Nest;
var
  Used: Integer;
begin
  Inc(FDepth);
  Used := LandrixXmlStackUsed(FStackBase, @Used);
  if (FDepth > MaxDepth) or (Used > MaxParseStack) then
    raise ELandrixXmlError.CreateCode(xecLimit, 'Regular expression nested too deeply');
end;

{ The characters Lo .. Hi, with their case variants under the flag i: of
  every character and range of a class, also of one before a hyphen that
  ends the group ("[a-]", "[a-[x]]"; F&O 3.1 section 5.6.2). Saxon
  difference: regex-class-case }
function TLandrixXmlRegex.CharSet(Lo, Hi: Integer): TLandrixXmlRegexSet;
begin
  if not FCaseless then
    Result := SetRange(Lo, Hi)
  else if FMode = xrmXPath40 then
    Result := SetWithCaseVariants40(Lo, Hi)
  else
    Result := SetWithCaseVariants(Lo, Hi);
end;

function TLandrixXmlRegex.AtEnd: Boolean;
begin
  Result := FPos >= Length(FPattern);
end;

function TLandrixXmlRegex.Peek: Integer;
begin
  if FPos < Length(FPattern) then
    Result := FPattern[FPos]
  else
    Result := -1;
end;

function TLandrixXmlRegex.PeekAt(Offset: Integer): Integer;
begin
  if FPos + Offset < Length(FPattern) then
    Result := FPattern[FPos + Offset]
  else
    Result := -1;
end;

function TLandrixXmlRegex.AddSet(const S: TLandrixXmlRegexSet): Integer;
begin
  if FSetCount = Length(FSets) then
    SetLength(FSets, 2 * FSetCount + 8);
  FSets[FSetCount] := S;
  Result := FSetCount;
  Inc(FSetCount);
end;

{ Branches B1 | B2 | ... | Bn as split, B1, jump to the end, split, B2,
  ..., Bn: each split prefers its branch over the rest. }
function TLandrixXmlRegex.ParseRegExp: TLandrixXmlRegexCode;
var
  Branches: TLandrixXmlRegexCodeList;
  N, I, Count, Total, Finish: Integer;
begin
  Branches := nil;
  N := 0;
  Total := 0;
  repeat
    if N > 0 then
      Inc(FPos); { '|' }
    if N = Length(Branches) then
      SetLength(Branches, 2 * N + 4);
    Branches[N] := ParseBranch;
    Inc(Total, Integer(Length(Branches[N])) + 2);
    if Total > MaxInstructions then
      RaiseTooLarge;
    Inc(N);
  until Peek <> Ord('|');
  if N = 1 then
  begin
    Result := Branches[0];
    Exit;
  end;
  Result := nil;
  Finish := Total - 2;
  SetLength(Result, Finish);
  Count := 0;
  for I := 0 to N - 2 do
  begin
    AppendInstr(Result, Count, xroSplit, 1, Integer(Length(Branches[I])) + 2);
    AppendCode(Result, Count, Branches[I]);
    AppendInstr(Result, Count, xroJump, Finish - Count, 0);
  end;
  AppendCode(Result, Count, Branches[N - 1]);
end;

function TLandrixXmlRegex.ParseBranch: TLandrixXmlRegexCode;
var
  Count: Integer;
begin
  Result := nil;
  Count := 0;
  while not AtEnd and (Peek <> Ord('|')) and (Peek <> Ord(')')) do
    AppendCode(Result, Count, ParsePiece);
  SetLength(Result, Count);
end;

{ Reads a decimal number; False if there is no digit. Value is MaxInt
  for MaxInt and above; Digits are the digits without leading zeros, so
  that two numbers of any size can be compared (CompareNumbers). }
function ReadNumber(const P: TLandrixXmlCodePoints; var Position: Integer; out Value: Integer;
  out Digits: string): Boolean;
var
  Start: Integer;
begin
  Value := 0;
  Digits := '';
  Start := Position;
  while (Position < Length(P)) and (P[Position] >= Ord('0')) and (P[Position] <= Ord('9')) do
  begin
    if (Digits <> '') or (P[Position] <> Ord('0')) then
      Digits := Digits + Char(P[Position]);
    if (Value < MaxInt div 10) or ((Value = MaxInt div 10) and (P[Position] - Ord('0') <= MaxInt mod 10)) then
      Value := Value * 10 + (P[Position] - Ord('0'))
    else
      Value := MaxInt;
    Inc(Position);
  end;
  Result := Position > Start;
end;

{ -1, 0 or 1 as the numbers with the digits A and B (no leading zeros). }
function CompareNumbers(const A, B: string): Integer;
begin
  if Length(A) <> Length(B) then
  begin
    if Length(A) < Length(B) then
      Result := -1
    else
      Result := 1;
  end
  else if A < B then
    Result := -1
  else if A > B then
    Result := 1
  else
    Result := 0;
end;

function TLandrixXmlRegex.ParseQuantity(out Min, Max: Integer): Boolean;
var
  C: Integer;
  MinDigits, MaxDigits: string;
begin
  Result := True;
  C := Peek;
  Min := 1;
  Max := 1;
  if C = Ord('?') then
  begin
    Min := 0;
    Max := 1;
  end
  else if C = Ord('*') then
  begin
    Min := 0;
    Max := Unbounded;
  end
  else if C = Ord('+') then
  begin
    Min := 1;
    Max := Unbounded;
  end
  else if C = Ord('{') then
  begin
    Inc(FPos);
    if not ReadNumber(FPattern, FPos, Min, MinDigits) then
      Error('number expected in quantifier');
    if Peek = Ord(',') then
    begin
      Inc(FPos);
      if not ReadNumber(FPattern, FPos, Max, MaxDigits) then
        Max := Unbounded
      else if CompareNumbers(MaxDigits, MinDigits) < 0 then
        Error('quantifier {n,m} with m < n');
    end
    else
      Max := Min;
    if Peek <> Ord('}') then
      Error('"}" expected');
  end
  else
  begin
    Result := False;
    Exit;
  end;
  Inc(FPos);
end;

function TLandrixXmlRegex.ParsePiece: TLandrixXmlRegexCode;
var
  Atom: TLandrixXmlRegexCode;
  Min, Max, Dummy1, Dummy2: Integer;
  Reluctant: Boolean;
begin
  FAssertion := False;
  Atom := ParseAtom;
  if FAssertion then
  begin
    if ParseQuantity(Min, Max) then
      Error('quantifier after an assertion');
    Result := Atom;
    Exit;
  end;
  if not ParseQuantity(Min, Max) then
  begin
    Result := Atom;
    Exit;
  end;
  { XPath: a '?' after a quantifier makes it reluctant }
  Reluctant := (FMode <> xrmXsd) and (Peek = Ord('?'));
  if Reluctant then
    Inc(FPos);
  if ParseQuantity(Dummy1, Dummy2) then
    Error('quantifier follows a quantifier');
  { a single character at least MaxInt times: no string this long can
    be processed (code point arrays and UTF-8 strings hold fewer), so it
    never matches, as Saxon finds }
  if (Min = MaxInt) and (Length(Atom) = 1) and (Atom[0].Op = xroSet) then
    Result := Instr(xroSet, AddSet(nil), 0)
  else if (Max <> Unbounded) and (Min < MaxInstructions div 2) and (Length(Atom) = 1) and (Atom[0].Op = xroSet) and
    (Int64(Min) + 2 * (Int64(Max) - Min) > MaxInstructions - 1000) then
  begin
    { up to Max single characters, more than the program could hold with
      the rest of an ordinary expression (anchors, groups): a
      string of at most Max characters has no more of them }
    if Max < FMaxText then
      FMaxText := Max;
    Result := Repeated(Atom, Min, Unbounded, Reluctant);
  end
  else if (Min > MaxInstructions) or (Max > MaxInstructions) then
    raise ELandrixXmlError.CreateCode(xecLimit, 'Regular expression quantifier too large')
  else
    Result := Repeated(Atom, Min, Max, Reluctant);
end;

const
  { what a "(" starts (ParseGroupStart) }
  GroupCapturing = 0;
  GroupPlain = 1;
  GroupAhead = 2;
  GroupNotAhead = 3;
  GroupBehind = 4;
  GroupNotBehind = 5;

function TLandrixXmlRegex.ParseAtom: TLandrixXmlRegexCode;
var
  C, Group, CodePoint, Count, Kind: Integer;
  Name: string;
  S: TLandrixXmlRegexSet;
begin
  Result := nil;
  Count := 0;
  C := Peek;
  case C of
    Ord('('):
      begin
        Inc(FPos);
        Nest;
        Group := 0;
        Kind := GroupCapturing;
        Name := '';
        if (Peek = Ord('?')) or ((Peek = Ord('*')) and (FMode = xrmXPath40)) then
          Kind := ParseGroupStart(Name);
        if Kind = GroupPlain then
          Result := ParseRegExp
        else if Kind in [GroupBehind, GroupNotBehind] then
          Result := ParseBehind(Kind = GroupNotBehind)
        else if Kind <> GroupCapturing then
        begin
          FBacktracks := True;
          Inc(FLookDepth);
          AppendInstr(Result, Count, xroLook, 0, Ord(Kind = GroupNotAhead));
          AppendCode(Result, Count, ParseRegExp);
          AppendInstr(Result, Count, xroLookEnd, 0, 0);
          Result[0].A := Count;
          SetLength(Result, Count);
          Dec(FLookDepth);
        end
        else
        begin
          Inc(FGroupCount);
          Group := FGroupCount;
          SetLength(FGroupClosed, Group + 1);
          FGroupClosed[Group] := False;
          SetLength(FGroupParent, Group + 1);
          FGroupParent[Group] := FOpenGroup;
          FOpenGroup := Group;
          if FMode = xrmXPath40 then
          begin
            SetLength(FGroupNames, Group + 1);
            FGroupNames[Group] := Name;
            SetLength(FGroupInLook, Group + 1);
            FGroupInLook[Group] := FLookDepth > 0;
          end;
          AppendInstr(Result, Count, xroSave, 2 * Group, 0);
          AppendCode(Result, Count, ParseRegExp);
          FOpenGroup := FGroupParent[Group];
          AppendInstr(Result, Count, xroSave, 2 * Group + 1, 0);
          SetLength(Result, Count);
        end;
        if Peek <> Ord(')') then
          Error('")" expected');
        Inc(FPos);
        if Group > 0 then
          FGroupClosed[Group] := True;
        FAssertion := (Kind <> GroupCapturing) and (Kind <> GroupPlain);
        Dec(FDepth);
      end;
    Ord('['):
      Result := Instr(xroSet, AddSet(ParseClassExpr), 0);
    Ord('.'):
      begin
        Inc(FPos);
        { every character but LF and CR; with the flag s every character;
          in the XML Schema mode, as Xerces, also not U+2028 and U+2029
          (Xerces deviation, not in the test suite) }
        S := nil;
        if not FDotAll then
        begin
          SetLength(S, 4);
          S[0] := CharLf;
          S[1] := CharLf;
          S[2] := CharCr;
          S[3] := CharCr;
          SetNormalize(S);
          if FMode = xrmXsd then
            S := SetUnion(S, SetRange($2028, $2029));
        end;
        Result := Instr(xroSet, AddSet(SetComplement(S)), 0);
      end;
    Ord('\'):
      if (FMode <> xrmXsd) and (PeekAt(1) >= Ord('1')) and (PeekAt(1) <= Ord('9')) then
        Result := ParseBackReference
      else if (FMode = xrmXPath40) and ((PeekAt(1) = Ord('b')) or (PeekAt(1) = Ord('B')) or
        (PeekAt(1) = Ord('k'))) then
        Result := ParseWordOrName
      else
      begin
        S := ParseEscape(CodePoint);
        { a single-character escape is a character (case variants) }
        if CodePoint >= 0 then
          S := CharSet(CodePoint, CodePoint);
        Result := Instr(xroSet, AddSet(S), 0);
      end;
    Ord('?'), Ord('*'), Ord('+'), Ord('{'), Ord('}'), Ord(']'), Ord(')'), Ord('|'):
      Error('unexpected "' + Char(C) + '"');
  else
    if (FMode <> xrmXsd) and (C = Ord('^')) then
    begin
      Inc(FPos);
      Result := Instr(xroStart, Ord(FMultiLine), 0);
      FAssertion := FMode = xrmXPath40;
    end
    else if (FMode <> xrmXsd) and (C = Ord('$')) then
    begin
      Inc(FPos);
      if FMultiLine and (FMode = xrmXPath40) then
        Result := Instr(xroLineEnd, 0, 0)
      else
        Result := Instr(xroEnd, Ord(FMultiLine), 0);
      FAssertion := FMode = xrmXPath40;
    end
    else
    begin
      Inc(FPos);
      Result := Instr(xroSet, AddSet(CharSet(C, C)), 0);
    end;
  end;
end;

{ After "(", at a "?" or (xrmXPath40) "*": the kind of the group, FPos
  behind what says so; Name of a named group. }
function TLandrixXmlRegex.ParseGroupStart(out Name: string): Integer;
const
  Long: array[GroupAhead..GroupNotBehind] of string = ('*positive_lookahead:', '*negative_lookahead:',
    '*positive_lookbehind:', '*negative_lookbehind:');
  Short: array[GroupPlain..GroupNotBehind] of string = ('?:', '?=', '?!', '?<=', '?<!');
var
  I: Integer;

  function Skip(const S: string): Boolean;
  var
    K: Integer;
  begin
    K := 1;
    while (K <= Length(S)) and (PeekAt(K - 1) = Ord(S[K])) do
      Inc(K);
    Result := K > Length(S);
    if Result then
      Inc(FPos, Length(S));
  end;

begin
  Name := '';
  if FMode in [xrmXPath31, xrmXPath40] then
    if Skip(Short[GroupPlain]) then
    begin
      Result := GroupPlain;
      Exit;
    end;
  if FMode = xrmXPath40 then
  begin
    for I := GroupAhead to GroupNotBehind do
      if Skip(Short[I]) or Skip(Long[I]) then
      begin
        Result := I;
        Exit;
      end;
    if Skip('?<') then
    begin
      Name := ParseName;
      for I := 1 to FGroupCount do
        if FGroupNames[I] = Name then
          Error('two groups with the name ' + Name);
      Inc(FNameCount);
      if FNameCount > MaxNames then
        RaiseTooLarge;
      Result := GroupCapturing;
      Exit;
    end;
  end;
  if Peek = Ord('*') then
    Error('"(*" is not allowed here')
  else
    Error('"(?" is not allowed');
  Result := GroupPlain;
end;

{ A group name (an ASCII letter, then letters and digits) and the ">"
  behind it. }
function TLandrixXmlRegex.ParseName: string;
var
  C: Integer;
begin
  Result := '';
  C := Peek;
  while ((C >= Ord('A')) and (C <= Ord('Z'))) or ((C >= Ord('a')) and (C <= Ord('z'))) or
    ((C >= Ord('0')) and (C <= Ord('9')) and (Result <> '')) do
  begin
    Result := Result + Char(C);
    Inc(FPos);
    C := Peek;
  end;
  if (Result = '') or (C <> Ord('>')) then
    Error('a group name (letters and digits, a letter first) and ">" expected');
  Inc(FPos);
end;

{ The alternatives of a lookbehind up to its ")", each a sequence of
  single characters. }
function TLandrixXmlRegex.ParseBehind(Negated: Boolean): TLandrixXmlRegexCode;
var
  Count, C: Integer;
begin
  Result := nil;
  Count := 0;
  AppendInstr(Result, Count, xroBehind, 0, Ord(Negated));
  C := Peek;
  while (C >= 0) and (C <> Ord(')')) do
  begin
    if C = Ord('|') then
    begin
      Inc(FPos);
      AppendInstr(Result, Count, xroMatch, 0, 0);
    end
    else
    begin
      if C = Ord('\') then
        case PeekAt(1) of
          Ord('1')..Ord('9'), Ord('k'), Ord('b'), Ord('B'): C := -1;
        end;
      case C of
        -1, Ord('('), Ord('?'), Ord('*'), Ord('+'), Ord('{'), Ord('^'), Ord('$'):
          Error('a lookbehind may only contain single characters');
      end;
      AppendCode(Result, Count, ParseAtom);
    end;
    C := Peek;
  end;
  AppendInstr(Result, Count, xroMatch, 0, 0);
  Result[0].A := Count;
  SetLength(Result, Count);
end;

{ xrmXPath40: \b, \B or \k<name>. }
function TLandrixXmlRegex.ParseWordOrName: TLandrixXmlRegexCode;
var
  C, Group: Integer;
  Name: string;
begin
  C := PeekAt(1);
  if C <> Ord('k') then
  begin
    Inc(FPos, 2);
    if FWordSet < 0 then
      FWordSet := AddSet(SetComplement(SetFromCategories(LandrixXmlCategoriesP + LandrixXmlCategoriesZ +
        LandrixXmlCategoriesC)));
    Result := Instr(xroWord, FWordSet, Ord(C = Ord('B')));
    FAssertion := True;
    Exit;
  end;
  if PeekAt(2) <> Ord('<') then
    Error('"\k" must be followed by a group name in "<" and ">"');
  Inc(FPos, 3);
  Name := ParseName;
  Group := FGroupCount;
  while (Group > 0) and (FGroupNames[Group] <> Name) do
    Dec(Group);
  if Group = 0 then
    Error('back-reference to the group ' + Name + ', which does not exist');
  Result := BackReference(Group);
end;

{ \N at FPos: the longest number not above the groups opened so far
  (at least one digit); the group must be closed already. }
function TLandrixXmlRegex.ParseBackReference: TLandrixXmlRegexCode;
var
  N: Integer;
begin
  Inc(FPos); { the backslash }
  N := Peek - Ord('0');
  Inc(FPos);
  while (Peek >= Ord('0')) and (Peek <= Ord('9')) and (N * 10 + Peek - Ord('0') <= FGroupCount) do
  begin
    N := N * 10 + Peek - Ord('0');
    Inc(FPos);
  end;
  if N > FGroupCount then
    Error('back-reference to group ' + IntToStr(N) + ', which does not exist');
  Result := BackReference(N);
end;

{ The code of a reference to Group, which must be closed already. }
function TLandrixXmlRegex.BackReference(Group: Integer): TLandrixXmlRegexCode;
var
  Count: Integer;
begin
  if not FGroupClosed[Group] then
    Error('back-reference to group ' + IntToStr(Group) + ' inside that group');
  FBacktracks := True;
  Result := nil;
  Count := 0;
  { a group in a lookahead may lie further on than the reference }
  if (FMode = xrmXPath40) and FGroupInLook[Group] then
    AppendInstr(Result, Count, xroAfterGroup, Group, 0);
  if FCaseless and (FMode = xrmXPath40) then
    AppendInstr(Result, Count, xroBlindRef, Group, 0)
  else
    AppendInstr(Result, Count, xroBackRef, Group, Ord(FCaseless));
  SetLength(Result, Count);
end;

{ An escape starting at '\'. CodePoint = the character for a single-character
  escape (it may then be the end of a range), else -1. }
function TLandrixXmlRegex.ParseEscape(out CodePoint: Integer): TLandrixXmlRegexSet;
var
  C: Integer;
  S: TLandrixXmlRegexSet;
begin
  Result := nil;
  CodePoint := -1;
  Inc(FPos); { the backslash }
  if AtEnd then
    Error('"\" at the end');
  C := Peek;
  Inc(FPos);
  case C of
    Ord('n'): CodePoint := CharLf;
    Ord('r'): CodePoint := CharCr;
    Ord('t'): CodePoint := CharTab;
    Ord('\'), Ord('|'), Ord('.'), Ord('?'), Ord('*'), Ord('+'), Ord('('), Ord(')'), Ord('{'),
    Ord('}'), Ord('-'), Ord('['), Ord(']'), Ord('^'):
      CodePoint := C;
    Ord('$'):
      if FMode <> xrmXsd then
        CodePoint := C
      else
        Error('unknown escape "\$"');
    Ord('#'):
      if FMode = xrmXPath40 then
        CodePoint := C
      else
        Error('unknown escape');
    Ord('s'), Ord('S'):
      begin
        S := nil;
        SetLength(S, 8);
        S[0] := CharTab; S[1] := CharTab;
        S[2] := CharLf; S[3] := CharLf;
        S[4] := CharCr; S[5] := CharCr;
        S[6] := Ord(' '); S[7] := Ord(' ');
        SetNormalize(S);
        if C = Ord('S') then
          S := SetComplement(S);
        Result := S;
      end;
    Ord('i'), Ord('I'):
      begin
        if FMode = xrmXsd then
          Result := SetXsdNameStart
        else
          Result := SetNameStart;
        if C = Ord('I') then
          Result := SetComplement(Result);
      end;
    Ord('c'), Ord('C'):
      begin
        { the suite expects the name characters of XML 1.0 Fifth Edition
          (Xerces deviation: reZ006i, xv007, xv008, xv100c) }
        if FMode = xrmXsd then
          Result := SetFromRanges(XmlNameChar4Ranges)
        else
          Result := SetNameChar;
        if C = Ord('C') then
          Result := SetComplement(Result);
      end;
    Ord('d'), Ord('D'):
      begin
        { XML Schema mode: the digits of Unicode 3.1.0, as Xerces }
        if FMode = xrmXsd then
          Result := SetFromRanges(XsdDigitRanges)
        else
          Result := SetFromCategories([xucNd]);
        if C = Ord('D') then
          Result := SetComplement(Result);
      end;
    Ord('w'), Ord('W'):
      begin
        if FMode = xrmXsd then
          Result := SetFromXsdCategories(LandrixXmlCategoriesP + LandrixXmlCategoriesZ +
            LandrixXmlCategoriesC, False)
        else
          Result := SetFromCategories(LandrixXmlCategoriesP + LandrixXmlCategoriesZ +
            LandrixXmlCategoriesC);
        if C = Ord('w') then
          Result := SetComplement(Result);
      end;
    Ord('p'):
      Result := ParseCategory(False);
    Ord('P'):
      Result := ParseCategory(True);
    Ord('1')..Ord('9'):
      { a back-reference outside a class is parsed by ParseAtom }
      if FMode <> xrmXsd then
        Error('back-reference in a character class')
      else
        Error('unknown escape');
  else
    Error('unknown escape');
  end;
  if CodePoint >= 0 then
    Result := SetRange(CodePoint, CodePoint);
end;

function TLandrixXmlRegex.ParseCategory(Negated: Boolean): TLandrixXmlRegexSet;
var
  Name, Original: string;
  C: Integer;
  Cats: TLandrixXmlUnicodeCategories;
  Major: Char;
begin
  if Peek <> Ord('{') then
    Error('"{" expected after \p');
  Inc(FPos);
  Name := '';
  while not AtEnd and (Peek <> Ord('}')) do
  begin
    C := Peek;
    if C > 127 then
      Error('invalid category name');
    Name := Name + Char(C);
    Inc(FPos);
  end;
  if AtEnd then
    Error('"}" expected');
  Inc(FPos);
  if Name = 'Is' then
    Error('block name expected after \p{Is');
  Original := Name;
  if (FMode = xrmXPath40) and (Pos('=', Name) > 0) then
  begin
    C := Pos('=', Name);
    Name := Copy(Name, 1, C - 1);
    if ((Name <> 'Script') and (Name <> 'Script_Extensions')) or
      not FindScript(Copy(Original, C + 1, MaxInt), Name <> 'Script', Result) then
      Error('unknown script or property ' + LandrixXmlEscapeForMessage(LandrixXmlStringToUtf8(Original), 60));
    if Negated then
      Result := SetComplement(Result);
    Exit;
  end;
  if Copy(Name, 1, 2) = 'Is' then
  begin
    { Saxon ignores spaces, underscores, tabs and line ends after "Is";
      Xerces does not, and XPath 4.0 does not have it }
    if FMode in [xrmXPath31, xrmXPath20] then
      for C := Length(Name) downto 3 do
        if (Name[C] = ' ') or (Name[C] = '_') or (Name[C] = #9) or (Name[C] = #10) or (Name[C] = #13) then
          Delete(Name, C, 1);
    if not FindBlock(Name, FMode = xrmXsd, Result) then
      Error('unknown block ' + LandrixXmlEscapeForMessage(LandrixXmlStringToUtf8(Original), 60));
    if Negated then
      Result := SetComplement(Result);
    Exit;
  end;
  Cats := [];
  if Length(Name) = 1 then
  begin
    Major := Name[1];
    case Major of
      'L': Cats := LandrixXmlCategoriesL;
      'M': Cats := LandrixXmlCategoriesM;
      'N': Cats := LandrixXmlCategoriesN;
      'P': Cats := LandrixXmlCategoriesP;
      'S': Cats := LandrixXmlCategoriesS;
      'Z': Cats := LandrixXmlCategoriesZ;
      'C': Cats := LandrixXmlCategoriesC;
    end;
  end
  else if Name = 'Lu' then Cats := [xucLu]
  else if Name = 'Ll' then Cats := [xucLl]
  else if Name = 'Lt' then Cats := [xucLt]
  else if Name = 'Lm' then Cats := [xucLm]
  else if Name = 'Lo' then Cats := [xucLo]
  else if Name = 'Mn' then Cats := [xucMn]
  else if Name = 'Mc' then Cats := [xucMc]
  else if Name = 'Me' then Cats := [xucMe]
  else if Name = 'Nd' then Cats := [xucNd]
  else if Name = 'Nl' then Cats := [xucNl]
  else if Name = 'No' then Cats := [xucNo]
  else if Name = 'Pc' then Cats := [xucPc]
  else if Name = 'Pd' then Cats := [xucPd]
  else if Name = 'Ps' then Cats := [xucPs]
  else if Name = 'Pe' then Cats := [xucPe]
  else if Name = 'Pi' then Cats := [xucPi]
  else if Name = 'Pf' then Cats := [xucPf]
  else if Name = 'Po' then Cats := [xucPo]
  else if Name = 'Zs' then Cats := [xucZs]
  else if Name = 'Zl' then Cats := [xucZl]
  else if Name = 'Zp' then Cats := [xucZp]
  else if Name = 'Sm' then Cats := [xucSm]
  else if Name = 'Sc' then Cats := [xucSc]
  else if Name = 'Sk' then Cats := [xucSk]
  else if Name = 'So' then Cats := [xucSo]
  else if Name = 'Cc' then Cats := [xucCc]
  else if Name = 'Cf' then Cats := [xucCf]
  else if Name = 'Co' then Cats := [xucCo]
  else if Name = 'Cn' then Cats := [xucCn]
  { Xerces knows Cs (surrogates, never in UTF-8 input); Saxon does not }
  else if (Name = 'Cs') and (FMode = xrmXsd) then Cats := [xucCs];
  { Xerces also takes a plain block name such as "Basic Latin" }
  if (Cats = []) and (FMode = xrmXsd) and FindBlock(Name, True, Result) then
  begin
    if Negated then
      Result := SetComplement(Result);
    Exit;
  end;
  if Cats = [] then
    Error('unknown category ' + LandrixXmlEscapeForMessage(LandrixXmlStringToUtf8(Name), 60));
  if FMode = xrmXsd then
    Result := SetFromXsdCategories(Cats, Name = 'Cn')
  else
    Result := SetFromCategories(Cats);
  if Negated then
    Result := SetComplement(Result);
end;

{ '[' ... ']' with negation and subtraction. }
function TLandrixXmlRegex.ParseClassExpr: TLandrixXmlRegexSet;
var
  Negated, First, PlainHyphen: Boolean;
  C, Lo, Hi, CodePoint: Integer;
  Part: TLandrixXmlRegexSet;
begin
  Part := nil;
  Inc(FPos); { '[' }
  Nest;
  Negated := False;
  if Peek = Ord('^') then
  begin
    Negated := True;
    Inc(FPos);
  end;
  Result := nil;
  First := True;
  while True do
  begin
    if AtEnd then
      Error('"]" expected');
    C := Peek;
    if C = Ord(']') then
    begin
      if First then
        Error('empty character class');
      Break;
    end;
    if (C = Ord('-')) and (PeekAt(1) = Ord('[')) then
    begin
      if First then
        Error('empty character class before subtraction');
      Break;
    end;
    if C = Ord('[') then
      Error('"[" must be escaped in a character class');
    { one item: a character, a range or a multi-character escape }
    if C = Ord('\') then
    begin
      Part := ParseEscape(CodePoint);
      Lo := CodePoint;
      if CodePoint >= 0 then
        Part := CharSet(CodePoint, CodePoint);
      PlainHyphen := False;
    end
    else
    begin
      { XML Schema 1.0: a hyphen inside the class must be escaped; 1.1
        and XPath take it literally where it cannot start a range }
      { the end of the positive group is also before a subtraction "-[",
        as XML Schema 1.0 (F.1) says; xrmXsd keeps Xerces' reading, so
        "--[" is an error there (Xerces deviation: reF56) }
      if not (FMode in [xrmXPath31, xrmXPath40]) and (C = Ord('-')) and not First and (PeekAt(1) <> Ord(']')) and
        not ((FMode = xrmXPath20) and (PeekAt(1) = Ord('-')) and (PeekAt(2) = Ord('['))) then
        Error('"-" must be escaped or stand at the start or end of a character class');
      Inc(FPos);
      Lo := C;
      PlainHyphen := C = Ord('-');
      Part := CharSet(C, C);
    end;
    { XPath, as Saxon: an unescaped hyphen may only be followed by
      another one that starts a subtraction }
    if (FMode in [xrmXPath31, xrmXPath40]) and PlainHyphen and (Peek = Ord('-')) and (PeekAt(1) <> Ord('[')) then
      Error('"-" cannot follow an unescaped "-"');
    { a following '-' starts a range unless ']' or '[' follows, or in
      the XPath modes "-[" (then it is a literal before a subtraction) }
    if (Lo >= 0) and (Peek = Ord('-')) and (PeekAt(1) <> Ord(']')) and (PeekAt(1) <> Ord('[')) and
      not ((FMode <> xrmXsd) and (PeekAt(1) = Ord('-')) and (PeekAt(2) = Ord('['))) then
    begin
      if PlainHyphen then
        Error('a range cannot start with an unescaped "-"');
      Inc(FPos); { '-' }
      C := Peek;
      if C = Ord('\') then
      begin
        ParseEscape(CodePoint);
        if CodePoint < 0 then
          Error('a range cannot end with a multi-character escape');
        Hi := CodePoint;
      end
      else
      begin
        if (C = Ord('[')) or (C = Ord(']')) or (C = Ord('-')) or (C < 0) then
          Error('invalid end of range');
        Inc(FPos);
        Hi := C;
      end;
      if Hi < Lo then
        Error('range with end before start');
      Part := CharSet(Lo, Hi);
    end;
    Result := SetUnion(Result, Part);
    First := False;
  end;
  if Negated then
    Result := SetComplement(Result);
  if Peek = Ord('-') then
  begin
    Inc(FPos); { '-', then '[' follows }
    Result := SetSubtract(Result, ParseClassExpr);
  end;
  if Peek <> Ord(']') then
    Error('"]" expected after a subtraction');
  Inc(FPos);
  Dec(FDepth);
end;

function TLandrixXmlRegex.Matches(const S: TLandrixXmlUtf8): Boolean;
var
  Captures: TLandrixXmlCodePoints;
  State: TVmState;
begin
  InitVm(Self, State, False);
  Result := RunMatch(Self, State, LandrixXmlUtf8ToCodePoints(S), 0, FMode <> xrmXsd, Captures);
end;

function TLandrixXmlRegex.Replace(const S, Replacement: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Text, Rep, Captures: TLandrixXmlCodePoints;
  Buffer: TLandrixXmlBuffer;
  Position, I, Group, Digit: Integer;
  State: TVmState;
begin
  if FMatchesEmpty then
    raise ELandrixXmlError.CreateCode(xecRegex, 'Regular expression "' +
      LandrixXmlEscapeForMessage(FSource, 60) + '" matches a zero-length string');
  Text := LandrixXmlUtf8ToCodePoints(S);
  Rep := LandrixXmlUtf8ToCodePoints(Replacement);
  { validate the replacement once; with the flag q it is literal }
  I := 0;
  while not FLiteral and (I < Length(Rep)) do
  begin
    if Rep[I] = Ord('\') then
    begin
      if (I + 1 >= Length(Rep)) or ((Rep[I + 1] <> Ord('\')) and (Rep[I + 1] <> Ord('$'))) then
        raise ELandrixXmlError.CreateCode(xecRegex, 'Invalid replacement string: "\" must be followed by "\" or "$"');
      Inc(I, 2);
    end
    else if Rep[I] = Ord('$') then
    begin
      if (I + 1 >= Length(Rep)) or (Rep[I + 1] < Ord('0')) or (Rep[I + 1] > Ord('9')) then
        raise ELandrixXmlError.CreateCode(xecRegex, 'Invalid replacement string: "$" must be followed by a digit');
      Inc(I, 2);
    end
    else
      Inc(I);
  end;
  InitVm(Self, State, True);
  Buffer := TLandrixXmlBuffer.Create;
  try
    Position := 0;
    while (Position <= Length(Text)) and RunMatch(Self, State, Text, Position, True, Captures) do
    begin
      for I := Position to Captures[0] - 1 do
        Buffer.AppendCodePoint(Cardinal(Text[I]));
      I := 0;
      while I < Length(Rep) do
      begin
        if FLiteral then
        begin
          Buffer.AppendCodePoint(Cardinal(Rep[I]));
          Inc(I);
        end
        else if Rep[I] = Ord('\') then
        begin
          Buffer.AppendCodePoint(Cardinal(Rep[I + 1]));
          Inc(I, 2);
        end
        else if Rep[I] = Ord('$') then
        begin
          { the longest group number not above GroupCount (at least one
            digit); with fewer than ten groups one digit, as Saxon, so
            that "$01" is group 0 and a literal 1 }
          Group := Rep[I + 1] - Ord('0');
          Inc(I, 2);
          while (FGroupCount >= 10) and (I < Length(Rep)) and (Rep[I] >= Ord('0')) and (Rep[I] <= Ord('9')) do
          begin
            Digit := Rep[I] - Ord('0');
            if Group * 10 + Digit > FGroupCount then
              Break;
            Group := Group * 10 + Digit;
            Inc(I);
          end;
          if (Group <= FGroupCount) and (Captures[2 * Group] >= 0) and (Captures[2 * Group + 1] >= 0) then
            for Digit := Captures[2 * Group] to Captures[2 * Group + 1] - 1 do
              Buffer.AppendCodePoint(Cardinal(Text[Digit]));
        end
        else
        begin
          Buffer.AppendCodePoint(Cardinal(Rep[I]));
          Inc(I);
        end;
      end;
      if Captures[1] <= Captures[0] then
        raise ELandrixXmlError.CreateCode(xecRegex, 'Zero-length match in replace');
      Position := Captures[1];
    end;
    for I := Position to Integer(Length(Text)) - 1 do
      Buffer.AppendCodePoint(Cardinal(Text[I]));
    Result := Buffer.AsUtf8;
  finally
    Buffer.Free;
  end;
end;

function TLandrixXmlRegex.Analyze(const S: TLandrixXmlUtf8; out Text: TLandrixXmlCodePoints): TLandrixXmlCodePoints;
var
  Captures: TLandrixXmlCodePoints;
  Position, N, I, Slots: Integer;
  State: TVmState;
begin
  Result := nil;
  Text := LandrixXmlUtf8ToCodePoints(S);
  Slots := 2 * (FGroupCount + 1);
  InitVm(Self, State, True);
  N := 0;
  Position := 0;
  while (Position <= Length(Text)) and RunMatch(Self, State, Text, Position, True, Captures) do
  begin
    if N + Slots > Length(Result) then
    begin
      { the offsets of every match are kept: checked in Int64, at most
        1 GB, so the array header and the allocator never overflow }
      if Int64(N) + Slots > MaxInt div 8 then
        raise ELandrixXmlError.CreateCode(xecLimit, 'Too many matches in xsl:analyze-string');
      if Int64(2) * N + Int64(4) * Slots > MaxInt div 8 then
        SetLength(Result, MaxInt div 8)
      else
        SetLength(Result, 2 * N + 4 * Slots);
    end;
    for I := 0 to Slots - 1 do
      if I < Length(Captures) then
        Result[N + I] := Captures[I]
      else
        Result[N + I] := -1;
    Inc(N, Slots);
    Position := Captures[1];
    if Captures[1] <= Captures[0] then
      Inc(Position);
  end;
  SetLength(Result, N);
end;

function TLandrixXmlRegex.GroupParent(Group: Integer): Integer;
begin
  if (Group >= 1) and (Group < Length(FGroupParent)) then
    Result := FGroupParent[Group]
  else
    Result := 0;
end;

function TLandrixXmlRegex.GroupName(Group: Integer): string;
begin
  if (Group >= 1) and (Group < Length(FGroupNames)) then
    Result := FGroupNames[Group]
  else
    Result := '';
end;

function TLandrixXmlRegex.GroupInLookahead(Group: Integer): Boolean;
begin
  Result := (Group >= 1) and (Group < Length(FGroupInLook)) and FGroupInLook[Group];
end;

function TLandrixXmlRegex.Tokenize(const S: TLandrixXmlUtf8): TLandrixXmlUtf8Array;
var
  Text, Captures: TLandrixXmlCodePoints;
  Position, N: Integer;
  State: TVmState;
begin
  Result := nil;
  { an empty input gives no part, as with Saxon even for a pattern that
    matches the empty string }
  Text := LandrixXmlUtf8ToCodePoints(S);
  if Length(Text) = 0 then
    Exit;
  if FMatchesEmpty then
    raise ELandrixXmlError.CreateCode(xecRegex, 'Regular expression "' +
      LandrixXmlEscapeForMessage(FSource, 60) + '" matches a zero-length string');
  InitVm(Self, State, True);
  N := 0;
  Position := 0;
  while (Position <= Length(Text)) and RunMatch(Self, State, Text, Position, True, Captures) do
  begin
    if N = Length(Result) then
      SetLength(Result, 2 * N + 4);
    Result[N] := LandrixXmlCodePointsToUtf8(Text, Position, Captures[0]);
    Inc(N);
    if Captures[1] <= Captures[0] then
      raise ELandrixXmlError.CreateCode(xecRegex, 'Zero-length match in tokenize');
    Position := Captures[1];
  end;
  if N = Length(Result) then
    SetLength(Result, N + 1);
  Result[N] := LandrixXmlCodePointsToUtf8(Text, Position, Integer(Length(Text)));
  SetLength(Result, N + 1);
end;

end.
