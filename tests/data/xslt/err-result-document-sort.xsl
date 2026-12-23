<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:sort is a temporary output state in XSLT 3.0 too: XTDE1480 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out><xsl:for-each select="1 to 2"><xsl:sort><xsl:value-of select="."/><xsl:result-document href="nested-sort{.}.xml"><a/></xsl:result-document></xsl:sort><i><xsl:value-of select="."/></i></xsl:for-each></out>
  </xsl:template>
</xsl:stylesheet>
