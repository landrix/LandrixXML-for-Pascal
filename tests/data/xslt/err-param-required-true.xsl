<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 9.2: required="true" is a synonym of yes; the initial
     template's required parameter not supplied is XTDE0700. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="main">
    <xsl:param name="a" required="true"/>
    <r a="{$a}"/>
  </xsl:template>
</xsl:stylesheet>
