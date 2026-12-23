<?xml version="1.0" encoding="UTF-8"?>
<!-- one name in xsl:strip-space and xsl:preserve-space of the same import
     precedence: XTSE0270 in XSLT 3.0, also with version 2.0 -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:strip-space elements="a b"/>
  <xsl:preserve-space elements="b"/>
  <xsl:template match="/"><xsl:copy-of select="."/></xsl:template>
</xsl:stylesheet>
