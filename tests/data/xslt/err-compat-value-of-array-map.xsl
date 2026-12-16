<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- backwards compatible processing: the first item is atomized, an
     array completely (a map among its members is FOTY0013) -->
<xsl:template match="/"><out><xsl:value-of select="[1, map{}]"/></out></xsl:template>
</xsl:stylesheet>
