<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- composite is yes or no: XTSE0020 -->
<xsl:key name="k" match="a" use="@b, @c" composite="both"/>
<xsl:template match="/"><out/></xsl:template>
</xsl:stylesheet>
