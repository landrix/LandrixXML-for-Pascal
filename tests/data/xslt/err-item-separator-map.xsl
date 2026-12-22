<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- item-separator with a tree method: a map in the raw result is
     XTDE0450 (as Saxon) -->
<xsl:output method="xml" item-separator="~"/>
<xsl:template match="/"><xsl:sequence select="map{}"/></xsl:template>
</xsl:stylesheet>
