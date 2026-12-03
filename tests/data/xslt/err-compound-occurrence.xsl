<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- the occurrence indicator after "as item()" belongs to the result
     type: the variable needs exactly one function -->
<xsl:template match="/">
  <xsl:variable name="v" as="function(xs:string) as item()*" select="()"/>
  <out><xsl:value-of select="count($v)"/></out>
</xsl:template>
</xsl:stylesheet>
