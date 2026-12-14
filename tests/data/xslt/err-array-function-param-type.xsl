<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f">
  <xsl:function name="f:a" as="item()*">
    <xsl:param name="a" as="array(xs:integer)"/>
    <xsl:sequence select="$a(1)"/>
  </xsl:function>
  <xsl:template match="/">
    <out><xsl:value-of select="f:a(['x'])"/></out>
  </xsl:template>
</xsl:stylesheet>
