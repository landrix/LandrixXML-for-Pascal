<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- a function item of another arity does not match a typed function test -->
<xsl:variable name="v" as="function(xs:integer) as item()*" select="concat#2"/>
<xsl:template match="/"><r><xsl:value-of select="$v(1)"/></r></xsl:template>
</xsl:stylesheet>
