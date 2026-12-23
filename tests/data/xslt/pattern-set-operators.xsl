<?xml version="1.0" encoding="UTF-8"?>
<!-- patterns with union, intersect and except (XSLT 3.0 5.5), also in
     parentheses, with predicates and as a step, in a document and in a
     tree without document node; their default priorities: "union" splits,
     of intersect and except the first operand counts, the parentheses
     around a whole pattern do not count; comments in patterns; root() -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:mode on-no-match="shallow-copy"/>
  <xsl:mode name="p" on-no-match="deep-skip"/>
  <xsl:variable name="tree" as="element()">
    <r><a n="1"/><b n="2"><a n="3" m="x"/></b><c n="4"><union/></c></r>
  </xsl:variable>
  <xsl:variable name="threes" select="//a"/>
  <xsl:template match="/">
    <out>
      <doc><xsl:apply-templates select="doc/*"/></doc>
      <tree><xsl:apply-templates select="$tree"/></tree>
      <prio><xsl:apply-templates select="doc/r/*, doc/r/b/@*, $tree" mode="p"/></prio>
    </out>
  </xsl:template>
  <xsl:template match="descendant::a except /*/*/child::a" priority="20"><deep><xsl:next-match/></deep></xsl:template>
  <xsl:template match="(a | b) except /doc/r/b" priority="5"><ab n="{@n}"><xsl:apply-templates/></ab></xsl:template>
  <xsl:template match="b/(descendant::a except child::c)" priority="6"><ba><xsl:next-match/></ba></xsl:template>
  <xsl:template match="* intersect c" priority="4"><star-c><xsl:apply-templates select="@*, node()"/></star-c></xsl:template>
  <xsl:template match="@* except @m except @xml:id"><xsl:attribute name="{local-name()}" select="concat('_', .)"/></xsl:template>
  <xsl:template match="c/(child::union|descendant::none)"><u/></xsl:template>
  <xsl:template match="$threes except doc/r/a" priority="3"><var/></xsl:template>
  <xsl:template match="a union c" mode="p"><a-or-c/></xsl:template>
  <xsl:template match="(*)" mode="p"><any n="{name()}"/></xsl:template>
  <xsl:template match="a except zz" mode="p"><a-not-zz><xsl:next-match/></a-not-zz></xsl:template>
  <xsl:template match="(: 1 :) b (: 2 :)" mode="p"><b><xsl:next-match/></b></xsl:template>
  <xsl:template match="@n (:x:) except @m" mode="p"><at><xsl:next-match/></at></xsl:template>
  <xsl:template match="@*" mode="p"><any-at/></xsl:template>
  <xsl:template match="root()[self::r]" mode="p" priority="9"><root><xsl:next-match/></root></xsl:template>
</xsl:stylesheet>
