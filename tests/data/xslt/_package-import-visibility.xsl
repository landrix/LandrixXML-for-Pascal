<?xml version="1.0" encoding="UTF-8"?>
<!-- the library package of case package-import-visibility: it replaces the
     imported private components by public ones, and a public one by a
     private one -->
<xsl:package name="urn:package-import-visibility" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:c="urn:package-import-visibility">
  <xsl:import href="_package-import-visibility-base.xsl"/>
  <xsl:function name="c:f" visibility="public"><xsl:sequence select="'package'"/></xsl:function>
  <xsl:template name="c:t" visibility="public">package</xsl:template>
  <xsl:variable name="c:v" select="'package'" visibility="public"/>
  <xsl:attribute-set name="c:a" visibility="public"><xsl:attribute name="p">package</xsl:attribute></xsl:attribute-set>
  <xsl:function name="c:hidden"><xsl:sequence select="'package'"/></xsl:function>
</xsl:package>
