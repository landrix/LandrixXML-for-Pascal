<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a shadow attribute is a static value template: XPST0008 for an ordinary variable -->
<xsl:variable name="a" select="1"/>
<xsl:template match="/"><r><xsl:value-of _select="{$a}"/></r></xsl:template>
</xsl:stylesheet>
