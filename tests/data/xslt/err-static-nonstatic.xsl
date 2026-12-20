<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a static expression sees no ordinary global variable: XPST0008 -->
<xsl:variable name="a" select="1"/>
<xsl:variable name="b" static="yes" select="$a"/>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
