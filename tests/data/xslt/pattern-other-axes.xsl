<?xml version="1.0" encoding="UTF-8"?>
<!-- the axes self, descendant and descendant-or-self in patterns: such a
     pattern matches what root(.)//(EE) selects (XSLT 3.0 5.5.3).
     // reaches no attribute or namespace node that has a parent, and
     descendant none that has no parent -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes" indent="yes"/>
  <xsl:variable name="alone" as="node()*">
    <xsl:attribute name="a">attribute</xsl:attribute>
    <xsl:namespace name="n">namespace</xsl:namespace>
    <xsl:text>text</xsl:text>
    <u>element</u>
  </xsl:variable>
  <xsl:variable name="doc">
    <u b="attribute">text</u>
  </xsl:variable>
  <xsl:variable name="below" select="$doc, $doc/u, $doc/u/@b, $doc/u/namespace::xml, $doc/u/text()"/>
  <xsl:template match="self::attribute()" mode="m1">1</xsl:template>
  <xsl:template match="descendant-or-self::attribute()" mode="m2">1</xsl:template>
  <xsl:template match="//self::attribute()" mode="m3">1</xsl:template>
  <xsl:template match="descendant-or-self::node()" mode="m4">1</xsl:template>
  <xsl:template match="//self::node()" mode="m5">1</xsl:template>
  <xsl:template match="u/descendant-or-self::node()" mode="m6">1</xsl:template>
  <xsl:template match="self::node()" mode="m7">1</xsl:template>
  <xsl:template match="descendant::node()" mode="m8">1</xsl:template>
  <xsl:template match="descendant::u" mode="m9">1</xsl:template>
  <xsl:template match="//self::document-node()" mode="m10">1</xsl:template>
  <xsl:template match="." mode="#all" priority="-10"/>
  <!-- one digit per node: 1 matched, 0 not -->
  <xsl:template match="/">
    <out>
      <p match="self::attribute()"><alone><xsl:for-each select="$alone"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m1"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></alone><below><xsl:for-each select="$below"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m1"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></below></p>
      <p match="descendant-or-self::attribute()"><alone><xsl:for-each select="$alone"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m2"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></alone><below><xsl:for-each select="$below"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m2"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></below></p>
      <p match="//self::attribute()"><alone><xsl:for-each select="$alone"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m3"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></alone><below><xsl:for-each select="$below"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m3"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></below></p>
      <p match="descendant-or-self::node()"><alone><xsl:for-each select="$alone"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m4"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></alone><below><xsl:for-each select="$below"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m4"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></below></p>
      <p match="//self::node()"><alone><xsl:for-each select="$alone"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m5"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></alone><below><xsl:for-each select="$below"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m5"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></below></p>
      <p match="u/descendant-or-self::node()"><alone><xsl:for-each select="$alone"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m6"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></alone><below><xsl:for-each select="$below"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m6"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></below></p>
      <p match="self::node()"><alone><xsl:for-each select="$alone"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m7"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></alone><below><xsl:for-each select="$below"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m7"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></below></p>
      <p match="descendant::node()"><alone><xsl:for-each select="$alone"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m8"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></alone><below><xsl:for-each select="$below"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m8"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></below></p>
      <p match="descendant::u"><alone><xsl:for-each select="$alone"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m9"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></alone><below><xsl:for-each select="$below"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m9"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></below></p>
      <p match="//self::document-node()"><alone><xsl:for-each select="$alone"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m10"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></alone><below><xsl:for-each select="$below"><xsl:variable name="r" as="item()*"><xsl:apply-templates select="." mode="m10"/></xsl:variable><xsl:value-of select="count($r)"/></xsl:for-each></below></p>
    </out>
  </xsl:template>
</xsl:stylesheet>
