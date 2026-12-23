<?xml version="1.0" encoding="UTF-8"?>
<!-- current() in the predicate of ".[...]" is the item matched (XSLT 3.0
     20.4.1), a node or an atomic value; with Saxon such a pattern matches
     nothing, with another pattern current() is the node -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:apply-templates select="1, 5, /doc" mode="dot"/>
      <xsl:apply-templates select="/doc" mode="name"/>
    </out>
  </xsl:template>
  <xsl:template match="." mode="dot"><any/></xsl:template>
  <xsl:template match=".[current() instance of node()]" mode="dot"><node/></xsl:template>
  <xsl:template match=".[current()[not(. instance of node())] lt 3]" mode="dot" priority="2"><less/></xsl:template>
  <xsl:template match="doc[current() instance of node()]" mode="name"><doc/></xsl:template>
</xsl:stylesheet>
