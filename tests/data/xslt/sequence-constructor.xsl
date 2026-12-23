<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:sequence with a sequence constructor (XSLT 3.0 11.10), also in a
     part of version 2.0; xsl:fallback is ignored -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:template match="/">
    <out>
      <a><xsl:sequence>text<b/><xsl:value-of select="1 to 3"/></xsl:sequence></a>
      <b><xsl:sequence/></b>
      <c><xsl:sequence><xsl:fallback>no</xsl:fallback></xsl:sequence></c>
      <d><xsl:sequence><xsl:attribute name="x">1</xsl:attribute><xsl:sequence select="1, 2"/><xsl:sequence select="3"/></xsl:sequence></d>
      <e version="2.0" xsl:version="2.0"><xsl:sequence><xsl:sequence select="'v2'"/></xsl:sequence></e>
      <xsl:variable name="v" as="item()*"><xsl:sequence><xsl:sequence select="1, 'x'"/><f/></xsl:sequence></xsl:variable>
      <g n="{count($v)}" i="{$v[1] instance of xs:integer}"/>
    </out>
  </xsl:template>
</xsl:stylesheet>
