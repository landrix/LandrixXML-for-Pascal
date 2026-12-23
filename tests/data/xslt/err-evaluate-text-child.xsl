<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xsl:evaluate with a text node child -->
<xsl:template match="/"><out><xsl:evaluate xpath="'1'">text</xsl:evaluate></out></xsl:template>
</xsl:stylesheet>
