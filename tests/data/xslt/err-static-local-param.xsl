<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- static="yes" on a local parameter: XTSE0090 -->
<xsl:template match="/"><xsl:param name="p" static="yes" select="1"/><r p="{$p}"/></xsl:template>
</xsl:stylesheet>
