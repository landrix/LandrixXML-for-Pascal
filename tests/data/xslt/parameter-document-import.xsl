<!-- parameter-document of two xsl:output: the document of the highest
     import precedence only (not the item separator of the imported one) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<xsl:import href="_parameter-document-imported.xsl"/>
<xsl:output parameter-document="_parameter-document-cdata.xml"/>
<xsl:template match="/"><o><b>x</b><xsl:sequence select="1, 2"/></o></xsl:template>
</xsl:stylesheet>
