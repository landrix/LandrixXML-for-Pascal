<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:context-item use="optional" in a template rule without a name:
     XTSE0020 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="doc">
    <xsl:context-item use="optional"/>
    <t/>
  </xsl:template>
  <xsl:template match="/">
    <out><xsl:apply-templates/></out>
  </xsl:template>
</xsl:stylesheet>
