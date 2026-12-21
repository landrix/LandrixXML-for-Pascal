<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:context-item after xsl:param: XTSE0010 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="t">
    <xsl:param name="p"/>
    <xsl:context-item use="optional"/>
    <t/>
  </xsl:template>
  <xsl:template match="/">
    <out><xsl:call-template name="t"/></out>
  </xsl:template>
</xsl:stylesheet>
