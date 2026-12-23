<?xml version="1.0" encoding="UTF-8"?>
<!-- XTSE1290: the importing declaration overrides only one of the two conflicts -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:import href="_decimal-format-conflict.xsl"/>
  <xsl:decimal-format name="q" decimal-separator=","/>
  <xsl:template match="/">
    <out><xsl:value-of select="format-number(1234.5, '#.##0,00', 'q')"/></out>
  </xsl:template>
</xsl:stylesheet>
