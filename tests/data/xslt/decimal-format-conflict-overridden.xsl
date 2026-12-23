<?xml version="1.0" encoding="UTF-8"?>
<!-- a conflict of two imported declarations that a declaration of higher import precedence overrides -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:import href="_decimal-format-conflict.xsl"/>
  <xsl:decimal-format name="q" decimal-separator="," grouping-separator="."/>
  <xsl:template match="/">
    <out><xsl:value-of select="format-number(1234.5, '#.##0,00', 'q')"/></out>
  </xsl:template>
</xsl:stylesheet>
