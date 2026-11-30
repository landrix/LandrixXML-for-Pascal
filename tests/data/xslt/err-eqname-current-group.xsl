<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- current-group() in a pattern, its function namespace written as an EQName: XTSE1060 -->
<xsl:template match="a[Q{http://www.w3.org/2005/xpath-functions}current-group()]"><x/></xsl:template>
</xsl:stylesheet>
