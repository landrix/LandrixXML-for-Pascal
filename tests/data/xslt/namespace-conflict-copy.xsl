<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a copied namespace node against a declaration of the literal result element -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/"><o xmlns:q="urn:other"><xsl:copy-of select="/*/*/namespace::q"/></o></xsl:template>
</xsl:stylesheet>
