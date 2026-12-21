<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:expose in xsl:stylesheet: XTSE0010 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="t"/>
  <xsl:template match="/"><out/></xsl:template>
  <xsl:expose component="template" names="t" visibility="public"/>
</xsl:stylesheet>
