<?xml version="1.0" encoding="UTF-8"?>
<!-- XTSE0010: xsl:param after another instruction of a function -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f">
  <xsl:function name="f:g"><xsl:value-of select="1"/><xsl:param name="a"/></xsl:function>
  <xsl:template match="/">
    <out></out>
  </xsl:template>
</xsl:stylesheet>
