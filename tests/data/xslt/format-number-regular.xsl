<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- grouping separators repeat to the left only when no place of them is
     missing in the picture -->
<xsl:output method="text"/>
<xsl:template match="/">
  <xsl:for-each select="'0000,000', '#,##0', '0,000,000', '00,00,000', '#,####,##0', '##,#0,000', '#,#,#0', '####,##', '0,0', '0000000,000', '#####,###,000', '###,###,000', '0000,000.0'">
    <xsl:value-of select="., format-number(123456789, .), format-number(1234, .), format-number(12345678901.5, .)" separator=" "/>
    <xsl:text>&#10;</xsl:text>
  </xsl:for-each>
</xsl:template>
</xsl:stylesheet>
