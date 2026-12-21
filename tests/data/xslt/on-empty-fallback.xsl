<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:on-empty may be followed by xsl:fallback only (not run); a
     comment and white space between them -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:sequence select="()"/>
      <xsl:on-empty select="'empty'"/>
      <!-- a comment -->
      <xsl:fallback>fallback</xsl:fallback>
    </out>
  </xsl:template>
</xsl:stylesheet>
