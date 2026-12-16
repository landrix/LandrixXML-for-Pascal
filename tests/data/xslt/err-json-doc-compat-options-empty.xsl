<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- XPath 1.0 compatibility mode: no options are no map -->
<xsl:template match="/"><out><xsl:value-of select="count(json-doc((), ()))"/></out></xsl:template>
</xsl:stylesheet>
