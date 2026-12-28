<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- an existing namespace node against an xsl:namespace of the same prefix -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/"><o><xsl:namespace name="q" select="'urn:other'"/><xsl:sequence select="/*/*/namespace::q"/></o></xsl:template>
</xsl:stylesheet>
