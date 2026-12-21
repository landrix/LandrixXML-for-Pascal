<?xml version="1.0" encoding="UTF-8"?>
<!-- declared-modes="no": modes need no xsl:mode -->
<xsl:package version="3.0" declared-modes="no" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out><xsl:apply-templates select="*" mode="m"/></out>
  </xsl:template>
  <xsl:template match="*" mode="m"><m/></xsl:template>
</xsl:package>
