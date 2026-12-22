<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.5: the initial function, called with two arguments
     (a string and an integer); the source document is the global context
     item. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:variable name="root" select="name(/*)"/>
  <xsl:function name="f:make" visibility="public">
    <xsl:param name="s" as="xs:string"/>
    <xsl:param name="n" as="xs:integer"/>
    <r root="{$root}" uri="{current-output-uri()}"><xsl:value-of select="for $i in 1 to $n return $s"/></r>
  </xsl:function>
  <xsl:template match="/"><wrong/></xsl:template>
</xsl:stylesheet>
