<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:expose names a private template as public: XTSE3010 -->
<xsl:package version="3.0" declared-modes="no" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="t" visibility="private"/>
  <xsl:template match="/"><out/></xsl:template>
  <xsl:expose component="template" names="t" visibility="public"/>
</xsl:package>
