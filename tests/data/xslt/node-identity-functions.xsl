<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f"
  exclude-result-prefixes="f">
<!-- every call of a function that makes nodes makes new ones, also when
     the call has no context: a literal result element, parse-xml,
     json-to-xml, a temporary tree, a local variable, a wrapper, mutual
     recursion; a variable keeps its value -->
<xsl:output method="text"/>
<xsl:function name="f:mk"><a/></xsl:function>
<xsl:function name="f:doc"><xsl:sequence select="parse-xml('&lt;x/>')"/></xsl:function>
<xsl:function name="f:j"><xsl:sequence select="json-to-xml('1')"/></xsl:function>
<xsl:function name="f:ind"><xsl:sequence select="f:doc()"/></xsl:function>
<xsl:function name="f:tmp"><xsl:variable name="t"><a/></xsl:variable><xsl:sequence select="$t"/></xsl:function>
<xsl:function name="f:local">
  <xsl:variable name="v" select="parse-xml-fragment('x')"/>
  <xsl:sequence select="$v"/>
</xsl:function>
<xsl:function name="f:even">
  <xsl:param name="n"/>
  <xsl:sequence select="if ($n = 0) then parse-xml('&lt;x/>') else f:odd($n - 1)"/>
</xsl:function>
<xsl:function name="f:odd">
  <xsl:param name="n"/>
  <xsl:sequence select="f:even($n - 1)"/>
</xsl:function>
<xsl:variable name="g" select="f:doc()"/>
<xsl:template match="/">
<xsl:value-of select="let $d := (., .) ! f:mk() return $d[1] is $d[2],
  let $d := (., .) ! f:doc() return $d[1] is $d[2],
  let $d := (., .) ! f:j() return $d[1] is $d[2],
  let $d := (., .) ! f:ind() return $d[1] is $d[2],
  let $d := (., .) ! f:tmp() return $d[1] is $d[2],
  let $d := (., .) ! f:local() return $d[1] is $d[2],
  let $d := (., .) ! f:even(4) return $d[1] is $d[2],
  let $d := (., .) ! parse-xml('&lt;x/>') return $d[1] is $d[2],
  let $d := (., .) ! analyze-string('a', 'a') return $d[1] is $d[2],
  f:doc() is f:doc(),
  let $d := f:ind() return $d is $d,
  $g is $g"/>
</xsl:template>
</xsl:stylesheet>
