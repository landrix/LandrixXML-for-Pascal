<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0: true, false, 1 and 0 (white space around them allowed) for
     the yes-or-no attributes stable of xsl:sort (also as an attribute value
     template) and override of xsl:function. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:f="urn:f" exclude-result-prefixes="f">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:function name="f:a" override="true"><xsl:sequence select="'a'"/></xsl:function>
  <xsl:function name="f:b" override=" 0 "><xsl:sequence select="'b'"/></xsl:function>
  <xsl:template match="/">
    <xsl:variable name="s" select="'false'"/>
    <out>
      <xsl:for-each select="3, 1, 2"><xsl:sort select="." stable="true"/><xsl:value-of select="."/></xsl:for-each>
      <xsl:for-each select="3, 1, 2"><xsl:sort select="." stable=" 1 "/><xsl:value-of select="."/></xsl:for-each>
      <xsl:for-each select="3, 1, 2"><xsl:sort select="." stable="{$s}"/><xsl:value-of select="."/></xsl:for-each>
      <xsl:value-of select="f:a(), f:b()"/>
    </out>
  </xsl:template>
</xsl:stylesheet>
