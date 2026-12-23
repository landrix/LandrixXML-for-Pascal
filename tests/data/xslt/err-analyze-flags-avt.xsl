<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- invalid flags computed at run time: XTDE1145 -->
<xsl:template match="/"><r><xsl:analyze-string select="'a'" regex="a" flags="{concat('k', '')}"><xsl:matching-substring/></xsl:analyze-string></r></xsl:template>
</xsl:stylesheet>
