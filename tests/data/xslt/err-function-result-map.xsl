<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:f="urn:f">
<!-- the result of a typed function: FOTY0013 for a map inside an array -->
<xsl:function name="f:f" as="xs:string"><xsl:param name="x"/><xsl:sequence select="[$x]"/></xsl:function>
<xsl:template match="/"><out><xsl:value-of select="f:f(map{})"/></out></xsl:template>
</xsl:stylesheet>
