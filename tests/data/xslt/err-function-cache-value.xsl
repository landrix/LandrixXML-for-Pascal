<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f">
<!-- XTSE0020: cache is yes or no (also true, false, 1, 0) -->
<xsl:function name="f:g" cache="maybe"><xsl:sequence select="1"/></xsl:function>
<xsl:template match="/"><o><xsl:value-of select="f:g()"/></o></xsl:template>
</xsl:stylesheet>
