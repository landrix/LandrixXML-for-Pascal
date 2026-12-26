<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- grouping separators in the fraction and in a mantissa -->
<xsl:output method="text"/>
<xsl:template match="/">
  <xsl:value-of select="format-number(1234.5678, '#,##0.000,0'), format-number(0.5678, '#,##0.000,0'),
    format-number(1234.12345678, '0.000,000,00'), format-number(1234.12345678, '#,##0.000,000,00'),
    format-number(12345, '0,000e0')" separator="|"/>
</xsl:template>
</xsl:stylesheet>
