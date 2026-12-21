<?xml version="1.0" encoding="UTF-8"?>
<!-- the default-mode of xsl:package, declared -->
<xsl:package version="3.0" default-mode="m" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:mode name="m"/>
  <xsl:template match="/"><out><xsl:apply-templates select="*"/></out></xsl:template>
  <xsl:template match="doc"><d/></xsl:template>
</xsl:package>
