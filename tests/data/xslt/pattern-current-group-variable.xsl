<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a dynamic call of a parameter named current-group in a pattern is no
     call of current-group() (XTSE1060 only for the function) -->
<xsl:template match="/"><o><xsl:apply-templates select="*"/></o></xsl:template>
<xsl:template match="doc[function($current-group) { $current-group() }(true#0)]"><a/></xsl:template>
<xsl:template match="doc[function($current-grouping-key) { $ current-grouping-key() }(true#0)]" priority="-1"><b/></xsl:template>
<xsl:template match="doc[function($current-group) { $(: c :)current-group() }(false#0)]" priority="-2"><c/></xsl:template>
</xsl:stylesheet>
