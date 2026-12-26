<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:variable name="c" visibility="private" select="Invoice/Currency"/>
    <o><xsl:value-of select="$c"/></o>
  </xsl:template>
</xsl:stylesheet>
