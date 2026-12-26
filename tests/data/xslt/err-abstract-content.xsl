<xsl:package name="urn:p" package-version="1.0" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f"
  declared-modes="no" exclude-result-prefixes="#all">
  <xsl:function name="f:c" visibility="abstract">
    <xsl:param name="p"/>
    <xsl:sequence select="$p"/>
  </xsl:function>
  <xsl:template match="/"><o/></xsl:template>
</xsl:package>
