<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.5: a public function of the name but another arity
     (XTDE0041). -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:f="urn:f" exclude-result-prefixes="f">
  <xsl:function name="f:p" visibility="public">
    <xsl:param name="a"/>
    <r><xsl:value-of select="$a"/></r>
  </xsl:function>
</xsl:stylesheet>
