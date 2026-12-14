<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema">
  <xsl:template match="/">
    <xsl:variable name="v" as="map(xs:string, xs:double)" select="map{'a': 1}"/>
    <out><xsl:value-of select="$v?a"/></out>
  </xsl:template>
</xsl:stylesheet>
