<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- the format tokens alpha: 25 code points, with the final sigma; the capital
     there is the unassigned U+03A2 -->
<xsl:output method="text"/>
<xsl:template match="/">
  <xsl:for-each select="0 to 27, 50, 51, 650, 651">
    <xsl:text> </xsl:text><xsl:number value="." format="&#x3b1;"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="0 to 27, 50, 51, 650, 651">
    <xsl:text> </xsl:text><xsl:number value="." format="&#x391;"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:number value="1, 2" format="(&#x3b1;.&#x3b1;)"/>
  <xsl:value-of select="'', format-integer(0, '&#x3b1;'), format-integer(30, '&#x391;'), format-integer(-3, '&#x3b1;;o')"/>
</xsl:template>
</xsl:stylesheet>
