<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:f="urn:f" exclude-result-prefixes="#all">
<!-- vacuous items (a zero-length text node, a document node without
     children) in a typed variable and a function result: the value of
     xsl:on-empty replaces them -->
<xsl:function name="f:f" as="item()*">
  <xsl:value-of select="''"/>
  <xsl:on-empty select="'x'"/>
</xsl:function>
<xsl:template match="/">
  <xsl:variable name="doc"><xsl:sequence select="()"/></xsl:variable>
  <xsl:variable name="v" as="item()*">
    <xsl:value-of select="''"/>
    <xsl:sequence select="$doc"/>
    <xsl:on-empty select="'x'"/>
  </xsl:variable>
  <out>
    <variable><xsl:value-of select="for $i in $v return if ($i instance of node()) then 'node' else $i" separator="|"/></variable>
    <function><xsl:value-of select="for $i in f:f() return if ($i instance of node()) then 'node' else $i" separator="|"/></function>
  </out>
</xsl:template>
</xsl:stylesheet>
