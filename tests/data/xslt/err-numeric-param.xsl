<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f">
<!-- a string is no xs:numeric (no conversion from xs:string) -->
<xsl:function name="f:half" as="xs:numeric">
  <xsl:param name="n" as="xs:numeric"/>
  <xsl:sequence select="$n div 2"/>
</xsl:function>
<xsl:template match="/">
  <out><xsl:value-of select="f:half(string(/*))"/></out>
</xsl:template>
</xsl:stylesheet>
