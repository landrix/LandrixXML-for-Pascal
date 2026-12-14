<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema">
  <xsl:template match="/">
    <xsl:variable name="v"><xsl:call-template name="t"/></xsl:variable>
    <out><xsl:value-of select="count($v)"/></out>
  </xsl:template>
  <xsl:template name="t" as="map(xs:string, xs:string)">
    <xsl:sequence select="map{'a': 1}"/>
  </xsl:template>
</xsl:stylesheet>
