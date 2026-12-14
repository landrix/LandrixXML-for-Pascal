<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema">
  <xsl:variable name="g" as="function(xs:string) as xs:integer" select="map{'a': 7}"/>
  <xsl:template match="/">
    <out><xsl:value-of select="$g('b')"/></out>
  </xsl:template>
</xsl:stylesheet>
