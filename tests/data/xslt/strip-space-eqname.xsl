<?xml version="1.0" encoding="UTF-8"?>
<!-- name tests with Q{uri} in xsl:strip-space and xsl:preserve-space -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:strip-space elements="* Q{urn:p}*"/>
  <xsl:preserve-space elements="Q{}a Q{urn:p}keep"/>
  <xsl:template match="/"><xsl:copy-of select="."/></xsl:template>
</xsl:stylesheet>
