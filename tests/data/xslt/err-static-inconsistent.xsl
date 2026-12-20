<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a static declaration of higher import precedence after one of lower precedence with another value: XTSE3450 -->
<xsl:import href="_static-imported.xsl"/>
<xsl:variable name="v" static="yes" select="2"/>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
