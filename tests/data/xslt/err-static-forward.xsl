<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a static variable sees only the static variables before it: XPST0008 -->
<xsl:variable name="a" static="yes" select="$b"/>
<xsl:variable name="b" static="yes" select="1"/>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
