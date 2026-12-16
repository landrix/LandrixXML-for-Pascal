<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<xsl:key name="k" match="*" use="map{}"/>
<xsl:template match="/">
<out><a><xsl:value-of select="count(key('k', 'x'))"/></a></out>
</xsl:template>
</xsl:stylesheet>
