<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<xsl:variable name="d" as="item()*"><xsl:sequence select="abs#1"/></xsl:variable><xsl:template match="/"><o><xsl:value-of select="function-arity($d)"/></o></xsl:template>
</xsl:stylesheet>
