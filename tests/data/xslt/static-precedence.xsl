<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- static declarations of one name in several modules: the one of higher import precedence earlier in tree order wins without a check; one of higher precedence later must be consistent (same kind, same value) -->
<xsl:variable name="v" static="yes" select="3"/>
<xsl:variable name="before" _select="{$v}"/>
<xsl:import href="_static-imported.xsl"/>
<xsl:import href="_static-imported.xsl"/>
<xsl:variable name="after" _select="{$v}"/>
<xsl:template match="/"><r v="{$v}" before="{$before}" after="{$after}" w="{$w}"/></xsl:template>
<xsl:variable name="w" static="yes" select="(1, 'a')"/>
</xsl:stylesheet>
