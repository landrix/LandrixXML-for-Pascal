<?xml version="1.0" encoding="UTF-8"?>
<!-- patterns with a position on a parenthesized part, a variable or a
     function in a tree whose root is an element: matched from root(.)
     (XSLT 3.0 5.5.3), as in a document; a pattern that starts with "/"
     does not match there -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:mode name="variable" on-no-match="shallow-skip"/>
  <xsl:mode name="key" on-no-match="shallow-skip"/>
  <xsl:variable name="tree" as="element()"><r><a>1</a><b>2</b><s><b>3</b><a>4</a></s></r></xsl:variable>
  <xsl:variable name="document"><xsl:copy-of select="$tree"/></xsl:variable>
  <xsl:variable name="nodes" select="$tree/b, $document/r/b"/>
  <xsl:key name="k" match="a" use="string()"/>
  <xsl:template match="/">
    <out>
      <xsl:for-each select="$tree, $document">
        <t>
          <xsl:apply-templates select="descendant-or-self::r"/>
          <xsl:apply-templates select="descendant-or-self::r" mode="variable"/>
          <xsl:apply-templates select="descendant-or-self::r" mode="key"/>
        </t>
      </xsl:for-each>
    </out>
  </xsl:template>
  <xsl:template match="r | s"><xsl:copy><xsl:apply-templates/></xsl:copy></xsl:template>
  <xsl:template match="/r/(a | b)[2]" priority="2"><rooted/></xsl:template>
  <xsl:template match="(a | b)[1]" priority="1"><first><xsl:value-of select="."/></first></xsl:template>
  <xsl:template match="a | b"><other><xsl:value-of select="."/></other></xsl:template>
  <xsl:template match="$nodes" mode="variable"><variable><xsl:value-of select="."/></variable></xsl:template>
  <xsl:template match="key('k', '4')" mode="key"><key/></xsl:template>
</xsl:stylesheet>
