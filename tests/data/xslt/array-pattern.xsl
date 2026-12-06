<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- an error in the first predicate on the third a; a second predicate
     whose value is a number taken from an array is a position, one
     that holds only booleans is not -->
<xsl:template match="/">
<o><xsl:apply-templates select="r/a"/>|<xsl:apply-templates select="r/a" mode="d"/>|<xsl:apply-templates select="r/a" mode="l"/>|<xsl:apply-templates select="r/a" mode="m"/>|<xsl:apply-templates select="r/a" mode="b"/></o>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][data([3])]">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][distinct-values([1])]" mode="d">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][[2]?1]" mode="l">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][map{'k':1}?k]" mode="m">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][data([true()])]" mode="b">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a" mode="#all"/>
</xsl:stylesheet>
