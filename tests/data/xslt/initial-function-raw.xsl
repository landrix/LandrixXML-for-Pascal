<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.5: the raw result of the initial function with the
     adaptive method; the arguments as xs:integer and a sequence. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
  <xsl:output method="adaptive"/>
  <xsl:function name="f:items" visibility="final" as="item()*">
    <xsl:param name="a" as="xs:integer"/>
    <xsl:param name="b" as="item()*"/>
    <xsl:sequence select="$a + 1, $b, map{'k': $a}"/>
  </xsl:function>
</xsl:stylesheet>
