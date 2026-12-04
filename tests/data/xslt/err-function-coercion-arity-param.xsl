<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- a function item of another arity for a template parameter with a
     function type: XPTY0004 of function coercion, not XTTE0590 -->
<xsl:template name="t"><xsl:param name="p" as="function(xs:integer) as item()*"/><r><xsl:value-of select="$p(1)"/></r></xsl:template>
<xsl:template match="/"><xsl:call-template name="t"><xsl:with-param name="p" select="(abs#1, concat#2)[count(current()/*) + 1]"/></xsl:call-template></xsl:template>
</xsl:stylesheet>
