<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xsl:evaluate with an unknown attribute -->
<xsl:template match="/"><out><xsl:evaluate xpath="'1'" select="1"/></out></xsl:template>
</xsl:stylesheet>
