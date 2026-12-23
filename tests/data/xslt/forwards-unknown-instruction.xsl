<?xml version="1.0" encoding="UTF-8"?>
<!-- forwards compatible processing (a version above 3.0): an instruction
     XSLT 3.0 does not know runs its xsl:fallback -->
<xsl:stylesheet version="4.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out><xsl:array select="1"><xsl:fallback>array</xsl:fallback></xsl:array>
    <xsl:call-function><xsl:fallback>call-function</xsl:fallback></xsl:call-function></out>
  </xsl:template>
</xsl:stylesheet>
