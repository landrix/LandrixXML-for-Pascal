<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.3: an empty initial match selection applies no template
     (an empty result). -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:template match="/"><wrong/></xsl:template>
</xsl:stylesheet>
