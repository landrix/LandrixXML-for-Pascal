<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.3: parameters for the template rules of the initial
     mode: an ordinary one reaches the first rule only, a tunnel one the
     rules applied from it too. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:template match="/" mode="m">
    <xsl:param name="a" select="'none'"/>
    <xsl:param name="t" tunnel="yes" select="'none'"/>
    <r a="{$a}" t="{$t}"><xsl:apply-templates select="*" mode="m"/></r>
  </xsl:template>
  <xsl:template match="*" mode="m">
    <xsl:param name="a" select="'none'"/>
    <xsl:param name="t" tunnel="yes" select="'none'"/>
    <e name="{name()}" a="{$a}" t="{$t}"/>
  </xsl:template>
</xsl:stylesheet>
