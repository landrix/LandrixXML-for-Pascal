<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- EQName patterns: the default priority of Q{uri}local is 0, of Q{uri}* -0.25, also when the URI
     contains "/", "[", "|", ":" or white space; a union splits outside the URI only -->
<xsl:template match="/"><r><xsl:apply-templates select="doc/*"/></r></xsl:template>
<xsl:template match="Q{urn:p}*"><p-any/></xsl:template>
<xsl:template match="Q{urn:p}a"><p-a/></xsl:template>
<xsl:template match="*"><any/></xsl:template>
<xsl:template match="Q{}a"><a/></xsl:template>
<xsl:template match="Q{  http://x/y[1]|z }c | Q{http://x/y[1]|z}d"><s/></xsl:template>
<xsl:template match="Q{http://x/y[1]|z}*"><s-any/></xsl:template>
</xsl:stylesheet>
