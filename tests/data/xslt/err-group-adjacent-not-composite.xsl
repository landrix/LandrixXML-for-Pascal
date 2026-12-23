<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- group-adjacent with two values and composite="no": XTTE1100 -->
<xsl:template match="/"><out><xsl:for-each-group select="1 to 3" group-adjacent=". mod 2, 'x'" composite="no"><g/></xsl:for-each-group></out></xsl:template>
</xsl:stylesheet>
