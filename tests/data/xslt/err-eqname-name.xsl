<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- an EQName without its closing brace is no name: XTSE0020 -->
<xsl:template name="Q{urn:t">
  <x/>
</xsl:template>
<xsl:template match="/"><x/></xsl:template>
</xsl:stylesheet>
