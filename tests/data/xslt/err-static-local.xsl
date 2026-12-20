<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- static on a local variable: XTSE0090 (also static="no") -->
<xsl:template match="/"><xsl:variable name="v" static="no" select="1"/><r v="{$v}"/></xsl:template>
</xsl:stylesheet>
