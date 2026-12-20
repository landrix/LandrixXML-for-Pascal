<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a static variable is not in scope in its own declaration (its use-when): XPST0008 -->
<xsl:variable name="a" static="yes" select="true()" use-when="$a"/>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
