<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- XPath 1.0 compatibility mode: the options of json-doc must be a map,
     also when the URI is empty -->
<xsl:template match="/"><out><xsl:value-of select="count(json-doc((), 42))"/></out></xsl:template>
</xsl:stylesheet>
