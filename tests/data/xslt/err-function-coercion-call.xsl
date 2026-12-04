<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- a coerced function item checks the result type at the call -->
<xsl:variable name="v" as="function(xs:integer) as xs:integer" select="function($x) { string($x) }"/>
<xsl:template match="/"><r><xsl:value-of select="$v(1)"/></r></xsl:template>
</xsl:stylesheet>
