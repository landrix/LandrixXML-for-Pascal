<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:on-empty followed by a literal result element: XTSE0010 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:on-empty select="1"/>
      <after/>
    </out>
  </xsl:template>
</xsl:stylesheet>
