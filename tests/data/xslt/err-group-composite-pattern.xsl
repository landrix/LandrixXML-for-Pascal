<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- composite with group-starting-with: XTSE1090 (composite="no" is accepted) -->
<xsl:template match="/"><out><xsl:for-each-group select="*" group-starting-with="a" composite="yes">x</xsl:for-each-group></out></xsl:template>
</xsl:stylesheet>
