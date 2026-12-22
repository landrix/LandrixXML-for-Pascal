<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.5: in an xsl:stylesheet a function without a visibility
     attribute is private and cannot be the initial function (XTDE0041). -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:f="urn:f" exclude-result-prefixes="f">
  <xsl:function name="f:p">
    <xsl:param name="a"/>
    <r><xsl:value-of select="$a"/></r>
  </xsl:function>
</xsl:stylesheet>
