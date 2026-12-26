<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:g="urn:f" exclude-result-prefixes="#all">
<!-- a decimal format in a namespace: format-number() resolves the prefix with the
     namespaces of the calling expression -->
<xsl:output method="text"/>
<xsl:decimal-format name="f:de" decimal-separator="," grouping-separator="."/>
<xsl:decimal-format name="g:de" NaN="none"/>
<xsl:decimal-format name="de" NaN="other"/>
<xsl:decimal-format name="Q{urn:q}de" decimal-separator="!"/>
<xsl:variable name="picture" select="'#.##0,00'"/>
<xsl:template match="/" xmlns:h="urn:f" xmlns:q="urn:q">
  <xsl:value-of select="format-number(1234.5, $picture, 'f:de'), format-number(1234.5, $picture, 'g:de'),
    format-number(1234.5, $picture, 'h:de'), format-number(1234.5, $picture, 'h:' || 'de'),
    format-number(1234.5, $picture, ' f:de '), format-number(1234.5, $picture, 'Q{urn:f}de'),
    format-number(1234.5, '0!0', 'q:de'), format-number(number('NaN'), '0', 'f:de'),
    format-number(number('NaN'), '0', 'de'), format-number#3(1234.5, $picture, 'h:de'),
    format-number(?, $picture, 'h:de')(1234.5)" separator="|"/>
  <xsl:text>|</xsl:text>
  <xsl:evaluate xpath="'format-number(1234.5, ''#.##0,00'', ''h:de'')'"/>
  <xsl:for-each select="'n:de', 'f:', ':de', 'f:none', 'Q{urn:x}de'">
    <xsl:variable name="n" select="."/>
    <xsl:text>|</xsl:text>
    <xsl:try>
      <xsl:value-of select="format-number(1, '0', $n)"/>
      <xsl:catch errors="*:FODF1280">FODF1280</xsl:catch>
    </xsl:try>
  </xsl:for-each>
</xsl:template>
</xsl:stylesheet>
