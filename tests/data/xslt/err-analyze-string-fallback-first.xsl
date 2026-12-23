<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:fallback comes after xsl:matching-substring: XTSE0010 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out><xsl:analyze-string select="'ab'" regex="a"><xsl:fallback/><xsl:matching-substring>m</xsl:matching-substring></xsl:analyze-string></out>
  </xsl:template>
</xsl:stylesheet>
