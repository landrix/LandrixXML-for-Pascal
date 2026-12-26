<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a byte Windows-1252 does not define -->
<xsl:template match="/"><o><xsl:value-of select="unparsed-text('_text-cp1252-bad.txt', 'windows-1252')"/></o></xsl:template>
</xsl:stylesheet>
