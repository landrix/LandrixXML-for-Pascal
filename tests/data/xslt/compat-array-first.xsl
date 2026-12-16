<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- backwards compatible processing: the first value of the first item
     that has one; a map after it is not atomized -->
<xsl:template match="/"><out a="{([], [[], 2], 3)}" b="{([1, 2], map{})}"><xsl:value-of
  select="([], 4, map{})"/>|<xsl:value-of select="[[5], 6]"/></out></xsl:template>
</xsl:stylesheet>
