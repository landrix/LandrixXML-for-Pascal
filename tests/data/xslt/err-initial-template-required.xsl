<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.4: a required parameter of the initial template that is
     not supplied (another one is): XTDE0700. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template name="main">
    <xsl:param name="a" required="yes"/>
    <xsl:param name="b"/>
    <r a="{$a}" b="{$b}"/>
  </xsl:template>
</xsl:stylesheet>
