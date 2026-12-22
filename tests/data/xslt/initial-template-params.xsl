<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.4: parameters of the initial template, a required one
     and a tunnel one that a template it calls reads; a parameter the
     template does not declare is ignored. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:p="urn:p" exclude-result-prefixes="xs p">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:template name="main">
    <xsl:param name="a" as="xs:integer" required="yes"/>
    <xsl:param name="b" select="'default'"/>
    <xsl:param name="p:t" tunnel="yes"/>
    <r a="{$a + 1}" b="{$b}" t="{$p:t}"><xsl:call-template name="inner"/></r>
  </xsl:template>
  <xsl:template name="inner">
    <xsl:param name="p:t" tunnel="yes"/>
    <xsl:param name="a" select="'not tunnelled'"/>
    <i t="{$p:t}" a="{$a}"/>
  </xsl:template>
</xsl:stylesheet>
