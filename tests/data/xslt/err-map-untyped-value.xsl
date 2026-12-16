<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<!-- no atomization or casting inside a map -->
<xsl:template match="/">
<out><a><xsl:variable name="v" as="map(xs:string, xs:integer)" select="map{'a': xs:untypedAtomic('1')}"/><xsl:value-of select="$v?a"/></a></out>
</xsl:template>
</xsl:stylesheet>
