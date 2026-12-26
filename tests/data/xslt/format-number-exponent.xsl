<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- exponents in the pictures of format-number(), also with
     exponent-separator and a minus sign of its own -->
<xsl:output method="text"/>
<xsl:decimal-format name="x" exponent-separator="E"/>
<xsl:decimal-format name="m" minus-sign="m" exponent-separator="&#xd7;"/>
<xsl:variable name="numbers" select="1234.5678, 0.00012345, 0, 1, -1234.5678, 9.99, 99.96, 100, 1e100, 1.5e-10,
  123456789012345678, 1 div 0e0, number('NaN')"/>
<xsl:template match="/">
  <xsl:for-each select="'0.0e0', '0.00e00', '#.##e0', '00.00e0', '0e0', '#e0', '##0.0e0', '###0.###e0', '.00e0', '#.00e0', '.##e0', '0.e0', '000.0e000', '0.0e0x', '1.0e9', '#,##0.0e0'">
    <xsl:variable name="p" select="."/>
    <xsl:value-of select="., $numbers ! format-number(., $p)" separator=" "/>
    <xsl:text>&#10;</xsl:text>
  </xsl:for-each>
  <xsl:value-of select="format-number(-1234.5, '0.0e00;(0.0e0)'), format-number(1234.5, '0.0E0', 'x'),
    format-number(-0.012, '0.0&#xd7;00', 'm'), format-number(12, '0 euro'), format-number(12, 'e 0'),
    format-number(12, '0ex')" separator="|"/>
  <xsl:for-each select="'0.0e#', '0.0e0%', '0.0e0e0', '0.0E0', '.e0', '0.0e0.0'">
    <xsl:variable name="p" select="."/>
    <xsl:text>|</xsl:text>
    <xsl:try>
      <xsl:value-of select="format-number(1, $p)"/>
      <xsl:catch errors="*:FODF1310">FODF1310</xsl:catch>
    </xsl:try>
  </xsl:for-each>
</xsl:template>
</xsl:stylesheet>
