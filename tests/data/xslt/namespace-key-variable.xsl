<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- key() with a variable as the pattern: document order -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:variable name="v" select="//namespace::p, //@*"/><xsl:key name="k" match="$v" use="1"/>
<xsl:template match="/"><o><xsl:value-of select="key('k', 1)/name()"/></o></xsl:template>
</xsl:stylesheet>
