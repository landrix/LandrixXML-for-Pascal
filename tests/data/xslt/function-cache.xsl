<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:function cache="yes": the run remembers results by the arguments.
     Without it f:fib(90) takes billions of calls. A remembered result is
     given again only for arguments of the same type and value: 1, 1.0 and
     1e0, 0e0 and -0e0, two doubles next to each other (also 2^64 and
     2^64 - 2048, with one string value), two long decimals, a string and an
     untyped value, two dateTimes of one instant in other time zones and
     two QNames with one prefix and other namespaces each get their own
     result. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:math="http://www.w3.org/2005/xpath-functions/math" exclude-result-prefixes="xs f math"
  expand-text="yes">

  <xsl:function name="f:fib" cache="yes" as="xs:integer">
    <xsl:param name="n" as="xs:integer"/>
    <xsl:sequence select="if ($n le 2) then 1 else f:fib($n - 1) + f:fib($n - 2)"/>
  </xsl:function>

  <xsl:function name="f:show" cache="yes">
    <xsl:param name="v"/>
    <xsl:sequence select="string($v) || ' ' ||
      (if ($v instance of xs:integer) then 'integer'
       else if ($v instance of xs:decimal) then 'decimal'
       else if ($v instance of xs:double) then 'double'
       else if ($v instance of xs:untypedAtomic) then 'untyped'
       else if ($v instance of xs:string) then 'string'
       else if ($v instance of xs:dateTime) then 'dateTime'
       else 'other')"/>
  </xsl:function>

  <xsl:function name="f:uri" cache="true">
    <xsl:param name="q" as="xs:QName"/>
    <xsl:sequence select="namespace-uri-from-QName($q)"/>
  </xsl:function>

  <xsl:function name="f:pair" cache="1" as="xs:string">
    <xsl:param name="a" as="xs:integer*"/>
    <xsl:param name="b" as="xs:integer*"/>
    <xsl:sequence select="string-join($a, '+') || '/' || string-join($b, '+')"/>
  </xsl:function>

  <xsl:function name="f:diff" cache="yes">
    <xsl:param name="v" as="xs:double"/>
    <xsl:sequence select="$v - 18446744073709551616e0"/>
  </xsl:function>

  <xsl:function name="f:twice" cache="yes">
    <xsl:param name="v" as="xs:decimal"/>
    <xsl:sequence select="$v * 2"/>
  </xsl:function>

  <xsl:function name="f:plain" cache="no">
    <xsl:param name="n" as="xs:integer"/>
    <xsl:sequence select="$n * 2"/>
  </xsl:function>

  <xsl:template match="/">
    <out>
      <fib>{f:fib(90)} {f:fib(3)}</fib>
      <numbers>{f:show(1)} | {f:show(1.0)} | {f:show(1e0)} | {f:show(1)}</numbers>
      <zeros>{f:show(0e0)} | {f:show(-0e0)} | {f:show(0e0)}</zeros>
      <doubles>{f:show(0.3e0)} | {f:show(0.1e0 + 0.2e0)} | {f:show(xs:float(0.3))} | {f:show(xs:float(0.1) + xs:float(0.2))}</doubles>
      <near>{f:diff(math:pow(2, 64))} | {f:diff(math:pow(2, 64) - 2048e0)} | {string(math:pow(2, 64)) = string(math:pow(2, 64) - 2048e0)}</near>
      <decimals>{f:twice(0.1000000000000000000001)} | {f:twice(0.1000000000000000000002)}</decimals>
      <strings>{f:show('1')} | {f:show(xs:untypedAtomic('1'))}</strings>
      <dates>{f:show(xs:dateTime('2020-01-01T00:00:00Z'))} | {f:show(xs:dateTime('2020-01-01T01:00:00+01:00'))}</dates>
      <qnames>{f:uri(QName('urn:a', 'p:x'))} | {f:uri(QName('urn:b', 'p:x'))} | {f:uri(QName('urn:a', 'p:x'))}</qnames>
      <sequences>{f:pair((1, 2), 3)} | {f:pair(1, (2, 3))} | {f:pair((), (1, 2, 3))} | {f:pair((1, 2), 3)}</sequences>
      <plain>{f:plain(4)}</plain>
    </out>
  </xsl:template>

</xsl:stylesheet>
