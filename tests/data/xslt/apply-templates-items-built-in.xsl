<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:apply-templates to atomic values, function items, maps and
     arrays: the built-in rules of every on-no-match (XSLT 3.0 6.7) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:mode name="text-only-copy" on-no-match="text-only-copy"/>
  <xsl:mode name="deep-copy" on-no-match="deep-copy"/>
  <xsl:mode name="shallow-copy" on-no-match="shallow-copy"/>
  <xsl:mode name="deep-skip" on-no-match="deep-skip"/>
  <xsl:mode name="shallow-skip" on-no-match="shallow-skip"/>
  <xsl:variable name="items" as="item()*" select="1, 2.50, 'x', '', true(), xs:date('2026-01-02'),
      [1, ('a', 'b'), [3, 'c']], [], map { 'k': 'v' }, true#0, /doc/a"/>
  <xsl:template name="show">
    <xsl:param name="v" as="item()*"/>
    <xsl:for-each select="$v">
      <i k="{if (. instance of element()) then 'element' else if (. instance of text()) then 'text' else
        if (. instance of array(*)) then 'array' else if (. instance of map(*)) then 'map' else
        if (. instance of function(*)) then 'function' else 'atomic'}">
        <xsl:value-of select="if (. instance of array(*)) then string-join(data(.), '|') else
          if (. instance of function(*)) then '' else string(.)"/>
      </i>
    </xsl:for-each>
  </xsl:template>
  <xsl:template match="/">
    <out>
      <m n="text-only-copy">
        <xsl:for-each select="1 to count($items)">
          <xsl:variable name="v" as="item()*"><xsl:apply-templates select="$items[current()]" mode="text-only-copy"/></xsl:variable>
          <r i="{.}"><xsl:call-template name="show"><xsl:with-param name="v" select="$v"/></xsl:call-template></r>
        </xsl:for-each>
        <c><xsl:apply-templates select="1, 2, 'x', '', 'y'" mode="text-only-copy"/></c>
      </m>
      <m n="deep-copy">
        <xsl:for-each select="1 to count($items)">
          <xsl:variable name="v" as="item()*"><xsl:apply-templates select="$items[current()]" mode="deep-copy"/></xsl:variable>
          <r i="{.}"><xsl:call-template name="show"><xsl:with-param name="v" select="$v"/></xsl:call-template></r>
        </xsl:for-each>
        <c><xsl:apply-templates select="1, 2, 'x', '', 'y'" mode="deep-copy"/></c>
      </m>
      <m n="shallow-copy">
        <xsl:for-each select="1 to count($items)">
          <xsl:variable name="v" as="item()*"><xsl:apply-templates select="$items[current()]" mode="shallow-copy"/></xsl:variable>
          <r i="{.}"><xsl:call-template name="show"><xsl:with-param name="v" select="$v"/></xsl:call-template></r>
        </xsl:for-each>
        <c><xsl:apply-templates select="1, 2, 'x', '', 'y'" mode="shallow-copy"/></c>
      </m>
      <m n="deep-skip">
        <xsl:for-each select="1 to count($items)">
          <xsl:variable name="v" as="item()*"><xsl:apply-templates select="$items[current()]" mode="deep-skip"/></xsl:variable>
          <r i="{.}"><xsl:call-template name="show"><xsl:with-param name="v" select="$v"/></xsl:call-template></r>
        </xsl:for-each>
        <c><xsl:apply-templates select="1, 2, 'x', '', 'y'" mode="deep-skip"/></c>
      </m>
      <m n="shallow-skip">
        <xsl:for-each select="1 to count($items)">
          <xsl:variable name="v" as="item()*"><xsl:apply-templates select="$items[current()]" mode="shallow-skip"/></xsl:variable>
          <r i="{.}"><xsl:call-template name="show"><xsl:with-param name="v" select="$v"/></xsl:call-template></r>
        </xsl:for-each>
        <c><xsl:apply-templates select="1, 2, 'x', '', 'y'" mode="shallow-skip"/></c>
      </m>
    </out>
  </xsl:template>
</xsl:stylesheet>
