<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xsl:evaluate with another child than xsl:with-param and xsl:fallback -->
<xsl:template match="/"><out><xsl:evaluate xpath="'1'"><xsl:sort/></xsl:evaluate></out></xsl:template>
</xsl:stylesheet>
