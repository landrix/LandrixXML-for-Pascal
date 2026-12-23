<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  exclude-result-prefixes="#all">
<!-- xsl:evaluate with dynamic evaluation enabled: xsl:fallback children
     are ignored, wherever they stand. -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
  <t n="fallback"><xsl:evaluate xpath="'1 + 1'"><xsl:fallback>fallback</xsl:fallback></xsl:evaluate></t>
  <t n="between"><xsl:evaluate xpath="'$a + $b'"><xsl:with-param name="a" select="1"/><xsl:fallback>one</xsl:fallback><xsl:with-param name="b" select="2"/><xsl:fallback>two</xsl:fallback></xsl:evaluate></t>
</out>
</xsl:template>
</xsl:stylesheet>
