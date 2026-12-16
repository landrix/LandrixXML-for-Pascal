<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xsl:copy with select has no current template rule -->
<xsl:template match="/"><out><xsl:copy select="/*"><xsl:next-match/></xsl:copy></out></xsl:template>
<xsl:template match="node()" priority="-5">NM</xsl:template>
</xsl:stylesheet>
