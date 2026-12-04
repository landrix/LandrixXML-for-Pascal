<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<xsl:variable name="f" as="function(xs:string) as xs:string" select="abs#1"/><xsl:template match="/"><o><xsl:value-of select="$f('a')"/></o></xsl:template>
</xsl:stylesheet>
