<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<xsl:template match="/">
<out><a><xsl:for-each select="3, 1, 2"><xsl:sort select="map{1: .}"/><xsl:value-of select="."/></xsl:for-each></a></out>
</xsl:template>
</xsl:stylesheet>
