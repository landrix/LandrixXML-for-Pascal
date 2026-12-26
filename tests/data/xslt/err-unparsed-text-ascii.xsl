<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a byte above 7F in US-ASCII -->
<xsl:template match="/"><o><xsl:value-of select="unparsed-text('_text-cp1252.txt', 'us-ascii')"/></o></xsl:template>
</xsl:stylesheet>
