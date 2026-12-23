<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- start-at is a list of integers: XTDE0030 for a computed value that is none -->
<xsl:param name="first" select="'one'"/>
<xsl:template match="/"><out><xsl:number value="1" start-at="{$first}"/></out></xsl:template>
</xsl:stylesheet>
