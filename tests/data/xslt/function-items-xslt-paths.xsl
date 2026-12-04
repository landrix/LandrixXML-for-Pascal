<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
<!-- function items through the XSLT instructions: global closures used
     by several templates, a closure over a template's local variable
     used after the template returned, tunnel and xsl:iterate parameters,
     xsl:function results and parameters of function types, keys,
     sorting, grouping and numbering by a function -->
<xsl:variable name="base" select="10"/>
<xsl:variable name="add" as="function(xs:integer, xs:integer) as xs:integer" select="function($a, $b) { $a + $b + $base - 10 }"/>
<xsl:variable name="group" select="function($n) { string($n/@g) }"/>
<xsl:variable name="key" select="function($n) { upper-case($n/@g) }"/>
<xsl:key name="k" match="i" use="$key(.)"/>
<xsl:function name="f:twice" as="function(item()*) as item()*">
  <xsl:param name="g" as="function(item()*) as item()*"/>
  <xsl:sequence select="function($x) { $g($g($x)) }"/>
</xsl:function>
<xsl:function name="f:fact" as="xs:integer">
  <xsl:param name="n" as="xs:integer"/>
  <xsl:sequence select="if ($n le 1) then 1 else $n * f:fact#1($n - 1)"/>
</xsl:function>
<xsl:function name="f:apply" as="item()*">
  <xsl:param name="g" as="function(xs:integer) as item()*"/>
  <xsl:param name="v"/>
  <xsl:sequence select="$g($v)"/>
</xsl:function>
<xsl:template name="maker" as="function(*)">
  <xsl:param name="by" as="xs:integer"/>
  <xsl:variable name="local" select="$by * 100"/>
  <xsl:sequence select="function($x) { $x + $local }"/>
</xsl:template>
<xsl:template match="/">
  <xsl:variable name="m" as="function(*)">
    <xsl:call-template name="maker"><xsl:with-param name="by" select="3"/></xsl:call-template>
  </xsl:variable>
  <o>
    <a><xsl:value-of select="$add(1, 2), $m(5), f:twice($m)(1), f:fact(10), f:apply(f:fact#1, 5)"/></a>
    <b><xsl:apply-templates select="r/i[1]"><xsl:with-param name="t" tunnel="yes" select="function($s) { concat('[', $s, ']') }"/></xsl:apply-templates></b>
    <c><xsl:iterate select="1 to 4"><xsl:param name="acc" select="function($x) { $x }"/>
      <xsl:on-completion><xsl:value-of select="$acc(1)"/></xsl:on-completion>
      <xsl:next-iteration><xsl:with-param name="acc" select="let $prev := $acc return function($x) { $prev($x) * 2 }"/></xsl:next-iteration>
    </xsl:iterate></c>
    <d><xsl:for-each select="r/i"><xsl:sort select="$key(.)"/><xsl:sort select="$add(0, xs:integer(@n))" data-type="number" order="descending"/><xsl:value-of select="@n"/></xsl:for-each></d>
    <e><xsl:for-each-group select="r/i" group-by="$key(.)"><xsl:value-of select="current-grouping-key(), count(current-group())"/>;</xsl:for-each-group></e>
    <g><xsl:for-each-group select="r/i" group-adjacent="$key(.)"><xsl:value-of select="current-grouping-key()"/></xsl:for-each-group></g>
    <h><xsl:value-of select="count(key('k', 'A')), count(key('k', 'B'))"/></h>
    <n><xsl:number value="$add(2, 3)" format="i"/></n>
    <p><xsl:value-of select="for-each(r/i, $group)" separator=","/></p>
  </o>
</xsl:template>
<xsl:template match="i">
  <xsl:param name="t" tunnel="yes" as="function(xs:string) as xs:string"/>
  <xsl:call-template name="inner"/>
  <xsl:value-of select="$t(@n)"/>
</xsl:template>
<xsl:template name="inner">
  <xsl:param name="t" tunnel="yes"/>
  <xsl:value-of select="$t('inner')"/>
</xsl:template>
</xsl:stylesheet>
