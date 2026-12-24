<?xml version="1.0" encoding="UTF-8"?>
<!-- A predicate that fails for one sibling (the cast of n="x"), then one
     that uses the position: the items before the failing one are matched
     by their position, none where the predicate needs last() -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:output method="text"/>
  <xsl:template match="/">
    <xsl:apply-templates select="list/item" mode="m1"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="list/item" mode="m2"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="list/item" mode="m3"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="list/item" mode="m4"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="list/item" mode="m5"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="list/item" mode="m6"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="list/item" mode="m7"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="list/item" mode="m8"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="list/item" mode="m9"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="list/item" mode="m10"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="list/item" mode="m11"/>
    <xsl:text>&#10;</xsl:text>
  </xsl:template>
  <xsl:template mode="m1" match="item[xs:integer(@n) &gt; 0][position() mod 2 = 0]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m1" match="item" priority="-1"/>
  <xsl:template mode="m2" match="item[xs:integer(@n) &gt; 0][position() &gt; 1]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m2" match="item" priority="-1"/>
  <xsl:template mode="m3" match="item[xs:integer(@n) &gt; 0][position() = last()]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m3" match="item" priority="-1"/>
  <xsl:template mode="m4" match="item[xs:integer(@n) &gt; 0][last()]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m4" match="item" priority="-1"/>
  <xsl:template mode="m5" match="item[xs:integer(@n) &gt; 0][position() &lt; last()]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m5" match="item" priority="-1"/>
  <xsl:template mode="m6" match="item[xs:integer(@n) &gt; 0][3]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m6" match="item" priority="-1"/>
  <xsl:template mode="m7" match="item[xs:integer(@n) &gt; 0][position() = 9]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m7" match="item" priority="-1"/>
  <xsl:template mode="m8" match="item[xs:integer(@n) &gt; 0][position() &gt; 7]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m8" match="item" priority="-1"/>
  <xsl:template mode="m9" match="item[xs:integer(@n) &gt; 0][last() &gt; 2]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m9" match="item" priority="-1"/>
  <xsl:template mode="m10" match="item[xs:integer(@n) &gt; 0][position() = (2, 8)]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m10" match="item" priority="-1"/>
  <!-- the same through the descendant axis -->
  <xsl:template mode="m11" match="/list/descendant::item[xs:integer(@n) &gt; 0][position() mod 2 = 0]">[<xsl:value-of select="@n"/>]</xsl:template>
  <xsl:template mode="m11" match="item" priority="-1"/>
</xsl:stylesheet>
