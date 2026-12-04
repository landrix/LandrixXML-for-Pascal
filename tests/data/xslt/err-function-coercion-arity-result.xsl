<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
<!-- a function item of another arity as the result of a stylesheet
     function with a function type: XPTY0004, not XTTE0780 -->
<xsl:function name="f:f" as="function(xs:integer) as item()*"><xsl:param name="n"/><xsl:sequence select="(abs#1, concat#2)[$n]"/></xsl:function>
<xsl:template match="/"><r><xsl:value-of select="f:f(2)(1)"/></r></xsl:template>
</xsl:stylesheet>
