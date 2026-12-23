<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:copy of an element that gets an xml:base attribute: the base URI
     of the copy is that value, resolved against the static base URI of the
     xsl:copy if it is relative (XSLT 3.0 11.9.1), once; the shallow-copy
     of the built-in rules resolves it against the base URI of the
     original's parent; without an xml:base attribute the copy has the base
     URI of the original (Saxon difference copy-relative-base: Saxon
     applies a relative xml:base twice; our result in
     copy-relative-base.ours) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xml:base="http://s/a/">
  <xsl:mode name="shallow" on-no-match="shallow-copy"/>
  <xsl:template match="/">
    <xsl:variable name="with" as="element()">
      <xsl:for-each select="/doc/f"><xsl:copy><xsl:copy-of select="@*, *"/></xsl:copy></xsl:for-each>
    </xsl:variable>
    <xsl:variable name="without" as="element()">
      <xsl:for-each select="/doc/f"><xsl:copy/></xsl:for-each>
    </xsl:variable>
    <xsl:variable name="absolute" as="element()">
      <xsl:for-each select="/doc/a"><xsl:copy><xsl:copy-of select="@*"/></xsl:copy></xsl:for-each>
    </xsl:variable>
    <xsl:variable name="shallow" as="element()">
      <xsl:apply-templates select="/doc/f" mode="shallow"/>
    </xsl:variable>
    <out with="{base-uri($with)}" inner="{base-uri($with/g)}" without="{base-uri($without)}"
         absolute="{base-uri($absolute)}" shallow="{base-uri($shallow)}"/>
  </xsl:template>
</xsl:stylesheet>
