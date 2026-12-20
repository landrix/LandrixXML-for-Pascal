<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a static parameter of higher import precedence after a static variable of the same name and value: XTSE3450 -->
<xsl:import href="_static-imported.xsl"/>
<xsl:param name="v" static="yes" select="1"/>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
