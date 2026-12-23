<?xml version="1.0" encoding="UTF-8"?>
<!-- the attributes of two declarations of one format together -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:decimal-format name="q" decimal-separator=","/>
  <xsl:decimal-format name="q" grouping-separator="."/>
  <xsl:template match="/">
    <out><xsl:value-of select="format-number(1234.5, '#.##0,00', 'q')"/></out>
  </xsl:template>
</xsl:stylesheet>
