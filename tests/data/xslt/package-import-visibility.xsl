<?xml version="1.0" encoding="UTF-8"?>
<!-- the visibility of a component is that of its declaration with the
     highest import precedence in the used package -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:c="urn:package-import-visibility" exclude-result-prefixes="c">
  <xsl:use-package name="urn:package-import-visibility"/>
  <xsl:template match="/">
    <out xsl:use-attribute-sets="c:a" f="{c:f()}" v="{$c:v}" hidden="{function-available('c:hidden', 0)}">
      <xsl:call-template name="c:t"/>
    </out>
  </xsl:template>
</xsl:stylesheet>
