<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- build-tree="no" with the xml method: the same serialization -->
<xsl:output method="xml" build-tree="no" item-separator="/" omit-xml-declaration="yes"/>
<xsl:template match="/"><a/><xsl:sequence select="1, 2"/></xsl:template>
</xsl:stylesheet>
