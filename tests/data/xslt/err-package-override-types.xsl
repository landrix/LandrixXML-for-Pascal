<!-- element(d) in a package with an xpath-default-namespace is another
     type than element(d) here -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f">
<xsl:use-package name="urn:override-types">
  <xsl:override>
    <xsl:function name="f:element"><xsl:param name="e" as="element(d)"/><xsl:sequence select="'override'"/></xsl:function>
  </xsl:override>
</xsl:use-package>
<xsl:template match="/"><o/></xsl:template>
</xsl:stylesheet>
