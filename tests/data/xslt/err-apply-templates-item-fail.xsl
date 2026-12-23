<?xml version="1.0" encoding="UTF-8"?>
<!-- on-no-match="fail" with an atomic value: XTDE0555 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:mode name="m" on-no-match="fail"/>
  <xsl:template match="/"><out><xsl:apply-templates select="1" mode="m"/></out></xsl:template>
</xsl:stylesheet>
