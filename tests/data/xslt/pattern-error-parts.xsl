<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <!-- an error in one part of a pattern: no match for the nodes it
    concerns, also in the right operand of "except", in a tree without
    document node and for a document that is not there; the position in the
    nodes of a variable whose nodes have no parent -->
  <xsl:output omit-xml-declaration="yes" indent="no"/>
  <xsl:variable name="rows" as="element()*">
    <row n="1"/>
    <row n="2"/>
    <row n="3"/>
  </xsl:variable>
  <xsl:variable name="batch" as="element()">
    <batch><list><item n="1"/><item n="2"/><item n="3"/><item n="4"/><item n="x"/><item n="6"/></list></batch>
  </xsl:variable>
  <xsl:template match="/">
    <o>
      <variable><xsl:apply-templates select="$rows"/></variable>
      <except><xsl:apply-templates select="list/line"/></except>
      <parentless><xsl:apply-templates select="$batch/list/item"/></parentless>
      <document><xsl:apply-templates select="list/product"/></document>
    </o>
  </xsl:template>
  <xsl:template match="$rows[1]" priority="2">first </xsl:template>
  <xsl:template match="row">row </xsl:template>
  <xsl:template match="line except line[xs:decimal(@amount) le 0]" priority="2">billable </xsl:template>
  <xsl:template match="line">review </xsl:template>
  <xsl:template match="item[xs:integer(@n) gt 0][position() mod 2 = 0]" priority="2">
    <xsl:value-of select="'even', @n, ''"/>
  </xsl:template>
  <xsl:template match="item">item </xsl:template>
  <xsl:template match="doc('no-catalog.xml')//product | product[@special]" priority="2">special </xsl:template>
  <xsl:template match="product">product </xsl:template>
</xsl:stylesheet>
