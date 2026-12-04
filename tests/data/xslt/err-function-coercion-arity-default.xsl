<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- a function item of another arity as the select default of a template
     parameter with a function type: XPTY0004, not XTTE0600 -->
<xsl:template name="t"><xsl:param name="p" as="function(xs:integer) as item()*" select="(abs#1, concat#2)[count(current()/*) + 1]"/><r><xsl:value-of select="$p(1)"/></r></xsl:template>
<xsl:template match="/"><xsl:call-template name="t"/></xsl:template>
</xsl:stylesheet>
