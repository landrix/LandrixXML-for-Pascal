<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xsl:evaluate with two xsl:with-param children of one name -->
<xsl:template match="/"><out><xsl:evaluate xpath="'1'"><xsl:with-param name="a" select="1"/><xsl:with-param name="a" select="2"/></xsl:evaluate></out></xsl:template>
</xsl:stylesheet>
