<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- the override of a variable replaces it in the used package's own
     references too (XSLT 3.0 section 3.5.3.5); Saxon keeps the value of
     the package there when the variable is public through xsl:expose
     and its value is a constant (Saxon difference:
     override-exposed-variable) -->
<xsl:use-package name="urn:landrix:test:override-exposed">
  <xsl:override>
    <xsl:variable name="label" as="xs:string" select="'top-label'"/>
  </xsl:override>
</xsl:use-package>
<xsl:template match="/"><o><xsl:call-template name="head"/></o></xsl:template>
</xsl:stylesheet>
