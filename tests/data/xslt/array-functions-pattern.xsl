<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:array="http://www.w3.org/2005/xpath-functions/array">
<!-- an error in the first predicate on the third a; a second predicate
     whose value may be a number (the result of every function of the
     array namespace) is a position, one of booleans is not -->
<xsl:template match="/">
<o><xsl:apply-templates select="r/a"/>|<xsl:apply-templates select="r/a" mode="b"/>|<xsl:apply-templates select="r/a" mode="c"/>|<xsl:apply-templates select="r/a" mode="d"/>|<xsl:apply-templates select="r/a" mode="e"/>|<xsl:apply-templates select="r/a" mode="f"/>|<xsl:apply-templates select="r/a" mode="g"/></o>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][data(array:append([], 3))]">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][data(array:filter([true()], function($m) { true() }))]" mode="b">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][array:get([true()], 1)]" mode="c">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][array:flatten([true()])]" mode="d">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][array:fold-left([true()], (), function($a, $b) { $b })]" mode="e">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][array:size([1, 2])]" mode="f">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][data(array:reverse([true()]))]" mode="g">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a" mode="#all"/>
</xsl:stylesheet>
