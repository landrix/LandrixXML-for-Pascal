<?xml version="1.0" encoding="UTF-8"?>
<!-- key() for one key value gives the same nodes every time, whatever an
     earlier call's result was used for: counted, filtered, reversed,
     sorted, joined with other nodes, appended to, bound to variables -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:output method="text"/>
  <xsl:key name="g" match="item" use="@g"/>
  <xsl:key name="two" match="item" use="@g, @h"/>
  <xsl:template name="show">
    <xsl:param name="nodes"/>
    <xsl:value-of select="$nodes/@n"/>
    <xsl:text>&#10;</xsl:text>
  </xsl:template>
  <xsl:template match="/">
    <!-- the grouping idiom of XSLT 1.0 -->
    <xsl:for-each select="list/item[generate-id() = generate-id(key('g', @g)[1])]">
      <xsl:value-of select="@g, count(key('g', @g)), key('g', @g)[last()]/@n" separator=":"/>
      <xsl:text> </xsl:text>
    </xsl:for-each>
    <xsl:text>&#10;</xsl:text>
    <xsl:variable name="a" select="key('g', 'a')"/>
    <xsl:call-template name="show"><xsl:with-param name="nodes" select="$a"/></xsl:call-template>
    <xsl:value-of select="reverse(key('g', 'a'))/@n, '|', reverse(key('g', 'a'))!string(@n)"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:value-of select="sort(key('g', 'a'), (), function($i) { -xs:integer($i/@n) })!string(@n)"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:value-of select="(key('g', 'a'), key('g', 'b'), key('g', 'a'))!string(@n)"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:value-of select="(key('g', 'a') | key('g', 'b'))/@n, '|', (key('g', 'a') except list/item[3])/@n"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:value-of select="insert-before(key('g', 'a'), 2, list/item[2])!string(@n), '|', remove(key('g', 'a'), 1)!string(@n)"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:value-of select="fold-left(key('g', 'a'), (), function($s, $i) { $i, $s })!string(@n)"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:for-each select="key('g', 'a')">
      <xsl:sort select="@n" data-type="number" order="descending"/>
      <xsl:value-of select="@n, count(key('g', 'a')), position()" separator="/"/>
      <xsl:text> </xsl:text>
    </xsl:for-each>
    <xsl:text>&#10;</xsl:text>
    <xsl:variable name="more" as="element()*">
      <xsl:sequence select="key('g', 'a')"/>
      <xsl:sequence select="list/item[2]"/>
    </xsl:variable>
    <xsl:call-template name="show"><xsl:with-param name="nodes" select="$more"/></xsl:call-template>
    <!-- several values, a subtree, a node with the value twice -->
    <xsl:call-template name="show"><xsl:with-param name="nodes" select="key('g', ('b', 'a'))"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="nodes" select="key('g', 'a', list/part)"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="nodes" select="key('two', 'a')"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="nodes" select="key('g', 'none')"/></xsl:call-template>
    <!-- and still the same -->
    <xsl:call-template name="show"><xsl:with-param name="nodes" select="key('g', 'a')"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="nodes" select="$a"/></xsl:call-template>
  </xsl:template>
</xsl:stylesheet>
