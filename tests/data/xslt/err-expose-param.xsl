<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:expose never matches a global parameter: XTSE3020 -->
<xsl:package version="3.0" declared-modes="no" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:param name="p"/>
  <xsl:template match="/"><out/></xsl:template>
  <xsl:expose component="variable" names="p" visibility="public"/>
</xsl:package>
