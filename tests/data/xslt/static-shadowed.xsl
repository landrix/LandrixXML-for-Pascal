<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- static declarations overridden by non-static ones of higher import precedence: a static select sees the static declaration (as the W3C XSLT test static-027 expects), everything else the non-static one -->
<xsl:import href="_static-shadowed.xsl"/>
<xsl:variable name="p" static="no" select="0"/>
<xsl:param name="s" select="5"/>
<xsl:variable name="q" static="yes" select="$p + 10"/>
<xsl:param name="r" static="yes" select="$s * 2"/>
<xsl:variable name="t" _select="{$p}"/>
<xsl:variable name="u" select="$p + 100"/>
<xsl:template match="/"><r p="{$p}" s="{$s}" q="{$q}" r="{$r}" t="{$t}" u="{$u}"/></xsl:template>
</xsl:stylesheet>
