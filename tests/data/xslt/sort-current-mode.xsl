<?xml version="1.0" encoding="UTF-8"?>
<!-- mode="#current" in the sequence constructor of xsl:sort: the current
     mode is the unnamed mode there (XSLT 3.0 6.6), whatever the mode of
     the template is; in the body of the instruction it is the mode of the
     template (Saxon difference sort-current-mode: Saxon takes the mode of
     the template; our result in sort-current-mode.ours) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:variable name="items" as="element()*"><i>a</i><i>b</i><i>c</i></xsl:variable>
  <xsl:template match="/">
    <out><xsl:apply-templates select="*" mode="reverse"/></out>
  </xsl:template>
  <xsl:template match="*" mode="reverse">
    <xsl:for-each select="$items">
      <xsl:sort><xsl:apply-templates select="." mode="#current"/></xsl:sort>
      <xsl:apply-templates select="." mode="#current"/>
      <xsl:text> </xsl:text>
    </xsl:for-each>
    <xsl:for-each-group select="$items" group-by="string()">
      <xsl:sort><xsl:apply-templates select="." mode="#current"/></xsl:sort>
      <xsl:value-of select="current-grouping-key()"/>
    </xsl:for-each-group>
  </xsl:template>
  <xsl:template match="i" mode="reverse"><xsl:value-of select="translate(., 'abc', 'zyx')"/></xsl:template>
</xsl:stylesheet>
