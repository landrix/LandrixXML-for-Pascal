<?xml version="1.0" encoding="UTF-8"?>
<!-- XTSE0010: a required parameter with a select attribute -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:param name="g" required="yes" select="2"/>
  <xsl:template match="/">
    <out></out>
  </xsl:template>
</xsl:stylesheet>
