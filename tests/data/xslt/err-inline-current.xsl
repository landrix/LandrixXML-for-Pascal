<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- current() in the body of an inline function: no current item -->
<xsl:template match="/"><o><xsl:for-each select="*"><xsl:value-of select="function() { name(current()) }()"/></xsl:for-each></o></xsl:template>
</xsl:stylesheet>
