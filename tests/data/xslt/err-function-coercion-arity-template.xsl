<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- a function item of another arity as the result of a template with a
     function type: XPTY0004, not XTTE0505 -->
<xsl:template name="t" as="function(xs:integer) as item()*"><xsl:sequence select="(abs#1, concat#2)[count(current()/*) + 1]"/></xsl:template>
<xsl:template match="/"><xsl:variable name="v" as="item()*"><xsl:call-template name="t"/></xsl:variable><r><xsl:value-of select="$v(1)"/></r></xsl:template>
</xsl:stylesheet>
