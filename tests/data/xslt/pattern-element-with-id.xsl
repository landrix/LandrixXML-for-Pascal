<?xml version="1.0" encoding="UTF-8"?>
<!-- element-with-id() as the start of a pattern, alone and with steps -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="xml" indent="yes"/>
  <xsl:template match="/">
    <out><xsl:apply-templates select="//a | //b | //c"/></out>
  </xsl:template>
  <xsl:template match="element-with-id('x')"><with-id><xsl:value-of select="@xml:id"/></with-id></xsl:template>
  <xsl:template match="element-with-id('x')/b"><child><xsl:value-of select="."/></child></xsl:template>
  <xsl:template match="element-with-id('y')//b"><descendant><xsl:value-of select="."/></descendant></xsl:template>
  <xsl:template match="a"><a/></xsl:template>
  <xsl:template match="b | c"><other><xsl:value-of select="."/></other></xsl:template>
</xsl:stylesheet>
