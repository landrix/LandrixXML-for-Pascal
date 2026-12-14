<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema">
  <xsl:template match="/">
    <out><xsl:call-template name="t"><xsl:with-param name="q" select="[1]"/></xsl:call-template></out>
  </xsl:template>
  <xsl:template name="t">
    <xsl:param name="q" as="array(xs:string)"/>
    <xsl:value-of select="$q(1)"/>
  </xsl:template>
</xsl:stylesheet>
