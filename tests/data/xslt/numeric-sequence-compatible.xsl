<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f">
<!-- XPath 1.0 compatibility mode: a parameter for several items keeps them -->
<xsl:output method="text"/>
<xsl:function name="f:n"><xsl:param name="a" as="xs:numeric*"/><xsl:sequence select="count($a)"/></xsl:function>
<xsl:function name="f:d"><xsl:param name="a" as="xs:double*"/><xsl:sequence select="count($a)"/></xsl:function>
<xsl:template match="/"><xsl:value-of select="concat(f:n((1, 2)), ' ', f:d((1, 2)))"/></xsl:template>
</xsl:stylesheet>
