<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- two function items of another arity for a variable of one: the
     number of items fails first (XTTE0570), not function coercion -->
<xsl:template match="/"><xsl:variable name="v" as="function(xs:integer) as item()*" select="(concat#2, concat#2)"/><r><xsl:value-of select="$v(1)"/></r></xsl:template>
</xsl:stylesheet>
