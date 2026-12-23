<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:result-document without href inside xsl:attribute while the
     principal result is written: XTDE1490 (no temporary output state) -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out><xsl:attribute name="x">1<xsl:result-document><a/></xsl:result-document></xsl:attribute></out>
  </xsl:template>
</xsl:stylesheet>
