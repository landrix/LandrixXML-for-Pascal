<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:expose makes a template abstract: XTSE3025 -->
<xsl:package version="3.0" declared-modes="no" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="t"/>
  <xsl:template match="/"><out/></xsl:template>
  <xsl:expose component="template" names="*" visibility="abstract"/>
</xsl:package>
