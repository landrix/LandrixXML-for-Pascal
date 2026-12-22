<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.5: an argument converted to the parameter type as in a
     function call: a string for xs:integer is XPTY0004. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
  <xsl:function name="f:sq" visibility="public">
    <xsl:param name="a" as="xs:integer"/>
    <xsl:sequence select="$a * $a"/>
  </xsl:function>
</xsl:stylesheet>
