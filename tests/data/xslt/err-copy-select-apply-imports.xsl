<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xsl:copy with select has no current template rule -->
<xsl:import href="_copy-select-imported.xsl"/>
<xsl:template match="/"><out><xsl:copy select="/*"><xsl:apply-imports/></xsl:copy></out></xsl:template>
</xsl:stylesheet>
