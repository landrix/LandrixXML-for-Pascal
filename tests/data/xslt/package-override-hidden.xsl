<!-- an override replaces the component the used package passed on, not
     another one of the same name in another package that one uses and
     accepts as hidden (XSLT 3.0 3.5.3.5); Saxon replaces both (b="B-over") -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f" exclude-result-prefixes="#all">
<xsl:use-package name="urn:scope-outer">
  <xsl:override>
    <xsl:template name="f:t">over</xsl:template>
  </xsl:override>
</xsl:use-package>
<xsl:template match="/"><o a="{f:a()}" b="{f:b()}"/></xsl:template>
</xsl:stylesheet>
