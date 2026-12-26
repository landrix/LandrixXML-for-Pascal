<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f">
  <xsl:use-package name="urn:lib">
    <xsl:override visibility="public">
      <xsl:function name="f:c" visibility="public"><xsl:sequence select="2"/></xsl:function>
    </xsl:override>
  </xsl:use-package>
  <xsl:template match="/"><o><xsl:value-of select="f:c()"/></o></xsl:template>
</xsl:stylesheet>
