<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:map="http://www.w3.org/2005/xpath-functions/map">
<!-- an error in the first predicate on the third a; a second predicate
     whose value is a number found by map:find (an array, atomized to its
     members) is a position, one that finds only booleans is not -->
<xsl:template match="/">
<o><xsl:apply-templates select="r/a"/>|<xsl:apply-templates select="r/a" mode="b"/>|<xsl:apply-templates select="r/a" mode="k"/></o>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][data(map:find(map{1:3}, 1))]">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][data(map:find(map{1:true()}, 1))]" mode="b">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][map:keys(map{2:0})]" mode="k">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a" mode="#all"/>
</xsl:stylesheet>
