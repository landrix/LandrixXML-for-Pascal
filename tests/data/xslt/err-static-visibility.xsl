<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a static variable must be private: XTSE0020 -->
<xsl:variable name="v" static="yes" select="1" visibility="public"/>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
