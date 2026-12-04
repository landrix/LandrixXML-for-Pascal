<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<xsl:template match="/"><o><xsl:for-each select="(3, 1, 2)"><xsl:sort select="function() { . }"/><xsl:value-of select="."/></xsl:for-each></o></xsl:template>
</xsl:stylesheet>
