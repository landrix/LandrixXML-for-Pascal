<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- item-separator: an attribute node in the raw result cannot be
     serialized (SENR0001) -->
<xsl:output method="xml" item-separator="~"/>
<xsl:template match="/"><xsl:attribute name="a">x</xsl:attribute></xsl:template>
</xsl:stylesheet>
