<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<xsl:template match="doc"><xsl:param name="m" as="map(xs:string, xs:integer)" tunnel="yes"/><a><xsl:value-of select="$m?a"/></a></xsl:template>
<xsl:template match="/">
<out><xsl:apply-templates select="doc"><xsl:with-param name="m" select="map{'a': 'b'}" tunnel="yes"/></xsl:apply-templates></out>
</xsl:template>
</xsl:stylesheet>
