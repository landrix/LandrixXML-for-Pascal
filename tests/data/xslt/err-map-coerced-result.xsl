<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<xsl:function name="f:g"><xsl:param name="m" as="function(xs:string) as xs:integer"/><xsl:sequence select="$m('a')"/></xsl:function>
<xsl:template match="/">
<out><a><xsl:value-of select="f:g(map{'a': 'x'})"/></a></out>
</xsl:template>
</xsl:stylesheet>
