<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f">
<!-- a node is no array -->
<xsl:function name="f:size" as="xs:integer">
  <xsl:param name="a" as="array(*)"/>
  <xsl:sequence select="1"/>
</xsl:function>
<xsl:template match="/">
  <out><xsl:value-of select="f:size(/*)"/></out>
</xsl:template>
</xsl:stylesheet>
