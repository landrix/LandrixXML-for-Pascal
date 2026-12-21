<?xml version="1.0" encoding="UTF-8"?>
<!-- an xsl:package as the principal module: components are private
     by default (callable within the package), xsl:expose, declared modes -->
<xsl:package name="urn:landrix:package" package-version=" 1.0.2-beta " version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:f="urn:f" exclude-result-prefixes="f">
  <xsl:mode/>
  <xsl:mode name="m" visibility="public"/>
  <xsl:variable name="v" select="'v'"/>
  <xsl:param name="p" select="'p'"/>
  <xsl:function name="f:f"><xsl:param name="x"/><xsl:sequence select="$x * 2"/></xsl:function>
  <xsl:attribute-set name="as"><xsl:attribute name="a">1</xsl:attribute></xsl:attribute-set>
  <xsl:template name="t">t</xsl:template>
  <xsl:template name="u" visibility="final">u</xsl:template>
  <xsl:template match="/">
    <out xsl:use-attribute-sets="as">
      <xsl:value-of select="$v, $p, f:f(21)"/>
      <xsl:call-template name="t"/>
      <xsl:call-template name="u"/>
      <xsl:apply-templates select="*" mode="m"/>
    </out>
  </xsl:template>
  <xsl:template match="*" mode="m"><m/></xsl:template>
  <xsl:expose component="template" names="t" visibility="public"/>
  <xsl:expose component="function" names="f:f#1 f:*" visibility="final"/>
  <xsl:expose component="*" names="*" visibility="public"/>
</xsl:package>
