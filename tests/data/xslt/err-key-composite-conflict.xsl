<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- two declarations of a key, one composite and one not: XTSE1222 -->
<xsl:key name="k" match="a" use="@b, @c" composite="yes"/>
<xsl:key name="k" match="d" use="@b"/>
<xsl:template match="/"><out/></xsl:template>
</xsl:stylesheet>
