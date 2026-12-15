<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xml-to-json on a document that is not in the XML representation of
     JSON: FOJS0006 -->
<xsl:template match="/">
<xsl:value-of select="xml-to-json(/)"/>
</xsl:template>
</xsl:stylesheet>
