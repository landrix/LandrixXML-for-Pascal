<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<xsl:template name="t" as="map(*)"><xsl:sequence select="['a']"/></xsl:template>
<xsl:template match="/">
<out><xsl:variable name="v" as="item()*"><xsl:call-template name="t"/></xsl:variable><a><xsl:value-of select="count($v)"/></a></out>
</xsl:template>
</xsl:stylesheet>
