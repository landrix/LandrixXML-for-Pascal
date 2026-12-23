<?xml version="1.0" encoding="UTF-8"?>
<!-- the default priority with an explicit axis is that of the name or
     kind test; a position in a filter counts among all nodes of the set -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:variable name="tree" as="element()"><r><a/></r></xsl:variable>
  <xsl:template match="/"><out><xsl:apply-templates select="r/*"/><xsl:apply-templates select="r/*, $tree" mode="p"/></out></xsl:template>
  <xsl:template match="a"><a/></xsl:template>
  <xsl:template match="self::*"><any/></xsl:template>
  <xsl:template match="b"><b/></xsl:template>
  <xsl:template match="descendant::*"><any2/></xsl:template>
  <xsl:template match="c"><c/></xsl:template>
  <xsl:template match="descendant-or-self::*"><any3/></xsl:template>
  <xsl:template match="(* except a)[1]" mode="p"><first/></xsl:template>
  <xsl:template match="(* except a)[last()]" mode="p" priority="2"><last/></xsl:template>
  <xsl:template match="*" mode="p" priority="-2"><other/></xsl:template>
</xsl:stylesheet>
