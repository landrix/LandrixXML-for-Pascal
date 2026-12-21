<?xml version="1.0" encoding="UTF-8"?>
<!-- two xsl:global-context-item declarations in one module: XTSE3087 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:global-context-item use="optional"/>
  <xsl:global-context-item use="optional"/>
  <xsl:template match="/">
    <out/>
  </xsl:template>
</xsl:stylesheet>
