<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- xsl:number for namespace nodes: of a tree, elements and attributes
       between them, and one without a parent -->
  <xsl:output indent="yes"/>
  <xsl:template match="/">
    <xsl:variable name="own" as="node()"><xsl:namespace name="p" select="'urn:p'"/></xsl:variable>
    <out>
      <xsl:for-each select="//namespace::*, //*, //@*, $own">
        <n parent="{name(..)}" name="{name()}">
          <xsl:text>[</xsl:text><xsl:number/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="multiple"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="any"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number count="*"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="multiple" count="*"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="any" count="*"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number count="namespace-node()"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="multiple" count="namespace-node()|*"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="any" count="namespace-node()"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="any" count="namespace-node()|*|@*"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number count="*" from="d:b"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="any" count="*" from="namespace::p"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="multiple" count="*|namespace-node()" from="d:b"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="single" count="*|namespace-node()" from="namespace::p"/><xsl:text>]</xsl:text>
          <xsl:text>[</xsl:text><xsl:number level="any" count="*" from="d:b"/><xsl:text>]</xsl:text>
        </n>
      </xsl:for-each>
    </out>
  </xsl:template>
</xsl:stylesheet>
