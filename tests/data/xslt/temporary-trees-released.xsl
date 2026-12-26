<?xml version="1.0"?>
<!-- Nodes made in a function, a template or an iteration that are still used after it ended:
     through its result, a map, a function item, a global variable first read in it, the value
     of an error, the parameters of the next iteration, a key, a copy in a sequence -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:err="http://www.w3.org/2005/xqt-errors" xmlns:f="urn:f" exclude-result-prefixes="#all">
  <xsl:output method="xml" indent="no" omit-xml-declaration="yes"/>
  <xsl:key name="part" match="part" use="@n"/>

  <xsl:variable name="late">
    <late><xsl:for-each select="1 to 3"><v><xsl:value-of select="."/></v></xsl:for-each></late>
  </xsl:variable>

  <xsl:function name="f:tree">
    <xsl:param name="n"/>
    <xsl:variable name="unused"><x><xsl:value-of select="$n"/></x></xsl:variable>
    <xsl:variable name="t"><doc><part n="{$n}"><xsl:value-of select="$unused/x || '!'"/></part></doc></xsl:variable>
    <xsl:sequence select="$t"/>
  </xsl:function>

  <xsl:function name="f:string">
    <xsl:param name="n"/>
    <xsl:variable name="t"><doc><part n="{$n}">p<xsl:value-of select="$n"/></part></doc></xsl:variable>
    <xsl:sequence select="string(key('part', string($n), $t)) || count($late/late/v)"/>
  </xsl:function>

  <xsl:function name="f:map">
    <xsl:param name="n"/>
    <xsl:variable name="t"><m><xsl:value-of select="$n"/></m></xsl:variable>
    <xsl:sequence select="map{'node': $t/m, 'f': function() {$t/m/text()}}"/>
  </xsl:function>

  <xsl:function name="f:fail">
    <xsl:param name="n"/>
    <xsl:variable name="t"><e><xsl:value-of select="$n"/></e></xsl:variable>
    <xsl:sequence select="error(xs:QName('err:own'), 'own', $t/e)"/>
  </xsl:function>

  <xsl:template name="nodes" as="element()*">
    <xsl:param name="n"/>
    <a><xsl:value-of select="$n"/></a>
    <xsl:variable name="b"><b><xsl:value-of select="$n"/></b></xsl:variable>
    <xsl:sequence select="$b/b"/>
  </xsl:template>

  <xsl:template match="part" mode="number"><n><xsl:number/></n></xsl:template>

  <xsl:template match="/">
    <out>
      <xsl:variable name="trees" select="for $r in rows/row return f:tree($r/@id)"/>
      <xsl:variable name="strings" select="for $r in rows/row return f:string($r/@id)"/>
      <xsl:variable name="maps" select="for $r in rows/row return f:map($r)"/>
      <trees count="{count($trees)}" order="{$trees[1] &lt;&lt; $trees[2]}"
        ids="{count(distinct-values($trees/generate-id()))}"><xsl:copy-of select="$trees/doc/part"/></trees>
      <strings><xsl:value-of select="$strings"/></strings>
      <maps><xsl:value-of select="$maps ! (?node, ?f())" separator=","/></maps>
      <late><xsl:copy-of select="$late"/></late>
      <xsl:for-each select="rows/row">
        <xsl:variable name="v"><doc><part/><part/><part><xsl:value-of select="."/></part></doc></xsl:variable>
        <row><xsl:apply-templates select="$v/doc/part" mode="number"/></row>
        <xsl:try>
          <xsl:sequence select="f:fail(.)"/>
          <xsl:catch><caught><xsl:copy-of select="$err:value"/></caught></xsl:catch>
        </xsl:try>
      </xsl:for-each>
      <xsl:variable name="kept" as="node()*">
        <xsl:for-each select="rows/row">
          <xsl:call-template name="nodes"><xsl:with-param name="n" select="."/></xsl:call-template>
          <xsl:variable name="own"><dropped/><c><xsl:value-of select="."/></c></xsl:variable>
          <xsl:sequence select="$own/c"/>
        </xsl:for-each>
      </xsl:variable>
      <kept><xsl:copy-of select="$kept"/></kept>
      <xsl:iterate select="rows/row">
        <xsl:param name="last" select="()"/>
        <xsl:on-completion><iterate><xsl:copy-of select="$last"/></iterate></xsl:on-completion>
        <xsl:variable name="next"><i><xsl:copy-of select="$last/i"/><xsl:value-of select="."/></i></xsl:variable>
        <xsl:next-iteration><xsl:with-param name="last" select="$next"/></xsl:next-iteration>
      </xsl:iterate>
      <xsl:for-each-group select="rows/row" group-by=". mod 2">
        <xsl:variable name="g"><g key="{current-grouping-key()}"><xsl:copy-of select="current-group()"/></g></xsl:variable>
        <xsl:copy-of select="$g"/>
      </xsl:for-each-group>
    </out>
  </xsl:template>
</xsl:stylesheet>
