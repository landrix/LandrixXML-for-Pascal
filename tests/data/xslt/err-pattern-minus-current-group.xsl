<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a call of current-group() after a unary minus: XTSE1060 -->
<xsl:template match="a[-current-group()]"><x/></xsl:template>
</xsl:stylesheet>
