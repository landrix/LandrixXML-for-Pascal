<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<xsl:template match="/"><o><xsl:for-each-group select="1 to 2" group-adjacent="abs#1"><xsl:value-of select="."/></xsl:for-each-group></o></xsl:template>
</xsl:stylesheet>
