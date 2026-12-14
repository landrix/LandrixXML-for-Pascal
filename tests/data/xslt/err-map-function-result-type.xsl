<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f">
  <xsl:function name="f:m" as="map(xs:string, xs:integer)">
    <xsl:sequence select="map{'a': 'x'}"/>
  </xsl:function>
  <xsl:template match="/">
    <out><xsl:value-of select="f:m()?a"/></out>
  </xsl:template>
</xsl:stylesheet>
