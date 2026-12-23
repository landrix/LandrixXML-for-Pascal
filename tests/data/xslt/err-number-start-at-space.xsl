<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- start-at: no white space around the integers (XSLT 3.0 12.1): XTSE0020 -->
<xsl:template match="/"><out><xsl:number value="1" start-at=" 1 2 "/></out></xsl:template>
</xsl:stylesheet>
