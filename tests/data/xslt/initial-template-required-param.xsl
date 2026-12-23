<?xml version="1.0" encoding="UTF-8"?>
<!-- an initial template of a version 2.0 stylesheet with a required
     parameter that is not supplied: XTDE0700 as in XSLT 3.0 (XSLT 2.0:
     XTDE0060) -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="main">
    <xsl:param name="a" required="yes"/>
    <r a="{$a}"/>
  </xsl:template>
</xsl:stylesheet>
