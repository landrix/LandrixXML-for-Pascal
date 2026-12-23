<?xml version="1.0"?>
<!-- xsl:number with count patterns that are element names: with and
     without prefix, with a default namespace for XPath, several branches,
     every level, nodes of other kinds with the same name and nodes
     without a parent. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:p="urn:p" xmlns:q="urn:p" exclude-result-prefixes="#all">
  <xsl:output indent="yes"/>
  <xsl:variable name="lone" as="element()"><item/></xsl:variable>
  <xsl:variable name="tree"><item/><item><item/><item id="a"/></item></xsl:variable>
  <xsl:template match="/">
    <out>
      <xsl:for-each select="doc/sec/*">
        <n name="{name()}">
          <xsl:attribute name="single"><xsl:number count="item"/></xsl:attribute>
          <xsl:attribute name="prefixed"><xsl:number count="q:item"/></xsl:attribute>
          <xsl:attribute name="two"><xsl:number count="item | p:item" format="a"/></xsl:attribute>
          <xsl:attribute name="multiple"><xsl:number count="sec | item" level="multiple" format="1.1"/></xsl:attribute>
          <xsl:attribute name="any"><xsl:number count="item" level="any"/></xsl:attribute>
          <xsl:attribute name="any-from"><xsl:number count="item" level="any" from="sec"/></xsl:attribute>
          <xsl:attribute name="default" xpath-default-namespace="urn:p"><xsl:number count="item"/></xsl:attribute>
          <xsl:attribute name="not-element"><xsl:number count="other"/></xsl:attribute>
        </n>
      </xsl:for-each>
      <kinds>
        <xsl:attribute name="attribute"><xsl:number select="doc/sec[1]/item[2]/@item" count="item"/></xsl:attribute>
        <xsl:attribute name="pi"><xsl:number select="doc/sec[2]/processing-instruction()" count="item"/></xsl:attribute>
        <xsl:attribute name="text"><xsl:number select="doc/sec[2]/item[2]/text()" count="item" level="multiple"/></xsl:attribute>
        <xsl:attribute name="root"><xsl:number select="doc" count="doc"/></xsl:attribute>
        <xsl:attribute name="document"><xsl:number select="/" count="doc" level="any"/></xsl:attribute>
      </kinds>
      <parentless>
        <xsl:attribute name="lone"><xsl:number select="$lone" count="item"/></xsl:attribute>
        <xsl:attribute name="lone-any"><xsl:number select="$lone" count="item" level="any"/></xsl:attribute>
        <xsl:attribute name="tree"><xsl:number select="$tree/item[2]" count="item"/></xsl:attribute>
        <xsl:attribute name="tree-multiple"><xsl:number select="$tree//item[@id]" count="item" level="multiple"/></xsl:attribute>
        <xsl:attribute name="tree-any"><xsl:number select="$tree//item[@id]" count="item" level="any"/></xsl:attribute>
      </parentless>
    </out>
  </xsl:template>
</xsl:stylesheet>
