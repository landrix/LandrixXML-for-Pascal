<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:number of the same instruction for many nodes in several
     orders: forward, backward, mixed names and kinds, attributes, with
     and without count, the levels single, multiple and any -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="text"/>
  <xsl:template name="all">
    <xsl:param name="nodes"/>
    <xsl:for-each select="$nodes">
      <xsl:number/><xsl:text> </xsl:text>
      <xsl:number count="a | x"/><xsl:text> </xsl:text>
      <xsl:number count="*"/><xsl:text> </xsl:text>
      <xsl:number level="multiple"/><xsl:text> </xsl:text>
      <xsl:number level="multiple" count="a | b | x | y"/><xsl:text> </xsl:text>
      <xsl:number level="any"/><xsl:text> </xsl:text>
      <xsl:number level="any" count="a | x"/><xsl:text> </xsl:text>
      <xsl:number level="any" count="x" from="b"/><xsl:text> </xsl:text>
      <xsl:number count="node()"/><xsl:text>;</xsl:text>
    </xsl:for-each>
    <xsl:text>&#10;</xsl:text>
  </xsl:template>
  <xsl:template match="/">
    <xsl:call-template name="all"><xsl:with-param name="nodes" select="//node()"/></xsl:call-template>
    <xsl:call-template name="all"><xsl:with-param name="nodes" select="reverse(//node())"/></xsl:call-template>
    <xsl:call-template name="all"><xsl:with-param name="nodes" select="//x, //a, //@k, //b, //a, //comment(), //y, //x"/></xsl:call-template>
    <xsl:call-template name="all"><xsl:with-param name="nodes" select="//a[3], //a[1], //a[5], //a[2], //x[4], //x[2], //@k, //a[4]"/></xsl:call-template>
    <xsl:variable name="t"><r><a/><a/><b/><a/></r></xsl:variable>
    <xsl:call-template name="all"><xsl:with-param name="nodes" select="//a[2], $t//a[1], //a[3], $t//a[3], $t//b, //b[2]"/></xsl:call-template>
  </xsl:template>
</xsl:stylesheet>
