<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:map and xsl:map-entry (XSLT 3.0): select and content, merged
     maps, an empty map, a map of one map passed on, maps in functions. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map" xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:f="urn:f" exclude-result-prefixes="#all">
  <xsl:function name="f:pair" as="map(*)">
    <xsl:param name="k"/>
    <xsl:param name="v"/>
    <xsl:map-entry key="$k" select="$v"/>
  </xsl:function>
  <xsl:template match="/">
    <xsl:variable name="m" as="map(*)">
      <xsl:map>
        <xsl:map-entry key="'a'" select="1"/>
        <xsl:map-entry key="'b'">text<x y="1"/></xsl:map-entry>
        <xsl:for-each select="1 to 3">
          <xsl:map-entry key="." select=". * 10"/>
        </xsl:for-each>
        <xsl:sequence select="map{'c': (), 'd': (1, 2)}"/>
        <xsl:map/>
        <xsl:sequence select="f:pair(xs:double(4.5), 'double')"/>
        <xsl:map-entry key="'nested'">
          <xsl:map>
            <xsl:map-entry key="'inner'" select="true()"/>
          </xsl:map>
        </xsl:map-entry>
      </xsl:map>
    </xsl:variable>
    <xsl:variable name="empty" as="map(*)">
      <xsl:map/>
    </xsl:variable>
    <xsl:variable name="one" as="map(*)">
      <xsl:map>
        <xsl:sequence select="map{'only': 'one'}"/>
      </xsl:map>
    </xsl:variable>
    <out size="{map:size($m)}" empty="{map:size($empty)}" one="{$one?only}"
      inner="{$m?nested?inner}">
      <xsl:for-each select="sort(map:keys($m), (), function($k) { string($k) })">
        <e key="{.}" count="{count($m(.))}">
          <xsl:copy-of select="$m(.)[not(. instance of map(*))]"/>
        </e>
      </xsl:for-each>
      <text-node><xsl:value-of select="$m?b[1] instance of text()"/></text-node>
      <parent><xsl:value-of select="exists($m?b[2]/..)"/></parent>
    </out>
  </xsl:template>
</xsl:stylesheet>
