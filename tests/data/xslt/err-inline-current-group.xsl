<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- current-group() in the body of an inline function: no current group -->
<xsl:template match="/"><o><xsl:for-each-group select="(1, 2, 3)" group-by=". mod 2"><g><xsl:value-of select="function() { count(current-group()) }()"/></g></xsl:for-each-group></o></xsl:template>
</xsl:stylesheet>
