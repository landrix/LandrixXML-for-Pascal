<?xml version="1.0" encoding="UTF-8"?>
<!-- the axes self and descendant-or-self in patterns, matched against
     nodes without a parent: root(.)//(descendant-or-self::node()) selects
     every such node (XSLT 3.0 5.5.3), an attribute and a namespace node
     too -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:mode name="node" on-no-match="deep-skip"/>
  <xsl:mode name="twice" on-no-match="deep-skip"/>
  <xsl:mode name="self" on-no-match="deep-skip"/>
  <xsl:mode name="below" on-no-match="deep-skip"/>
  <xsl:mode name="rooted" on-no-match="deep-skip"/>
  <xsl:variable name="nodes" as="node()*">
    <xsl:attribute name="a">attribute</xsl:attribute>
    <xsl:namespace name="n">namespace</xsl:namespace>
    <xsl:text>text</xsl:text>
    <xsl:comment>comment</xsl:comment>
    <xsl:processing-instruction name="p">instruction</xsl:processing-instruction>
    <e>element</e>
  </xsl:variable>
  <xsl:template match="descendant-or-self::node()" mode="node"><m><xsl:value-of select="."/></m></xsl:template>
  <xsl:template match="descendant-or-self::node()/descendant-or-self::node()" mode="twice"><m><xsl:value-of select="."/></m></xsl:template>
  <xsl:template match="self::attribute()" mode="self"><m><xsl:value-of select="."/></m></xsl:template>
  <xsl:template match="descendant-or-self::attribute()" mode="below"><m><xsl:value-of select="."/></m></xsl:template>
  <xsl:template match="/descendant-or-self::node()" mode="rooted"><m><xsl:value-of select="."/></m></xsl:template>
  <xsl:template match="/">
    <out>
      <node><xsl:apply-templates select="$nodes" mode="node"/></node>
      <twice><xsl:apply-templates select="$nodes" mode="twice"/></twice>
      <self><xsl:apply-templates select="$nodes" mode="self"/></self>
      <below><xsl:apply-templates select="$nodes" mode="below"/></below>
      <rooted><xsl:apply-templates select="$nodes" mode="rooted"/></rooted>
    </out>
  </xsl:template>
</xsl:stylesheet>
