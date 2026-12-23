<?xml version="1.0" encoding="UTF-8"?>
<!-- XTSE0010: a required parameter with content -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out><xsl:call-template name="n"><xsl:with-param name="p" select="1"/></xsl:call-template></out>
  </xsl:template>
  <xsl:template name="n"><xsl:param name="p" required="yes">x</xsl:param></xsl:template>
</xsl:stylesheet>
