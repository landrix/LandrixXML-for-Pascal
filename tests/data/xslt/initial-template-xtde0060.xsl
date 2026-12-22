<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 2.0 2.3: an initial template of a version 2.0 stylesheet with a
     required parameter, started without parameters, is XTDE0060
     (Saxon difference initial-template-xtde0060; our result in the
     .ours file). -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="main">
    <xsl:param name="a" required="yes"/>
    <r a="{$a}"/>
  </xsl:template>
</xsl:stylesheet>
