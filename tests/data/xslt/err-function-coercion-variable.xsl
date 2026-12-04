<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- an atomic value for a variable with a function type: XTTE0570 -->
<xsl:template match="/"><xsl:variable name="v" as="function(xs:integer) as item()*" select="1"/><r><xsl:value-of select="$v(1)"/></r></xsl:template>
</xsl:stylesheet>
