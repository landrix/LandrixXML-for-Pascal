<xsl:package name="urn:scope" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f">
<xsl:use-package name="urn:scope-a"><xsl:accept component="*" names="*" visibility="public"/></xsl:use-package>
<xsl:use-package name="urn:scope-b">
  <xsl:accept component="function" names="*" visibility="public"/>
  <xsl:accept component="template" names="f:t" visibility="hidden"/>
</xsl:use-package>
</xsl:package>
