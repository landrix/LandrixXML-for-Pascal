<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<xsl:template match="/"><xsl:variable name="s" as="item()*"><xsl:perform-sort select="(abs#1, abs#1)"><xsl:sort select="."/></xsl:perform-sort></xsl:variable><o><xsl:value-of select="count($s)"/></o></xsl:template>
</xsl:stylesheet>
