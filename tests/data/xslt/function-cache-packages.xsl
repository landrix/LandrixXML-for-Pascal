<?xml version="1.0" encoding="UTF-8"?>
<!-- functions with cache="yes" of one name in two packages, and an
     override and its xsl:original, do not share their results -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:c="urn:function-cache-packages" exclude-result-prefixes="c">
  <xsl:use-package name="urn:function-cache-packages">
    <xsl:override>
      <xsl:function name="c:o" visibility="public" cache="yes">
        <xsl:param name="x"/>
        <xsl:sequence select="'override of ' || xsl:original($x)"/>
      </xsl:function>
    </xsl:override>
  </xsl:use-package>
  <xsl:function name="c:f" cache="yes"><xsl:param name="x"/><xsl:sequence select="'main ' || $x"/></xsl:function>
  <xsl:template match="/">
    <out a="{c:f(1)}" b="{c:call(1)}" c="{c:f(1)}" d="{c:call(1)}" e="{c:o(1)}" f="{c:o(1)}"/>
  </xsl:template>
</xsl:stylesheet>
