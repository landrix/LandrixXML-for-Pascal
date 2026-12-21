<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:apply-templates with a mode no xsl:mode declares: XTSE3085 -->
<xsl:package version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:mode/>
  <xsl:template match="/"><out><xsl:apply-templates select="*" mode="m"/></out></xsl:template>
</xsl:package>
