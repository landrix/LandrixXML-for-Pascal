<?xml version="1.0" encoding="UTF-8"?>
<!-- template rules for any item: "." (priority -1) and ".[...]" (1),
     several predicates, an error in one (no match), nodes and attributes
     too; position() and last(), xsl:next-match and
     xsl:apply-templates select="?*" -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:mode on-no-match="text-only-copy"/>
  <xsl:template match="/">
    <out>
      <xsl:apply-templates mode="m" select="1, 2, 30, 'a', 'bb', xs:date('2026-01-02'), map { 'k': 1 },
          [5, 'z'], true#0, /doc, /doc/@id, /doc/a, /doc/text(), /doc/comment()"/>
    </out>
  </xsl:template>
  <xsl:template match="." mode="m">
    <any p="{position()}" n="{last()}"/>
  </xsl:template>
  <xsl:template match=".[. instance of xs:integer]" mode="m">
    <integer v="{.}" c="{current()}"><xsl:next-match/></integer>
  </xsl:template>
  <xsl:template match=".[. instance of xs:integer][. gt 1][. lt 10]" mode="m" priority="2">
    <two><xsl:next-match/></two>
  </xsl:template>
  <xsl:template match=".[string-length(.) = 2]" mode="m" priority="1.5">
    <length><xsl:next-match/></length>
  </xsl:template>
  <xsl:template match=".[. instance of map(*)]" mode="m">
    <map k="{?k}"/>
  </xsl:template>
  <xsl:template match=".[. instance of array(*)]" mode="m">
    <array><xsl:apply-templates select="?*" mode="#current"/></array>
  </xsl:template>
  <xsl:template match=".[self::a]" mode="m" priority="3">
    <a><xsl:next-match/></a>
  </xsl:template>
  <xsl:template match="doc" mode="m">
    <doc><xsl:next-match/></doc>
  </xsl:template>
  <xsl:template match="@id" mode="m">
    <id><xsl:next-match/></id>
  </xsl:template>
</xsl:stylesheet>
