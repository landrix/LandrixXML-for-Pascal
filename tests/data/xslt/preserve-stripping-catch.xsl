<!-- white space after xsl:catch under xml:space="preserve" is removed
     (XSLT 3.0 4.3); Saxon rejects it (XTSE0010) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<xsl:template match="/"><o xml:space="preserve"><xsl:try select="1 idiv 0"><xsl:catch errors="*:X" select="1"/>
  <xsl:catch select="2"/>
</xsl:try></o></xsl:template>
</xsl:stylesheet>
