<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xsl:copy select in a 2.0 stylesheet, as Saxon runs it -->
<xsl:template match="/"><out><xsl:copy select="/*"/><xsl:copy select="2"/></out></xsl:template>
</xsl:stylesheet>
