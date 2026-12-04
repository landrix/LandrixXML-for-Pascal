<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<xsl:key name="k" match="*" use="abs#1"/><xsl:template match="/"><o><xsl:value-of select="count(key('k', 1))"/></o></xsl:template>
</xsl:stylesheet>
