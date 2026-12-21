<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:on-non-empty with select and content: XTSE3185 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:on-non-empty select="1">x</xsl:on-non-empty>
      <a/>
    </out>
  </xsl:template>
</xsl:stylesheet>
