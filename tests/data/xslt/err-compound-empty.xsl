<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f">
<!-- the empty sequence is no single map -->
<xsl:function name="f:keys" as="xs:integer">
  <xsl:param name="m" as="map(*)"/>
  <xsl:sequence select="1"/>
</xsl:function>
<xsl:template match="/">
  <out><xsl:value-of select="f:keys(/*/nothing)"/></out>
</xsl:template>
</xsl:stylesheet>
