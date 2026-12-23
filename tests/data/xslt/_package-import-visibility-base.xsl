<?xml version="1.0" encoding="UTF-8"?>
<!-- imported by the library package of case package-import-visibility -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:c="urn:package-import-visibility">
  <xsl:function name="c:f"><xsl:sequence select="'imported'"/></xsl:function>
  <xsl:template name="c:t">imported</xsl:template>
  <xsl:variable name="c:v" select="'imported'"/>
  <xsl:function name="c:hidden" visibility="public"><xsl:sequence select="'imported'"/></xsl:function>
</xsl:stylesheet>
