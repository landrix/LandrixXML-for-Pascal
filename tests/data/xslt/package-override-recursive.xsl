<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="#all">
<!-- the recursive call in the overridden function goes to the override
     (XSLT 3.0 section 3.5.3.5); in Saxon the original calls itself (Saxon
     difference: override-recursive-function) -->
<xsl:use-package name="urn:landrix:test:override-recursive">
  <xsl:override>
    <xsl:function name="f:fac" as="xs:integer" visibility="public">
      <xsl:param name="n" as="xs:integer"/>
      <xsl:sequence select="1000 + xsl:original($n)"/>
    </xsl:function>
  </xsl:override>
</xsl:use-package>
<xsl:template match="/"><o><xsl:value-of select="f:fac(2)"/></o></xsl:template>
</xsl:stylesheet>
